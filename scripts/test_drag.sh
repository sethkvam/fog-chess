#!/usr/bin/env bash
set -euo pipefail

DEFAULT_GODOT="/Applications/Godot.app/Contents/MacOS/Godot"
if [[ ! -x "$DEFAULT_GODOT" && -x "/Applications/Godot_mono.app/Contents/MacOS/Godot" ]]; then
	DEFAULT_GODOT="/Applications/Godot_mono.app/Contents/MacOS/Godot"
fi
GODOT_BIN="${GODOT_BIN:-$DEFAULT_GODOT}"
PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"

"$GODOT_BIN" --headless --log-file /private/tmp/fog-drag-test.log --path "$PROJECT_DIR" \
	--scene res://scenes/drag_harness.tscn
