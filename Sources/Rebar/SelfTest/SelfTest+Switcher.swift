import AppKit
import RebarKit

extension SelfTest {
    /// Window switcher: quick-tap bounce, hold-to-show panel, stepping/arrows,
    /// Escape cancel, click-to-switch, minimized restore, display placement,
    /// shortcut settings, and disable toggle (S-092 to S-096).
    static func testSwitcher(_ rig: Rig) async {
        let model = rig.model, actions = rig.actions
        let controller = rig.switcher, switcher = controller.switcher
        let settings = TaskbarSettings.shared

        settings.switcherEnabled = true
        settings.switcherShortcut = .defaultShortcut
        settings.switcherDisplay = .pointer

        // Start from a clean window history so earlier tests do not affect MRU order.
        model.apply(windows: [], active: nil)
        // Seed 8 windows (7 open + 1 minimized id 41) with explicit front-to-back order.
        let windows = SeedData.windows
        model.apply(windows: windows, active: SeedData.safari, order: [21, 31, 11, 22, 23, 51, 52])
        let ordered = model.switcherWindows
        check("switcher orders open windows in MRU order with minimized windows at the end",
              ordered.map(\.id) == [21, 31, 11, 22, 23, 51, 52, 41], "\(ordered.map(\.id))")

        // S-092: Quick-tap switches immediately without showing the panel, and a 2nd tap bounces back.
        switcher.trigger(reverse: false, pointer: CGPoint(x: 100, y: 100))
        check("trigger starts pending without showing the panel yet",
              switcher.phase == .pending && !controller.panel.isVisible)
        switcher.commit()
        check("quick-tap switches to previous window (31) without flashing the panel",
              actions.log.last == "focus 31" && !switcher.isActive && !controller.panel.isVisible,
              actions.log.last ?? "")

        switcher.trigger(reverse: false, pointer: CGPoint(x: 100, y: 100))
        switcher.commit()
        check("immediate second quick-tap bounces back to 21 via optimistic MRU promotion",
              actions.log.last == "focus 21", actions.log.last ?? "")

        // S-093: Holding past the delay shows the panel; stepping, Shift, arrows, Escape, click, minimized restore.
        switcher.trigger(reverse: false, pointer: CGPoint(x: 100, y: 100))
        try? await Task.sleep(for: Win11.switcherDelay + .milliseconds(350))
        check("holding past the delay shows the switcher panel",
              switcher.isOpen && controller.panel.isVisible && switcher.selectedWindow?.id == 31,
              "\(switcher.phase) visible:\(controller.panel.isVisible) sel:\(switcher.selectedWindow?.id ?? 0)")

        switcher.trigger(reverse: false)
        check("pressing the shortcut again steps forward", switcher.selectedWindow?.id == 11)
        switcher.trigger(reverse: true)
        check("Shift + shortcut steps backward", switcher.selectedWindow?.id == 31)
        switcher.move(.right)
        check("Right arrow moves selection forward", switcher.selectedWindow?.id == 11)
        switcher.move(.left)
        check("Left arrow moves selection backward", switcher.selectedWindow?.id == 31)

        // Escape cancels without focusing any window.
        let countBeforeCancel = actions.log.count
        switcher.cancel()
        try? await Task.sleep(for: .milliseconds(200))
        check("Escape cancels without switching windows and hides the panel",
              actions.log.count == countBeforeCancel && !switcher.isOpen && !controller.panel.isVisible)
        // The cards stay in the hidden panel for a fast next open: nothing on them may still act.
        switcher.commit()
        check("a closed switcher has no selected window and ignores a late commit",
              switcher.selectedWindow == nil && actions.log.count == countBeforeCancel)

        // Clicking a minimized card restores it and closes the switcher.
        switcher.showImmediately(selected: 1, on: model.mainDisplay)
        try? await Task.sleep(for: .milliseconds(200))
        if let minimized = switcher.windows.first(where: \.isMinimized) {
            switcher.pick(minimized)
        }
        try? await Task.sleep(for: .milliseconds(200))
        check("clicking a minimized window card restores it and closes the switcher",
              actions.log.last == "restore 41" && !switcher.isOpen && !controller.panel.isVisible,
              actions.log.last ?? "")

        // S-095: Display placement follows Show on (pointer, activeWindow, main).
        settings.switcherDisplay = .pointer
        switcher.showImmediately(selected: 1, pointer: CGPoint(x: 2000, y: 400))
        check("Show on pointer opens on the secondary display when the pointer is there",
              switcher.display == SeedData.secondDisplay, "\(switcher.display)")
        switcher.cancel()

        settings.switcherDisplay = .main
        switcher.showImmediately(selected: 1, pointer: CGPoint(x: 2000, y: 400))
        check("Show on main always opens on the main display",
              switcher.display == SeedData.mainDisplay, "\(switcher.display)")
        switcher.cancel()

        // Active window on secondary display (window 22 is on display 2).
        model.apply(windows: windows, active: SeedData.safari, order: [22, 21, 31, 11, 23, 51, 52])
        settings.switcherDisplay = .activeWindow
        switcher.showImmediately(selected: 1, pointer: CGPoint(x: 100, y: 100))
        check("Show on active window opens on the active window's display",
              switcher.display == SeedData.secondDisplay, "\(switcher.display)")
        switcher.cancel()

        // S-094 & S-096: Custom shortcut, disable toggle, and settings left for restart verification.
        settings.switcherShortcut = SwitcherShortcut(keyCode: 48, modifiers: .command)
        check("custom Command-Tab shortcut formats cleanly",
              KeyLabels.display(settings.switcherShortcut) == "⌘ Tab",
              KeyLabels.display(settings.switcherShortcut))

        // S-100: Switcher Thumbnail size defaults to 100%, resizes the panel independently, and persists.
        // Use two windows so the single row never hits the 76% height cap on smaller CI virtual displays.
        check("window switcher Thumbnail size defaults to 100%",
              settings.switcherThumbnailScale == 1.0 && Win11.switcherCardWidth == 240 && Win11.switcherThumbHeight == 144)
        switcher.showImmediately(windows: Array(windows.prefix(2)), selected: 0, on: model.mainDisplay)
        try? await Task.sleep(for: .milliseconds(200))
        let baseFrame = controller.panel.frame.size
        let prevFlyoutScale = settings.thumbnailScale
        settings.switcherThumbnailScale = 1.5
        try? await Task.sleep(for: .milliseconds(200))
        let largeFrame = controller.panel.frame.size
        check("changing switcher Thumbnail size scales switcher cards without changing taskbar Thumbnail size",
              Win11.switcherCardWidth == 360 && Win11.switcherThumbHeight == 216
              && largeFrame.height > baseFrame.height && largeFrame.width > baseFrame.width
              && settings.thumbnailScale == prevFlyoutScale,
              "base:\(baseFrame) large:\(largeFrame)")
        switcher.cancel()
        settings.switcherThumbnailScale = 1.35

        settings.switcherEnabled = false
        switcher.trigger(reverse: false, pointer: CGPoint(x: 100, y: 100))
        check("disabling the window switcher ignores triggers", !switcher.isActive)
    }
}
