import AppKit
import SwiftData
import RebarKit

/// Self-test for agents: runs the taskbar's real model on sample windows and
/// a test store, prints PASS or FAIL per check, and quits with 0 or 1.
///   APP_STORE=/tmp/Rebar-self.store ~/Applications/Rebar.app/Contents/MacOS/Rebar --selftest
/// (tools/selftest.sh does this.) Clicks are recorded, never sent to real windows.
enum SelfTest {
    static var requested: Bool { CommandLine.arguments.contains("--selftest") }
    /// Read by AppDelegate.applicationWillTerminate.
    static var exitCode: Int32 = 0
    private static var failures = 0
    private static var count = 0
    private static let restartPins = ["com.apple.Notes", "com.apple.finder", "com.apple.mail"]
    private static let startPins = ["com.apple.Safari", "com.apple.mail", "com.apple.Notes"]

    static func runIfRequested(model: TaskbarModel, pins: PinStore, flyout: FlyoutController, taskbar: TaskbarController,
                               widgets: WidgetStore, popups: WidgetPopups, start: StartController, menus: MenuController, own: OwnWindows) {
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
            check("the Size is kept after a restart", TaskbarSettings.shared.scale == 1.37, "\(TaskbarSettings.shared.scale)")
            check("the Appearance is kept after a restart", TaskbarSettings.shared.appearance == .dark)
            check("the Icon size is kept after a restart", TaskbarSettings.shared.iconPoints == 35 && Win11.icon == 35 * 1.37, "\(Win11.icon)")
            check("the Icon spacing and Icon lift are kept after a restart",
                  TaskbarSettings.shared.iconSpacing == 9 && TaskbarSettings.shared.iconLift == 3,
                  "\(TaskbarSettings.shared.iconSpacing) \(TaskbarSettings.shared.iconLift)")
            check("the placed widgets and their order survive a restart", widgets.placed == ["media", "clock"], "\(widgets.placed)")
            check("the apps pinned to Start and their order survive a restart, apart from the taskbar's pins",
                  start.start.pinned == startPins, "\(start.start.pinned)")
            check("the view of All and \"Show all\" survive a restart", start.start.view == .list && start.start.showsAllPinned)
            check("the Windows logo choice survives a restart", TaskbarSettings.shared.useWindowsLogo && TaskbarSettings.shared.showStartButton)
            check("a browser profile keeps its mark color after a restart",
                  TaskbarSettings.shared.profileMarks[SeedData.edge] == [SeedData.work: 0, SeedData.personal: 1],
                  "\(TaskbarSettings.shared.profileMarks)")
            check("the taskbar starts at the saved Size", panel?.frame.height == 66, "\(panel?.frame.height ?? 0)")
            check("the taskbar starts with the saved Appearance", panel?.appearance?.name == .darkAqua)
            check("Transparency effects off and Mica are kept after a restart, and the taskbar starts solid",
                  !TaskbarSettings.shared.transparency.isOn && TaskbarSettings.shared.transparency.kind == .mica
                  && !hasBlur(panel) && wallpaperPart(panel) == nil)
            check("each type's Strength is kept after a restart",
                  TaskbarSettings.shared.transparency.strengths == [.mica: 0.9, .acrylic: 0.25], "\(TaskbarSettings.shared.transparency.strengths)")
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
            check("one window there means a plain click, not the picker", actions.log.last == "focus 52" && model.picker.open == nil, actions.log.last ?? "")
            if let safari = there.first { model.click(safari, on: second) }
            check("a secondary taskbar's picker lists only that display's windows", model.picker.windows.map(\.id) == [22, 23])
            model.picker.close()
            taskbar.showSecondSample()
            check("a second display gets its own taskbar", taskbar.panels.count == 2 && taskbar.panels[second]?.isVisible == true)

            // A window covering a display, such as a video full screen (S-077)
            let mainFrame = SeedData.displays[0].frame
            let video = Cover.Window(app: 101, frame: mainFrame)
            let browser = Cover.Window(app: 102, frame: CGRect(x: 100, y: 100, width: 800, height: 600))
            model.cover(with: [video, browser])
            try? await Task.sleep(for: .seconds(0.3))
            check("a window covering the main display hides its taskbar and keeps the other",
                  taskbar.panels[SeedData.mainDisplay]?.isVisible == false && taskbar.panels[second]?.isVisible == true)
            model.cover(with: [browser, video])
            try? await Task.sleep(for: .seconds(0.3))
            check("the taskbar shows again when another window comes to the front",
                  taskbar.panels[SeedData.mainDisplay]?.isVisible == true && taskbar.panels[second]?.isVisible == true)
            // A browser full screen keeps its hidden toolbar in a window of its own in front of the video.
            let toolbar = Cover.Window(app: 101, frame: CGRect(x: 0, y: 0, width: mainFrame.width, height: 108))
            model.cover(with: [toolbar, video, browser])
            try? await Task.sleep(for: .seconds(0.3))
            check("the app's own window in front of its full-screen video keeps the taskbar hidden",
                  taskbar.panels[SeedData.mainDisplay]?.isVisible == false)
            model.cover(with: [Cover.Window(app: 101, frame: CGRect(x: 0, y: 25, width: mainFrame.width, height: mainFrame.height - 85)), browser])
            try? await Task.sleep(for: .seconds(0.3))
            check("a window that fills only the area above the taskbar keeps it", taskbar.panels[SeedData.mainDisplay]?.isVisible == true)
            model.cover(with: [video], menuBarHides: [SeedData.mainDisplay])
            check("where the menu bar hides, a window filling the display is taken as zoomed and keeps the taskbar", model.covered.isEmpty)
            model.cover(with: [Cover.Window(app: 101, frame: mainFrame, isFullScreen: true)], menuBarHides: [SeedData.mainDisplay])
            check("a full-screen Space hides the taskbar", model.covered == [SeedData.mainDisplay])
            model.cover(with: [])
            try? await Task.sleep(for: .seconds(0.3))

            // Thumbnail picker
            model.apply(windows: SeedData.windows, active: SeedData.safari)
            let before = actions.log.count
            if let app = entry(SeedData.safari) { model.click(app) }
            try? await Task.sleep(for: .seconds(0.3))
            check("a click on a multi-window app opens the picker and touches no window",
                  model.picker.open?.isPinned == true && actions.log.count == before && flyout.panel.isVisible)
            check("the picker has one thumbnail per window", model.picker.windows.map(\.id) == [21, 22, 23])
            model.picker.hoverPicker(true); model.picker.hoverPicker(false)
            try? await Task.sleep(for: .seconds(0.5))
            check("a picker opened by a click stays when the pointer leaves", model.picker.open != nil)
            if let window = model.picker.windows.last { model.pick(window) }
            try? await Task.sleep(for: .seconds(0.2))
            check("a click on a thumbnail focuses that window and closes the picker",
                  actions.log.last == "focus 23" && model.picker.open == nil && !flyout.panel.isVisible, actions.log.last ?? "")

            if let app = entry(finder) { model.picker.hover(app, on: model.mainDisplay, true) }
            check("hover does not open the picker at once", model.picker.open == nil)
            try? await Task.sleep(for: .seconds(0.6))
            check("hover opens the picker after a moment", model.picker.open?.iconID == finder && model.picker.open?.isPinned == false)
            model.picker.hoveredWindow = 11
            model.middleClick()
            check("a middle-click on a thumbnail closes that window", actions.log.last == "close 11", actions.log.last ?? "")
            model.apply(windows: SeedData.windows.filter { $0.bundleID != finder }, active: SeedData.safari)
            check("the picker closes when its last window is gone", model.picker.open == nil)

            model.apply(windows: SeedData.windows, active: SeedData.safari)
            if let app = entry(SeedData.safari) { model.picker.hover(app, on: model.mainDisplay, true) }
            try? await Task.sleep(for: .seconds(0.6))
            if let app = entry(SeedData.safari) { model.picker.hover(app, on: model.mainDisplay, false) }
            try? await Task.sleep(for: .seconds(0.4))
            check("a hover picker closes after the pointer leaves", model.picker.open == nil)

            // Safe triangle: moving diagonally to the first or last thumbnail (S-091)
            let manySafari = (0..<6).map { i in
                WindowInfo(id: UInt32(200 + i), pid: 2, bundleID: SeedData.safari, title: "Tab \(i + 1)",
                           frame: CGRect(x: 80, y: 80, width: 900, height: 600))
            }
            model.apply(windows: SeedData.windows.filter { $0.bundleID != SeedData.safari } + manySafari, active: SeedData.safari)
            if let safariApp = entry(SeedData.safari), let finderApp = entry(finder), let mailApp = entry(mail) {
                model.picker.hover(safariApp, on: model.mainDisplay, true)
                try? await Task.sleep(for: .seconds(0.6))
                let wide = CGRect(x: 12, y: 72, width: 1200, height: 172)
                model.picker.pickerFrame = wide
                // Diagonal sweep across Finder's icon and the gap over 400 ms (> leaveDelay and aimDwell).
                model.picker.pointerMoved(to: CGPoint(x: 612, y: 30), at: 10.00)
                model.picker.pointerMoved(to: CGPoint(x: 560, y: 38), at: 10.06)
                model.picker.hover(safariApp, on: model.mainDisplay, false)
                model.picker.hover(finderApp, on: model.mainDisplay, true)
                check("crossing a neighbor icon diagonally toward a thumbnail keeps the current picker open",
                      model.picker.open?.iconID == SeedData.safari, model.picker.open?.iconID ?? "nil")
                try? await Task.sleep(for: .seconds(0.12))
                model.picker.pointerMoved(to: CGPoint(x: 420, y: 50), at: 10.18)
                model.picker.hover(finderApp, on: model.mainDisplay, false)
                try? await Task.sleep(for: .seconds(0.14))
                model.picker.pointerMoved(to: CGPoint(x: 240, y: 64), at: 10.32)
                try? await Task.sleep(for: .seconds(0.14))
                check("continuing diagonally across empty space toward the first thumbnail does not close the picker",
                      model.picker.open?.iconID == SeedData.safari, model.picker.open?.iconID ?? "nil")
                try? await Task.sleep(for: .seconds(0.4))
                check("stopping inside the safe triangle over empty space closes the picker after a short dwell",
                      model.picker.open == nil)

                // Reopen Safari, angle into Finder, then stop on Finder: dwell hands off to Finder.
                model.picker.hover(safariApp, on: model.mainDisplay, true)
                try? await Task.sleep(for: .seconds(0.6))
                model.picker.pickerFrame = wide
                model.picker.pointerMoved(to: CGPoint(x: 612, y: 30), at: 20.00)
                model.picker.pointerMoved(to: CGPoint(x: 560, y: 38), at: 20.05)
                model.picker.hover(safariApp, on: model.mainDisplay, false)
                model.picker.hover(finderApp, on: model.mainDisplay, true)
                check("pausing on a neighbor inside the safe triangle holds the picker at first",
                      model.picker.open?.iconID == SeedData.safari)
                try? await Task.sleep(for: .seconds(0.45))
                check("after stopping on that neighbor, the dwell switches to its picker",
                      model.picker.open?.iconID == finder, model.picker.open?.iconID ?? "nil")

                // Horizontal move from Finder to Mail switches at once.
                model.picker.pickerFrame = wide
                model.picker.pointerMoved(to: CGPoint(x: 560, y: 30), at: 30.00)
                model.picker.pointerMoved(to: CGPoint(x: 620, y: 30), at: 30.04)
                model.picker.hover(finderApp, on: model.mainDisplay, false)
                model.picker.hover(mailApp, on: model.mainDisplay, true)
                check("moving horizontally to a neighbor switches the picker at once",
                      model.picker.open?.iconID == mail, model.picker.open?.iconID ?? "nil")
                model.picker.hover(mailApp, on: model.mainDisplay, false)
                model.picker.close()

                // Pinned (clicked) picker is unaffected by pointer movement.
                model.click(safariApp)
                try? await Task.sleep(for: .seconds(0.1))
                model.picker.pointerMoved(to: CGPoint(x: 612, y: 30), at: 40.00)
                model.picker.pointerMoved(to: CGPoint(x: 560, y: 20), at: 40.05)
                model.picker.hover(finderApp, on: model.mainDisplay, true)
                model.picker.hover(finderApp, on: model.mainDisplay, false)
                try? await Task.sleep(for: .seconds(0.45))
                check("a picker opened by a click ignores diagonal or sideways hovers",
                      model.picker.open?.iconID == SeedData.safari && model.picker.open?.isPinned == true)
                model.picker.close()
            }
            model.apply(windows: SeedData.windows, active: SeedData.safari)

            if let app = entry(SeedData.safari) { model.click(app, modifiers: .command) }
            check("Command-click goes to the app's next window with no picker", actions.log.last == "focus 23" && model.picker.open == nil, actions.log.last ?? "")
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

            // Browser profiles
            let edge = SeedData.edge
            let work = AppEntry.iconID(bundleID: edge, profile: SeedData.work)
            let personal = AppEntry.iconID(bundleID: edge, profile: SeedData.personal)
            let icon: (String) -> AppEntry? = { id in model.entries.first { $0.id == id } }
            model.apply(windows: SeedData.profileWindows, active: edge)
            check("Edge windows in two profiles make one app icon per profile",
                  model.entries.filter { $0.bundleID == edge }.map(\.id) == [work, personal], "\(model.entries.map(\.id))")
            check("the active indicator sits on the profile in front, the other profile shows as running",
                  icon(work)?.isActive == true && icon(personal)?.isActive == false && icon(personal)?.isRunning == true)
            if let app = icon(work) { model.click(app) }
            check("a profile's picker lists only that profile's windows", model.picker.windows.map(\.id) == [61, 62], "\(model.picker.windows.map(\.id))")
            model.picker.close()
            if let app = icon(work) { model.click(app, modifiers: .command) }
            check("Command-click cycles only that profile's windows", actions.log.last == "focus 62", actions.log.last ?? "")
            model.closeAll(personal)
            check("Close all windows on a profile closes only that profile's windows", actions.log.last == "close 63" && !actions.log.contains("close 61"), actions.log.last ?? "")
            if let app = icon(personal) { model.click(app, modifiers: .shift) }
            check("Shift-click on a profile asks for a new window after bringing that profile's window forward",
                  actions.log.last == "new window \(personal) after focus 63", actions.log.last ?? "")
            if let app = icon(work) { model.newWindow(app) }
            check("the jump menu's first line does the same for its profile",
                  actions.log.last == "new window \(work) after focus 61", actions.log.last ?? "")
            model.setBadges([edge: "4"])
            check("a browser's badge and attention show on its first profile icon only",
                  icon(work).map { model.showsAppState($0, on: model.mainDisplay) } == true
                  && icon(personal).map { model.showsAppState($0, on: model.mainDisplay) } == false
                  && entry(finder).map { model.showsAppState($0, on: model.mainDisplay) } == true)
            model.setBadges([:])
            model.pin(work)
            let noWork = SeedData.profileWindows.filter { $0.profile != SeedData.work }
            model.apply(windows: noWork, active: "com.apple.finder")
            check("a pinned profile with no window keeps its app icon and its profile mark",
                  icon(work)?.isRunning == false && icon(work)?.isPinned == true && icon(work).flatMap(model.profileMark)?.letter == "W")
            if let app = icon(work) { model.click(app) }
            check("a click on a closed pinned profile opens the browser in that profile",
                  actions.log.last == "open \(edge) in \(SeedData.work)" && icon(work)?.isLaunching == true, actions.log.last ?? "")
            model.apply(windows: SeedData.profileWindows, active: edge)
            check("opening ends when a window of that profile appears", icon(work)?.isLaunching == false && icon(work)?.isRunning == true)
            check("that window alone comes forward, not the browser's other profiles", actions.log.last == "focus 61", actions.log.last ?? "")
            model.apply(windows: SeedData.profileWindows, active: edge)
            check("it comes forward only once", actions.log.filter { $0 == "focus 61" }.count == 1, "\(actions.log.suffix(3))")
            model.unpin(work)
            model.apply(windows: noWork, active: "com.apple.finder")
            check("Unpin from taskbar on a profile unpins only that profile", icon(work) == nil && icon(personal) != nil && !pins.load().contains(work))
            model.pin(edge)
            model.apply(windows: SeedData.profileWindows, active: edge)
            check("a browser pinned before profiles becomes the pin of the profile in front", pins.load() == [work], "\(pins.load())")
            let profileSettings = TaskbarSettings.shared
            check("browser profiles have their own app icons by default", profileSettings.separateProfiles)
            profileSettings.separateProfiles = false
            model.apply(windows: SeedData.profileWindows, active: edge)
            check("with Show browser profiles as separate icons off, a browser's profiles share one app icon",
                  model.entries.filter { $0.bundleID == edge }.count == 1 && icon(edge)?.windows.count == 3 && icon(edge)?.profile == nil)
            check("a pinned profile shows as a pin of its browser, and stays saved as the profile",
                  icon(edge)?.isPinned == true && model.isPinned(edge) && pins.load() == [work], "\(pins.load())")
            check("with it off, no profile button is read", !BrowserProfiles.readsProfiles(of: edge, separate: profileSettings.separateProfiles))
            profileSettings.separateProfiles = true
            model.apply(windows: SeedData.profileWindows, active: edge)
            check("turned on again, profiles have their own icons and the pinned profile is back",
                  icon(work)?.isPinned == true && icon(personal)?.isPinned == false && icon(edge) == nil)
            profileSettings.separateProfiles = false
            model.apply(windows: SeedData.profileWindows, active: edge)
            model.unpin(edge)
            check("with it off, Unpin from taskbar on the browser unpins its profiles", pins.load().isEmpty, "\(pins.load())")
            profileSettings.separateProfiles = true
            model.apply(windows: SeedData.profileWindows, active: edge)
            let workMark = icon(work).flatMap(model.profileMark), personalMark = icon(personal).flatMap(model.profileMark)
            check("each profile icon has a profile mark with its short name and first letter",
                  workMark?.name == "Work" && workMark?.letter == "W" && personalMark?.name == "Personal" && personalMark?.letter == "P",
                  "\(String(describing: workMark)) \(String(describing: personalMark))")
            check("the two profiles' marks have different colors", workMark != nil && workMark?.color != personalMark?.color)
            check("an app's own icon has no profile mark", entry(finder).flatMap(model.profileMark) == nil)
            check("profile marks show letters, not pictures, by default", !profileSettings.profilePictures)
            model.pictures.set(SeedData.profilePictures[work], for: work)
            check("with pictures off, a profile with a picture still shows its letter", icon(work).flatMap(model.profileMark)?.picture == nil)
            profileSettings.profilePictures = true
            check("with pictures on, a profile's mark shows its picture", icon(work).flatMap(model.profileMark)?.picture != nil)
            check("with pictures on, a profile without a picture keeps its letter",
                  icon(personal).flatMap(model.profileMark).map { $0.picture == nil && $0.letter == "P" } == true)
            profileSettings.profilePictures = false
            model.pictures.set(nil, for: work)
            check("the jump menu's first line names the profile",
                  icon(work).map(model.title) == "\(AppCatalog.shared.name(for: edge)) – Work", icon(work).map(model.title) ?? "")
            // Minimizing a browser profile window hands focus to the app behind it, not another profile further back.
            let stack = Minimize.ordered(SeedData.profileWindows, by: [999, 63, 31, 61])
            check("minimizing a profile window behind which another app sits gives that app focus instead of another profile",
                  Minimize.nextWindow(after: 63, in: stack)?.id == 31
                  && Minimize.nextWindow(after: 63, in: Minimize.ordered(SeedData.profileWindows, by: [63, 61, 31])) == nil)
            let coveredStack = Minimize.ordered(SeedData.profileWindows, by: [61, 31])
            let cleanStack = Minimize.ordered(SeedData.profileWindows, by: [31, 61])
            check("z-order check flags when another window of the minimized browser landed ahead of the target app",
                  Minimize.obscured(31, by: 6, in: coveredStack) && !Minimize.obscured(31, by: 6, in: cleanStack))
            let yellow = CGRect(x: 40, y: 14, width: 12, height: 12)
            check("yellow minimize button interception matches only the yellow button and yields to floating windows",
                  Minimize.hitsButton(yellow, at: CGPoint(x: 46, y: 20))
                  && !Minimize.hitsButton(yellow, at: CGPoint(x: 32, y: 20))
                  && Minimize.isButtonCovered(yellow, by: [CGRect(x: 0, y: 0, width: 100, height: 100)])
                  && !Minimize.isButtonCovered(yellow, by: [CGRect(x: 200, y: 200, width: 100, height: 100)]))

            await testWidgets(model: model, actions: actions, widgets: widgets, popups: popups)
            await testStart(model: model, actions: actions, widgets: widgets, taskbar: taskbar, controller: start)
            await testOwnWindows(model: model, actions: actions)
            await testMenus(model: model, actions: actions, widgets: widgets, taskbar: taskbar, menus: menus, own: own)
            await testOverlays(model: model, widgets: widgets, taskbar: taskbar, start: start, menus: menus)
            testVersion()
            await testTransparency(taskbar: taskbar, menus: menus)

            let settings = TaskbarSettings.shared
            check("quitting on the last window is on, and Finder is kept running", settings.quitOnLastWindow && settings.keepRunning == ["com.apple.finder"])
            check("the Size defaults to 125%", settings.scale == 1.25 && panel?.frame.height == 60, "\(panel?.frame.height ?? 0)")
            settings.scale = 1.5
            try? await Task.sleep(for: .seconds(0.3))
            check("a new Size resizes the taskbar at once", panel?.frame.height == 72, "\(panel?.frame.height ?? 0)")
            check("the reserved strip follows the Size", ReservedStrip.main.map { $0.display.height - $0.limit } == 72)
            // S-090: a window left where an unplugged display was comes back on the clicked one.
            if let strip = ReservedStrip.main, let rescue = LiveWindows.rescue {
                let far = CGRect(x: ReservedStrip.all.map(\.display.maxX).max()! + 300, y: 200, width: 800, height: 600)
                let back = Stranded.placed(far, in: rescue.target)
                check("a window beyond every display counts as stranded, and one on the main display does not",
                      Stranded.isStranded(far, areas: rescue.areas)
                      && !Stranded.isStranded(CGRect(x: strip.display.minX + 100, y: strip.top, width: 800, height: 600), areas: rescue.areas))
                check("a stranded window comes back between the menu bar and the taskbar of a display",
                      ReservedStrip.all.contains { $0.area == rescue.target && $0.area.maxY == $0.limit } && rescue.target.contains(back),
                      "\(back) in \(rescue.target)")
            } else {
                check("every display has a usable area for stranded windows", false)
            }
            check("the Appearance defaults to System", settings.appearance == .system && panel?.appearance == nil)
            settings.appearance = .dark
            try? await Task.sleep(for: .seconds(0.3))
            check("Dark applies at once", panel?.appearance?.name == .darkAqua)
            check("the Icon size defaults to 32 pt in a 40 pt cell at 100%", settings.iconPoints == 32 && Win11.icon / Win11.scale == 32)
            settings.iconPoints = 35
            check("a new Icon size applies at once: 35 pt at 100%", Win11.icon / Win11.scale == 35)
            check("the Icon spacing defaults to Windows 11's 4 pt and the Icon lift to 2 pt",
                  settings.iconSpacing == 4 && settings.iconLift == 2 && Win11.iconGap == Win11.cellGap)
            // The largest icon is 38 pt in a 40 pt cell whose bottom 3 pt is the indicator.
            check("with the default Icon lift the largest icon ends above the indicator",
                  (40 + 38) / 2 - settings.iconLift <= 40 - 3)
            settings.iconSpacing = 9
            settings.iconLift = 3
            check("a new Icon spacing and Icon lift apply at once and follow Size",
                  Win11.iconGap == 9 * Win11.scale && Win11.iconLift == 3 * Win11.scale)
            check("a crowded taskbar gives up the extra Icon spacing before its cells shrink",
                  StartLayout.iconGap(room: 480, cells: 10, cell: 40, wanted: 9, least: 4) < 9
                  && StartLayout.iconGap(room: 300, cells: 10, cell: 40, wanted: 9, least: 4) == 4
                  && StartLayout.iconGap(room: 900, cells: 10, cell: 40, wanted: 9, least: 4) == 9)
            // Any point between 100% and 200%, not only the quarters.
            settings.scale = 1.37
            try? await Task.sleep(for: .seconds(0.3))
            check("a Size between the old steps works, and the taskbar's height is whole points", panel?.frame.height == 66, "\(panel?.frame.height ?? 0)")
            // Left in the store for the --after-restart run.
            restartPins.forEach(model.pin)

            print(failures == 0 ? "SELFTEST PASS \(count) checks" : "SELFTEST FAIL \(failures) of \(count) checks")
            finish(code: failures == 0 ? 0 : 1)
        }
    }

    /// Widgets: the drawer, dragging, the Clock and its calendar, and Media.
    /// Taskbar settings and Permissions on the taskbar (S-079).
    private static func testOwnWindows(model: TaskbarModel, actions: RecordingActions) async {
        let own = { model.entries.first { $0.bundleID == OwnWindows.bundleID } }
        let pause = { try? await Task.sleep(for: .seconds(0.8)) }
        model.apply(windows: SeedData.windows, active: SeedData.safari)
        check("with none of its windows open, Rebar has no app icon", own() == nil)
        model.showSettings()
        await pause()
        let settingsWindow = OwnWindows.shown().first
        check("Taskbar settings opens in front of Rebar's other windows and on top of other apps",
              settingsWindow?.isVisible == true && NSApp.orderedWindows.first { !($0 is NSPanel) } === settingsWindow)
        check("while Taskbar settings is open, the taskbar shows Rebar's app icon, last",
              own()?.windows.count == 1 && model.entries.last?.bundleID == OwnWindows.bundleID, "\(model.entries.map(\.bundleID))")
        check("Rebar's app icon comes from the app itself, so it shows without Accessibility",
              own()?.windows.first?.pid == ProcessInfo.processInfo.processIdentifier)
        check("Rebar's app icon is never pinned", !model.isPinned(OwnWindows.bundleID) && !model.pinned.contains(OwnWindows.bundleID))
        model.showSettings()
        await pause()
        check("a second \"Taskbar settings\" brings the open window forward instead of opening another", OwnWindows.shown().count == 1)

        model.apply(windows: SeedData.windows, active: OwnWindows.bundleID)
        check("with Rebar active its app icon is active", own()?.isActive == true)
        let before = actions.log.count
        if let entry = own() { model.click(entry) }
        await pause()
        check("a click on Rebar's active app icon minimizes its window", settingsWindow?.isMiniaturized == true && own()?.windows.first?.isMinimized == true)
        check("Rebar's own windows are never sent to the window scanner's actions", actions.log.count == before, "\(actions.log.suffix(2))")
        model.apply(windows: SeedData.windows, active: SeedData.safari)
        if let entry = own() { model.click(entry) }
        await pause()
        check("a click on Rebar's app icon restores its minimized window", settingsWindow?.isMiniaturized == false && settingsWindow?.isVisible == true)

        model.showPermissions()
        await pause()
        check("with Taskbar settings and Permissions open, Rebar's icon has both windows", own()?.windows.count == 2, "\(own()?.windows.count ?? 0)")
        if let entry = own() { model.click(entry) }
        check("a click on Rebar's icon with two windows opens the thumbnail picker", model.picker.open?.iconID == OwnWindows.bundleID)
        model.picker.close()
        model.closeAll(OwnWindows.bundleID)
        await pause()
        check("closing both windows takes Rebar's app icon off the taskbar", own() == nil && OwnWindows.shown().isEmpty,
              "\(OwnWindows.shown().map(\.title))")
        check("Rebar still has no Dock icon", NSApp.activationPolicy() == .accessory)
    }

    /// Menus drawn like Windows 11 (S-081 to S-085).
    private static func testMenus(model: TaskbarModel, actions: RecordingActions, widgets: WidgetStore, taskbar: TaskbarController,
                                  menus: MenuController, own: OwnWindows) async {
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

    /// The version on the System page of Taskbar settings (S-080).
    /// One Rebar overlay at a time: the thumbnail picker, a menu, a widget
    /// popup, and Start. Opening any one closes whichever other is open, and
    /// a hover picker waits while a menu is open.
    private static func testOverlays(model: TaskbarModel, widgets: WidgetStore, taskbar: TaskbarController,
                                     start controller: StartController, menus: MenuController) async {
        guard let bar = taskbar.mainPanel?.frame else {
            check("the main taskbar exists for the overlay checks", false)
            return
        }
        let start = controller.start, main = model.mainDisplay
        let pause = { try? await Task.sleep(for: .seconds(0.3)) }
        model.apply(windows: SeedData.windows, active: "com.apple.mail")
        let placedBefore = widgets.placed
        widgets.place(["media", "clock"])
        defer { widgets.place(placedBefore) }
        guard let app = model.entries.first(where: { $0.bundleID == SeedData.safari }), app.windows.count > 1 else {
            check("an app icon with two windows exists for the overlay checks", false)
            return
        }
        let names = ["the picker", "a menu", "a popup", "Start"]
        let isOpen: [() -> Bool] = [
            { model.picker.open != nil }, { menus.isOpen }, { widgets.popup != nil }, { start.isOpen },
        ]
        let open: [() -> Void] = [
            { model.click(app) },
            { menus.open(.taskbar(main), centeredOn: bar.midX, above: bar) },
            { widgets.open(.widget("clock")) },
            { start.open(on: main) },
        ]
        let closeAll = {
            model.picker.close(); menus.close(); widgets.close(); start.close()
        }
        for first in names.indices {
            for second in names.indices where second != first {
                closeAll()
                await pause()
                open[first]()
                await pause()
                open[second]()
                await pause()
                let shown = names.indices.filter { isOpen[$0]() }.map { names[$0] }
                check("opening \(names[second]) with \(names[first]) open leaves only \(names[second])",
                      shown == [names[second]], "\(shown)")
            }
        }
        // Hovering an app icon: the picker waits for a menu, and replaces anything else.
        for other in [2, 3] {
            closeAll()
            await pause()
            open[other]()
            await pause()
            model.picker.hover(app, on: main, true)
            try? await Task.sleep(for: Win11.hoverDelay + .milliseconds(300))
            let shown = names.indices.filter { isOpen[$0]() }.map { names[$0] }
            check("hovering an app icon with \(names[other]) open leaves only the picker", shown == ["the picker"], "\(shown)")
            model.picker.hover(app, on: main, false)
        }
        closeAll()
        await pause()
    }

    private static func testVersion() {
        check("the version line reads VERSION and the build number from the Info.plist",
              AppVersion.line(info: ["CFBundleShortVersionString": "0.4.0", "CFBundleVersion": "123"]) == "Version 0.4.0 (123)")
        check("a run without an Info.plist shows \"Development build\"",
              AppVersion.line(info: [:]) == "Development build"
              && AppVersion.line(info: ["CFBundleShortVersionString": "__VERSION__"]) == "Development build")
        let info = Bundle.main.infoDictionary ?? [:]
        let version = info["CFBundleShortVersionString"] as? String ?? ""
        check("the System page shows the running copy's own version", AppVersion.line.contains(version) && !version.isEmpty,
              AppVersion.line)
    }

    private static func testWidgets(model: TaskbarModel, actions: RecordingActions, widgets: WidgetStore, popups: WidgetPopups) async {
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

    /// Start: the button, the panel, Pinned, Recommended, All, and the account and power menus.
    private static func testStart(model: TaskbarModel, actions: RecordingActions, widgets: WidgetStore, taskbar: TaskbarController,
                                  controller: StartController) async {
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

    /// Transparency effects (S-086): on with Acrylic by default, off makes
    /// every surface solid at once. Left off for the --after-restart run.
    private static func testTransparency(taskbar: TaskbarController, menus: MenuController) async {
        let settings = TaskbarSettings.shared
        let panel = taskbar.mainPanel
        // With the Mac's Reduce transparency on, every surface is solid whatever the switch says.
        let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
        if reduced { print("NOTE Reduce transparency is on in System Settings: every surface stays solid") }
        check("Transparency effects start on, with Acrylic", settings.transparency == .standard,
              "\(settings.transparency)")
        check("with Acrylic the taskbar blurs what is behind it", hasBlur(panel) != reduced)
        let bar = panel?.frame ?? .zero
        menus.open(.taskbar(SeedData.mainDisplay), centeredOn: bar.midX, above: bar)
        try? await Task.sleep(for: .seconds(0.3))
        check("with Acrylic a menu blurs what is behind it", hasBlur(menus.panel) != reduced)
        settings.transparency.isOn = false
        try? await Task.sleep(for: .seconds(0.3))
        check("turned off, the taskbar and an open menu turn solid at once", !hasBlur(panel) && !hasBlur(menus.panel))
        check("turned off, the type is kept for turning it on again", settings.transparency.kind == .acrylic)
        check("the switch is saved", settings.defaults.object(forKey: "look.transparency") as? Bool == false
              && settings.defaults.string(forKey: "look.transparencyKind") == "acrylic")

        // S-087 Mica: the wallpaper, never the windows behind.
        settings.transparency = Transparency(isOn: true, kind: .mica)
        for _ in 0..<20 where wallpaperPart(panel) == nil { try? await Task.sleep(for: .seconds(0.1)) }
        let made = Wallpapers.shared.made
        check("with Mica the taskbar shows its display's wallpaper, and nothing behind it",
              (wallpaperPart(panel) != nil && !hasBlur(panel)) != reduced)
        // With Reduce transparency on (as on GitHub's runners) Mica is solid and needs no wallpaper.
        check("the wallpaper is blurred off the main thread", reduced || (made >= 1 && !Wallpapers.shared.madeOnMain), "\(made)")
        if !reduced, let screen = panel?.screen {
            menus.open(.taskbar(SeedData.mainDisplay), centeredOn: bar.midX - 200, above: bar)
            try? await Task.sleep(for: .seconds(0.3))
            let expected = WallpaperLayout.part(of: menus.panel.frame, on: screen.frame)
            let shown = wallpaperPart(menus.panel)
            check("a menu shows the part of the wallpaper behind it", shown.map { close($0, expected) } == true,
                  "\(String(describing: shown)) vs \(expected)")
            menus.close()
            menus.open(.taskbar(SeedData.mainDisplay), centeredOn: bar.midX + 200, above: bar)
            try? await Task.sleep(for: .seconds(0.3))
            check("opened elsewhere, it follows, and no wallpaper is made again",
                  wallpaperPart(menus.panel).map { close($0, WallpaperLayout.part(of: menus.panel.frame, on: screen.frame)) } == true
                  && Wallpapers.shared.made == made, "\(Wallpapers.shared.made)")
        }
        check("Mica is saved", settings.defaults.string(forKey: "look.transparencyKind") == "mica")
        if !reduced { await testWallpaperChanges(panel: panel) }

        // S-088 Strength, per type.
        check("Strength starts at 50% for each type", settings.transparency.strength == 0.5
              && settings.transparency.strengths.isEmpty)
        settings.transparency.strength = 0.9
        settings.transparency.kind = .acrylic
        check("Acrylic keeps its own Strength when Mica's changes", settings.transparency.strength == 0.5)
        settings.transparency.strength = 0.25
        settings.transparency.kind = .mica
        check("switching back to Mica brings back its Strength", settings.transparency.strength == 0.9)
        check("both Strengths are saved", settings.defaults.dictionary(forKey: "look.strengths") as? [String: Double]
              == ["mica": 0.9, "acrylic": 0.25], "\(settings.defaults.dictionary(forKey: "look.strengths") ?? [:])")
        // Acrylic at 100%: the system blur's own fill fades out, so what is behind shows through, blurred.
        settings.transparency.kind = .acrylic
        settings.transparency.strength = 1
        try? await Task.sleep(for: .seconds(0.3))
        if !reduced {
            check("Acrylic at 100% keeps the blur and drops the material's own fill",
                  blur(panel)?.shownFill == 0 && hasBlur(panel), "\(String(describing: blur(panel)?.shownFill))")
            settings.transparency.strength = 0.5
            try? await Task.sleep(for: .seconds(0.3))
            check("Acrylic at 50% keeps the material as macOS draws it", blur(panel)?.shownFill == 1)
        }
        settings.transparency.strength = 0.25
        settings.transparency.kind = .mica
        check("Strength changes only the tint, and a stronger one is thinner",
              Win11.surfaceTint(.mica, .dark, strength: 0.9) != Win11.surfaceTint(.mica, .dark, strength: 0.5)
              && TransparencyKind.mica.tint(dark: true).opacity(strength: 0.9) < TransparencyKind.mica.tint(dark: true).opacity(strength: 0.5))
        settings.transparency.isOn = false
        menus.close()
        // Nothing is read or captured while Mica is not in use.
        let before = Wallpapers.shared.made
        Wallpapers.shared.makeAll()
        NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.activeSpaceDidChangeNotification, object: NSWorkspace.shared)
        try? await Task.sleep(for: .seconds(WallpaperWatch.afterSpaceSwitch + 0.6))
        check("with Mica not in use, no wallpaper is made again", Wallpapers.shared.made == before, "\(Wallpapers.shared.made - before)")
    }

    /// S-089: a new wallpaper, or a Space switch, reaches Mica without a restart.
    private static func testWallpaperChanges(panel: NSWindow?) async {
        let wallpapers = Wallpapers.shared
        let screens = NSScreen.screens.compactMap { screen in screen.displayID.map { ($0, screen) } }
        for (_, screen) in screens { _ = wallpapers.picture(for: screen) }
        for _ in 0..<20 where screens.contains(where: { wallpapers.pictures[$0.0] == nil }) { try? await Task.sleep(for: .seconds(0.1)) }
        guard let main = panel?.screen?.displayID, let old = wallpapers.pictures[main]?.image else {
            check("every display's wallpaper is made", false)
            return
        }
        let others = screens.filter { $0.0 != main }.compactMap { id, _ in wallpapers.pictures[id]?.image.map { (id, $0) } }
        let started = Date()
        wallpapers.sampleChoice[main] = 1
        for _ in 0..<25 where wallpapers.pictures[main]?.image === old { try? await Task.sleep(for: .seconds(0.1)) }
        let new = wallpapers.pictures[main]?.image
        check("a new wallpaper reaches its display's surfaces within two seconds",
              new != nil && new !== old && Date().timeIntervalSince(started) <= 2, "\(Date().timeIntervalSince(started)) s")
        try? await Task.sleep(for: .seconds(0.2))
        check("the taskbar shows the new wallpaper", wallpaperImage(panel) === new)
        check("other displays keep theirs (\(others.count) other display\(others.count == 1 ? "" : "s"))",
              others.allSatisfy { id, image in wallpapers.pictures[id]?.image === image })
        let made = wallpapers.made
        NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.activeSpaceDidChangeNotification, object: NSWorkspace.shared)
        try? await Task.sleep(for: .seconds(WallpaperWatch.afterSpaceSwitch + 0.8))
        check("once a Space switch ends, every display's wallpaper is read again",
              wallpapers.made - made == screens.count, "\(wallpapers.made - made) of \(screens.count)")
        wallpapers.sampleChoice[main] = 0
    }

    /// The picture a window's Mica layer shows.
    private static func wallpaperImage(_ window: NSWindow?) -> CGImage? {
        func search(_ view: NSView) -> CGImage? {
            if view is WallpaperPartView, let contents = view.layer?.contents { return (contents as! CGImage) }
            return view.subviews.lazy.compactMap(search).first
        }
        return window?.contentView.flatMap(search)
    }

    /// The part of its display's wallpaper a window shows with Mica, or nil when it shows none.
    private static func wallpaperPart(_ window: NSWindow?) -> CGRect? {
        func search(_ view: NSView) -> CGRect? {
            if let part = (view as? WallpaperPartView)?.part, view.layer?.contents != nil { return part }
            return view.subviews.lazy.compactMap(search).first
        }
        return window?.contentView.flatMap(search)
    }

    private static func close(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) < 0.001 && abs(a.minY - b.minY) < 0.001 && abs(a.width - b.width) < 0.001 && abs(a.height - b.height) < 0.001
    }

    /// The system blur a window draws, if any.
    private static func blur(_ window: NSWindow?) -> BlurView? {
        func find(_ view: NSView) -> BlurView? {
            if let blur = view as? BlurView { return blur }
            return view.subviews.lazy.compactMap(find).first
        }
        return window?.contentView.flatMap(find)
    }

    /// Whether a window draws a blur of what is behind it.
    private static func hasBlur(_ window: NSWindow?) -> Bool {
        func search(_ view: NSView) -> Bool {
            if let effect = view as? NSVisualEffectView, effect.blendingMode == .behindWindow, !effect.isHidden { return true }
            return view.subviews.contains(where: search)
        }
        return window?.contentView.map(search) ?? false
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
