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

    /// Sample profile pictures: a head and shoulders on a colored circle,
    /// at the size Rebar takes from Edge's profile button (22 pt at 2x).
    static func profilePicture(red: CGFloat, green: CGFloat, blue: CGFloat) -> CGImage? {
        let side = 44
        guard let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let full = CGRect(x: 0, y: 0, width: side, height: side)
        context.setFillColor(CGColor(red: red, green: green, blue: blue, alpha: 1))
        context.fill(full)
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.85))
        context.fillEllipse(in: CGRect(x: 14, y: 20, width: 16, height: 16))
        context.fillEllipse(in: CGRect(x: 5, y: -18, width: 34, height: 34)) // grid: ok pixels of a sample picture
        return context.makeImage()
    }

    static var profilePictures: [String: CGImage] {
        var pictures: [String: CGImage] = [:]
        pictures[AppEntry.iconID(bundleID: edge, profile: work)] = profilePicture(red: 0.16, green: 0.38, blue: 0.72)
        pictures[AppEntry.iconID(bundleID: edge, profile: personal)] = profilePicture(red: 0.85, green: 0.45, blue: 0.2)
        return pictures
    }

    /// A sample wallpaper for Mica in snapshots and the self-test: a blue to
    /// orange sweep with two large shapes, so each part of it looks different.
    /// Choice 1 is another wallpaper (green to pink), for the self-test to change to.
    nonisolated static func wallpaper(_ choice: Int = 0) -> CGImage? {
        let size = CGSize(width: 1440, height: 900)
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        guard let context = CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0,
                                      space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let sweep = CGGradient(colorsSpace: space, colors: (choice == 0
                                        ? [CGColor(red: 0.10, green: 0.25, blue: 0.70, alpha: 1), CGColor(red: 0.10, green: 0.60, blue: 0.65, alpha: 1),
                                           CGColor(red: 0.95, green: 0.55, blue: 0.20, alpha: 1)]
                                        : [CGColor(red: 0.15, green: 0.55, blue: 0.25, alpha: 1), CGColor(red: 0.60, green: 0.75, blue: 0.30, alpha: 1),
                                           CGColor(red: 0.90, green: 0.40, blue: 0.60, alpha: 1)]) as CFArray,
                                     locations: [0, 0.5, 1]) else { return nil }
        context.drawLinearGradient(sweep, start: CGPoint(x: 0, y: size.height), end: CGPoint(x: size.width, y: 0), options: [])
        context.setFillColor(CGColor(red: 0.55, green: 0.20, blue: 0.70, alpha: 1))
        context.fillEllipse(in: CGRect(x: -200, y: -300, width: 800, height: 700)) // grid: ok pixels of a sample picture
        context.setFillColor(CGColor(red: 0.98, green: 0.85, blue: 0.30, alpha: 1))
        context.fillEllipse(in: CGRect(x: 1100, y: 120, width: 420, height: 420)) // grid: ok pixels of a sample picture
        return context.makeImage()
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
    func quit(bundleID: String) { log.append("quit \(bundleID)") }
    func newWindow(of entry: AppEntry) {
        log.append("new window \(entry.id)" + (Click.newWindowTarget(entry).map { " after focus \($0)" } ?? ""))
    }
}
