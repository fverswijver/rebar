import AppKit
import EventKit
import SwiftUI
import WindifyBarKit

/// One event on one day.
struct DayEvent: Identifiable, Equatable {
    var id: String
    var title: String
    var start: Date
    var end: Date
    var isAllDay: Bool
    var color: Color
}

enum CalendarAccess {
    case notAsked, allowed, denied
}

/// Where the calendar's events come from: the Mac's calendars, or samples in test runs.
protocol EventSource: AnyObject {
    var access: CalendarAccess { get }
    /// Called when access or the events change.
    var onChange: () -> Void { get set }
    /// Asks macOS for access, or opens System Settings once macOS will not ask again.
    func ask()
    func events(from start: Date, to end: Date) -> [DayEvent]
}

/// The Mac's own calendars, through EventKit.
final class EventKitEvents: EventSource {
    private var store = EKEventStore()
    var onChange: () -> Void = {}
    private var token: NSObjectProtocol?

    init() {
        token = NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.onChange() }
        }
    }

    var access: CalendarAccess {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess: .allowed
        case .notDetermined: .notAsked
        default: .denied
        }
    }

    func ask() {
        guard access == .notAsked else {
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
                NSWorkspace.shared.open(url)
            }
            return
        }
        store.requestFullAccessToEvents { [weak self] _, _ in
            Task { @MainActor in
                // A store made before access was given sees nothing.
                self?.store = EKEventStore()
                self?.onChange()
            }
        }
    }

    func events(from start: Date, to end: Date) -> [DayEvent] {
        guard access == .allowed else { return [] }
        let predicate = store.predicateForEvents(withStart: start, end: end, calendars: nil)
        return store.events(matching: predicate).map { event in
            DayEvent(id: "\(event.eventIdentifier ?? event.title ?? "")-\(event.startDate.timeIntervalSince1970)",
                     title: event.title ?? "", start: event.startDate, end: event.endDate,
                     isAllDay: event.isAllDay, color: Color(nsColor: event.calendar.color))
        }
    }
}

/// Events around the sample day, for snapshots and the self-test.
final class SampleEvents: EventSource {
    var access = CalendarAccess.allowed { didSet { onChange() } }
    var onChange: () -> Void = {}
    private(set) var asked = 0

    func ask() { asked += 1 }

    func events(from start: Date, to end: Date) -> [DayEvent] {
        guard access == .allowed else { return [] }
        let calendar = Calendar.current
        let day = calendar.startOfDay(for: ClockWidget.sampleNow)
        func event(_ id: String, _ title: String, days: Int, hour: Int, minutes: Int, allDay: Bool = false, _ color: Color) -> DayEvent {
            let base = calendar.date(byAdding: .day, value: days, to: day) ?? day
            let start = calendar.date(byAdding: .hour, value: hour, to: base) ?? base
            let end = allDay ? (calendar.date(byAdding: .day, value: 1, to: base) ?? base).addingTimeInterval(-1) : start.addingTimeInterval(Double(minutes) * 60)
            return DayEvent(id: id, title: title, start: allDay ? base : start, end: end, isAllDay: allDay, color: color)
        }
        return [
            event("a", "Review the quarterly plan with the whole team", days: 0, hour: 14, minutes: 60, .blue),
            event("b", "Standup", days: 0, hour: 9, minutes: 15, .green),
            event("c", "Release day", days: 0, hour: 0, minutes: 0, allDay: true, .orange),
            event("d", "Dentist", days: 3, hour: 11, minutes: 30, .red),
            event("e", "Holiday", days: 18, hour: 0, minutes: 0, allDay: true, .purple),
        ].filter { $0.end > start && $0.start < end }
    }
}

/// The calendar popup's state: the month on show, the selected day, and its events.
@Observable
final class CalendarModel {
    private(set) var today: Date
    private(set) var month: Date
    private(set) var selected: Date
    private(set) var access: CalendarAccess
    private var byDay: [Date: [DayEvent]] = [:]
    @ObservationIgnored let source: any EventSource
    private var calendar: Calendar { .current }

    init(source: any EventSource, today: Date) {
        self.source = source
        self.today = today
        month = today
        selected = today
        access = source.access
        source.onChange = { [weak self] in self?.reload() }
    }

    var days: [CalendarGrid.Day] { CalendarGrid.days(for: month, calendar: calendar) }
    var weekdays: [String] { CalendarGrid.weekdaySymbols(calendar: calendar) }
    var showsToday: Bool { calendar.isDate(month, equalTo: today, toGranularity: .month) && calendar.isDate(selected, inSameDayAs: today) }

    func isToday(_ date: Date) -> Bool { calendar.isDate(date, inSameDayAs: today) }
    func isSelected(_ date: Date) -> Bool { calendar.isDate(date, inSameDayAs: selected) }
    func hasEvents(_ date: Date) -> Bool { !(byDay[calendar.startOfDay(for: date)] ?? []).isEmpty }

    /// The selected day's events: all-day first, then by start time.
    var events: [DayEvent] {
        (byDay[calendar.startOfDay(for: selected)] ?? []).sorted {
            $0.isAllDay != $1.isAllDay ? $0.isAllDay : $0.start < $1.start
        }
    }

    /// The popup opens on today, whatever was looked at last time.
    func open(today: Date) {
        self.today = today
        goToday()
    }

    func goToday() {
        month = today
        selected = today
        reload()
    }

    func step(_ months: Int) {
        month = calendar.date(byAdding: .month, value: months, to: month) ?? month
        reload()
    }

    func select(_ date: Date) {
        selected = date
        if !calendar.isDate(date, equalTo: month, toGranularity: .month) {
            month = date
            reload()
        }
    }

    func ask() { source.ask() }

    func reload() {
        access = source.access
        let days = self.days
        guard access == .allowed, let first = days.first?.date, let last = days.last?.date,
              let end = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: last)) else {
            byDay = [:]
            return
        }
        let start = calendar.startOfDay(for: first)
        var next: [Date: [DayEvent]] = [:]
        for event in source.events(from: start, to: end) {
            // An event that spans days shows on each of them.
            var day = max(calendar.startOfDay(for: event.start), start)
            repeat {
                next[day, default: []].append(event)
                day = calendar.date(byAdding: .day, value: 1, to: day) ?? end
            } while day < event.end && day < end
        }
        byDay = next
    }

    var permission: WidgetPermission {
        WidgetPermission(title: "Calendar", symbol: "calendar", allowed: access == .allowed,
                         yes: "The Clock's calendar shows your events.",
                         no: "Not allowed. The Clock's calendar shows the month without your events.",
                         button: access == .notAsked ? "Allow…" : "Open System Settings") { [weak self] in self?.ask() }
    }
}

/// The Calendar: a month grid, and the selected day's events under it.
struct CalendarView: View {
    let model: CalendarModel

    var body: some View {
        VStack(alignment: .leading, spacing: Space.sm) {
            header
            grid
            Divider()
            Text(model.selected.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                .font(.body.weight(.semibold))
            events
        }
        .frame(width: Win11.calendarWidth)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Calendar")
    }

    private var header: some View {
        HStack(spacing: Space.xs) {
            Text(model.month.formatted(.dateTime.month(.wide).year()))
                .font(.headline)
            Spacer()
            Button("Today") { model.goToday() }
                .disabled(model.showsToday)
                .help("Go back to today")
            Button { model.step(-1) } label: { Image(systemName: "chevron.left") }
                .help("Previous month")
                .accessibilityLabel("Previous month")
            Button { model.step(1) } label: { Image(systemName: "chevron.right") }
                .help("Next month")
                .accessibilityLabel("Next month")
        }
    }

    private var grid: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(Array(model.weekdays.enumerated()), id: \.offset) { _, symbol in
                    Text(symbol)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .frame(width: Win11.dayCell, height: Win11.dayRow)
                }
            }
            .accessibilityHidden(true)
            let days = model.days
            ForEach(0..<6, id: \.self) { week in
                HStack(spacing: 0) {
                    ForEach(days[(week * 7)..<min(week * 7 + 7, days.count)]) { day in
                        DayCell(model: model, day: day)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var events: some View {
        if model.access != .allowed {
            VStack(alignment: .leading, spacing: Space.sm) {
                Text("WindifyBar cannot see your calendars, so no events show here.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button(model.access == .notAsked ? "Allow Calendar Access…" : "Open System Settings") { model.ask() }
            }
        } else if model.events.isEmpty {
            Text("No Events")
                .font(.callout)
                .foregroundStyle(.secondary)
                .frame(height: Win11.eventRow)
        } else {
            let all = model.events
            VStack(alignment: .leading, spacing: Space.xs) {
                ForEach(all.prefix(Win11.eventsShown)) { event in
                    EventRow(event: event)
                }
                if all.count > Win11.eventsShown {
                    Text("\(all.count - Win11.eventsShown) more")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

private struct DayCell: View {
    let model: CalendarModel
    let day: CalendarGrid.Day

    var body: some View {
        let today = model.isToday(day.date)
        Button { model.select(day.date) } label: {
            Text("\(day.number)")
                .font(.callout)
                .monospacedDigit()
                .foregroundStyle(today ? AnyShapeStyle(Color(nsColor: .alternateSelectedControlTextColor))
                                 : day.inMonth ? AnyShapeStyle(.primary) : AnyShapeStyle(.tertiary))
                .frame(width: Win11.dayMark, height: Win11.dayMark)
                .background { if today { Circle().fill(.tint) } }
                .overlay { if model.isSelected(day.date) && !today { Circle().strokeBorder(.tint, lineWidth: 2) } }
                .frame(width: Win11.dayCell, height: Win11.dayRow)
                .overlay(alignment: .bottom) {
                    if model.hasEvents(day.date) {
                        Circle().fill(.secondary).frame(width: Win11.eventDot, height: Win11.eventDot)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(day.date.formatted(.dateTime.weekday(.wide).day().month(.wide)))
        .accessibilityValue(model.hasEvents(day.date) ? "has events" : "")
        .accessibilityAddTraits(model.isSelected(day.date) ? .isSelected : [])
    }
}

private struct EventRow: View {
    let event: DayEvent

    private var time: String {
        if event.isAllDay { return "All-day" }
        return "\(event.start.formatted(date: .omitted, time: .shortened)) – \(event.end.formatted(date: .omitted, time: .shortened))"
    }

    var body: some View {
        HStack(spacing: Space.sm) {
            Capsule().fill(event.color).frame(width: Win11.eventBar)
            VStack(alignment: .leading, spacing: 0) {
                Text(event.title).font(.callout).lineLimit(1)
                Text(time).font(.footnote).foregroundStyle(.secondary)
            }
        }
        .frame(height: Win11.eventRow)
        .help(event.title)
        .accessibilityElement(children: .combine)
    }
}
