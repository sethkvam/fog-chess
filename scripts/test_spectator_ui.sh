#!/usr/bin/env bash
set -euo pipefail

source "$(cd "$(dirname "$0")" && pwd)/godot_env.sh"
LOG_FILE="/private/tmp/fog-spectator-ui.log"

"$GODOT_BIN" --headless --log-file "$LOG_FILE" --path "$PROJECT_DIR" \
	--script res://tests/spectator_ui_runner.gd
if rg -q "SCRIPT ERROR|Parse Error|Compile Error|Invalid call|Invalid access|SPECTATOR_UI_FAIL" "$LOG_FILE"; then
	rg "SCRIPT ERROR|Parse Error|Compile Error|Invalid call|Invalid access|SPECTATOR_UI_FAIL" "$LOG_FILE"
	exit 1
fi
rg -q "^SPECTATOR_UI_PASS: [0-9]+ assertions$" "$LOG_FILE"
rg "^SPECTATOR_UI_PASS:" "$LOG_FILE"
