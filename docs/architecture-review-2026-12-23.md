# Architecture review (2026-12-23, after the switcher speed-up)

Surveyed at `84dac80`. Only the window switcher changed since the review of
2026-12-21 (5 Swift files, 96 lines added). All 130 unit tests pass.
The survey changed no code. All four cards were then done or answered on the
same day. Each card ends with what happened.

The split between `RebarKit` and `Rebar` holds. One card is `Strong`. The last
review called the same area `Worth exploring` and proposed moving the code to
another class in the app. That makes the file shorter, but the logic would still
have no tests. This review proposes moving the decisions to `RebarKit` instead.

## Minimize decisions as a tested rule  [Strong, done]

Files: `Sources/Rebar/System/LiveWindows.swift` (640 lines),
`Sources/RebarKit/Taskbar.swift` (346 lines, holds `Minimize`),
`Tests/RebarKitTests/TaskbarTests.swift`

Signal: a file over 600 lines, a type over 400 lines, the most changed file in
`System/` over the last 30 days, and pure logic inside a main-actor class that
no test can reach.

Problem: when a window minimizes, Rebar may bring another app's window forward.
`LiveWindows` decides that from seven stored properties (`lastWindows`,
`lastStack`, `minimizingIDs`, `handledMinimized`, `expectedFront`,
`minimizeTarget`, `tappedMinimize`). Three sources change them in any order: a
click on the yellow button, an Accessibility notification, and a scan.

Test runs use `RecordingActions` and never create a `LiveWindows`. The tests
cover the small functions in `Minimize`, but not the order of events, which is
what caused the bug of 2026-12-11 in `docs/FIXLOG.md`. For example, changing the
1.5 second limit on `expectedFront` today can only be checked by hand with two
Edge profiles.

`QuitTimer` had the same problem. It moved to `RebarKit` on 2026-12-11
(`8864742`) and has had unit tests since.

Proposal: `MinimizeWatch`, a value type in `Sources/RebarKit/Minimize.swift`,
next to `Minimize`. It takes window lists and a time, and returns what to do.

```swift
public struct MinimizeWatch: Sendable {
    public struct Step: Equatable, Sendable {
        public var leftFront: UInt32?       // take its picture now
        public var focus: [WindowInfo]      // bring these forward, in order
        public var readButton: WindowInfo?  // find its yellow button
    }
    public mutating func began(_ id: UInt32)
    public mutating func ended(_ id: UInt32, pid: Int32, minimized: Bool, target: WindowInfo?, now: Date)
    public mutating func miniaturized(_ id: UInt32, pid: Int32, own: [WindowInfo], order: [UInt32],
                                      frontmost: () -> Int32?, now: Date) -> WindowInfo?
    public mutating func scanned(_ windows: [WindowInfo], own: [WindowInfo], order: [UInt32],
                                 frontmost: () -> Int32?, now: Date) -> Step
    public mutating func spaceChanged()
}
```

`frontmost` is a closure because today's code asks macOS for the active app only
after the cheaper checks pass.

The event tap and the button's frame move to
`Sources/Rebar/System/MinimizeButtonTap.swift`. It reports one thing, that the
person clicked the yellow button of a given window. `LiveWindows` keeps the
calls to `scanner` and `focusQuietly`.

Benefits: a minimize fix touches one rule and its tests. Each order of events
becomes a unit test that runs in milliseconds. `LiveWindows.swift` drops to
about 450 lines (an estimate, see the outcome).

Proof of same behavior:
- The existing `Minimize` unit tests and the self-test stay unchanged and pass.
- New unit tests describe today's behavior before `LiveWindows` changes over:
  the notification before the scan, the scan before the notification,
  Command-M, an expired `expectedFront`, a failed minimize, and a change of Space.
- `Rebar --perf windows` before and after.
- By hand, because no test covers the event tap: with the windows stacked as
  Edge Personal, another app, Edge Work, minimize Edge Personal with the yellow
  button, with Command-M, and from the taskbar.

Plan:
1. Move `Minimize` from `Taskbar.swift` to `Minimize.swift`, and its tests to
   `MinimizeTests.swift`.
2. Add `MinimizeWatch` with its tests. Nothing uses it yet.
3. Switch `LiveWindows` to `MinimizeWatch` and delete the properties it replaces.
4. Move the event tap to `MinimizeButtonTap`.
5. Update `ARCHITECTURE.md`.

Outcome: done. 14 new unit tests cover the orders of events. `LiveWindows.swift`
went from 640 to 511 lines, less than hoped. With two small test apps stacked as
A1, B, A2, minimizing A1 as Command-M does left B in front and active, before
and after. A person still has to click the yellow button on a real browser.

## Waits that block the Accessibility queue  [Worth exploring, measured and dropped]

Files: `Sources/Rebar/System/WindowScanner.swift` (569 lines), `ARCHITECTURE.md`

Signal: the code breaks a rule in `ARCHITECTURE.md`, which says never to use
`Thread.sleep` on the serial queue.

Problem: `waitUntilInactive` blocks the queue for up to 0.15 s and
`waitUntilRestored` for up to 0.6 s. Both came in with `863dfed`. Until they
return, no scan, badge read, or other window action runs. The restore wait also
asks the window server for its window list up to every 8 ms.

Proposal: one helper that checks again later without blocking, as
`waitForFocus` already does.

```swift
private func poll(every: TimeInterval, until deadline: TimeInterval,
                  _ ready: @escaping @Sendable () -> Bool,
                  then: @escaping @Sendable () -> Void)
```

Benefits: a slow app no longer delays the taskbar's other work, and
`waitForFocus` can use the same helper.

Risk: other work could then run in the middle of a minimize or a restore.
`newWindow(of:)` queues its work right behind `focus` and relies on `focus`
being finished. This is a change in behavior, not a pure refactor, so it needs
its own commit and a `docs/FIXLOG.md` entry if it fixes a delay someone noticed.

Proof: time minimize and restore before and after, then repeat the hand checks
of the first card. Do that card first, because its tests cover the
notifications and scans that could then arrive mid-minimize.

Plan:
1. Measure how long the queue is blocked in real use.
2. If it is rarely over 50 ms, keep the waits and correct `ARCHITECTURE.md`.
3. Otherwise add `poll` and move the two waits over, one commit each.

Outcome: this card had the wrong cause. `waitUntilInactive` takes 0 to 6 ms.
`waitUntilRestored` takes some 380 ms, but not because of `Thread.sleep`. The
app plays its restore animation on its main thread and answers no Accessibility
call meanwhile, so one read takes 370 ms. With `poll`, a scan started during a
restore took 391 to 419 ms, against 387 to 412 ms before. The waits stay, and
`ARCHITECTURE.md` and the code now say why.

## Fading out and outside clicks in OverlayPanel  [Worth exploring, done]

Files: `Sources/Rebar/Flyout/FlyoutController.swift` (273 lines),
`Sources/Rebar/Start/StartController.swift`,
`Sources/Rebar/Switcher/SwitcherController.swift` (211 lines),
`Sources/Rebar/Widgets/WidgetPopups.swift` (178 lines)

Signal: drifted copies.

Problem: the thumbnail picker, Start, and the window switcher each have their
own `hiding` flag and their own code to fade out unless the panel opens again
meanwhile. The picker, Start, and widget popups each install the same monitors
for an outside click and Escape. `OverlayPanel`, which all four use, sits in the
thumbnail picker's file.

Proposal: move `OverlayPanel` to `Sources/Rebar/UI/OverlayPanel.swift` and give
it the two parts that are the same everywhere.

```swift
final class OverlayPanel: NSPanel {
    /// Fades out, then runs `gone`, unless `cancelDismiss()` came first.
    func dismiss(over: TimeInterval, sinking: CGFloat = 0,
                 timing: CAMediaTimingFunctionName? = nil, then gone: @escaping () -> Void = {})
    func cancelDismiss()
    /// Calls `close` on a click in another app, or on Escape. Does nothing in test runs.
    func closesOnOutsideClick(_ close: @escaping () -> Void)
}
```

Opening stays in each controller. The picker glides between app icons, Start
turns around mid-fade, and the switcher starts again from clear. One shared
function would need a parameter for each.

Benefits: a new overlay gets correct closing for free, and a fix to closing
reaches every overlay. It saves about 60 lines, which alone is not a reason.

Proof of same behavior: the self-test and snapshots, `Rebar --perf start` and
`Rebar --perf switcher`, and closing and reopening each overlay quickly by hand.
Test runs skip every animation, so the hand check is the one that counts.

Plan:
1. Move `OverlayPanel` to its own file.
2. Add `dismiss` and move Start, the picker, and the switcher over, one commit each.
3. Add `closesOnOutsideClick` and move the picker, Start, and widget popups over.

Outcome: done. The last function became `closes(onOutsideClick:onEscape:)`,
because a click outside the picker is ignored while a thumbnail is dragged and
Escape is not. Closing and reopening Start, the switcher, and the picker 50 ms
into the fade works as before.

## Small moves  [Speculative, done]

Do each one the next time its file changes. All three were done on 2026-12-23.

- **Display ids.** `NSScreen.displayID` exists in `UI/Wallpapers.swift`, but
  four other files repeat the `NSScreenNumber` lookup. Move the property to its
  own file in `UI/` and use it in all of them.
- **`--perf` choices.** `PerfProbe` has four string constants, a chain of
  conditions that reads the argument, and `App.swift` has another that acts on
  it. One `enum Probe: String` replaces all three.
- **`WindowDump`.** It sits in `App.swift` and repeats the list of running apps
  from `LiveWindows.dump`. Move it to `System/` and share the list.

## Top recommendation

Do **Minimize decisions as a tested rule**. Rebar acts on other apps by itself
in three places: quitting after the last window, keeping windows clear of the
taskbar, and this one. The first two keep their state in tested `RebarKit` types
(`QuitTimer`, `NudgeMemory`). This one does not. It also makes the second card
safer.

## Considered, not recommended

- **Splitting `TaskbarModel` (498 lines).** Still the same answer as on
  2026-12-21. Its rules already live in `RebarKit`, and the parts left would
  only forward calls.
- **Splitting `WindowScanner` into reading and acting.** Both need the same
  `elements` on the same queue, so a split would expose that state to two types.
- **Moving pages out of `SettingsView.swift` (403 lines).** No page is over the
  100 lines set as the limit in the last review.
- **One base class for all overlay controllers.** They share closing, not
  opening or content. The third card takes only the shared part.
- **A protocol in front of `WindowScanner`.** `WindowActing` already has a live
  and a recording version. `MinimizeWatch` makes the untested part testable
  without another protocol.
