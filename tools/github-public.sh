#!/bin/zsh
# Turns on what GitHub only offers a public repository on a free account:
# the rules that protect main, secret scanning, private security reports, and the launch page.
# Run it once, right after you make the repository public. Running it again is safe.
#
# Usage: tools/github-public.sh
#
# The rules are in .github/rulesets/:
#   main-history.json  nobody can force push to main or delete it, the owner included
#   main-review.json   a change to main needs a pull request, one approval, and a green
#                      CI "build". The repository admin (you) can still push directly.
set -euo pipefail
here=${0:A:h}
repo=$(gh repo view --json nameWithOwner --jq .nameWithOwner)
visibility=$(gh repo view --json visibility --jq .visibility)
if [[ "$visibility" != PUBLIC ]]; then
  echo "$repo is $visibility. Make it public first:"
  echo "  gh repo edit $repo --visibility public --accept-visibility-change-consequences"
  exit 1
fi

for file in "$here"/../.github/rulesets/*.json; do
  name=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["name"])' "$file")
  id=$(gh api "repos/$repo/rulesets" --jq ".[] | select(.name == \"$name\") | .id")
  if [[ -n "$id" ]]; then
    gh api -X PUT "repos/$repo/rulesets/$id" --input "$file" > /dev/null
    echo "updated rule: $name"
  else
    gh api -X POST "repos/$repo/rulesets" --input "$file" > /dev/null
    echo "added rule: $name"
  fi
done

gh api -X PATCH "repos/$repo" --input - > /dev/null <<'JSON'
{ "security_and_analysis": {
    "secret_scanning": { "status": "enabled" },
    "secret_scanning_push_protection": { "status": "enabled" } } }
JSON
echo "secret scanning and push protection: on"

gh api -X PUT "repos/$repo/private-vulnerability-reporting" > /dev/null
echo "private security reports: on"

gh api -X PUT "repos/$repo/vulnerability-alerts" > /dev/null
echo "Dependabot alerts: on"

# The launch page: GitHub Pages, built by .github/workflows/pages.yml from site/.
gh api "repos/$repo/pages" > /dev/null 2>&1 || gh api -X POST "repos/$repo/pages" -f build_type=workflow > /dev/null
gh workflow run pages.yml --repo "$repo" > /dev/null
echo "launch page: publishing, see $(gh api "repos/$repo/pages" --jq .html_url)"

echo "done. Check https://github.com/$repo/settings/rules"
