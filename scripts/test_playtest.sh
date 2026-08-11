#!/usr/bin/env bash
set -euo pipefail

source "$(cd "$(dirname "$0")" && pwd)/godot_env.sh"

"$GODOT_BIN" --headless --log-file /private/tmp/fog-playtest.log --path "$PROJECT_DIR" \
	--scene res://scenes/playtest_harness.tscn
if rg -q "SCRIPT ERROR|Parse Error|Compile Error" /private/tmp/fog-playtest.log; then
	rg "SCRIPT ERROR|Parse Error|Compile Error" /private/tmp/fog-playtest.log
	exit 1
fi
rg -q "^PLAYTEST_PASS: [0-9]+ assertions$" /private/tmp/fog-playtest.log
