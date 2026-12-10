#!/bin/bash
# Installs the latest Rebar release and opens it:
#
#   curl -fsSL https://raw.githubusercontent.com/fverswijver/rebar/main/install.sh | bash
#
# Rebar is not notarized. A dmg downloaded in a browser is quarantined, and
# macOS then blocks the first open until you choose Open Anyway. curl does
# not quarantine what it downloads, so Rebar opens straight away; the script
# also clears the flag in case something else set it.
#
# Run it again to update. It quits a running Rebar, replaces it, and opens
# the new one. Options (after `bash -s --` when piped):
#   --no-open   install only; leave a running Rebar alone
# REBAR_INSTALL_DIR installs somewhere other than /Applications.
#
# While the repository is private, the release is fetched with the GitHub
# CLI (gh) and your own login instead.
set -euo pipefail

repo="fverswijver/rebar"
name="Rebar"
bundle_id="com.verswfi.rebar"

open_after=1
for arg in "$@"; do
  case $arg in
    --no-open) open_after=0 ;;
    *) echo "unknown option: $arg" >&2; exit 2 ;;
  esac
done

say() { printf '%s\n' "$*"; }
fail() { printf 'install: %s\n' "$*" >&2; exit 1; }

[[ "$(uname -s)" == Darwin ]] || fail "Rebar runs on macOS only."
major=$(sw_vers -productVersion | cut -d. -f1)
(( major >= 26 )) || fail "Rebar needs macOS 26 or later (this Mac has $(sw_vers -productVersion))."

dir=${REBAR_INSTALL_DIR:-/Applications}
if [[ -z "${REBAR_INSTALL_DIR:-}" && ! -w /Applications ]]; then
  dir="$HOME/Applications"
fi
mkdir -p "$dir"
dest="$dir/$name.app"

work=$(mktemp -d)
mount="$work/mount"
cleanup() {
  [[ -d "$mount" ]] && hdiutil detach -quiet "$mount" 2>/dev/null || true
  rm -rf "$work"
}
trap cleanup EXIT

# Find and download the newest release's dmg.
dmg=""
api="https://api.github.com/repos/$repo/releases/latest"
if release=$(curl -fsSL -H "Accept: application/vnd.github+json" "$api" 2>/dev/null); then
  url=$(printf '%s' "$release" | grep -o '"browser_download_url": *"[^"]*\.dmg"' | head -1 | sed 's/.*"\(https[^"]*\)"/\1/' || true)
  [[ -n "$url" ]] || fail "the latest release has no dmg yet. Try again in a few minutes."
  say "Downloading ${url##*/}…"
  dmg="$work/${url##*/}"
  curl -fL --progress-bar -o "$dmg" "$url" || fail "the download failed."
elif command -v gh > /dev/null && gh auth status > /dev/null 2>&1; then
  say "Downloading the latest release with gh…"
  gh release download --repo "$repo" --pattern '*.dmg' --dir "$work" \
    || fail "gh could not download the release. Does your GitHub account have access to $repo?"
  dmg=$(ls "$work"/*.dmg 2>/dev/null | head -1)
  [[ -n "$dmg" ]] || fail "the latest release has no dmg yet. Try again in a few minutes."
else
  fail "could not reach $repo. If the repository is private, install the GitHub CLI (gh), run 'gh auth login', and try again."
fi

# Open the dmg and check what is inside before touching the installed copy.
mkdir -p "$mount"
hdiutil attach -quiet -nobrowse -readonly -mountpoint "$mount" "$dmg" || fail "could not open the dmg."
new="$mount/$name.app"
[[ -d "$new" ]] || fail "the dmg has no $name.app."
archs=$(lipo -archs "$new/Contents/MacOS/$name" 2>/dev/null || true)
[[ " $archs " == *" $(uname -m) "* ]] || fail "this release is built for $archs and this Mac is $(uname -m)."
version=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$new/Contents/Info.plist")

# Quit a running Rebar so its files can be replaced.
if (( open_after )) && pgrep -x "$name" > /dev/null; then
  say "Quitting the running $name…"
  osascript -e "tell application id \"$bundle_id\" to quit" > /dev/null 2>&1 || true
  for _ in 1 2 3 4 5 6 7 8 9 10; do pgrep -x "$name" > /dev/null || break; sleep 0.5; done
  pkill -x "$name" 2>/dev/null || true
fi

say "Installing $name $version in $dir…"
rm -rf "$dest"
ditto "$new" "$dest" || fail "could not copy $name to $dir."
xattr -dr com.apple.quarantine "$dest" 2>/dev/null || true
codesign --verify --deep "$dest" 2>/dev/null || fail "the installed copy's signature does not check out. Delete $dest and try again."

if (( open_after )); then
  open "$dest"
  say "$name $version is open. Allow Accessibility and Screen Recording when it asks."
else
  say "$name $version is installed in $dir."
fi
if codesign -dv "$dest" 2>&1 | grep -q 'Signature=adhoc'; then
  say "This build is signed ad hoc: after each update, allow $name in Accessibility again."
fi
