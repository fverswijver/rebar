import AppKit
import CoreImage
import ImageIO
import Observation
import RebarKit

/// Each display's wallpaper as that display shows it, small and heavily
/// blurred, for Mica (S-087). Made once per wallpaper and display, off the
/// main thread; surfaces only pick their part of it, so moving windows,
/// opening a menu, or hovering an app icon draws nothing new.
/// Test runs (APP_STORE set) use `SeedData.wallpaper`, never the user's.
@Observable
final class Wallpapers {
    static let shared = Wallpapers()

    /// A display's blurred wallpaper, or only its color when the wallpaper
    /// cannot be read (a moving one). Never a blur of the windows behind.
    nonisolated struct Picture: @unchecked Sendable {
        let image: CGImage?
        let color: CGColor
    }

    /// By display (its screen number).
    private(set) var pictures: [CGDirectDisplayID: Picture] = [:]

    /// How many pictures were made, and whether any was made on the main thread: for the self-test.
    @ObservationIgnored private(set) var made = 0
    @ObservationIgnored private(set) var madeOnMain = false
    @ObservationIgnored private var asked: Set<CGDirectDisplayID> = []

    private let samples = Store.isOverridden

    /// The picture for `screen`; asks for it the first time, and returns nil until it is made.
    func picture(for screen: NSScreen) -> Picture? {
        guard let id = screen.displayID else { return nil }
        if !asked.contains(id) {
            asked.insert(id)
            make(for: screen, id: id)
        }
        return pictures[id]
    }

    private func make(for screen: NSScreen, id: CGDirectDisplayID) {
        let source = samples ? Source.sample : Source.live(screen)
        let display = screen.frame.size, scale = screen.backingScaleFactor
        Task.detached(priority: .utility) {
            let (picture, onMain) = Self.render(source, display: display, backingScale: scale)
            await MainActor.run {
                Wallpapers.shared.made += 1
                Wallpapers.shared.madeOnMain = Wallpapers.shared.madeOnMain || onMain
                Wallpapers.shared.pictures[id] = picture
            }
        }
    }

    /// Where a wallpaper comes from, read on the main thread.
    private nonisolated enum Source: @unchecked Sendable {
        case sample
        case file(URL, NSImageScaling, allowsClipping: Bool, fill: CGColor?)
        case unreadable(fill: CGColor?)

        @MainActor static func live(_ screen: NSScreen) -> Source {
            let workspace = NSWorkspace.shared
            let options = workspace.desktopImageOptions(for: screen) ?? [:]
            let fill = (options[.fillColor] as? NSColor)?.usingColorSpace(.sRGB)?.cgColor
            guard let url = workspace.desktopImageURL(for: screen) else { return .unreadable(fill: fill) }
            let scaling = (options[.imageScaling] as? NSNumber).flatMap { NSImageScaling(rawValue: $0.uintValue) }
                ?? .scaleProportionallyUpOrDown
            let clipping = (options[.allowClipping] as? NSNumber)?.boolValue ?? true
            return .file(url, scaling, allowsClipping: clipping, fill: fill)
        }
    }

    private nonisolated static let context = CIContext(options: [.cacheIntermediates: false])

    /// The whole display's wallpaper, drawn at `Win11.micaShrink` of the
    /// display's size and blurred; a layer scales it up smoothly.
    private nonisolated static func render(_ source: Source, display: CGSize, backingScale: CGFloat) -> (Picture, onMain: Bool) {
        (draw(source, display: display, backingScale: backingScale), Thread.isMainThread)
    }

    private nonisolated static func draw(_ source: Source, display: CGSize, backingScale: CGFloat) -> Picture {
        let neutral = CGColor(gray: 0.5, alpha: 1)
        let picture: CGImage?, pictureSize: CGSize, placement: WallpaperPlacement, fill: CGColor
        switch source {
        case .sample:
            picture = SeedData.wallpaper
            pictureSize = display
            placement = .fill
            fill = neutral
        case .unreadable(let color):
            return Picture(image: nil, color: color ?? neutral)
        case .file(let url, let scaling, let clipping, let color):
            fill = color ?? neutral
            guard let file = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let properties = CGImageSourceCopyPropertiesAtIndex(file, 0, nil) as? [CFString: Any],
                  let width = properties[kCGImagePropertyPixelWidth] as? CGFloat,
                  let height = properties[kCGImagePropertyPixelHeight] as? CGFloat,
                  let small = CGImageSourceCreateThumbnailAtIndex(file, 0, [
                      kCGImageSourceCreateThumbnailFromImageAlways: true,
                      kCGImageSourceCreateThumbnailWithTransform: true,
                      kCGImageSourceThumbnailMaxPixelSize: Win11.micaReadSize,
                  ] as CFDictionary)
            else { return Picture(image: nil, color: fill) }
            picture = small
            pictureSize = CGSize(width: width / backingScale, height: height / backingScale)
            placement = WallpaperPlacement(scaling: scaling.rebar, allowsClipping: clipping, picture: pictureSize, display: display)
        }
        let canvas = CGSize(width: (display.width * Win11.micaShrink).rounded(.up),
                            height: (display.height * Win11.micaShrink).rounded(.up))
        guard let picture,
              let drawing = CGContext(data: nil, width: Int(canvas.width), height: Int(canvas.height), bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return Picture(image: nil, color: fill) }
        drawing.interpolationQuality = .medium
        drawing.setFillColor(fill)
        drawing.fill(CGRect(origin: .zero, size: canvas))
        let frame = WallpaperLayout.frame(picture: pictureSize, display: display, placement: placement)
        drawing.draw(picture, in: frame.applying(CGAffineTransform(scaleX: Win11.micaShrink, y: Win11.micaShrink)))
        guard let flat = drawing.makeImage() else { return Picture(image: nil, color: fill) }
        // Clamped, so the edges stay as bright as the middle; then cut back to the canvas.
        let blurred = CIImage(cgImage: flat).clampedToExtent()
            .applyingGaussianBlur(sigma: Win11.micaBlur * Win11.micaShrink)
            .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: Win11.micaSaturation])
            .cropped(to: CGRect(origin: .zero, size: canvas))
        return Picture(image: context.createCGImage(blurred, from: blurred.extent), color: fill)
    }
}

extension NSScreen {
    /// The display's id, as Quartz and `BarDisplay` know it.
    var displayID: CGDirectDisplayID? {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }
}

private extension NSImageScaling {
    nonisolated var rebar: WallpaperPlacement.Scaling {
        switch self {
        case .scaleProportionallyDown: .proportionallyDown
        case .scaleAxesIndependently: .axesIndependently
        case .scaleNone: .none
        default: .proportionallyUpOrDown
        }
    }
}
