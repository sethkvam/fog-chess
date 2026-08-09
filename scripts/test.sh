#!/usr/bin/env bash
set -euo pipefail

DEFAULT_GODOT="/Applications/Godot.app/Contents/MacOS/Godot"
if [[ ! -x "$DEFAULT_GODOT" && -x "/Applications/Godot_mono.app/Contents/MacOS/Godot" ]]; then
	DEFAULT_GODOT="/Applications/Godot_mono.app/Contents/MacOS/Godot"
fi
GODOT_BIN="${GODOT_BIN:-$DEFAULT_GODOT}"
"$GODOT_BIN" --headless --log-file /private/tmp/fog-chess-tests.log \
	--path "$(cd "$(dirname "$0")/.." && pwd)" --script res://tests/test_runner.gd
