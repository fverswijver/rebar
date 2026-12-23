#!/bin/zsh
# Builds Rebar and packs it into dist/Rebar-<version>.dmg, with an
# Applications shortcut to drag it onto.
#
# The app is signed with whatever build.sh finds. Without a Developer ID
# certificate and notarization, another Mac blocks the first open: the
# person opens it once, then allows it under System Settings > Privacy &
# Security > Open Anyway.
#
# An Apple Development certificate has your email address in its name, and
# everyone who gets the dmg can read it. So this refuses such an app. Set
# SIGN_IDENTITY to another certificate, or to - to sign ad hoc.
#
# Usage: tools/make_dmg.sh
set -euo pipefail
here=${0:A:h:h}
name="Rebar"
"$here/build.sh"
app=/Applications/$name.app
[[ -w /Applications ]] || app="$HOME/Applications/$name.app"
signature=$(codesign -dvv "$app" 2>&1)
if print -r -- "$signature" | grep -q '^Authority=.*@'; then
  echo "not packed: the signature of $app has an email address in it. Set SIGN_IDENTITY to another certificate, or to - to sign ad hoc." >&2
  exit 1
fi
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
