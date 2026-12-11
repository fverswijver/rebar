import Foundation

/// Hides the Dock while Rebar runs and puts its settings back after.
enum DockHider {
    private static let domain = "com.apple.dock" as CFString

    /// Brings the Dock in line with the setting. Safe to call again and again.
    static func sync() {
        guard !Store.isOverridden else { return }
        let settings = TaskbarSettings.shared
        if settings.hideDock {
            guard settings.savedDock == nil else { return }
            var saved: [String: Any] = [:]
            for key in ["autohide", "autohide-delay"] {
                if let value = CFPreferencesCopyAppValue(key as CFString, domain) { saved[key] = value }
            }
            settings.savedDock = saved
            CFPreferencesSetAppValue("autohide" as CFString, kCFBooleanTrue, domain)
            // With a delay this long the Dock never slides in.
            CFPreferencesSetAppValue("autohide-delay" as CFString, 1000 as CFNumber, domain)
            restartDock()
        } else {
            restore()
        }
    }

    /// Puts back what `sync` changed: on quit, when the setting is turned off,
    /// and on the next launch after a crash.
    static func restore() {
        guard !Store.isOverridden, let saved = TaskbarSettings.shared.savedDock else { return }
        for key in ["autohide", "autohide-delay"] {
            CFPreferencesSetAppValue(key as CFString, saved[key] as CFPropertyList?, domain)
        }
        TaskbarSettings.shared.savedDock = nil
        restartDock()
    }

    private static func restartDock() {
        CFPreferencesAppSynchronize(domain)
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/killall")
        task.arguments = ["Dock"]
        try? task.run()
    }
}
