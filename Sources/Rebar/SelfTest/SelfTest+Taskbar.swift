import AppKit
import RebarKit

extension SelfTest {
    /// Taskbar icons, clicks, displays, cover, picker, safe triangle, drag, badges, and browser profiles.
    static func testTaskbar(_ rig: Rig) async {
        let model = rig.model, pins = rig.pins, actions = rig.actions
        let flyout = rig.flyout, taskbar = rig.taskbar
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

        // S-097: Thumbnails stay in creation order across focus and minimize changes.
        let safariShuffled = SeedData.windows.filter { $0.bundleID != SeedData.safari }
            + [SeedData.windows.first { $0.id == 23 }!,
               SeedData.windows.first { $0.id == 21 }!,
               { var w = SeedData.windows.first { $0.id == 22 }!; w.isMinimized = true; return w }()]
        model.apply(windows: safariShuffled, active: SeedData.safari)
        check("focusing a later window or minimizing one keeps thumbnails in creation order",
              model.picker.windows.map(\.id) == [21, 22, 23] && entry(SeedData.safari)?.windows.map(\.id) == [23, 21, 22],
              "\(model.picker.windows.map(\.id))")
        model.apply(windows: SeedData.windows, active: SeedData.safari)

        // S-098: Drag thumbnails sideways to reorder; suppresses click, pauses Peek, holds hover picker.
        if let third = model.picker.windows.last {
            model.picker.hoveredWindow = third.id
            model.picker.drag(third, translation: -2 * Win11.cardWidth, pitch: Win11.cardWidth)
            check("dragging a thumbnail moves it across its neighbors and clears Peek hover",
                  model.picker.windows.map(\.id) == [23, 21, 22]
                  && model.picker.dragging == 23
                  && model.picker.hoveredWindow == nil,
                  "\(model.picker.windows.map(\.id))")
            let countBeforeDragClick = actions.log.count
            model.pick(third)
            check("the mouse-up that ends a thumbnail drag does not focus the window",
                  actions.log.count == countBeforeDragClick && model.picker.open != nil)
            model.picker.endDrag()
            try? await Task.sleep(for: .milliseconds(400))
        }
        // Reorder survives closing, focus changes, and reopening.
        model.picker.close()
        model.apply(windows: safariShuffled, active: SeedData.safari)
        if let app = entry(SeedData.safari) { model.click(app) }
        check("manual thumbnail order survives closing, focus changes, and reopening",
              model.picker.windows.map(\.id) == [23, 21, 22], "\(model.picker.windows.map(\.id))")
        // VoiceOver Move Right / Move Left actions.
        if let first = model.picker.windows.first {
            model.picker.moveWindow(first, by: 1)
            check("VoiceOver Move Right shifts a thumbnail one slot",
                  model.picker.windows.map(\.id) == [21, 23, 22], "\(model.picker.windows.map(\.id))")
            model.picker.moveWindow(first, by: 1)
            check("Move Right again restores [21, 22, 23]",
                  model.picker.windows.map(\.id) == [21, 22, 23], "\(model.picker.windows.map(\.id))")
        }
        model.apply(windows: SeedData.windows, active: SeedData.safari)

        // Unpinned hover picker stays open while a thumbnail drag is active even if pointer leaves.
        model.picker.close()
        if let app = entry(SeedData.safari) {
            model.picker.hover(app, on: model.mainDisplay, true)
            try? await Task.sleep(for: .seconds(0.6))
            model.picker.hover(app, on: model.mainDisplay, false)
            model.picker.hoverPicker(true)
        }
        if let last = model.picker.windows.last {
            model.picker.drag(last, translation: -Win11.cardWidth, pitch: Win11.cardWidth)
            model.picker.hoverPicker(false)
            try? await Task.sleep(for: .seconds(0.4))
            check("an unpinned hover picker stays open while dragging even when the pointer leaves",
                  model.picker.open != nil && model.picker.dragging == 23)
            model.picker.endDrag()
            try? await Task.sleep(for: .seconds(0.4))
            check("releasing a drag outside an unpinned hover picker lets it close cleanly",
                  model.picker.open == nil)
        }
        // Restore Safari's order to [21, 22, 23] for subsequent checks.
        if let app = entry(SeedData.safari) { model.click(app) }
        if let moved = model.picker.windows.first(where: { $0.id == 23 }) {
            model.picker.moveWindow(moved, by: 1)
        }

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
              Minimize.nextWindow(after: 63, in: stack, displays: [])?.id == 31
              && Minimize.nextWindow(after: 63, in: Minimize.ordered(SeedData.profileWindows, by: [63, 61, 31]), displays: []) == nil)
        let coveredStack = Minimize.ordered(SeedData.profileWindows, by: [61, 31])
        let cleanStack = Minimize.ordered(SeedData.profileWindows, by: [31, 61])
        check("z-order check flags when another window of the minimized browser landed ahead of the target app",
              Minimize.obscured(31, by: 6, in: coveredStack, displays: []) && !Minimize.obscured(31, by: 6, in: cleanStack, displays: []))
        let yellow = CGRect(x: 40, y: 14, width: 12, height: 12)
        check("yellow minimize button interception matches only the yellow button and yields to floating windows",
              Minimize.hitsButton(yellow, at: CGPoint(x: 46, y: 20))
              && !Minimize.hitsButton(yellow, at: CGPoint(x: 32, y: 20))
              && Minimize.isButtonCovered(yellow, by: [CGRect(x: 0, y: 0, width: 100, height: 100)])
              && !Minimize.isButtonCovered(yellow, by: [CGRect(x: 200, y: 200, width: 100, height: 100)]))
    }

    /// The version on the System page of Taskbar settings (S-080).
    static func testVersion() {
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

    /// Size, Appearance, Icon size/spacing/lift, stranded windows, and state left for --after-restart.
    static func testSettings(_ rig: Rig) async {
        let model = rig.model, panel = rig.taskbar.mainPanel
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

        // S-099: Thumbnail size defaults to 100%, resizes an open picker at once, and persists.
        check("the Thumbnail size defaults to 100%",
              settings.thumbnailScale == 1.0 && Win11.cardWidth == 208 && Win11.thumbHeight == 116)
        model.apply(windows: SeedData.windows, active: SeedData.safari)
        if let safari = model.entries.first(where: { $0.bundleID == SeedData.safari }) {
            model.click(safari)
            try? await Task.sleep(for: .seconds(0.2))
            let beforeSize = rig.flyout.panel.frame.size
            settings.thumbnailScale = 1.5
            try? await Task.sleep(for: .seconds(0.2))
            let afterSize = rig.flyout.panel.frame.size
            check("changing Thumbnail size resizes an open thumbnail picker at once",
                  beforeSize.height == 180 && afterSize.height == 238 && afterSize.width > beforeSize.width
                  && Win11.thumbHeight == 174,
                  "before:\(beforeSize) after:\(afterSize)")
            model.picker.close()
        }
        settings.thumbnailScale = 1.4

        // Left in the store for the --after-restart run.
        restartPins.forEach(model.pin)
    }
}
