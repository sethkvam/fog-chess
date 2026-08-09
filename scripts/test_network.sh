#!/usr/bin/env bash
set -euo pipefail

DEFAULT_GODOT="/Applications/Godot.app/Contents/MacOS/Godot"
if [[ ! -x "$DEFAULT_GODOT" && -x "/Applications/Godot_mono.app/Contents/MacOS/Godot" ]]; then
	DEFAULT_GODOT="/Applications/Godot_mono.app/Contents/MacOS/Godot"
fi
GODOT_BIN="${GODOT_BIN:-$DEFAULT_GODOT}"
PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"

"$GODOT_BIN" --headless --log-file /private/tmp/fog-network-host.log --path "$PROJECT_DIR" \
	--scene res://scenes/network_harness.tscn -- --server &
HOST_PID=$!
sleep 0.6
"$GODOT_BIN" --headless --log-file /private/tmp/fog-network-client.log --path "$PROJECT_DIR" \
	--scene res://scenes/network_harness.tscn -- --client &
CLIENT_PID=$!
wait "$HOST_PID"
wait "$CLIENT_PID"
rg "NETWORK_PASS" /private/tmp/fog-network-host.log /private/tmp/fog-network-client.log
