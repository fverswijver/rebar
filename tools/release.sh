#!/bin/zsh
# Starts a release: bumps VERSION, commits it, and tags the commit vX.Y.Z.
# Pushing the tag makes GitHub build the dmg and publish the release
# (.github/workflows/release.yml). Nothing is pushed from here.
#
# Versions follow semver: patch for fixes, minor for new features,
# major for changes that break how people use it.
#
# Usage: tools/release.sh patch|minor|major
#        tools/release.sh 1.2.3
set -euo pipefail
here=${0:A:h:h}
cd "$here"

[[ $# == 1 ]] || { echo "usage: tools/release.sh patch|minor|major|X.Y.Z"; exit 1; }
[[ -z "$(git status --porcelain)" ]] || { echo "commit or stash your changes first"; exit 1; }
[[ "$(git branch --show-current)" == main ]] || { echo "release from main"; exit 1; }

current=$(tr -d ' \n' < VERSION)
[[ "$current" =~ '^[0-9]+\.[0-9]+\.[0-9]+$' ]] || { echo "VERSION is not X.Y.Z: $current"; exit 1; }
parts=(${(s:.:)current})
case $1 in
  patch) next="$parts[1].$parts[2].$((parts[3] + 1))" ;;
  minor) next="$parts[1].$((parts[2] + 1)).0" ;;
  major) next="$((parts[1] + 1)).0.0" ;;
  *)     next=$1 ;;
esac
[[ "$next" =~ '^[0-9]+\.[0-9]+\.[0-9]+$' ]] || { echo "not a version: $next"; exit 1; }
tag="v$next"
git rev-parse -q --verify "refs/tags/$tag" > /dev/null && { echo "$tag already exists"; exit 1; }

previous=$(git describe --tags --abbrev=0 --match 'v*' 2>/dev/null || true)
echo "Rebar $current -> $next"
if [[ -n "$previous" ]]; then
  echo "Changes since $previous:"
  git log --format='  - %s' "$previous..HEAD"
fi

print "$next" > VERSION
git commit -q -m "Version $next" -- VERSION
git tag -a "$tag" -m "Rebar $next"
echo
echo "Tagged $tag. To publish it:"
echo "  git push origin main $tag"
