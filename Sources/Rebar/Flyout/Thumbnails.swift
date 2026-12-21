import AppKit
import ScreenCaptureKit
import RebarKit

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
    /// How many times fresh pictures arrived: `Rebar --perf` counts them.
    @ObservationIgnored private(set) var refreshes = 0

    /// Takes one picture of each window ahead of time: called when the
    /// pointer comes onto an app icon or when a window switcher session starts,
    /// so the pictures are there when the panel opens a moment later.
    func prepare(_ windows: [WindowInfo], delay: Duration = Win11.warmDelay, maxHeight: CGFloat = Win11.thumbHeight * 2) {
        guard !samples, Self.isAllowed, loop == nil else { return }
        let ids = windows.filter { !$0.isMinimized }.map(\.id)
        guard !ids.isEmpty else { return }
        warming?.cancel()
        warming = Task { [weak self] in
            if delay > .zero {
                try? await Task.sleep(for: delay)
                guard !Task.isCancelled else { return }
            }
            let fresh = await Self.capture(ids, maxHeight: maxHeight)
            guard !Task.isCancelled else { return }
            self?.merge(fresh, asked: ids)
        }
    }

    /// Captures a single window in the background (e.g., when a window leaves
    /// the front or is about to minimize) so the switcher and picker already
    /// have a warm picture on frame 0 without interrupting an active refresh loop.
    func snapshot(_ id: UInt32, maxHeight: CGFloat = max(Win11.thumbHeight, Win11.switcherThumbHeight) * 2) {
        guard !samples, Self.isAllowed else { return }
        Task { [weak self] in
            let fresh = await Self.capture([id], maxHeight: maxHeight)
            guard !fresh.isEmpty else { return }
            self?.merge(fresh, asked: [id])
        }
    }

    /// Refreshes the pictures of `windows` once a second until `stop()`.
    /// Pictures from last time stay up until fresh ones arrive.
    func show(_ windows: [WindowInfo], maxHeight: CGFloat = Win11.thumbHeight * 2) {
        loop?.cancel()
        let ids = windows.filter { !$0.isMinimized }.map(\.id)
        if samples {
            for (index, id) in ids.enumerated() { images[id] = Self.sample(index) }
            return
        }
        guard Self.isAllowed, !ids.isEmpty else { return }
        loop = Task { [weak self] in
            while !Task.isCancelled {
                let fresh = await Self.capture(ids, maxHeight: maxHeight)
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
        Task { await WindowHandles.shared.keep(only: ids) }
    }

    private func merge(_ fresh: [UInt32: CGImage], asked: [UInt32]) {
        refreshes += 1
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

    /// Captures each window on its own, without its shadow and whatever
    /// covers it. Off the main thread, all windows at once.
    @concurrent nonisolated static func capture(_ ids: [UInt32], maxHeight: CGFloat?) async -> [UInt32: CGImage] {
        let handles = await WindowHandles.shared.find(ids)
        var result: [UInt32: CGImage] = [:]
        await withTaskGroup(of: (UInt32, CGImage?).self) { group in
            for id in ids {
                guard let handle = handles[id] else { continue }
                group.addTask {
                    guard !Task.isCancelled else { return (id, nil) }
                    let filter = SCContentFilter(desktopIndependentWindow: handle.window)
                    let configuration = SCStreamConfiguration()
                    // The handle's frame is as old as the handle: ask for the size the window has now.
                    let points = size(of: id) ?? handle.window.frame.size
                    let factor = maxHeight.map { min(1, $0 / max(points.height, 1)) } ?? 1
                    let pixels = CGFloat(filter.pointPixelScale)
                    configuration.width = max(1, Int(points.width * factor * pixels))
                    configuration.height = max(1, Int(points.height * factor * pixels))
                    configuration.showsCursor = false
                    configuration.ignoreShadowsSingleWindow = true
                    return (id, try? await SCScreenshotManager.captureImage(contentFilter: filter, configuration: configuration))
                }
            }
            for await (id, image) in group { result[id] = image }
        }
        // A handle that gave nothing may be stale: the next capture asks for it again.
        let lost = ids.filter { handles[$0] != nil && result[$0] == nil }
        if !lost.isEmpty, !Task.isCancelled { await WindowHandles.shared.forget(lost) }
        return result
    }

    /// The window's size now, in points, from the window server.
    private nonisolated static func size(of id: UInt32) -> CGSize? {
        guard let list = CGWindowListCopyWindowInfo(.optionIncludingWindow, id) as? [[String: Any]],
              let bounds = list.first?[kCGWindowBounds as String] as? NSDictionary,
              let rect = CGRect(dictionaryRepresentation: bounds), rect.width > 0, rect.height > 0 else { return nil }
        return rect.size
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

/// ScreenCaptureKit's handles for windows, kept between captures: asking
/// for the list of every window costs about 30 ms, a capture about 20.
actor WindowHandles {
    static let shared = WindowHandles()

    /// `@unchecked Sendable`: an SCWindow is never changed after it is made.
    struct Handle: @unchecked Sendable {
        let window: SCWindow
    }

    private var known: [UInt32: Handle] = [:]

    /// The handles of `ids`. Asks for the list only when one is not known yet.
    func find(_ ids: [UInt32]) async -> [UInt32: Handle] {
        if ids.contains(where: { known[$0] == nil }),
           let content = try? await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false) {
            // Only the asked windows are kept: the list holds hundreds.
            let wanted = Set(ids)
            for window in content.windows where wanted.contains(window.windowID) {
                known[window.windowID] = Handle(window: window)
            }
        }
        return known.filter { ids.contains($0.key) }
    }

    func forget(_ ids: [UInt32]) {
        for id in ids { known[id] = nil }
    }

    func keep(only ids: Set<UInt32>) {
        known = known.filter { ids.contains($0.key) }
    }
}
