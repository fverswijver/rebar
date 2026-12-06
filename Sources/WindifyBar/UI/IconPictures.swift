import AppKit
import UniformTypeIdentifiers

/// Icons drawn once, at the size and in the look they show in.
///
/// An icon from NSWorkspace is drawn again by macOS each time a view shows
/// it for the first time, about 1 ms per icon on the main thread. A page of
/// Start has some sixty. A picture that is already drawn costs nothing.
final class IconPictures {
    /// What a picture is made from: an app by bundle id, or a file by path.
    enum Source: Hashable, Sendable {
        case app(String)
        case file(String)
    }

    private struct Key: Hashable {
        let source: Source
        let pixels: Int
        let dark: Bool
    }

    static let shared = IconPictures()
    private var pictures: [Key: NSImage] = [:]

    /// The sharpest display decides how many pixels a point gets.
    private static var scale: CGFloat { NSScreen.screens.map(\.backingScaleFactor).max() ?? 2 }

    /// The picture, drawn now when it was not drawn ahead of time.
    func picture(_ source: Source, size: CGFloat, dark: Bool) -> NSImage {
        let scale = Self.scale
        let key = Key(source: source, pixels: Self.pixels(size, scale), dark: dark)
        if let picture = pictures[key] { return picture }
        guard let drawn = Self.draw(source, pixels: key.pixels, dark: dark) else {
            // An app that was deleted: a symbol, which takes its color from the view.
            if case .app(let id) = source { return AppCatalog.shared.icon(for: id) }
            return NSImage()
        }
        let picture = NSImage(cgImage: drawn, size: CGSize(width: size, height: size))
        pictures[key] = picture
        return picture
    }

    /// Draws the missing pictures off the main thread, so the views find them ready.
    func warm(_ sources: [Source], sizes: [CGFloat], dark: Bool) async {
        let scale = Self.scale
        var wanted: [(Source, CGFloat)] = []
        for size in sizes {
            for source in sources where pictures[Key(source: source, pixels: Self.pixels(size, scale), dark: dark)] == nil {
                wanted.append((source, size))
            }
        }
        guard !wanted.isEmpty else { return }
        let drawn = await Self.drawAll(wanted, scale: scale, dark: dark)
        for (source, size, image) in drawn {
            pictures[Key(source: source, pixels: Self.pixels(size, scale), dark: dark)] = NSImage(cgImage: image, size: CGSize(width: size, height: size))
        }
    }

    nonisolated private static func pixels(_ size: CGFloat, _ scale: CGFloat) -> Int { Int((size * scale).rounded()) }

    @concurrent nonisolated private static func drawAll(_ wanted: [(Source, CGFloat)], scale: CGFloat, dark: Bool) async -> [(Source, CGFloat, CGImage)] {
        wanted.compactMap { source, size in
            draw(source, pixels: pixels(size, scale), dark: dark).map { (source, size, $0) }
        }
    }

    /// One icon as a bitmap of `pixels` by `pixels`. Safe on any thread.
    nonisolated private static func draw(_ source: Source, pixels: Int, dark: Bool) -> CGImage? {
        let icon: NSImage
        switch source {
        case .app(let id):
            guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return nil }
            icon = NSWorkspace.shared.icon(forFile: url.path)
        case .file(let path):
            // A file that is gone, or a sample file that never was, gets the icon of its kind.
            icon = FileManager.default.fileExists(atPath: path)
                ? NSWorkspace.shared.icon(forFile: path)
                : NSWorkspace.shared.icon(for: UTType(filenameExtension: (path as NSString).pathExtension) ?? .data)
        }
        guard pixels > 0, let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        // Some icons have a dark look of their own.
        NSAppearance(named: dark ? .darkAqua : .aqua)?.performAsCurrentDrawingAppearance {
            let graphics = NSGraphicsContext(cgContext: context, flipped: false)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = graphics
            graphics.imageInterpolation = .high
            icon.draw(in: CGRect(x: 0, y: 0, width: pixels, height: pixels))
            NSGraphicsContext.restoreGraphicsState()
        }
        return context.makeImage()
    }
}
