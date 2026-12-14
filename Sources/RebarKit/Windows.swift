import CoreGraphics
import Foundation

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
    public static let floating = "AXFloatingWindow"

    /// A standard window counts. So does a window that counted before and
    /// still exists, and a minimized dialog: some apps (WhatsApp) report
    /// their main window as a dialog once it is minimized, and a minimized
    /// app must keep its app icon.
    public static func counts(subrole: String?, isMinimized: Bool, countedBefore: Bool) -> Bool {
        if subrole == standard || countedBefore { return true }
        return isMinimized && subrole == dialog
    }

    /// A window that gets no app icon but is still kept clear of the
    /// taskbar: one that floats above the others, such as a call's window.
    public static func keptClear(subrole: String?, isMinimized: Bool) -> Bool {
        !isMinimized && subrole == floating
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

    /// Each app's windows on the Spaces now showing, by process. A browser's
    /// profiles run in one process, so they count together: closing one
    /// profile's last window does not quit the browser.
    public static func windowsByApp(_ windows: [WindowInfo]) -> [Int32: Int] {
        Dictionary(grouping: windows, by: \.pid).mapValues(\.count)
    }

    public static func shouldQuit(_ app: QuitCandidate) -> Bool {
        app.hadWindow && !app.isKept && app.windowsHere == 0 && app.windowsElsewhere == 0 && app.emptyFor >= delay
    }
}

/// Tracks which running apps have shown a window and when each became
/// windowless, deciding which ones to quit and whether to scan again soon.
public struct QuitTimer: Sendable {
    public struct Decision: Equatable, Sendable {
        public var quit: [Int32]
        public var lookAgain: Bool

        public init(quit: [Int32] = [], lookAgain: Bool = false) {
            self.quit = quit
            self.lookAgain = lookAgain
        }
    }

    private var hadWindow: Set<Int32> = []
    private var emptySince: [Int32: Date] = [:]

    public init() {}

    public mutating func step(
        now: Date,
        running: Set<Int32>,
        windowsHere: [Int32: Int],
        windowsElsewhere: [Int32: Int],
        kept: Set<Int32>,
        enabled: Bool
    ) -> Decision {
        let withWindowsHere = Set(windowsHere.compactMap { $0.value > 0 ? $0.key : nil })
        hadWindow = hadWindow.union(withWindowsHere).intersection(running)
        emptySince = emptySince.filter { running.contains($0.key) && !withWindowsHere.contains($0.key) }
        guard enabled else {
            emptySince = [:]
            return Decision()
        }
        var quit: [Int32] = []
        var lookAgain = false
        for pid in running.sorted() where hadWindow.contains(pid) && !withWindowsHere.contains(pid) {
            let elsewhere = windowsElsewhere[pid, default: 0]
            if elsewhere > 0 {
                emptySince[pid] = nil
                continue
            }
            let since = emptySince[pid] ?? now
            emptySince[pid] = since
            let candidate = QuitCandidate(
                hadWindow: true,
                windowsHere: 0,
                windowsElsewhere: elsewhere,
                isKept: kept.contains(pid),
                emptyFor: now.timeIntervalSince(since)
            )
            if QuitRule.shouldQuit(candidate) {
                emptySince[pid] = nil
                hadWindow.remove(pid)
                quit.append(pid)
            } else if !candidate.isKept {
                lookAgain = true
            }
        }
        return Decision(quit: quit, lookAgain: lookAgain)
    }
}
