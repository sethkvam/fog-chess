#!/usr/bin/env bash
set -euo pipefail

DEFAULT_GODOT="/Applications/Godot.app/Contents/MacOS/Godot"
if [[ ! -x "$DEFAULT_GODOT" && -x "/Applications/Godot_mono.app/Contents/MacOS/Godot" ]]; then
	DEFAULT_GODOT="/Applications/Godot_mono.app/Contents/MacOS/Godot"
fi
GODOT_BIN="${GODOT_BIN:-$DEFAULT_GODOT}"
PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
"$GODOT_BIN" --path "$PROJECT_DIR" --position 80,100 -- --local-host &
HOST_PID=$!
sleep 1
"$GODOT_BIN" --path "$PROJECT_DIR" --position 760,100 -- --local-client
wait "$HOST_PID"
