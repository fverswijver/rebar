# Rebar: a Windows 11 taskbar for the Mac

![Rebar with Start open above the taskbar: light appearance at the left, dark at the right](docs/readme-header.png)

A Windows 11 taskbar for the Mac. One icon per app at the bottom of every
display, with thumbnails, a window switcher, a Start button, and widgets. It
replaces the Dock, which stays hidden while Rebar runs. The menu bar, Spotlight,
and Control Center stay as they are: Rebar brings the best of Windows to the
Mac and leaves the rest of the Mac alone.

**[Try the demo](https://fverswijver.github.io/rebar/)**: a working copy of the
taskbar in your browser.

Rebar is a personal project, shared as it is. It needs macOS 26 or later on
a Mac with Apple silicon. [Install](#install) the latest release with one
command, or [build it](#run-it-on-your-mac) from this repository.

## Features

**Taskbar**

- One icon per app, centered, with the Windows 11 indicator under running
  apps (wide for the active app).
- Click an icon to focus its window. Click the active app to minimize it.
  Click again to restore it.
- Pin apps so they stay when closed. Drag icons to reorder them.
- Right-click an icon for its jump menu: pin or unpin, new window, close all
  windows, quit.
- Middle-click or Shift-click opens a new window. Command-click cycles an
  app's windows.
- An icon flashes when its app asks for attention, and shows the app's
  unread badge.
- Windows that would sit behind the taskbar are moved up.
- An app quits when its last window closes, except apps on the Keep running
  list. You can turn this off.

**Thumbnails**

- Hover an icon to see live thumbnails of its windows, with title and close
  button.
- Hover a thumbnail to peek at the window at full size. Click it to switch.
- An app with several windows opens a picker that stays until you choose.

**Window switcher**

- Quick-tap Option-Tab (or your own shortcut) to switch straight to the
  previous window without flashing a panel.
- Hold the shortcut's modifier to see a centered Windows 11 grid of live
  thumbnails across all open and minimized windows on the current Space, with
  browser profile marks and minimized indicators.
- Press the key, Shift, or arrow keys to move, let go to switch, click a card,
  or press Escape to cancel.
- Record any custom shortcut (including Command-Tab to replace macOS's
  switcher), choose which display shows it, or turn it off in Taskbar
  settings > Switcher.

**Displays and Spaces**

- A taskbar on every display. The main taskbar shows every app on the
  current Space. A secondary taskbar shows only the apps with a window on
  that display.

**Start**

- A Start button that opens Start: Pinned apps, Recommended (recently added
  apps and the files you opened last), and All (every app, by Category, as a
  Grid, or as a List).
- An account button to lock or sign out, and a power button to sleep,
  restart, or shut down.
- No search box: use your own launcher to open apps by name.

**Widgets**

- Drag widgets from a drawer onto the right end of the main taskbar.
- Clock: time and date, with a calendar that shows a day's events.
- Media: what Music or Spotify is playing, with play, pause, next, and
  previous.

**Taskbar settings**

- Size of the taskbar and its icons, light or dark appearance, transparency
  effects (Acrylic, Mica, or solid), browser profiles, window switcher
  shortcut and display, open at login, hide the Dock, and Start options.
  Right-click the taskbar and choose "Taskbar settings".

## Install

Run this in Terminal:

```bash
curl -fsSL https://raw.githubusercontent.com/fverswijver/rebar/main/install.sh | bash
```

It downloads the latest release, installs `/Applications/Rebar.app`, and
opens it. Then allow Accessibility and Screen Recording when Rebar asks
(see [the permissions](#5-allow-the-permissions)). Run the same command to
update: it quits Rebar, replaces it, and opens the new version.

Rebar is not notarized. A dmg downloaded from the Releases page in a
browser is blocked on first open until you choose Open Anyway under System
Settings > Privacy & Security. The script downloads with `curl`, which
does not mark the file, so Rebar opens straight away. Read
[`install.sh`](install.sh) before you run it.

## Run it on your Mac

To build Rebar from source you need a Mac with macOS 26 or later, Xcode 26
or later, and an Apple Account. A free account is enough.

### With an AI assistant

Paste this prompt into an AI coding assistant that can run commands on your
Mac, such as Claude Code. It also works in a plain chat, where you run the
commands yourself and paste the output back.

```text
Guide me step by step through building and running Rebar on my Mac from
https://github.com/fverswijver/rebar. Rebar is a Windows 11 style taskbar
for macOS, built with `./build.sh` from a Swift package. There is no Xcode
project.

How to guide me:
- One step at a time. Tell me what the step is for, do it or tell me exactly
  what to click or run, then check that it worked before the next step.
- Check before you ask: run the command that shows whether a step is already
  done, and skip the steps that are.
- You cannot click in Xcode or System Settings for me, and you must not type
  my passwords. For those steps, tell me what to do and wait until I say it
  is done, then verify.
- If a step fails, show me the error, explain it in one sentence, and fix
  that before going on.

The steps:
1. Check macOS is 26 or later (`sw_vers -productVersion`).
2. Check Xcode 26 or later is installed and selected (`xcodebuild -version`,
   `xcode-select -p`). If it is missing, I install it from the App Store and
   open it once. If the command line tools are selected instead of Xcode, I
   run `sudo xcode-select -s /Applications/Xcode.app`.
3. Check for a signing certificate:
   `security find-identity -v -p codesigning | grep "Apple Development"`.
   If there is none, walk me through Xcode > Settings > Accounts: add my
   Apple Account, then Manage Certificates > + > Apple Development. A free
   account works. Explain why this matters: macOS ties the permissions I
   grant to the app's signature. Without a certificate the build is signed
   ad hoc and I must grant every permission again after each build.
4. Clone the repository and go into its folder.
5. Run `./build.sh --open`. It builds a release, installs
   `/Applications/Rebar.app`, and opens it. Check that the last line says
   "signed: Apple Development: ..." and that the build shows no errors.
6. Rebar opens its Permissions window. Guide me to allow Rebar under
   System Settings > Privacy & Security > Accessibility (required), then
   Screen Recording (for thumbnails). macOS may ask to reopen Rebar.
7. Verify: run `/Applications/Rebar.app/Contents/MacOS/Rebar --windows`.
   It must list my open windows. If every app shows "windows 0", the
   Accessibility permission is not active yet.
8. Tell me what to expect: the Dock hides while Rebar runs, right-click the
   taskbar for "Taskbar settings", "Permissions…", and "Quit Rebar", and
   macOS will ask once more the first time I use the calendar, the Media
   widget, or Recommended in Start.

Finish with a short summary of what is installed and how to update it later
(`git pull`, then `./build.sh --open`).
```

### By hand

<details>
<summary>Step by step: Xcode, certificate, build, permissions</summary>

#### 1. Install Xcode

1. Install Xcode 26 or later from the App Store.
2. Open it once and let it install its components.
3. Make sure Xcode is selected, not only the command line tools:

   ```bash
   xcode-select -p
   ```

   It should print `/Applications/Xcode.app/Contents/Developer`. If not:

   ```bash
   sudo xcode-select -s /Applications/Xcode.app
   ```

#### 2. Create a signing certificate

macOS ties the permissions you grant to the app's signature. With a
certificate the signature stays the same across builds, so you grant each
permission once. Without one, `build.sh` signs ad hoc and you must grant
every permission again after each build.

1. In Xcode, open Settings > Accounts.
2. Click + and sign in with your Apple Account. A free account is enough.
3. Select the account, click Manage Certificates, click +, and choose
   Apple Development.
4. Check that the certificate is there:

   ```bash
   security find-identity -v -p codesigning | grep "Apple Development"
   ```

`build.sh` uses the first Apple Development certificate it finds. To use
another one, set `SIGN_IDENTITY` to its name.

#### 3. Get the code

```bash
git clone https://github.com/fverswijver/rebar.git
```

```bash
cd rebar
```

#### 4. Build and open

```bash
./build.sh --open
```

This builds a release, installs `/Applications/Rebar.app`, and opens it.
The last line shows how it was signed, for example
`signed: Apple Development: you@example.com (ABCDE12345)`. If it says
`signed: -`, go back to step 2.

Build products go to `~/Library/Developer/Rebar`, outside the repository.

#### 5. Allow the permissions

Rebar opens its Permissions window on first run.

| Permission | Needed for | When macOS asks |
| --- | --- | --- |
| Accessibility | Seeing and switching windows, and the window switcher shortcut. Required. | First run |
| Screen Recording | Live thumbnails and Peek. Without it, thumbnails show the app's icon. | First run |
| Calendar | Events in the Clock widget's calendar | First time you open the calendar |
| Automation (Music, Spotify) | The Media widget | When the Media widget first asks the player what is playing |
| Desktop, Documents, Downloads | Recent files under Recommended in Start | When you click "Allow…" in Start |

1. Click "Open System Settings" next to Accessibility and turn on Rebar.
2. Do the same for Screen Recording. macOS may ask to reopen Rebar.

Check that Rebar sees your windows:

```bash
/Applications/Rebar.app/Contents/MacOS/Rebar --windows
```

#### 6. Use it

- The Dock hides while Rebar runs and comes back when it quits.
- Right-click the taskbar for "Widgets…", "Taskbar settings",
  "Permissions…", and "Quit Rebar".
- To start Rebar with your Mac, turn on "Open at login" in Taskbar
  settings.

#### Update

```bash
git pull
```

```bash
./build.sh --open
```

#### When something is wrong

- **The taskbar shows no apps.** Accessibility is not active. Open
  "Permissions…" from the taskbar's right-click menu. If Rebar is already
  on in System Settings, remove it from the list with the minus button and
  add it again: the entry belongs to an older signature.
- **Permissions are gone after every build.** The build is signed ad hoc.
  Create a certificate (step 2).
- **A window is missing from the taskbar.** Run `Rebar --windows` (the
  command above) to see what macOS reports for it.

</details>

## Development

`AGENTS.md` describes the layout of the code, the design rules, and the
checks. The short version:

| Command | What it does |
| --- | --- |
| `./build.sh --open` | Build, install, and restart the app |
| `swift test --scratch-path ~/Library/Developer/Rebar/test-build` | Unit tests |
| `tools/selftest.sh` | The app's own checks, on a temporary database |
| `tools/snap.sh` | Light and dark snapshots of every state, in `/tmp/Rebar-shots` |
| `Rebar --perf` | Timings of Start, menus, the window switcher, and live thumbnails (`--perf [start\|menu\|switcher\|windows]`) |

The brief is in `docs/BRIEF.md` and the user stories are in
`docs/STORIES.md`.

### Releases

The version is in `VERSION` and follows [semver](https://semver.org):
patch for fixes, minor for new features, major for changes that break how
people use Rebar. To release:

```bash
tools/release.sh patch
```

```bash
git push origin main v0.1.1
```

The script bumps `VERSION`, commits it, and tags the commit. Pushing the
tag runs `.github/workflows/release.yml`: it runs the checks, packs
`Rebar-<version>.dmg`, and publishes a GitHub release. Its notes come from
`docs/releases/<version>.md`; without that file they are the commit messages
since the last tag. `tools/make_dmg.sh` packs the
same dmg on your own Mac.

An Apple Development certificate has your email address in its name, and
everyone who downloads the app can read it. `tools/make_dmg.sh` refuses to
pack an app signed with one: set `SIGN_IDENTITY` to another certificate, or
to `-` to sign ad hoc.

Without a signing certificate in the repository secrets the release is
signed ad hoc, and people must allow Rebar in Accessibility again after each
update. The top of `release.yml` says which secrets to add.

## Bugs, wishes, and contributions

- Found a bug? Open an [issue](https://github.com/fverswijver/rebar/issues/new/choose).
- Missing a feature? Add it to the
  [wishlist](https://github.com/fverswijver/rebar/discussions/categories/ideas),
  or upvote it when it is already there.
- Want to change the code? Read [CONTRIBUTING.md](CONTRIBUTING.md).

## License

MIT. See [LICENSE](LICENSE). The AI assistant skills in `.agents/skills/`
come from another project: see [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

Rebar is not made or endorsed by Microsoft. Windows is a trademark of the
Microsoft group of companies.
