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
