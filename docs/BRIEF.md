# Rebar

A Windows 11 taskbar for the Mac: one merged icon per app, on every display,
behaving and looking as close to Windows 11 as macOS allows. For one user.

Bundle id `com.verswfi.rebar`. Project folder: `rebar`.

## Replaces
Sidebar (the Dock replacement in use today). The macOS Dock stays hidden.

## What belongs in Rebar
The best of Windows on a Mac, not Windows in place of the Mac. Rebar takes
over what the Dock does, and window switching. The menu bar, Spotlight,
Control Center, notifications, and window tiling stay the Mac's own. A
feature that copies one of those does not belong in Rebar, even when
Windows 11 has it.

## Main jobs
1. **Switch windows from merged icons.** One icon per app, centered, with
   the Windows 11 pill under running apps (wide for the active app).
   - One window: click focuses it; click again when active minimizes it;
     click when minimized restores it.
   - Several windows: click opens the thumbnail picker, which stays until a
     window is picked. Command-click cycles the windows (Control-click is a
     right-click on a Mac).
   - Hover: live thumbnails with title, close button, and peek.
   - Middle-click or Shift+click opens a new window; middle-click a
     thumbnail closes that window.
2. **One taskbar per display, Windows 11 rule.** The main display's bar
   shows every app with a window on the current Space. A secondary
   display's bar shows only apps with a window on that display, and its
   thumbnails list only those windows. Only the current Space counts.
3. **Pin, launch, and close apps.** Pinned apps stay when closed (no pill).
   Right-click gives the jump menu: pin/unpin, new window, close all
   windows, quit. Drag to reorder. An app quits when its last window
   closes, except apps on an exception list (Finder and menu bar apps by
   default; decided by the agent).
4. **Show attention.** The icon flashes orange when an app asks for
   attention and shows the app's unread badge.

5. **Add widgets to the taskbar (added after version one).** Opt-in, on
   the main taskbar's right end, placed and removed by dragging from a
   drawer. First two: a clock with a calendar and events, and a media
   player for Music and Spotify.
6. **Switch windows with a keyboard shortcut (added after version one).**
   A Windows 11-style window switcher replacing standalone AltTab: quick-tap
   a custom shortcut (Option-Tab by default) to jump to the previous window
   without flashing a panel, or hold to cycle live thumbnails of open and
   minimized windows on the current Space across all displays.

## Data
- PinnedApp: bundle id, position.
- QuitException: bundle id (apps not quit on last window).
- Settings: launch at login, bar height.
- Live only, not saved: RunningApp (bundle id, icon, badge, attention),
  AppWindow (id, title, display, Space, minimized, thumbnail).

## Shape
No main window and no Dock icon. One bar panel at the bottom of each
display, plus a Settings window. macOS 26 or later.
Local data. Works offline. No accounts.

The bar reserves its strip: always visible, and windows zoomed or dragged
under it get nudged up so nothing sits behind it.

## System hooks
- Accessibility: read, focus, minimize, close, and move other apps' windows, and intercept the window switcher's global hold-to-show shortcut via a keyboard event tap.
- Screen Recording: live window thumbnails.
- Login item: starts with the Mac.
- Calendar access: events in the clock's calendar (widgets).
- Automation for Music and Spotify: the media widget (widgets).
- Hides the Dock while running, restores it on quit (decided by the agent).

## Reference
Windows 11 taskbar with "Combine taskbar buttons: Always", and multiple
displays set to "Main taskbar and taskbar where window is open".

## Look
Pixel-close to Windows 11: Acrylic by default, Mica, or solid
Windows colors with transparency effects off (added 2026-12-10), Windows sizes and spacing,
indicator pill, Windows hover, pressed, and flash states, thumbnail flyout.
Own parts, not Apple's. Mac app icons as they are.

## Not in version one
- Start button, launcher, and search.
- Tray area and show-desktop corner (the menu bar keeps these).
- Number shortcuts (Win+1 style).
- Auto-hide, left alignment, top or side placement.
- "All Spaces" mode, and never-combine or labelled buttons.
