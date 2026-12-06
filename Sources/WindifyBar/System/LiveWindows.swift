import AppKit
import ApplicationServices
import WindifyBarKit

/// What the taskbar can do to other apps. The self-test swaps in a recorder.
protocol WindowActing: AnyObject {
    func focus(_ window: WindowInfo)
    func minimize(_ window: WindowInfo)
    func restore(_ window: WindowInfo)
    func open(bundleID: String)
    func close(_ window: WindowInfo)
    func newWindow(of entry: AppEntry)
}

/// The strip of a display its taskbar reserves, in Accessibility
/// coordinates (origin top left of the main display).
struct ReservedStrip {
    var display: CGRect
    /// The y of the taskbar's top edge.
    var limit: CGFloat
    /// The y of the menu bar's bottom edge.
    var top: CGFloat

    /// One strip per display, in the order of `NSScreen.screens`.
    static var all: [ReservedStrip] {
        guard let main = NSScreen.screens.first else { return [] }
        return NSScreen.screens.map { screen in
            let frame = CGRect(x: screen.frame.minX, y: main.frame.height - screen.frame.maxY,
                               width: screen.frame.width, height: screen.frame.height)
            return ReservedStrip(display: frame, limit: frame.maxY - Win11.barHeight,
                                 top: frame.minY + (screen.frame.maxY - screen.visibleFrame.maxY))
        }
    }

    static var main: ReservedStrip? { all.first }
}

/// Keeps the model in step with the real windows, and acts on them.
final class LiveWindows: WindowActing {
    private let scanner = WindowScanner()
    private let model: TaskbarModel
    private var scanScheduled = false
    private var poll: Task<Void, Never>?
    private var tokens: [NSObjectProtocol] = []
    /// The frame each nudged window was left at, so a window that refuses is not nudged again.
    private var settled: [UInt32: Settled] = [:]

    private struct Settled: Equatable {
        var frame: CGRect
        /// The strip's top edge then: a larger taskbar nudges the window again.
        var limit: CGFloat
    }
    private var nudging: Set<UInt32> = []

    init(model: TaskbarModel) {
        self.model = model
    }

    func start() {
        AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), 1.0)
        WindowEvents.handler = { [weak self] _ in self?.scheduleScan() }
        let center = NSWorkspace.shared.notificationCenter
        let names: [NSNotification.Name] = [
            NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification,
            NSWorkspace.didActivateApplicationNotification, NSWorkspace.didHideApplicationNotification,
            NSWorkspace.didUnhideApplicationNotification, NSWorkspace.activeSpaceDidChangeNotification,
        ]
        for name in names {
            tokens.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.scheduleScan() }
            })
        }
        // A safety net for changes no notification reports (a window that changes Space).
        poll = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2), tolerance: .seconds(0.5))
                self?.scheduleScan()
            }
        }
        trackSize()
        scheduleScan()
    }

    /// A new Size moves the reserved strip, so windows are checked again.
    private func trackSize() {
        withObservationTracking {
            _ = TaskbarSettings.shared.scale
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.scheduleScan()
                self?.trackSize()
            }
        }
    }

    /// Several notifications in a row become one scan.
    func scheduleScan() {
        guard !scanScheduled else { return }
        scanScheduled = true
        Task {
            try? await Task.sleep(for: .milliseconds(60))
            scanScheduled = false
            scan()
        }
    }

    private func scan() {
        guard AXIsProcessTrusted() else {
            model.apply(windows: [], active: nil)
            return
        }
        let own = ProcessInfo.processInfo.processIdentifier
        let apps = NSWorkspace.shared.runningApplications.compactMap { app -> AppRef? in
            guard app.activationPolicy == .regular, app.processIdentifier != own,
                  let id = app.bundleIdentifier else { return nil }
            return AppRef(pid: app.processIdentifier, bundleID: id)
        }
        let active = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        scanner.scan(apps: apps) { [weak self] windows in
            Task { @MainActor in
                self?.model.apply(windows: windows, active: active)
                self?.keepClear(windows)
            }
        }
    }

    // MARK: - Actions

    func focus(_ window: WindowInfo) {
        let app = NSRunningApplication(processIdentifier: window.pid)
        if app?.isHidden == true { app?.unhide() }
        scanner.focus(window.id, pid: window.pid) { [weak self] _ in
            Task { @MainActor in
                app?.activate()
                self?.scheduleScan()
            }
        }
    }

    func minimize(_ window: WindowInfo) {
        scanner.setMinimized(window.id, true) { [weak self] _ in
            Task { @MainActor in self?.scheduleScan() }
        }
    }

    func restore(_ window: WindowInfo) {
        focus(window)
    }

    func open(bundleID: String) {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    func close(_ window: WindowInfo) {
        scanner.close(window.id) { [weak self] _ in
            Task { @MainActor in self?.scheduleScan() }
        }
    }

    func newWindow(of entry: AppEntry) {
        guard let pid = entry.windows.first?.pid else { return }
        NSRunningApplication(processIdentifier: pid)?.activate()
        scanner.newWindow(pid: pid) { [weak self] _ in
            Task { @MainActor in self?.scheduleScan() }
        }
    }

    // MARK: - Reserved strip

    /// Shrinks or moves windows that reach under the taskbar, once the mouse is up.
    private func keepClear(_ windows: [WindowInfo]) {
        let ids = Set(windows.map(\.id))
        settled = settled.filter { ids.contains($0.key) }
        let strips = ReservedStrip.all
        let frames = strips.map(\.display)
        let overlapping = windows.compactMap { window -> (WindowInfo, ReservedStrip)? in
            guard !window.isMinimized, !window.isFullScreen, !nudging.contains(window.id),
                  let index = Taskbar.owner(of: window.frame, displays: frames) else { return nil }
            let strip = strips[index]
            guard window.frame.maxY > strip.limit + 0.5,
                  settled[window.id] != Settled(frame: window.frame, limit: strip.limit) else { return nil }
            return (window, strip)
        }
        guard !overlapping.isEmpty else { return }
        // Never fight a drag or a resize in progress: look again once the button is up.
        guard NSEvent.pressedMouseButtons == 0 else {
            Task {
                try? await Task.sleep(for: .milliseconds(150))
                scheduleScan()
            }
            return
        }
        for (window, strip) in overlapping {
            nudging.insert(window.id)
            let shrunk = Nudge.shrunk(window.frame, limit: strip.limit)
            scanner.nudge(window.id, shrunk: shrunk, limit: strip.limit, top: strip.top) { [weak self] final in
                Task { @MainActor in
                    self?.nudging.remove(window.id)
                    if let final { self?.settled[window.id] = Settled(frame: final, limit: strip.limit) }
                    self?.scheduleScan()
                }
            }
        }
    }
}
