#!/usr/bin/env bash
set -euo pipefail

source "$(cd "$(dirname "$0")" && pwd)/godot_env.sh"

"$GODOT_BIN" --headless --log-file /private/tmp/fog-network-host.log --path "$PROJECT_DIR" \
	--scene res://scenes/network_harness.tscn -- --server &
HOST_PID=$!
sleep 0.6
"$GODOT_BIN" --headless --log-file /private/tmp/fog-network-client.log --path "$PROJECT_DIR" \
	--scene res://scenes/network_harness.tscn -- --client &
CLIENT_PID=$!
wait "$HOST_PID"
wait "$CLIENT_PID"
if rg -q "SCRIPT ERROR|Parse Error|Compile Error" /private/tmp/fog-network-host.log /private/tmp/fog-network-client.log; then
	rg "SCRIPT ERROR|Parse Error|Compile Error" /private/tmp/fog-network-host.log /private/tmp/fog-network-client.log
	exit 1
fi
rg -q "NETWORK_PASS server observed legal reply" /private/tmp/fog-network-host.log
rg -q "NETWORK_PASS client snapshot omitted hidden white pawn" /private/tmp/fog-network-client.log
rg "NETWORK_PASS" /private/tmp/fog-network-host.log /private/tmp/fog-network-client.log
