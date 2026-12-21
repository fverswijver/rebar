# Architecture review (2026-12-21, after M14)

Surveyed after finishing M14 (`S-097` to `S-100`). Pure rules added in M14
(`WindowOrder`, `ThumbnailLayout`, `SwitcherLayout` scaling) live in
`RebarKit` with unit tests; no file touched in M14 crossed 500 lines, and
zero duplicate `private struct` definitions exist across `Sources/`.

## Extract minimize-button interception from LiveWindows  [Worth exploring]

Files: `Sources/Rebar/System/LiveWindows.swift` (640 lines)
Signal: File passed 600 lines and appears at the top of 30-day churn (21 commits).
Problem: `LiveWindows` coordinates four distinct subsystems in one class:
Accessibility scan orchestration, reserved-strip nudging, quit-on-last-window
timers, and the `CGEventTap` for yellow minimize-button interception. Changes
to minimize handling require reading through unrelated nudge/quit state.
Proposal: Move the minimize `CGEventTap`, `MinimizeTarget`, `ExpectedFront`,
and `afterMinimize`/`checkMinimized` state into a focused sibling
`Sources/Rebar/System/MinimizeGuard.swift` owned by `LiveWindows`:
```swift
final class MinimizeGuard {
    func ensureTap()
    func update(windows: [WindowInfo], ownWindows: [WindowInfo], floating: [WindowInfo], order: [CGWindowID])
    func handleMiniaturized(id: CGWindowID, pid: pid_t, order: [CGWindowID])
}
```
Benefits: Drops `LiveWindows.swift` under 450 lines and isolates the event tap
lifecycle so future minimize fixes stay local.
Proof of same behavior: Existing `Minimize` unit tests, `SelfTest+Taskbar`
minimize checks, and manual yellow-button / Command-M verification on a
multi-profile browser.
Plan:
1. Extract `MinimizeGuard` behind a thin delegation from `LiveWindows`.

## Keep SettingsView pages modular as settings grow  [Speculative]

Files: `Sources/Rebar/Taskbar/SettingsView.swift` (403 lines)
Signal: Every new settings feature edits `SettingsView.swift`, `TaskbarSettings.swift`, `Snapshot.swift`, and `Snapshot+Pages.swift`.
Problem: Currently manageable at 403 lines across 7 pages, but adding more
per-feature sections (e.g. advanced switcher or taskbar rules) will push it
past 500 lines.
Proposal: When a settings page exceeds ~100 lines, move that page into its
feature folder (e.g. `Switcher/SwitcherSettingsPage.swift`) and keep
`SettingsView` as the sidebar shell plus shared `SettingsSlider`.
Benefits: Locality — feature settings live next to the feature they configure.
Proof of same behavior: All `settings*` light and dark snapshots plus
`SelfTest+Restart`.
Plan: Defer until a page grows past ~100 lines.

## Top recommendation

**No `Strong` refactor needed today.** M14 kept `RebarKit` and `Rebar`
boundaries clean (`WindowOrder.swift` 116 lines, `FlyoutView.swift` 197 lines,
`SwitcherView.swift` 200 lines). Leave `MinimizeGuard` extraction for the next
time `LiveWindows.swift` is modified.

## Considered, not recommended

- **Splitting `TaskbarModel` (498 lines):** Most of its complexity already lives
  in pure `RebarKit` types (`Taskbar`, `WindowHistory`, `WindowOrder`, `Click`).
  Splitting `TaskbarModel` into pass-through sub-models would fail the deletion
  test and add boilerplate across views.
- **Unifying `ThumbnailLayout` and `SwitcherLayout`:** The thumbnail picker is
  a 1D single-row strip with whole-point sizing, while the window switcher is a
  2D centered wrapping grid with 8 pt width / 4 pt height grid constraints and
  vertical scrolling. Keeping them separate avoids coupled conditionals.
