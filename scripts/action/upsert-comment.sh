#!/usr/bin/env bash
# Creates the pull request comment, or updates the one an earlier run created: it is found by the hidden marker its
# body starts with. Prints the comment's URL.
#
#   upsert-comment.sh <pr-number> <body-file>
#
# Needs `gh` (on every GitHub-hosted runner), GH_TOKEN and GITHUB_REPOSITORY.
set -euo pipefail

pr="${1:?pull request number}"
body_file="${2:?file with the comment body}"
repo="${GITHUB_REPOSITORY:?}"
marker='<!-- kurkik-review:comment -->'

payload=$(jq -Rs '{body: .}' < "$body_file")

id=$(gh api --paginate "repos/$repo/issues/$pr/comments" --jq ".[] | select(.body | startswith(\"$marker\")) | .id" | head -n 1)

if [ -n "$id" ]; then
  printf '%s' "$payload" | gh api -X PATCH "repos/$repo/issues/comments/$id" --input - --jq .html_url
else
  printf '%s' "$payload" | gh api -X POST "repos/$repo/issues/$pr/comments" --input - --jq .html_url
fi
