import Foundation

/// The version of the running copy, from its own Info.plist: `VERSION` and
/// the commit count, as build.sh writes them. A copy built from an older
/// commit shows its own version, not the newest.
enum AppVersion {
    /// "Version 0.4.0 (123)", or "Development build" for a run without an Info.plist.
    static var line: String { line(info: Bundle.main.infoDictionary ?? [:]) }

    static func line(info: [String: Any]) -> String {
        guard let version = info["CFBundleShortVersionString"] as? String, !version.isEmpty,
              !version.hasPrefix("__") else { return "Development build" }
        guard let build = info["CFBundleVersion"] as? String, !build.isEmpty, !build.hasPrefix("__"),
              build != version else { return "Version \(version)" }
        return "Version \(version) (\(build))"
    }

    /// `--version`: prints the line and quits.
    static func run() {
        print("Rebar \(line)")
        exit(0)
    }
}
