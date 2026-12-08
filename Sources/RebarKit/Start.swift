import CoreGraphics
import Foundation

/// The apps pinned to Start, in order, by bundle id. Their own list: an app
/// pinned to Start is not pinned to the taskbar, as on Windows.
public enum StartPins {
    /// A fresh install starts with the apps pinned to the taskbar.
    public static func initial(taskbar: [String]) -> [String] {
        var seen = Set<String>()
        return taskbar.filter { seen.insert($0).inserted }
    }

    /// A new pin goes to the end. An app is never pinned twice.
    public static func adding(_ id: String, to list: [String]) -> [String] {
        list.contains(id) ? list : list + [id]
    }

    public static func removing(_ id: String, from list: [String]) -> [String] {
        list.filter { $0 != id }
    }

    /// Puts `id` at `index` and keeps the order of the others.
    public static func moving(_ id: String, to index: Int, in list: [String]) -> [String] {
        guard list.contains(id) else { return list }
        var result = list.filter { $0 != id }
        result.insert(id, at: min(max(index, 0), result.count))
        return result
    }

    /// Pinned apps that are no longer installed are left out.
    public static func shown(_ list: [String], isInstalled: (String) -> Bool) -> [String] {
        list.filter(isInstalled)
    }
}

/// Sizes of Start's grid of pinned apps, and of the taskbar's centered group.
public enum StartLayout {
    /// How many tiles fit in one row of a Start `width` wide.
    public static func columns(width: CGFloat, margin: CGFloat, tile: CGFloat) -> Int {
        max(Int(((width - 2 * margin) / tile).rounded(.down)), 1)
    }

    /// Pinned shows two rows until "Show all".
    public static func collapsedCount(columns: Int, rows: Int = 2) -> Int {
        columns * rows
    }

    public static func needsShowAll(count: Int, columns: Int, rows: Int = 2) -> Bool {
        count > collapsedCount(columns: columns, rows: rows)
    }

    /// Where a tile dragged by `translation` from place `index` would land.
    public static func dropIndex(from index: Int, translation: CGSize, columns: Int, tile: CGSize, count: Int) -> Int {
        guard count > 0, columns > 0 else { return 0 }
        let column = min(max(index % columns + Int((translation.width / tile.width).rounded()), 0), columns - 1)
        let rows = (count + columns - 1) / columns
        let row = min(max(index / columns + Int((translation.height / tile.height).rounded()), 0), rows - 1)
        return min(row * columns + column, count - 1)
    }

    /// The top-left corner of place `index` in the grid.
    public static func origin(of index: Int, columns: Int, tile: CGSize) -> CGPoint {
        CGPoint(x: CGFloat(index % max(columns, 1)) * tile.width, y: CGFloat(index / max(columns, 1)) * tile.height)
    }

    /// The width of the taskbar's centered group: the Start button counts as one more cell.
    public static func groupWidth(apps: Int, startButton: Bool, cell: CGFloat, gap: CGFloat) -> CGFloat {
        let cells = CGFloat(apps + (startButton ? 1 : 0))
        return max(cells * (cell + gap) - gap, 0)
    }

    /// The gap between app icons: the Icon spacing the user chose while full
    /// cells fit in `room` with a gap at each end, and less, down to `least`,
    /// when they do not. Only after that do the cells themselves shrink.
    public static func iconGap(room: CGFloat, cells: Int, cell: CGFloat, wanted: CGFloat, least: CGFloat) -> CGFloat {
        guard cells > 0, wanted > least else { return wanted }
        let fits = (room - CGFloat(cells) * cell) / CGFloat(cells + 1)
        return min(wanted, max(least, fits))
    }
}

/// A file the user opened, for Recommended.
public struct RecentFile: Equatable, Sendable, Identifiable {
    public let path: String
    public let lastUsed: Date
    public var id: String { path }
    public var name: String { (path as NSString).lastPathComponent }

    public init(path: String, lastUsed: Date) {
        self.path = path
        self.lastUsed = lastUsed
    }
}

/// An app on the Mac, for All and for "Recently added".
public struct LibraryApp: Equatable, Sendable, Identifiable {
    public let bundleID: String
    public let name: String
    /// The app's own category, such as "public.app-category.productivity".
    public let category: String?
    /// When the app was added to its Applications folder.
    public let added: Date?
    public var id: String { bundleID }

    public init(bundleID: String, name: String, category: String? = nil, added: Date? = nil) {
        self.bundleID = bundleID
        self.name = name
        self.category = category
        self.added = added
    }
}

/// What Recommended shows: recently added apps, then recently opened files.
public enum Recommended {
    public enum Item: Equatable, Sendable, Identifiable {
        case app(LibraryApp)
        case file(RecentFile)

        public var id: String {
            switch self {
            case .app(let app): "app:\(app.bundleID)"
            case .file(let file): "file:\(file.path)"
            }
        }
    }

    /// Only the user's own documents: no apps, no folders, and nothing
    /// inside Library or a hidden folder.
    public static func isListed(path: String, home: String, isFolder: Bool, isApp: Bool) -> Bool {
        guard !isFolder, !isApp, path.hasPrefix(home + "/") else { return false }
        let parts = path.dropFirst(home.count + 1).split(separator: "/")
        guard let first = parts.first, first != "Library" else { return false }
        return !parts.contains { $0.hasPrefix(".") || $0.hasSuffix(".app") }
    }

    /// Up to `limit` items: at most two apps added in the last seven days,
    /// newest first, then files by when they were last opened. A file the
    /// user removed stays out until it is opened again.
    public static func items(files: [RecentFile], apps: [LibraryApp], removed: [String: Date], now: Date,
                             limit: Int = 6, appLimit: Int = 2, days: Double = 7) -> [Item] {
        let since = now.addingTimeInterval(-days * 86400)
        let fresh = apps
            .filter { ($0.added ?? .distantPast) >= since && ($0.added ?? .distantPast) <= now }
            .sorted { ($0.added ?? .distantPast) > ($1.added ?? .distantPast) }
            .prefix(appLimit)
        var seen = Set<String>()
        let recent = files
            .filter { file in removed[file.path].map { file.lastUsed > $0 } ?? true }
            .sorted { $0.lastUsed > $1.lastUsed }
            .filter { seen.insert($0.path).inserted }
            .prefix(max(limit - fresh.count, 0))
        return fresh.map(Item.app) + recent.map(Item.file)
    }

    /// "Just now", "12m ago", "2h ago", "Yesterday at 14:10", then the date.
    public static func when(_ date: Date, now: Date, calendar: Calendar = .current, locale: Locale = .current) -> String {
        let seconds = now.timeIntervalSince(date)
        if seconds < 60 { return "Just now" }
        if seconds < 3600 { return "\(Int(seconds / 60))m ago" }
        if seconds < 86400 { return "\(Int(seconds / 3600))h ago" }
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.locale = locale
        let yesterday = calendar.date(byAdding: .day, value: -1, to: now).map { calendar.isDate(date, inSameDayAs: $0) } ?? false
        if yesterday {
            formatter.dateStyle = .none
            formatter.timeStyle = .short
            return "Yesterday at \(formatter.string(from: date))"
        }
        formatter.setLocalizedDateFormatFromTemplate(calendar.isDate(date, equalTo: now, toGranularity: .year) ? "MMMd" : "yMMMd")
        return formatter.string(from: date)
    }
}

/// How All groups and sorts every app.
public enum AppLibrary {
    public struct Group: Equatable, Sendable, Identifiable {
        public let name: String
        public let apps: [LibraryApp]
        public var id: String { name }
    }

    public struct LetterSection: Equatable, Sendable, Identifiable {
        public let letter: String
        public let apps: [LibraryApp]
        public var id: String { letter }
    }

    public static let other = "Other"
    /// Windows 11's category names, in its order.
    public static let order = ["Productivity", "Creativity", "Entertainment", "Social", "Games", "Information & reading",
                               "Utilities & tools", "Developer tools", other]

    /// The Windows 11 category for an app's own category.
    public static func category(for raw: String?) -> String {
        guard let raw, raw.hasPrefix("public.app-category.") else { return other }
        let key = String(raw.dropFirst("public.app-category.".count))
        if key.hasSuffix("games") { return "Games" }
        switch key {
        case "productivity", "business", "finance": return "Productivity"
        case "graphics-design", "photography", "video": return "Creativity"
        case "music", "entertainment": return "Entertainment"
        case "social-networking": return "Social"
        case "education", "reference", "books", "news", "weather", "travel", "lifestyle", "healthcare-fitness",
             "medical", "sports", "navigation": return "Information & reading"
        case "utilities": return "Utilities & tools"
        case "developer-tools": return "Developer tools"
        default: return other
        }
    }

    /// Every app once, by bundle id: the first copy found wins.
    public static func unique(_ apps: [LibraryApp]) -> [LibraryApp] {
        var seen = Set<String>()
        return apps.filter { seen.insert($0.bundleID).inserted }
    }

    /// A to Z, the way the Finder sorts names.
    public static func sorted(_ apps: [LibraryApp]) -> [LibraryApp] {
        apps.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// One group per category, in Windows 11's order. Categories with fewer
    /// than `minimum` apps go under Other.
    public static func groups(_ apps: [LibraryApp], minimum: Int = 3) -> [Group] {
        var byName = Dictionary(grouping: sorted(unique(apps))) { category(for: $0.category) }
        for (name, members) in byName where name != other && members.count < minimum {
            byName[other, default: []] += members
            byName[name] = nil
        }
        return order.compactMap { name in
            guard let members = byName[name], !members.isEmpty else { return nil }
            return Group(name: name, apps: sorted(members))
        }
    }

    /// The header an app sorts under: its first letter, or "#" for digits and symbols.
    public static func letter(_ name: String) -> String {
        guard let first = name.trimmingCharacters(in: .whitespaces).first else { return "#" }
        let folded = String(first).folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).uppercased()
        guard let scalar = folded.unicodeScalars.first, CharacterSet.letters.contains(scalar) else { return "#" }
        return folded
    }

    /// Every app under its letter, "#" first.
    public static func sections(_ apps: [LibraryApp]) -> [LetterSection] {
        let byLetter = Dictionary(grouping: sorted(unique(apps))) { letter($0.name) }
        return byLetter.keys.sorted { ($0 == "#" ? "" : $0) < ($1 == "#" ? "" : $1) }
            .map { LetterSection(letter: $0, apps: byLetter[$0] ?? []) }
    }
}
