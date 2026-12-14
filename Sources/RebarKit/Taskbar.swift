import CoreGraphics
import Foundation

/// One window of another app, as the taskbar sees it. Frames use the
/// Accessibility coordinate space: origin at the top left of the main display.
public struct WindowInfo: Identifiable, Equatable, Sendable {
    public let id: UInt32
    public let pid: Int32
    public let bundleID: String
    public var title: String
    public var frame: CGRect
    public var isMinimized: Bool
    public var isFullScreen: Bool
    /// Known only from the window server, because the app refuses
    /// Accessibility: the window can be seen but not moved, minimized, or closed.
    public var isSeenOnly: Bool
    /// The browser profile the window belongs to, as its profile button names
    /// it ("Work Profile"). Nil for other apps and when it cannot be read.
    public var profile: String?

    /// The app icon this window belongs to: its app, or its app and profile.
    public var iconID: String { AppEntry.iconID(bundleID: bundleID, profile: profile) }

    public init(id: UInt32, pid: Int32, bundleID: String, title: String = "", frame: CGRect = .zero,
                isMinimized: Bool = false, isFullScreen: Bool = false, isSeenOnly: Bool = false,
                profile: String? = nil) {
        self.id = id
        self.pid = pid
        self.bundleID = bundleID
        self.title = title
        self.frame = frame
        self.isMinimized = isMinimized
        self.isFullScreen = isFullScreen
        self.isSeenOnly = isSeenOnly
        self.profile = profile
    }
}

/// One app icon on the taskbar: an app and all its windows, or for a
/// browser, one profile and its windows.
public struct AppEntry: Identifiable, Equatable, Sendable {
    public let bundleID: String
    /// The browser profile this icon stands for; nil for an app's own icon.
    public let profile: String?
    public var isPinned: Bool
    public var isActive: Bool
    public var isLaunching: Bool
    /// Front to back.
    public var windows: [WindowInfo]

    public var id: String { Self.iconID(bundleID: bundleID, profile: profile) }
    public var isRunning: Bool { !windows.isEmpty }

    /// An app's own icon has its bundle ID as id; a profile icon adds the profile.
    public static func iconID(bundleID: String, profile: String?) -> String {
        guard let profile else { return bundleID }
        return bundleID + "#" + profile
    }

    /// The app and profile of an icon id. Bundle IDs never hold a "#".
    public static func parts(of iconID: String) -> (bundleID: String, profile: String?) {
        guard let mark = iconID.firstIndex(of: "#") else { return (iconID, nil) }
        return (String(iconID[..<mark]), String(iconID[iconID.index(after: mark)...]))
    }

    public init(bundleID: String, profile: String? = nil, isPinned: Bool = false, isActive: Bool = false,
                isLaunching: Bool = false, windows: [WindowInfo] = []) {
        self.bundleID = bundleID
        self.profile = profile
        self.isPinned = isPinned
        self.isActive = isActive
        self.isLaunching = isLaunching
        self.windows = windows
    }
}

public enum Taskbar {
    /// The app icons, left to right: pinned apps in pin order, then the other
    /// apps with a window in the order they first showed one. An app with no
    /// window gets an icon only when it is pinned.
    public static func entries(pinned: [String], firstSeen: [String], windows: [WindowInfo],
                               activeBundleID: String?, launching: Set<String> = []) -> [AppEntry] {
        entries(order: pinned + firstSeen, pinned: Set(pinned), windows: windows,
                activeBundleID: activeBundleID, launching: launching)
    }

    /// The app icons in the taskbar's own order, which the user can change by
    /// dragging. An app shows when it has a window or is pinned. A browser's
    /// windows split by profile, one app icon each. `order` and `pinned` hold
    /// icon ids.
    public static func entries(order: [String], pinned: Set<String>, windows: [WindowInfo],
                               activeBundleID: String?, launching: Set<String> = []) -> [AppEntry] {
        entries(order: order, pinned: pinned, windows: windows,
                activeIconID: activeIconID(activeBundleID, windows: windows), launching: launching)
    }

    /// The icon of the active app's front window: for a browser, the profile
    /// the person is using. Windows are front to back per app.
    public static func activeIconID(_ activeBundleID: String?, windows: [WindowInfo]) -> String? {
        guard let activeBundleID else { return nil }
        return windows.first { $0.bundleID == activeBundleID }?.iconID ?? activeBundleID
    }

    static func entries(order: [String], pinned: Set<String>, windows: [WindowInfo],
                        activeIconID: String?, launching: Set<String>) -> [AppEntry] {
        let byIcon = Dictionary(grouping: windows, by: \.iconID)
        var seen = Set<String>()
        return (order + byIcon.keys.sorted()).compactMap { id in
            guard seen.insert(id).inserted else { return nil }
            let own = byIcon[id] ?? []
            guard !own.isEmpty || pinned.contains(id) else { return nil }
            // A pinned profile with no window gets its app and profile from its id.
            let parts = AppEntry.parts(of: id)
            return AppEntry(bundleID: parts.bundleID, profile: parts.profile,
                            isPinned: pinned.contains(id), isActive: id == activeIconID && !own.isEmpty,
                            isLaunching: own.isEmpty && launching.contains(id), windows: own)
        }
    }

    /// The taskbar's order after a change in windows or pins: what was there
    /// stays in place, apps with no window and no pin leave, new pins and
    /// newly opened apps join at the end.
    public static func order(previous: [String], pinned: [String], windows: [WindowInfo]) -> [String] {
        let keep = Set(pinned).union(windows.map(\.iconID))
        var result: [String] = []
        var known = Set<String>()
        for id in previous + pinned + windows.map(\.iconID) where keep.contains(id) && known.insert(id).inserted {
            result.append(id)
        }
        return result
    }

    /// The order after dragging one app icon to another place.
    public static func moved(_ order: [String], _ id: String, to index: Int) -> [String] {
        guard let from = order.firstIndex(of: id) else { return order }
        var result = order
        result.remove(at: from)
        result.insert(id, at: min(max(index, 0), result.count))
        return result
    }

    /// The index of the display that holds most of a window, or nil when the
    /// window touches none of them.
    public static func owner(of frame: CGRect, displays: [CGRect]) -> Int? {
        var best: (index: Int, area: CGFloat)?
        for (index, display) in displays.enumerated() {
            let overlap = display.intersection(frame)
            guard !overlap.isNull else { continue }
            let area = overlap.width * overlap.height
            if area > (best?.area ?? 0) { best = (index, area) }
        }
        return best?.index
    }

    /// The app icons of a secondary taskbar: only apps with a window on that
    /// display, each with only its windows there. Order is the same as on the
    /// main taskbar. Pinned apps with no window there are left out.
    public static func secondaryEntries(display: Int, displays: [CGRect], pinned: [String], firstSeen: [String],
                                        windows: [WindowInfo], activeBundleID: String?) -> [AppEntry] {
        secondaryEntries(display: display, displays: displays, order: pinned + firstSeen, pinned: Set(pinned),
                         windows: windows, activeBundleID: activeBundleID)
    }

    public static func secondaryEntries(display: Int, displays: [CGRect], order: [String], pinned: Set<String>,
                                        windows: [WindowInfo], activeBundleID: String?) -> [AppEntry] {
        let here = windows.filter { owner(of: $0.frame, displays: displays) == display }
        // The active profile is the one in front, wherever that window is.
        return entries(order: order, pinned: pinned, windows: here,
                       activeIconID: activeIconID(activeBundleID, windows: windows), launching: []).filter(\.isRunning)
    }

    /// Pins saved before browser profiles had their own icons pin the
    /// browser itself. Once its windows show a profile, such a pin becomes
    /// the pin of the profile used last: the one of the browser's front window.
    public static func migratedPins(_ pinned: [String], windows: [WindowInfo]) -> [String] {
        var result: [String] = []
        for id in pinned {
            let front = windows.first { $0.bundleID == id && $0.profile != nil }
            let next = BrowserProfiles.hasProfiles(id) ? front?.iconID ?? id : id
            if !result.contains(next) && !(next != id && pinned.contains(next)) { result.append(next) }
        }
        return result
    }

    /// The pins as the taskbar shows them while browser profiles share one
    /// app icon: a pinned profile shows as a pin of its browser. The saved
    /// pins keep their profiles, for when profiles get their own icons again.
    public static func mergedPins(_ pinned: [String]) -> [String] {
        var result: [String] = []
        for id in pinned {
            let app = AppEntry.parts(of: id).bundleID
            if !result.contains(app) { result.append(app) }
        }
        return result
    }

    /// The saved pins after the app icons were dragged into `order`. While
    /// profiles share one icon, a browser's pinned profiles move together
    /// to where its icon went, and none is lost.
    public static func reorderedPins(_ pinned: [String], order: [String], merged: Bool) -> [String] {
        guard merged else { return order.filter(Set(pinned).contains) }
        let shown = order.filter(Set(mergedPins(pinned)).contains)
        let place = { (id: String) in shown.firstIndex(of: AppEntry.parts(of: id).bundleID) ?? shown.count }
        return pinned.enumerated().sorted { (place($0.element), $0.offset) < (place($1.element), $1.offset) }.map(\.element)
    }

    /// The app icons that show their app's badge and attention: the app's
    /// first icon on a taskbar. A browser's badge belongs to the browser,
    /// not to one of its profiles.
    public static func badgeIcons(_ entries: [AppEntry]) -> Set<String> {
        var apps = Set<String>()
        return Set(entries.filter { apps.insert($0.bundleID).inserted }.map(\.id))
    }

    /// Keeps the order app icons first showed a window, and forgets those with none left.
    public static func firstSeen(previous: [String], windows: [WindowInfo]) -> [String] {
        let open = Set(windows.map(\.iconID))
        var result = previous.filter(open.contains)
        var known = Set(result)
        for window in windows where known.insert(window.iconID).inserted {
            result.append(window.iconID)
        }
        return result
    }
}

/// What a plain click on an app icon does.
public enum ClickAction: Equatable, Sendable {
    case open
    case focus(UInt32)
    case minimize(UInt32)
    case restore(UInt32)
    case openPicker
}

public enum Click {
    /// Command-click: the window to bring forward so that repeated clicks
    /// walk through all of an app's windows. Windows are front to back, so
    /// taking the last one each time visits every window and wraps.
    public static func cycleTarget(_ entry: AppEntry) -> UInt32? {
        guard entry.isActive, entry.windows.count > 1 else { return entry.windows.first?.id }
        return entry.windows.last?.id
    }

    /// The window to bring forward before asking a browser for a new
    /// window, so that it opens in this icon's profile: the browser puts a
    /// new window in the profile of its front window. The profile's front
    /// window that is not minimized, else its front window. Nil for an
    /// app's own icon, which needs no window brought forward.
    public static func newWindowTarget(_ entry: AppEntry) -> UInt32? {
        guard entry.profile != nil else { return nil }
        return (entry.windows.first { !$0.isMinimized } ?? entry.windows.first)?.id
    }

    public static func resolve(_ entry: AppEntry) -> ClickAction {
        guard let first = entry.windows.first else { return .open }
        guard entry.windows.count == 1 else { return .openPicker }
        if first.isMinimized { return .restore(first.id) }
        return entry.isActive ? .minimize(first.id) : .focus(first.id)
    }
}

/// Decides which window takes focus after the front window minimizes.
///
/// When a multi-window app (such as a browser with several profiles) minimizes
/// its front window, macOS keeps the app active and pulls another of its
/// windows forward — even over another app's window that sat directly behind
/// the minimized one.
public enum Minimize {
    /// The non-minimized windows in front-to-back order, matching the window
    /// server's list on the Spaces now showing.
    public static func ordered(_ windows: [WindowInfo], by order: [UInt32]) -> [WindowInfo] {
        let open = Dictionary(windows.filter { !$0.isMinimized }.map { ($0.id, $0) },
                              uniquingKeysWith: { first, _ in first })
        return order.compactMap { open[$0] }
    }

    /// The window directly behind `minimized` when another window of
    /// `minimized`'s process would otherwise jump in front of it. Nil when
    /// macOS will already leave the right window in front.
    public static func nextWindow(after minimized: UInt32, in stack: [WindowInfo]) -> WindowInfo? {
        guard let front = stack.first, front.id == minimized else { return nil }
        let rest = stack.dropFirst()
        guard let next = rest.first, next.pid != front.pid else { return nil }
        guard rest.contains(where: { $0.pid == front.pid }) else { return nil }
        return next
    }

    /// True when a window of `pid` sits visually ahead of `target` in the
    /// front-to-back window stack.
    public static func obscured(_ target: UInt32, by pid: Int32, in stack: [WindowInfo]) -> Bool {
        guard let index = stack.firstIndex(where: { $0.id == target }) else { return false }
        return stack[..<index].contains { $0.pid == pid }
    }

    /// Hit-test margin around the yellow minimize button (2 pt stays clear of
    /// the red and green traffic lights, which sit 8 pt to either side).
    public static let buttonSlop: CGFloat = 2

    /// True when `point` (Accessibility coordinates) hits `buttonFrame`.
    public static func hitsButton(_ buttonFrame: CGRect, at point: CGPoint) -> Bool {
        buttonFrame.insetBy(dx: -buttonSlop, dy: -buttonSlop).contains(point)
    }

    /// True when any floating window covers the center of `buttonFrame`, so
    /// clicks there belong to the floating window instead of the title bar.
    public static func isButtonCovered(_ buttonFrame: CGRect, by floatingFrames: [CGRect]) -> Bool {
        let center = CGPoint(x: buttonFrame.midX, y: buttonFrame.midY)
        return floatingFrames.contains { $0.contains(center) }
    }
}
/// Decides when an app's unread badge counts as asking for attention.
public enum Attention {
    /// A badge that appears or changes while the app is not the active one.
    public static func wants(old: String?, new: String?, isActive: Bool) -> Bool {
        guard !isActive, let new, !new.isEmpty else { return false }
        return new != old
    }
}

/// The shape of an app's own icon picture.
public enum IconShape {
    /// True when the art fills its whole square picture, corners included.
    /// macOS shrinks such an icon onto a gray plate, so it looks smaller than
    /// its neighbors. `alpha` is the picture's alpha, `side` by `side` pixels.
    public static func fillsItsPicture(alpha: [UInt8], side: Int) -> Bool {
        guard side > 1, alpha.count >= side * side else { return false }
        let last = side - 1
        return [0, last, last * side, last * side + last].allSatisfy { alpha[$0] > 250 }
    }

    /// The square that solid art covers (alpha over half), as left, top, and
    /// side in pixels. Soft shadows do not count. Nil for an empty picture.
    public static func artBox(alpha: [UInt8], side: Int) -> (left: Int, top: Int, width: Int, height: Int)? {
        guard side > 0, alpha.count >= side * side else { return nil }
        var left = side, right = -1, top = side, bottom = -1
        for y in 0..<side {
            for x in 0..<side where alpha[y * side + x] > 127 {
                left = min(left, x); right = max(right, x)
                top = min(top, y); bottom = max(bottom, y)
            }
        }
        guard right >= left else { return nil }
        return (left, top, right - left + 1, bottom - top + 1)
    }
}
