# Fix log

## 2026-12-07 Taskbar looked broken after a rebuild
Symptom: no thumbnails on hover, windows no longer kept clear of the taskbar,
empty secondary taskbar, jump menu with only the pin item.
Cause: the build is signed ad hoc, so macOS dropped the Accessibility grant
for the new binary while System Settings still showed the switch on. With no
Accessibility the taskbar shows pinned apps only, and nothing said why.
Fix: the taskbar shows an "Allow Accessibility…" notice that opens
Permissions whenever Accessibility is missing.
Rule: when a permission is missing, say so where the user is looking; never
let a missing permission look like a broken feature.

## 2026-12-07 Self-test failed at random
Symptom: picker and hover checks failed on some runs.
Cause: the test taskbar reacted to the real pointer and to clicks of the
person using the Mac.
Fix: with APP_STORE set, the panels ignore mouse events and no global event
monitors are installed.
Rule: test runs never listen to real input devices.

## 2026-12-07 Thumbnails flashed the app's icon before the picture
Symptom: each time the picker opened, every card showed the app's icon for
a moment and then the window's picture.
Cause: pictures were thrown away when the picker closed and only captured
after it opened, and the card showed the icon whenever it had no picture.
Fix: pictures are kept between openings, a first capture starts when the
pointer comes onto the app icon, and the icon shows only when no picture
will come. The picker fades and rises in, fades out, and glides between
app icons.
Rule: a placeholder is for content that will not come, never for content
that is a moment away; keep the last good content on screen until then.

## 2026-12-07 A minimized app lost its app icon
Minimizing WhatsApp with its own yellow button removed it from the taskbar.
Cause: the scanner kept only windows whose Accessibility subrole is
AXStandardWindow, and WhatsApp reports its main window as AXDialog once it is
minimized. Found with `Rebar --windows`, which now lists every window
with its role, subrole, and minimized state, asking the running copy when the
terminal has no Accessibility.
Fix: `WindowRule.counts` also keeps a minimized dialog and any window that
counted before and still exists.
Rule: Never trust one Accessibility attribute to stay the same across a window's states; when a window goes missing, list the raw attributes first.

## The view menu of All opened but its rows could not be clicked (2026-12-07)
Symptom: the Category, Grid, List menu in Start opened, and clicks on its rows did nothing but close it.
Cause: the menu was drawn inside the scrolling page, under the full-size layer that closes any open menu on a click. That layer took every click first. The account and power menus sat above it, so they worked.
Fix: the view button reports where it is (`ViewMenuAnchor`), and `StartView` draws the menu above the closing layer.
Rule: Draw every menu or popover of a panel above its click-to-close layer, never inside the content under it. Snapshots cannot catch this: try each new menu with a real click.

## Some app icons looked smaller than their neighbors (2026-12-08)
Symptom: on the taskbar the Acira Browser icon and Rebar's own icon on the Start button were a few pixels smaller than the icons beside them.
Cause: two things. An old icon that fills its whole square (no rounded shape of its own) is shrunk by macOS onto a gray plate; on a dark taskbar the plate disappears and only the smaller art shows. And an icon comes in several sizes whose plates differ (89% of the side at 18 pt, 81% at 128 pt): a view picks the size nearest to what it shows, so a picture from another source (the app's own `.icns` for the Start button, a single 256 px bitmap in the first fix) is not as large as its neighbors.
Fix: `AppIcons.icon(forApp:)` draws a full-square icon's own art over the plate, cut to the plate's shape, in every size the system's icon comes in. The Start button takes Rebar's icon from the same place as every app icon.
Rule: Take every app icon from one source, and keep all its sizes. Alpha alone does not show how large an icon looks: measure the live taskbar's pixels.

## 2026-12-10 Window restored off-screen after unplugging a display
Symptom: after a colleague went from several displays back to the internal
one, the taskbar listed every window, but a click restored some of them
where no display showed them, and they could not be seen or moved.
Cause: macOS moves the windows showing on an unplugged display, but a
minimized window keeps its old place and comes back there. Rebar
un-minimized and raised the window without checking where it was.
Fix: a click that brings a window forward first moves it onto the clicked
display when no display shows its title bar (S-090).
Rule: before bringing a window forward, make sure a display shows it.

## 2026-12-11 Minimizing or restoring one browser profile flashed another profile
Symptom: with two Edge profiles open in the stack `Edge Personal -> App B -> Edge Work`, minimizing `Edge Personal` with the yellow button let `Edge Work` jump in front of `App B` (and activating `App B` *after* Edge received the click still let `Edge Work` order above the active `App B`), and reopening the minimized `Edge Personal` flashed `Edge Work` while `Edge Personal` unminimized.
Cause: all of a Chromium browser's profiles share one macOS process. Once Edge starts `miniaturize:` while active, AppKit promotes `Edge Work` at the end of `miniaturize:` even if another app activated in the meantime. On restore, calling `FrontWindow.activate` immediately after setting `AXMinimized = false` activated Edge while `Edge Personal` was still animating out of the Dock, briefly raising `Edge Work`.
Fix: `Minimize.nextWindow(after:in:)` checks the layer-0 front-to-back window stack. When `Edge Work` sits behind `App B`, a `CGEventTap` (Accessibility only) intercepts the click on `Edge Personal`'s yellow minimize button before Edge receives it and runs Rebar's minimize path: activate and raise `App B`, wait for Edge's `AXFrontmost` to become false so Edge has resigned active *before* `miniaturize:` begins, then set `AXMinimized = true` (with a z-order safety check `Minimize.obscured` and `AXWindowMiniaturized` fallback for Command-M). On restore, `WindowScanner.focus` waits until the unminimized window is mapped on screen before activating its process.
Rule: a multi-window app must resign active *before* `miniaturize:` starts so AppKit never orders another of its windows forward, and a deminiaturizing window must map on screen before activating its process.

## 2026-12-21 App thumbnails reshuffled whenever focus changed
Symptom: hovering or clicking a multi-window app icon showed its thumbnails in a seemingly random order that kept shifting as the user switched between or minimized windows.
Cause: `WindowScanner` reads `kAXWindowsAttribute`, which macOS returns in dynamic Z-order (front to back), and `ThumbnailPicker.windows` displayed `AppEntry.windows` directly.
Fix: `WindowOrder` in `RebarKit` tracks a stable left-to-right window order per app icon, seeded and appended by ascending `CGWindowID` (monotonic creation order, matching Windows 11). `ThumbnailPicker.windows` reads through `TaskbarModel.orderedWindows`, while `AppEntry.windows` stays front-to-back for Command-click cycling and browser profile detection (S-097).
Rule: keep thumbnail display order separate from Accessibility Z-order; never feed raw `kAXWindowsAttribute` order directly into UI lists that users expect to stay still.

## 2026-12-21 Switcher size self-test failed on CI's virtual display
Symptom: `changing switcher Thumbnail size scales switcher cards without changing taskbar Thumbnail size` passed locally but failed on GitHub Actions (`macos-26`) with `base:(768.0, 512.0) large:(760.0, 512.0)`.
Cause: CI's virtual display is smaller (~1024×768), capping the switcher's 76% max height at 512 pt; with 8 seed windows, both 100% and 150% wrapped into scrolling rows and hit the same 512 pt ceiling.
Fix: `SelfTest+Switcher` tests card scaling with 2 windows on a single row (`224 pt -> 296 pt`), well below the height cap on any display.
Rule: self-tests asserting that a panel grows must use a small item count that cannot saturate CI's smaller virtual display bounds.

## 2026-12-23 Minimizing a window brought another window of the same app forward again
Symptom: with one Edge window on each display and a third behind Claude, minimizing the front Edge window brought the third one over Claude, or moved the focus to Edge on the other display. The fix of 2026-12-11 seemed undone.
Cause: `Minimize.nextWindow` looked at one stack of windows across all displays. The Edge window on the other display was next in it, so the rule took it for the window behind and left the minimize to macOS. The fix of 2026-12-11 had this gap from the start.
Fix: the window behind is the next one on the minimized window's own display, and only a window on that display counts as jumping ahead. With nothing else on the display, the next window anywhere still counts.
Rule: the window server's front-to-back order spans every display; anything about what the person sees behind a window must be worked out per display, and tried with windows on two displays.

## 2026-12-23 A minimized Ghostty window showed every tab as a window
Symptom: now and then the thumbnail picker showed Ghostty's one window as five, one card per tab, most with only the app's icon. It went away by itself.
Cause: with macOS's own tabs every tab is a window. Accessibility lists only the selected tab's window while it is open, but lists every tab as a minimized window once it is minimized. Rebar counted them all until the window was restored.
Fix: `WindowTabs.background` leaves out background tabs. Only the selected tab's window has a tab group. Windows that show up minimized together with it and were no windows before are its tabs. For a window Rebar has not seen before, the titles in the tab group decide. A background tab's frame is no help: it stays where it was when the tab was last shown.
Rule: when a bug comes and goes, try each window state (minimized, hidden, restored, another tab) in a small test app and compare what `Rebar --windows` lists.
