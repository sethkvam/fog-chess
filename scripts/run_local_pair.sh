#!/usr/bin/env bash
set -euo pipefail

source "$(cd "$(dirname "$0")" && pwd)/godot_env.sh"
"$GODOT_BIN" --path "$PROJECT_DIR" --position 80,100 -- --local-host &
HOST_PID=$!
sleep 1
"$GODOT_BIN" --path "$PROJECT_DIR" --position 760,100 -- --local-client
wait "$HOST_PID"
