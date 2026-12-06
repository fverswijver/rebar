# WindifyBar stories

Source: `docs/BRIEF.md`. No research matrix and no screen index yet, so
`Screens:` names the snapshot pages that will show each story.

Check tags: `[snap]` snapshot, `[unit]` unit test, `[self]` in-app
self-test, `[manual]` a person must try it.

## M1 Core loop: one bar, one icon per app

Ends with: a bar on the main display that switches, minimizes, and
restores windows, and remembers pinned apps.

### S-001 Grant Accessibility on first run
As the user, I open WindifyBar for the first time and grant Accessibility
so it can see and control windows.
Screens: permissions.png
Acceptance:
- [snap] A permissions window lists Accessibility with its state and a button that opens the right System Settings pane.
- [self] The state turns to granted within two seconds of granting, without a relaunch.
- [manual] Until it is granted, the bar shows pinned apps only and no window is touched.
UX:
- Flow: first launch, or "Permissions…" in the taskbar menu -> Permissions window -> "Open System Settings" -> user allows -> row shows a checkmark and "Allowed" -> window closes itself when all rows are allowed; closing it early is always possible
- Surface: new window (self-contained task kept open beside System Settings)
- States: not allowed "WindifyBar needs Accessibility to show and switch your windows." with the button; allowed: checkmark plus "Allowed"; no loading state
- Words: title "Permissions", row "Accessibility", button "Open System Settings", status "Allowed" / "Not allowed"
- Access: button is the default (Return); status is a word and an icon, not color alone; VoiceOver "Accessibility, not allowed"
Check: all lines pass; the user tried the real-window behavior on 2026-12-07.
Status: done

### S-002 See the bar at the bottom of the main display
As the user, I see a 48 pt Windows 11 style bar across the bottom of the
main display, above all normal windows, on every Space.
Screens: bar-empty.png
Depends: S-001
Acceptance:
- [snap] The bar spans the display's full width, 48 pt high, flush with the bottom edge.
- [manual] It stays visible when switching Spaces and never takes keyboard focus.
- [self] The app has no Dock icon and no main window.
UX:
- Flow: launch -> taskbar appears on the main display -> stays until Quit WindifyBar
- Surface: panel (a tool kept open beside the work); non-activating, joins all Spaces
- States: empty: a taskbar with no app icons is still drawn at full width, so the strip never looks broken
- Words: none on the taskbar itself
- Access: VoiceOver names the panel "Taskbar"; Reduce Transparency swaps Mica for a solid fill
Check: all lines pass; the user tried the real-window behavior on 2026-12-07.
Status: done

### S-003 See one icon per app with open windows
As the user, I see one centered icon for each app that has at least one
window on the current Space, however many windows it has.
Screens: bar-default.png
Depends: S-002
Acceptance:
- [unit] Three windows of one app produce one icon; apps with no standard windows produce none.
- [snap] Icons are 32 pt by default (see S-037; Mac icons carry a margin) in 40 pt cells on a 44 pt pitch, centered as a group: pinned apps first, then launch order.
- [self] Opening or closing an app's only window adds or removes its icon within half a second.
UX:
- Flow: a window opens -> its app icon appears at the right end of the group -> last window closes -> app icon leaves and the group re-centers
- Surface: inline on the taskbar
- States: too much: when app icons do not fit, cells shrink down to 28 pt, then the group clips at both ends (snapshot bar-crowded, 40 apps); an overflow chevron is in Later; new icons fade in, with no slide under Reduce Motion
- Words: tooltip is the app name only, as on Windows 11, shown when no thumbnail picker is available
- Access: each app icon is a button; VoiceOver "Safari, 3 windows"
Check: all lines pass; the user tried the real-window behavior on 2026-12-07.
Status: done

### S-004 See which app is running and which is active
As the user, I tell running and active apps apart by the pill under the
icon.
Screens: bar-default.png, bar-active.png
Depends: S-003
Acceptance:
- [snap] A running app has a short gray pill; the frontmost app has a wide accent pill and a lit cell background.
- [self] Switching apps with Command-Tab moves the wide pill within a quarter second.
UX:
- Flow: any app switch (click, Command-Tab, Mission Control) -> indicator widens under the new active app and shrinks under the old one
- Surface: inline on the app icon
- States: closed pinned app: no indicator; running: short gray; active: wide accent plus lit cell; minimized-only app: short gray
- Words: none
- Access: width and the lit cell carry the meaning, not color alone; VoiceOver adds "active" or "running" to the app icon's value
Check: all lines pass; the user tried the real-window behavior on 2026-12-07.
Status: done

### S-005 Click an icon to focus a single-window app
As the user, I click the icon of an app with one window and that window
comes to the front.
Screens: bar-active.png
Depends: S-004
Acceptance:
- [self] The window becomes key and its app frontmost.
- [manual] It works for a window partly covered by other apps' windows.
UX:
- Flow: click the app icon -> window is focused -> indicator goes wide; clicking the previous app's icon is the way back
- Surface: inline (acts on something already on screen)
- States: error: if the window cannot be focused (app not responding), the app icon shakes once and nothing else changes; done: the wide indicator in the same frame
- Words: none
- Access: VoiceOver action "Focus"; the click never moves keyboard focus into the taskbar
Check: all lines pass; the user tried the real-window behavior on 2026-12-07.
Status: done

### S-006 Click the active app's icon to minimize its window
As the user, I click the icon of the single-window app I am in and its
window minimizes.
Screens: bar-default.png
Depends: S-005
Acceptance:
- [self] The window's minimized state becomes true.
- [snap] The icon stays on the bar with the short gray pill.
- [unit] An app whose only window is minimized still counts as having a window.
UX:
- Flow: click the active app's icon -> window minimizes toward its app icon -> indicator goes short gray; click again restores (S-007)
- Surface: inline
- States: a window that cannot be minimized (no minimize button, or a sheet is open): the click does nothing; done: the window is gone and the indicator is short
- Words: none
- Access: VoiceOver action "Minimize" when the app is active; Reduce Motion uses a fade, not the scale animation
Check: all lines pass; the user tried the real-window behavior on 2026-12-07.
Status: done

### S-007 Click an icon to restore a minimized window
As the user, I click the icon of an app whose only window is minimized and
it comes back, focused.
Screens: bar-active.png
Depends: S-006
Acceptance:
- [self] The window is unminimized and key after one click.
- [unit] Click on a single-window app resolves to focus, minimize, or restore from its state (active, minimized).
UX:
- Flow: click the app icon of a minimized window -> window restores from its app icon and is focused -> indicator goes wide; click again minimizes
- Surface: inline
- States: done: window back at its old frame; if that frame now overlaps the taskbar it is nudged (S-010)
- Words: none
- Access: VoiceOver action "Restore", value "minimized"
Check: all lines pass; the user tried the real-window behavior on 2026-12-07.
Status: done

### S-008 Pin an app so it stays on the bar
As the user, I right-click an icon and choose "Pin to taskbar", and the
icon stays after the app closes and after WindifyBar restarts.
Screens: bar-default.png, jump-menu.png
Depends: S-003
Acceptance:
- [snap] A pinned app that is not running shows its icon with no pill.
- [unit] Pinned apps and their order survive a restart.
- [self] "Unpin from taskbar" removes a closed app's icon at once.
UX:
- Flow: right-click or Control-click an app icon -> jump menu -> "Pin to taskbar" -> the item reads "Unpin from taskbar" next time; unpin is the way back
- Surface: jump menu (a few choices tied to one control); in M1 it holds only the pin item, S-022 adds the rest
- States: empty: with no pinned apps and no windows the taskbar is blank, and its own menu (S-031) is the way in; done: the app icon stays after its app closes
- Words: "Pin to taskbar", "Unpin from taskbar" (Windows 11 sentence case, see glossary)
- Access: the menu opens from the keyboard with VoiceOver's menu command; items read as written
Check: all lines pass; the user tried the real-window behavior on 2026-12-07.
Status: done

### S-009 Click a pinned app to launch it
As the user, I click a pinned app that is not running and it opens.
Screens: bar-default.png
Depends: S-008
Acceptance:
- [self] The app launches and the icon gains a pill when its first window appears.
- [snap] While launching, the pill pulses as on Windows 11.
UX:
- Flow: click a closed pinned app -> indicator pulses while it opens -> first window appears, indicator goes wide
- Surface: inline
- States: loading: pulsing indicator, stops after 10 seconds if no window appears; error: an app that has been deleted shows a "?" icon and the click offers only "Unpin from taskbar"
- Words: tooltip is the app name
- Access: VoiceOver action "Open"; Reduce Motion shows a steady short indicator, no pulse
Check: all lines pass; the user tried the real-window behavior on 2026-12-07.
Status: done

### S-010 Keep windows out from behind the bar
As the user, I zoom or drag a window to the bottom and it never sits
behind the bar.
Screens: bar-default.png
Depends: S-002
Acceptance:
- [self] A window whose frame overlaps the bar strip is resized or moved up within half a second of the drag or zoom ending.
- [unit] The nudge keeps the window's top edge and width; only height or y changes.
- [manual] Full-screen windows are left alone and the bar hides on a full-screen Space.
UX:
- Flow: user drops or zooms a window over the taskbar strip -> window is nudged once the mouse is released -> user can drag again; never nudged mid-drag
- Surface: none (acts on other apps' windows)
- States: a window that refuses the nudge (fixed size, or taller than the free area) is moved up as far as it goes and then left alone, with no retry loop
- Words: none
- Access: the nudge is a short animation, instant under Reduce Motion; keyboard-moved windows get the same nudge
Check: all lines pass; the user tried the real-window behavior on 2026-12-07.
Status: done

## M1b Settings from first use

Feedback from the first day of use: the app icons are too small, and the
taskbar should be able to stay dark.

### S-035 Choose the size of the taskbar and its app icons
As the user, I open Taskbar settings and pick a size, and the taskbar and
its app icons scale together.
Screens: settings.png, bar-large.png
Depends: S-002
Acceptance:
- [snap] Settings has a "Size" menu with 100%, 125%, 150%, 175%, and 200%; 125% is the default.
- [snap] At 150% the taskbar is 72 pt high and every part (cell, icon, indicator, gap) is 1.5 times its 100% size.
- [self] Changing the size resizes the taskbar at once and is kept after a restart.
- [unit] The strip that windows are kept out of follows the chosen size.
UX:
- Flow: right-click the taskbar > "Taskbar settings" -> Settings window -> Size menu -> the taskbar resizes as soon as a size is picked; picking the old size is the way back
- Surface: inline menu in the Settings window (changes one value on something already on screen)
- States: none beyond the five sizes
- Words: window title "Taskbar Settings", label "Size", values "100%" to "200%"
- Access: a standard pop-up button; VoiceOver "Size, 125%"
Check: all lines pass in the self-test (across a restart) and the snapshots.
Status: done

### S-036 Keep the taskbar light or dark
As the user, I pick System, Light, or Dark in Taskbar settings, and the
taskbar keeps that look whatever the Mac's appearance is.
Screens: settings.png, bar-forced-dark.png
Depends: S-002
Acceptance:
- [snap] Settings has an "Appearance" control with System, Light, and Dark; System is the default.
- [snap] With Dark chosen and the Mac in light mode, the taskbar is dark.
- [self] The choice applies at once and is kept after a restart.
UX:
- Flow: Taskbar settings -> Appearance -> the taskbar changes at once; System is the way back
- Surface: inline segmented control in the Settings window
- States: System follows the Mac, including a switch at sunset
- Words: label "Appearance", values "System", "Light", "Dark"
- Access: a standard segmented control; VoiceOver "Appearance, Dark, 3 of 3"
Check: all lines pass in the self-test (across a restart) and the snapshots.
Status: done

### S-037 Choose how large the app icons are inside the taskbar
As the user, I pick an icon size in Taskbar settings, so the app icons
fill more of the taskbar without making the taskbar itself taller.
Screens: settings.png, bar-icons-small.png, bar-default.png, bar-icons-large.png
Depends: S-035
Acceptance:
- [snap] Settings has an "Icon size" menu with Small, Medium, and Large; Medium is the default.
- [snap] At 100% Size the icons are 28, 32, and 36 pt in the same 40 pt cell; the taskbar's height does not change.
- [self] The choice applies at once, scales with Size, and is kept after a restart.
UX:
- Flow: Taskbar settings -> Icon size -> the app icons resize at once; the old value is the way back
- Surface: inline menu in the Settings window, under Size
- States: none beyond the three sizes
- Words: label "Icon size", values "Small", "Medium", "Large"
- Access: a standard pop-up button; VoiceOver "Icon size, Medium"
Check: all lines pass in the self-test (across a restart) and the snapshots. From the user's comment on 2026-12-07 that the icons were a little small for the taskbar; Medium is larger than the first build's 28 pt.
Status: done

## M2 Many windows: thumbnails

Ends with: apps with several windows are as easy to switch as on Windows 11.

### S-011 Grant Screen Recording for thumbnails
As the user, I grant Screen Recording so thumbnails show live window
content.
Screens: permissions.png, flyout-no-permission.png
Depends: S-001
Acceptance:
- [snap] The permissions window lists Screen Recording with its state.
- [snap] Without it, thumbnails show the app icon and window title on a plain card.
Check: [snap] lines pass. Needs a person: allow Screen Recording and see real window pictures.
Confirmed: the user tried it with real windows on 2026-12-07.
Status: done

### S-012 Hover an icon to see window thumbnails
As the user, I rest the pointer on a running app's icon and a flyout shows
one thumbnail per window, each with its title.
Screens: flyout-one.png, flyout-many.png
Depends: S-011, S-003
Acceptance:
- [snap] The flyout appears centered above the icon after 400 ms, one card per window, title and app icon on top.
- [self] Thumbnails refresh at least once a second while the flyout is open.
- [manual] Moving the pointer from the icon into the flyout keeps it open; leaving both closes it.
Check: [snap] passes with sample pictures; open and close timing passes in the self-test. Needs a person with Screen Recording allowed: live pictures that refresh.
Confirmed: the user tried it with real windows on 2026-12-07.
Status: done

### S-013 Click a thumbnail to switch to that window
As the user, I click a thumbnail and that exact window comes forward.
Screens: flyout-many.png
Depends: S-012
Acceptance:
- [self] Only the picked window is raised, and it is unminimized first if needed.
- [self] The flyout closes after the click.
Check: [self] lines pass with recorded actions. Needs a person: the picked real window comes forward.
Confirmed: the user tried it with real windows on 2026-12-07.
Status: done

### S-014 Click a multi-window icon to open the picker
As the user, I click the icon of an app with several windows and the
thumbnail picker opens and stays until I pick.
Screens: flyout-many.png
Depends: S-013
Acceptance:
- [unit] Click on an app with two or more windows resolves to "open picker", never focus or minimize.
- [manual] The picker stays open when the pointer leaves it; a click elsewhere or Escape closes it.
Check: [unit] and the self-test pass (stays open when the pointer leaves, closes on pick). Needs a person: Escape and a click elsewhere close it.
Confirmed: the user tried it with real windows on 2026-12-07.
Status: done

### S-015 Close a window from its thumbnail
As the user, I hover a thumbnail and click its close button, or
middle-click the thumbnail, to close that window.
Screens: flyout-hover-close.png
Depends: S-012
Acceptance:
- [snap] A close button shows in the hovered card's top-right corner, red on hover.
- [self] The window closes and its card leaves the flyout; the flyout closes when no cards remain.
Check: the self-test covers close and middle-click with recorded actions. Needs a person: the close button shows on hover, red under the pointer, and a real window closes.
Confirmed: the user tried it with real windows on 2026-12-07.
Status: done

### S-016 Peek at a window by hovering its thumbnail
As the user, I hover a thumbnail and see that window at full size in
place, without switching to it.
Screens: flyout-many.png
Depends: S-012
Acceptance:
- [manual] After 500 ms on a card, the window shows at its real position and other windows fade out.
- [self] Moving off the card restores the previous view and focus.
Check: built as a dimmed overlay with the window's live picture at its real place; nothing is focused or moved. Needs a person with Screen Recording allowed.
Confirmed: the user tried it with real windows on 2026-12-07.
Status: done

### S-017 Command-click to cycle an app's windows
As the user, I Command-click a multi-window icon and each click brings the
app's next window forward.
Screens: bar-active.png
Depends: S-014
Acceptance:
- [unit] The cycle follows most-recently-used order and wraps.
- [self] No picker opens on Command-click.
Check: [unit] and [self] pass. Built as Command-click: on a Mac, Control-click is a right-click and opens the jump menu. Needs a person: real windows cycle.
Confirmed: the user tried it with real windows on 2026-12-07.
Status: done

## M3 Displays and Spaces

Ends with: every display has its own bar following the Windows 11 rule.

### S-018 See a bar on every display
As the user, I see a bar at the bottom of each connected display.
Screens: bar-default.png, bar-secondary.png
Depends: S-002
Acceptance:
- [self] Connecting or removing a display adds or removes its bar within two seconds.
- [unit] Changing the main display swaps which bar is the main one.
Check: the self-test adds a second taskbar for a made-up display. Needs a person with two displays: connect and remove one, and change the main display.
Confirmed: the user tried it with real windows on 2026-12-07.
Status: done

### S-019 See only that display's apps on a secondary bar
As the user, a secondary display's bar shows only apps with a window on
that display, while the main bar shows every app.
Screens: bar-secondary.png
Depends: S-018
Acceptance:
- [unit] An app with windows on both displays appears on both bars; one with windows only on the main display appears on the main bar only.
- [unit] A window belongs to the display that holds most of its area.
- [self] Dragging a window to another display updates both bars within half a second.
- [snap] Pinned apps show on the main bar only when they have no window.
Check: [unit] and [snap] pass. Needs a person with two displays: drag a window across and watch both taskbars.
Confirmed: the user tried it with real windows on 2026-12-07.
Status: done

### S-020 Icons act on that display's windows
As the user, a click or hover on a secondary bar counts only that
display's windows; the main bar counts all of them.
Screens: flyout-secondary.png
Depends: S-019, S-014
Acceptance:
- [unit] An app with one window on the secondary display and two on the main one is single-window on the secondary bar and multi-window on the main bar.
- [snap] The secondary bar's flyout lists only that display's windows.
Check: [unit], the self-test, and flyout-secondary pass.
Status: done

### S-021 See only the current Space's windows
As the user, each bar shows the apps with windows on the Space that
display is showing.
Screens: bar-default.png
Depends: S-003
Acceptance:
- [unit] A window on another Space does not create an icon or a thumbnail.
- [self] Switching Space updates the icons within half a second.
- [manual] With "Displays have separate Spaces" on, each bar follows its own display's Space.
Check: Accessibility lists only windows on the Space each display shows, so no filter of our own exists to unit test. Needs a person: switch Spaces and watch the app icons.
Confirmed: the user tried it with real windows on 2026-12-07.
Status: done

## M4 Pin, launch, close

Ends with: the bar fully replaces Sidebar for starting and closing apps.

### S-022 Open the jump menu with right-click
As the user, I right-click an icon and get the app's menu.
Screens: jump-menu.png, jump-menu-closed.png
Depends: S-008
Acceptance:
- [snap] Running app: app name (new window), "Pin to taskbar" or "Unpin from taskbar", "Close window" or "Close all windows".
- [snap] Closed pinned app: app name (opens it) and "Unpin from taskbar".
- [self] "Close all windows" closes every window of the app on the current Space.
Check: Close all windows passes in the self-test. The menu has the app's name (new window, or open when closed), Pin or Unpin, and Close window or Close all windows. Needs a person: right-click an app icon.
Confirmed: the user tried it with real windows on 2026-12-07.
Status: done

### S-023 Open a new window with middle-click or Shift+click
As the user, I middle-click or Shift+click a running app's icon and it
opens a new window.
Screens: bar-active.png
Depends: S-005
Acceptance:
- [self] The app gets a new window through its New Window menu command or Command-N.
- [manual] For an app with no such command, nothing happens and nothing beeps.
Check: Shift-click and middle-click pass with recorded actions. The new window comes from the app's Command-N menu item, whatever its name. Needs a person.
Confirmed: the user tried it with real windows on 2026-12-07.
Status: done

### S-024 Drag icons to reorder them
As the user, I drag an icon sideways and the others make room.
Screens: bar-drag.png
Depends: S-008
Acceptance:
- [snap] The dragged icon lifts and neighbours slide by one cell.
- [unit] The new order is saved for pinned apps and kept for running apps until they close.
Check: [unit], the self-test, and bar-drag pass. Only the main taskbar's app icons can be dragged. Needs a person: drag with a real mouse.
Confirmed: the user tried it with real windows on 2026-12-07.
Status: done

### S-025 Quit an app when its last window closes
As the user, I close an app's last window and the app quits, so no app
runs without an icon.
Screens: bar-default.png
Depends: S-003
Acceptance:
- [unit] The app is quit only after it has had zero windows on every Space for three seconds, and never while it is launching.
- [unit] Apps on the exception list, apps with no Dock icon, and Finder are never quit.
- [self] A window minimized or on another Space keeps the app alive.
Check: [unit] passes. Windows on other Spaces are counted from the window server. Can be turned off in Taskbar settings. Needs a person: close an app's last window and watch it quit after three seconds.
Confirmed: the user tried it with real windows on 2026-12-07.
Status: done

### S-026 Keep chosen apps running without windows
As the user, I add an app to the "Keep running" list in Settings so it
is not quit on last window.
Screens: settings.png
Depends: S-025
Acceptance:
- [snap] Settings shows the list with add and remove buttons.
- [unit] The list survives a restart and starts with Finder.
- [snap] A kept app with no windows shows on the main bar only if pinned.
Check: [snap] and the self-test pass; the list is kept in the app's settings.
Status: done

## M5 System

### S-027 See an app ask for attention
As the user, I see an icon flash orange when its app wants attention.
Screens: bar-attention.png
Depends: S-004
Acceptance:
- [snap] The cell flashes orange a few times, then stays orange until the app is activated.
- [self] An app that is not on the current Space still gets an icon while it wants attention.
Check: [snap] bar-attention passes. macOS has no public signal for a bouncing Dock icon, so attention means: a badge appears or changes on an app in the background. An app with no window on this Space gets no icon for it. Needs a person.
Confirmed: the user tried it with real windows on 2026-12-07.
Status: done

### S-028 See an app's unread badge
As the user, I see the app's Dock badge on its bar icon.
Screens: bar-badge.png
Depends: S-003
Acceptance:
- [snap] The badge sits on the icon's bottom-right corner, Windows 11 style.
- [self] A badge change shows on the bar within two seconds.
Check: [snap] bar-badge passes. Badges are read from the Dock's items every two seconds. Needs a person: a real unread count.
Confirmed: the user tried it with real windows on 2026-12-07.
Status: done

### S-029 Hide the Dock while WindifyBar runs
As the user, the Dock is out of the way while the bar runs and comes back
when I quit WindifyBar.
Screens: bar-default.png
Depends: S-002
Acceptance:
- [self] On launch the Dock is set to auto-hide with a long delay; the previous values are saved.
- [self] On quit, and on the next launch after a crash, the saved values are restored.
Check: built as a setting, off by default, because it changes the Dock's own settings and restarts the Dock. Not run by the agent. Needs a person: turn it on, quit WindifyBar, and see the Dock come back.
Confirmed: the user tried it with real windows on 2026-12-07.
Status: done

### S-030 Start with the Mac
As the user, I turn on "Open at login" in Settings.
Screens: settings.png
Acceptance:
- [self] The toggle matches the system login item state.
Check: the toggle reads the system's login item state. Not run by the agent, so the user's login items are untouched. Needs a person.
Confirmed: the user tried it with real windows on 2026-12-07.
Status: done

### S-031 Quit or open Settings from the bar
As the user, I right-click empty bar space and choose "Taskbar settings",
"Permissions…", or "Quit WindifyBar".
Screens: bar-menu.png
Depends: S-002
Acceptance:
- [manual] The menu has those three items.
- [manual] Quit removes every taskbar. Restoring the Dock belongs to S-029.
Check: built with S-035; the user used the menu on 2026-12-07 to reach Permissions and Quit.
Status: done

## M6 Polish

### S-032 Hover and press states match Windows 11
As the user, cells respond to hover and press as on Windows 11.
Screens: bar-hover.png, bar-pressed.png
Depends: S-004
Acceptance:
- [snap] Hover lights the cell with a rounded 4 pt background; press dims it and shrinks the icon slightly.
- [snap] Pill width changes animate over about 150 ms.
Check: hover, active, and pressed states are built from the Windows 11 tokens; pill width animates over 150 ms. Needs a person to judge against Windows 11.
Confirmed: the user tried it with real windows on 2026-12-07.
Status: done

### S-033 Bar follows light and dark appearance
As the user, the bar uses the Windows 11 light or dark Mica look to match
the Mac's appearance.
Screens: bar-default.png (light and dark)
Depends: S-002
Acceptance:
- [snap] Both appearances match the Windows 11 reference colors within the design kit's tolerance.
Check: every taskbar snapshot exists in light and dark, and S-036 adds a fixed Light or Dark.
Status: done

### S-034 App icon
As the user, WindifyBar has its own icon in Settings and System Settings.
Screens: none
Acceptance:
- [manual] The icon shows in System Settings under Accessibility and Login Items.
Check: a taskbar with three app icons and an indicator, on blue; reviewed in the Default, Dark, Tinted, and Clear looks and at 32 and 16 pt. Needs a person: see it in System Settings.
Confirmed: the user tried it with real windows on 2026-12-07.
Status: done

## Dropped
- Accounts, sync, sharing, analytics, onboarding tour: one user, one Mac.
- Windows jump list of recent files and tasks: needs per-app integrations.

## Later
- Overflow chevron when app icons do not fit even at the smallest cell size.
- Start button, launcher, and search.
- Clock, tray area, and show-desktop corner.
- Number shortcuts (Win+1 style).
- Auto-hide, left alignment, top or side placement.
- "All Spaces" mode; never-combine and labelled buttons.
