# Architecture review, 2026-12-10 (after 0.6.2)

Follow-up to [architecture-review-2026-12-10.md](architecture-review-2026-12-10.md)
after M12 (transparency effects, 0.6.0), off-screen window restore (S-090,
0.6.1), the one-line installer (0.6.2), and Helium browser profiles (`4aa3a2d`).
The earlier review's two top cards (`ThumbnailPicker` and `Overlays`) are done,
and M12 unified five surface backgrounds into one `SurfaceBackground`.

The sources are now **12,546 lines** across 44 files (`Sources/Rebar/` and
`Sources/RebarKit/`), up from about 11,400 lines. Structure stays clean: two
targets (`Rebar -> RebarKit`, no reverse dependencies), no duplicate
`private struct` definitions, no high-frequency state waking unrelated views
(`dragOffset` is short-circuited behind `isDragged`, `pointer` is read only by
the drag ghost), and all six protocols (`WindowActing`, `TaskbarWidget`,
`EventSource`, `PlayerSource`, `StartSource`, `SystemActing`) have at least two
adapters.

The signals that fired:

- `Sources/Rebar/SelfTest.swift` reached **1,128 lines** (`enum SelfTest`:
  1,120 lines), crossing the 1,000-line "act at 1,000" threshold. It changed in
  22 commits in 30 days, more than any other Swift file, adding +234 lines
  since the earlier review.
- `Sources/Rebar/System/WindowScanner.swift` is **512 lines**, with
  `class WindowScanner` at **487 lines** (the only production type over 400
  lines), and `newWindow(pid:once:)` blocks its serial queue with
  `Thread.sleep`.
- `Sources/Rebar/Snapshot.swift` is **460 lines**, with `enum Snapshot` at
  **409 lines** (80 `Page` cases in one ~260-line `runIfRequested` function),
  changed in 13 commits in 30 days.
- `Sources/Rebar/System/LiveWindows.swift` is **432 lines**, tied with
  `Snapshot.swift` as the most-changed source file after `SelfTest.swift` (13
  commits in 30 days). Its `quitWindowless` still runs
  `CGWindowListCopyWindowInfo` on `@MainActor` once per windowless app per
  scan, and its quit-timing state has no unit tests.
- M12 commits touched 9 to 16 files each, driven primarily by shared test and
  snapshot files (`SelfTest.swift`, `Snapshot.swift`) and token/settings wiring.

## Self-test past 1,000 lines  [Strong, done]

Done on 2026-12-11 (`1622054`). Rebased onto `main` (`v0.6.3`, where S-091 had
taken `SelfTest.swift` to 1,197 lines) and split into `Sources/Rebar/SelfTest/`
(`SelfTest.swift` with `SelfTest.Rig` plus eight `SelfTest+<Area>.swift` files,
prefixed to avoid SwiftPM duplicate-filename collisions with `OwnWindows.swift`,
`Overlays.swift`, and `Transparency.swift`). `tools/selftest.sh` passes the exact
same 292 + 15 checks before and after.

Files: Sources/Rebar/SelfTest.swift (1,128 lines)
Signal: a file over 1,000 lines ("act at 1,000"); most-changed Swift file (22
commits in 30 days); carried over from the earlier review at 894 lines after
growing by another 234 lines for Overlays and Transparency.
Problem: every feature appends to the same file, and `runIfRequested` accepts
9 parameters (`model`, `pins`, `flyout`, `taskbar`, `widgets`, `popups`,
`start`, `menus`, `own`) that are re-threaded through section helpers
(`testMenus`, `testOverlays`, `testWidgets`, `testStart`, `testTransparency`).
Adding Transparency (S-086 to S-089) meant editing the restart block at line
49, adding two test functions at line 964, and adding five view-inspection
helpers at line 1076.
Proposal: a `Sources/Rebar/SelfTest/` folder. `SelfTest.swift` keeps the
runner, `Rig`, `check`, and `finish`; one `extension SelfTest` file per area:
`Taskbar`, `OwnWindows`, `Menus`, `Overlays`, `Widgets`, `Start`,
`Transparency`, and `Restart`.

```swift
struct Rig {
    let model: TaskbarModel, pins: PinStore, actions: RecordingActions
    let flyout: FlyoutController, taskbar: TaskbarController, menus: MenuController
    let widgets: WidgetStore, popups: WidgetPopups, start: StartController, own: OwnWindows
}

enum SelfTest {
    static var requested: Bool { ... }
    static var exitCode: Int32 = 0
    static func runIfRequested(_ rig: Rig)
    static func check(_ name: String, _ ok: Bool, _ detail: String = "")
    static func finish(code: Int32)
}
```

Benefits: locality — a story's checks live in its feature's file, and adding a
new subsystem to the harness updates `Rig` in one place instead of 6 method
signatures. Passes the deletion test: no wrapper layer is added, only file
locality and a single value bundle.
Proof of same behavior: `tools/selftest.sh` prints the exact same check count
and PASS output before and after (including the `--after-restart` pass).
Plan: 1. move sections into `Sources/Rebar/SelfTest/*.swift` with no logic
changes. 2. replace the 9 repeated parameters with `Rig` and update the single
call site in `App.swift`.

## Quit timing and main-thread window-server reads in LiveWindows  [Strong, done]

Done on 2026-12-11 in two commits (`4ca475c`, `d34e13f`). Moved `WindowRule`,
`QuitCandidate`, and `QuitRule` into `Sources/RebarKit/Windows.swift`, added
`QuitTimer` with 6 unit tests in `Tests/RebarKitTests/WindowsTests.swift`,
switched `LiveWindows.quitWindowless` to `QuitTimer`, and moved the off-Space
`CGWindowListCopyWindowInfo` count onto `WindowScanner`'s queue alongside
`shownWindows` (one pass per scan when windowless apps exist). `Rebar --perf
windows` longest main-thread block dropped from 58 ms (1 over 50 ms) to 4 ms
(0 over 50 ms), and idle 10 s CPU dropped from 15.5% to 3.4%.

Files: Sources/Rebar/System/LiveWindows.swift (432 lines),
Sources/RebarKit/Taskbar.swift (`QuitRule`, `WindowRule`)
Signal: most-changed production source file (13 commits in 30 days); slow work
on the main thread (`windowCount(pid:)` calls `CGWindowListCopyWindowInfo`
synchronously on `@MainActor` once per windowless app, per scan); pure timing
logic (`hadWindow`, `emptySince`) sits inside a `@MainActor` type with no unit
tests.
Problem: `quitWindowless` is the one feature that terminates other people's
apps, yet only `QuitRule.shouldQuit` is unit-tested. The state machine around
it — tracking which PIDs have shown a window, starting and clearing
`emptySince`, resetting when a window exists on another Space, honoring
`quitOnLastWindow` toggling off, and scheduling a follow-up scan — lives in
`LiveWindows` and is never exercised by `SelfTest` (which runs without
Accessibility). At the same time, `windowCount(pid:)` fetches the full
window-server list on the main thread for every windowless app on every scan,
even though `scanRunning` just ran on `WindowScanner`'s background queue and
already queried the window server for `shownWindows`.
Proposal: move the quit state machine into `RebarKit` as a pure `Sendable`
value (`QuitTimer`), and pass one off-main-thread per-PID window count map per
scan from `WindowScanner`'s queue.

```swift
public struct QuitTimer: Sendable {
    public struct Decision: Equatable, Sendable {
        public var quit: [Int32]
        public var lookAgain: Bool
    }

    public init()
    public mutating func step(
        now: Date,
        running: Set<Int32>,
        windowsHere: [Int32: Int],
        windowsElsewhere: [Int32: Int],
        kept: Set<Int32>,
        enabled: Bool
    ) -> Decision
}
```

Benefits: locality and leverage — the full quit-on-last-window lifecycle gets
deterministic unit tests in `RebarKitTests` (closed then reopened, window on
another Space, kept running, setting toggled off, grace-period expiry). Main
thread drops all `CGWindowListCopyWindowInfo` calls; window-server reads drop
from `1 + N_windowless` per scan to one off-thread pass.
Proof of same behavior: write unit tests covering every branch of current
`quitWindowless` behavior first; verify `swift test`, `tools/selftest.sh`, and
`Rebar --perf windows` before and after (confirming lower `main` ms).
Plan: 1. move `WindowRule`, `QuitCandidate`, and `QuitRule` to
`RebarKit/Windows.swift` and add `QuitTimer` with unit tests. 2. switch
`LiveWindows.quitWindowless` to `QuitTimer`. 3. move the off-Space window count
onto `WindowScanner`'s queue alongside `shownWindows`.

## Snapshot runner and per-page reset in Snapshot.swift  [Worth exploring, done]

Done on 2026-12-11 (`112ec7c`). Moved `Snapshot` into `Sources/Rebar/Snapshot/`
(`Snapshot.swift` with `Snapshot.Rig`, `Page` transparency/backdrop helpers,
`reset`, and `capture`; `Snapshot+Pages.swift` with per-area `prepare*` helpers).
Verified with 15 light and dark snapshot pages spanning every area helper,
`tools/grid-lint.sh`, and `swift tools/check-layout.swift`.

Files: Sources/Rebar/Snapshot.swift (460 lines; `enum Snapshot`: 409 lines)
Signal: a type over 400 lines (409 lines); 13 commits in 30 days; one ~260-line
function (`runIfRequested`) taking 10 parameters and switching across 80 pages.
Problem: every visual story edits `Snapshot.swift` in three places: `Page`,
the 43-line reset block at the top of the loop (lines 130–172), and the giant
`switch page`. When Transparency (M12) added 9 pages, it had to thread
special-case page lists into the shared reset block (`barSolid`, `barMica`,
`barMicaStrong`, `barAcrylicStrong`, etc.) right above the `switch`.
Proposal: extract a `SnapshotRig` (or reuse `Rig` fields) and split page setup
by domain (`Snapshot/Snapshot.swift` runner + `Snapshot/Pages.swift` or
per-area `prepare*` helpers), keeping `resetState()` and `capture()` separate
from the page switch.

```swift
struct SnapshotRig {
    let model: TaskbarModel, permissions: Permissions, taskbar: TaskbarController
    let permissionsWindow: PermissionsWindow, settingsWindow: AuxWindow<SettingsView>
    let flyout: FlyoutController, widgets: WidgetStore, popups: WidgetPopups
    let start: StartController, menus: MenuController
}
```

Benefits: locality — new snapshot pages touch one small area helper instead of
a 260-line function, reducing the risk of Swift type-checker slowdowns and
accidental cross-page state leaks.
Proof of same behavior: `tools/snap.sh` produces the same set of light and dark
PNGs and passes `tools/grid-lint.sh` and `swift tools/check-layout.swift`.
Plan: 1. introduce `SnapshotRig` and extract `reset(for:)` without changing
page behavior. 2. split the 80-case `switch` into area helpers in a second
file.

## WindowScanner size and serial-queue sleep  [Worth exploring, done]

Done on 2026-12-11 in two commits (`81c69e7`, `6e565da`). Replaced the
`Thread.sleep` loop in `WindowScanner.newWindow(pid:once:)` with non-blocking
`queue.asyncAfter` retries (`waitForFocus`), moved the Chromium profile AX
helpers into `Sources/Rebar/System/WindowScanner+Profiles.swift` (bringing
`class WindowScanner` under 400 lines), and paired the mechanical move of
`BrowserProfiles` and `ToolbarButton` from `RebarKit/Taskbar.swift` to
`RebarKit/Profiles.swift`. `Rebar --windows`, `Rebar --perf windows` (longest
main-thread block 7 ms, 0 over 50 ms), `swift test` (105 tests), and
`tools/selftest.sh` (292 + 15 checks) all pass.

Files: Sources/Rebar/System/WindowScanner.swift (512 lines; `class WindowScanner`:
487 lines)
Signal: a type over 400 lines (487 lines, the largest production class); 9
commits in 30 days; blocking sleep on a shared serial queue.
Problem: `WindowScanner` combines generic AX window scanning/control with ~160
lines of Chromium profile scraping (`profiles`, `profileTries`, `profile`,
`toolbarButtons`, `frontProfilePicture`, `chooseProfile`, plus profile menu and
toolbar output inside `describe`). Separately, `newWindow(pid:once:)` calls
`Thread.sleep(forTimeInterval: 0.05)` up to 10 times (up to 500 ms) on
`WindowScanner`'s single serial queue, blocking scans, focus clicks, and nudges
while waiting for a browser window to take focus — whereas `chooseProfile` and
`bringBack` already retry non-blockingly with `queue.asyncAfter`.
Proposal: replace the `Thread.sleep` loop in `newWindow(pid:once:)` with a
`queue.asyncAfter` retry helper (matching `chooseProfile` and `bringBack`), and
move the Chromium profile AX helpers into `System/WindowScanner+Profiles.swift`
with a small queue-confined `ProfileCache` value if desired.

```swift
// Non-blocking retry on `queue`, matching `chooseProfile` and `bringBack`:
private func waitForFocus(
    _ focused: CGWindowID, app: AXUIElement, tries: Int,
    then action: @escaping () -> Void
)
```

Benefits: responsiveness — opening a new browser window no longer stalls every
other AX operation on the serial queue for up to 500 ms. Locality — Chromium AX
traversal sits in its own file without adding a shallow wrapper or protocol.
Proof of same behavior: `Rebar --windows` output unchanged, `Rebar --perf
windows` before and after, and a real-click Shift-click / "New window" check on
a multi-profile browser.
Plan: 1. replace `Thread.sleep` in `newWindow(pid:once:)` with
`queue.asyncAfter`. 2. move the profile AX extension methods to
`System/WindowScanner+Profiles.swift`.

## Smaller moves  [Speculative, done]

Done on 2026-12-11 (`4ca475c`, `6e565da`, `81a11d9`, and `ARCHITECTURE.md`):
- Moved `WindowRule`/`QuitCandidate`/`QuitRule` to `RebarKit/Windows.swift` and `BrowserProfiles`/`ToolbarButton` to `RebarKit/Profiles.swift` (`RebarKit/Taskbar.swift` dropped from 510 to 297 lines).
- Moved `DockHider` to `Sources/Rebar/System/DockHider.swift` and `AuxWindow` to `Sources/Rebar/UI/AuxWindow.swift`.
- Hoisted `Wallpapers.lastSet()` once per tick outside the per-display `signature` loops in `Sources/Rebar/UI/Wallpapers.swift`.
- Added `ARCHITECTURE.md` documenting targets, modules, seams, overlays, threading, and testing.

- **`RebarKit/Taskbar.swift` (510 lines)**: holds 12 public types/enums. Moving
  `BrowserProfiles` and `ToolbarButton` (~140 lines) to
  `RebarKit/Profiles.swift` and `WindowRule`, `QuitCandidate`, `QuitRule` to
  `RebarKit/Windows.swift` is a mechanical split; best paired with the
  `QuitTimer` card.
- **`TaskbarSettings.swift` (259 lines)**: carried over from both prior
  reviews — still holds `DockHider` (system integration) and `AuxWindow`
  (generic SwiftUI window wrapper). Move to `System/DockHider.swift` and
  `UI/AuxWindow.swift` the next time either changes.
- **`UI/Wallpapers.swift` (279 lines)**: currently calls `Self.lastSet()`
  (`FileManager.default.attributesOfItem`) inside the per-display `signature`
  loop on the main thread every 1 second while Mica is active, and keeps test
  hooks (`sampleChoice`, `made`, `madeOnMain`) inline instead of behind a
  seam. At 279 lines with pure layout/watch rules already in `RebarKit`, a
  `WallpaperSource` protocol would be speculative today; hoist `lastSet()` once
  per tick (outside the screen loop) the next time `Wallpapers.swift` is
  edited, and introduce a seam only if another wallpaper source is added.
- **`ARCHITECTURE.md`**: does not exist yet (the layout map currently lives in
  `CLAUDE.md`). Worth creating once the next refactor lands so targets,
  seams, and threading rules have a dedicated home.

## Top recommendation

Do **Self-test past 1,000 lines** first (it has crossed the 1,000-line trigger
and is a pure mechanical split with low risk), then **Quit timing and
main-thread window-server reads in LiveWindows** (highest leverage: moves
main-thread IPC off `@MainActor` and puts unit tests under the only feature
that quits other apps). The `Snapshot` and `WindowScanner` cards are good
follow-ups before the next UI or Accessibility milestone.

## Considered, not recommended

- **Splitting `TaskbarModel` further (415 lines total; class is 358 lines)**:
  now that `ThumbnailPicker` left it, `TaskbarModel` is under 400 lines and
  cohesive.
- **Splitting `MenuController` (431 lines total; class is 281 lines),
  `MediaWidget` (432 lines total; class is ~150 lines), or `CalendarPopup`
  (403 lines total)**: each file bundles a compact model with its views/types;
  no single type is large and none are hot spots.
- **Adding a `WallpaperSource` protocol in `Wallpapers.swift`**: fails the
  deletion test today — `Wallpapers` is 279 lines and already delegates its
  pure rules to `RebarKit/Transparency.swift`.
- **Replacing `Store.isOverridden` (31 checks) or `TaskbarSettings.shared`
  with DI**: neither blocks unit tests or the self-test today, and changing
  ~100 call sites would add churn without new leverage.
- **Putting a protocol in front of `WindowScanner`**: `WindowActing` already
  sits one level up with two adapters (`LiveWindows`, `RecordingActions`).
