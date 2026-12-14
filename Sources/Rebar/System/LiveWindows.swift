import AppKit
import ApplicationServices
import RebarKit

/// What the taskbar can do to other apps. The self-test swaps in a recorder.
protocol WindowActing: AnyObject {
    func focus(_ window: WindowInfo)
    func minimize(_ window: WindowInfo)
    func restore(_ window: WindowInfo)
    func open(bundleID: String)
    /// Opens a pinned browser profile that has no window.
    func openProfile(_ entry: AppEntry)
    func close(_ window: WindowInfo)
    func newWindow(of entry: AppEntry)
    /// Asks the app to quit, as Command-Q does; never forces it.
    func quit(bundleID: String)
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

    /// Where windows may sit: below the menu bar, above the taskbar.
    var area: CGRect {
        CGRect(x: display.minX, y: top, width: display.width, height: max(0, limit - top))
    }

    /// The display as the full-screen rule sees it: where the menu bar
    /// hides, a zoomed window reaches the top edge too.
    var cover: Cover.Display {
        Cover.Display(frame: display, menuBarHides: top <= display.minY)
    }
}

/// Keeps the model in step with the real windows, and acts on them.
final class LiveWindows: WindowActing {
    private let scanner = WindowScanner()
    private let model: TaskbarModel
    private var scanScheduled = false
    private var poll: Task<Void, Never>?
    private var tokens: [NSObjectProtocol] = []
    /// Where each nudged window was left, so a window that refuses is not nudged again.
    private var memory = NudgeMemory()
    private var nudging: Set<UInt32> = []
    /// Tracks windowless apps across scans to quit them after `QuitRule.delay`.
    private var quitTimer = QuitTimer()
    /// Last scanned windows and their front-to-back order on the Spaces now showing.
    private var lastWindows: [WindowInfo] = []
    private var lastStack: [WindowInfo] = []
    /// Windows Rebar is minimizing now or already handed off after minimizing.
    private var minimizingIDs: Set<UInt32> = []
    private var handledMinimized: Set<UInt32> = []
    /// The front window's yellow minimize button when another window of its
    /// process sits below a different app's window.
    private struct MinimizeTarget {
        let window: WindowInfo
        let buttonFrame: CGRect
    }
    /// Expected front window right after a minimize, to catch any app that
    /// still orders another of its windows visually above the active target.
    private struct ExpectedFront {
        let minimizedID: CGWindowID
        let minimizedPID: pid_t
        let target: WindowInfo
        let until: Date
    }
    private var minimizeTarget: MinimizeTarget?
    private var tappedMinimize: MinimizeTarget?
    private var expectedFront: ExpectedFront?
    private var minimizeTap: CFMachPort?
    private var tapSource: CFRunLoopSource?
    /// Called when a window leaves the front or is about to minimize, so the
    /// shared thumbnail cache can grab a fresh picture while it is still visible.
    var onWindowResignedFront: ((UInt32) -> Void)?

    init(model: TaskbarModel) {
        self.model = model
    }

    isolated deinit {
        if let tap = minimizeTap { CGEvent.tapEnable(tap: tap, enable: false) }
        if let source = tapSource { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
    }

    func start() {
        AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), 1.0)
        WindowEvents.handler = { [weak self] _ in self?.scheduleScan() }
        WindowEvents.miniaturized = { [weak self] box in self?.windowMiniaturized(box) }
        ensureMinimizeTap()
        let center = NSWorkspace.shared.notificationCenter
        let names: [NSNotification.Name] = [
            NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification,
            NSWorkspace.didActivateApplicationNotification, NSWorkspace.didHideApplicationNotification,
            NSWorkspace.didUnhideApplicationNotification, NSWorkspace.activeSpaceDidChangeNotification,
        ]
        for name in names {
            tokens.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    // Another Space: its windows are checked again, even ones that
                    // refused or settled before (a call moved to a new desktop).
                    if name == NSWorkspace.activeSpaceDidChangeNotification {
                        self?.memory.forgetAll()
                        self?.lastStack = []
                        self?.minimizeTarget = nil
                        self?.tappedMinimize = nil
                        self?.expectedFront = nil
                    } else if name == NSWorkspace.didLaunchApplicationNotification
                        || name == NSWorkspace.didTerminateApplicationNotification {
                        self?.scanner.invalidateApps()
                    } else if name == NSWorkspace.didActivateApplicationNotification {
                        self?.tappedMinimize = nil
                    }
                    self?.scheduleScan()
                }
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
        // `Rebar --windows` from a terminal without Accessibility asks the running copy.
        tokens.append(DistributedNotificationCenter.default().addObserver(forName: WindowDump.request, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.dump() }
        })
    }

    private func dump() {
        let apps = NSWorkspace.shared.runningApplications.compactMap { app -> AppRef? in
            guard app.activationPolicy == .regular, let id = app.bundleIdentifier else { return nil }
            return AppRef(pid: app.processIdentifier, bundleID: id)
        }
        let path = WindowDump.path
        // What the taskbar shows, to compare with what Accessibility reports.
        let hidden = model.covered.sorted().map { "display \($0)" }.joined(separator: ", ")
        let shown = model.entries.map { "\($0.id) \($0.windows.count)\($0.windows.allSatisfy(\.isMinimized) && $0.isRunning ? " minimized" : "")" }
        scanner.describe(apps: apps) { raw in
            let text = raw + "\n\napp icons: " + shown.joined(separator: ", ")
                + "\ntaskbars hidden for a full-screen window: " + (hidden.isEmpty ? "none" : hidden)
            WindowDump.writePrivate(text, to: path)
        }
    }

    /// Profile marks show pictures: take each profile's picture once per run.
    private func takePictures(_ windows: [WindowInfo], active: String?) {
        guard TaskbarSettings.shared.profilePictures, TaskbarSettings.shared.separateProfiles else { return }
        model.pictures.take(from: windows, active: active, scanner: scanner)
    }

    /// A new Size moves the reserved strip, so windows are checked again.
    private func trackSize() {
        withObservationTracking {
            _ = TaskbarSettings.shared.scale
            _ = TaskbarSettings.shared.isAdjusting
            // Profiles merged or split again: read the windows again.
            _ = TaskbarSettings.shared.separateProfiles
            // Pictures asked for: take them from the windows open now.
            _ = TaskbarSettings.shared.profilePictures
        } onChange: { [weak self] in
            Task { @MainActor in
                // While the Size slider is dragged, windows stay where they are.
                if !TaskbarSettings.shared.isAdjusting { self?.scheduleScan() }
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

    /// `Rebar --perf windows`: one scan, timed. `main` is the part that runs
    /// before the scan leaves the main thread; `total` lasts until the
    /// taskbar has the result.
    func timedScan() async -> (main: Double, total: Double) {
        let start = CACurrentMediaTime()
        var main = 0.0
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            scan { done.resume() }
            main = (CACurrentMediaTime() - start) * 1000
        }
        return (main, (CACurrentMediaTime() - start) * 1000)
    }

    private func scan(then done: (@MainActor () -> Void)? = nil) {
        guard AXIsProcessTrusted() else {
            model.apply(windows: [], active: nil)
            done?()
            return
        }
        ensureMinimizeTap()
        let own = ProcessInfo.processInfo.processIdentifier
        let separateProfiles = TaskbarSettings.shared.separateProfiles
        let quitEnabled = TaskbarSettings.shared.quitOnLastWindow
        // Every app's windows can cover a display, even an app with no bundle id, so `pids` has them all.
        scanner.scanRunning(except: own, separateProfiles: separateProfiles) { [weak self] apps, pids, active, windows, floating in
            let (shown, order) = Self.windowServerState(of: pids, fullScreen: Set(windows.filter(\.isFullScreen).map(\.id)))
            let windowless = Set(apps.map(\.pid)).subtracting(windows.map(\.pid))
            let elsewhere = quitEnabled ? Self.windowCounts(of: windowless) : [:]
            Task { @MainActor in
                self?.model.apply(windows: windows, active: active, order: order)
                self?.model.cover(with: shown, menuBarHides: Self.menuBarHides)
                self?.checkMinimized(windows: windows, floating: floating, order: order)
                self?.takePictures(windows, active: active)
                self?.keepClear(windows + floating)
                self?.quitWindowless(apps, windows, elsewhere: elsewhere, counted: quitEnabled)
                done?()
            }
        }
        scanner.badges { [weak self] badges in
            Task { @MainActor in self?.model.setBadges(badges) }
        }
    }

    // MARK: - Actions

    func focus(_ window: WindowInfo) {
        let app = NSRunningApplication(processIdentifier: window.pid)
        if app?.isHidden == true { app?.unhide() }
        scanner.focus(window.id, pid: window.pid, rescue: Self.rescue) { [weak self] alone in
            Task { @MainActor in
                if !alone { app?.activate() }
                self?.scheduleScan()
            }
        }
    }

    /// Where a window that no display shows is brought back to: the display
    /// under the pointer, whose taskbar was clicked, else the main one.
    static var rescue: WindowScanner.Rescue? {
        let strips = ReservedStrip.all
        let pointer = NSEvent.mouseLocation
        let index = NSScreen.screens.firstIndex { NSMouseInRect(pointer, $0.frame, false) } ?? 0
        guard strips.indices.contains(index) else { return nil }
        return WindowScanner.Rescue(areas: strips.map(\.area), target: strips[index].area)
    }

    func minimize(_ window: WindowInfo) {
        onWindowResignedFront?(window.id)
        // A window that cannot be minimized leaves the screen with its app.
        if window.isSeenOnly {
            NSRunningApplication(processIdentifier: window.pid)?.hide()
            return scheduleScan()
        }
        minimizingIDs.insert(window.id)
        let known = lastWindows + model.ownWindows
        let own = ProcessInfo.processInfo.processIdentifier
        scanner.minimize(window.id, pid: window.pid, known: known, ownPID: own, activateOwn: { [weak self] target in
            Task { @MainActor in self?.model.ownActions?.focus(target) }
        }, fallbackActivate: { pid in
            Task { @MainActor in NSRunningApplication(processIdentifier: pid)?.activate() }
        }) { [weak self] minimized, target in
            Task { @MainActor in
                guard let self else { return }
                self.minimizingIDs.remove(window.id)
                if minimized {
                    self.handledMinimized.insert(window.id)
                    if let target {
                        self.expectedFront = ExpectedFront(minimizedID: window.id, minimizedPID: window.pid,
                                                           target: target, until: Date().addingTimeInterval(1.5))
                    }
                }
                self.scheduleScan()
            }
        }
    }

    /// Intercepts clicks on the front window's yellow minimize button only when
    /// another window of the same process sits behind a different app, so Rebar
    /// can deactivate the minimizing app *before* `miniaturize:` starts.
    /// Needs only Accessibility (already required by Rebar).
    private func ensureMinimizeTap() {
        guard minimizeTap == nil, !Store.isOverridden, AXIsProcessTrusted() else { return }
        let mask = (1 << CGEventType.leftMouseDown.rawValue) | (1 << CGEventType.leftMouseUp.rawValue)
        let info = Unmanaged.passUnretained(self).toOpaque()
        guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap,
                                          options: .defaultTap, eventsOfInterest: CGEventMask(mask),
                                          callback: { _, type, event, userInfo in
            guard let userInfo else { return Unmanaged.passUnretained(event) }
            let live = Unmanaged<LiveWindows>.fromOpaque(userInfo).takeUnretainedValue()
            let swallow = MainActor.assumeIsolated { live.handleTap(type: type, event: event) }
            return swallow ? nil : Unmanaged.passUnretained(event)
        }, userInfo: info) else { return }
        let source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        minimizeTap = tap
        tapSource = source
    }

    private func handleTap(type: CGEventType, event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap = minimizeTap { CGEvent.tapEnable(tap: tap, enable: true) }
            tappedMinimize = nil
            return false
        }
        switch type {
        case .leftMouseDown:
            guard let target = minimizeTarget,
                  lastStack.first?.id == target.window.id,
                  NSWorkspace.shared.frontmostApplication?.processIdentifier == target.window.pid,
                  !Self.isOverOwnWindow(NSEvent.mouseLocation),
                  Minimize.hitsButton(target.buttonFrame, at: event.location) else {
                tappedMinimize = nil
                return false
            }
            tappedMinimize = target
            return true
        case .leftMouseUp:
            guard let target = tappedMinimize else { return false }
            tappedMinimize = nil
            if lastStack.first?.id == target.window.id,
               Minimize.hitsButton(target.buttonFrame, at: event.location) {
                let window = target.window
                Task { @MainActor [weak self] in self?.minimize(window) }
            }
            return true
        default:
            return false
        }
    }

    private static func isOverOwnWindow(_ point: CGPoint) -> Bool {
        NSApp.windows.contains { $0.isVisible && $0.frame.contains(point) }
    }

    /// Fallback for Command-M or menu-bar Minimize, and a z-order check in case
    /// an app still ordered another window above the target after minimizing.
    private func windowMiniaturized(_ box: ElementBox) {
        scanner.identify(box) { [weak self] id, pid in
            let order = WindowScanner.windowOrder()
            Task { @MainActor in self?.afterMinimize(id: id, pid: pid, order: order) }
        }
    }

    private func afterMinimize(id: CGWindowID, pid: pid_t, order: [CGWindowID]) {
        if let expected = expectedFront, expected.minimizedID == id, Date() < expected.until {
            expectedFront = nil
            let live = Minimize.ordered(lastWindows + model.ownWindows, by: order)
            if Minimize.obscured(expected.target.id, by: expected.minimizedPID, in: live) {
                focusQuietly(expected.target)
            }
            return
        }
        guard !minimizingIDs.contains(id), !handledMinimized.contains(id),
              NSWorkspace.shared.frontmostApplication?.processIdentifier == pid,
              let next = Minimize.nextWindow(after: id, in: lastStack) else { return }
        handledMinimized.insert(id)
        focusQuietly(next)
    }

    /// Updates the front-to-back window stack, caches the front window's
    /// minimize button when an interleaved app sits behind it, and catches a
    /// minimize if a scan beat the Accessibility notification.
    private func checkMinimized(windows: [WindowInfo], floating: [WindowInfo], order: [CGWindowID]) {
        let all = windows + model.ownWindows
        let stack = Minimize.ordered(all, by: order)
        let previous = lastStack
        lastWindows = windows
        lastStack = stack
        if let previousFront = previous.first, previousFront.id != stack.first?.id, !previousFront.isMinimized {
            onWindowResignedFront?(previousFront.id)
        }
        let minimizedIDs = Set(all.filter(\.isMinimized).map(\.id))
        handledMinimized.formIntersection(minimizedIDs.union(minimizingIDs))
        if let expected = expectedFront {
            if Date() >= expected.until {
                expectedFront = nil
            } else if minimizedIDs.contains(expected.minimizedID) {
                expectedFront = nil
                if Minimize.obscured(expected.target.id, by: expected.minimizedPID, in: stack) {
                    focusQuietly(expected.target)
                }
            }
        }
        if let front = previous.first,
           minimizedIDs.contains(front.id),
           !minimizingIDs.contains(front.id),
           !handledMinimized.contains(front.id),
           NSWorkspace.shared.frontmostApplication?.processIdentifier == front.pid,
           let next = Minimize.nextWindow(after: front.id, in: previous),
           stack.contains(where: { $0.id == next.id }) {
            handledMinimized.insert(front.id)
            focusQuietly(next)
        }
        if let front = stack.first, Minimize.nextWindow(after: front.id, in: stack) != nil {
            let floatingFrames = floating.map(\.frame)
            scanner.minimizeButtonFrame(of: front.id) { [weak self] frame in
                Task { @MainActor in
                    guard let self, self.lastStack.first?.id == front.id else { return }
                    if let frame, !Minimize.isButtonCovered(frame, by: floatingFrames) {
                        self.minimizeTarget = MinimizeTarget(window: front, buttonFrame: frame)
                    } else {
                        self.minimizeTarget = nil
                    }
                }
            }
        } else {
            minimizeTarget = nil
        }
    }

    /// Brings an already-visible window forward without stranded-window retries.
    private func focusQuietly(_ window: WindowInfo) {
        if window.pid == ProcessInfo.processInfo.processIdentifier {
            model.ownActions?.focus(window)
            return
        }
        let app = NSRunningApplication(processIdentifier: window.pid)
        if app?.isHidden == true { app?.unhide() }
        scanner.focus(window.id, pid: window.pid, rescue: nil) { [weak self] alone in
            Task { @MainActor in
                if !alone { app?.activate() }
                self?.scheduleScan()
            }
        }
    }

    func restore(_ window: WindowInfo) {
        focus(window)
    }

    func open(bundleID: String) {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    /// Chooses the profile in the browser's Profiles menu, which opens a
    /// window in it. The browser is not brought forward first: that would
    /// raise its other profiles' windows. The model brings the new window
    /// forward when it appears. A browser that is not running starts with
    /// no window, so it does not bring back every profile of its last
    /// session, as Windows starts Edge in the pinned profile only; its menu
    /// is tried for up to ten seconds while it starts. If the menu cannot be
    /// found, the browser opens a window the usual way.
    func openProfile(_ entry: AppEntry) {
        guard let profile = entry.profile else { return open(bundleID: entry.bundleID) }
        let labels = TaskbarSettings.shared.profileMarks[entry.bundleID].map { Array($0.keys) } ?? []
        let scanner = scanner
        let rescan: @Sendable () -> Void = { [weak self] in Task { @MainActor in self?.scheduleScan() } }
        let choose: @Sendable (pid_t, Int) -> Void = { pid, tries in
            scanner.chooseProfile(pid: pid, label: profile, labels: labels, tries: tries) { chosen in
                guard !chosen else { return rescan() }
                Task { @MainActor in NSRunningApplication(processIdentifier: pid)?.activate() }
                scanner.newWindow(pid: pid) { _ in rescan() }
            }
        }
        if let app = NSRunningApplication.runningApplications(withBundleIdentifier: entry.bundleID).first {
            return choose(app.processIdentifier, 4)
        }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: entry.bundleID) else { return }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.arguments = ["--no-startup-window"]
        NSWorkspace.shared.openApplication(at: url, configuration: configuration) { app, _ in
            guard let pid = app?.processIdentifier else { return }
            choose(pid, 40)
        }
    }

    func close(_ window: WindowInfo) {
        scanner.close(window.id) { [weak self] _ in
            Task { @MainActor in self?.scheduleScan() }
        }
    }

    func newWindow(of entry: AppEntry) {
        guard let pid = entry.windows.first?.pid else { return }
        // A browser opens the new window in the profile of its front window,
        // so a window of this profile comes forward first.
        if let id = Click.newWindowTarget(entry), let window = entry.windows.first(where: { $0.id == id }) {
            focus(window)
            scanner.newWindow(pid: pid, once: id) { [weak self] _ in
                Task { @MainActor in self?.scheduleScan() }
            }
            return
        }
        NSRunningApplication(processIdentifier: pid)?.activate()
        scanner.newWindow(pid: pid) { [weak self] _ in
            Task { @MainActor in self?.scheduleScan() }
        }
    }

    func quit(bundleID: String) {
        // terminate() asks politely, as Command-Q does; an app may still ask to save first.
        for app in NSRunningApplication.runningApplications(withBundleIdentifier: bundleID) { app.terminate() }
        scheduleScan()
    }

    // MARK: - Quit on last window

    /// Quits apps whose last window has been closed for a few seconds.
    private func quitWindowless(_ apps: [AppRef], _ windows: [WindowInfo], elsewhere: [Int32: Int], counted: Bool) {
        let settings = TaskbarSettings.shared
        let kept = Set(apps.compactMap { settings.keepRunning.contains($0.bundleID) ? $0.pid : nil })
        let decision = quitTimer.step(
            now: Date(),
            running: Set(apps.map(\.pid)),
            windowsHere: QuitRule.windowsByApp(windows),
            windowsElsewhere: elsewhere,
            kept: kept,
            enabled: counted && settings.quitOnLastWindow
        )
        for pid in decision.quit {
            NSRunningApplication(processIdentifier: pid)?.terminate()
        }
        // Look again soon, so the app quits on time and not at the next poll.
        if decision.lookAgain {
            Task {
                try? await Task.sleep(for: .seconds(1))
                scheduleScan()
            }
        }
    }

    /// Each app's windows on any Space, counted from the window server in one
    /// pass off the main thread: Accessibility only lists the Spaces now showing.
    nonisolated private static func windowCounts(of pids: Set<pid_t>) -> [Int32: Int] {
        guard !pids.isEmpty else { return [:] }
        let list = CGWindowListCopyWindowInfo([.optionAll, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        var counts: [Int32: Int] = [:]
        for info in list {
            guard let pid = info[kCGWindowOwnerPID as String] as? pid_t, pids.contains(pid),
                  let bounds = info[kCGWindowBounds as String] as? [String: Double],
                  WindowRule.counts(layer: info[kCGWindowLayer as String] as? Int ?? 0,
                                    alpha: info[kCGWindowAlpha as String] as? Double ?? 1,
                                    size: CGSize(width: bounds["Width"] ?? 0, height: bounds["Height"] ?? 0)) else { continue }
            counts[pid, default: 0] += 1
        }
        return counts
    }

    // MARK: - Full screen

    /// The windows of `pids` the window server shows, front to back, on
    /// the layers below the taskbar's, together with the layer-0 window order.
    /// Only apps' own windows count for cover: system processes keep large
    /// windows that are not content.
    nonisolated private static func windowServerState(of pids: Set<pid_t>,
                                                      fullScreen: Set<UInt32>) -> (shown: [Cover.Window], order: [CGWindowID]) {
        let below = Int(CGWindowLevelForKey(.statusWindow))
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        let shown: [Cover.Window] = list.compactMap { info in
            guard let pid = info[kCGWindowOwnerPID as String] as? pid_t, pids.contains(pid),
                  let layer = info[kCGWindowLayer as String] as? Int, (0..<below).contains(layer),
                  info[kCGWindowAlpha as String] as? Double ?? 1 > 0,
                  let bounds = info[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: bounds as CFDictionary) else { return nil }
            let id = info[kCGWindowNumber as String] as? UInt32 ?? 0
            return Cover.Window(app: pid, frame: frame, layer: layer, isFullScreen: fullScreen.contains(id))
        }
        return (shown, WindowScanner.windowOrder(from: list))
    }

    /// The displays whose menu bar hides now: set to hide, or a full-screen Space.
    private static var menuBarHides: Set<UInt32> {
        Set(NSScreen.screens.compactMap { screen in
            guard screen.visibleFrame.maxY >= screen.frame.maxY else { return nil }
            return (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
        })
    }

    // MARK: - Reserved strip

    /// Shrinks or moves windows that reach under the taskbar, once the mouse is up.
    private func keepClear(_ windows: [WindowInfo]) {
        memory.keep(only: Set(windows.map(\.id)))
        let strips = ReservedStrip.all
        let frames = strips.map(\.display)
        let overlapping = windows.compactMap { window -> (WindowInfo, ReservedStrip)? in
            guard !window.isMinimized, !window.isFullScreen, !window.isSeenOnly, !nudging.contains(window.id),
                  let index = Taskbar.owner(of: window.frame, displays: frames) else { return nil }
            let strip = strips[index]
            // A window that covers the whole display is full screen in its own
            // way (a video, a game): the taskbar steps aside for it instead.
            guard window.frame.maxY > strip.limit + 0.5, !Cover.covers(window.frame, display: strip.cover),
                  !memory.isSettled(window.id, frame: window.frame, limit: strip.limit) else { return nil }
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
                    await self?.nudged(window.id, to: final, limit: strip.limit)
                }
            }
        }
    }

    /// Records where a nudge left a window, or asks again when the window stayed put.
    private func nudged(_ id: UInt32, to final: CGRect?, limit: CGFloat) async {
        nudging.remove(id)
        guard let final else { return scheduleScan() }
        if !memory.record(id, final: final, limit: limit) {
            // Ask again a moment later, and keep other scans from asking sooner.
            nudging.insert(id)
            try? await Task.sleep(for: .seconds(Nudge.retryDelay))
            nudging.remove(id)
        }
        scheduleScan()
    }
}
