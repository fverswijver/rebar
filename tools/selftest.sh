#!/bin/zsh
# Runs the in-app self-test against a fresh store in /tmp. Exit code 0 when every check passed.
set -u
rm -rf ~/Library/Saved\ Application\ State/com.verswfi.rebar.savedState
# Test runs keep their settings in their own defaults domain. Start it empty.
defaults delete com.verswfi.rebar.test >/dev/null 2>&1
store=/tmp/Rebar-self.store
rm -f $store $store-shm $store-wal
# Where build.sh installs it.
app=/Applications/Rebar.app/Contents/MacOS/Rebar
[[ -w /Applications ]] || app=~/Applications/Rebar.app/Contents/MacOS/Rebar
APP_STORE=$store $app --selftest || exit 1
# The same store again: what the first run pinned must have survived the restart.
APP_STORE=$store $app --selftest --after-restart
