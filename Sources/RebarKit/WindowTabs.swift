import CoreGraphics
import Foundation

/// Tells a window's background tabs from windows of their own.
///
/// With macOS's own tabs (Ghostty, Finder, Terminal) every tab is a window.
/// Accessibility lists only the selected tab's, until the window is
/// minimized: then it lists every tab as a minimized window. A background
/// tab's frame says little: it stays where it was when the tab was last shown.
public enum WindowTabs {
    /// What the last scan found.
    public struct Seen: Equatable, Sendable {
        /// Windows that were open, and windows that were minimized.
        public var open: Set<UInt32>
        public var minimized: Set<UInt32>
        /// Background tabs of a minimized window.
        public var tabs: Set<UInt32>

        public init(open: Set<UInt32> = [], minimized: Set<UInt32> = [], tabs: Set<UInt32> = []) {
            self.open = open
            self.minimized = minimized
            self.tabs = tabs
        }
    }

    /// The windows of one app that are background tabs of another.
    ///
    /// - Parameters:
    ///   - windows: the app's windows, in the order Accessibility lists them.
    ///   - titles: the titles in each window's tab group. Only the selected
    ///     tab's window has one.
    ///   - before: what the last scan found.
    public static func background(in windows: [WindowInfo], titles: [UInt32: [String]], before: Seen) -> Set<UInt32> {
        var tabs: Set<UInt32> = []
        for owner in windows where owner.isMinimized {
            guard let group = titles[owner.id], group.count > 1 else { continue }
            let names = Set(group.map(plain))
            let others = windows.filter { $0.isMinimized && titles[$0.id] == nil && !tabs.contains($0.id) }
            let named = others.filter { names.contains(plain($0.title)) }
            let found: [WindowInfo]
            if before.open.contains(owner.id) {
                // Just minimized: whatever shows up minimized with it and was no window before is a tab.
                let new = others.filter { !before.open.contains($0.id) && !before.minimized.contains($0.id) }
                found = new.filter { names.contains(plain($0.title)) } + new.filter { !names.contains(plain($0.title)) }
            } else if before.minimized.contains(owner.id) {
                found = others.filter { before.tabs.contains($0.id) }
            } else {
                // Not seen before (Rebar just started, another Space, or a tab
                // selected right before minimizing): the titles have to say so.
                found = named.filter { $0.frame == owner.frame } + named.filter { $0.frame != owner.frame }
            }
            tabs.formUnion(found.prefix(group.count - 1).map(\.id))
        }
        return tabs
    }

    /// A title without the symbols it starts with: a terminal's spinner
    /// changes between reading the tab and reading its window.
    static func plain(_ title: String) -> String {
        String(title.drop { !$0.isLetter && !$0.isNumber && $0 != "~" && $0 != "/" })
    }
}
