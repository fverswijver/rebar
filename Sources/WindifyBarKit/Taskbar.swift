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

    public init(id: UInt32, pid: Int32, bundleID: String, title: String = "", frame: CGRect = .zero,
                isMinimized: Bool = false, isFullScreen: Bool = false) {
        self.id = id
        self.pid = pid
        self.bundleID = bundleID
        self.title = title
        self.frame = frame
        self.isMinimized = isMinimized
        self.isFullScreen = isFullScreen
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
        let byApp = Dictionary(grouping: windows, by: \.bundleID)
        func entry(_ id: String, pinned: Bool) -> AppEntry {
            let own = byApp[id] ?? []
            return AppEntry(bundleID: id, isPinned: pinned, isActive: id == activeBundleID && !own.isEmpty,
                            isLaunching: own.isEmpty && launching.contains(id), windows: own)
        }
        var seen = Set<String>()
        var result: [AppEntry] = []
        for id in pinned where seen.insert(id).inserted {
            result.append(entry(id, pinned: true))
        }
        let unpinned = firstSeen + byApp.keys.sorted()
        for id in unpinned where byApp[id] != nil && seen.insert(id).inserted {
            result.append(entry(id, pinned: false))
        }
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
        let here = windows.filter { owner(of: $0.frame, displays: displays) == display }
        return entries(pinned: pinned, firstSeen: firstSeen, windows: here, activeBundleID: activeBundleID)
            .filter(\.isRunning)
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
