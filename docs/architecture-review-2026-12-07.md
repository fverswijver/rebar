# Architecture review, 2026-12-07

Run at the end of M1 to M6. No file is over 600 lines, no type is over 400,
no feature touched more than two targets, and the one seam that matters
(`WindowActing`) has two adapters: `LiveWindows` and `RecordingActions`.
Nothing is `Strong`, so nothing was refactored.

## Thumbnail picker state inside the taskbar model  [Worth exploring]

Files: Sources/WindifyBar/Taskbar/TaskbarModel.swift (about 350 lines)
Signal: the type is near 400 lines and holds five jobs: app icons, clicks,
the picker's hover timing, drag to reorder, and badges.
Problem: a change to hover timing means reading past pins and drag code,
and the hover timing can only be tested through the whole model.
Proposal: move the picker into its own observable type that the model owns.

    @Observable final class Picker {
        private(set) var flyout: Flyout?
        var hoveredWindow: UInt32?
        func hover(cell: String, isRunning: Bool, anchor: CGFloat, on display: UInt32, _ inside: Bool)
        func hoverFlyout(_ inside: Bool)
        func pin(_ flyout: Flyout)
        func close()
    }

Benefits: hover and leave timing get their own self-test section; the
model drops about 90 lines.
Proof of same behavior: the 46 self-test checks and the flyout snapshots.
Plan: 1. add `Picker` and forward the model's methods to it. 2. point
`FlyoutController` and the views at `Picker`. 3. delete the forwards.

## Settings file holds four things  [Worth exploring]

Files: Sources/WindifyBar/Taskbar/TaskbarSettings.swift (about 260 lines)
Signal: the settings store, the Settings view, `DockHider`, and
`AuxWindow` share one file.
Problem: `DockHider` changes system settings and is hard to find.
Proposal: one file each: `Settings/TaskbarSettings.swift`,
`Settings/SettingsView.swift`, `System/DockHider.swift`,
`UI/AuxWindow.swift`. No code changes.
Benefits: locality; the page lives in its feature's folder.
Proof of same behavior: the build, the self-test, the settings snapshot.
Plan: one commit that only moves code.

## Window policy inside LiveWindows  [Speculative]

Files: Sources/WindifyBar/System/LiveWindows.swift (about 270 lines)
Signal: scanning, keeping windows clear of the taskbar, and quit on last
window sit in one main-actor type.
Problem: none yet. The rules themselves (`Nudge`, `QuitRule`) are already
plain types in the Kit with unit tests.
Proposal: if either policy grows, give it its own type that takes the scan
result.

## Top recommendation

Split the picker out of `TaskbarModel` before the next feature that
touches hover or the picker. Until then the code is fine as it is.

## Considered, not recommended

- A protocol in front of `WindowScanner`: `WindowActing` is already the
  seam the tests use, one level up.
- Moving pins from SwiftData to the settings file: it works and is tested.
