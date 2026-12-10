# Architecture review, 2026-12-10

Run after 0.5.1 (M9 browser profiles, S-076 to S-085). The sources are
now about 11,400 lines. The signals that fired:

- `TaskbarModel` is 501 lines, one type over 400. The previous review asked
  for the picker to leave it "before the next feature that touches hover or
  the picker". The menus (S-081 to S-085) were that feature: they added
  `isMenuOpen` and `willShowPicker` to the model.
- The menus commit touched 16 files. Browser profiles touched 8 to 11 files
  per story, every time the same five: `WindowScanner`, `LiveWindows`,
  `TaskbarModel`, `TaskbarView`, `RebarKit/Taskbar.swift`.
- `SelfTest.swift` is 894 lines and changed in 16 commits in 30 days.
- `LiveWindows` changed in 16 commits in 30 days, more than any other
  source file.

No `private struct` is defined twice. Every protocol except `TaskbarWidget`
has a production and a test adapter.

## The thumbnail picker inside the taskbar model  [Strong, done]

Done on 2026-12-10 in three commits (0f197e4, 58d1fa5, 30f873e). The type
is `ThumbnailPicker` in `Flyout/`, not `Picker`: a type named `Picker`
shadows SwiftUI's and breaks every `Picker` in the Settings views. The
model went from 501 to 415 lines; the picker is 118. Self-test, snapshots,
grid checks, and unit tests give the same results before and after; the
perf numbers are in 30f873e. One benefit below did not hold: `FlyoutView`
still reads the model, because the picker's windows come from the model's
app icons, so a change to those still redraws it.

Files: Sources/Rebar/Taskbar/TaskbarModel.swift (501 lines)
Signal: a type over 400 lines; the trigger the last review set has fired.
Problem: the model holds seven jobs: app icons, browser profile marks,
clicks, jump list actions, drag to reorder, badges, and the picker. The
picker is about 100 lines of it: `flyout`, `hoveredWindow`, `anchors`,
`hoveredCell`, `hoveredEntry`, `pointerInFlyout`, `hoverTask`, and the
hover and leave timing. The menus feature had to add two closures to the
model (`isMenuOpen`, `willShowPicker`) only so the picker could ask about
the menu and warm thumbnails. A change to hover timing means reading past
pins, drag, and badges.
Proposal: a `Picker` the model owns, which knows the app icons only through
a lookup.

```swift
@Observable final class Picker {
    private(set) var open: Flyout?          // was TaskbarModel.flyout
    var hoveredWindow: UInt32?
    var windows: [WindowInfo] { get }      // was flyoutWindows
    @ObservationIgnored var mayOpen: () -> Bool = { true }          // was isMenuOpen
    @ObservationIgnored var willOpen: ([WindowInfo]) -> Void = { _ in }
    init(entries: @escaping (UInt32) -> [AppEntry])
    func setAnchor(_ middle: CGFloat, for iconID: String, on display: UInt32)
    func hover(_ entry: AppEntry, on display: UInt32, _ inside: Bool)
    func hoverPicker(_ inside: Bool)
    func toggle(_ entry: AppEntry, on display: UInt32)   // a click's .openPicker
    func close()
}
```

`pick`, `close(window)`, and `middleClick` stay on the model, because they
act on windows; they call `picker.close()`.
Benefits: locality: hover timing lives in one 120-line file. The model drops
to about 400 lines and loses two closures. Views that only show the picker
(`FlyoutView`) observe `Picker`, not the whole model, so a badge or drag no
longer re-renders the picker.
Proof of same behavior: the self-test (its picker, hover, Peek, and
middle-click checks), the `flyout-*` snapshots in light and dark, and
`Rebar --perf` before and after, because `FlyoutController` and the
thumbnails read this state.
Plan: 1. add `Picker` and make the model's picker methods forward to it.
2. move `FlyoutController`, `FlyoutView`, `TaskbarView`, `StartController`,
and `App.swift` to `model.picker`. 3. move `SelfTest` and `Snapshot`, then
delete the forwards. About 9 files in all.

## One overlay at a time, written four ways  [Strong, done]

Done on 2026-12-10: pair checks first (6395ee1, 4 of 260 failed against
the old code), then `Overlays` (012585b). The interface ended up smaller
than sketched below: it keeps no `open` state of its own, but asks each
registered overlay, so it cannot drift from them. The picker's old
`willOpen` (start taking pictures on hover) is now `willHover`, and
`StartController` no longer needs the widget store. Behavior that changed,
all toward the rule: the picker now closes an open widget popup, and the
picker and Start now close an open menu.

Files: Sources/Rebar/App.swift, Start/StartController.swift,
Menus/MenuController.swift, Widgets/WidgetStore.swift,
Taskbar/TaskbarModel.swift
Signal: one rule spread to every caller; the menus feature had to edit
`App.swift` and the model for it.
Problem: the picker, a menu, a widget popup, and Start each close the
others, and each does it a different way:
- `menus.willOpen` closes the picker, widget popups, and Start (App.swift).
- `widgets.willOpenPopup` closes the picker and the menu (App.swift).
- `start.willOpen` closes the picker and widget popups, not the menu
  (StartController).
- Start also watches `model.flyout` and `widgets.popup` and closes itself
  when either opens (`trackOthers`).
- The picker asks `isMenuOpen()` before opening on hover; it does not ask
  about Start or a popup.
A fifth overlay means edits in four places, and the table is already
uneven: Start's own `willOpen` does not close a menu (it relies on the
menu's mouse monitors), and the hover picker checks only for a menu, not
for Start or a popup. Neither is confirmed as a bug; both need a
real-click check.
Proposal: one small coordinator that every overlay registers with.

```swift
@Observable final class Overlays {
    enum Kind { case picker, menu, popup, start }
    private(set) var open: Kind?
    /// Each overlay registers how it closes.
    func register(_ kind: Kind, close: @escaping () -> Void)
    /// Closes whichever other overlay is open, then records `kind`.
    func opening(_ kind: Kind)
    func closed(_ kind: Kind)
    /// A hover picker opens only when nothing else is open.
    var allowsHoverPicker: Bool { open == nil || open == .picker }
}
```

Benefits: leverage: a new overlay is one `register` and one `opening` call.
`willOpen`, `willOpenPopup`, `isMenuOpen`, and `trackOthers` go away. The
rule gets one self-test section: open each overlay, then each other one,
and check exactly one is open.
Proof of same behavior: the self-test's menu, widget, and Start checks;
a new check for every pair of overlays, written and run before the change,
so any pair that changes is a decision, not an accident.
Plan: 1. write the pair checks against today's code and record which pass.
2. add `Overlays` and register the four. 3. delete the old closures.
Do this after the picker card, so `Picker.close()` is the picker's entry.

## Self-test in one 894-line file  [Strong]

Files: Sources/Rebar/SelfTest.swift (894 lines)
Signal: a file over 600 lines; it grows by 50 to 150 lines with every
story and will pass 1,000 within the next milestone.
Problem: every feature edits the same file, and `runIfRequested` takes
nine parameters that each section then threads through again.
Proposal: a `SelfTest/` folder. `SelfTest.swift` keeps the runner,
`check`, and `finish`; one `extension SelfTest` file per area: Taskbar,
OwnWindows, Menus, Widgets, Start, Restart. The nine parameters become one
value:

```swift
struct Rig {
    let model: TaskbarModel, pins: PinStore, actions: RecordingActions
    let flyout: FlyoutController, taskbar: TaskbarController, menus: MenuController
    let widgets: WidgetStore, popups: WidgetPopups, start: StartController, own: OwnWindows
}
```

Benefits: locality: a story's checks sit in its feature's file.
Proof of same behavior: `tools/selftest.sh` prints the same check count
and PASS before and after.
Plan: 1. move the sections into files with no code change. 2. introduce
`Rig`.

## Window policies inside LiveWindows  [Worth exploring]

Files: Sources/Rebar/System/LiveWindows.swift (417 lines),
RebarKit/Taskbar.swift (`QuitRule`), RebarKit/Nudge.swift
Signal: the most-changed source file; the last review said to act "if
either policy grows", and full screen (S-076, S-077) added a third.
Problem: after each scan, one closure runs five jobs in a row: hand the
windows to the model, hide covered taskbars, take profile pictures, keep
windows clear of the taskbar, and quit windowless apps. The rules are in
the Kit with tests, but the timing state is not: `emptySince` and
`hadWindow` (quit on last window) and `nudging` with its retries (keep
clear) live in the main-actor type and have no test, because the self-test
runs without Accessibility. Quit on last window is the one feature that
quits other people's apps. Also, `windowCount(pid:)` reads the whole
window server list on the main thread once per windowless app, per scan.
Proposal: move the quit timer into the Kit as a value that takes plain
input and returns what to quit.

```swift
public struct QuitTimer: Sendable {
    public mutating func step(now: Date, running: Set<Int32>,
                              windowsHere: [Int32: Int], windowsElsewhere: [Int32: Int],
                              kept: Set<Int32>, enabled: Bool) -> (quit: [Int32], lookAgain: Bool)
}
```

`LiveWindows` passes it one window server count per scan, taken on the
scanner's queue. Keep clear can follow the same shape later if it changes
again.
Benefits: the quit timing gets unit tests (closed then reopened, moved to
another Space, kept running, setting off). One window server read per scan
instead of one per app.
Proof of same behavior: new unit tests written against the current logic
first; `Rebar --perf windows` before and after.
Plan: 1. add `QuitTimer` with tests. 2. point `quitWindowless` at it.
3. move the window server count off the main thread.

## Smaller moves  [Speculative]

- `RebarKit/Taskbar.swift` (510 lines) holds eight namespaces. Moving
  `BrowserProfiles` and `ToolbarButton` (about 140 lines) to
  `RebarKit/Profiles.swift` and `WindowRule`, `QuitRule` to
  `RebarKit/Windows.swift` is a code-free move; do it with the
  `QuitTimer` card.
- Carried over from the last review: `TaskbarSettings.swift` still holds
  `DockHider` and `AuxWindow`. Move them to `System/DockHider.swift` and
  `UI/AuxWindow.swift` the next time either changes.

## Top recommendation

Split the picker out of `TaskbarModel` now (the trigger set three days ago
has fired), then build `Overlays` on top of it. The self-test split is
cheap and independent; do it whenever a session has room.

## Considered, not recommended

- Injecting `TaskbarSettings` instead of `TaskbarSettings.shared` (about 100
  uses in 21 files): the self-test already runs on a /tmp store, so the
  singleton does not block a test today. Revisit if a unit test needs it.
- A protocol in front of `WindowScanner`: `WindowActing` is still the seam
  the tests use, one level up, with two adapters.
- Splitting `MenuController` (431 lines): it holds one job, the menu panel
  and its keyboard, and only grew with its own stories.
- A separate target for the app's AppKit glue: one executable plus
  `RebarKit` still fits a single-person app with no CLI beyond flags.
