#!/usr/bin/env bash
set -euo pipefail
repo=$(cd "$(dirname "$0")/.." && pwd)
capture_data=$(mktemp -d)
trap 'rm -rf "$capture_data"' EXIT
export XDG_DATA_HOME="$capture_data"
export IZAKAYA_SHOTS="$capture_data/shots"
mkdir -p "$IZAKAYA_SHOTS"
xvfb-run -a "${GODOT:-godot}" --path "$repo/game" --audio-driver Dummy \
  --resolution 1080x640 --quit-after 240 -- --capture
test -s "$IZAKAYA_SHOTS/service.png"
test -s "$IZAKAYA_SHOTS/settlement.png"
mkdir -p "$repo/reports/shots"
mv "$IZAKAYA_SHOTS/"{service,settlement}.png "$repo/reports/shots/"
