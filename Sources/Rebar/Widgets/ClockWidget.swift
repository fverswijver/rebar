import AppKit
import SwiftUI
import RebarKit

/// The Clock: the time over the date, and a calendar when clicked.
@Observable
final class ClockWidget: TaskbarWidget {
    let id = "clock"
    let name = "Clock"
    let summary = "The time and date. Click it for a calendar with your events."
    let calendar: CalendarModel
    private(set) var now: Date
    /// How often the clock has updated, for the self-test.
    private(set) var ticks = 0
    @ObservationIgnored private var timer: Task<Void, Never>?
    @ObservationIgnored private var tokens: [NSObjectProtocol] = []

    /// Test runs show one fixed moment, so snapshots do not change by the minute.
    static var sampleNow: Date {
        Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: 15, minute: 15)) ?? Date()
    }

    init() {
        let now = Store.isOverridden ? Self.sampleNow : Date()
        self.now = now
        calendar = CalendarModel(source: Store.isOverridden ? SampleEvents() : EventKitEvents(), today: now)
    }

    var width: CGFloat { Win11.clockWidth }
    var face: AnyView { AnyView(ClockFace(clock: self)) }
    var popup: AnyView? { AnyView(CalendarView(model: calendar)) }
    var permission: WidgetPermission? { calendar.permission }

    var timeText: String { ClockText.time(now, locale: .autoupdatingCurrent, timeZone: .autoupdatingCurrent) }
    var dateText: String { ClockText.date(now, locale: .autoupdatingCurrent, timeZone: .autoupdatingCurrent) }

    func setLive(_ live: Bool) {
        if live { start() } else { stop() }
    }

    func popupChanged(open: Bool) {
        if open { calendar.open(today: now) }
    }

    func tick(at date: Date = Date()) {
        now = date
        calendar.tick(date)
        ticks += 1
    }

    /// One timer that fires when the minute changes, and again after the Mac
    /// wakes or its clock, time zone, or formats change.
    private func start() {
        guard timer == nil, !Store.isOverridden else { return }
        run()
        let restart: @Sendable (Notification) -> Void = { [weak self] _ in
            MainActor.assumeIsolated { self?.run() }
        }
        let center = NotificationCenter.default
        for name in [Notification.Name.NSSystemClockDidChange, .NSSystemTimeZoneDidChange, NSLocale.currentLocaleDidChangeNotification] {
            tokens.append(center.addObserver(forName: name, object: nil, queue: .main, using: restart))
        }
        tokens.append(NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main, using: restart))
    }

    private func run() {
        timer?.cancel()
        tick()
        timer = Task { [weak self] in
            while !Task.isCancelled {
                let wait = ClockText.secondsToNextMinute(Date(), calendar: .current)
                try? await Task.sleep(for: .seconds(wait), tolerance: .milliseconds(100))
                guard !Task.isCancelled else { return }
                self?.tick()
            }
        }
    }

    private func stop() {
        timer?.cancel()
        timer = nil
        tokens.forEach(NotificationCenter.default.removeObserver)
        tokens.forEach(NSWorkspace.shared.notificationCenter.removeObserver)
        tokens = []
    }
}

private struct ClockFace: View {
    @Environment(WidgetStore.self) private var widgets
    let clock: ClockWidget

    var body: some View {
        Button { widgets.toggle(.widget(clock.id)) } label: {
            VStack(alignment: .trailing, spacing: 0) {
                Text(clock.timeText)
                Text(clock.dateText)
            }
            .font(Win11.widgetFont)
            .monospacedDigit()
            .lineLimit(1)
            .padding(.horizontal, Win11.widgetInset)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
            .modifier(HoverFill())
        }
        .buttonStyle(.plain)
        .help("Show the calendar")
        .accessibilityLabel("Clock")
        .accessibilityValue("\(clock.timeText), \(clock.dateText)")
    }
}
