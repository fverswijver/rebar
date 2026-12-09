import CoreGraphics
import Foundation

/// The list of widgets placed on the taskbar, left to right, by widget id.
/// The rules know nothing about which widgets exist, so a new widget needs no change here.
public enum WidgetList {
    /// Reads a saved list, dropping ids this version does not know and repeats.
    public static func decode(_ saved: [String], known: [String]) -> [String] {
        var seen = Set<String>()
        return saved.filter { known.contains($0) && seen.insert($0).inserted }
    }

    /// Adds a widget at `index` (the end when nil). A widget is on the taskbar at most once.
    public static func adding(_ id: String, to list: [String], at index: Int? = nil) -> [String] {
        var result = list.filter { $0 != id }
        result.insert(id, at: min(max(index ?? result.count, 0), result.count))
        return result
    }

    public static func removing(_ id: String, from list: [String]) -> [String] {
        list.filter { $0 != id }
    }
}

/// Where the app icons go once widgets take the taskbar's right end.
public enum WidgetLayout {
    /// The left edge of the group of app icons. They stay centered on the
    /// taskbar while they fit beside the widgets, and move left only as far
    /// as needed when they do not.
    public static func iconsLeft(bar: CGFloat, icons: CGFloat, widgets: CGFloat, gap: CGFloat) -> CGFloat {
        let centered = (bar - icons) / 2
        guard widgets > 0 else { return max(centered, 0) }
        let limit = bar - widgets - gap - icons
        return max(min(centered, limit), 0)
    }

    /// The width the app icons may use: all of it, or what the widgets leave.
    public static func roomForIcons(bar: CGFloat, widgets: CGFloat, gap: CGFloat) -> CGFloat {
        widgets > 0 ? max(bar - widgets - 2 * gap, 0) : bar
    }

    /// Where a widget dropped at `x` lands. `widths` are the widgets already
    /// there, left to right; the last one ends at `right`.
    public static func dropIndex(x: CGFloat, widths: [CGFloat], right: CGFloat, gap: CGFloat) -> Int {
        let total = widths.reduce(0, +) + gap * CGFloat(max(widths.count - 1, 0))
        var left = right - total
        for (index, width) in widths.enumerated() {
            if x < left + width / 2 { return index }
            left += width + gap
        }
        return widths.count
    }
}

/// The month grid of the Clock's calendar.
public enum CalendarGrid {
    public struct Day: Equatable, Sendable, Identifiable {
        public let date: Date
        public let number: Int
        /// False for the days of the months before and after that fill the grid.
        public let inMonth: Bool
        public var id: Date { date }
    }

    /// Six weeks of days around the month that contains `month`, starting on
    /// the calendar's first weekday.
    public static func days(for month: Date, calendar: Calendar) -> [Day] {
        guard let start = calendar.dateInterval(of: .month, for: month)?.start else { return [] }
        let weekday = calendar.component(.weekday, from: start)
        let lead = (weekday - calendar.firstWeekday + 7) % 7
        return (0..<42).compactMap { index in
            guard let date = calendar.date(byAdding: .day, value: index - lead, to: start) else { return nil }
            return Day(date: date, number: calendar.component(.day, from: date),
                       inMonth: calendar.isDate(date, equalTo: start, toGranularity: .month))
        }
    }

    /// The short weekday names in the order the grid shows them.
    public static func weekdaySymbols(calendar: Calendar) -> [String] {
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        let first = calendar.firstWeekday - 1
        return Array(symbols[first...] + symbols[..<first])
    }
}

/// The two lines of the Clock widget, in the user's own formats.
/// A calendar event's rules: when it is over, and the link that shows it in the Calendar app.
public enum EventRules {
    /// An event is over once it ends; an all-day event once its last day ends.
    public static func isOver(end: Date, now: Date) -> Bool { end <= now }

    /// The Calendar app's link to one event. A repeating event names its
    /// occurrence by the start, in UTC, so the right one opens.
    public static func link(id: String, start: Date, repeats: Bool) -> URL? {
        guard !id.isEmpty, let path = id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) else { return nil }
        var occurrence = ""
        if repeats {
            let format = DateFormatter()
            format.locale = Locale(identifier: "en_US_POSIX")
            format.timeZone = TimeZone(identifier: "UTC")
            format.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
            occurrence = format.string(from: start) + "/"
        }
        return URL(string: "ical://ekevent/\(occurrence)\(path)?method=show&options=more")
    }
}

public enum ClockText {
    public static func time(_ date: Date, locale: Locale, timeZone: TimeZone) -> String {
        var style = Date.FormatStyle(date: .omitted, time: .shortened)
        style.locale = locale
        style.timeZone = timeZone
        return date.formatted(style)
    }

    public static func date(_ date: Date, locale: Locale, timeZone: TimeZone) -> String {
        var style = Date.FormatStyle(date: .numeric, time: .omitted)
        style.locale = locale
        style.timeZone = timeZone
        return date.formatted(style)
    }

    /// Seconds until the minute changes, so the clock's timer fires once a minute.
    public static func secondsToNextMinute(_ date: Date, calendar: Calendar) -> TimeInterval {
        let seconds = calendar.component(.second, from: date)
        let nanos = calendar.component(.nanosecond, from: date)
        return max(60 - Double(seconds) - Double(nanos) / 1_000_000_000, 0.05)
    }
}

/// What one player reported.
public struct PlayerState: Equatable, Sendable {
    public var bundleID: String
    public var isPlaying: Bool
    public var title: String
    public var artist: String
    public var album: String
    public var duration: TimeInterval
    public var position: TimeInterval
    /// When this player last started, paused, or changed track.
    public var changedAt: Date

    public init(bundleID: String, isPlaying: Bool, title: String = "", artist: String = "", album: String = "",
                duration: TimeInterval = 0, position: TimeInterval = 0, changedAt: Date = .distantPast) {
        self.bundleID = bundleID
        self.isPlaying = isPlaying
        self.title = title
        self.artist = artist
        self.album = album
        self.duration = duration
        self.position = position
        self.changedAt = changedAt
    }

    /// The same track in the same state, whatever the position.
    public func sameTrack(as other: PlayerState) -> Bool {
        bundleID == other.bundleID && isPlaying == other.isPlaying && title == other.title
            && artist == other.artist && album == other.album
    }
}

public enum PlayerPick {
    /// The player the Media widget shows: the one that is playing; when both
    /// or neither play, the one that changed last.
    public static func choose(_ players: [PlayerState]) -> PlayerState? {
        let playing = players.filter(\.isPlaying)
        return (playing.isEmpty ? players : playing).max { $0.changedAt < $1.changedAt }
    }

    /// Parses a player's answer: fields joined by the unit separator, as the
    /// scripts in the app return them. Nil when the player has no track.
    public static func parse(_ text: String, bundleID: String, durationInMilliseconds: Bool) -> PlayerState? {
        let fields = text.components(separatedBy: "\u{1F}")
        guard fields.count >= 6, fields[0] == "playing" || fields[0] == "paused", !fields[1].isEmpty else { return nil }
        func number(_ field: String) -> Double { Double(field.replacingOccurrences(of: ",", with: ".")) ?? 0 }
        let duration = number(fields[4]) / (durationInMilliseconds ? 1000 : 1)
        return PlayerState(bundleID: bundleID, isPlaying: fields[0] == "playing", title: fields[1], artist: fields[2],
                           album: fields[3], duration: duration, position: number(fields[5]))
    }
}

/// Jumping in a track from the Media popup's progress bar.
public enum Seek {
    /// How far one press of Left or Right moves.
    public static let step: TimeInterval = 5

    /// The time at `fraction` of the bar (0 at the left, 1 at the right),
    /// kept inside the track. Nil when the track has no length (a radio stream).
    public static func time(at fraction: Double, duration: TimeInterval) -> TimeInterval? {
        guard duration > 0, fraction.isFinite else { return nil }
        return min(max(fraction, 0), 1) * duration
    }

    /// The time `by` seconds from `position`, kept inside the track; nil without a length.
    public static func time(from position: TimeInterval, by offset: TimeInterval, duration: TimeInterval) -> TimeInterval? {
        guard duration > 0 else { return nil }
        return min(max(position + offset, 0), duration)
    }

    /// Where `time` sits on the bar, 0 to 1; 0 without a length.
    public static func fraction(of time: TimeInterval, duration: TimeInterval) -> Double {
        guard duration > 0 else { return 0 }
        return min(max(time / duration, 0), 1)
    }
}
