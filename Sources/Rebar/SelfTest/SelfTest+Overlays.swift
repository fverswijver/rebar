import AppKit
import RebarKit

extension SelfTest {
    /// One Rebar overlay at a time: the thumbnail picker, a menu, a widget
    /// popup, and Start. Opening any one closes whichever other is open, and
    /// a hover picker waits while a menu is open.
    static func testOverlays(_ rig: Rig) async {
        let model = rig.model, widgets = rig.widgets, taskbar = rig.taskbar, controller = rig.start, menus = rig.menus
        let switcher = rig.switcher.switcher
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
        let names = ["the picker", "a menu", "a popup", "Start", "the window switcher"]
        let isOpen: [() -> Bool] = [
            { model.picker.open != nil }, { menus.isOpen }, { widgets.popup != nil }, { start.isOpen }, { switcher.isOpen },
        ]
        let open: [() -> Void] = [
            { model.click(app) },
            { menus.open(.taskbar(main), centeredOn: bar.midX, above: bar) },
            { widgets.open(.widget("clock")) },
            { start.open(on: main) },
            { switcher.showImmediately(selected: 1, on: main) },
        ]
        let closeAll = {
            model.picker.close(); menus.close(); widgets.close(); start.close(); switcher.cancel()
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
        // Hovering an app icon while the window switcher is open does not open the picker.
        closeAll()
        await pause()
        switcher.showImmediately(selected: 1, on: main)
        await pause()
        model.picker.hover(app, on: main, true)
        try? await Task.sleep(for: Win11.hoverDelay + .milliseconds(300))
        check("hovering an app icon while the window switcher is open keeps the switcher open",
              switcher.isOpen && model.picker.open == nil)
        model.picker.hover(app, on: main, false)
        closeAll()
        await pause()
    }
}
