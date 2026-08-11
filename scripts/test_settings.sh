#!/usr/bin/env bash
set -euo pipefail

source "$(cd "$(dirname "$0")" && pwd)/godot_env.sh"
LOG_FILE="/private/tmp/fog-settings.log"
TEST_CONFIG_PATH="/private/tmp/fog-chess-settings-runner.cfg"

"$GODOT_BIN" --headless --log-file "$LOG_FILE" --path "$PROJECT_DIR" \
	--script res://tests/settings_runner.gd
if [[ -e "$TEST_CONFIG_PATH" ]]; then
	echo "Settings test did not clean up $TEST_CONFIG_PATH" >&2
	exit 1
fi
if rg -q "SCRIPT ERROR|Parse Error|Compile Error|SETTINGS_FAIL" "$LOG_FILE"; then
	rg "SCRIPT ERROR|Parse Error|Compile Error|SETTINGS_FAIL" "$LOG_FILE"
	exit 1
fi
rg -q "^SETTINGS_PASS: [0-9]+ assertions$" "$LOG_FILE"
rg "^SETTINGS_PASS:" "$LOG_FILE"
