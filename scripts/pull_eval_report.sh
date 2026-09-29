#!/bin/bash
# Pulls Markdown reports the Eval Harness (mountaineer/mountaineer/Views/EvalHarnessView.swift,
# #if DEBUG only) wrote to the app's Documents directory on a connected physical device, over
# the same USB/network connection Xcode uses — no AirDrop or share sheet needed.
#
# Usage: ./scripts/pull_eval_report.sh [device-id]
# device-id defaults to the "Peach" iPhone used during this project's CFP evaluation work;
# run `xcrun devicectl list devices` to find another device's identifier.

set -euo pipefail

DEVICE_ID="${1:-081AA077-1102-5845-9A49-AC4F65290A42}"
BUNDLE_ID="com.angiebow.tldw.mountaineer"
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PULL_DIR="$(mktemp -d)"

export DEVELOPER_DIR="/Applications/Xcode.app/Contents/Developer"

xcrun devicectl device copy from \
  --device "$DEVICE_ID" \
  --domain-type appDataContainer \
  --domain-identifier "$BUNDLE_ID" \
  --source Documents \
  --destination "$PULL_DIR"

shopt -s nullglob
# devicectl places the copied contents directly under the destination it actually used
# (which may not be the exact path passed to --destination), not nested under a
# "Documents" subfolder — search recursively rather than assuming a fixed layout.
reports=($(find "$PULL_DIR" -name 'eval-report-*.md'))
if [ ${#reports[@]} -eq 0 ]; then
  echo "No eval-report-*.md files found under $PULL_DIR." >&2
  exit 1
fi

for report in "${reports[@]}"; do
  destination="$REPO_ROOT/$(basename "$report")"
  cp "$report" "$destination"
  echo "Pulled: $destination"
done
