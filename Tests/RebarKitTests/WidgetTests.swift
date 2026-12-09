import CoreGraphics
import Foundation
import Testing
@testable import RebarKit

@Test("A fresh install has no widgets, and a saved list survives unknown ids and repeats")
func decodesWidgets() {
    let known = ["clock", "media"]
    #expect(WidgetList.decode([], known: known) == [])
    #expect(WidgetList.decode(["media", "weather", "clock", "media"], known: known) == ["media", "clock"])
    // A widget added in a later version is kept once that version knows it.
    #expect(WidgetList.decode(["weather", "clock"], known: known + ["weather"]) == ["weather", "clock"])
}

@Test("Widgets are added once, at a place, and removed")
func editsWidgets() {
    #expect(WidgetList.adding("clock", to: []) == ["clock"])
    #expect(WidgetList.adding("media", to: ["clock"], at: 0) == ["media", "clock"])
    #expect(WidgetList.adding("clock", to: ["clock", "media"], at: 5) == ["media", "clock"])
    #expect(WidgetList.removing("clock", from: ["media", "clock"]) == ["media"])
}

@Test("App icons stay centered while they fit beside the widgets, then move left only as far as needed")
func placesIcons() {
    #expect(WidgetLayout.iconsLeft(bar: 1000, icons: 200, widgets: 0, gap: 8) == 400)
    #expect(WidgetLayout.iconsLeft(bar: 1000, icons: 200, widgets: 300, gap: 8) == 400)
    #expect(WidgetLayout.iconsLeft(bar: 1000, icons: 500, widgets: 300, gap: 8) == 192)
    #expect(WidgetLayout.iconsLeft(bar: 1000, icons: 900, widgets: 300, gap: 8) == 0)
    #expect(WidgetLayout.roomForIcons(bar: 1000, widgets: 300, gap: 8) == 684)
    #expect(WidgetLayout.roomForIcons(bar: 1000, widgets: 0, gap: 8) == 1000)
}

@Test("A dropped widget lands before the first widget whose middle is right of the pointer")
func findsDropPlace() {
    // Two widgets, 100 and 200 wide, ending at 1000: 692...792 and 800...1000.
    #expect(WidgetLayout.dropIndex(x: 700, widths: [100, 200], right: 1000, gap: 8) == 0)
    #expect(WidgetLayout.dropIndex(x: 800, widths: [100, 200], right: 1000, gap: 8) == 1)
    #expect(WidgetLayout.dropIndex(x: 950, widths: [100, 200], right: 1000, gap: 8) == 2)
    #expect(WidgetLayout.dropIndex(x: 10, widths: [], right: 1000, gap: 8) == 0)
}

private func calendar(firstWeekday: Int) -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    calendar.firstWeekday = firstWeekday
    calendar.locale = Locale(identifier: "en_US")
    return calendar
}

private func day(_ year: Int, _ month: Int, _ day: Int, in calendar: Calendar) -> Date {
    calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
}

@Test("The month grid starts on the calendar's first weekday and fills six weeks")
func buildsGrid() {
    let monday = calendar(firstWeekday: 2)
    // 1 December 2026 is a Tuesday.
    let december = CalendarGrid.days(for: day(2026, 12, 7, in: monday), calendar: monday)
    #expect(december.count == 42)
    #expect(december[0].number == 30 && !december[0].inMonth)
    #expect(december[1].number == 1 && december[1].inMonth)
    #expect(december.filter(\.inMonth).count == 31)
    let sunday = calendar(firstWeekday: 1)
    #expect(CalendarGrid.days(for: day(2026, 12, 7, in: sunday), calendar: sunday)[2].number == 1)
    // Leap February: 2028 has 29 days.
    #expect(CalendarGrid.days(for: day(2028, 2, 10, in: monday), calendar: monday).filter(\.inMonth).count == 29)
    #expect(CalendarGrid.weekdaySymbols(calendar: monday) == ["M", "T", "W", "T", "F", "S", "S"])
}

@Test("The clock shows the time and date in the user's formats")
func formatsClock() {
    let utc = TimeZone(identifier: "UTC")!
    let moment = Date(timeIntervalSince1970: 1_796_656_500) // 2026-12-07 15:15 UTC
    #expect(ClockText.time(moment, locale: Locale(identifier: "nl_BE"), timeZone: utc) == "15:15")
    #expect(ClockText.date(moment, locale: Locale(identifier: "nl_BE"), timeZone: utc) == "7/12/2026")
    #expect(ClockText.time(moment, locale: Locale(identifier: "en_US"), timeZone: utc).hasPrefix("3:15"))
    #expect(ClockText.date(moment, locale: Locale(identifier: "en_US"), timeZone: utc) == "12/7/2026")
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = utc
    #expect(ClockText.secondsToNextMinute(moment.addingTimeInterval(20), calendar: calendar) == 40)
}

@Test("The Media widget shows the player that is playing, else the one that changed last")
func picksPlayer() {
    let early = Date(timeIntervalSince1970: 100), late = Date(timeIntervalSince1970: 200)
    let music = PlayerState(bundleID: "music", isPlaying: false, title: "A", changedAt: late)
    let spotify = PlayerState(bundleID: "spotify", isPlaying: true, title: "B", changedAt: early)
    #expect(PlayerPick.choose([music, spotify])?.bundleID == "spotify")
    var both = music
    both.isPlaying = true
    #expect(PlayerPick.choose([both, spotify])?.bundleID == "music")
    var neither = spotify
    neither.isPlaying = false
    #expect(PlayerPick.choose([music, neither])?.bundleID == "music")
    #expect(PlayerPick.choose([]) == nil)
}

@Test("A player's answer is parsed, with Spotify's duration in milliseconds")
func parsesPlayer() {
    let sep = "\u{1F}"
    let music = PlayerPick.parse(["playing", "Song", "Artist", "Album", "215,5", "12.25"].joined(separator: sep), bundleID: "m", durationInMilliseconds: false)
    #expect(music?.isPlaying == true && music?.title == "Song" && music?.duration == 215.5 && music?.position == 12.25)
    let spotify = PlayerPick.parse(["paused", "Song", "Artist", "Album", "215500", "3"].joined(separator: sep), bundleID: "s", durationInMilliseconds: true)
    #expect(spotify?.isPlaying == false && spotify?.duration == 215.5)
    #expect(PlayerPick.parse("stopped", bundleID: "m", durationInMilliseconds: false) == nil)
    #expect(PlayerPick.parse(["playing", "", "", "", "0", "0"].joined(separator: sep), bundleID: "m", durationInMilliseconds: false) == nil)
}

@Test("An event is over once it ends, and an all-day event once its day ends")
func endsEvents() {
    let now = Date(timeIntervalSince1970: 1_000_000)
    #expect(EventRules.isOver(end: now.addingTimeInterval(-60), now: now))
    #expect(EventRules.isOver(end: now, now: now))
    #expect(!EventRules.isOver(end: now.addingTimeInterval(60), now: now))
}

@Test("An event links to the Calendar app, and a repeating one to its occurrence")
func linksEvents() {
    let start = Date(timeIntervalSince1970: 1_796_655_600) // 2026-12-07 15:00 UTC
    #expect(EventRules.link(id: "ABC-123", start: start, repeats: false)?.absoluteString
            == "ical://ekevent/ABC-123?method=show&options=more")
    #expect(EventRules.link(id: "ABC-123", start: start, repeats: true)?.absoluteString
            == "ical://ekevent/20261207T150000Z/ABC-123?method=show&options=more")
    #expect(EventRules.link(id: "", start: start, repeats: false) == nil)
}

@Test("A point on the Media progress bar is a time inside the track; a stream has none")
func seeksInTrack() {
    #expect(Seek.time(at: 0.5, duration: 240) == 120)
    #expect(Seek.time(at: -0.2, duration: 240) == 0)
    #expect(Seek.time(at: 1.4, duration: 240) == 240)
    #expect(Seek.time(at: 0.5, duration: 0) == nil)
    #expect(Seek.time(at: .nan, duration: 240) == nil)
    #expect(Seek.time(from: 100, by: Seek.step, duration: 240) == 105)
    #expect(Seek.time(from: 2, by: -Seek.step, duration: 240) == 0)
    #expect(Seek.time(from: 238, by: Seek.step, duration: 240) == 240)
    #expect(Seek.time(from: 10, by: Seek.step, duration: 0) == nil)
    #expect(Seek.fraction(of: 60, duration: 240) == 0.25)
    #expect(Seek.fraction(of: 60, duration: 0) == 0)
}

@Test("Up and Down move through a menu's rows, skipping headings and separators, and wrap")
func movesThroughMenu() {
    // Heading, row, row, separator, row
    let rows = [false, true, true, false, true]
    #expect(MenuNavigation.next(from: nil, by: 1, selectable: rows) == 1)
    #expect(MenuNavigation.next(from: nil, by: -1, selectable: rows) == 4)
    #expect(MenuNavigation.next(from: 2, by: 1, selectable: rows) == 4)
    #expect(MenuNavigation.next(from: 4, by: 1, selectable: rows) == 1)
    #expect(MenuNavigation.next(from: 1, by: -1, selectable: rows) == 4)
    #expect(MenuNavigation.next(from: nil, by: 1, selectable: [false, false]) == nil)
}

@Test("A letter jumps to the next row starting with it, wrapping, ignoring case")
func jumpsByLetter() {
    let titles: [String?] = [nil, "Widgets", "Taskbar settings", nil, "Quit Rebar", "taskbar"]
    #expect(MenuNavigation.jump(to: "t", titles: titles, from: nil) == 2)
    #expect(MenuNavigation.jump(to: "T", titles: titles, from: 2) == 5)
    #expect(MenuNavigation.jump(to: "t", titles: titles, from: 5) == 2)
    #expect(MenuNavigation.jump(to: "q", titles: titles, from: 1) == 4)
    #expect(MenuNavigation.jump(to: "z", titles: titles, from: 1) == nil)
}

@Test("Letting go of the right button chooses a row only after a hold or a drag")
func releaseChooses() {
    #expect(!MenuNavigation.releaseChooses(held: 0.1, moved: 1))
    #expect(MenuNavigation.releaseChooses(held: 0.5, moved: 0))
    #expect(MenuNavigation.releaseChooses(held: 0.1, moved: 12))
}
