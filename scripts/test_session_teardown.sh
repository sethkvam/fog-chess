#!/usr/bin/env bash
set -euo pipefail

source "$(cd "$(dirname "$0")" && pwd)/godot_env.sh"
LOG_FILE="/private/tmp/fog-session-teardown.log"

"$GODOT_BIN" --headless --log-file "$LOG_FILE" --path "$PROJECT_DIR" \
	--script res://tests/session_teardown_runner.gd
if rg -q "SCRIPT ERROR|Parse Error|Compile Error" "$LOG_FILE"; then
	rg "SCRIPT ERROR|Parse Error|Compile Error" "$LOG_FILE"
	exit 1
fi
rg -q "^TEARDOWN_PASS: [0-9]+ assertions$" "$LOG_FILE"
rg "^TEARDOWN_PASS:" "$LOG_FILE"
