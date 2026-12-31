#!/usr/bin/env bash
# Scrolls 1,000 made-up tasks in a released version and in this build, taking turns on the same
# machine, because build machines vary too much to compare numbers between runs.
set -euo pipefail
cd "$(dirname "$0")/.."
[[ "${CI:-}" == "true" ]] || { echo "Only runs on CI."; exit 1; }
FROM="${1:-3.1.0}" # 3.1.0 or later: older ones can't measure scrolling alone
TMP="$(mktemp -d)"
curl -fsSL -o "$TMP/Tidal.zip" "https://github.com/shauryasiddham/Todo-list-App/releases/download/v$FROM/Tidal.zip"
ditto -x -k "$TMP/Tidal.zip" "$TMP"
measure() { "$2/Contents/MacOS/Tidal" --snapshots "$TMP/shots" "${@:3}" 2>/dev/null | grep "scroll step" | sed "s/^stress:/stress: $1/"; }
for round in 1 2; do
  measure "[$round] $FROM" "$TMP/Tidal.app" --scroll-only
  measure "[$round] this build" build/Tidal.app --scroll-only
done
