import CoreGraphics
import Foundation
import RebarKit

/// Sample windows and pins for snapshots and the self-test, so both run
/// without Accessibility and without touching real windows. The bundle ids
/// are apps every Mac has, so real icons show.
enum SeedData {
    static let pinned = ["com.apple.finder", "com.apple.Safari", "com.apple.iCal"]
    static let safari = "com.apple.Safari"

    /// Two made-up displays side by side: the main one and a secondary one to its right.
    static let mainDisplay: UInt32 = 1
    static let secondDisplay: UInt32 = 2
    static let displays = [
        BarDisplay(id: mainDisplay, frame: CGRect(x: 0, y: 0, width: 1440, height: 900), isMain: true),
        BarDisplay(id: secondDisplay, frame: CGRect(x: 1440, y: 0, width: 1440, height: 900), isMain: false),
    ]

    /// Finder (1 window), Safari (3), Mail (1), Notes (1, minimized), Terminal (2).
    static var windows: [WindowInfo] {
        func window(_ id: UInt32, _ app: String, _ title: String, minimized: Bool = false, second: Bool = false) -> WindowInfo {
            let frame = CGRect(x: second ? 1520 : 80, y: 80, width: 900, height: 600)
            return WindowInfo(id: id, pid: Int32(id / 10), bundleID: app, title: title, frame: frame, isMinimized: minimized)
        }
        return [
            window(11, "com.apple.finder", "Documents"),
            window(21, safari, "Apple"),
            window(22, safari, "Swift.org", second: true),
            window(23, safari, "A very long page title that goes on well past the width of any thumbnail", second: true),
            window(31, "com.apple.mail", "Inbox"),
            window(41, "com.apple.Notes", "Notes", minimized: true, second: true),
            window(51, "com.apple.Terminal", "zsh"),
            window(52, "com.apple.Terminal", "ssh", second: true),
        ]
    }

    static let edge = "com.microsoft.edgemac"
    static let work = "Work Profile", personal = "Personal Profile"

    /// Finder, Edge with two windows in a Work profile and one in a
    /// Personal profile, and Mail. Work's windows come first: it is in front.
    static var profileWindows: [WindowInfo] {
        func window(_ id: UInt32, _ app: String, _ title: String, profile: String? = nil) -> WindowInfo {
            WindowInfo(id: id, pid: Int32(id / 10), bundleID: app, title: title,
                       frame: CGRect(x: 80, y: 80, width: 900, height: 600), profile: profile)
        }
        return [
            window(11, "com.apple.finder", "Documents"),
            window(61, edge, "Inbox", profile: work),
            window(62, edge, "Planning", profile: work),
            window(63, edge, "News", profile: personal),
            window(31, "com.apple.mail", "Inbox"),
        ]
    }

    static var isRequested: Bool {
        ProcessInfo.processInfo.environment["APP_SEED"] == "1"
    }
}

/// Records what the taskbar asked for, in place of acting on real windows.
final class RecordingActions: WindowActing {
    private(set) var log: [String] = []

    func focus(_ window: WindowInfo) { log.append("focus \(window.id)") }
    func minimize(_ window: WindowInfo) { log.append("minimize \(window.id)") }
    func restore(_ window: WindowInfo) { log.append("restore \(window.id)") }
    func open(bundleID: String) { log.append("open \(bundleID)") }
    func openProfile(_ entry: AppEntry) { log.append("open \(entry.bundleID) in \(entry.profile ?? "no profile")") }
    func close(_ window: WindowInfo) { log.append("close \(window.id)") }
    func newWindow(of entry: AppEntry) {
        log.append("new window \(entry.id)" + (Click.newWindowTarget(entry).map { " after focus \($0)" } ?? ""))
    }
}
