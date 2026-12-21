import AppKit
import RebarKit

extension SelfTest {
    static func testAfterRestart(_ rig: Rig) {
        let model = rig.model, widgets = rig.widgets, start = rig.start
        let panel = rig.taskbar.mainPanel
        check("pinned apps and their order survive a restart", model.pinned == restartPins, "\(model.pinned)")
        check("a pinned app shows after a restart with no windows", model.entries.map(\.bundleID) == restartPins)
        check("the Size is kept after a restart", TaskbarSettings.shared.scale == 1.37, "\(TaskbarSettings.shared.scale)")
        check("the Appearance is kept after a restart", TaskbarSettings.shared.appearance == .dark)
        check("the Icon size is kept after a restart", TaskbarSettings.shared.iconPoints == 35 && Win11.icon == 35 * 1.37, "\(Win11.icon)")
        check("the Icon spacing and Icon lift are kept after a restart",
              TaskbarSettings.shared.iconSpacing == 9 && TaskbarSettings.shared.iconLift == 3,
              "\(TaskbarSettings.shared.iconSpacing) \(TaskbarSettings.shared.iconLift)")
        check("the Thumbnail size is kept after a restart",
              TaskbarSettings.shared.thumbnailScale == 1.4,
              "\(TaskbarSettings.shared.thumbnailScale)")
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
        check("window switcher shortcut, display, Thumbnail size, and enabled state survive a restart",
              !TaskbarSettings.shared.switcherEnabled
              && TaskbarSettings.shared.switcherShortcut == SwitcherShortcut(keyCode: 48, modifiers: .command)
              && TaskbarSettings.shared.switcherDisplay == .activeWindow
              && TaskbarSettings.shared.switcherThumbnailScale == 1.35,
              "\(TaskbarSettings.shared.switcherEnabled) \(TaskbarSettings.shared.switcherShortcut) \(TaskbarSettings.shared.switcherDisplay) \(TaskbarSettings.shared.switcherThumbnailScale)")
    }
}
