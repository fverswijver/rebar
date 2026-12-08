#!/bin/zsh
# Builds Rebar and installs it to /Applications/Rebar.app (~/Applications
# when this account cannot write to /Applications).
# Build products live in ~/Library/Developer/Rebar, outside the repo
# (and outside Dropbox or iCloud, which would try to sync them).
#
# Usage: ./build.sh            release build, install
#        ./build.sh --debug    debug build, install
#        ./build.sh --open     install, then quit the running copy and open the new one
set -euo pipefail
here=${0:A:h}
name="Rebar"
scratch="$HOME/Library/Developer/$name/build"
config=release
[[ " $* " == *" --debug "* ]] && config=debug

# Sign with a Developer ID or Apple Development certificate when you have
# one (Xcode > Settings > Accounts). Otherwise sign ad hoc, which is fine
# for your own Mac.
identity="${SIGN_IDENTITY:-}"
if [[ -z "$identity" ]]; then
  identities=$(security find-identity -v -p codesigning 2>/dev/null || true)
  for kind in "Apple Development" "Developer ID Application"; do
    identity=$(print -r -- "$identities" | grep -m1 -o "\"$kind: [^\"]*\"" | tr -d '"' || true)
    [[ -n "$identity" ]] && break
  done
fi
[[ -n "$identity" ]] || identity=-

build_log=$(mktemp)
build_ok=1
swift build -c "$config" --package-path "$here" --scratch-path "$scratch" > "$build_log" 2>&1 || build_ok=0
grep -E "error|warning|Build complete" "$build_log" | grep -v "^\[" || true
rm -f "$build_log"
[[ "$build_ok" == 1 ]] || { echo "build failed"; exit 1; }
bin="$scratch/$config/$name"
[[ -x "$bin" ]] || { echo "build failed"; exit 1; }
# swift build can report success while an edited file failed to compile. Catch that.
stale=$(find "$here/Sources" -name '*.swift' -newer "$bin" | head -1)
if [[ -n "$stale" ]]; then
  echo "build failed: binary is older than $stale"
  swift build -c $config --package-path "$here" --scratch-path "$scratch" 2>&1 | grep -E "error" | head -20
  exit 1
fi

# One copy, where the dmg puts it: /Applications, or ~/Applications for an
# account that cannot write there. A copy in the other folder goes, so the
# Mac never has two Rebars.
folder=/Applications
[[ -w "$folder" ]] || folder="$HOME/Applications"
app="$folder/$name.app"
lsregister=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
for other in /Applications "$HOME/Applications"; do
  if [[ "$other" != "$folder" && -d "$other/$name.app" && -w "$other" ]]; then
    "$lsregister" -u "$other/$name.app" 2>/dev/null || true
    rm -rf "$other/$name.app"
    echo "removed the older copy in $other"
  fi
done
mkdir -p "$folder"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin" "$app/Contents/MacOS/$name"
# The version people see comes from VERSION (tools/release.sh bumps it).
# The build number is the commit count, so it only goes up along main.
version=$(tr -d ' \n' < "$here/VERSION")
build=$(git -C "$here" rev-list --count HEAD 2>/dev/null || date +%Y%m%d%H%M)
sed -e "s/__VERSION__/$version/" -e "s/__BUILD__/$build/" "$here/Info.plist.in" > "$app/Contents/Info.plist"
# The icon: Icon/AppIcon.icon -> Resources/Assets.car + AppIcon.icns, rebuilt when it changed.
if [[ -d "$here/Icon/AppIcon.icon" ]]; then
  car="$here/Resources/Assets.car"
  if [[ ! -f "$car" || -n "$(find "$here/Icon/AppIcon.icon" -newer "$car" | head -1)" ]]; then
    "$here/tools/make_icon.sh"
  fi
  cp -X "$car" "$here/Resources/AppIcon.icns" "$app/Contents/Resources/"
fi
xattr -cr "$app"
codesign --force --sign "$identity" "$app" 2>&1 | grep -v "replacing existing signature" || true
"$lsregister" -f "$app" 2>/dev/null || true
echo "installed $app (signed: ${identity})"

if [[ " $* " == *" --open "* ]]; then
  # Quit every running copy, wherever it was opened from, the normal way, so
  # each puts the Dock back. By bundle id: a name finds only one copy.
  bundle_id=$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$app/Contents/Info.plist")
  running() {
    osascript -l JavaScript -e "ObjC.import('AppKit'); \$.NSRunningApplication.runningApplicationsWithBundleIdentifier('$bundle_id').count" 2>/dev/null || echo 0
  }
  osascript -l JavaScript -e "ObjC.import('AppKit'); var apps = \$.NSRunningApplication.runningApplicationsWithBundleIdentifier('$bundle_id'); for (var i = 0; i < apps.count; i++) apps.objectAtIndex(i).terminate" > /dev/null 2>&1 || true
  for _ in {1..30}; do [[ "$(running)" == 0 ]] && break; sleep 0.2; done
  open "$app"
fi
