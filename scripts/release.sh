#!/usr/bin/env bash
# Publishes a new version: ./scripts/release.sh 1.1.0
# Tags the current commit and pushes the tag; GitHub Actions builds Tidal.app and
# creates the release, and installed copies of Tidal offer the update within a day.
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="${1:-}"
if [[ ! "$VERSION" =~ ^[0-9]+(\.[0-9]+){0,2}$ ]]; then
  echo "Usage: ./scripts/release.sh 1.2.0" >&2
  exit 1
fi
if [[ -n "$(git status --porcelain)" ]]; then
  echo "Commit or stash your changes first." >&2
  exit 1
fi

git push
git tag -a "v$VERSION" -m "Tidal $VERSION"
git push origin "v$VERSION"
echo "✓ Tagged v$VERSION. Watch the build under the repo's Actions tab."
