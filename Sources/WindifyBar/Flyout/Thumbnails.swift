import AppKit
import ScreenCaptureKit
import WindifyBarKit

/// Live pictures of windows for the thumbnail picker and Peek.
@Observable
final class Thumbnails {
    private(set) var images: [UInt32: CGImage] = [:]
    @ObservationIgnored private var loop: Task<Void, Never>?
    /// Snapshots and the self-test show drawn sample pictures instead of real windows.
    @ObservationIgnored var samples = false

    static var isAllowed: Bool { CGPreflightScreenCaptureAccess() }

    /// Windows a capture was tried for and gave nothing. Their card shows the app's icon.
    private(set) var failed: Set<UInt32> = []
    @ObservationIgnored private var warming: Task<Void, Never>?

    /// Takes one picture of each window ahead of time: called when the
    /// pointer comes onto an app icon, so the pictures are there when the
    /// picker opens a moment later.
    func prepare(_ windows: [WindowInfo]) {
        guard !samples, Self.isAllowed, loop == nil else { return }
        let ids = windows.filter { !$0.isMinimized }.map(\.id)
        guard !ids.isEmpty else { return }
        warming?.cancel()
        warming = Task { [weak self] in
            let fresh = await Self.capture(ids, maxHeight: Win11.thumbHeight * 2)
            guard !Task.isCancelled else { return }
            self?.merge(fresh, asked: ids)
        }
    }

    /// Refreshes the pictures of `windows` once a second until `stop()`.
    /// Pictures from last time stay up until fresh ones arrive.
    func show(_ windows: [WindowInfo]) {
        loop?.cancel()
        let ids = windows.filter { !$0.isMinimized }.map(\.id)
        if samples {
            for (index, id) in ids.enumerated() { images[id] = Self.sample(index) }
            return
        }
        guard Self.isAllowed, !ids.isEmpty else { return }
        loop = Task { [weak self] in
            while !Task.isCancelled {
                let fresh = await Self.capture(ids, maxHeight: Win11.thumbHeight * 2)
                guard !Task.isCancelled else { return }
                self?.merge(fresh, asked: ids)
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    /// Stops refreshing. The pictures are kept, so the picker opens with
    /// them next time and never with an empty card.
    func stop() {
        loop?.cancel()
        loop = nil
        if samples { images = [:] }
    }

    /// Forgets the pictures of windows that no longer exist.
    func keep(only ids: Set<UInt32>) {
        if images.keys.contains(where: { !ids.contains($0) }) { images = images.filter { ids.contains($0.key) } }
        failed.formIntersection(ids)
    }

    private func merge(_ fresh: [UInt32: CGImage], asked: [UInt32]) {
        for (id, image) in fresh { images[id] = image }
        let missing = Set(asked.filter { fresh[$0] == nil && images[$0] == nil })
        let next = failed.subtracting(fresh.keys).union(missing)
        if next != failed { failed = next }
    }

    /// One window at its real size, for Peek.
    static func fullSize(_ id: UInt32) async -> CGImage? {
        guard isAllowed else { return nil }
        return await capture([id], maxHeight: nil)[id]
    }

    /// Captures each window on its own, without its shadow and whatever covers it.
    private static func capture(_ ids: [UInt32], maxHeight: CGFloat?) async -> [UInt32: CGImage] {
        guard let content = try? await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false) else { return [:] }
        var result: [UInt32: CGImage] = [:]
        for window in content.windows where ids.contains(window.windowID) {
            let filter = SCContentFilter(desktopIndependentWindow: window)
            let configuration = SCStreamConfiguration()
            let points = window.frame.size
            let factor = maxHeight.map { min(1, $0 / max(points.height, 1)) } ?? 1
            let pixels = CGFloat(filter.pointPixelScale)
            configuration.width = max(1, Int(points.width * factor * pixels))
            configuration.height = max(1, Int(points.height * factor * pixels))
            configuration.showsCursor = false
            configuration.ignoreShadowsSingleWindow = true
            if let image = try? await SCScreenshotManager.captureImage(contentFilter: filter, configuration: configuration) {
                result[window.windowID] = image
            }
        }
        return result
    }

    /// A drawn stand-in for a window: a title bar and a few lines.
    private static func sample(_ index: Int) -> CGImage? {
        let size = CGSize(width: 480, height: 300)
        let hues: [CGFloat] = [0.58, 0.08, 0.33, 0.75]
        guard let context = CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8,
                                      bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.setFillColor(NSColor(white: 0.97, alpha: 1).cgColor)
        context.fill(CGRect(origin: .zero, size: size))
        context.setFillColor(NSColor(hue: hues[index % hues.count], saturation: 0.5, brightness: 0.85, alpha: 1).cgColor)
        context.fill(CGRect(x: 0, y: size.height - 44, width: size.width, height: 44))
        context.setFillColor(NSColor(white: 0.82, alpha: 1).cgColor)
        for line in 0..<5 {
            context.fill(CGRect(x: 32, y: size.height - 96 - CGFloat(line) * 40, width: size.width - 64 - CGFloat(line * 48), height: 16))
        }
        return context.makeImage()
    }
}
