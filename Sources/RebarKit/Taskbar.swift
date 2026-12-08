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

    public init(id: UInt32, pid: Int32, bundleID: String, title: String = "", frame: CGRect = .zero,
                isMinimized: Bool = false, isFullScreen: Bool = false, isSeenOnly: Bool = false) {
        self.id = id
        self.pid = pid
        self.bundleID = bundleID
        self.title = title
        self.frame = frame
        self.isMinimized = isMinimized
        self.isFullScreen = isFullScreen
        self.isSeenOnly = isSeenOnly
    }
}

/// One app icon on the taskbar: an app and all its windows.
public struct AppEntry: Identifiable, Equatable, Sendable {
    public let bundleID: String
    public var isPinned: Bool
    public var isActive: Bool
    public var isLaunching: Bool
    /// Front to back.
    public var windows: [WindowInfo]

    public var id: String { bundleID }
    public var isRunning: Bool { !windows.isEmpty }

    public init(bundleID: String, isPinned: Bool = false, isActive: Bool = false,
                isLaunching: Bool = false, windows: [WindowInfo] = []) {
        self.bundleID = bundleID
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
    /// dragging. An app shows when it has a window or is pinned.
    public static func entries(order: [String], pinned: Set<String>, windows: [WindowInfo],
                               activeBundleID: String?, launching: Set<String> = []) -> [AppEntry] {
        let byApp = Dictionary(grouping: windows, by: \.bundleID)
        var seen = Set<String>()
        return (order + byApp.keys.sorted()).compactMap { id in
            guard seen.insert(id).inserted else { return nil }
            let own = byApp[id] ?? []
            guard !own.isEmpty || pinned.contains(id) else { return nil }
            return AppEntry(bundleID: id, isPinned: pinned.contains(id), isActive: id == activeBundleID && !own.isEmpty,
                            isLaunching: own.isEmpty && launching.contains(id), windows: own)
        }
    }

    /// The taskbar's order after a change in windows or pins: what was there
    /// stays in place, apps with no window and no pin leave, new pins and
    /// newly opened apps join at the end.
    public static func order(previous: [String], pinned: [String], windows: [WindowInfo]) -> [String] {
        let keep = Set(pinned).union(windows.map(\.bundleID))
        var result: [String] = []
        var known = Set<String>()
        for id in previous + pinned + windows.map(\.bundleID) where keep.contains(id) && known.insert(id).inserted {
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
        return entries(order: order, pinned: pinned, windows: here, activeBundleID: activeBundleID).filter(\.isRunning)
    }

    /// Keeps the order apps first showed a window, and forgets apps that have none left.
    public static func firstSeen(previous: [String], windows: [WindowInfo]) -> [String] {
        let open = Set(windows.map(\.bundleID))
        var result = previous.filter(open.contains)
        var known = Set(result)
        for window in windows where known.insert(window.bundleID).inserted {
            result.append(window.bundleID)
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

    public static func resolve(_ entry: AppEntry) -> ClickAction {
        guard let first = entry.windows.first else { return .open }
        guard entry.windows.count == 1 else { return .openPicker }
        if first.isMinimized { return .restore(first.id) }
        return entry.isActive ? .minimize(first.id) : .focus(first.id)
    }
}

/// What the taskbar knows about a running app when it decides whether to quit it.
public struct QuitCandidate: Equatable, Sendable {
    /// The app showed a window at some point, so it is not still launching
    /// and is not an app that never has windows.
    public var hadWindow: Bool
    /// Standard windows on the Spaces now showing, minimized ones included.
    public var windowsHere: Int
    /// Windows on any other Space, full screen ones included.
    public var windowsElsewhere: Int
    /// On the Keep running list.
    public var isKept: Bool
    /// How long the app has had no window anywhere.
    public var emptyFor: TimeInterval

    public init(hadWindow: Bool, windowsHere: Int, windowsElsewhere: Int, isKept: Bool, emptyFor: TimeInterval) {
        self.hadWindow = hadWindow
        self.windowsHere = windowsHere
        self.windowsElsewhere = windowsElsewhere
        self.isKept = isKept
        self.emptyFor = emptyFor
    }
}

/// Which of the windows Accessibility reports belong on the taskbar.
public enum WindowRule {
    public static let standard = "AXStandardWindow"
    public static let dialog = "AXDialog"

    /// A standard window counts. So does a window that counted before and
    /// still exists, and a minimized dialog: some apps (WhatsApp) report
    /// their main window as a dialog once it is minimized, and a minimized
    /// app must keep its app icon.
    public static func counts(subrole: String?, isMinimized: Bool, countedBefore: Bool) -> Bool {
        if subrole == standard || countedBefore { return true }
        return isMinimized && subrole == dialog
    }

    /// The smallest side of a window the window server lists that can be a real window.
    public static let smallestSide: CGFloat = 100

    /// Whether a window the window server lists is a real one: on the
    /// ordinary layer, not see-through, and not a sliver. Apps keep many
    /// helper windows that Accessibility never reports.
    public static func counts(layer: Int, alpha: Double, size: CGSize) -> Bool {
        layer == 0 && alpha > 0 && size.width >= smallestSide && size.height >= smallestSide
    }
}

/// An app quits when its last window has been closed for a few seconds, as on Windows.
public enum QuitRule {
    public static let delay: TimeInterval = 3

    public static func shouldQuit(_ app: QuitCandidate) -> Bool {
        app.hadWindow && !app.isKept && app.windowsHere == 0 && app.windowsElsewhere == 0 && app.emptyFor >= delay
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

/// Browsers built on Chromium, which run every profile in one process: all
/// their windows share one bundle ID, whatever profile each belongs to.
public enum BrowserProfiles {
    /// Bundle IDs and the prefixes of their Beta, Dev, and Canary builds.
    /// Installed web apps add `.app.` and an id: each is its own app.
    static let families = [
        "com.microsoft.edgemac", "com.google.Chrome", "com.brave.Browser",
        "com.vivaldi.Vivaldi", "company.thebrowser.Browser",
    ]

    public static func hasProfiles(_ bundleID: String) -> Bool {
        families.contains { bundleID == $0 || bundleID.hasPrefix($0 + ".") && !bundleID.hasPrefix($0 + ".app.") }
    }
}
