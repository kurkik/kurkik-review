#!/usr/bin/env bash
# Runs kurkikr for the GitHub Action: picks and fetches the base, writes the reports, the PR comment body, the job
# summary and the step outputs. Called from action.yml; every input arrives in the environment.
#
#   KURKIKR         the binary
#   INPUT_PATH      project to scan, relative to the workspace
#   INPUT_EXCLUDE   one exclude per line
#   INPUT_BASE_REF  what to compare against; default PR_BASE_SHA
#   PR_BASE_SHA     the pull request's base commit (empty outside a pull request)
#   PR_HEAD_SHA     the pull request's head commit, for links (default GITHUB_SHA)
#   REPORT_DIR      where the reports go
#   INPUT_LICENSE_KEY, INPUT_LICENSE_LEASE  the license, when given as inputs (else the environment's is used)
set -euo pipefail

# Inputs win over the environment; empty inputs leave a job-level KURKIK_*_LICENSE_* alone.
if [ -n "${INPUT_LICENSE_KEY:-}" ]; then
  echo "::add-mask::$INPUT_LICENSE_KEY"
  export KURKIK_REVIEW_LICENSE_KEY="$INPUT_LICENSE_KEY"
fi
if [ -n "${INPUT_LICENSE_LEASE:-}" ]; then
  export KURKIK_REVIEW_LICENSE_LEASE="$INPUT_LICENSE_LEASE"
fi

work="${INPUT_PATH:-.}"
out="${REPORT_DIR:?}"
mkdir -p "$out"
rm -f "$out"/diff.json "$out"/diff.md "$out"/comment.md

if [ ! -x "$KURKIKR" ] && ! command -v "$KURKIKR" >/dev/null 2>&1; then
  echo "::error title=Kurkik Review::kurkikr not found at $KURKIKR"
  exit 1
fi
"$KURKIKR" --version

# Without a license kurkikr refuses with exit code 77; say so once, plainly, before any work.
if ! "$KURKIKR" license status >/dev/null; then
  echo "::error title=Kurkik Review::No valid license. Set the license-key input from a secret (KURKIK-REVIEW-… or KURKIK-ALL-…); see docs/github-action.md, 'License'."
  exit 77
fi

args=(-p "$work" -o "$out" --no-color)
while IFS= read -r line; do
  line="${line#"${line%%[![:space:]]*}"}"
  line="${line%"${line##*[![:space:]]}"}"
  [ -n "$line" ] && args+=(-x "$line")
done <<< "${INPUT_EXCLUDE:-}"

# Links: the files at the head commit, under the scanned directory.
server="${GITHUB_SERVER_URL:-https://github.com}"
prefix=$(git -C "$work" rev-parse --show-prefix 2>/dev/null || true)
head_sha="${PR_HEAD_SHA:-${GITHUB_SHA:-}}"
if [ -n "${GITHUB_REPOSITORY:-}" ] && [ -n "$head_sha" ]; then
  args+=(--link-base "$server/$GITHUB_REPOSITORY/blob/$head_sha/$prefix")
fi

base="${INPUT_BASE_REF:-${PR_BASE_SHA:-}}"
base_args=()
if [ -z "$base" ]; then
  echo "::notice title=Kurkik Review::No base to compare with (not a pull request and no base-ref): only the inspections are reported."
else
  # A shallow checkout (actions/checkout's default) does not have the base commit: fetch just that one.
  if ! git -C "$work" rev-parse --verify --quiet "$base^{commit}" >/dev/null; then
    echo "Fetching the base $base"
    if git -C "$work" fetch --no-tags --depth=1 origin "$base"; then
      # A branch or tag name fetched this way is only in FETCH_HEAD.
      git -C "$work" rev-parse --verify --quiet "$base^{commit}" >/dev/null || base=$(git -C "$work" rev-parse FETCH_HEAD)
    else
      echo "::warning title=Kurkik Review::Could not fetch the base $base; the API diff is skipped."
    fi
  fi
  base_args=(--base "$base")
  base_sha=$(git -C "$work" rev-parse --verify --quiet "$base^{commit}" || true)
  if [ -n "${GITHUB_REPOSITORY:-}" ] && [ -n "$base_sha" ]; then
    base_args+=(--base-link-base "$server/$GITHUB_REPOSITORY/blob/$base_sha/$prefix")
  fi
fi

"$KURKIKR" diff "${args[@]}" ${base_args[@]+"${base_args[@]}"} --allow-missing-base --comment "$out/comment.md"

json="$out/diff.json"
{
  echo "report-dir=$out"
  echo "api-added=$(jq '.summary.added' "$json")"
  echo "api-removed=$(jq '.summary.removed' "$json")"
  echo "api-changed=$(jq '.summary.changed' "$json")"
  echo "api-moved=$(jq '.summary.moved' "$json")"
  echo "api-changes=$(jq '.summary | .added + .removed + .changed + .moved' "$json")"
  echo "findings=$(jq '.head.findings' "$json")"
  echo "new-findings=$(jq '.summary.findings_new' "$json")"
  echo "new-errors=$(jq '[.findings.new[] | select(.severity == "ERROR")] | length' "$json")"
  echo "base-error=$(jq -j '(.base_error // "") | gsub("\n"; " ")' "$json")"
} >> "${GITHUB_OUTPUT:-/dev/null}"

if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
  cat "$out/comment.md" >> "$GITHUB_STEP_SUMMARY"
fi
