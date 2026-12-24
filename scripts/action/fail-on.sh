#!/usr/bin/env bash
# Fails the job when the `fail-on` input asks for it. Runs last, after the comment and the artifact.
set -euo pipefail
case "${FAIL_ON:-none}" in
  none) ;;
  api-changes)
    if [ "${API_CHANGES:-0}" -gt 0 ]; then
      echo "::error title=Kurkik Review::$API_CHANGES messaging API change(s); see the pull request comment or the job summary."
      exit 1
    fi ;;
  new-errors)
    if [ "${NEW_ERRORS:-0}" -gt 0 ]; then
      echo "::error title=Kurkik Review::$NEW_ERRORS new ERROR finding(s); see the pull request comment or the job summary."
      exit 1
    fi ;;
  *)
    echo "::error title=Kurkik Review::fail-on must be none, new-errors or api-changes, not '$FAIL_ON'"
    exit 1 ;;
esac
