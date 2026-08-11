#!/usr/bin/env bash
set -euo pipefail

source "$(cd "$(dirname "$0")" && pwd)/godot_env.sh"
LOG_FILE="/private/tmp/fog-keyboard-navigation-test.log"

"$GODOT_BIN" --headless --log-file "$LOG_FILE" --path "$PROJECT_DIR" \
	--scene res://scenes/keyboard_navigation_harness.tscn
if rg -q "SCRIPT ERROR|Parse Error|Compile Error" "$LOG_FILE"; then
	rg "SCRIPT ERROR|Parse Error|Compile Error" "$LOG_FILE"
	exit 1
fi
rg -q "^KEYBOARD_NAV_PASS:" "$LOG_FILE"
