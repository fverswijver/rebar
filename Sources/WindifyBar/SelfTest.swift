import AppKit
import SwiftData
import WindifyBarKit

/// Self-test for agents: runs the taskbar's real model on sample windows and
/// a test store, prints PASS or FAIL per check, and quits with 0 or 1.
///   APP_STORE=/tmp/WindifyBar-self.store ~/Applications/WindifyBar.app/Contents/MacOS/WindifyBar --selftest
/// (tools/selftest.sh does this.) Clicks are recorded, never sent to real windows.
enum SelfTest {
    static var requested: Bool { CommandLine.arguments.contains("--selftest") }
    /// Read by AppDelegate.applicationWillTerminate.
    static var exitCode: Int32 = 0
    private static var failures = 0
    private static var count = 0
    private static let restartPins = ["com.apple.Notes", "com.apple.finder", "com.apple.mail"]

    static func runIfRequested(model: TaskbarModel, pins: PinStore, flyout: FlyoutController, taskbar: TaskbarController) {
        guard requested else { return }
        // Print each line at once, so a crash keeps the lines before it.
        setvbuf(stdout, nil, _IOLBF, 0)
        guard Store.isOverridden, let actions = model.actions as? RecordingActions else {
            print("SELFTEST refused: set APP_STORE to a file in /tmp")
            finish(code: 1)
            return
        }
        let panel = taskbar.mainPanel
        // Second run of tools/selftest.sh: the pin the first run left must still be there.
        if CommandLine.arguments.contains("--after-restart") {
            check("pinned apps and their order survive a restart", model.pinned == restartPins, "\(model.pinned)")
            check("a pinned app shows after a restart with no windows", model.entries.map(\.bundleID) == restartPins)
            check("the Size is kept after a restart", TaskbarSettings.shared.scale == 1.75, "\(TaskbarSettings.shared.scale)")
            check("the Appearance is kept after a restart", TaskbarSettings.shared.appearance == .dark)
            check("the Icon size is kept after a restart", TaskbarSettings.shared.iconSize == .large && Win11.icon == 36 * 1.75, "\(Win11.icon)")
            check("the taskbar starts at the saved Size", panel?.frame.height == 84, "\(panel?.frame.height ?? 0)")
            check("the taskbar starts with the saved Appearance", panel?.appearance?.name == .darkAqua)
            print(failures == 0 ? "SELFTEST PASS \(count) checks" : "SELFTEST FAIL \(failures) of \(count) checks")
            finish(code: failures == 0 ? 0 : 1)
            return
        }
        Task {
            try? await Task.sleep(for: .seconds(0.5))
            let entry: (String) -> AppEntry? = { id in model.entries.first { $0.bundleID == id } }
            let finder = "com.apple.finder", mail = "com.apple.mail", notes = "com.apple.Notes"

            check("the app has no Dock icon", NSApp.activationPolicy() == .accessory)
            check("the taskbar is on screen", NSApp.windows.contains { $0 is TaskbarPanel && $0.isVisible })
            check("the taskbar cannot take the keyboard", NSApp.windows.first { $0 is TaskbarPanel }?.canBecomeKey == false)

            model.apply(windows: SeedData.windows, active: mail)
            check("eight windows of five apps make five app icons", model.entries.count == 5, "\(model.entries.count)")
            check("three Safari windows share one app icon", entry(SeedData.safari)?.windows.count == 3)

            if let app = entry(finder) { model.click(app) }
            check("a click on an inactive single-window app focuses it", actions.log.last == "focus 11", actions.log.last ?? "")
            if let app = entry(mail) { model.click(app) }
            check("a click on the active app minimizes its window", actions.log.last == "minimize 31", actions.log.last ?? "")
            if let app = entry(notes) { model.click(app) }
            check("a click on a minimized window restores it", actions.log.last == "restore 41", actions.log.last ?? "")

            model.pin(mail)
            check("Pin to taskbar is saved", pins.load() == [mail], "\(pins.load())")
            model.apply(windows: SeedData.windows.filter { $0.bundleID != mail }, active: nil)
            check("a pinned app keeps its app icon when closed", entry(mail)?.isRunning == false)
            if let app = entry(mail) { model.click(app) }
            check("a click on a closed pinned app opens it", actions.log.last == "open \(mail)", actions.log.last ?? "")
            check("the app icon shows as opening", entry(mail)?.isLaunching == true)
            model.apply(windows: SeedData.windows, active: mail)
            check("opening ends when the first window appears", entry(mail)?.isLaunching == false && entry(mail)?.isActive == true)
            model.apply(windows: SeedData.windows.filter { $0.bundleID != mail }, active: nil)
            model.unpin(mail)
            check("Unpin from taskbar removes a closed app's icon at once", entry(mail) == nil && pins.load().isEmpty)

            model.apply(windows: [], active: nil)
            check("with no windows and no pins the taskbar is empty", model.entries.isEmpty)
            // Displays
            let second = SeedData.secondDisplay
            model.apply(windows: SeedData.windows, active: SeedData.safari)
            let there = model.entries(on: second)
            check("a secondary taskbar shows only apps with a window on its display",
                  there.map(\.bundleID) == [SeedData.safari, notes, "com.apple.Terminal"], "\(there.map(\.bundleID))")
            check("its app icons count only that display's windows", there.first?.windows.map(\.id) == [22, 23])
            if let terminal = there.last { model.click(terminal, on: second) }
            check("one window there means a plain click, not the picker", actions.log.last == "focus 52" && model.flyout == nil, actions.log.last ?? "")
            if let safari = there.first { model.click(safari, on: second) }
            check("a secondary taskbar's picker lists only that display's windows", model.flyoutWindows.map(\.id) == [22, 23])
            model.closeFlyout()
            taskbar.showSecondSample()
            check("a second display gets its own taskbar", taskbar.panels.count == 2 && taskbar.panels[second]?.isVisible == true)

            // Thumbnail picker
            model.apply(windows: SeedData.windows, active: SeedData.safari)
            let before = actions.log.count
            if let app = entry(SeedData.safari) { model.click(app) }
            try? await Task.sleep(for: .seconds(0.3))
            check("a click on a multi-window app opens the picker and touches no window",
                  model.flyout?.isPinned == true && actions.log.count == before && flyout.panel.isVisible)
            check("the picker has one thumbnail per window", model.flyoutWindows.map(\.id) == [21, 22, 23])
            model.hoverFlyout(true); model.hoverFlyout(false)
            try? await Task.sleep(for: .seconds(0.5))
            check("a picker opened by a click stays when the pointer leaves", model.flyout != nil)
            if let window = model.flyoutWindows.last { model.pick(window) }
            try? await Task.sleep(for: .seconds(0.2))
            check("a click on a thumbnail focuses that window and closes the picker",
                  actions.log.last == "focus 23" && model.flyout == nil && !flyout.panel.isVisible, actions.log.last ?? "")

            if let app = entry(finder) { model.hover(app, true) }
            check("hover does not open the picker at once", model.flyout == nil)
            try? await Task.sleep(for: .seconds(0.6))
            check("hover opens the picker after a moment", model.flyout?.bundleID == finder && model.flyout?.isPinned == false)
            model.hoveredWindow = 11
            model.middleClick()
            check("a middle-click on a thumbnail closes that window", actions.log.last == "close 11", actions.log.last ?? "")
            model.apply(windows: SeedData.windows.filter { $0.bundleID != finder }, active: SeedData.safari)
            check("the picker closes when its last window is gone", model.flyout == nil)

            model.apply(windows: SeedData.windows, active: SeedData.safari)
            if let app = entry(SeedData.safari) { model.hover(app, true) }
            try? await Task.sleep(for: .seconds(0.6))
            if let app = entry(SeedData.safari) { model.hover(app, false) }
            try? await Task.sleep(for: .seconds(0.4))
            check("a hover picker closes after the pointer leaves", model.flyout == nil)

            if let app = entry(SeedData.safari) { model.click(app, modifiers: .command) }
            check("Command-click goes to the app's next window with no picker", actions.log.last == "focus 23" && model.flyout == nil, actions.log.last ?? "")
            if let app = entry(SeedData.safari) { model.click(app, modifiers: .shift) }
            check("Shift-click asks for a new window", actions.log.last == "new window \(SeedData.safari)", actions.log.last ?? "")

            // Jump menu, drag, badges
            model.closeAll(SeedData.safari)
            check("Close all windows closes each of the app's windows", Array(actions.log.suffix(3)) == ["close 21", "close 22", "close 23"], "\(actions.log.suffix(3))")
            model.pin(mail); model.pin(notes)
            model.apply(windows: SeedData.windows, active: SeedData.safari)
            let names = model.entries.map(\.bundleID)
            if let app = entry(mail), let index = names.firstIndex(of: mail) {
                model.drag(app, translation: -44 * CGFloat(index), pitch: 44)
                check("dragging an app icon moves it and its neighbours make room", model.entries.first?.bundleID == mail && model.dragging == mail)
                model.click(app)
                check("the end of a drag is not a click", actions.log.last == "close 23", actions.log.last ?? "")
                model.endDrag()
            }
            check("a dragged pinned app keeps its place in the saved order", pins.load() == [mail, notes], "\(pins.load())")
            try? await Task.sleep(for: .seconds(0.4))
            model.unpin(mail); model.unpin(notes)
            model.setBadges([mail: "3"])
            check("an app's badge shows on its app icon", model.badges[mail] == "3")
            check("a new badge on a background app asks for attention", model.attention.contains(mail))
            model.apply(windows: SeedData.windows, active: mail)
            check("attention ends when the app becomes active", !model.attention.contains(mail))
            model.setBadges([:])

            let settings = TaskbarSettings.shared
            check("quitting on the last window is on, and Finder is kept running", settings.quitOnLastWindow && settings.keepRunning == ["com.apple.finder"])
            check("the Size defaults to 125%", settings.scale == 1.25 && panel?.frame.height == 60, "\(panel?.frame.height ?? 0)")
            settings.scale = 1.5
            try? await Task.sleep(for: .seconds(0.3))
            check("a new Size resizes the taskbar at once", panel?.frame.height == 72, "\(panel?.frame.height ?? 0)")
            check("the reserved strip follows the Size", ReservedStrip.main.map { $0.display.height - $0.limit } == 72)
            check("the Appearance defaults to System", settings.appearance == .system && panel?.appearance == nil)
            settings.appearance = .dark
            try? await Task.sleep(for: .seconds(0.3))
            check("Dark applies at once", panel?.appearance?.name == .darkAqua)
            check("the Icon size defaults to Medium, 32 pt in a 40 pt cell at 100%", settings.iconSize == .medium && Win11.icon / Win11.scale == 32)
            settings.iconSize = .large
            check("Large makes the app icons 36 pt at 100%", Win11.icon / Win11.scale == 36)
            settings.scale = 1.75
            // Left in the store for the --after-restart run.
            restartPins.forEach(model.pin)

            print(failures == 0 ? "SELFTEST PASS \(count) checks" : "SELFTEST FAIL \(failures) of \(count) checks")
            finish(code: failures == 0 ? 0 : 1)
        }
    }

    private static func check(_ name: String, _ ok: Bool, _ detail: String = "") {
        count += 1
        if !ok { failures += 1 }
        print(ok ? "PASS \(name)" : "FAIL \(name)\(detail.isEmpty ? "" : ": \(detail)")")
    }

    /// Quits through NSApp.terminate, never exit(), and closes sheets first:
    /// an open sheet refuses terminate, and the run would wait forever.
    static func finish(code: Int32) {
        exitCode = code
        for window in NSApp.windows { if let sheet = window.attachedSheet { window.endSheet(sheet) } }
        NSApp.terminate(nil)
    }
}
