import AppKit
import RebarKit

extension SelfTest {
    /// Widgets: the drawer, dragging, the Clock and its calendar, and Media.
    static func testWidgets(_ rig: Rig) async {
        let model = rig.model, actions = rig.actions, widgets = rig.widgets, popups = rig.popups
        guard let clock = widgets.widget(ClockWidget.self), let media = widgets.widget(MediaWidget.self),
              let players = media.source as? SamplePlayers else {
            check("the Clock and Media widgets exist", false)
            return
        }
        let saved = { TaskbarSettings.shared.widgets }
        check("a fresh install has no widgets", widgets.placed.isEmpty && widgets.areaWidth == 0)
        check("the widget drawer lists every widget", widgets.all.map(\.id) == ["clock", "media"])

        widgets.open(.drawer)
        try? await Task.sleep(for: .seconds(0.3))
        check("\"Widgets…\" opens the widget drawer and starts arranging", widgets.arranging && popups.panel.isVisible)
        check("an empty taskbar shows where widgets can be dropped", widgets.areaWidth > 0)

        // Drags are given as pointer positions on screen, as the real gesture gives them.
        let bar = widgets.barFrame()
        let onBar = CGPoint(x: bar.maxX - 20, y: bar.midY)
        widgets.drag(clock.id, to: CGPoint(x: bar.midX, y: bar.maxY + 300))
        check("a widget dragged over the desktop is not on the taskbar yet", widgets.placed.isEmpty)
        widgets.drag(clock.id, to: onBar)
        widgets.endDrag()
        check("dropping a widget on the taskbar adds it and saves it", widgets.placed == [clock.id] && saved() == [clock.id], "\(saved())")
        widgets.drag(media.id, to: CGPoint(x: bar.maxX - Win11.widgetPad - clock.width - 10, y: bar.midY))
        check("the other widgets make room during the drag", widgets.placed == [media.id, clock.id])
        widgets.endDrag()
        check("a widget dropped left of another lands before it", saved() == [media.id, clock.id], "\(saved())")
        widgets.drag(clock.id, to: CGPoint(x: bar.minX + 10, y: bar.midY))
        widgets.endDrag()
        check("dragging a widget sideways saves the new order", saved() == [clock.id, media.id], "\(saved())")
        check("widgets take room at the right end of the taskbar", widgets.areaWidth == clock.width + media.width + Win11.widgetGap + Win11.widgetPad)
        check("secondary taskbars never show widgets", !TaskbarView.showsWidgets(on: SeedData.secondDisplay, main: model.mainDisplay)
              && TaskbarView.showsWidgets(on: model.mainDisplay, main: model.mainDisplay))

        widgets.close()
        try? await Task.sleep(for: .seconds(0.3))
        check("closing the drawer ends arranging", !widgets.arranging && !popups.panel.isVisible)

        widgets.drag(clock.id, to: CGPoint(x: bar.midX, y: bar.maxY + 300))
        check("a widget dragged off the taskbar leaves the list but keeps its drag", widgets.placed == [media.id] && widgets.shown.contains(clock.id))
        widgets.drag(clock.id, to: onBar)
        check("a widget brought back to the taskbar mid-drag stays", widgets.placed == [media.id, clock.id])
        widgets.drag(clock.id, to: CGPoint(x: bar.midX, y: bar.maxY + 300))
        widgets.endDrag()
        check("a widget dropped off the taskbar is removed and the list saved at once", saved() == [media.id] && widgets.shown == [media.id], "\(saved())")
        widgets.remove(media.id)
        check("\"Remove from taskbar\" removes a widget; with none left the taskbar is as before", saved().isEmpty && widgets.areaWidth == 0)
        widgets.place([media.id, clock.id])

        // Clock
        let before = clock.timeText
        clock.tick(at: ClockWidget.sampleNow.addingTimeInterval(60))
        check("the clock's time changes with the minute", clock.timeText != before && clock.ticks == 1, clock.timeText)
        let wait = ClockText.secondsToNextMinute(Date(), calendar: .current)
        check("the clock's timer waits for the next minute", wait > 0 && wait <= 60, "\(wait)")
        clock.tick(at: ClockWidget.sampleNow)

        // Calendar
        widgets.open(.widget(clock.id))
        try? await Task.sleep(for: .seconds(0.3))
        let calendar = clock.calendar
        check("a click on the Clock opens the calendar on today", widgets.popup == .widget(clock.id) && popups.panel.isVisible && calendar.showsToday)
        check("today's events show all-day first, then by time", calendar.events.map(\.title).first == "Release day" && calendar.events.count == 3,
              "\(calendar.events.map(\.title))")
        check("days with events are marked", calendar.days.filter { calendar.hasEvents($0.date) }.count == 3)
        check("today's ended events are dimmed, the rest are not",
              calendar.events.filter(calendar.isOver).map(\.title) == ["Standup"], "\(calendar.events.filter(calendar.isOver).map(\.title))")
        clock.tick(at: ClockWidget.sampleNow.addingTimeInterval(2 * 3600))
        check("an event dims once it ends, while the calendar is open", calendar.events.filter(calendar.isOver).count == 2)
        clock.tick(at: ClockWidget.sampleNow)
        if let review = calendar.events.first(where: { $0.title.hasPrefix("Review") }), let samples = calendar.source as? SampleEvents {
            calendar.show(review)
            check("a click on an event shows it in the Calendar app", samples.shown.last == review.id && review.link?.scheme == "ical",
                  "\(samples.shown) \(review.link?.absoluteString ?? "no link")")
        }
        calendar.step(1)
        check("the next month shows", !calendar.showsToday && calendar.days.filter(\.inMonth).count == 31)
        calendar.goToday()
        check("\"Today\" returns to the current month", calendar.showsToday)
        if let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: ClockWidget.sampleNow) { calendar.select(tomorrow) }
        check("a day without events shows none", calendar.events.isEmpty)
        (calendar.source as? SampleEvents)?.access = .denied
        check("without Calendar access the calendar has no events and says so", calendar.access == .denied && !calendar.hasEvents(ClockWidget.sampleNow)
              && clock.permission?.allowed == false)
        (calendar.source as? SampleEvents)?.access = .allowed
        widgets.close()
        check("closing the calendar leaves no popup", widgets.popup == nil)

        // Media
        await media.refresh()
        check("the Media widget shows the player's track", media.state?.title == SamplePlayers.track.title && media.state?.bundleID == ScriptPlayers.music)
        players.states[0].title = "Another Song"
        try? await Task.sleep(for: .seconds(2.4))
        check("a track change shows within two seconds", media.state?.title == "Another Song", media.state?.title ?? "none")
        media.send(.playPause)
        check("play or pause switches the button at once", media.state?.isPlaying == false)
        try? await Task.sleep(for: .seconds(0.6))
        media.send(.next)
        try? await Task.sleep(for: .seconds(0.6))
        media.send(.previous)
        try? await Task.sleep(for: .seconds(0.6))
        check("each button sends its command to the player on show",
              players.log == ["playPause", "next", "previous"].map { "\($0) \(ScriptPlayers.music)" }, "\(players.log)")
        media.send(.playPause)
        try? await Task.sleep(for: .seconds(0.6))
        check("the progress moves while playing", media.elapsed(at: media.polledAt.addingTimeInterval(10)) > media.elapsed(at: media.polledAt))

        // Dragging the progress bar (S-078)
        players.log = []
        media.held = 30
        check("while the thumb is held the bar shows it, not the playing position",
              media.shownElapsed(at: Date().addingTimeInterval(5)) == 30)
        media.held = 120
        check("moving the thumb sends nothing to the player yet", players.log.isEmpty, "\(players.log)")
        media.seek(to: 120)
        check("letting go jumps the bar to the new time at once", media.held == nil && abs(media.elapsed(at: Date()) - 120) < 1)
        try? await Task.sleep(for: .seconds(0.6))
        check("letting go sends one jump to the player on show", players.log == ["seek 120 \(ScriptPlayers.music)"], "\(players.log)")
        check("after letting go the bar moves on from the new time",
              media.elapsed(at: media.polledAt.addingTimeInterval(10)) > media.elapsed(at: media.polledAt)
              && abs(media.elapsed(at: media.polledAt) - 120) < 2)
        media.skip(by: Seek.step)
        try? await Task.sleep(for: .seconds(0.6))
        check("VoiceOver's adjust action moves five seconds", players.log.last?.hasPrefix("seek 12") == true, players.log.last ?? "")
        let stream = players.states[0]
        players.states[0].duration = 0
        await media.refresh()
        players.log = []
        media.seek(to: 60)
        check("a track with no length cannot be dragged", players.log.isEmpty && Seek.time(at: 0.5, duration: 0) == nil, "\(players.log)")
        players.states[0] = stream
        await media.refresh()
        widgets.open(.widget(media.id))
        try? await Task.sleep(for: .seconds(0.5))
        check("a click on the title opens the Media popup with its artwork", popups.panel.isVisible && media.artwork != nil)
        widgets.close()

        media.openPlayer()
        check("the player's icon opens a closed player", actions.log.last == "open \(ScriptPlayers.music)", actions.log.last ?? "")
        let music = WindowInfo(id: 91, pid: 9, bundleID: ScriptPlayers.music, title: "Music", frame: CGRect(x: 0, y: 0, width: 800, height: 600), isMinimized: true)
        model.apply(windows: SeedData.windows + [music], active: nil)
        media.openPlayer()
        check("the player's icon restores a minimized player", actions.log.last == "restore 91", actions.log.last ?? "")
        var open = music
        open.isMinimized = false
        model.apply(windows: SeedData.windows + [open], active: nil)
        media.openPlayer()
        check("the player's icon focuses an open player", actions.log.last == "focus 91", actions.log.last ?? "")
        model.apply(windows: SeedData.windows, active: "com.apple.mail")

        players.states = []
        await media.refresh()
        check("with no player open the widget is idle and narrower", media.state == nil && !media.hasPlayer && media.width == Win11.mediaWidth(idle: true))
        check("Media stays on the taskbar while idle unless asked to hide", !media.hidesWhenIdle && widgets.visible == [media.id, clock.id])
        media.hidesWhenIdle = true
        check("with the option on, an idle Media widget takes no room", widgets.visible == [clock.id]
              && widgets.areaWidth == clock.width + Win11.widgetPad && widgets.placed == [media.id, clock.id])
        widgets.open(.drawer)
        check("a hidden widget still shows while arranging", widgets.visible == [media.id, clock.id])
        widgets.close()
        players.states = [SamplePlayers.track]
        await media.refresh()
        check("Media comes back when something plays", widgets.visible == [media.id, clock.id])
        players.states = []
        await media.refresh()
        players.isDenied = true
        await media.refresh()
        check("a player without access still shows with the option on", !media.isHidden)
        media.hidesWhenIdle = false
        check("a player Rebar may not control is named", media.denied == ScriptPlayers.music && media.state == nil)
        players.isDenied = false
        players.states = [SamplePlayers.track]
        await media.refresh()
    }
}
