#!/usr/bin/env bash
set -euo pipefail

source "$(cd "$(dirname "$0")" && pwd)/godot_env.sh"
"$GODOT_BIN" --headless --log-file /private/tmp/fog-chess-tests.log \
	--path "$PROJECT_DIR" --script res://tests/test_runner.gd
if rg -q "SCRIPT ERROR|Parse Error|Compile Error" /private/tmp/fog-chess-tests.log; then
	rg "SCRIPT ERROR|Parse Error|Compile Error" /private/tmp/fog-chess-tests.log
	exit 1
fi
rg -q "^PASS: [0-9]+ assertions$" /private/tmp/fog-chess-tests.log
