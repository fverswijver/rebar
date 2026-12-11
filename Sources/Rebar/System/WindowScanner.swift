import AppKit
import ApplicationServices
import RebarKit

/// The CGWindowID behind an Accessibility window. Private, but the only way
/// to get a stable id for a window, and used by every window switcher.
@_silgen_name("_AXUIElementGetWindow")
nonisolated func _AXUIElementGetWindow(_ element: AXUIElement, _ id: UnsafeMutablePointer<CGWindowID>) -> AXError

nonisolated struct AppRef: Sendable {
    let pid: pid_t
    let bundleID: String
}

/// Carries an AXUIElement from an observer callback to the scanner's queue so
/// no Accessibility IPC runs on the main thread.
nonisolated struct ElementBox: @unchecked Sendable {
    let element: AXUIElement
}

/// Where Accessibility notifications land, back on the main actor.
enum WindowEvents {
    static var handler: ((String) -> Void)?
    static var miniaturized: ((ElementBox) -> Void)?
}

/// Reads and controls other apps' windows through Accessibility.
///
/// `@unchecked Sendable`: AXUIElement and AXObserver are not Sendable, and an
/// Accessibility call can block for as long as the other app hangs. So every
/// element lives on one serial queue, off the main thread, and nothing else
/// touches the stored properties.
nonisolated final class WindowScanner: @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.verswfi.rebar.windows", qos: .userInitiated)
    private var elements: [CGWindowID: AXUIElement] = [:]
    private var observers: [pid_t: AXObserver] = [:]
    private var watched: Set<CGWindowID> = []
    /// Floating windows in `elements`: kept clear of the taskbar, never counted.
    private var floatingIDs: Set<CGWindowID> = []
    private var bundleIDs: [URL: String] = [:]
    /// Each browser window's profile, read once, and how often it was tried.
    private var profiles: [CGWindowID: String] = [:]
    private var profileTries: [CGWindowID: Int] = [:]
    /// Cached regular apps and Dock pid, refreshed on launch/quit (and every 15 s as a safety net).
    private var cachedApps: [AppRef] = []
    private var cachedPids: Set<pid_t> = []
    private var appsRefreshedAt: TimeInterval = 0
    private var cachedDockPID: pid_t?

    private static let appNotifications = [
        kAXWindowCreatedNotification, kAXFocusedWindowChangedNotification, kAXMainWindowChangedNotification,
        kAXWindowMiniaturizedNotification, kAXWindowDeminiaturizedNotification,
        kAXWindowMovedNotification, kAXWindowResizedNotification,
    ]

    /// Forces the next scan to re-read running apps and the Dock pid from LaunchServices.
    func invalidateApps() {
        queue.async { [self] in
            appsRefreshedAt = 0
            cachedDockPID = nil
        }
    }

    /// Lists the standard windows of `apps` that are on the current Space
    /// (minimized ones included), front to back per app, and apart from
    /// them the floating windows, which get no app icon but are kept clear
    /// of the taskbar. With `separateProfiles` off, no browser window's
    /// profile is read.
    func scan(apps: [AppRef], separateProfiles: Bool,
              completion: @escaping @Sendable (_ windows: [WindowInfo], _ floating: [WindowInfo]) -> Void) {
        queue.async { [self] in
            let (found, floating) = scanNow(apps: apps, separateProfiles: separateProfiles)
            completion(found, floating)
        }
    }

    /// The running apps that show in the Dock, apart from `own`, their
    /// windows, and the frontmost app's bundle id. Runs off the main thread;
    /// the regular-app list is cached between app launches and quits (with a
    /// 15 s safety refresh) to avoid LaunchServices XPC on every scan.
    func scanRunning(except own: pid_t, separateProfiles: Bool,
                     completion: @escaping @Sendable (_ apps: [AppRef], _ pids: Set<pid_t>, _ active: String?,
                                                      _ windows: [WindowInfo], _ floating: [WindowInfo]) -> Void) {
        queue.async { [self] in
            let now = CACurrentMediaTime()
            if appsRefreshedAt == 0 || now - appsRefreshedAt >= 15 {
                var apps: [AppRef] = []
                var pids: Set<pid_t> = []
                for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular {
                    let pid = app.processIdentifier
                    guard pid != own else { continue }
                    pids.insert(pid)
                    if let id = app.bundleIdentifier { apps.append(AppRef(pid: pid, bundleID: id)) }
                }
                cachedApps = apps
                cachedPids = pids
                appsRefreshedAt = now
            }
            let active = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
            let (found, floating) = scanNow(apps: cachedApps, separateProfiles: separateProfiles)
            completion(cachedApps, cachedPids, active, found, floating)
        }
    }

    /// Runs on `queue`.
    private func scanNow(apps: [AppRef], separateProfiles: Bool) -> (windows: [WindowInfo], floating: [WindowInfo]) {
        var found: [WindowInfo] = []
        var floating: [WindowInfo] = []
        var floatingNow: Set<CGWindowID> = []
        var live: [CGWindowID: AXUIElement] = [:]
        var onScreen: [[String: Any]]?
        for app in apps {
            let element = AXUIElementCreateApplication(app.pid)
            AXUIElementSetMessagingTimeout(element, 0.5)
            let observer = observe(app.pid, element)
            var raw: CFTypeRef?
            let status = AXUIElementCopyAttributeValue(element, kAXWindowsAttribute as CFString, &raw)
            if status == .apiDisabled {
                found += Self.seenOnly(app, in: &onScreen)
                continue
            }
            guard status == .success, let windows = raw as? [AXUIElement] else { continue }
            for window in windows {
                var id: CGWindowID = 0
                guard _AXUIElementGetWindow(window, &id) == .success, id != 0 else { continue }
                let minimized: Bool = value(window, kAXMinimizedAttribute) ?? false
                let subrole: String? = value(window, kAXSubroleAttribute)
                guard WindowRule.counts(subrole: subrole, isMinimized: minimized,
                                        countedBefore: elements[id] != nil && !floatingIDs.contains(id)) else {
                    if WindowRule.keptClear(subrole: subrole, isMinimized: minimized), let frame = frame(window) {
                        live[id] = window
                        floatingNow.insert(id)
                        floating.append(WindowInfo(id: id, pid: app.pid, bundleID: app.bundleID, frame: frame))
                    }
                    continue
                }
                live[id] = window
                if let observer, watched.insert(id).inserted {
                    AXObserverAddNotification(observer, window, kAXUIElementDestroyedNotification as CFString, nil)
                }
                found.append(WindowInfo(
                    id: id, pid: app.pid, bundleID: app.bundleID,
                    title: value(window, kAXTitleAttribute) ?? "",
                    frame: frame(window) ?? .zero,
                    isMinimized: minimized,
                    isFullScreen: value(window, "AXFullScreen") ?? false,
                    profile: BrowserProfiles.readsProfiles(of: app.bundleID, separate: separateProfiles)
                        ? profile(of: window, id: id) : nil))
            }
        }
        elements = live
        floatingIDs = floatingNow
        watched.formIntersection(live.keys)
        profiles = profiles.filter { live[$0.key] != nil }
        profileTries = profileTries.filter { live[$0.key] != nil }
        let pids = Set(apps.map(\.pid))
        for (pid, observer) in observers where !pids.contains(pid) {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .defaultMode)
            observers[pid] = nil
        }
        return (found, floating)
    }

    /// Every window Accessibility reports, kept or not, one line each: for
    /// finding out why a window is missing from the taskbar. No titles.
    func describe(apps: [AppRef], completion: @escaping @Sendable (String) -> Void) {
        queue.async { [self] in
            var lines: [String] = []
            for app in apps {
                let element = AXUIElementCreateApplication(app.pid)
                AXUIElementSetMessagingTimeout(element, 0.5)
                var raw: CFTypeRef?
                let status = AXUIElementCopyAttributeValue(element, kAXWindowsAttribute as CFString, &raw)
                let windows = raw as? [AXUIElement] ?? []
                lines.append("\(app.bundleID)\tpid \(app.pid)\twindows \(windows.count)\tstatus \(status.rawValue)")
                if BrowserProfiles.hasProfiles(app.bundleID), let bar: AXUIElement = child(element, kAXMenuBarAttribute) {
                    for menu: AXUIElement in value(bar, kAXChildrenAttribute) ?? [] {
                        let title: String = value(menu, kAXTitleAttribute) ?? ""
                        let list = (value(menu, kAXChildrenAttribute) as [AXUIElement]?)?.first
                        let items: [String] = (list.flatMap { value($0, kAXChildrenAttribute) as [AXUIElement]? } ?? [])
                            .map { value($0, kAXTitleAttribute) ?? "" }
                        lines.append("\tmenu\t\(title)\t\(items.count) items" + (items.count <= 12 ? ": " + items.joined(separator: " | ") : ""))
                    }
                }
                if status == .apiDisabled {
                    var onScreen: [[String: Any]]?
                    for window in Self.seenOnly(app, in: &onScreen) {
                        lines.append("\twindow server\tid \(window.id)\t\(Int(window.frame.width))x\(Int(window.frame.height))")
                    }
                }
                for window in windows {
                    var id: CGWindowID = 0
                    let got = _AXUIElementGetWindow(window, &id)
                    let role: String = value(window, kAXRoleAttribute) ?? "none"
                    let subrole: String = value(window, kAXSubroleAttribute) ?? "none"
                    let minimized: Bool? = value(window, kAXMinimizedAttribute)
                    let size = frame(window)?.size ?? .zero
                    var settable: DarwinBoolean = false
                    let canSize = AXUIElementIsAttributeSettable(window, kAXSizeAttribute as CFString, &settable) == .success && settable.boolValue
                    lines.append("\t\(role)\t\(subrole)\tid \(id) (\(got.rawValue))\tminimized \(minimized.map(String.init) ?? "none")\t\(Int(size.width))x\(Int(size.height))\(canSize ? "" : "\tfixed size")")
                    if BrowserProfiles.hasProfiles(app.bundleID), subrole == WindowRule.standard {
                        let buttons = toolbarButtons(window)
                        lines.append("\t\tprofile\t" + (buttons.flatMap(BrowserProfiles.profile(in:)) ?? "none"))
                        lines.append("\t\ttoolbar\t" + (buttons.map(Self.describe) ?? "none found"))
                    }
                }
            }
            completion(lines.joined(separator: "\n"))
        }
    }

    /// Brings one window to the front and makes its app the active one,
    /// leaving the app's other windows where they are, on every display.
    /// True when only that window came forward; false when the caller still
    /// has to activate the app.
    /// A window no display shows (left on an unplugged display) is moved
    /// onto `rescue` first.
    func focus(_ id: CGWindowID, pid: pid_t, rescue: Rescue? = nil, completion: @escaping @Sendable (Bool) -> Void) {
        queue.async { [self] in
            let window = elements[id]
            if let rescue { bringBack(id, rescue, tries: Stranded.tries) }
            if let window, value(window, kAXMinimizedAttribute) == true {
                AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
                // Wait until the window is back on screen before activating its
                // process, so macOS does not flash another window of the same
                // app (e.g. another browser profile) while this one unminimizes.
                waitUntilRestored(id, window: window)
            }
            // Activating the app the usual way (AXFrontmost, or activate())
            // also brings forward its key window, which may sit on another
            // display over whatever the person was using there.
            if FrontWindow.activate(id, pid: pid) {
                if let window { AXUIElementPerformAction(window, kAXRaiseAction as CFString) }
                return completion(true)
            }
            guard let window else { return completion(false) }
            AXUIElementPerformAction(window, kAXRaiseAction as CFString)
            AXUIElementSetAttributeValue(window, kAXMainAttribute as CFString, kCFBooleanTrue)
            let app = AXUIElementCreateApplication(pid)
            AXUIElementSetAttributeValue(app, kAXFrontmostAttribute as CFString, kCFBooleanTrue)
            completion(false)
        }
    }

    /// Minimizes `id`. When it is the frontmost window and its app has
    /// another open window further back, activates and raises the window
    /// directly behind `id` first and waits for `pid` to resign active before
    /// minimizing so AppKit never pulls another window of `pid` over it.
    /// Reports whether minimizing succeeded and the target window, if any.
    func minimize(_ id: CGWindowID, pid: pid_t, known: [WindowInfo], ownPID: pid_t,
                  activateOwn: @escaping @Sendable (WindowInfo) -> Void,
                  fallbackActivate: @escaping @Sendable (pid_t) -> Void,
                  completion: @escaping @Sendable (Bool, WindowInfo?) -> Void) {
        queue.async { [self] in
            guard let window = elements[id], canMinimize(window) else { return completion(false, nil) }
            let stack = Minimize.ordered(known, by: Self.windowOrder())
            let next = Minimize.nextWindow(after: id, in: stack)
            if let next {
                activate(next, ownPID: ownPID, activateOwn: activateOwn, fallbackActivate: fallbackActivate)
                waitUntilInactive(pid: pid)
            }
            let ok = AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanTrue) == .success
            completion(ok, next)
        }
    }

    /// The screen frame (Accessibility coordinates) of a window's yellow
    /// minimize button, or nil if it has none or is disabled.
    func minimizeButtonFrame(of id: CGWindowID, completion: @escaping @Sendable (CGRect?) -> Void) {
        queue.async { [self] in
            guard let window = elements[id],
                  let button = element(window, kAXMinimizeButtonAttribute),
                  value(button, kAXEnabledAttribute) != false else { return completion(nil) }
            completion(frame(button))
        }
    }

    /// Reads the window id and process id of an AXUIElement off the main thread.
    func identify(_ box: ElementBox, completion: @escaping @Sendable (CGWindowID, pid_t) -> Void) {
        queue.async {
            var id: CGWindowID = 0
            var pid: pid_t = 0
            guard _AXUIElementGetWindow(box.element, &id) == .success, id != 0,
                  AXUIElementGetPid(box.element, &pid) == .success else { return }
            completion(id, pid)
        }
    }

    /// Ordinary (layer 0) visible windows front to back, as the window server
    /// lists them on the Spaces now showing.
    static func windowOrder(from list: [[String: Any]]? = nil) -> [CGWindowID] {
        let raw = list ?? (CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? [])
        return raw.compactMap { info in
            guard info[kCGWindowLayer as String] as? Int == 0,
                  info[kCGWindowAlpha as String] as? Double ?? 1 > 0,
                  let id = info[kCGWindowNumber as String] as? CGWindowID else { return nil }
            return id
        }
    }

    private func canMinimize(_ window: AXUIElement) -> Bool {
        var settable: DarwinBoolean = false
        if AXUIElementIsAttributeSettable(window, kAXMinimizedAttribute as CFString, &settable) == .success,
           !settable.boolValue {
            return false
        }
        if let button = element(window, kAXMinimizeButtonAttribute),
           value(button, kAXEnabledAttribute) == false {
            return false
        }
        return true
    }

    /// Brings `target` forward alone, without moving its app's other windows.
    /// Runs on `queue`.
    private func activate(_ target: WindowInfo, ownPID: pid_t,
                          activateOwn: @escaping @Sendable (WindowInfo) -> Void,
                          fallbackActivate: @escaping @Sendable (pid_t) -> Void) {
        if target.pid == ownPID {
            activateOwn(target)
            return
        }
        if FrontWindow.activate(target.id, pid: target.pid) {
            if let element = elements[target.id] {
                AXUIElementPerformAction(element, kAXRaiseAction as CFString)
            }
            return
        }
        if let element = elements[target.id] {
            AXUIElementPerformAction(element, kAXRaiseAction as CFString)
            AXUIElementSetAttributeValue(element, kAXMainAttribute as CFString, kCFBooleanTrue)
        }
        let app = AXUIElementCreateApplication(target.pid)
        AXUIElementSetAttributeValue(app, kAXFrontmostAttribute as CFString, kCFBooleanTrue)
        fallbackActivate(target.pid)
    }

    /// Waits briefly until `pid` has resigned active, so minimizing one of
    /// its windows does not make AppKit promote another of its windows.
    /// Runs on `queue`.
    private func waitUntilInactive(pid: pid_t) {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.15)
        let deadline = CACurrentMediaTime() + 0.15
        while CACurrentMediaTime() < deadline {
            if value(app, kAXFrontmostAttribute) == false { return }
            Thread.sleep(forTimeInterval: 0.005)
        }
    }

    /// Waits briefly for a deminiaturizing window to map back on screen.
    /// Runs on `queue`.
    private func waitUntilRestored(_ id: CGWindowID, window: AXUIElement) {
        let deadline = CACurrentMediaTime() + 0.6
        while CACurrentMediaTime() < deadline {
            if value(window, kAXMinimizedAttribute) == false, Self.windowOrder().contains(id) { return }
            Thread.sleep(forTimeInterval: 0.008)
        }
    }

    /// Each app's unread badge, read from the Dock's own items. The Dock
    /// knows every badge even while it is hidden. Looks up the Dock pid off
    /// the main thread and caches it until the Dock restarts.
    func badges(completion: @escaping @Sendable ([String: String]) -> Void) {
        queue.async { [self] in
            if cachedDockPID == nil {
                cachedDockPID = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first?.processIdentifier
            }
            guard let dock = cachedDockPID else { return }
            let app = AXUIElementCreateApplication(dock)
            AXUIElementSetMessagingTimeout(app, 0.5)
            var result: [String: String] = [:]
            var raw: CFTypeRef?
            guard AXUIElementCopyAttributeValue(app, kAXChildrenAttribute as CFString, &raw) == .success,
                  let lists = raw as? [AXUIElement] else {
                cachedDockPID = nil
                return
            }
            for list in lists {
                let items: [AXUIElement] = value(list, kAXChildrenAttribute) ?? []
                for item in items {
                    guard let label: String = value(item, "AXStatusLabel"), !label.isEmpty,
                          let url: URL = value(item, kAXURLAttribute) else { continue }
                    if bundleIDs[url] == nil { bundleIDs[url] = Bundle(url: url)?.bundleIdentifier ?? "" }
                    if let id = bundleIDs[url], !id.isEmpty { result[id] = label }
                }
            }
            completion(result)
        }
    }

    /// Presses the window's close button, as a click on it would.
    func close(_ id: CGWindowID, completion: @escaping @Sendable (Bool) -> Void) {
        queue.async { [self] in
            guard let window = elements[id] else { return completion(false) }
            var raw: CFTypeRef?
            guard AXUIElementCopyAttributeValue(window, kAXCloseButtonAttribute as CFString, &raw) == .success,
                  let raw, CFGetTypeID(raw) == AXUIElementGetTypeID() else { return completion(false) }
            completion(AXUIElementPerformAction(raw as! AXUIElement, kAXPressAction as CFString) == .success)
        }
    }

    /// Chooses the app's Command-N menu item, whatever it is called in the
    /// app's language. False when the app has no such item. With `focused`,
    /// waits first, half a second at most, until that window is the app's
    /// focused one: a browser opens the new window in its profile.
    func newWindow(pid: pid_t, once focused: CGWindowID? = nil, completion: @escaping @Sendable (Bool) -> Void) {
        queue.async { [self] in
            let app = AXUIElementCreateApplication(pid)
            AXUIElementSetMessagingTimeout(app, 0.5)
            if let focused {
                for _ in 0..<10 {
                    var id: CGWindowID = 0
                    if let window: AXUIElement = element(app, kAXFocusedWindowAttribute),
                       _AXUIElementGetWindow(window, &id) == .success, id == focused { break }
                    Thread.sleep(forTimeInterval: 0.05)
                }
            }
            var raw: CFTypeRef?
            guard AXUIElementCopyAttributeValue(app, kAXMenuBarAttribute as CFString, &raw) == .success,
                  let raw, CFGetTypeID(raw) == AXUIElementGetTypeID(),
                  let menus: [AXUIElement] = value(raw as! AXUIElement, kAXChildrenAttribute) else { return completion(false) }
            // The first menu is the Apple menu.
            for menu in menus.dropFirst() {
                guard let lists: [AXUIElement] = value(menu, kAXChildrenAttribute), let list = lists.first,
                      let items: [AXUIElement] = value(list, kAXChildrenAttribute) else { continue }
                for item in items {
                    guard let key: String = value(item, kAXMenuItemCmdCharAttribute), key == "N",
                          let modifiers: Int = value(item, kAXMenuItemCmdModifiersAttribute), modifiers == 0,
                          value(item, kAXEnabledAttribute) ?? true else { continue }
                    return completion(AXUIElementPerformAction(item, kAXPressAction as CFString) == .success)
                }
            }
            completion(false)
        }
    }

    /// Chooses a browser profile in the browser's menu bar, which opens or
    /// brings forward a window in it. Tries `tries` times, a quarter of a
    /// second apart, while a starting browser builds its menus.
    func chooseProfile(pid: pid_t, label: String, labels: [String], tries: Int,
                       completion: @escaping @Sendable (Bool) -> Void) {
        queue.async { [self] in
            let app = AXUIElementCreateApplication(pid)
            AXUIElementSetMessagingTimeout(app, 0.5)
            let menus: [[AXUIElement]] = (child(app, kAXMenuBarAttribute).flatMap { value($0, kAXChildrenAttribute) as [AXUIElement]? } ?? [])
                .map { menu in
                    let list = (value(menu, kAXChildrenAttribute) as [AXUIElement]?)?.first
                    return list.flatMap { value($0, kAXChildrenAttribute) as [AXUIElement]? } ?? []
                }
            let titles = menus.map { $0.map { value($0, kAXTitleAttribute) ?? "" } }
            if let found = BrowserProfiles.menuItem(for: label, labels: labels, menus: titles) {
                return completion(AXUIElementPerformAction(menus[found.menu][found.item], kAXPressAction as CFString) == .success)
            }
            guard tries > 1 else { return completion(false) }
            queue.asyncAfter(deadline: .now() + 0.25) { [self] in
                chooseProfile(pid: pid, label: label, labels: labels, tries: tries - 1, completion: completion)
            }
        }
    }

    /// Shrinks a window to `shrunk`. If the app refuses and the window still
    /// reaches below `limit`, moves it up instead, not above `top`. Reports
    /// the frame the window ended with.
    func nudge(_ id: CGWindowID, shrunk: CGRect?, limit: CGFloat, top: CGFloat, completion: @escaping @Sendable (CGRect?) -> Void) {
        queue.async { [self] in
            guard let window = elements[id] else { return completion(nil) }
            if let shrunk {
                var size = shrunk.size
                if let value = AXValueCreate(.cgSize, &size) {
                    AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, value)
                }
            }
            if let now = frame(window), let moved = Nudge.moved(now, limit: limit, top: top) {
                var origin = moved.origin
                if let value = AXValueCreate(.cgPoint, &origin) {
                    AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, value)
                }
            }
            completion(frame(window))
        }
    }

    /// Where a stranded window may show and where it goes, in Accessibility
    /// coordinates.
    struct Rescue: Sendable {
        /// Each display's usable area.
        var areas: [CGRect]
        /// The usable area of the display it is brought to.
        var target: CGRect
    }

    /// Moves the window onto `rescue.target` when no display shows its
    /// title bar, and looks again a moment later: an app may ignore a move
    /// while the window comes out of the Dock. Runs on `queue`.
    private func bringBack(_ id: CGWindowID, _ rescue: Rescue, tries: Int) {
        guard let window = elements[id] else { return }
        if let now = frame(window), Stranded.isStranded(now, areas: rescue.areas) {
            let goal = Stranded.placed(now, in: rescue.target)
            var origin = goal.origin
            var size = goal.size
            // Moved first, so an app that keeps windows within their display does not cut the size.
            if let value = AXValueCreate(.cgPoint, &origin) {
                AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, value)
            }
            if let value = AXValueCreate(.cgSize, &size) {
                AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, value)
            }
        }
        guard tries > 1 else { return }
        queue.asyncAfter(deadline: .now() + Stranded.retryDelay) { [self] in
            bringBack(id, rescue, tries: tries - 1)
        }
    }

    /// The windows of an app that refuses Accessibility (Claude does), read
    /// from the window server: front to back, on the Spaces now showing.
    /// Minimized windows are not among them. `onScreen` is read once per scan.
    private static func seenOnly(_ app: AppRef, in onScreen: inout [[String: Any]]?) -> [WindowInfo] {
        if onScreen == nil {
            onScreen = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        }
        return (onScreen ?? []).compactMap { info in
            guard info[kCGWindowOwnerPID as String] as? pid_t == app.pid,
                  let id = info[kCGWindowNumber as String] as? CGWindowID,
                  let bounds = info[kCGWindowBounds as String] as? NSDictionary as CFDictionary?,
                  let frame = CGRect(dictionaryRepresentation: bounds),
                  WindowRule.counts(layer: info[kCGWindowLayer as String] as? Int ?? 0,
                                    alpha: info[kCGWindowAlpha as String] as? Double ?? 1, size: frame.size) else { return nil }
            // The name is only there with Screen Recording; without it the app's name shows.
            return WindowInfo(id: id, pid: app.pid, bundleID: app.bundleID,
                              title: info[kCGWindowName as String] as? String ?? "", frame: frame, isSeenOnly: true)
        }
    }

    // MARK: - Queue only

    /// The window's browser profile: read from its toolbar until found, a
    /// few scans at most, then kept until the window closes.
    private func profile(of window: AXUIElement, id: CGWindowID) -> String? {
        if let known = profiles[id] { return known }
        let tries = profileTries[id, default: 0]
        guard BrowserProfiles.shouldRead(known: false, tries: tries) else { return nil }
        profileTries[id] = tries + 1
        let found = toolbarButtons(window).flatMap(BrowserProfiles.profile(in:))
        profiles[id] = found
        return found
    }

    /// One line for `--windows`: each button's label, role, and view classes.
    private static func describe(_ buttons: [ToolbarButton]) -> String {
        buttons.map { button in
            let label = button.label.replacingOccurrences(of: "\n", with: " ")
            return "[\(label) {\(([button.role] + button.classes).joined(separator: " "))}]"
        }.joined(separator: " · ")
    }

    /// The buttons of a browser window's toolbars, nil when it has none.
    /// Never reads tabs, page content, or the address field's value: only
    /// the labels and view classes of buttons.
    /// The browser's front window and where it shows its profile picture, in
    /// the window's own points (origin at its top left). Nil when the browser
    /// has no focused window or the window has no profile button.
    func frontProfilePicture(pid: pid_t, completion: @escaping @Sendable ((window: CGWindowID, rect: CGRect)?) -> Void) {
        queue.async { [self] in
            let app = AXUIElementCreateApplication(pid)
            AXUIElementSetMessagingTimeout(app, 0.5)
            var id: CGWindowID = 0
            guard let window: AXUIElement = element(app, kAXFocusedWindowAttribute),
                  _AXUIElementGetWindow(window, &id) == .success, id != 0,
                  let windowFrame = frame(window) else { return completion(nil) }
            var visited = 0
            func find(_ element: AXUIElement, depth: Int) -> AXUIElement? {
                visited += 1
                guard depth < 14, visited < 600 else { return nil }
                if BrowserProfiles.isProfileButton(classes: value(element, "AXDOMClassList") ?? []) { return element }
                let role: String = value(element, kAXRoleAttribute) ?? ""
                if role == "AXWebArea" || role == kAXTabGroupRole { return nil }
                for child: AXUIElement in value(element, kAXChildrenAttribute) ?? [] {
                    if let found = find(child, depth: depth + 1) { return found }
                }
                return nil
            }
            guard let button = find(window, depth: 0), let buttonFrame = frame(button) else { return completion(nil) }
            let local = buttonFrame.offsetBy(dx: -windowFrame.minX, dy: -windowFrame.minY)
            completion((id, BrowserProfiles.pictureRect(in: local)))
        }
    }

    private func toolbarButtons(_ window: AXUIElement) -> [ToolbarButton]? {
        var toolbars: [AXUIElement] = []
        var visited = 0
        func find(_ element: AXUIElement, depth: Int) {
            visited += 1
            guard depth < 12, visited < 400 else { return }
            let role: String = value(element, kAXRoleAttribute) ?? ""
            if role == kAXToolbarRole { return toolbars.append(element) }
            if role == "AXWebArea" || role == kAXTabGroupRole { return }
            for child: AXUIElement in value(element, kAXChildrenAttribute) ?? [] { find(child, depth: depth + 1) }
        }
        find(window, depth: 0)
        guard !toolbars.isEmpty else { return nil }
        var buttons: [ToolbarButton] = []
        func collect(_ element: AXUIElement, depth: Int) {
            guard depth < 8 else { return }
            let role: String = value(element, kAXRoleAttribute) ?? ""
            if role == "AXWebArea" || role == kAXTextFieldRole || role == kAXTabGroupRole { return }
            if [kAXButtonRole, kAXPopUpButtonRole, kAXMenuButtonRole].contains(role) {
                let label = [kAXDescriptionAttribute, kAXTitleAttribute]
                    .compactMap { value(element, $0) as String? }.first { !$0.isEmpty } ?? ""
                buttons.append(ToolbarButton(role: role, classes: value(element, "AXDOMClassList") ?? [], label: label))
            }
            for child: AXUIElement in value(element, kAXChildrenAttribute) ?? [] { collect(child, depth: depth + 1) }
        }
        for toolbar in toolbars { collect(toolbar, depth: 0) }
        return buttons
    }

    private func observe(_ pid: pid_t, _ app: AXUIElement) -> AXObserver? {
        if let observer = observers[pid] { return observer }
        var created: AXObserver?
        let status = AXObserverCreate(pid, { _, element, notification, _ in
            let name = notification as String
            let box = name == kAXWindowMiniaturizedNotification ? ElementBox(element: element) : nil
            Task { @MainActor in
                if let box { WindowEvents.miniaturized?(box) }
                WindowEvents.handler?(name)
            }
        }, &created)
        guard status == .success, let observer = created else { return nil }
        for name in Self.appNotifications {
            AXObserverAddNotification(observer, app, name as CFString, nil)
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .defaultMode)
        observers[pid] = observer
        return observer
    }

    private func child(_ parent: AXUIElement, _ attribute: String) -> AXUIElement? { element(parent, attribute) }

    private func element(_ parent: AXUIElement, _ attribute: String) -> AXUIElement? {
        var raw: CFTypeRef?
        guard AXUIElementCopyAttributeValue(parent, attribute as CFString, &raw) == .success,
              let raw, CFGetTypeID(raw) == AXUIElementGetTypeID() else { return nil }
        return (raw as! AXUIElement)
    }

    private func value<T>(_ element: AXUIElement, _ attribute: String) -> T? {
        var raw: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &raw) == .success else { return nil }
        return raw as? T
    }

    private func frame(_ window: AXUIElement) -> CGRect? {
        var position: CFTypeRef?
        var size: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window, kAXPositionAttribute as CFString, &position) == .success,
              AXUIElementCopyAttributeValue(window, kAXSizeAttribute as CFString, &size) == .success,
              let position, let size,
              CFGetTypeID(position) == AXValueGetTypeID(), CFGetTypeID(size) == AXValueGetTypeID() else { return nil }
        var origin = CGPoint.zero
        var extent = CGSize.zero
        AXValueGetValue(position as! AXValue, .cgPoint, &origin)
        AXValueGetValue(size as! AXValue, .cgSize, &extent)
        return CGRect(origin: origin, size: extent)
    }
}
