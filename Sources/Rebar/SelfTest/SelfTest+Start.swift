import AppKit
import RebarKit

extension SelfTest {
    /// Start: the button, the panel, Pinned, Recommended, All, and the account and power menus.
    static func testStart(_ rig: Rig) async {
        let model = rig.model, actions = rig.actions, widgets = rig.widgets, taskbar = rig.taskbar
        let controller = rig.start
        let start = controller.start, panel = controller.panel, settings = TaskbarSettings.shared
        guard let system = start.system as? RecordingSystemActions, let source = start.source as? SampleStartSource else {
            check("Start runs on sample data in a test run", false)
            return
        }
        let main = model.mainDisplay, bar = taskbar.frame(on: main)
        let mail = "com.apple.mail", notes = "com.apple.Notes", safari = SeedData.safari
        let pause = { try? await Task.sleep(for: .seconds(0.3)) }
        model.apply(windows: SeedData.windows, active: mail)

        check("the Start button is on, and Start is closed", settings.showStartButton && !start.isOpen && !panel.isVisible)
        check("a fresh install's Start has no pins of its own, and no search", start.pinned.isEmpty)
        start.toggle(on: main)
        await pause()
        check("a click on the Start button opens Start just above the taskbar", start.display == main && panel.isVisible
              && panel.frame.minY == bar.maxY + Win11.flyoutGap, "\(panel.frame)")
        check("Start is centered on its display", abs(panel.frame.midX - bar.midX) <= 1 && panel.frame.width == Win11.startWidth)
        check("Start never takes the keyboard from the app in front", !panel.canBecomeKey && !panel.canBecomeMain)
        start.toggle(on: main)
        await pause()
        check("a second click on the Start button closes Start", !start.isOpen && !panel.isVisible)
        start.open(on: main)
        start.wasOpenAtMouseDown = true
        start.close()
        start.toggle(on: main)
        check("the click whose mouse-down closed Start does not open it again", !start.isOpen)

        start.open(on: main)
        if let app = model.entries.first(where: { $0.bundleID == safari }) { model.click(app) }
        await pause()
        check("opening the thumbnail picker closes Start", !start.isOpen && model.picker.open != nil)
        start.open(on: main)
        check("opening Start closes the thumbnail picker", model.picker.open == nil)
        widgets.open(.drawer)
        await pause()
        check("opening a widget popup closes Start", !start.isOpen && widgets.popup == .drawer)
        start.open(on: main)
        check("opening Start closes the widget popup", widgets.popup == nil)
        start.open(on: SeedData.secondDisplay)
        await pause()
        check("Start opens on the display whose Start button was clicked",
              start.display == SeedData.secondDisplay && panel.frame.minY == taskbar.frame(on: SeedData.secondDisplay).maxY + Win11.flyoutGap)
        start.close()

        // Pinned
        start.pin(mail); start.pin(notes); start.pin(mail)
        check("Pin to Start adds an app once, at the end, and saves it",
              start.pinned == [mail, notes] && settings.defaults.stringArray(forKey: "start.pinned") == [mail, notes], "\(start.pinned)")
        check("pinning to Start does not pin to the taskbar", !model.isPinned(mail) && !model.isPinned(notes))
        start.open(on: main)
        start.launch(notes)
        check("a click on a pinned app that is running brings it forward and closes Start",
              actions.log.last == "restore 41" && !start.isOpen, actions.log.last ?? "")
        start.open(on: main)
        start.launch("com.apple.calculator")
        check("a click on a pinned app that is closed opens it", actions.log.last == "open com.apple.calculator" && !start.isOpen)
        start.pin("com.example.gone")
        check("a pinned app that is no longer installed is left out of Pinned", start.shownPinned == [mail, notes])
        start.unpin("com.example.gone")

        start.pin(safari)
        start.drag(safari, translation: CGSize(width: -2 * Win11.startTile.width, height: 0), inside: true, columns: 8, count: 3) // grid: ok a pointer movement
        check("a dragged pinned app moves and the others make room", start.pinned == [safari, mail, notes] && start.dragging == safari)
        let logged = actions.log.count
        start.launch(safari)
        check("the end of a drag in Pinned is not a click", actions.log.count == logged)
        start.endDrag()
        check("the dropped order is saved", settings.defaults.stringArray(forKey: "start.pinned") == [safari, mail, notes])
        try? await Task.sleep(for: .seconds(0.4))
        start.drag(notes, translation: CGSize(width: 0, height: 6 * Win11.startTile.height), inside: false, columns: 8, count: 3) // grid: ok a pointer movement
        start.endDrag()
        check("a drag that ends outside Pinned puts the app back", start.pinned == [safari, mail, notes])
        try? await Task.sleep(for: .seconds(0.4))
        start.unpin(notes)
        check("Unpin from Start removes the app at once and the rest move up", start.shownPinned == [safari, mail])
        start.pin(notes)
        start.showsAllPinned = true
        check("\"Show all\" is kept", settings.defaults.bool(forKey: "start.showAllPinned"))

        // Recommended
        await start.refresh()
        let plan = "/Users/alex/Documents/Quarterly plan.pages"
        check("Recommended shows the recently added apps, then the files opened last",
              start.recommended.map(\.id).prefix(3) == ["app:com.apple.ScriptEditor2", "app:com.apple.Automator", "file:\(plan)"]
              && start.recommended.count == 6, "\(start.recommended.map(\.id))")
        if case .file(let file) = start.recommended[2] {
            start.open(on: main)
            start.open(file)
            check("a click on a recent file opens it and closes Start", system.log.last == "open \(plan)" && !start.isOpen)
            start.reveal(file)
            check("\"Open file location\" shows the file in the Finder", system.log.last == "reveal \(plan)")
            start.remove(file)
            check("\"Remove from list\" takes the file out of Recommended", !start.recommended.contains { $0.id == "file:\(plan)" })
            source.files[0] = RecentFile(path: plan, lastUsed: source.now.addingTimeInterval(60))
            await start.refresh()
            // It was opened a minute after it was removed.
            check("a removed file comes back when it is opened again", start.recommended.contains { $0.id == "file:\(plan)" })
        }
        source.needsFolderAccess = true
        await start.refresh()
        check("until asked, Recommended offers to allow the document folders", start.needsFolderAccess)
        await start.allowFiles()
        check("\"Allow…\" asks macOS once and looks for files again", source.asked == 1 && !start.needsFolderAccess)
        start.open(on: main)
        start.launch("com.apple.Automator")
        check("a click on a recently added app opens it and closes Start", actions.log.last == "open com.apple.Automator" && !start.isOpen)
        settings.showRecommended = false
        await start.refresh()
        check("with Recommended off, Rebar does not look for recent files", start.files.isEmpty && start.recommended.isEmpty)
        settings.showRecommended = true
        await start.refresh()

        // All
        let listed = start.groups.flatMap(\.apps).map(\.bundleID)
        check("All lists every app once, grouped by category", Set(listed).count == listed.count && listed.count == source.library.count
              && start.groups.map(\.name) == ["Productivity", "Creativity", "Entertainment", "Information & reading", "Utilities & tools", "Other"],
              "\(start.groups.map(\.name))")
        start.open(on: main)
        start.scroll(to: .all)
        start.close()
        start.open(on: main)
        check("reopening Start starts at the top", start.scrollPlace == .top)
        start.menu = .view
        start.view = .list
        check("the view of All is kept", settings.defaults.string(forKey: "start.view") == "list")
        start.close()
        check("closing Start closes its menus", start.menu == nil)

        // Account and power
        for command in SystemCommand.allCases {
            start.open(on: main)
            start.toggle(command == .sleep || command == .shutDown || command == .restart ? .power : .account)
            start.run(command)
            try? await Task.sleep(for: .seconds(0.1))
            check("\"\(command.title)\" sends its command and closes Start", system.log.last == command.rawValue && !start.isOpen, system.log.last ?? "")
        }
        system.isAllowed = false
        start.run(.restart)
        try? await Task.sleep(for: .seconds(0.1))
        check("a command macOS refuses is noted for the power menu", start.commandDenied)
        system.isAllowed = true

        // Settings
        start.open(on: main)
        settings.showStartButton = false
        await pause()
        check("turning the Start button off closes Start", !start.isOpen && !panel.isVisible)
        start.toggle(on: main)
        check("with the Start button off, Start does not open", !start.isOpen)
        check("the app icons re-center without the Start button",
              StartLayout.groupWidth(apps: 5, startButton: false, cell: Win11.cell, gap: Win11.iconGap)
              < StartLayout.groupWidth(apps: 5, startButton: true, cell: Win11.cell, gap: Win11.iconGap))
        settings.showStartButton = true
        settings.useWindowsLogo = true
        check("the Windows logo is off until asked for, and is saved", settings.defaults.bool(forKey: "start.windowsLogo"))
        model.apply(windows: SeedData.windows, active: mail)
    }
}
