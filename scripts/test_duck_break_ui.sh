#!/usr/bin/env bash
set -euo pipefail

source "$(cd "$(dirname "$0")" && pwd)/godot_env.sh"
LOG_FILE="/private/tmp/fog-duck-break-ui.log"

"$GODOT_BIN" --headless --log-file "$LOG_FILE" --path "$PROJECT_DIR" \
	--scene res://scenes/duck_break_ui_harness.tscn
if rg -q "SCRIPT ERROR|Parse Error|Compile Error|Invalid call|Invalid access|DUCK_BREAK_UI_FAIL" "$LOG_FILE"; then
	rg "SCRIPT ERROR|Parse Error|Compile Error|Invalid call|Invalid access|DUCK_BREAK_UI_FAIL" "$LOG_FILE"
	exit 1
fi
rg -q "^DUCK_BREAK_UI_PASS: [0-9]+ assertions$" "$LOG_FILE"
