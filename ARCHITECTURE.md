# Architecture

Rebar is a native macOS SwiftUI + AppKit app (no Dock icon, no main window) built as a Swift package targeting macOS 26.

## Targets and dependency direction

```
Rebar (executable, Swift 6, defaultIsolation: MainActor)
  └──► RebarKit (library, pure Foundation / CoreGraphics rules, Sendable)
          ▲
RebarKitTests (Swift Testing unit tests)
```

- `Sources/RebarKit/` has no SwiftUI or AppKit imports. Every policy, layout rule, and state machine that can be tested with plain values lives here.
- `Sources/Rebar/` hosts the AppKit panels, SwiftUI views, Accessibility/ScreenCaptureKit/EventKit/AppleScript integrations, SwiftData persistence, and in-app test harnesses.
- Dependencies flow strictly one way (`Rebar -> RebarKit`).

## Modules

### `Sources/RebarKit/`

| File | Responsibility |
| --- | --- |
| `Taskbar.swift` | `WindowInfo`, `AppEntry`, taskbar ordering, pinning, dragging, secondary display filtering, `Click` resolution, `Attention`, `IconShape`. |
| `Windows.swift` | `WindowRule` (Accessibility + window-server filtering), `QuitCandidate`, `QuitRule`, and `QuitTimer` (quit-on-last-window state machine). |
| `Profiles.swift` | `BrowserProfiles` and `ToolbarButton` rules for Chromium browser profile splitting, naming, mark colors, and menu matching. |
| `Cover.swift` | Full-screen detection deciding when a display's taskbar hides. |
| `Minimize.swift` | `Minimize` (which window comes forward after the front one minimizes, yellow button hit-testing) and `MinimizeWatch` (state of a minimize across Rebar's own action, Accessibility, and scans). |
| `Nudge.swift` | Reserved-strip shrinking/moving (`Nudge`, `NudgeMemory`) and off-screen window recovery (`Stranded`). |
| `PickerAim.swift` | Safe-triangle diagonal pointer tracking from an app icon toward the thumbnail picker. |
| `WindowOrder.swift` | `WindowOrder` (stable creation-order and manual drag reordering per app icon) and `ThumbnailLayout` (scaled thumbnail picker sizing). |
| `WindowTabs.swift` | Tells the background tabs of a minimized window (macOS's own tabs, as in Ghostty) from windows of their own. |
| `Menus.swift` | Keyboard navigation and right-click-drag selection for Windows 11 style menus. |
| `Widgets.swift` | Widget placement/ordering, taskbar layout with widgets, clock text, calendar month grid, and media player selection/seeking. |
| `Start.swift` | Start layout, pinned grid dragging, Recommended ranking/filtering, and All app grouping/sorting. |
| `Transparency.swift` | `Transparency`, `TransparencyKind`, surface tint math, wallpaper placement/cropping (`WallpaperLayout`), and change detection (`WallpaperWatch`). |
| `Switcher.swift` | `SwitcherModifier`, `SwitcherShortcut` validation/labels, `WindowHistory` (MRU + minimized tail), `SwitcherNavigation`, `SwitcherLayout`, and `SwitcherDisplay`. |

### `Sources/Rebar/`

- `App.swift`, `Models.swift`, `AppVersion.swift`, `SeedData.swift` — App entry point, SwiftData store (`~/Library/Application Support/Rebar/Rebar.store`), dependency wiring, and `--version` / `--windows` / `--perf` CLI flags.
- `Taskbar/` — `TaskbarController` & `TaskbarPanel` (non-activating bottom panels per display), `TaskbarModel` (entries, clicks, drag, badges, `WindowHistory`, owns `ThumbnailPicker`), `TaskbarView`, `TaskbarSettings`, `SettingsView`, `ProfilePictures`, and `Overlays`.
- `Flyout/` — `ThumbnailPicker` (hover/leave/aim timing, sideways drag reordering), `FlyoutController` (panel + Peek), `FlyoutView`, and `Thumbnails` (ScreenCaptureKit captures, shared with the window switcher).
- `Switcher/` — `SwitcherModel` (MRU session, 120 ms quick-tap delay, stepping, grid navigation), `SwitcherTap` (dedicated keyboard `CGEventTap` with shortcut recording mode), `SwitcherController` (pre-warmed panel, display placement), `SwitcherView` (wrapping thumbnail grid), `ShortcutRecorder`, and `KeyLabels` (`UCKeyTranslate`).
- `Menus/` — `MenuController` (panel, keyboard, hover submenus), `MenuContents`, `MenuView`.
- `Widgets/` — `TaskbarWidget` protocol, `WidgetStore`, `WidgetArea`, `WidgetDrawer`, `WidgetPopups`, `ClockWidget` + `CalendarPopup`, `MediaWidget` + `MediaPlayers`.
- `Start/` — `StartController`, `StartModel`, `StartButton`, `StartView`, `StartPinned`, `StartRecommended`, `StartAll`, `StartSources`, `SystemActions`.
- `System/` — `WindowScanner` + `WindowScanner+Profiles` (Accessibility & Chromium profile scraping), `LiveWindows` (window-server cover/off-Space reads, nudging, `QuitTimer` and `MinimizeWatch` driver), `MinimizeButtonTap` (event tap on the front window's yellow button), `FrontWindow`, `OwnWindows`, `DockHider`, `Permissions`, `PerfProbe`, `WindowDump` (`--windows`).
- `UI/` — `Tokens.swift` (`Win11` sizes/colors/timings), `Transparency.swift` (`SurfaceBackground`, `BlurView`, `WallpaperPartView`), `Wallpapers.swift`, `IconPictures.swift`, `OverlayPanel.swift` (the panel of every overlay but the menus: fading out, closing on an outside click or Escape), `DisplayID.swift`, `OverlayScroller.swift`, `AuxWindow.swift`, `Grid.swift`, `Theme.swift`, `WindowBehavior.swift`.
- `SelfTest/` — `SelfTest.swift` (`SelfTest.Rig`, runner) + one `SelfTest+<Area>.swift` file per feature area.
- `Snapshot/` — `Snapshot.swift` (`Snapshot.Rig`, runner, `reset`, `capture`) + `Snapshot+Pages.swift` (per-area page setup helpers).

## Seams and adapters

Every external boundary sits behind a protocol with at least two implementations (production and test):

| Protocol | Production adapter | Test / secondary adapter |
| --- | --- | --- |
| `WindowActing` | `LiveWindows` (+ `OwnWindows` for Rebar's own windows) | `RecordingActions` |
| `TaskbarWidget` | `ClockWidget`, `MediaWidget` | Registered solely in `WidgetRegistry.make` |
| `EventSource` | `CalendarEvents` (EventKit) | `SampleEvents` |
| `PlayerSource` | `ScriptPlayers` (Music / Spotify AppleScript) | `SamplePlayers` |
| `StartSource` | `LiveStartSource` (apps, Spotlight recent files, account) | `SampleStartSource` |
| `SystemActing` | `LiveSystemActions` (lock, sleep, restart, open/reveal file) | `RecordingSystemActions` |

## Overlay coordination

Only one overlay may be visible at a time: the thumbnail picker, a menu, a widget popup, Start, or the window switcher. Every overlay registers `isOpen` and `close` with `Overlays` in `AppDelegate.connectOverlays` and calls `opening(_:)` when it opens. Overlays never close one another directly, and hover thumbnail pickers wait while a menu or the window switcher is open.

## Threading and isolation

- **Main actor by default**: `Rebar` compiles with `.defaultIsolation(MainActor.self)`. UI state (`@Observable` models, AppKit panels, `TaskbarSettings`) stays on `@MainActor`.
- **Accessibility queue**: `WindowScanner` is `nonisolated` and confines all `AXUIElement` / `AXObserver` state and IPC to one serial `DispatchQueue` (`com.verswfi.rebar.windows`). Retries (`chooseProfile`, `bringBack`, `waitForFocus`) use `queue.asyncAfter`, so other work runs in between. Two short waits do block the queue, because the next call must not run early: `waitUntilInactive` (under 10 ms) and `waitUntilRestored`. The second takes as long as the app's own restore animation, some 380 ms. Waiting without blocking was tried on 2026-12-23 and gained nothing: the app answers no Accessibility call during that animation, so a scan let in meanwhile took just as long.
- **Window-server reads off main**: `LiveWindows` reads `CGWindowListCopyWindowInfo` for both `shownWindows` (full-screen cover) and `windowCounts` (off-Space windows for `QuitTimer`) on `WindowScanner`'s background queue, never on `@MainActor`.
- **Off-main media and rendering**: `Wallpapers` captures (`SCScreenshotManager`) and blurs (`CIContext`) display wallpapers in detached `.utility` tasks; `IconPictures` renders app/file icons off the main thread and caches them by size and appearance; `Thumbnails` captures window previews asynchronously.

## Testing and isolation

- **Unit tests** (`swift test`): exercise `RebarKit` directly in milliseconds without launching the app.
- **Test-store isolation**: setting `APP_STORE` to a `/tmp` path switches `Store` to a temporary SwiftData store, `TaskbarSettings` to the `com.verswfi.rebar.test` defaults domain, and swaps in `RecordingActions`, `SampleEvents`, `SamplePlayers`, `SampleStartSource`, `RecordingSystemActions`, and `SeedData.wallpaper`. Real windows, Dock preferences, and the real store are never touched.
- **Self-test** (`tools/selftest.sh`): runs the real app (`--selftest` followed by `--selftest --after-restart`) on a fresh `/tmp` store, refusing to run without `APP_STORE`.
- **Snapshots & grid checks** (`tools/snap.sh`, `tools/grid-lint.sh`, `tools/check-layout.swift`): captures light and dark PNGs plus layout probe JSON for every `Snapshot.Page` on a fresh `/tmp` store.
- **Live diagnostics**: `Rebar --windows` prints what Accessibility reports alongside taskbar entries; `Rebar --perf [start|menu|switcher|windows]` measures live timing against the running copy.
