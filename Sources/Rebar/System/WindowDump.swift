import AppKit
import RebarKit

/// `--windows`: prints what the scanner sees, to check Accessibility from a terminal.
enum WindowDump {
    static let request = Notification.Name("com.verswfi.rebar.windows")
    static let path = URL.cachesDirectory.appending(path: "Rebar/windows.txt").path(percentEncoded: false)

    /// Writes CLI reply data inside a user-only (0700) directory with 0600 permissions.
    nonisolated static func writePrivate(_ text: String, to path: String) {
        let dir = (path as NSString).deletingLastPathComponent
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: dir)
        try? text.write(toFile: path, atomically: true, encoding: .utf8)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: path)
    }

    static func run() {
        setvbuf(stdout, nil, _IOLBF, 0)
        guard AXIsProcessTrusted() else {
            // This process may not look, but the running Rebar may: ask it.
            try? FileManager.default.removeItem(atPath: path)
            DistributedNotificationCenter.default().postNotificationName(request, object: nil, userInfo: nil, deliverImmediately: true)
            for _ in 0..<30 where !FileManager.default.fileExists(atPath: path) { Thread.sleep(forTimeInterval: 0.1) }
            guard let text = try? String(contentsOfFile: path, encoding: .utf8) else {
                print("Accessibility is not allowed for this process, and no running Rebar answered")
                exit(2)
            }
            try? FileManager.default.removeItem(atPath: path)
            print(text)
            exit(0)
        }
        let active = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        WindowScanner().scan(apps: AppRef.running, separateProfiles: TaskbarSettings.shared.separateProfiles) { windows, floating in
            for window in floating {
                print("\(window.bundleID)\t\(window.id)\tfloating, kept clear only\t\(Int(window.frame.width))x\(Int(window.frame.height))")
            }
            for window in windows {
                let state = window.isMinimized ? "minimized" : window.isFullScreen ? "full screen" : "open"
                print("\(window.bundleID)\t\(window.id)\t\(state)\t\(Int(window.frame.width))x\(Int(window.frame.height))")
            }
            let entries = Taskbar.entries(pinned: [], firstSeen: Taskbar.firstSeen(previous: [], windows: windows),
                                          windows: windows, activeBundleID: active)
            print("\(windows.count) windows, \(entries.count) app icons, active: \(active ?? "none")")
            exit(0)
        }
    }
}
