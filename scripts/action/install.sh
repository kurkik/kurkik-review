#!/usr/bin/env bash
# Installs the released kurkikr for the GitHub Action, with the repository's install.sh, which checks the checksum and
# the PGP signature. Called from action.yml.
#
#   INPUT_VERSION  the version; default: the one in VERSION beside action.yml, which the release writes; "latest": the
#                  newest stable release, else the newest pre-release
set -euo pipefail

root=$(cd "$(dirname "$0")/../.." && pwd)
installer="$root/install.sh"
[ -f "$installer" ] || installer="$root/distribution/install.sh" # the source repository keeps it there

if [ "${RUNNER_OS:-}" = Windows ]; then
  echo "::error title=Kurkik Review::The action runs on Linux and macOS. On Windows, pass kurkikr-path."
  exit 1
fi

version="${INPUT_VERSION:-}"
[ -n "$version" ] || version=$(cat "$root/VERSION" 2>/dev/null || true)

export KURKIKR_HOME="${RUNNER_TEMP:?}/kurkikr"
sh "$installer" --no-path-update ${version:+"--version=$version"}
echo "bin=$KURKIKR_HOME/bin/kurkikr" >>"$GITHUB_OUTPUT"
