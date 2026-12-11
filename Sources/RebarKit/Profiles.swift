import CoreGraphics
import Foundation

/// Browsers built on Chromium, which run every profile in one process: all
/// their windows share one bundle ID, whatever profile each belongs to.
public enum BrowserProfiles {
    /// Bundle IDs and the prefixes of their Beta, Dev, and Canary builds.
    /// Installed web apps add `.app.` and an id: each is its own app.
    static let families = [
        "com.microsoft.edgemac", "com.google.Chrome", "com.brave.Browser",
        "com.vivaldi.Vivaldi", "company.thebrowser.Browser", "net.imput.helium",
    ]

    /// Whether the scanner reads a window's profile: only for a browser
    /// with profiles, and only while profiles have their own app icons.
    public static func readsProfiles(of bundleID: String, separate: Bool) -> Bool {
        separate && hasProfiles(bundleID)
    }

    public static func hasProfiles(_ bundleID: String) -> Bool {
        families.contains { bundleID == $0 || bundleID.hasPrefix($0 + ".") && !bundleID.hasPrefix($0 + ".app.") }
    }

    /// The window's profile: the label of its profile button. Chromium names
    /// the button's view class `AvatarToolbarButton` (Edge:
    /// `EdgeAvatarToolbarButton`), whatever the browser's language, so the
    /// class finds it and the label, the user's own profile name, keys it.
    public static func profile(in buttons: [ToolbarButton]) -> String? {
        let button = buttons.first { isProfileButton(classes: $0.classes) }
        guard let label = button?.label.trimmingCharacters(in: .whitespacesAndNewlines), !label.isEmpty else { return nil }
        return label
    }

    public static func isProfileButton(classes: [String]) -> Bool {
        classes.contains { $0.hasSuffix("AvatarToolbarButton") }
    }

    /// How much of the profile button's height its picture fills: Edge draws
    /// a 23 pt picture on a 32 pt button (measured 2026-12-08). A little less,
    /// so no edge of the button's own background shows around the picture.
    public static let pictureShare: CGFloat = 0.69

    /// The square around the profile picture inside the profile button. A
    /// wide button (Chrome shows the profile's name beside the picture) has
    /// the picture at its leading end; a square one has it in the middle.
    public static func pictureRect(in button: CGRect) -> CGRect {
        let side = (button.height * pictureShare).rounded()
        let middle = button.width > button.height * 1.25 ? button.minX + button.height / 2 : button.midX
        return CGRect(x: (middle - side / 2).rounded(), y: (button.midY - side / 2).rounded(), width: side, height: side)
    }

    /// How often Rebar tries to take a profile's picture in one run: a
    /// window may be minimized, or its toolbar not built yet.
    public static let pictureTries = 3

    /// Whether to take this profile's picture now: once per run, so a new
    /// picture in the browser shows after Rebar starts again, and only while
    /// tries are left.
    public static func takesPicture(taken: Bool, tries done: Int) -> Bool {
        !taken && done < pictureTries
    }

    /// How many scans may look for a window's profile. A new window may
    /// not have built its toolbar yet; a window with no toolbar (DevTools,
    /// a pop-up) never will, and is then left as the browser's own.
    public static let tries = 3

    /// Whether a scan should look for this window's profile: a profile once
    /// read is kept until the window closes.
    public static func shouldRead(known: Bool, tries done: Int) -> Bool {
        !known && done < tries
    }

    /// A profile's short name: its button label without the words every
    /// label of the browser shares ("Work Profile" and "Personal Profile"
    /// give "Work" and "Personal", in any language). With one label known
    /// there is nothing to compare, and the whole label stays.
    public static func name(of label: String, among labels: some Collection<String>) -> String {
        let words = label.split(whereSeparator: \.isWhitespace).map(String.init)
        let others = Set(labels).subtracting([label])
        guard !others.isEmpty else { return label }
        let shared = others.reduce(Set(words)) { $0.intersection($1.split(whereSeparator: \.isWhitespace).map(String.init)) }
        let own = words.filter { !shared.contains($0) }
        return own.isEmpty ? label : own.joined(separator: " ")
    }

    /// Where to choose a profile in the browser's menu bar, which has a menu
    /// of its profiles by name ("Personal", "Work"; Profiles in English).
    /// `menus` holds each menu's item titles. An item names the profile when
    /// each of its words is in the profile's button label ("Work" in "Work
    /// Profile"). The menu is the one whose items name the most of the
    /// browser's known profiles, then the shortest one, so no word of any
    /// language picks it.
    public static func menuItem(for label: String, labels: some Collection<String>,
                                menus: [[String]]) -> (menu: Int, item: Int)? {
        func words(_ text: String) -> Set<String> { Set(text.split(whereSeparator: \.isWhitespace).map(String.init)) }
        func names(_ item: String, _ label: String) -> Bool {
            let own = words(item)
            return !own.isEmpty && own.isSubset(of: words(label))
        }
        let known = Set(labels).union([label])
        var best: (menu: Int, item: Int, score: Int, size: Int)?
        for (index, items) in menus.enumerated() {
            let matches = items.indices.filter { names(items[$0], label) }
            guard let item = matches.max(by: { words(items[$0]).count < words(items[$1]).count }) else { continue }
            let score = known.filter { other in items.contains { names($0, other) } }.count
            if best == nil || score > best!.score || score == best!.score && items.count < best!.size {
                best = (index, item, score, items.count)
            }
        }
        return best.map { ($0.menu, $0.item) }
    }

    /// The letter on a profile mark.
    public static func letter(of name: String) -> String {
        name.first.map { String($0).uppercased() } ?? ""
    }

    /// Each profile's mark color, as an index into `colors` colors: saved
    /// colors stay, and a new profile takes the first color none of the
    /// browser's other profiles has.
    public static func marks(for profiles: [String], saved: [String: Int], colors: Int) -> [String: Int] {
        var result = saved
        for profile in profiles where result[profile] == nil {
            let used = Set(result.values)
            result[profile] = (0..<colors).first { !used.contains($0) } ?? result.count % max(colors, 1)
        }
        return result
    }
}

/// A button in a browser window's toolbar, as Accessibility reports it.
public struct ToolbarButton: Equatable, Sendable {
    public var role: String
    /// Chromium's view class names (`AXDOMClassList`).
    public var classes: [String]
    public var label: String

    public init(role: String, classes: [String], label: String) {
        self.role = role
        self.classes = classes
        self.label = label
    }
}
