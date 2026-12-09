#!/usr/bin/env bash
# Cuts a release: bumps VERSION, commits, tags vX.Y.Z and pushes. The Release workflow on GitHub then
# builds the DMG and publishes it as a GitHub Release.
#   Usage: scripts/release.sh 1.2.0
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

NEW="${1:-}"
[[ "$NEW" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "usage: scripts/release.sh X.Y.Z" >&2; exit 1; }
[[ "$(git branch --show-current)" == "main" ]] || { echo "error: releases are cut from main" >&2; exit 1; }
[[ -z "$(git status --porcelain)" ]] || { echo "error: working tree is not clean" >&2; exit 1; }
git fetch --quiet origin
[[ "$(git rev-parse HEAD)" == "$(git rev-parse origin/main)" ]] || { echo "error: main is not in sync with origin/main" >&2; exit 1; }
git rev-parse "v$NEW" >/dev/null 2>&1 && { echo "error: tag v$NEW already exists" >&2; exit 1; }

swift test
if [[ "$(tr -d '[:space:]' < VERSION)" != "$NEW" ]]; then
  echo "$NEW" > VERSION
  git add VERSION
  git commit -m "Release v$NEW"
fi
git tag -a "v$NEW" -m "GridSnap $NEW"
git push origin main "v$NEW"
echo "Pushed v$NEW. Watch the build: https://github.com/jacobduncan00/gridsnap/actions"
