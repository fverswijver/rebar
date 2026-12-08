import AppKit
import RebarKit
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
            icon = AppIcons.icon(forApp: url.path)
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

/// App icons, every one the same size.
///
/// macOS gives an app with Apple's icon shape its icon as it is. An older
/// icon that fills its whole square is shrunk onto a gray plate, and on the
/// taskbar it looks smaller than its neighbors. Here that art is drawn again,
/// as large as the plate and in the plate's shape.
enum AppIcons {
    /// The icon of the app at `path`. Safe on any thread.
    nonisolated static func icon(forApp path: String) -> NSImage {
        let system = NSWorkspace.shared.icon(forFile: path)
        guard let art = fullSquareArt(ofApp: path), let filled = fill(system, with: art) else { return system }
        return filled
    }

    private nonisolated static let probe = 32

    /// The app's own icon file, when it is an old one that fills its whole square.
    private nonisolated static func fullSquareArt(ofApp path: String) -> NSImage? {
        guard let info = NSDictionary(contentsOfFile: path + "/Contents/Info.plist") else { return nil }
        // An icon from an asset catalog or Icon Composer already has Apple's shape.
        if let name = info["CFBundleIconName"] as? String, !name.isEmpty { return nil }
        guard var file = info["CFBundleIconFile"] as? String, !file.isEmpty else { return nil }
        if (file as NSString).pathExtension.isEmpty { file += ".icns" }
        guard let art = NSImage(contentsOfFile: path + "/Contents/Resources/" + file) else { return nil }
        var alpha = [UInt8](repeating: 0, count: probe * probe)
        let drawn = alpha.withUnsafeMutableBytes { bytes -> Bool in
            guard let context = CGContext(data: bytes.baseAddress, width: probe, height: probe, bitsPerComponent: 8, bytesPerRow: probe,
                                          space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue) else { return false }
            draw(art, in: CGRect(x: 0, y: 0, width: probe, height: probe), context)
            return true
        }
        return drawn && IconShape.fillsItsPicture(alpha: alpha, side: probe) ? art : nil
    }

    /// The system's icon with `art` drawn over its plate, in every size the
    /// system's icon comes in. Small sizes have a larger plate than big ones,
    /// and a view picks the size nearest to what it shows, so the result has
    /// to offer the same sizes to stay as large as its neighbors.
    private nonisolated static func fill(_ system: NSImage, with art: NSImage) -> NSImage? {
        let filled = NSImage(size: system.size)
        var seen: Set<[Int]> = []
        for size in system.representations where size.pixelsWide > 0 && size.pixelsWide <= largest {
            // Light and dark plates come as pairs; the art covers either.
            guard seen.insert([size.pixelsWide, Int(size.size.width)]).inserted,
                  let image = fill(size, with: art) else { continue }
            let picture = NSBitmapImageRep(cgImage: image)
            picture.size = size.size
            filled.addRepresentation(picture)
        }
        return filled.representations.isEmpty ? nil : filled
    }

    private nonisolated static let largest = 512

    /// One size of the system's icon with `art` over its plate: as large as the plate, cut to its shape.
    private nonisolated static func fill(_ plate: NSImageRep, with art: NSImage) -> CGImage? {
        let side = plate.pixelsWide, whole = CGRect(x: 0, y: 0, width: side, height: side)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        // The plate and its shadow.
        let graphics = NSGraphicsContext(cgContext: context, flipped: false)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = graphics
        plate.draw(in: whole)
        NSGraphicsContext.restoreGraphicsState()
        guard let data = context.data else { return nil }
        let pixel = data.bindMemory(to: UInt8.self, capacity: side * side * 4)
        let alpha = (0..<side * side).map { pixel[$0 * 4 + 3] }
        guard let box = IconShape.artBox(alpha: alpha, side: side) else { return nil }
        // The plate without its shadow: solid where the plate is, clear where only shadow falls.
        var shape = alpha.map { UInt8(min(max((Int($0) - 128) * 2, 0), 255)) }
        let mask = shape.withUnsafeMutableBytes { bytes in
            CGContext(data: bytes.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side,
                      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)?.makeImage()
        }
        guard let mask else { return nil }
        context.saveGState()
        context.clip(to: whole, mask: mask)
        // Rows count from the top in the bitmap and from the bottom when drawing.
        draw(art, in: CGRect(x: box.left, y: side - box.top - box.height, width: box.width, height: box.height), context)
        context.restoreGState()
        return context.makeImage()
    }

    private nonisolated static func draw(_ image: NSImage, in rect: CGRect, _ context: CGContext) {
        let graphics = NSGraphicsContext(cgContext: context, flipped: false)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = graphics
        graphics.imageInterpolation = .high
        image.draw(in: rect)
        NSGraphicsContext.restoreGraphicsState()
    }
}
