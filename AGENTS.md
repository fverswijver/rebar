# Rebar

A Windows 11 style taskbar for the Mac (see `docs/BRIEF.md`). It has no
Dock icon and no main window: an AppKit panel at the bottom of the display
hosts SwiftUI views. Local SwiftData database, no server.

## Layout

- `Sources/Rebar/` the app. `App.swift` wires it up and has the database location.
  - `Taskbar/` the panel, its views, and `TaskbarModel` (what shows, what a click does), and `Overlays`: only one of the thumbnail picker, a menu, a widget popup, and Start shows at a time. A new overlay registers there (`App.connectOverlays`) and calls `opening(_:)` as it shows; never make one overlay close another directly.
  - `Flyout/` the thumbnail picker: `ThumbnailPicker` (which app icon it shows, hover and leave timing; owned by `TaskbarModel` as `model.picker`, which finds windows through `entries(on:)`), `FlyoutController` (the panel and Peek), and `Thumbnails` (window pictures, shared with the window switcher). Picking or closing a window stays on `TaskbarModel`. Do not name a type `Picker`: SwiftUI has one.
  - `Switcher/` the Windows 11-style window switcher (Alt+Tab): `SwitcherModel` (MRU session, quick-tap 120 ms delay, stepping, grid navigation), `SwitcherTap` (dedicated keyboard `CGEventTap` with shortcut recording mode), `SwitcherController` (pre-warmed panel, display placement; the cards stay in the hidden panel, by place and with still pictures, because making them again costs about 3 ms each), `SwitcherView` (wrapping thumbnail grid), `ShortcutRecorder`, and `KeyLabels` (`UCKeyTranslate`).
  - `Widgets/` the widgets on the main taskbar's right end. `TaskbarWidget` is the protocol every widget conforms to; `WidgetStore` (placed list, drag, popups), `WidgetArea`, `WidgetDrawer`, and `WidgetPopups` know widgets only through it. To add a widget: one new file with a class conforming to `TaskbarWidget`, and one line in `WidgetRegistry.make`. Nothing else changes.
  - `Start/` the Start button and Start: `StartModel` (open, pins, Recommended, All), `StartController` (the panel), `StartSource` (apps, recent files, account; `SampleStartSource` in test runs), and `SystemActing` (lock, sleep, restart; recorded in test runs).
  - `System/` Accessibility: `WindowScanner` reads and controls other apps' windows on its own queue, `LiveWindows` keeps the model in step, `Permissions` is the Permissions window.
  - `UI/OverlayPanel.swift` the panel of the thumbnail picker, Start, widget popups, and the window switcher. Close one with `dismiss`, and call `cancelDismiss` when it opens again; `closes(onOutsideClick:onEscape:)` installs the monitors.
  - `UI/Tokens.swift` every Windows 11 size, color, and timing (`Win11`).
  - `UI/Transparency.swift` `SurfaceBackground`, the one background of the taskbar, Start, menus, the thumbnail picker, and widget popups: solid, or the chosen transparency type. A new type is a case of `TransparencyKind` (RebarKit), its tint in `TransparencyKind.tint` (drawn by `Win11.surfaceTint`, Strength included), and its view here. `UI/Wallpapers.swift` makes each display's blurred wallpaper for Mica, off the main thread: captured with every window left out when Screen Recording is allowed, else read from its file (`SeedData.wallpaper` in test runs); while Mica is in use it is made again when a display's wallpaper changes (`WallpaperWatch`).
- `Sources/RebarKit/` rules with no SwiftUI or AppKit: which app icons show (`Taskbar`), what a click does (`Click`), window counting and quit-on-last-window timing (`Windows`), browser profiles (`Profiles`), how windows clear the taskbar (`Nudge`), which window comes forward after a minimize (`Minimize`), which minimized windows are only tabs (`WindowTabs`), when a full-screen window hides it (`Cover`), diagonal picker aim (`PickerAim`), widget list, layout, calendar grid, and player rules (`Widgets`), transparency effects (`Transparency`), Start's pins, Recommended, and app categories (`Start`), and the window switcher's shortcuts, MRU history, grid navigation, and layout (`Switcher`). Tests in `Tests/RebarKitTests/`.
- `Package.swift` a Swift package. There is no Xcode project.
- `build.sh` builds, signs, and installs `/Applications/Rebar.app`. The version comes from `VERSION`, the build number from the commit count.
- `install.sh` installs or updates the latest release for people without the source (`curl … | bash`): curl leaves no quarantine flag, so the unnotarized app opens without Open Anyway. The README, the release notes (`workflows/release.yml`), and the site's Install window show its one-line command.
- `tools/release.sh patch|minor|major` bumps `VERSION`, commits, and tags `vX.Y.Z`; pushing the tag publishes a GitHub release with the dmg (`workflows/release.yml`). Before you run it, write `docs/releases/X.Y.Z.md`: what changed for the person using Rebar, in words from the glossary, without refactors, tests, or story numbers. `tools/make_dmg.sh` packs the dmg locally.
- `Icon/AppIcon.icon` the app icon, an Icon Composer file (JSON plus SVG layers). `build.sh` compiles it with `tools/make_icon.sh`; `tools/icon_review.sh` renders every look into one PNG.
- `.github/` CI (`workflows/ci.yml`: build, unit tests, grid lint, self-test on macOS 26), releases (`workflows/release.yml`), the Bug form, and the rules for main (`rulesets/`). `tools/github-public.sh` applies the rules once the repository is public.
- `site/` the launch page: plain HTML, CSS, and JavaScript, with a working copy of the taskbar. No build step. Preview it with `python3 -m http.server --directory site`. Its sizes and colors follow `Tokens.swift`, its words `docs/GLOSSARY.md`; when the app's behavior changes, change the copy too. `windows-taskbar-on-mac.html` and `ubar-alternative.html` are plain pages for people who search; a new page also goes in `sitemap.xml`. `social.png` is the picture shown with a shared link.
- `docs/` the brief, the screen index, and the user stories, when they exist.

## Build and check

- Build and install: `./build.sh`. Add `--open` to restart the app with the new build. The build shows warnings; fix them.
- Unit tests: `swift test --scratch-path ~/Library/Developer/Rebar/test-build`.
- Self-test (the app's real functions on a /tmp store): `tools/selftest.sh`. Exit 0 when every check passes. Add a check for every story with logic in its area file under `Sources/Rebar/SelfTest/`.
- After every UI change, take snapshots with sample data and look at them: `tools/snap.sh`.
  It writes `/tmp/Rebar-shots/<page>-light.png` and `-dark.png` for every case of `Snapshot.Page` (taskbar states and the Permissions window), then quits. `APP_SNAPSHOT_PAGES=bar-default,permissions tools/snap.sh` limits the pages.
  For a new state or window, add a case to `Snapshot.Page`.
- `Rebar --windows` lists every window Accessibility reports (role, subrole, minimized) and the app icons the taskbar shows; from a terminal without Accessibility it asks the running copy. Start there when a window is missing.
- `Rebar --perf` asks the running copy to time its live thumbnails (first pictures, Peek, an open picker's CPU, the longest main-thread block). Run it before and after any change to `Flyout/Thumbnails.swift` and put both in the commit message.
- `Rebar --perf start` times Start only (first frame after a click, each view of All, a category, scrolling; "blocks" is the longest the main thread was kept). Run it before and after any change to `Start/` views and put both in the commit message. Icons in Start come from `IconPictures` (`UI/IconPictures.swift`), drawn once per size and look, never `Image(nsImage:)` on an NSWorkspace icon.
- `Rebar --perf switcher` times the window switcher (cold and warm open-to-first-frame and longest main-thread block). Run it before and after any change to `Switcher/` views.
- With `APP_STORE` set the app never reads or touches real windows: it shows `SeedData.windows` and records clicks (`RecordingActions`); widgets use a fixed time, `SampleEvents`, and `SamplePlayers`, never EventKit or AppleScript. Real window behavior needs Accessibility and a person; `Rebar --windows` prints what the scanner sees.
- Snapshots, seed data, and the self-test refuse to run without `APP_STORE` in /tmp.
- Never test against the real database in `~/Library/Application Support/Rebar/`.
- Then check the grid: `tools/grid-lint.sh` and `swift tools/check-layout.swift /tmp/Rebar-shots/*-layout.json`. Both print PASS.
- A change is done when the build has no errors, the grid checks pass, and you looked at the light and dark snapshots.

## Design rules

- The taskbar looks like Windows 11, built from its own parts. Every size, color, radius, and duration comes from `Win11` in `UI/Tokens.swift`; never hard-code one in a view. The indicator uses the Mac's accent color.
- Ordinary windows (Permissions, later Settings) use Apple's controls and system styles.
- Words on screen come from `docs/GLOSSARY.md`.
- Compare accents: add `APP_ACCENT=<id>` to the snapshot command.
- Spacing comes from `Space` in `UI/Grid.swift`, on a 4 pt grid. Mark custom pages and cards with `.gridArea` and `.gridProbe`.
- Windows open calm: `.noInitialFocus()` on every window and sheet (no focus ring or selected text on open), `.fitsContent()` on sheets and Settings tabs (no scroll bar with nothing to scroll). System scroll bars. Both in `UI/WindowBehavior.swift`.
- Taskbar settings (`Taskbar/SettingsView.swift`) is a sidebar of pages, one per kind of setting (`SettingsPage`), and one grouped Form per page. A new setting goes on the page of its kind; a new page needs a case in `SettingsPage` and in `Snapshot.Page`.
- Window chrome (title bar, toolbar, sidebar, menus, sheets) stays system. Buttons use system styles, like `.borderedProminent`.
- Colors: `.primary`, `.secondary`, `.tint`, and system colors. Never fixed grays or white for text.
- The app has no menu bar. Actions live in the app icon's jump menu and the taskbar's own right-click menu.
- `Label` for icon and text pairs. SF Symbols for icons.
- `ContentUnavailableView` for empty states.
- Liquid Glass belongs to floating controls only, never to content.

## Skills

The bama plugin has a skill for each step: `mac-design` (design rules),
`design-system` (accent and tokens), `layout-grid`, `ux-design`,
`swift-swiftui`, `os-integrations`, `performance`, `build-and-verify`,
`test-mac-app`, `app-icon`, `user-stories`, and `improve-loop`. Use them.

## Git

- Commit after each working change, with a message that says what the user can now do.
