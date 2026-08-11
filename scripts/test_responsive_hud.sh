#!/usr/bin/env bash
set -euo pipefail

source "$(cd "$(dirname "$0")" && pwd)/godot_env.sh"
LOG_FILE="/private/tmp/fog-responsive-hud.log"

"$GODOT_BIN" --headless --log-file "$LOG_FILE" --path "$PROJECT_DIR" \
	--scene res://scenes/responsive_hud_harness.tscn
if rg -q "SCRIPT ERROR|Parse Error|Compile Error|RESPONSIVE_HUD_FAIL" "$LOG_FILE"; then
	rg "SCRIPT ERROR|Parse Error|Compile Error|RESPONSIVE_HUD_FAIL" "$LOG_FILE"
	exit 1
fi
rg -q "^RESPONSIVE_HUD_PASS: [0-9]+ assertions$" "$LOG_FILE"
