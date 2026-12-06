# Contributing to WinBar

WinBar is a personal project. Bug reports, wishes, and pull requests are
welcome, and I answer when I have time.

## Bugs

Open an [issue](https://github.com/fverswijver/win-bar/issues/new/choose)
with the Bug form. When a window or an app icon is missing, add the output
of `WinBar --windows`.

## Wishlist

Feature wishes live in
[Discussions > Ideas](https://github.com/fverswijver/win-bar/discussions/categories/ideas).
Search first. If the wish is there, upvote it with the arrow instead of
adding a comment that says the same. The list sorted by votes is what I read
when I pick what to build next. `docs/BRIEF.md` says what WinBar is for and
what it leaves out on purpose.

## Security problems

See [SECURITY.md](SECURITY.md). Do not open an issue.

## Pull requests

For anything larger than a small fix, open a wishlist item or an issue
first, so we agree on the change before you build it.

1. Fork the repository and make a branch from `main`.
2. Read `CLAUDE.md`: it has the layout of the code, the design rules, and
   the checks. The rules apply to people as much as to AI assistants.
3. Make the change. One topic per pull request.
4. Run the checks:

   | Command | Must |
   | --- | --- |
   | `./build.sh` | show no errors and no warnings |
   | `swift test --scratch-path ~/Library/Developer/WinBar/test-build` | pass |
   | `tools/selftest.sh` | exit 0 |
   | `tools/grid-lint.sh` | print PASS |
   | `tools/snap.sh` | write snapshots: look at light and dark after every UI change |

5. Open the pull request. Say what the user can now do, and attach the
   snapshots that changed.

CI builds the app on macOS 26 and runs the unit tests, the grid lint, and
the self-test. A pull request needs a green CI and my review before it is
merged. The first pull request from a new contributor waits for me to
start CI.

Real window behavior needs Accessibility and a person, so CI cannot check
it. Say in the pull request what you tried by hand.

## License

WinBar is under the [MIT license](LICENSE). By opening a pull request you
agree that your contribution is under the same license.
