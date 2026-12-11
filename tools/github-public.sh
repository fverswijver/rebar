#!/bin/zsh
# Turns on what GitHub only offers a public repository on a free account:
# the rules that protect main, secret scanning, private security reports, and the launch page.
# Run it once, right after you make the repository public. Running it again is safe.
#
# Usage: tools/github-public.sh
#
# The rules are in .github/rulesets/:
#   main-history.json  nobody can force push to main or delete it, the owner included
#   main-review.json   a change to main needs a pull request, resolved review threads,
#                      and a green CI "build". No approving review is required because
#                      only the owner has write access to merge (and GitHub does not
#                      allow self-approval). The repository admin can still push directly
#                      for releases (tools/release.sh).
# Actions never runs for an outside contributor's pull request until you approve it,
# and its token can read but not write or approve pull requests.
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

gh api -X PUT "repos/$repo/actions/permissions/fork-pr-contributor-approval" \
  -f approval_policy=all_external_contributors > /dev/null
gh api -X PUT "repos/$repo/actions/permissions/workflow" \
  -f default_workflow_permissions=read -F can_approve_pull_request_reviews=false > /dev/null
echo "Actions: waits for your approval on outside pull requests; read-only token"

# Only you should have write access to merge pull requests.
others=$(gh api "repos/$repo/collaborators" --jq "[.[] | select(.login != \"${repo%%/*}\") | .login] | join(\", \")")
[[ -z "$others" ]] || echo "warning: $others also has collaborator access. Remove them under Settings > Collaborators."

gh api -X PATCH "repos/$repo" --input - > /dev/null <<'JSON'
{ "security_and_analysis": {
    "secret_scanning": { "status": "enabled" },
    "secret_scanning_push_protection": { "status": "enabled" },
    "secret_scanning_non_provider_patterns": { "status": "enabled" },
    "secret_scanning_validity_checks": { "status": "enabled" } } }
JSON
echo "secret scanning, push protection, non-provider patterns, and validity checks: on"

gh api -X PUT "repos/$repo/private-vulnerability-reporting" > /dev/null
echo "private security reports: on"

gh api -X PUT "repos/$repo/vulnerability-alerts" > /dev/null
gh api -X PUT "repos/$repo/automated-security-fixes" > /dev/null
echo "Dependabot alerts and security updates: on"

# The launch page: GitHub Pages, built by .github/workflows/pages.yml from site/.
gh api "repos/$repo/pages" > /dev/null 2>&1 || gh api -X POST "repos/$repo/pages" -f build_type=workflow > /dev/null
page_url=$(gh api "repos/$repo/pages" --jq .html_url)
gh api -X PATCH "repos/$repo" -f homepage="$page_url" > /dev/null
gh workflow run pages.yml --repo "$repo" > /dev/null
echo "launch page: publishing, see $page_url"

echo "done. Check https://github.com/$repo/settings/rules"
