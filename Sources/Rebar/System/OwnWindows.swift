import AppKit
import RebarKit

/// Rebar's own ordinary windows (Taskbar settings, Permissions) on the
/// taskbar. The window scanner skips Rebar, an accessory app with no Dock
/// icon, so this reads them from the app itself, which needs no
/// Accessibility, and shows, minimizes, and closes them without it.
final class OwnWindows: WindowActing {
    static let bundleID = Bundle.main.bundleIdentifier ?? "com.verswfi.rebar"

    private weak var model: TaskbarModel?
    /// Opens Taskbar settings: the app icon's first menu item, and a click with Shift.
    var showSettings: () -> Void = {}
    private var tokens: [NSObjectProtocol] = []
    private var pending = false

    init(model: TaskbarModel) {
        self.model = model
        let names: [Notification.Name] = [
            NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification, NSWindow.didBecomeMainNotification,
            NSWindow.willCloseNotification, NSWindow.didMiniaturizeNotification, NSWindow.didDeminiaturizeNotification,
            NSWindow.didChangeOcclusionStateNotification, NSWindow.didMoveNotification, NSWindow.didResizeNotification,
            NSApplication.didBecomeActiveNotification, NSApplication.didResignActiveNotification,
        ]
        for name in names {
            tokens.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.scheduleSync() }
            })
        }
    }

    /// The windows that count: titled, at the normal level, not a panel or a
    /// sheet, and open or minimized. Front to back.
    static func shown() -> [NSWindow] {
        NSApp.orderedWindows.filter { window in
            !(window is NSPanel) && window.styleMask.contains(.titled) && window.level == .normal
                && window.sheetParent == nil && (window.isVisible || window.isMiniaturized)
        }
    }

    /// Several notifications come at once (a window closing resigns key, then closes); one update follows them.
    private func scheduleSync() {
        guard !pending else { return }
        pending = true
        Task { @MainActor in
            pending = false
            sync()
        }
    }

    func sync() {
        let top = NSScreen.screens.first?.frame.maxY ?? 0
        let infos = Self.shown().map { window in
            // The taskbar works in Accessibility coordinates: origin at the main display's top left.
            var frame = window.frame
            frame.origin.y = top - window.frame.maxY
            return WindowInfo(id: UInt32(window.windowNumber), pid: ProcessInfo.processInfo.processIdentifier,
                              bundleID: Self.bundleID, title: window.title, frame: frame, isMinimized: window.isMiniaturized)
        }
        model?.apply(ownWindows: infos)
    }

    private func window(_ info: WindowInfo) -> NSWindow? {
        NSApp.windows.first { UInt32($0.windowNumber) == info.id }
    }

    func focus(_ window: WindowInfo) { self.window(window)?.bringToFront() }
    func restore(_ window: WindowInfo) { self.window(window)?.bringToFront() }
    func minimize(_ window: WindowInfo) { self.window(window)?.miniaturize(nil) }
    func close(_ window: WindowInfo) { self.window(window)?.performClose(nil) }
    func open(bundleID: String) { showSettings() }
    func openProfile(_ entry: AppEntry) {}
    func newWindow(of entry: AppEntry) { showSettings() }
    /// Test runs must keep running: they only note the request.
    private(set) var quitAsked = false
    func quit(bundleID: String) {
        quitAsked = true
        if !Store.isOverridden { NSApp.terminate(nil) }
    }
}
