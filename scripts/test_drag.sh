#!/usr/bin/env bash
set -euo pipefail

source "$(cd "$(dirname "$0")" && pwd)/godot_env.sh"

"$GODOT_BIN" --headless --log-file /private/tmp/fog-drag-test.log --path "$PROJECT_DIR" \
	--scene res://scenes/drag_harness.tscn
if rg -q "SCRIPT ERROR|Parse Error|Compile Error" /private/tmp/fog-drag-test.log; then
	rg "SCRIPT ERROR|Parse Error|Compile Error" /private/tmp/fog-drag-test.log
	exit 1
fi
rg -q "^DRAG_PASS:" /private/tmp/fog-drag-test.log
