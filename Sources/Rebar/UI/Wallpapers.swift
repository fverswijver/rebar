import AppKit
import CoreImage
import ImageIO
import Observation
import RebarKit
import ScreenCaptureKit

/// Each display's wallpaper as that display shows it, small and heavily
/// blurred, for Mica (S-087). Made once per wallpaper and display, off the
/// main thread; surfaces only pick their part of it, so moving windows,
/// opening a menu, or hovering an app icon draws nothing new.
///
/// With Screen Recording allowed (thumbnails need it too), the wallpaper is
/// captured as macOS shows it, every window left out, so moving and dynamic
/// wallpapers and each Space's own wallpaper look right. Without it, the
/// wallpaper's file is read; a moving one then gives only its color.
///
/// While Mica is in use, it is made again when what a display shows changes
/// (S-089): checked every second, on a Space switch, when displays change,
/// and every minute for wallpapers that change on their own.
/// Test runs (APP_STORE set) use `SeedData.wallpaper`, never the user's.
@Observable
final class Wallpapers {
    static let shared = Wallpapers()

    /// A display's blurred wallpaper, or only its color when the wallpaper
    /// cannot be read. Never a blur of the windows behind.
    nonisolated struct Picture: @unchecked Sendable {
        let image: CGImage?
        let color: CGColor
    }

    /// By display (its screen number).
    private(set) var pictures: [CGDirectDisplayID: Picture] = [:]

    /// Test runs: which sample wallpaper each display shows, so the self-test can change one.
    @ObservationIgnored var sampleChoice: [CGDirectDisplayID: Int] = [:]

    /// How many pictures were made, and whether any was made on the main thread: for the self-test.
    @ObservationIgnored private(set) var made = 0
    @ObservationIgnored private(set) var madeOnMain = false

    /// Displays a surface asked for, with what each showed when it was last made.
    @ObservationIgnored private var asked: [CGDirectDisplayID: String] = [:]
    /// The newest request per display; an older one that finishes later is dropped.
    @ObservationIgnored private var requests: [CGDirectDisplayID: Int] = [:]
    @ObservationIgnored private var lastMade = Date.distantPast
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var watching: [NSObjectProtocol] = []

    private let samples = Store.isOverridden

    /// Only while a surface shows Mica is anything read, captured, or made.
    private var inUse: Bool {
        let transparency = TaskbarSettings.shared.transparency
        return transparency.isOn && transparency.kind == .mica
            && !NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
    }

    /// The picture for `screen`; asks for it the first time, and returns nil until it is made.
    func picture(for screen: NSScreen) -> Picture? {
        guard let id = screen.displayID else { return nil }
        if asked[id] == nil {
            asked[id] = signature(of: screen)
            make([id])
            startWatching()
        }
        return pictures[id]
    }

    // MARK: Watching (S-089)

    private func startWatching() {
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: WallpaperWatch.checkEvery, repeats: true) { _ in
            MainActor.assumeIsolated { Wallpapers.shared.check() }
        }
        let workspace = NSWorkspace.shared.notificationCenter
        watching.append(workspace.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { _ in
            // The new Space's wallpaper shows once the switch has ended.
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(WallpaperWatch.afterSpaceSwitch))
                Wallpapers.shared.makeAll()
            }
        })
        watching.append(NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { Wallpapers.shared.makeAll() }
        })
    }

    /// Makes again the displays whose wallpaper changed, and every display
    /// once a minute for wallpapers that change on their own.
    private func check() {
        guard inUse else { return }
        if Date().timeIntervalSince(lastMade) >= WallpaperWatch.refreshEvery {
            makeAll()
            return
        }
        let lastSet = samples ? "" : Self.lastSet()
        var now: [CGDirectDisplayID: String] = [:]
        for screen in NSScreen.screens {
            if let id = screen.displayID, asked[id] != nil { now[id] = signature(of: screen, lastSet: lastSet) }
        }
        let changed = WallpaperWatch.changed(from: asked, to: now)
        guard !changed.isEmpty else { return }
        for id in changed { asked[id] = now[id] }
        make(changed)
    }

    /// Every display a surface asked for, made again.
    func makeAll() {
        guard inUse else { return }
        let lastSet = samples ? "" : Self.lastSet()
        for screen in NSScreen.screens {
            if let id = screen.displayID, asked[id] != nil { asked[id] = signature(of: screen, lastSet: lastSet) }
        }
        make(Set(asked.keys))
    }

    /// What a display shows, as far as macOS tells without looking: its
    /// wallpaper file and placement, its size, the appearance (dynamic
    /// wallpapers follow it), and when System Settings last set a wallpaper
    /// (a moving one keeps the same file).
    private func signature(of screen: NSScreen, lastSet: String? = nil) -> String {
        guard !samples else { return "sample \(sampleChoice[screen.displayID ?? 0] ?? 0)" }
        let workspace = NSWorkspace.shared
        let url = workspace.desktopImageURL(for: screen)?.path ?? "-"
        let options = (workspace.desktopImageOptions(for: screen) ?? [:]).map { "\($0.key.rawValue)=\($0.value)" }.sorted()
        let style = UserDefaults.standard.string(forKey: "AppleInterfaceStyle") ?? "Light"
        return [url, options.joined(separator: ","), "\(screen.frame)", style, lastSet ?? Self.lastSet()].joined(separator: "|")
    }

    /// When System Settings last set a wallpaper, from its store's date; "" when it cannot be read.
    private static func lastSet() -> String {
        let store = FileManager.default.homeDirectoryForCurrentUser
            .appending(path: "Library/Application Support/com.apple.wallpaper/Store/Index.plist")
        let date = (try? FileManager.default.attributesOfItem(atPath: store.path))?[.modificationDate] as? Date
        return date.map { "\($0.timeIntervalSince1970)" } ?? ""
    }

    // MARK: Making

    private func make(_ ids: Set<CGDirectDisplayID>) {
        guard !ids.isEmpty else { return }
        lastMade = Date()
        let captures = !samples && Thumbnails.isAllowed
        for screen in NSScreen.screens {
            guard let id = screen.displayID, ids.contains(id) else { continue }
            let source = samples ? Source.sample(sampleChoice[id] ?? 0) : Source.live(screen)
            let display = screen.frame.size, scale = screen.backingScaleFactor
            let request = (requests[id] ?? 0) + 1
            requests[id] = request
            Task.detached(priority: .utility) {
                let captured = captures ? await Self.capture(id, display: display) : nil
                let (picture, onMain) = Self.render(captured.map(Source.captured) ?? source, display: display, backingScale: scale)
                await MainActor.run {
                    let wallpapers = Wallpapers.shared
                    guard wallpapers.requests[id] == request else { return }
                    wallpapers.made += 1
                    wallpapers.madeOnMain = wallpapers.madeOnMain || onMain
                    wallpapers.pictures[id] = picture
                }
            }
        }
    }

    /// Where a wallpaper comes from, read on the main thread.
    private nonisolated enum Source: @unchecked Sendable {
        case sample(Int)
        /// The display as macOS shows it with every window left out, already at the canvas size.
        case captured(CGImage)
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

    /// The display with only its wallpaper: every window above the desktop
    /// level is left out. Nil when it cannot be captured.
    @concurrent private nonisolated static func capture(_ id: CGDirectDisplayID, display size: CGSize) async -> CGImage? {
        guard let content = try? await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true),
              let display = content.displays.first(where: { $0.displayID == id }) else { return nil }
        let desktop = Int(CGWindowLevelForKey(.desktopWindow))
        let above = content.windows.filter {
            $0.frame.intersects(display.frame) && WallpaperWatch.leavesOut(layer: $0.windowLayer, desktopLevel: desktop)
        }
        let configuration = SCStreamConfiguration()
        configuration.width = Int((size.width * Win11.micaShrink).rounded(.up))
        configuration.height = Int((size.height * Win11.micaShrink).rounded(.up))
        configuration.showsCursor = false
        return try? await SCScreenshotManager.captureImage(contentFilter: SCContentFilter(display: display, excludingWindows: above),
                                                           configuration: configuration)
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
        case .sample(let choice):
            picture = SeedData.wallpaper(choice)
            pictureSize = display
            placement = .fill
            fill = neutral
        case .captured(let image):
            picture = image
            pictureSize = display
            placement = .stretch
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
