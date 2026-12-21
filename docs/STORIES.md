# Rebar stories

Source: `docs/BRIEF.md`. No research matrix and no screen index yet, so
`Screens:` names the snapshot pages that will show each story.

Check tags: `[snap]` snapshot, `[unit]` unit test, `[self]` in-app
self-test, `[manual]` a person must try it.

## M1 Core loop: one bar, one icon per app

Ends with: a bar on the main display that switches, minimizes, and
restores windows, and remembers pinned apps.

### S-001 Grant Accessibility on first run
As the user, I open Rebar for the first time and grant Accessibility
so it can see and control windows.
Screens: permissions.png
Acceptance:
- [snap] A permissions window lists Accessibility with its state and a button that opens the right System Settings pane.
- [self] The state turns to granted within two seconds of granting, without a relaunch.
- [manual] Until it is granted, the bar shows pinned apps only and no window is touched.
UX:
- Flow: first launch, or "Permissions…" in the taskbar menu -> Permissions window -> "Open System Settings" -> user allows -> row shows a checkmark and "Allowed" -> window closes itself when all rows are allowed; closing it early is always possible
- Surface: new window (self-contained task kept open beside System Settings)
- States: not allowed "Rebar needs Accessibility to show and switch your windows." with the button; allowed: checkmark plus "Allowed"; no loading state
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
- Flow: launch -> taskbar appears on the main display -> stays until Quit Rebar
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
icon stays after the app closes and after Rebar restarts.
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
- [snap] Settings has a "Size" slider from 100% to 200% in steps of 1%, with the value beside it; 125% is the default. (A menu of five sizes until 2026-12-07.)
- [self] A size between the old steps, such as 137%, works; the taskbar's height is whole points.
- [manual] The taskbar follows the slider while it is dragged; windows are moved clear of it only when the drag ends.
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
- [snap] Settings has an "Icon size" slider from 24 to 38 pt in steps of 1 pt, with the value beside it; 32 pt is the default. (A menu of Small, Medium, and Large until 2026-12-07; an old choice becomes 28, 32, or 36 pt.)
- [snap] The icons change size in the same 40 pt cell; the taskbar's height does not change.
- [self] The choice applies at once, scales with Size, and is kept after a restart.
UX:
- Flow: Taskbar settings -> Icon size -> the app icons resize at once; the old value is the way back
- Surface: inline menu in the Settings window, under Size
- States: none beyond the three sizes
- Words: label "Icon size", values "Small", "Medium", "Large"
- Access: a standard pop-up button; VoiceOver "Icon size, Medium"
Check: all lines pass in the self-test (across a restart) and the snapshots. From the user's comment on 2026-12-07 that the icons were a little small for the taskbar; Medium is larger than the first build's 28 pt.
Status: done

### S-067 Give large app icons room: Icon spacing and Icon lift
As the user, I set how far apart the app icons are and how high they sit,
so large icons at a small Size do not press against the indicator or each other.
Screens: settings.png, bar-icons-large.png, bar-icons-spaced.png
Depends: S-037
Acceptance:
- [snap] Settings has an "Icon spacing" slider from 4 to 16 pt (4 pt, Windows 11's own, is the default) and an "Icon lift" slider from 0 to 6 pt (2 pt is the default), each in steps of 1 pt with the value beside it.
- [snap] With the default Icon lift the largest icon (38 pt) ends above the indicator.
- [snap] Icon lift moves the icons and the Start button's picture up inside their cells; the cells, the indicator, and the taskbar's height do not change.
- [self] Both choices apply at once, scale with Size, and are kept after a restart.
- [unit] A crowded taskbar gives up the extra Icon spacing first; cells shrink only after the gap is back to 4 pt.
UX:
- Flow: Taskbar settings -> Icon spacing or Icon lift -> the taskbar follows while the slider moves; the old value is the way back
- Surface: inline sliders in the Settings window, under Icon size
- States: a crowded taskbar shows less spacing than chosen
- Words: labels "Icon spacing", "Icon lift"; values in pt
- Access: standard sliders; VoiceOver "Icon spacing, 8 pt"
Check: all lines pass in the unit tests, the self-test (across a restart), and the snapshots. From the user's comment on 2026-12-08 that large icons at 100% Size pushed against the indicator.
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

### S-029 Hide the Dock while Rebar runs
As the user, the Dock is out of the way while the bar runs and comes back
when I quit Rebar.
Screens: bar-default.png
Depends: S-002
Acceptance:
- [self] On launch the Dock is set to auto-hide with a long delay; the previous values are saved.
- [self] On quit, and on the next launch after a crash, the saved values are restored.
Check: built as a setting, off by default, because it changes the Dock's own settings and restarts the Dock. Not run by the agent. Needs a person: turn it on, quit Rebar, and see the Dock come back.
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
"Permissions…", or "Quit Rebar".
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
As the user, Rebar has its own icon in Settings and System Settings.
Screens: none
Acceptance:
- [manual] The icon shows in System Settings under Accessibility and Login Items.
Check: a taskbar with three app icons and an indicator, on blue; reviewed in the Default, Dark, Tinted, and Clear looks and at 32 and 16 pt. Needs a person: see it in System Settings.
Confirmed: the user tried it with real windows on 2026-12-07.
Status: done

## M7 Widgets

From the user's idea on 2026-12-07. Widgets are opt-in: a fresh install has
none. They sit right-aligned on the main taskbar only; the app icons stay
centered. Ends with: a clock with a calendar and a media player on the
taskbar, placed and removed by dragging.

Decided with the user: the media widget covers Music and Spotify only,
through their public scripting interface (macOS gives ordinary apps no
system-wide "now playing"; tested on this Mac). The calendar shows events
from the Mac's calendars.

### S-038 Open the widget drawer
As the user, I right-click the taskbar and choose "Widgets…", and a drawer
opens above the right end of the taskbar with every available widget.
Screens: widget-drawer.png, bar-arranging.png
Depends: S-031
Acceptance:
- [snap] The drawer shows one card per widget (Clock, Media) with a live preview, its name, and one line on what it does.
- [snap] While the drawer is open the taskbar shows where widgets can be dropped.
- [self] Escape, the drawer's Done button, or a click elsewhere closes the drawer and ends arranging.
- [snap] A widget already on the taskbar is marked "On taskbar" in the drawer.
Check: snapshot, unit, and self-test lines pass (2026-12-07); the user tried the real behavior on 2026-12-07.
Status: done

### S-039 Drag a widget from the drawer onto the taskbar
As the user, I drag a widget's card onto the taskbar and it stays there,
right-aligned.
Screens: bar-widgets.png, bar-arranging.png
Depends: S-038
Acceptance:
- [snap] Widgets sit at the right end of the main taskbar; the app icons stay centered.
- [unit] The placed widgets and their order survive a restart; a fresh install has none.
- [self] Secondary taskbars never show widgets.
- [manual] A double-click on a card adds it too, for people who cannot drag.
Check: snapshot, unit, and self-test lines pass (2026-12-07); the user tried the real behavior on 2026-12-07.
Status: done

### S-040 Keep app icons clear of the widgets
As the user, I never see app icons and widgets overlap, however many of
each there are.
Screens: bar-widgets.png, bar-widgets-crowded.png
Depends: S-039
Acceptance:
- [unit] The app icons are centered on the taskbar while they fit beside the widgets, and shift left only as far as needed when they do not.
- [snap] With 40 apps and both widgets, cells shrink before anything overlaps.
- [unit] Widget widths follow the Size setting.
Check: snapshot, unit, and self-test lines pass (2026-12-07); the user tried the real behavior on 2026-12-07.
Status: done

### S-041 Drag widgets to reorder them
As the user, I drag a widget sideways within the widget area and the
others make room.
Screens: bar-arranging.png
Depends: S-039
Acceptance:
- [unit] The new order is saved.
- [manual] Dragging works with and without the drawer open.
Check: snapshot, unit, and self-test lines pass (2026-12-07); the user tried the real behavior on 2026-12-07.
Status: done

### S-042 Drag a widget off the taskbar to remove it
As the user, I drag a widget up and off the taskbar, or right-click it and
choose "Remove from taskbar", and it goes back to the drawer.
Screens: bar-default.png, widget-drawer.png
Depends: S-039
Acceptance:
- [self] The widget leaves the taskbar and the saved list at once.
- [snap] With the last widget removed, the taskbar looks exactly as it did before widgets existed.
- [manual] A widget dropped back on the taskbar mid-drag stays.
Check: snapshot, unit, and self-test lines pass (2026-12-07); the user tried the real behavior on 2026-12-07.
Status: done

### S-043 See the time and date on the taskbar
As the user, I add the Clock widget and see the time over the date, as on
Windows 11.
Screens: bar-widgets.png
Depends: S-039
Acceptance:
- [snap] Two right-aligned lines: the time, and the date under it, in the Mac's own formats (12 or 24 hour, day and month order).
- [self] The time changes within a second of the minute changing, and the timer does not fire more than once a minute.
- [unit] Time and date text for a fixed moment and locale.
Check: snapshot, unit, and self-test lines pass (2026-12-07); the user tried the real behavior on 2026-12-07.
Status: done

### S-044 Click the clock to see a calendar
As the user, I click the Clock widget and a month calendar opens above it.
Screens: calendar-popup.png
Depends: S-043
Acceptance:
- [snap] A month grid with today marked, the week starting on the Mac's first weekday, and arrows for the previous and next month.
- [self] "Today" returns to the current month; Escape or a click elsewhere closes the popup.
- [unit] The grid for a given month and first weekday, leap February included.
Check: snapshot, unit, and self-test lines pass (2026-12-07); the user tried the real behavior on 2026-12-07.
Status: done

### S-045 See a day's events in the calendar
As the user, I click a day in the calendar and see that day's events from
my Mac's calendars underneath.
Screens: calendar-popup.png, calendar-no-access.png, permissions.png
Depends: S-044
Acceptance:
- [snap] Events list with time, title, and the calendar's color; all-day events first; "No Events" when the day is empty.
- [snap] Days with events have a dot in the grid.
- [snap] Without Calendar access the list says so, with a button that asks for it; the month grid still works.
- [snap] The Permissions window lists Calendar with its state.
Check: snapshot, unit, and self-test lines pass (2026-12-07); the user tried the real behavior on 2026-12-07.
Status: done

### S-046 See what is playing on the taskbar
As the user, I add the Media widget and see what Music or Spotify is
playing: the player's icon, the title, and the artist.
Screens: bar-widgets.png, bar-widgets-idle.png
Depends: S-039
Acceptance:
- [snap] The player's app icon, then the title over the artist; long text truncates with the full text in a tooltip.
- [self] A track change shows within two seconds.
- [snap] With nothing playing and neither app open, the widget shows "Not Playing" and takes little room.
- [unit] With both apps open, the one that is playing wins; if both or neither play, the one that changed last.
- [manual] macOS asks once per app for permission to control it; without it the widget says so and offers to ask again.
Check: snapshot, unit, and self-test lines pass (2026-12-07); the user tried the real behavior on 2026-12-07.
Status: done

### S-047 Control playback from the taskbar
As the user, I use the Media widget's previous, play or pause, and next
buttons.
Screens: bar-widgets.png
Depends: S-046
Acceptance:
- [self] Each button sends its command to the player the widget shows.
- [snap] The middle button shows pause while playing and play while paused, and switches within a second of the click.
- [snap] The buttons are dimmed when no player is open.
Check: snapshot, unit, and self-test lines pass (2026-12-07); the user tried the real behavior on 2026-12-07.
Status: done

### S-048 Click the media widget for details
As the user, I click the title in the Media widget and a popup shows the
artwork, title, artist, album, a progress bar, and the same three buttons.
Screens: media-popup.png
Depends: S-047
Acceptance:
- [snap] Artwork at the left, text and progress at the right; a plain note icon when there is no artwork.
- [self] The progress bar moves while playing; Escape or a click elsewhere closes the popup.
Check: snapshot, unit, and self-test lines pass (2026-12-07); the user tried the real behavior on 2026-12-07.
Status: done

### S-049 Click the media widget's app icon to open the player
As the user, I click the player's icon in the Media widget and that app
comes to the front.
Screens: bar-widgets.png
Depends: S-046
Acceptance:
- [self] The player is focused if it has a window, restored if minimized, and opened if closed.
Check: snapshot, unit, and self-test lines pass (2026-12-07); the user tried the real behavior on 2026-12-07.
Status: done

### S-050 Hide the Media widget when nothing is playing
As the user, I turn on "Hide Media when nothing is playing" in Taskbar
settings, and the Media widget takes no room until Music or Spotify plays.
Screens: settings.png, bar-widgets-hidden.png
Depends: S-046
Acceptance:
- [snap] Taskbar Settings has a Widgets section with the toggle, off by default.
- [self] With it on and nothing playing, the widget takes no room and the app icons use it; it returns when something plays.
- [self] The widget still shows while the widget drawer is open, and when a player is open that Rebar may not control.
- [manual] The choice survives a restart.
Check: snapshot and self-test lines pass (2026-12-07); the user tried it on 2026-12-07.
Status: done

## M8 Start

From the user's idea on 2026-12-07. A Start button at the left of the app
icons opens Start, built to look like the Windows 11 Start menu of the 2025
redesign: one scrolling page with Pinned, Recommended, and All, and a
bottom bar with the account and the power button. Ends with: the user
opens apps and recent files from Start, and can turn the Start button off.

Decided with the user: Start has no search box and no keyboard shortcut.
The user opens apps by name with Raycast on the Windows key, and Rebar
leaves that key alone. The Start button shows Rebar's own icon; a
setting swaps it for the Windows 11 logo.

Seed data for snapshots: six apps pinned to Start, six recommended items
(four files, two recently added apps), and about thirty apps in All across
five categories.

### S-051 See the Start button on the taskbar
As the user, I see a Start button at the left of the app icons on every
taskbar. It shows Rebar's icon.
Screens: bar-start.png, bar-start-large.png, bar-secondary.png
Acceptance:
- [snap] The Start button is the first cell of the centered group, the same size as an app icon, with no indicator.
- [snap] It has the same hover and pressed states as an app icon, and follows Size and Icon size.
- [snap] Each secondary taskbar has its own Start button.
- [unit] The centered group stays centered with the Start button counted in, and still clears the widgets.
- [snap] VoiceOver and the tooltip call it "Start".
Check: snapshot, unit, and self-test lines pass (2026-12-07).
Status: done

### S-052 Click the Start button to open and close Start
As the user, I click the Start button and Start opens above it. A second
click, Escape, or a click anywhere else closes it.
Screens: start-default.png, bar-start-open.png
Depends: S-051
Acceptance:
- [snap] Start is a rounded panel centered on the display, just above the taskbar, with the taskbar's material and the Appearance setting.
- [snap] From top to bottom: Pinned, Recommended, All, then a bottom bar. No search box.
- [snap] While Start is open, the Start button shows its pressed-in state.
- [self] A second click on the Start button, Escape, a click outside, or opening an app from Start closes it.
- [self] Opening Start closes the thumbnail picker and any widget popup, and the other way round.
- [self] Start opens on the display whose Start button was clicked.
- [manual] Start slides up and fades in, and closes the same way in reverse; with Reduce Motion it appears at once. The first frame shows within 100 ms of the click.
- [manual] Start never takes focus from the app in front.
Check: snapshot, unit, and self-test lines pass (2026-12-07); the manual lines wait for the user to try them.
Status: doing

### S-053 Open a pinned app from Start
As the user, I click an app under Pinned and it opens, or comes to the
front when it is already running.
Screens: start-default.png, start-pinned-empty.png
Depends: S-052
Acceptance:
- [snap] Pinned is a grid of app icons with the name under each, two lines at most, centered.
- [snap] A cell has Windows 11's hover and pressed states.
- [self] A click opens the app, or focuses it when it is running, and closes Start.
- [snap] With nothing pinned, Pinned says how to pin an app.
- [unit] On a fresh install, Pinned starts with the apps pinned to the taskbar.
Check: snapshot, unit, and self-test lines pass (2026-12-07).
Status: done

### S-054 Pin an app to Start
As the user, I right-click an app on the taskbar or in All and choose
"Pin to Start". The app appears at the end of Pinned.
Screens: start-default.png, jump-menu.png, start-app-menu.png
Depends: S-053
Acceptance:
- [self] The jump menu of an app icon has "Pin to Start", or "Unpin from Start" when it is pinned.
- [self] Right-clicking an app in All shows "Pin to Start" and "Pin to taskbar", each turned into its unpin form when it applies.
- [unit] Pins to Start are their own list: pinning to Start does not pin to the taskbar.
- [unit] A new pin goes to the end, and an app is never pinned twice.
- [manual] The pins survive a restart.
Check: snapshot, unit, and self-test lines pass (2026-12-07); the manual lines wait for the user to try them.
Status: doing

### S-055 Unpin an app from Start
As the user, I right-click a pinned app in Start and choose "Unpin from
Start".
Screens: start-app-menu.png
Depends: S-054
Acceptance:
- [manual] The menu of a pinned app has "Unpin from Start", then "Pin to taskbar" or "Unpin from taskbar". (A system menu: snapshots cannot show it.)
- [self] The app leaves Pinned at once, and the cells after it move up.
- [unit] A pinned app that is no longer installed is left out of Pinned.
Check: snapshot, unit, and self-test lines pass (2026-12-07); the manual lines wait for the user to try them.
Status: doing

### S-056 Drag pinned apps to reorder them
As the user, I drag an app in Pinned to another place.
Screens: start-pinned-drag.png
Depends: S-053
Acceptance:
- [snap] The dragged cell follows the pointer, and the other cells move aside to show where it will land.
- [unit] Dropping inserts the app at that place and keeps the order of the others.
- [self] A drag that ends outside Pinned puts the app back.
- [manual] The order survives a restart.
Check: snapshot, unit, and self-test lines pass (2026-12-07); the manual lines wait for the user to try them.
Status: doing

### S-057 Show all pinned apps
As the user, with more pinned apps than fit in two rows, I click "Show
all" to see every one, and "Show less" to go back to two rows.
Screens: start-default.png, start-pinned-all.png
Depends: S-053
Acceptance:
- [snap] Pinned shows two rows. "Show all" sits at the right of its header only when more apps are pinned than fit.
- [self] "Show all" grows Pinned to every row and turns into "Show less".
- [unit] The number of apps in two rows follows the width of Start.
- [manual] The choice survives closing and reopening Start.
Check: snapshot, unit, and self-test lines pass (2026-12-07); the manual lines wait for the user to try them.
Status: doing

### S-058 Open a recent file from Recommended
As the user, I see the files I opened last under Recommended, and click
one to open it.
Screens: start-default.png, start-recommended-empty.png, start-recommended-ask.png
Depends: S-052
Acceptance:
- [snap] Recommended is two columns of three rows: the file's icon, its name, and when it was last opened ("2h ago", "Yesterday at 14:10").
- [unit] The six most recently opened files of the user come first to last by time. Apps, folders, and files inside Library or hidden folders are left out.
- [self] A click opens the file in its default app and closes Start.
- [self] Right-clicking a file offers "Open file location", which shows it in the Finder, and "Remove from list".
- [unit] A file removed from the list stays out until it is opened again.
- [snap] With no recent files, Recommended says so in one line and takes one row.
- [snap] Until the user has been asked, Recommended has an "Allow…" button and says that macOS hides files in Desktop, Documents, and Downloads from Rebar.
- [self] "Allow…" makes macOS ask once per folder, then the list is read again.
- [manual] After allowing, the list on the real Mac matches the files the user opened last, and is up to date each time Start opens.
Check: snapshot, unit, and self-test lines pass (2026-12-07); the manual lines wait for the user to try them.
Status: doing

### S-059 See recently added apps in Recommended
As the user, I see an app I installed in the last week in Recommended,
marked "Recently added".
Screens: start-default.png
Depends: S-058
Acceptance:
- [snap] A recently added app shows its icon, its name, and "Recently added" where a file shows its time.
- [unit] Apps added to the Applications folders in the last seven days count, two at most, newest first, ahead of the files.
- [self] A click opens the app and closes Start.
Check: snapshot, unit, and self-test lines pass (2026-12-07).
Status: done

### S-060 Browse every app under All
As the user, I scroll down in Start to All and see every app on the Mac,
grouped by category. I click an app to open it.
Screens: start-all-category.png, start-category-open.png
Depends: S-052
Acceptance:
- [snap] All shows one card per category (such as Productivity, Developer Tools, Utilities), each with the icons of its first apps.
- [self] A click on an icon in a card opens that app. A click on a card with more apps than it shows opens the whole category.
- [unit] All lists every app in the Applications folders, the user's included, once each. The category comes from the app itself; apps without one go under Other.
- [unit] Categories with fewer than three apps go under Other.
- [self] Start scrolls as one page: Pinned and Recommended scroll away above All. Reopening Start starts at the top.
- [manual] An app installed or removed while Rebar runs shows up or goes without a restart.
Check: snapshot, unit, and self-test lines pass (2026-12-07); the manual lines wait for the user to try them.
Status: doing

### S-061 Switch All between Category, Grid, and List
As the user, I choose how All is shown from the view menu in its header.
Screens: start-all-category.png, start-all-grid.png, start-all-list.png, start-all-view-menu.png
Depends: S-060
Acceptance:
- [snap] The header of All has a view menu with Category, Grid, and List, and a check mark on the current one.
- [snap] Grid shows every app as an icon with its name, A to Z, under letter headers.
- [snap] List shows one app per row, A to Z, under letter headers.
- [unit] Names sort the way the Finder sorts them, and apps starting with a digit or symbol go under "#".
- [manual] The view survives a restart.
Check: snapshot, unit, and self-test lines pass (2026-12-07); the manual lines wait for the user to try them.
Status: doing

### S-062 Lock the Mac or log out from the account button
As the user, I click my name at the left of Start's bottom bar and choose
"Lock" or "Sign out".
Screens: start-default.png, start-account-menu.png
Depends: S-052
Acceptance:
- [snap] The bottom bar shows the Mac account's picture and full name at the left.
- [snap] The menu has "Lock", "Sign out", and "Change account settings".
- [self] Each item sends its command and closes Start. In test runs the command is only recorded.
- [manual] "Lock" shows the lock screen. "Sign out" shows the Mac's own confirmation. "Change account settings" opens Users & Groups in System Settings.
Check: snapshot, unit, and self-test lines pass (2026-12-07); the manual lines wait for the user to try them.
Status: doing

### S-063 Sleep, restart, or shut down from the power button
As the user, I click the power button at the right of Start's bottom bar
and choose "Sleep", "Restart", or "Shut down".
Screens: start-default.png, start-power-menu.png
Depends: S-052
Acceptance:
- [snap] The power button sits at the right of the bottom bar. Its menu lists "Sleep", "Shut down", and "Restart", in Windows 11's order.
- [self] Each item sends its command and closes Start. In test runs the command is only recorded.
- [manual] "Restart" and "Shut down" show the Mac's own confirmation, so open documents are never lost.
- [manual] If macOS asks for permission to send these commands and the user refuses, the menu says so.
Check: snapshot, unit, and self-test lines pass (2026-12-07); the manual lines wait for the user to try them.
Status: doing

### S-064 Turn the Start button off
As the user, I turn off "Show Start button" in Taskbar settings and the
Start button leaves every taskbar.
Screens: settings.png, bar-default.png
Depends: S-051
Acceptance:
- [snap] Taskbar Settings has a Start section with "Show Start button", on by default.
- [self] With it off, no taskbar has a Start button, the app icons re-center, and an open Start closes.
- [self] With it off, the jump menu has no "Pin to Start".
- [manual] The choice survives a restart.
Check: snapshot, unit, and self-test lines pass (2026-12-07); the manual lines wait for the user to try them.
Status: doing

### S-065 Use the Windows logo as the Start button
As the user, I turn on "Use the Windows logo" in Taskbar settings, and the
Start button shows the Windows 11 logo in place of Rebar's icon.
Screens: settings.png, bar-start-windows.png
Depends: S-064
Acceptance:
- [snap] The Start section has "Use the Windows logo", off by default, and dimmed while "Show Start button" is off.
- [snap] With it on, the Start button shows the four blue squares of Windows 11 at Windows 11's size, in light and dark.
- [self] The Start button changes at once on every taskbar.
- [manual] The choice survives a restart.
Check: snapshot, unit, and self-test lines pass (2026-12-07); the manual lines wait for the user to try them.
Status: doing

### S-066 Hide Recommended
As the user, I turn off "Show Recommended" in Taskbar settings, and Start
shows Pinned and All only.
Screens: settings.png, start-no-recommended.png
Depends: S-058
Acceptance:
- [snap] The Start section has "Show Recommended", on by default.
- [snap] With it off, Start has no Recommended section and All moves up.
- [self] With it off, Rebar does not look for recent files.
Check: snapshot, unit, and self-test lines pass (2026-12-07).
Status: done

## M9 Browser profiles

From the user's request on 2026-12-08: Edge with a Work and a Personal
profile shows two app icons on Windows 11, and should on Rebar too. Ends
with: each browser profile has its own app icon, can be pinned, and opens
new windows in that profile.

What the probe in `Rebar --windows` found (2026-12-08):
- Chromium browsers (Edge, Chrome, Brave, Vivaldi, Arc, Helium; `BrowserProfiles`)
  run every profile in one process, so all their windows share one bundle ID.
- Window titles hold only the page title ("New Tab"), never the profile.
- Each window's toolbar has a profile button, readable through
  Accessibility without turning on Chromium's accessibility mode: Edge
  labels it "Work Profile" and "Personal Profile". It has no
  `AXIdentifier`, and the label follows Edge's language.
- Edge's `Local State` file lists the profiles only as "Profile 1" and
  "Profile 2", and reading it needs access to other apps' data. Its
  Profiles menu has the real names: "Personal", "Work".

Decided with the user: profile icons are on by default, with a setting
to merge them again. "Pin to taskbar" on a profile icon pins that
profile; it opens through the browser's Profiles menu (see S-072).

Seed data for snapshots: Edge with two windows in a Work profile and one
in a Personal profile, Work active.

### S-068 See one app icon per browser profile
As the user, I open Edge windows in my Work and Personal profiles and see
one app icon for each profile.
Screens: bar-profiles.png
Depends: S-003
Acceptance:
- [unit] A browser's windows group by browser and profile; each profile is its own app icon, placed in the order the profiles first showed a window.
- [unit] A browser window whose profile cannot be read joins one icon for the browser itself, never a profile icon.
- [unit] The profile button is found by a rule that passes on recorded toolbars of Edge in English and in Dutch, and of Chrome; the rule does not depend on English words.
- [unit] A window's profile is read once, when the window first shows, and kept until it closes.
- [snap] bar-profiles shows two Edge icons side by side, Work active.
- [self] The active indicator sits on the icon of the front window's profile; the other profile's icon shows the running indicator.
- [self] A profile icon's thumbnail picker lists only that profile's windows, and Command-click cycles only them.
- [unit] Profile icons can be dragged and keep their place like any app icon, and secondary taskbars split profiles the same way.
- [manual] With Edge's Work and Personal windows open, the taskbar shows two Edge icons, and `Rebar --windows` names each window's profile.
Check: [unit], the self-test, and bar-profiles pass (2026-12-08). The profile button is found by its view class (`EdgeAvatarToolbarButton`, Chromium's `AvatarToolbarButton`), not by its words. The English Edge toolbar is recorded; the Dutch Edge and Chrome toolbars are built from it and from Chromium's class names, not recorded. On the user's Mac, `Rebar --windows` reads "Work Profile" and "Personal Profile" and the running Rebar shows two Edge icons. Until S-072, "Pin to taskbar" on a profile icon pins the browser itself. Needs a person: look at the two Edge icons and use them. Helium (`net.imput.helium`, 2026-12-10): its windows carry Chromium's `AvatarToolbarButton`, and `Rebar --windows` reads "Personal" from one; its profile picker window has no toolbar and stays on Helium's own icon.
Status: done

### S-069 Tell profile icons apart
As the user, I see which profile each browser icon stands for without
opening it.
Screens: bar-profiles.png, jump-menu-profile.png
Depends: S-068
Acceptance:
- [snap] Each profile icon has a profile mark at its lower right: a small circle with the profile's first letter, sized and colored from `Win11` tokens. The browser's own icon has none.
- [unit] Two profiles of one browser get different mark colors, and a profile keeps its color across restarts.
- [snap] The jump menu's first line names the profile: "Microsoft Edge – Work".
- [manual] VoiceOver reads a profile icon as "Microsoft Edge, Work".
Check: [unit], the self-test, and bar-profiles pass (2026-12-08); the user's own taskbar shows W and P marks, on the secondary taskbar too. The jump menu's first line is checked in the self-test, since a right-click menu cannot be snapshotted. The short name drops the words all of a browser's profile labels share, so it reads "Work" once a second profile has been seen (remembered across restarts) and "Work Profile" before that. Mark colors are saved per browser in Taskbar settings' defaults. Needs a person: VoiceOver on a profile icon.
Status: done

### S-070 Open a new window in a profile
As the user, I Shift-click or middle-click a profile icon, or choose its
first line in the jump menu, and a new window opens in that profile.
Screens: bar-profiles.png
Depends: S-068, S-023
Acceptance:
- [self] Rebar focuses a window of that profile, then chooses the browser's Command-N menu item.
- [manual] The new window opens in that profile and joins its icon.
Check: [unit] and the self-test pass (2026-12-08). Rebar brings forward the profile's front window that is not minimized (a minimized one is restored when it has no other), waits until the browser reports it focused, half a second at most, then chooses Command-N. Apps without profiles work as before. Needs a person: Shift-click, middle-click, and the jump menu's first line on each Edge profile.
Status: done

### S-071 Close a profile's last window without quitting the browser
As the user, I close the last Work window while a Personal window is
open, and the browser keeps running.
Screens: bar-profiles.png
Depends: S-068, S-025
Acceptance:
- [unit] The quit rule counts every window of the browser across profiles; the browser quits only when its last window of any profile has closed.
- [self] "Close all windows" in a profile icon's jump menu closes only that profile's windows.
- [unit] The browser's unread badge and attention show on its first icon only.
Check: [unit], the self-test, and bar-profiles-badge pass (2026-12-08). Quitting already counted windows per process, and a browser's profiles share one; a unit test now holds that. On a profile icon the badge sits at the top right, since the profile mark holds the lower right. Needs a person: close the last Work window with a Personal window open and see Edge keep running.
Status: done

### S-072 Pin a browser profile to the taskbar
As the user, I choose "Pin to taskbar" on a profile icon, and that profile
stays on the taskbar; clicking it when closed opens the browser in that
profile.
Screens: bar-profiles-pinned.png
Depends: S-068, S-069, S-008, S-009
Acceptance:
- [unit] A pin keeps the browser and the profile; pins saved before this load unchanged.
- [unit] The profile is chosen in the browser's Profiles menu, found by its items naming the browser's profiles, not by the menu's title; the rule passes on Edge's menu bar as recorded on the user's Mac.
- [unit] A browser pinned before profiles existed becomes the pin of the profile in the browser's front window.
- [snap] bar-profiles-pinned shows a closed pinned Work profile with its profile mark beside a running Personal profile.
- [self] A click on a closed pinned profile chooses that profile in the browser, and the icon shows as opening until a window of it appears.
- [self] "Unpin from taskbar" on a pinned profile unpins only that profile.
- [manual] With Edge running in Personal only, a click on the closed pinned Work profile opens a Work window; with Edge closed, it opens Edge and a Work window.
Decided 2026-12-08: Edge's `Local State` names the profiles "Profile 1" and "Profile 2", not Work and Personal, and reading it needs the user to allow Rebar access to other apps' data. Edge's Profiles menu has the real names and opens a window in a profile, with no permission, so Rebar uses that menu and reads no browser files.
Check: [unit], the self-test, and bar-profiles-pinned pass (2026-12-08). A browser that is not running opens first, and its Profiles menu is tried for up to ten seconds. Needs a person: the manual line.
Fixed after the user tried it (2026-12-08): opening a pinned profile no longer brings the browser forward first, which raised the other profile's windows; only the new window comes forward. A browser that is not running starts with `--no-startup-window`, so it opens the pinned profile only instead of every profile of its last session, as on Windows.
Confirmed: the user tried both cases with real Edge windows on 2026-12-08.
Status: done

### S-073 Merge browser profiles into one icon again
As the user, I turn off "Show browser profiles as separate icons" in
Taskbar settings, and each browser shows one app icon again.
Screens: settings.png
Depends: S-068
Acceptance:
- [snap] The App Icons page of Taskbar settings has the switch "Show browser profiles as separate icons", on by default.
- [unit] With it off, windows group by app as before, and pinned profiles show as one pin of their browser.
- [self] With it off, Rebar reads no profile buttons.
Check: [unit], the self-test, and settings pass (2026-12-08). Pins stay saved per profile while profiles are merged, so turning the switch on again brings the pinned profiles back; with it off, dragging keeps them, and Unpin from taskbar on the browser unpins them all. Needs a person: turn the switch off and on with Edge open.
Status: done

### S-074 Find a setting by its kind in a sidebar
As the user, I open Taskbar settings and pick a page in its sidebar
(Taskbar, App Icons, Apps, Start, Widgets, System) to see only the
settings of that kind.
Screens: settings.png, settings-app-icons.png, settings-apps.png, settings-start.png, settings-widgets.png, settings-system.png
Acceptance:
- [snap] Each page shows its own grouped Form, its name as the window title, and its row selected in the sidebar.
- [snap] Widgets shows in the sidebar only while a placed widget has settings.
- [manual] Taskbar settings opens on the page it was last on.
Check: every settings snapshot, light and dark, and the grid checks pass (2026-12-08).
Status: done

### S-075 Show profile pictures on profile icons
As the user, I turn on "Show profile pictures instead of letters" on the
App Icons page of Taskbar settings, and each browser profile's icon shows
the profile's picture where it showed the profile's first letter.
Screens: bar-profiles-pictures.png, settings-app-icons.png
Depends: S-069
Acceptance:
- [snap] The switch is off by default, and only works while profiles have their own app icons.
- [unit] The picture is taken from the middle of the browser's profile button (from the start of a wide one), once per run, with three tries.
- [self] With the switch off, a profile with a picture shows its letter; with it on, its picture; a profile with no picture keeps its letter.
- [manual] With Screen Recording allowed, each profile's icon shows its picture, as bright as in Edge, once a window of that profile has been in front, and keeps it after Rebar restarts.
Decided 2026-12-08: Edge saves each profile's picture as `Edge Profile Picture.png`, but names the profiles "Profile 1" and "Profile 2" in its files, and its menus call them Work and Personal in the user's language, so Rebar cannot tell which file is which profile. Reading those files also needs the user to allow Rebar access to other apps' data. The picture on the profile button in each profile's own window needs neither, works for every Chromium browser, and is captured even when other windows cover it.
Fixed after the user tried it (2026-12-08): the pictures were dark blobs. Edge dims its toolbar, the picture too, in every window but the front one, so Rebar takes a profile's picture only from the browser's front window while the browser is the active app.
Confirmed: the user saw both Edge profiles' pictures on the taskbar on 2026-12-08.
Status: done

## M10 Feedback from testers

From colleagues testing Rebar (2026-12-09). Ends with: a call window
moved to another desktop stays clear of the taskbar, a video played
full screen is never covered by it, the Media popup's progress bar jumps
in a track, Taskbar settings opens in front with its own app icon, and
Taskbar settings says which version is running.

### S-076 Keep a call window clear of the taskbar on a new desktop
As the user, I move a call window (a Slack huddle) to a new desktop to the
left of the one I am on, and the window and its buttons stay above the
taskbar there.
Screens: bar-default.png
Depends: S-010, S-021
Acceptance:
- [unit] A window that left the Space and comes back, or shows up on a Space it was moved to, is checked again: where it settled before does not count.
- [self] The strip a window must clear is the taskbar's height at the current size (S-035) on the display that holds the window; it is worked out again on every scan, so a Space change cannot leave it stale.
- [unit] Small windows that float above others (a huddle, Picture in Picture) are nudged like any other window when they reach under the taskbar.
- [self] A seed window that appears on the current Space overlapping the strip is moved up within half a second of the Space change.
- [manual] A Slack huddle moved to a new desktop to the left, by Mission Control or by dragging, sits fully above the taskbar with its buttons clickable; the same after switching back and forth.
Open: ask the tester how the desktop is made ("temporary" may mean a full-screen Space, or a desktop added in Mission Control) and whether the huddle window is the small floating one or the full call window. `Rebar --windows` on that desktop shows the window's role, subrole, and frame, and which taskbars are hidden for a full-screen window.
Check: [unit] and the self-test pass (2026-12-09). Built for three causes, since the real one is not known yet: a Space change now forgets where windows settled or refused, so every window on the new desktop is asked again; floating windows (subrole `AXFloatingWindow`) are kept clear without getting an app icon; and a huddle window that covers the whole display counts as full screen, so the taskbar hides instead of covering its buttons (S-077). Needs a person: the tester moves a huddle to a new desktop again.
Status: doing

### S-077 Watch a video full screen without the taskbar on top
As the user, I play a video full screen, and the taskbar is gone until I
leave full screen.
Screens: bar-default.png
Depends: S-010
Acceptance:
- [unit] A display's taskbar hides while the front window covers that whole display, menu bar area included, as Windows 11 does for full-screen apps; this catches players and browsers that go full screen without their own Space.
- [unit] It shows again within half a second when that window leaves full screen, gets smaller, or another app's window comes to the front; a window that only fills the area above the taskbar does not hide it.
- [self] With a seed window covering the main display in front, the main taskbar hides and the secondary one stays; with a normal window in front, both show.
- [manual] A video full screen in Edge, Safari, QuickTime Player, and IINA or VLC shows no taskbar over it, on a full-screen Space or not, also during the swipe into full screen; leaving full screen brings the taskbar back.
Check: [unit] and the self-test pass (2026-12-09). The window server's list of shown windows decides, front to back: only apps' own windows on the layers below the taskbar count, so system windows never hide it. A window that covers its display is never nudged. Where the menu bar is set to hide, a zoomed window fills the display too, so there only a window Accessibility calls full screen hides the taskbar. Tried on the user's Mac with a plain window covering the main display: its taskbar hid while the second display's stayed, and it came back when the window got smaller. Needs a person: the tester plays a video full screen in the app they used.
Fixed (2026-12-09): the taskbar came back about a second after a video went full screen in Edge. Once the switch ends, Edge puts its hidden toolbar in a window of its own across the top of the display, in front of the video, and that window did not cover the display. Now the front window's app decides together with its windows right behind it, so the toolbar window counts with the video. Tried on the user's Mac with a test Edge page full screen: the LG's taskbar stayed hidden and came back when Edge left full screen.
Status: done

### S-078 Drag the progress bar in the Media popup to jump in a track
As the user, I drag the progress bar in the Media popup, or click a point
on it, and the player jumps to that time in the track.
Screens: media-popup.png, media-popup-seeking.png
Depends: S-048
Acceptance:
- [snap] The progress bar is a slider with a thumb that shows on hover and while dragging, as in Windows 11's media controls; the elapsed time beside it follows the thumb during the drag.
- [unit] A point on the bar maps to a time between 0 and the track's length; a track with no length (a radio stream) gives no time, and its bar cannot be dragged.
- [self] Letting go sends one jump to the player the widget shows, not one per move; Music gets its position in seconds, Spotify in seconds too, though Spotify reports its length in milliseconds.
- [self] While the thumb is held the bar does not jump back to the playing position; after letting go it moves on from the new time.
- [self] VoiceOver's adjust action (VO-Up and VO-Down) moves 5 seconds.
- [manual] Dragging in a Music and a Spotify track jumps there within half a second, playing or paused.
UX:
- Flow: click the Media widget -> popup -> drag the thumb or click the bar -> the track plays on from there; dragging back is the way back
- Surface: inline in the Media popup (changes one value on something already on screen)
- Words: accessibility label "Progress" becomes "Position", value read as "1:35 of 4:05"
Decided 2026-12-09: no Left and Right arrow keys. Popups never take the keyboard, so the app the user is in keeps it; arrows would move that app's cursor too.
Check: [unit], the self-test, and the media-popup and media-popup-seeking snapshots, light and dark, pass (2026-12-09). The bar is a Windows 11 slider built from `Win11` tokens: a 4 pt track inset by half a thumb, the times under its ends, and a thumb whose accent dot grows under the pointer and shrinks while held. Both players get `set player position` in seconds. Needs a person: drag in a Music and a Spotify track.
Status: doing

### S-079 Find Taskbar settings on the taskbar, in front of other apps
As the user, I open Taskbar settings from the taskbar's menu, and the
window opens in front of every other app and has an app icon on the
taskbar while it is open, so I can get back to it with a click.
Screens: bar-settings-open.png, settings.png
Depends: S-001, S-031
Acceptance:
- [manual] Taskbar settings and Permissions open in front of the app that was active, on the desktop now showing, and take the keyboard when macOS lets Rebar become active, else on their first click; a second "Taskbar settings" brings the open window to the front instead of opening another.
- [snap] While Taskbar settings or Permissions is open, the taskbar shows Rebar's app icon with the running indicator, wide while Rebar is the active app; it is gone once both windows are closed. Rebar's icon has no Pin items in its jump menu and is never pinned.
- [self] A click on Rebar's app icon brings its window to the front, minimizes it when it is already in front, and restores it when minimized, as with any app (S-005); with both windows open it opens the thumbnail picker.
- [self] Rebar's own windows come from the app itself, not from the window scanner, so the icon shows without Accessibility (Permissions opens before it is allowed).
- [manual] Rebar still has no Dock icon and no menu bar, and Command-Tab lists it only while one of its windows is open.
Notes: Rebar is an accessory app (`LSUIElement`), so the scanner skips it, and `NSApp.activate()` is only a request since macOS 14: the active app keeps the front when the click came through the taskbar's non-activating panel.
Check: the self-test and the bar-settings-open snapshot, light and dark, pass (2026-12-09). Both windows now open with `bringToFront()`: ordered front regardless of which app is active, moved to the desktop now showing, and activated when macOS agrees. `OwnWindows` reads Rebar's own windows from the app (so no Accessibility is needed), and shows, minimizes, restores, and closes them itself; the scanner's actions never touch them. Rebar stays an accessory app, so it gets no Dock icon. Needs a person: open Taskbar settings from the taskbar's menu with another app active and check it is in front; whether it takes the keyboard at once depends on macOS.
Status: doing

### S-080 See which version of Rebar is running
As the user, I open the System page of Taskbar settings and read the
version of Rebar that is running, to tell a tester or a bug report which
build I have.
Screens: settings-system.png
Depends: S-074
Acceptance:
- [snap] The System page ends with an "About Rebar" section: the app icon, "Rebar", and "Version 0.4.0 (123)", the version from `VERSION` and the build number from the commit count, as the Info.plist has them.
- [self] The text is read from the running app's bundle, so a copy built from an older commit shows its own version, not the newest; a run from `swift run` without an Info.plist shows "Development build".
- [snap] The version text can be selected and copied.
- [self] `Rebar --version` prints the same line in a terminal.
- [manual] After `./build.sh --open` and after installing a release dmg, the System page shows the version that was just installed.
Decided: the System page, like Windows 11's Settings > System > About, rather than a separate About window: Rebar has no menu bar for an About item, and testers already open Taskbar settings.
Check: the self-test and the settings-system snapshot, light and dark, pass (2026-12-09); `Rebar --version` on the installed build printed "Rebar Version 0.4.0 (66)".
Status: done

### S-090 Bring back a window left on an unplugged display
As the user, I unplug my external displays and click a window in the
taskbar, and it comes back on the display I am using, where I can see
and move it.
Screens: bar-default.png
Depends: S-010
Acceptance:
- [unit] A window counts as stranded when no display shows at least 40 by 12 pt of the top 20 pt of the window, between the menu bar and the taskbar; a window hanging off a display with enough title bar to drag is left where it is.
- [unit] A stranded window comes back centered on the display, its size kept but no larger than the space between the menu bar and the taskbar.
- [self] The display it comes back on is the one whose taskbar was clicked (under the pointer), else the main one; the check uses the real displays.
- [manual] With an external display, minimize a window there, unplug the display, and click the window's app icon or thumbnail: the window comes out of the Dock onto the internal display. The same for a window that was not minimized, should macOS leave it behind.
Decided: only the window that is clicked moves, when it is clicked; nothing moves when a display is unplugged, so windows never jump around unasked. Windows are asked again twice, a quarter of a second apart, since an app may ignore a move while the window comes out of the Dock.
Check: [unit] and the self-test pass (2026-12-10). Needs a person: a tester with an external display tries the manual step.
Status: doing

### S-091 Move diagonally from an app icon to any thumbnail
As the user, when an app's thumbnail picker is open with many windows, I
move the pointer diagonally from the app icon to the first or last
thumbnail without the picker closing or switching to a neighboring app.
Screens: flyout-many.png
Depends: S-012
Acceptance:
- [unit] Safe-triangle rule in RebarKit: given the thumbnail picker's bottom corners and a recent pointer position, a pointer moving upward inside the triangle between that position and the picker's bottom edge counts as heading for the picker; moving horizontally along the taskbar or downward away from the picker does not.
- [self] With a wide thumbnail picker open, moving the pointer diagonally across a neighboring running app icon and the gap above the taskbar toward the first or last thumbnail keeps the current picker open (neither switching nor closing).
- [self] Moving horizontally from one running app icon to a neighbor switches the thumbnail picker to the neighbor at once, as before.
- [self] If the pointer enters the safe triangle (over a neighboring app icon or empty space) and stops making progress toward the picker, after a short dwell (from `Win11`) the picker switches to the hovered app icon or closes.
- [self] A thumbnail picker opened by a click (S-014) is unaffected and still stays open until a window is picked, Escape, or a click elsewhere.
- [manual] Hover an app icon with six or more windows, move diagonally to the first and last thumbnails on both main and secondary taskbars, and confirm the picker stays open; then move sideways across neighboring app icons and confirm switching still feels immediate.
UX:
- Flow: hover an app icon -> thumbnail picker opens -> move diagonally across neighboring app icons or empty space toward the first or last thumbnail -> picker stays open -> click a thumbnail; moving sideways along the taskbar switches to the next app icon as before
- Surface: the existing thumbnail picker (S-012); no new UI or setting
- States: moving inside the safe triangle holds the current picker; stopping inside the triangle hands over to the hovered app icon or closes after a short dwell; moving sideways or downward switches or closes immediately
- Words: none
- Access: keyboard and VoiceOver are unchanged; works the same with Reduce Motion on
Notes: Uses Bruce Tognazzini's safe triangle (also known as the aim triangle or Amazon mega-menu triangle) so users are not forced into a rigid T-shaped path (straight up, then sideways).
Check: [unit] (99 tests), the self-test (292 + 15 checks), grid checks, and flyout-many/flyout-one light and dark snapshots pass (2026-12-11). `PickerAim` (`RebarKit/PickerAim.swift`) tracks a 150 ms pointer trail and checks whether the pointer is climbing inside the triangle to the picker's bottom corners; `FlyoutController` listens for mouse moves only while an unpinned picker is open, and `Win11.aimDwell` (300 ms) hands off or closes once upward progress stops.
Confirmed: the user tried diagonal sweeps and sideways switching on their Mac (2026-12-11).
Status: done

## M11 Menus drawn like Windows 11

Chosen by the user on 2026-12-09 from mockups: the jump menu becomes a
Windows 11 jump list (option B) and the taskbar menu keeps its items in
the same look (option C). macOS's own menu cannot look like Windows 11, so
Rebar draws both, with every size, color, and duration from `Win11`.
Ends with: every right-click on the taskbar opens a menu drawn like
Windows 11 that works with the mouse, the keyboard, and VoiceOver as well
as the system menu did, and opens as fast.

### S-081 Right-click the taskbar for its menu, drawn like Windows 11
As the user, I right-click empty taskbar space and a Windows 11 menu opens
with Widgets, Taskbar settings, Permissions, and Quit Rebar, each with its
icon.
Screens: bar-menu.png
Depends: S-031
Acceptance:
- [snap] A rounded panel with the taskbar's material and edge, opening above the pointer and kept inside the display; rows with an SF Symbol and a label: "Widgets", "Taskbar settings", "Permissions", a separator, "Quit Rebar". The row under the pointer gets Windows 11's hover fill.
- [self] Each row does what the old menu did: opens the widget drawer, Taskbar settings, or Permissions, or quits Rebar.
- [self] The menu closes on Escape, a click elsewhere, a second right-click, choosing a row, or the taskbar hiding for a full-screen window; only one Rebar menu or popup is open at a time.
- [self] While open, the menu takes the keyboard without making Rebar the active app: Up and Down move the highlight, Return or Space chooses, and the first letter of a row jumps to it. When it closes, the app that was in front has the keyboard again.
- [manual] Holding the right button, moving to a row, and letting go chooses that row, as with the system menu; a quick right-click leaves the menu open.
- [manual] VoiceOver reads the panel as a menu and each row as a menu item by its label.
- [self] `Rebar --perf menu` times a right-click to the menu's first frame: under 50 ms the first time after launch, under 16 ms after that, and no main-thread block over 16 ms. The panel is made once and kept; only its rows change.
UX:
- Flow: right-click empty taskbar -> taskbar menu -> choose a row -> its window or drawer opens; Escape or a click elsewhere is the way out
- Surface: a menu panel of Rebar's own, at the popup level, above the taskbar
- Words: "Widgets", "Taskbar settings", "Permissions", "Quit Rebar" (no ellipses, as on Windows 11)
Check: [unit], the self-test, and the bar-menu snapshot, light and dark, pass (2026-12-09). One `MenuPanel` (non-activating, may become key) shows every menu; a view on each target catches right-clicks and Control-clicks only and lets left clicks through, and follows the held button so letting go over a row chooses it. VoiceOver: the panel is a menu, each row a button with its label (SwiftUI cannot mark a row as a menu item).
Measured with `Rebar --perf menu` on the user's Mac (2026-12-09): a right-click to the first frame takes 4 to 9 ms once the panel has been used, 23 to 75 ms the first time after launch (it varies from launch to launch). Taking the keyboard is a round trip to the window server that keeps the main thread 15 to 26 ms; it happens 20 ms after the first frame, so the menu shows at once and takes the keyboard just after. A menu that takes the keyboard cannot avoid that round trip, so the 16 ms block target is missed by design. Before the fix, taking the keyboard first made every open 30 ms.
Needs a person: right-click-drag-release, Up, Down, Return, and a letter in a real menu, and VoiceOver.
Status: doing

### S-082 Right-click an app icon for its jump list, drawn like Windows 11
As the user, I right-click an app icon and its jump list opens above it,
with the app's name, "Pin to taskbar" or "Unpin from taskbar", and
"Close window" or "Close all windows" at the bottom, nearest the icon.
Screens: jump-menu.png, jump-menu-closed.png, jump-menu-profile.png
Depends: S-022, S-081
Acceptance:
- [snap] The menu opens above the app icon, centered on it and kept inside the display, in the look of S-081. The bottom group, from top to bottom: the app's icon and name, "Pin to taskbar" or "Unpin from taskbar", and "Close window" or "Close all windows" for a running app.
- [snap] A closed pinned app shows its name and "Unpin from taskbar" only; a browser profile icon shows "Edge – Work" with the profile's mark.
- [self] The app's name opens its second menu (S-084), which starts with "New window" for a running app (a window in the profile, on a profile icon) or "Open" for a closed one, as the old menu's name row did.
- [self] Opening the jump list closes the thumbnail picker and any popup; it takes the keyboard as in S-081.
- [self] Rebar's own app icon (S-079) shows "Rebar" (opens Taskbar settings) and "Close window" or "Close all windows", with no Pin rows.
- [manual] Holding the right button on an app icon, moving to a row, and letting go chooses it; Control-click opens the jump list too.
UX:
- Flow: right-click an app icon -> jump list above it -> choose a row; the app's name, nearest the pointer, opens its second menu
- Surface: the menu panel of S-081, anchored to the app icon
- Words: the app's name as Finder shows it, "Pin to taskbar", "Unpin from taskbar", "Close window", "Close all windows"
Check: the self-test and the jump-menu, jump-menu-closed, and jump-menu-profile snapshots, light and dark, pass (2026-12-09). App icons come from `IconPictures`, drawn ahead of time off the main thread whenever the taskbar's app icons change. Needs a person: right-click-drag-release on an app icon, and Control-click.
Status: doing

### S-083 Switch to a window from the jump list
As the user, I right-click an app icon with several windows and choose
one of them by its title in the jump list's Windows section.
Screens: jump-menu.png, jump-menu-minimized.png
Depends: S-082
Acceptance:
- [snap] Above the bottom group, a "Windows" heading and one row per window, front to back, with a window symbol and the window's title truncated in the middle; a minimized window's symbol shows it is minimized.
- [snap] An app with one window, or none, has no Windows section; at most ten windows show, the rest are in the thumbnail picker.
- [self] Choosing a row focuses that window, restoring it when minimized.
- [self] The list comes from the windows the taskbar already knows, so opening the jump list asks Accessibility nothing.
Check: the self-test and the jump-menu and jump-menu-minimized snapshots, light and dark, pass (2026-12-09).
Status: done

### S-084 Pin an app to Start or quit it from the jump list
As the user, I right-click the app's name in the jump list and choose
"Pin to Start" or "Quit Safari" from the small menu that opens beside it,
as Windows 11 does for the app's name.
Screens: jump-menu-app.png
Depends: S-082
Acceptance:
- [snap] A second menu, in the same look, opens beside the app's name row: "New window" for a running app or "Open" for a closed one ("Taskbar settings" on Rebar's own icon), "Pin to Start" or "Unpin from Start" (only while the Start button shows), and "Quit <app>" for a running app.
- [self] Every way of choosing the app's name opens the second menu and never the app: a click, a right-click, Return, Right, letting go after a right-drag, and resting the pointer on it for 0.3 s. Resting on another row closes it again; passing quickly over the name opens nothing.
- [self] "Quit <app>" asks the app to quit as Command-Q would, and never forces it; Finder has no Quit row.
- [self] Escape closes the second menu first, then the jump list.
- [snap] The app's name row shows a small chevron at its right end, so the second menu can be found.
Decided 2026-12-09: Pin to Start and Quit leave the jump list's own rows, as in the chosen mockup, to keep it as short as Windows 11's.
Changed 2026-12-09 after testing: a click on the name opened the app while a right-drag opened the second menu. A row with a chevron now always opens its menu, and New window or Open moved into it.
Check: the self-test and the jump-menu-app snapshot, light and dark, pass (2026-12-09). The second menu is drawn in the same panel as the first, its last row level with the app's name, so it grows upward and never covers the taskbar; it moves to the left when the display ends. Rebar's own icon has "Quit Rebar" there.
Status: done

### S-085 Right-click a widget for its menu, drawn like Windows 11
As the user, I right-click a widget and its menu opens in the same look as
the other taskbar menus, with "Remove from taskbar" and "Widgets".
Screens: widget-menu.png
Depends: S-081, S-042
Acceptance:
- [snap] The menu opens above the widget in the look of S-081: "Remove from taskbar", a separator, "Widgets".
- [self] Each row does what the old menu did; the widget's popup closes when its menu opens.
Check: the self-test and the widget-menu snapshot, light and dark, pass (2026-12-09).
Status: done

## M12 Transparency effects

From the user's idea on 2026-12-10. Today every Rebar surface (taskbar,
Start, menus, thumbnail picker, widget popups) blurs whatever is behind it
under an 82% tint. That look stays the default and becomes one choice of
several.

Decided with the user on 2026-12-10:
- On by default, with Acrylic: a fresh install, and the user's own copy
  after updating, look as Rebar does today. Turned off, every surface
  draws the solid Windows 11 colors, as Windows 11 does with
  "Transparency effects" off.
- One switch for every surface, as on Windows 11.
- Two types to start: Acrylic (today's look: a blur of whatever is behind,
  windows included) and Mica (the wallpaper, blurred and tinted; windows
  behind never show). More types come later, so a type is one case in
  RebarKit and one view that draws it; nothing else in Rebar names a type.
- Strength sets how much shows through: it lowers the tint, the blur
  stays. The default strength draws today's look exactly.

Ends with: the taskbar as it is today by default, and in Taskbar settings
a switch, a Type menu, and a Strength slider that change the taskbar,
Start, menus, the thumbnail picker, and widget popups at once.

### S-086 Turn transparency effects off for a solid taskbar
As the user, I turn off "Transparency effects" on the Taskbar page of
Taskbar settings, and the taskbar, Start, menus, the thumbnail picker, and
widget popups become solid; turned on, they blur what is behind them with
Acrylic, as they do today.
Screens: settings.png, bar-default.png, bar-solid.png, start-solid.png, bar-menu-solid.png
Depends: S-074
Acceptance:
- [snap] The Taskbar page has a "Transparency" section under Appearance: a "Transparency effects" switch, on by default, and a "Type" menu showing "Acrylic". The menu is dimmed while the switch is off.
- [snap] On with Acrylic at the default strength, every surface matches today's snapshots (bar-default, start, bar-menu) pixel for pixel.
- [snap] Off: every surface is the solid Windows 11 color for its appearance, the color Rebar draws today when the Mac's Reduce transparency is on; nothing behind shows.
- [self] The switch and the type apply at once to every open surface and are kept after a restart; a copy updated from an older build starts with the switch on and Acrylic.
- [self] With the Mac's Reduce transparency on, every surface is solid whatever the switch says, and the Transparency section says so in its footer.
- [unit] `TransparencyKind` lists the types; each has its own tint for light and dark, from `Win11`. Adding a type is one case there and one view that draws it.
UX:
- Flow: right-click the taskbar > "Taskbar settings" -> Taskbar page -> "Transparency effects" off -> every surface turns solid at once; turning it on is the way back
- Surface: inline switch and menu on the Taskbar page (they change something already on screen)
- States: on with Acrylic (default); off (solid); Reduce transparency on (solid, controls still work, footer explains)
- Words: section "Transparency", switch "Transparency effects" (Windows 11's own name), menu "Type", value "Acrylic"; footer "Acrylic blurs the windows behind the taskbar, Start, and menus." and, with Reduce transparency on, "Reduce transparency is on in System Settings, so Rebar stays solid."
- Access: a standard switch and pop-up button; VoiceOver "Transparency effects, on, switch" and "Type, Acrylic, pop-up button"
Notes: the site's working taskbar keeps its blur; its copy names Transparency effects among the settings.
Check: [unit], the self-test, and the settings, bar-default, bar-solid, start-default, start-solid, bar-menu, and bar-menu-solid snapshots, light and dark, pass (2026-12-10). With Acrylic, bar-default, start-default, bar-menu, flyout-many, and calendar-popup are pixel for pixel the shots taken before the change. Every surface draws through one `SurfaceBackground` (`UI/Transparency.swift`); the menus, the thumbnail picker, and widget popups now also turn solid with the Mac's Reduce transparency, which before only the taskbar and Start did. Needs a person: turn the switch off and on with Start and a menu open, and see the footer with Reduce transparency on.
Confirmed: the user tried transparency effects on their Mac and said they work (2026-12-10).
Status: done

### S-094 Record a custom shortcut for the window switcher
As the user, I open the Window Switcher page in Taskbar settings, click the
shortcut control, and press any modifier and key (such as Command-Tab or
Option-Tab) to make it my switcher shortcut.
Screens: settings-switcher.png
Depends: S-092, S-074
Acceptance:
- [snap] Taskbar Settings has a "Switcher" sidebar page with a "Shortcut" recorder showing the current combo (default "⌥ Tab") and a "Reset" button when changed.
- [unit] `SwitcherShortcut` requires at least one of Command, Option, or Control plus a non-modifier key (not Escape); Shift is disallowed in the base shortcut so Shift always reverses direction.
- [unit] Key-code formatting covers Tab, Space, Backtick, ISO Section (§), letters, digits, arrows, and function keys, and survives serialization to `UserDefaults`.
- [self] Recording a new valid shortcut saves immediately and survives a restart; invalid input (bare key or Shift-only) keeps the previous shortcut and shows an inline error; Reset restores Option-Tab.
- [manual] Clicking the recorder and pressing Command-Tab captures "⌘ Tab" without triggering macOS's built-in switcher, and pressing Escape cancels recording without changing the shortcut.
UX:
- Flow: Taskbar settings -> Window Switcher -> click Shortcut button -> "Press shortcut…" -> press modifier + key -> saved at once; Escape cancels recording; "Reset" returns to Option-Tab
- Surface: inline control on the Window Switcher sidebar page of Taskbar settings
- States: idle (shows current shortcut, e.g. "⌥ Tab"); recording ("Press shortcut…" highlighted); invalid key (inline message: "Include Command, Option, or Control with a key. Shift always steps backward."); Accessibility not allowed (inline notice with "Open Permissions…" button)
- Words: sidebar/title "Switcher", label "Shortcut", recording prompt "Press shortcut…", button "Reset", tooltip "Record the modifier and key that open the window switcher"
- Access: standard focusable button; VoiceOver reads "Shortcut, Option Tab, button" and announces "Press shortcut" when recording
Status: todo

### S-095 Choose which display shows the window switcher
As the user, I pick Display with pointer, Display with active window, or Main
display on the Window Switcher page of Taskbar settings, and the switcher opens
centered on that display.
Screens: settings-switcher.png, switcher-default.png
Depends: S-093, S-094, S-018
Acceptance:
- [snap] The Window Switcher page has a "Show on" picker with "Display with pointer" (default), "Display with active window", and "Main display".
- [unit] Target-display resolution picks the display containing the pointer, owning the frontmost window, or marked main, falling back to main when unavailable.
- [self] Changing "Show on" moves where the switcher opens across sample displays and survives a restart.
- [manual] On a multi-display Mac, move the pointer to a secondary display and confirm the switcher centers there, then switch the setting to "Main display" and "Display with active window".
UX:
- Flow: Taskbar settings -> Window Switcher -> Show on -> next open uses the chosen display; picking another option is the way back
- Surface: inline pop-up picker on the Window Switcher page
- States: dimmed when "Switch windows with a shortcut" is off
- Words: label "Show on", values "Display with pointer", "Display with active window", "Main display"
- Access: standard pop-up button; VoiceOver "Show on, Display with pointer, pop-up button"
Status: todo

### S-096 Turn the window switcher off
As the user, I turn off "Switch windows with a shortcut" on the Window Switcher
page of Taskbar settings, and Rebar stops intercepting the shortcut so macOS or
another app handles it.
Screens: settings-switcher.png
Depends: S-094
Acceptance:
- [snap] The Window Switcher page starts with the toggle "Switch windows with a shortcut", on by default; turning it off dims Shortcut and Show on.
- [self] Turning it off immediately closes any open switcher and stops the switcher from reacting to shortcuts; the choice survives a restart.
- [manual] With Command-Tab configured and the toggle turned off, macOS's own Command-Tab switcher works again immediately without restarting Rebar.
UX:
- Flow: Taskbar settings -> Window Switcher -> turn off "Switch windows with a shortcut" -> event tap stops at once; turning it back on re-enables it
- Surface: inline toggle at the top of the Window Switcher page
- States: on (tap active when Accessibility is allowed); off (tap torn down, Shortcut and Show on dimmed)
- Words: toggle "Switch windows with a shortcut", footer explaining hold/Shift/Escape/quick-tap behavior
- Access: standard switch; VoiceOver "Switch windows with a shortcut, on, switch"
Status: todo

### S-087 Choose Mica to see the wallpaper through the taskbar
As the user, with transparency effects on, I pick "Mica" in the Type menu,
and every surface shows my wallpaper, blurred and tinted, as Windows 11's
Mica does; windows behind no longer show through.
Screens: settings.png, bar-mica.png, start-mica.png, bar-menu-mica.png
Depends: S-086
Acceptance:
- [snap] The Type menu lists "Acrylic" and "Mica", in that order.
- [snap] With Mica, against the sample wallpaper: the taskbar shows the strip of the wallpaper it sits on, heavily blurred under the Mica tint; Start and an open menu show the part of the wallpaper behind them. A window behind the taskbar does not show through.
- [unit] Which part of the wallpaper a surface shows follows the surface's frame on its display and the wallpaper's placement there (fill, fit, stretch, center; macOS does not tell apps a wallpaper is tiled), so a menu opened anywhere matches the taskbar under it.
- [self] The blurred wallpaper is made once per wallpaper and display, off the main thread; moving windows, opening a menu, or hovering an app icon draws nothing new. Opening Start or a menu is no slower than with Acrylic (`Rebar --perf start`, `Rebar --perf menu`).
- [self] The choice applies at once to every open surface and is kept after a restart.
- [unit] Mica is a second case of `TransparencyKind` with its own view; no other file changed to add it.
- [manual] With a real wallpaper on each display, each display's taskbar shows its own wallpaper. With Screen Recording allowed it is the wallpaper as macOS shows it, moving ones included; without it, the wallpaper's file, and a moving one gives only its color. Never a blur of the windows behind.
UX:
- Flow: Taskbar settings -> Type -> "Mica" -> every surface changes at once; "Acrylic" is the way back
- Surface: the Type menu of S-086
- Words: value "Mica"; the footer gains "Mica tints them with your wallpaper instead."
- Access: VoiceOver "Type, Mica, pop-up button"
Notes: the snapshot and the self-test use a sample wallpaper from `SeedData`, never the user's.
Check: [unit], the self-test, and the bar-mica, start-mica, and bar-menu-mica snapshots, light and dark, pass (2026-12-10); Acrylic's snapshots are still pixel for pixel the shots from before S-086. `Wallpapers` (`UI/Wallpapers.swift`) draws each display's wallpaper at an eighth of the display's size, blurs it, and softens its color, once per display and off the main thread; each surface shows its part through a layer's `contentsRect`, moved when its window moves. Start and the thumbnail picker rise a few points as they open; the wallpaper follows at the end of the rise. Not measured: `Rebar --perf start` and `--perf menu` with Mica, which need the running copy switched to Mica. Needs a person: a real wallpaper on each display, and a moving one.
Changed 2026-12-10 with S-089: on the user's Mac, macOS reports the default still picture for every display, whatever moving wallpaper is set, so with Screen Recording allowed Rebar now captures each display with every window above the desktop level left out, which is the wallpaper as shown. The file is read only without Screen Recording.
Confirmed: the user tried transparency effects on their Mac and said they work (2026-12-10).
Status: done

### S-094 Record a custom shortcut for the window switcher
As the user, I open the Window Switcher page in Taskbar settings, click the
shortcut control, and press any modifier and key (such as Command-Tab or
Option-Tab) to make it my switcher shortcut.
Screens: settings-switcher.png
Depends: S-092, S-074
Acceptance:
- [snap] Taskbar Settings has a "Switcher" sidebar page with a "Shortcut" recorder showing the current combo (default "⌥ Tab") and a "Reset" button when changed.
- [unit] `SwitcherShortcut` requires at least one of Command, Option, or Control plus a non-modifier key (not Escape); Shift is disallowed in the base shortcut so Shift always reverses direction.
- [unit] Key-code formatting covers Tab, Space, Backtick, ISO Section (§), letters, digits, arrows, and function keys, and survives serialization to `UserDefaults`.
- [self] Recording a new valid shortcut saves immediately and survives a restart; invalid input (bare key or Shift-only) keeps the previous shortcut and shows an inline error; Reset restores Option-Tab.
- [manual] Clicking the recorder and pressing Command-Tab captures "⌘ Tab" without triggering macOS's built-in switcher, and pressing Escape cancels recording without changing the shortcut.
UX:
- Flow: Taskbar settings -> Window Switcher -> click Shortcut button -> "Press shortcut…" -> press modifier + key -> saved at once; Escape cancels recording; "Reset" returns to Option-Tab
- Surface: inline control on the Window Switcher sidebar page of Taskbar settings
- States: idle (shows current shortcut, e.g. "⌥ Tab"); recording ("Press shortcut…" highlighted); invalid key (inline message: "Include Command, Option, or Control with a key. Shift always steps backward."); Accessibility not allowed (inline notice with "Open Permissions…" button)
- Words: sidebar/title "Switcher", label "Shortcut", recording prompt "Press shortcut…", button "Reset", tooltip "Record the modifier and key that open the window switcher"
- Access: standard focusable button; VoiceOver reads "Shortcut, Option Tab, button" and announces "Press shortcut" when recording
Status: todo

### S-095 Choose which display shows the window switcher
As the user, I pick Display with pointer, Display with active window, or Main
display on the Window Switcher page of Taskbar settings, and the switcher opens
centered on that display.
Screens: settings-switcher.png, switcher-default.png
Depends: S-093, S-094, S-018
Acceptance:
- [snap] The Window Switcher page has a "Show on" picker with "Display with pointer" (default), "Display with active window", and "Main display".
- [unit] Target-display resolution picks the display containing the pointer, owning the frontmost window, or marked main, falling back to main when unavailable.
- [self] Changing "Show on" moves where the switcher opens across sample displays and survives a restart.
- [manual] On a multi-display Mac, move the pointer to a secondary display and confirm the switcher centers there, then switch the setting to "Main display" and "Display with active window".
UX:
- Flow: Taskbar settings -> Window Switcher -> Show on -> next open uses the chosen display; picking another option is the way back
- Surface: inline pop-up picker on the Window Switcher page
- States: dimmed when "Switch windows with a shortcut" is off
- Words: label "Show on", values "Display with pointer", "Display with active window", "Main display"
- Access: standard pop-up button; VoiceOver "Show on, Display with pointer, pop-up button"
Status: todo

### S-096 Turn the window switcher off
As the user, I turn off "Switch windows with a shortcut" on the Window Switcher
page of Taskbar settings, and Rebar stops intercepting the shortcut so macOS or
another app handles it.
Screens: settings-switcher.png
Depends: S-094
Acceptance:
- [snap] The Window Switcher page starts with the toggle "Switch windows with a shortcut", on by default; turning it off dims Shortcut and Show on.
- [self] Turning it off immediately closes any open switcher and stops the switcher from reacting to shortcuts; the choice survives a restart.
- [manual] With Command-Tab configured and the toggle turned off, macOS's own Command-Tab switcher works again immediately without restarting Rebar.
UX:
- Flow: Taskbar settings -> Window Switcher -> turn off "Switch windows with a shortcut" -> event tap stops at once; turning it back on re-enables it
- Surface: inline toggle at the top of the Window Switcher page
- States: on (tap active when Accessibility is allowed); off (tap torn down, Shortcut and Show on dimmed)
- Words: toggle "Switch windows with a shortcut", footer explaining hold/Shift/Escape/quick-tap behavior
- Access: standard switch; VoiceOver "Switch windows with a shortcut, on, switch"
Status: todo

### S-088 Set how strongly transparency shows through
As the user, with transparency effects on, I drag the "Strength" slider,
and more or less of the windows behind (Acrylic) or the wallpaper (Mica)
shows through every surface.
Screens: settings.png, bar-default.png, bar-acrylic.png, bar-acrylic-strong.png, start-acrylic-strong.png, bar-mica-strong.png
Depends: S-086
Acceptance:
- [snap] Under Type, a "Strength" slider from 0% to 100% in steps of 1%, with the value beside it; 50% is the default. It is dimmed while the switch is off.
- [snap] Acrylic at 50% is today's look (the 82% tint); Mica at 50% looks like Windows 11's own Mica. At 100% the surfaces are nearly see-through: what is behind shows in its own colors, blurred; at 0% the surface is almost solid.
- [unit] Strength lowers the type's tint, down to 12% at 100%; above 50% it also fades out the system blur's own fill under Acrylic. The blur stays the same. At 50%, over a white and a black background, the taskbar's clock and Start's text keep a contrast of at least 4.5:1 in light and dark.
- [manual] Every surface follows the slider while it is dragged.
- [self] Each type keeps its own strength, so switching between Acrylic and Mica brings back the value last set for that type; both are kept after a restart.
UX:
- Flow: Taskbar settings -> Strength -> every surface follows while the slider moves; the old value is the way back
- Surface: inline slider on the Taskbar page, under Type, the `SettingsSlider` of Size
- States: dimmed while transparency effects are off
- Words: label "Strength", values "0%" to "100%"; hover help "How much of the windows behind or the wallpaper shows through"
- Access: a standard slider; VoiceOver "Strength, 50%"
Check: [unit], the self-test, and the settings, bar-mica-strong, and bar-acrylic-strong snapshots, light and dark, pass (2026-12-10); Acrylic at 50% is still pixel for pixel the look from before S-086. Each type's gray and its opacity at 0%, 50%, and 100% live in RebarKit (`TransparencyKind.tint`), where the contrast test checks the worst background: white behind a dark tint, black behind a light one. That keeps 100% at a 68% tint in dark and 53% in light, so the dark look changes less than the light one. Acrylic's snapshot at 100% shows little, since the screen behind it is plain. Needs a person: drag the slider with Mica and with Acrylic over real windows and wallpaper.
Changed 2026-12-10 after the user tried it: Acrylic at 100% was barely different from 50%. The system blur under Acrylic has its own fill (84% white or dark) and Strength never touched it, and 100% stopped where text keeps 4.5:1 over any background (a 68% tint in dark). The user wants 100% nearly see-through and blurred, so 100% now drops that fill and thins Rebar's tint to 12%, for Mica too; text over a busy or very bright background can be hard to read there, which is the user's choice. 50% and below are unchanged, pixel for pixel. The Acrylic snapshots now show a busy sample window behind the taskbar and Start, taken from the screen, since a capture of the window alone blurs nothing. `BlurView` finds the fill by the names macOS gives its layers ("fill", "tone"); should those change, Acrylic keeps macOS's own fill at every Strength, and the self-test's "drops the material's own fill" check fails.
Confirmed: the user tried transparency effects on their Mac and said they work (2026-12-10).
Status: done

### S-094 Record a custom shortcut for the window switcher
As the user, I open the Window Switcher page in Taskbar settings, click the
shortcut control, and press any modifier and key (such as Command-Tab or
Option-Tab) to make it my switcher shortcut.
Screens: settings-switcher.png
Depends: S-092, S-074
Acceptance:
- [snap] Taskbar Settings has a "Switcher" sidebar page with a "Shortcut" recorder showing the current combo (default "⌥ Tab") and a "Reset" button when changed.
- [unit] `SwitcherShortcut` requires at least one of Command, Option, or Control plus a non-modifier key (not Escape); Shift is disallowed in the base shortcut so Shift always reverses direction.
- [unit] Key-code formatting covers Tab, Space, Backtick, ISO Section (§), letters, digits, arrows, and function keys, and survives serialization to `UserDefaults`.
- [self] Recording a new valid shortcut saves immediately and survives a restart; invalid input (bare key or Shift-only) keeps the previous shortcut and shows an inline error; Reset restores Option-Tab.
- [manual] Clicking the recorder and pressing Command-Tab captures "⌘ Tab" without triggering macOS's built-in switcher, and pressing Escape cancels recording without changing the shortcut.
UX:
- Flow: Taskbar settings -> Window Switcher -> click Shortcut button -> "Press shortcut…" -> press modifier + key -> saved at once; Escape cancels recording; "Reset" returns to Option-Tab
- Surface: inline control on the Window Switcher sidebar page of Taskbar settings
- States: idle (shows current shortcut, e.g. "⌥ Tab"); recording ("Press shortcut…" highlighted); invalid key (inline message: "Include Command, Option, or Control with a key. Shift always steps backward."); Accessibility not allowed (inline notice with "Open Permissions…" button)
- Words: sidebar/title "Switcher", label "Shortcut", recording prompt "Press shortcut…", button "Reset", tooltip "Record the modifier and key that open the window switcher"
- Access: standard focusable button; VoiceOver reads "Shortcut, Option Tab, button" and announces "Press shortcut" when recording
Status: todo

### S-095 Choose which display shows the window switcher
As the user, I pick Display with pointer, Display with active window, or Main
display on the Window Switcher page of Taskbar settings, and the switcher opens
centered on that display.
Screens: settings-switcher.png, switcher-default.png
Depends: S-093, S-094, S-018
Acceptance:
- [snap] The Window Switcher page has a "Show on" picker with "Display with pointer" (default), "Display with active window", and "Main display".
- [unit] Target-display resolution picks the display containing the pointer, owning the frontmost window, or marked main, falling back to main when unavailable.
- [self] Changing "Show on" moves where the switcher opens across sample displays and survives a restart.
- [manual] On a multi-display Mac, move the pointer to a secondary display and confirm the switcher centers there, then switch the setting to "Main display" and "Display with active window".
UX:
- Flow: Taskbar settings -> Window Switcher -> Show on -> next open uses the chosen display; picking another option is the way back
- Surface: inline pop-up picker on the Window Switcher page
- States: dimmed when "Switch windows with a shortcut" is off
- Words: label "Show on", values "Display with pointer", "Display with active window", "Main display"
- Access: standard pop-up button; VoiceOver "Show on, Display with pointer, pop-up button"
Status: todo

### S-096 Turn the window switcher off
As the user, I turn off "Switch windows with a shortcut" on the Window Switcher
page of Taskbar settings, and Rebar stops intercepting the shortcut so macOS or
another app handles it.
Screens: settings-switcher.png
Depends: S-094
Acceptance:
- [snap] The Window Switcher page starts with the toggle "Switch windows with a shortcut", on by default; turning it off dims Shortcut and Show on.
- [self] Turning it off immediately closes any open switcher and stops the switcher from reacting to shortcuts; the choice survives a restart.
- [manual] With Command-Tab configured and the toggle turned off, macOS's own Command-Tab switcher works again immediately without restarting Rebar.
UX:
- Flow: Taskbar settings -> Window Switcher -> turn off "Switch windows with a shortcut" -> event tap stops at once; turning it back on re-enables it
- Surface: inline toggle at the top of the Window Switcher page
- States: on (tap active when Accessibility is allowed); off (tap torn down, Shortcut and Show on dimmed)
- Words: toggle "Switch windows with a shortcut", footer explaining hold/Shift/Escape/quick-tap behavior
- Access: standard switch; VoiceOver "Switch windows with a shortcut, on, switch"
Status: todo

### S-089 See a new wallpaper in Mica after changing it
As the user, I change my wallpaper, or switch to a Space with another
wallpaper, and Mica shows the new one without a restart.
Screens: bar-mica.png
Depends: S-087
Acceptance:
- [self] A wallpaper change on a display reaches that display's surfaces within two seconds; other displays keep theirs.
- [self] A Space with its own wallpaper shows that wallpaper once the switch to it ends.
- [manual] A wallpaper that changes with the time of day or with light and dark follows the picture macOS shows, within a minute of the change.
- [manual] Changing a display's resolution or arrangement keeps the right strip of the wallpaper under each taskbar.
Check: [unit] and the self-test pass (2026-12-10), and Acrylic's snapshots still match the shots from before S-086. While Mica is in use, `Wallpapers` compares each display's wallpaper file, placement, size, appearance, and when System Settings last set a wallpaper every second, and makes again only the displays that changed; a Space switch or a display change makes every display again once it has settled, and every display is read again each minute for moving and dynamic wallpapers. A new picture fades in over 0.4 s. With Mica not in use nothing is read or captured. Tried on the user's Mac outside the app: a capture of each of the three displays with every window above the desktop level left out gave the moving wallpaper's current picture, with no windows, menu bar, or desktop icons, in 40 ms plus the capture. Needs a person: change the wallpaper, switch to a Space with another one, wait for a moving one to change, and rearrange the displays; also whether the Screen Recording indicator shows at each minute's capture.
Confirmed: the user tried transparency effects on their Mac and said they work (2026-12-10).
Status: done

## M13 Window switcher

From the user's request on 2026-12-14: replace the standalone AltTab app with
a Windows 11-style window switcher built into Rebar, using the windows, browser
profiles, single-window activation, thumbnails, and materials Rebar already has.
Ends with: quick-tapping a custom shortcut switches immediately to the previous
window; holding it shows a centered Windows 11 thumbnail grid on the chosen
display, with a Window Switcher page in Taskbar settings to record any shortcut,
pick the display, or turn it off.

### S-092 Switch to the previous window with a quick shortcut tap
As the user, I tap Option-Tab (or my chosen shortcut) briefly and switch
immediately to the window I used before, without the window switcher panel
flashing on screen.
Screens: switcher-default.png
Depends: S-005, S-007
Acceptance:
- [unit] Window history orders open windows most-recently-used first (reconciled with the window server's front-to-back stack) and places minimized windows after them in MRU order.
- [unit] Promoting a window on switch updates MRU order immediately, so two quick taps in a row bounce cleanly between two windows without waiting for a scan.
- [unit] With all windows minimized, the first tap picks index 0 so it restores; with zero windows, nothing happens.
- [self] Starting a switcher session and releasing the modifier before the hold delay (120 ms) switches to the previous window (focusing an open one or restoring a minimized one) without showing the panel.
- [self] Starting a switcher session closes any open Rebar overlay (Start, menu, thumbnail picker, or widget popup) through `Overlays`.
- [manual] A quick Option-Tab (or recorded Command-Tab) tap bounces between two real windows across apps or browser profiles with zero flicker and never triggers macOS's own switcher.
UX:
- Flow: press and release switcher shortcut within 120 ms -> previous window is focused or restored -> repeating bounces back
- Surface: none on quick tap (acts directly on windows; holding opens the panel of S-093)
- States: zero windows: no-op; one open window: no-op; next window minimized: restores and focuses it; Accessibility not allowed: shortcut is inactive
- Words: none
- Access: keyboard-only; never steals focus from the target window
Status: doing
Check: [unit] (119 tests) and [self] (320 + 16 checks) pass (2026-12-14). Needs a person: quick Option-Tab / Command-Tab tap on real windows.

### S-093 Hold the shortcut to see and cycle open and minimized windows
As the user, I hold the shortcut's modifier and press the key to see a Windows 11
window switcher centered on screen with live thumbnails, step forward or backward
(with Shift or arrow keys), and release the modifier to switch.
Screens: switcher-default.png, switcher-solid.png, switcher-mica.png, switcher-profiles.png, switcher-many.png, switcher-no-permission.png
Depends: S-092, S-011, S-069, S-086
Acceptance:
- [snap] A rounded panel using `SurfaceBackground` (Acrylic, Mica, or Solid) and `Win11` tokens shows a wrapping grid of window cards (centered rows): app icon (with browser profile mark when split), one-line title with full-title tooltip, and live thumbnail below; the selected card has a lit fill and 2 pt accent border.
- [snap] Minimized windows sit at the end with dimmed thumbnails and a minimized symbol in the header; without Screen Recording, cards show the app icon on a plain card.
- [snap] With many windows (20+), the grid caps height to the usable display area and scrolls to keep the selected card visible.
- [unit] Pressing the trigger key steps forward and wraps; adding Shift steps backward and wraps; Left, Right, Up, and Down move across the grid's rows and columns.
- [self] Holding past 120 ms opens the switcher panel; stepping updates selection; releasing the modifier focuses or restores the selected window and closes the panel; Escape or a click outside cancels without switching; clicking a card switches immediately.
- [self] While the switcher is open, hovering a taskbar app icon does not open the thumbnail picker (`Overlays.allowsHoverPicker`).
- [self] `Rebar --perf switcher` opens in under 50 ms cold and under 16 ms warm, with no main-thread block over 16 ms.
- [manual] Hold Option-Tab (or Command-Tab), step across windows on multiple displays (including browser profiles, minimized windows, and Rebar's own Settings window), cancel with Escape, click a card, and confirm full-screen windows are covered cleanly.
UX:
- Flow: hold modifier + press key (> 120 ms) -> switcher panel appears centered -> press key / Shift+key / arrows to pick -> release modifier (or click card / press Return) -> switches and closes; Escape or click outside cancels without switching
- Surface: non-activating floating panel at popup/switcher level (`OverlayPanel`), above menus and full-screen windows (a tool kept open only while held)
- States: cached thumbnail shows on frame 0 while live capture refreshes off the main thread; no Screen Recording shows app icon; minimized window shows dimmed card + minimized symbol; 20+ windows scroll smoothly with overlay scroll bar; Reduce Motion skips fade
- Words: accessibility label "Window switcher", card value "minimized" when minimized, tooltip is full window title
- Access: full keyboard flow; selection uses both 2 pt border and lit fill (not color alone); minimized state uses symbol + VoiceOver value; Reduce Motion uses instant show/hide; Reduce Transparency uses solid Windows 11 fill
Check: [unit], [self], [snap], and grid checks pass (2026-12-14). Needs a person: try with real windows.
Status: doing

### S-094 Record a custom shortcut for the window switcher
As the user, I open the Window Switcher page in Taskbar settings, click the
shortcut control, and press any modifier and key (such as Command-Tab or
Option-Tab) to make it my switcher shortcut.
Screens: settings-switcher.png
Depends: S-092, S-074
Acceptance:
- [snap] Taskbar Settings has a "Switcher" sidebar page with a "Shortcut" recorder showing the current combo (default "⌥ Tab") and a "Reset" button when changed.
- [unit] `SwitcherShortcut` requires at least one of Command, Option, or Control plus a non-modifier key (not Escape); Shift is disallowed in the base shortcut so Shift always reverses direction.
- [unit] Key-code formatting covers Tab, Space, Backtick, ISO Section (§), letters, digits, arrows, and function keys, and survives serialization to `UserDefaults`.
- [self] Recording a new valid shortcut saves immediately and survives a restart; invalid input (bare key or Shift-only) keeps the previous shortcut and shows an inline error; Reset restores Option-Tab.
- [manual] Clicking the recorder and pressing Command-Tab captures "⌘ Tab" without triggering macOS's built-in switcher, and pressing Escape cancels recording without changing the shortcut.
UX:
- Flow: Taskbar settings -> Window Switcher -> click Shortcut button -> "Press shortcut…" -> press modifier + key -> saved at once; Escape cancels recording; "Reset" returns to Option-Tab
- Surface: inline control on the Window Switcher sidebar page of Taskbar settings
- States: idle (shows current shortcut, e.g. "⌥ Tab"); recording ("Press shortcut…" highlighted); invalid key (inline message: "Include Command, Option, or Control with a key. Shift always steps backward."); Accessibility not allowed (inline notice with "Open Permissions…" button)
- Words: sidebar/title "Switcher", label "Shortcut", recording prompt "Press shortcut…", button "Reset", tooltip "Record the modifier and key that open the window switcher"
- Access: standard focusable button; VoiceOver reads "Shortcut, Option Tab, button" and announces "Press shortcut" when recording
Check: [unit], [self], [snap], and grid checks pass (2026-12-14). Needs a person: try with real windows.
Status: doing

### S-095 Choose which display shows the window switcher
As the user, I pick Display with pointer, Display with active window, or Main
display on the Window Switcher page of Taskbar settings, and the switcher opens
centered on that display.
Screens: settings-switcher.png, switcher-default.png
Depends: S-093, S-094, S-018
Acceptance:
- [snap] The Window Switcher page has a "Show on" picker with "Display with pointer" (default), "Display with active window", and "Main display".
- [unit] Target-display resolution picks the display containing the pointer, owning the frontmost window, or marked main, falling back to main when unavailable.
- [self] Changing "Show on" moves where the switcher opens across sample displays and survives a restart.
- [manual] On a multi-display Mac, move the pointer to a secondary display and confirm the switcher centers there, then switch the setting to "Main display" and "Display with active window".
UX:
- Flow: Taskbar settings -> Window Switcher -> Show on -> next open uses the chosen display; picking another option is the way back
- Surface: inline pop-up picker on the Window Switcher page
- States: dimmed when "Switch windows with a shortcut" is off
- Words: label "Show on", values "Display with pointer", "Display with active window", "Main display"
- Access: standard pop-up button; VoiceOver "Show on, Display with pointer, pop-up button"
Check: [unit], [self], [snap], and grid checks pass (2026-12-14). Needs a person: try with real windows.
Status: doing

### S-096 Turn the window switcher off
As the user, I turn off "Switch windows with a shortcut" on the Window Switcher
page of Taskbar settings, and Rebar stops intercepting the shortcut so macOS or
another app handles it.
Screens: settings-switcher.png
Depends: S-094
Acceptance:
- [snap] The Window Switcher page starts with the toggle "Switch windows with a shortcut", on by default; turning it off dims Shortcut and Show on.
- [self] Turning it off immediately closes any open switcher and stops the switcher from reacting to shortcuts; the choice survives a restart.
- [manual] With Command-Tab configured and the toggle turned off, macOS's own Command-Tab switcher works again immediately without restarting Rebar.
UX:
- Flow: Taskbar settings -> Window Switcher -> turn off "Switch windows with a shortcut" -> event tap stops at once; turning it back on re-enables it
- Surface: inline toggle at the top of the Window Switcher page
- States: on (tap active when Accessibility is allowed); off (tap torn down, Shortcut and Show on dimmed)
- Words: toggle "Switch windows with a shortcut", footer explaining hold/Shift/Escape/quick-tap behavior
- Access: standard switch; VoiceOver "Switch windows with a shortcut, on, switch"
Check: [unit], [self], [snap], and grid checks pass (2026-12-14). Needs a person: try with real windows.
Status: doing

## M14 Window previews: order and size

From the user's request on 2026-12-21: window thumbnails jumped around as
focus changed (because macOS Accessibility reports an app's windows in
dynamic Z-order), thumbnails could not be rearranged manually, and
thumbnails in the thumbnail picker and window switcher had fixed sizes.

Decided with the user (2026-12-21):
- Match Windows 11's stable creation order for each app icon's thumbnails,
  and allow drag-and-drop reordering in the thumbnail picker.
- Drop drag-and-drop reordering in the window switcher for now (kept in
  Later while the switcher stays MRU-ordered).
- Provide two separate "Thumbnail size" sliders in Taskbar settings: one
  on the Taskbar page for the thumbnail picker, and one on the Switcher
  page for the window switcher.

Ends with: thumbnails stay in stable creation order across focus changes,
can be dragged sideways to reorder inside the thumbnail picker, and can
be sized independently for the thumbnail picker and the window switcher.

### S-097 Keep an app's thumbnails in creation order
As the user, I open and switch between several windows of an app and their
thumbnails stay in the order the windows were opened, as on Windows 11,
instead of reshuffling as focus changes.
Screens: flyout-many.png, flyout-secondary.png
Depends: S-012, S-020
Acceptance:
- [unit] Stable per-icon window order in `RebarKit`: existing windows keep their relative positions across focus, stacking, and minimize/restore changes; newly opened windows append on the right ordered by `CGWindowID` ascending (creation order, including windows already open at launch); closed windows are removed.
- [unit] `AppEntry.windows` remains front-to-back so Command-click cycling (`Click.cycleTarget`), active browser profile detection (`Taskbar.activeIconID`), and opening a new window in a browser profile (`Click.newWindowTarget`) are unchanged.
- [unit] Secondary taskbars show only that display's windows in the same stable order; moving a window across displays never duplicates or loses its slot.
- [self] Focusing a later window, or minimizing and restoring a window, does not move its thumbnail in the thumbnail picker.
- [manual] Open four windows of an app, focus them in different orders and minimize/restore one, and confirm their thumbnails stay in creation order on both main and secondary taskbars while Command-click still cycles MRU.
UX:
- Flow: open windows of an app -> hover or click the app icon -> thumbnails appear oldest-to-newest left to right -> focus or minimize any window -> thumbnails keep their slots
- Surface: inline inside the existing thumbnail picker (no new UI or setting)
- States: single window: one card as before; new window opened: appends at the right end; window closed: leaves and neighbors close the gap
- Words: none
- Access: VoiceOver reads thumbnails in the same stable left-to-right order
Check: [unit] (125 tests), [self] (321 + 16 checks), grid checks, and flyout-many/flyout-secondary light and dark snapshots pass (2026-12-21). Needs a person: switch between real windows of one app and confirm thumbnails stay in creation order.
Status: done

### S-098 Drag thumbnails to reorder an app's windows
As the user, I drag a thumbnail sideways inside the thumbnail picker and
the other thumbnails make room, letting me set my own order for that
app's windows.
Screens: flyout-drag.png
Depends: S-097, S-024
Acceptance:
- [snap] `flyout-drag` shows the dragged thumbnail lifted slightly (`Win11.cardLiftScale`) with neighboring thumbnails shifted into place.
- [unit] Moving a window to another slot updates that app icon's stable window order and preserves the order of all other windows, including when dragging within a secondary taskbar's display subset.
- [self] Dragging a thumbnail across its neighbors commits the new order, suppresses the click that ends the drag so the window is not focused, and keeps the new order across picker close/reopen and focus changes (until the window closes).
- [self] While a drag is in progress, Peek stays paused and an unpinned hover picker stays open even if the pointer drifts outside its bounds; releasing ends the drag cleanly.
- [manual] Hover or click an app icon with three or more windows, drag the last thumbnail to the first slot on both main and secondary taskbars, confirm it stays there after switching windows, and confirm plain clicks and close buttons still work.
UX:
- Flow: open thumbnail picker -> drag a thumbnail sideways -> neighbors slide aside -> release to drop in the new slot; dragging back is the way back
- Surface: inline inside the existing thumbnail picker (acts directly on thumbnails already on screen)
- States: single window: drag disabled; dragging: card lifts (`Win11.liftScale`), follows pointer, Peek paused, hover-leave held; Reduce Motion: swaps without slide animation
- Words: none on screen; VoiceOver custom actions "Move Left" and "Move Right" when an app has multiple windows
- Access: full keyboard/VoiceOver reordering via "Move Left" and "Move Right" actions on each thumbnail
Check: [unit] (127 tests), [self] (328 + 16 checks), grid checks, and flyout-drag light and dark snapshots pass (2026-12-21). Needs a person: drag thumbnails sideways on main and secondary taskbars and confirm clicks and close buttons still work.
Status: done

### S-099 Choose how large thumbnails are in the thumbnail picker
As the user, I drag the "Thumbnail size" slider on the Taskbar page of
Taskbar settings, and the thumbnail picker's cards grow or shrink to
match.
Screens: settings.png, flyout-many.png, flyout-large.png
Depends: S-012, S-074
Acceptance:
- [snap] The Taskbar page has a "Thumbnails" section with a "Thumbnail size" slider from 75% to 200% in steps of 1%, with the percentage beside it; 100% is the default.
- [snap] At 100%, `flyout-many` matches the existing Windows 11 size (208 pt card width, 116 pt thumbnail height) pixel for pixel; at 150% (`flyout-large`), card width and thumbnail height scale by 1.5x (whole points on the grid) while staying within the display's width.
- [unit] Thumbnail picker layout in `RebarKit` scales ideal card width and thumbnail height by the chosen factor, clamps card width down to `cardMinWidth` when many windows exceed `maxWidth`, and rounds sizes to whole points.
- [self] Changing Thumbnail size resizes an open thumbnail picker at once, captures live pictures at the scaled height (`Win11.thumbHeight * 2`), and survives a restart.
- [manual] Pin open a multi-window thumbnail picker alongside Taskbar settings and drag Thumbnail size from 75% to 200%: the picker resizes smoothly, stays inside the display, and previews remain sharp at 200%.
UX:
- Flow: Taskbar settings -> Taskbar -> Thumbnails -> drag "Thumbnail size" -> open thumbnail picker resizes at once; dragging back to 100% is the way back
- Surface: inline `SettingsSlider` in a "Thumbnails" section on the Taskbar page (changes one value on something already on screen)
- States: 75% compact, 100% default (Windows 11's own size), 200% large; crowded picker shrinks card width to fit display width without overflowing
- Words: section "Thumbnails", label "Thumbnail size", values "75%" to "200%", hover help "How large thumbnails are in the thumbnail picker: 100% is Windows 11's own size"
- Access: standard slider; VoiceOver "Thumbnail size, 100%"
Check: [unit] (129 tests), [self] (330 + 17 checks), grid checks, and settings, flyout-many, and flyout-large light and dark snapshots pass (2026-12-21). Needs a person: drag the slider beside an open pinned thumbnail picker and verify crisp thumbnails at 200%.
Status: done

### S-100 Choose how large thumbnails are in the window switcher
As the user, I drag the "Thumbnail size" slider on the Switcher page of
Taskbar settings, and the window switcher's cards grow or shrink to
match.
Screens: settings-switcher.png, switcher-default.png, switcher-large.png
Depends: S-093, S-094
Acceptance:
- [snap] The Switcher page has a "Thumbnail size" slider from 75% to 200% in steps of 1%, with the percentage beside it (100% default), dimmed while "Switch windows with a shortcut" is off.
- [snap] At 100%, `switcher-default` matches the existing size (240 pt card width, 144 pt thumbnail height) pixel for pixel; at 150% (`switcher-large`), cards scale proportionally while keeping card widths multiples of 8 pt and card heights multiples of 4 pt (passing layout grid checks).
- [unit] `SwitcherLayout.compute` with scaled metrics adjusts column count, wrapping rows, and scrolling cleanly across 75%-200% without overflowing `maxWidthFraction` or `maxHeightFraction`.
- [self] Changing Thumbnail size on the Switcher page scales the switcher's layout and capture height (`Win11.switcherThumbHeight * 2`) at once and survives a restart, independently of the taskbar's Thumbnail size.
- [manual] Set Switcher's Thumbnail size to 75%, 100%, and 175%, hold the switcher shortcut with few and many windows, and confirm the grid re-wraps, scrolls when needed, and keeps thumbnails sharp.
UX:
- Flow: Taskbar settings -> Switcher -> drag "Thumbnail size" -> next open (or open switcher) uses the new card size; dragging back to 100% is the way back
- Surface: inline `SettingsSlider` on the Switcher page (changes one value on a surface)
- States: dimmed while "Switch windows with a shortcut" is off; 75%-200% range; large sizes reduce columns per row and scroll vertically when needed
- Words: label "Thumbnail size", values "75%" to "200%", hover help "How large thumbnails are in the window switcher: 100% is Windows 11's own size"
- Access: standard slider; VoiceOver "Thumbnail size, 100%"
Check: [unit] (130 tests), [self] (332 + 17 checks), grid checks, and settings-switcher, switcher-default, and switcher-large light and dark snapshots pass (2026-12-21). Needs a person: test 75%, 100%, and 175% with real windows and verify sharp live previews and smooth scrolling.
Status: done

## Dropped
- Accounts, sync, sharing, analytics, onboarding tour: one user, one Mac.
- Windows jump list of recent files and tasks: needs per-app integrations.
- Search box in Start and a keyboard shortcut for Start: the user opens apps by name with Raycast on the Windows key.
- Phone Link panel, Microsoft account and OneDrive in the account menu, promoted apps in Recommended: they exist for the vendor.

## Later
- Overflow chevron when app icons do not fit even at the smallest cell size.
- Start: folders in Pinned, a More page for Recommended, the Start button's own right-click menu, and a choice of which folders show next to the power button.
- Tray area and show-desktop corner.
- Media widget for apps other than Music and Spotify (browsers, other players): needs a private-framework workaround the user chose not to rely on.
- Widgets on secondary taskbars; more widgets (weather, battery, system stats).
- Number shortcuts (Win+1 style).
- Auto-hide, left alignment, top or side placement.
- "All Spaces" mode; never-combine and labelled buttons.
- Browser profiles: the profile's own picture as the profile mark; profiles in Safari and Firefox, which work differently from Chromium.
- Start's own right-click menus (pinned apps, All, Recommended) drawn like Windows 11, with the menu panel of S-081.
- More transparency types (such as a clear Liquid Glass look), a tint from the accent color, and a separate choice per surface.
- Window switcher: drag-and-drop reordering of window cards (deferred while the switcher stays MRU-ordered), a second shortcut for the active app's windows only, cross-Space ("All Spaces") window discovery, in-switcher keyboard actions (W close, M minimize, Q quit) and card close buttons, and live Peek behind the switcher.
