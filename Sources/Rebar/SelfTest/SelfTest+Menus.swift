import AppKit
import RebarKit

extension SelfTest {
    /// Menus drawn like Windows 11 (S-081 to S-085).
    static func testMenus(_ rig: Rig) async {
        let model = rig.model, actions = rig.actions, widgets = rig.widgets, taskbar = rig.taskbar
        let menus = rig.menus, own = rig.own
        guard let bar = taskbar.mainPanel?.frame else {
            check("the main taskbar exists for its menus", false)
            return
        }
        let main = model.mainDisplay
        let titles = { menus.items.compactMap { $0.row?.title } }
        let safari = SeedData.safari, calendar = "com.apple.iCal"
        let pinnedBefore = model.pinned, placedBefore = widgets.placed
        for id in [safari, calendar] where !model.isPinned(id) { model.pin(id) }
        defer { for id in [safari, calendar] where !pinnedBefore.contains(id) { model.unpin(id) } }
        model.apply(windows: SeedData.windows, active: "com.apple.mail")

        // S-081 The taskbar menu
        widgets.place(["media", "clock"])
        widgets.open(.widget("clock"))
        menus.open(.taskbar(main), centeredOn: bar.midX, above: bar)
        check("the taskbar menu has Widgets, Taskbar settings, Permissions, and Quit Rebar",
              titles() == ["Widgets", "Taskbar settings", "Permissions", "Quit Rebar"], "\(titles())")
        check("Quit Rebar sits under a separator", menus.items.dropLast().last.map { if case .separator = $0.kind { true } else { false } } == true)
        check("the taskbar menu opens above the taskbar, inside the display",
              menus.panel.isVisible && menus.panel.frame.minY >= bar.maxY && menus.panel.frame.minX >= bar.minX && menus.panel.frame.maxX <= bar.maxX,
              "\(menus.panel.frame)")
        check("opening a menu closes a widget's popup: one menu or popup at a time", widgets.popup == nil)
        check("the menu panel may take the keyboard, and never makes Rebar active", menus.panel.canBecomeKey && menus.panel.styleMask.contains(.nonactivatingPanel))
        menus.press(.down)
        check("Down highlights the first row", menus.state.highlighted == "widgets", menus.state.highlighted ?? "none")
        menus.press(.up)
        check("Up from the first row wraps to the last, past the separator", menus.state.highlighted == "quit", menus.state.highlighted ?? "none")
        menus.press(.letter("t"))
        check("a letter jumps to the row starting with it", menus.state.highlighted == "settings", menus.state.highlighted ?? "none")
        menus.press(.letter("w"))
        menus.press(.choose)
        check("Return chooses the highlighted row and closes the menu: Widgets opens the drawer", widgets.popup == .drawer && !menus.isOpen)
        widgets.close()
        menus.open(.taskbar(main), centeredOn: bar.midX, above: bar)
        menus.press(.escape)
        check("Escape closes the menu", !menus.isOpen && !menus.panel.isVisible)
        menus.open(.taskbar(main), centeredOn: bar.midX, above: bar)
        menus.open(.taskbar(main), centeredOn: bar.midX, above: bar)
        check("a second right-click on the same place closes the menu", !menus.isOpen)
        menus.open(.taskbar(main), centeredOn: bar.midX, above: bar)
        if let first = model.entries.first(where: \.isRunning) { model.picker.hover(first, on: model.mainDisplay, true) }
        try? await Task.sleep(for: Win11.hoverDelay + .milliseconds(200))
        check("while a menu is open, hovering an app icon opens no thumbnail picker", model.picker.open == nil)
        if let first = model.entries.first(where: \.isRunning) { model.picker.hover(first, on: model.mainDisplay, false) }
        model.cover(with: [Cover.Window(app: 101, frame: SeedData.displays[0].frame)])
        try? await Task.sleep(for: .seconds(0.3))
        check("the menu closes when the taskbar hides for a full-screen window", !menus.isOpen)
        model.cover(with: [])
        try? await Task.sleep(for: .seconds(0.3))

        // S-082 The jump list
        menus.open(.app(safari, main), centeredOn: bar.midX, above: bar)
        let name = AppCatalog.shared.name(for: safari)
        check("a running pinned app's jump list ends with its name, Unpin from taskbar, and Close all windows",
              Array(titles().suffix(3)) == [name, "Unpin from taskbar", "Close all windows"], "\(titles())")
        let logged = actions.log.count
        menus.choose("app")
        check("a click on the app's name opens its second menu, and opens no app",
              menus.isOpen && menus.moreOwner == "app" && menus.state.inMore && actions.log.count == logged)
        check("the second menu starts with New window", menus.more.first?.row?.title == "New window")
        menus.choose("newWindow")
        check("New window opens a new window of a running app", actions.log.last?.hasPrefix("new window \(safari)") == true, actions.log.last ?? "")
        menus.open(.app(safari, main), centeredOn: bar.midX, above: bar)
        menus.hover("app", inMore: false)
        try? await Task.sleep(for: .seconds(Win11.menuMoreDelay + 0.2))
        check("resting the pointer on the app's name opens its second menu", menus.moreOwner == "app")
        menus.hover("pin", inMore: false)
        try? await Task.sleep(for: .seconds(Win11.menuMoreDelay + 0.2))
        check("resting on another row closes it again", menus.moreOwner == nil && menus.isOpen)
        menus.hover("app", inMore: false)
        menus.hover("pin", inMore: false)
        try? await Task.sleep(for: .seconds(Win11.menuMoreDelay + 0.2))
        check("passing quickly over the app's name opens nothing", menus.moreOwner == nil)
        menus.state.highlighted = "app"
        menus.press(.choose)
        check("Return on the app's name opens its second menu too", menus.moreOwner == "app" && menus.isOpen)
        menus.close()
        menus.open(.app(calendar, main), centeredOn: bar.midX, above: bar)
        check("a closed pinned app's jump list has its name and Unpin from taskbar only",
              titles() == [AppCatalog.shared.name(for: calendar), "Unpin from taskbar"], "\(titles())")
        menus.choose("app")
        check("a closed app's second menu starts with Open", menus.more.first?.row?.title == "Open")
        menus.choose("open")
        check("Open opens a closed app", actions.log.last == "open \(calendar)", actions.log.last ?? "")
        menus.open(.app("com.apple.mail", main), centeredOn: bar.midX, above: bar)
        check("an unpinned app with one window: name, Pin to taskbar, Close window, and no Windows section",
              titles() == [AppCatalog.shared.name(for: "com.apple.mail"), "Pin to taskbar", "Close window"], "\(titles())")
        menus.choose("pin")
        check("Pin to taskbar in the jump list pins the app", model.isPinned("com.apple.mail"))
        model.unpin("com.apple.mail")

        // S-083 Windows in the jump list
        var windows = SeedData.windows
        if let index = windows.firstIndex(where: { $0.id == 22 }) { windows[index].isMinimized = true }
        model.apply(windows: windows, active: "com.apple.mail")
        menus.open(.app(safari, main), centeredOn: bar.midX, above: bar)
        check("an app with several windows lists them under Windows, front to back",
              menus.items.first?.id == "heading/Windows" && Array(titles().prefix(3)) == ["Apple", "Swift.org", windows[3].title], "\(titles())")
        check("a minimized window shows that it is minimized",
              menus.items.first { $0.id == "window/22" }?.row.map { if case .symbol("dock.arrow.down.rectangle") = $0.picture { true } else { false } } == true)
        menus.choose("window/21")
        check("choosing a window focuses it", actions.log.last == "focus 21", actions.log.last ?? "")
        menus.open(.app(safari, main), centeredOn: bar.midX, above: bar)
        menus.choose("window/22")
        check("choosing a minimized window restores it", actions.log.last == "restore 22", actions.log.last ?? "")
        let many = SeedData.windows + (100..<112).map { WindowInfo(id: UInt32($0), pid: 2, bundleID: safari, title: "Page \($0)") }
        model.apply(windows: many, active: "com.apple.mail")
        menus.open(.app(safari, main), centeredOn: bar.midX, above: bar)
        check("at most ten windows show in the jump list", menus.items.count { $0.id.hasPrefix("window/") } == Win11.menuWindows)
        menus.close()
        model.apply(windows: SeedData.windows, active: "com.apple.mail")

        // S-084 Pin to Start and Quit beside the app's name
        menus.open(.app(safari, main), centeredOn: bar.midX, above: bar)
        menus.state.highlighted = "app"
        menus.press(.right)
        let moreTitles = menus.more.compactMap { $0.row?.title }
        check("Right on the app's name opens its second menu with New window, Pin to Start, and Quit",
              menus.moreOwner == "app" && moreTitles.count == 3 && moreTitles.first == "New window" && moreTitles.last == "Quit \(name)"
              && moreTitles[1].hasSuffix("Start"), "\(moreTitles)")
        check("the second menu takes the highlight", menus.state.inMore && menus.state.highlighted == menus.more.first?.id)
        check("the second menu sits beside the first, in the same panel", menus.panel.frame.width > Win11.menuMinWidth * 2, "\(menus.panel.frame)")
        menus.press(.escape)
        check("Escape closes the second menu first", menus.isOpen && menus.moreOwner == nil && menus.state.highlighted == "app")
        menus.rightClick(row: "app")
        check("a right-click on the app's name opens the second menu", menus.moreOwner == "app")
        menus.choose("quitApp")
        check("Quit asks the app to quit", actions.log.last == "quit \(safari)" && !menus.isOpen, actions.log.last ?? "")
        menus.open(.app("com.apple.finder", main), centeredOn: bar.midX, above: bar)
        menus.openMore(for: "app")
        check("Finder has no Quit", !menus.more.contains { $0.id == "quitApp" })
        menus.close()
        TaskbarSettings.shared.showStartButton = false
        menus.open(.app("com.apple.mail", main), centeredOn: bar.midX, above: bar)
        check("without the Start button there is no Pin to Start", menus.items.last { $0.id == "app" }?.row?.more.map(\.id) == ["newWindow", "quitApp"])
        menus.close()
        TaskbarSettings.shared.showStartButton = true

        // Rebar's own app icon (S-082)
        model.showSettings()
        try? await Task.sleep(for: .seconds(0.8))
        menus.open(.app(OwnWindows.bundleID, main), centeredOn: bar.midX, above: bar)
        check("Rebar's own jump list has Rebar and Close window, and no Pin rows", titles() == ["Rebar", "Close window"], "\(titles())")
        menus.openMore(for: "app")
        check("Rebar's second menu has Taskbar settings and Quit Rebar",
              menus.more.compactMap { $0.row?.title } == ["Taskbar settings", "Quit Rebar"], "\(menus.more.compactMap { $0.row?.title })")
        menus.choose("quitApp")
        check("Quit Rebar from its own icon asks Rebar to quit", own.quitAsked)
        model.closeAll(OwnWindows.bundleID)
        try? await Task.sleep(for: .seconds(0.5))

        // S-085 The widget menu
        menus.open(.widget("clock"), centeredOn: bar.maxX - Win11.clockWidth, above: bar)
        check("a widget's menu has Remove from taskbar and Widgets", titles() == ["Remove from taskbar", "Widgets"], "\(titles())")
        menus.choose("remove")
        check("Remove from taskbar in the widget's menu removes the widget", widgets.placed == ["media"] && !menus.isOpen, "\(widgets.placed)")
        widgets.place(placedBefore)
        model.apply(windows: SeedData.windows, active: "com.apple.mail")
    }
}
