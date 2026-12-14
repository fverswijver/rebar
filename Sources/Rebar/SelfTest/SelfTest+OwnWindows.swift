import AppKit
import RebarKit

extension SelfTest {
    /// Taskbar settings and Permissions on the taskbar (S-079).
    static func testOwnWindows(_ rig: Rig) async {
        let model = rig.model, actions = rig.actions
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
}
