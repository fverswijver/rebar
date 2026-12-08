#!/bin/zsh
# Builds Rebar and packs it into dist/Rebar-<version>.dmg, with an
# Applications shortcut to drag it onto.
#
# The app is signed with whatever build.sh finds. Without a Developer ID
# certificate and notarization, another Mac blocks the first open: the
# person opens it once, then allows it under System Settings > Privacy &
# Security > Open Anyway.
#
# Usage: tools/make_dmg.sh
set -euo pipefail
here=${0:A:h:h}
name="Rebar"
"$here/build.sh"
app=/Applications/$name.app
[[ -w /Applications ]] || app="$HOME/Applications/$name.app"
version=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$app/Contents/Info.plist")
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
cp -R "$app" "$stage/"
ln -s /Applications "$stage/Applications"
mkdir -p "$here/dist"
dmg="$here/dist/$name-$version.dmg"
rm -f "$dmg"
diskutil image create from --format UDZO --volumeName "$name" "$stage" "$dmg" > /dev/null
echo "made $dmg ($(du -h "$dmg" | cut -f1 | tr -d ' '), $(lipo -archs "$app/Contents/MacOS/$name"))"
