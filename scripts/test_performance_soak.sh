#!/usr/bin/env bash
set -euo pipefail

source "$(cd "$(dirname "$0")" && pwd)/godot_env.sh"

log_file="$(mktemp /private/tmp/fog-performance-soak.XXXXXX.log)"
cleanup() {
	rm -f "$log_file"
}
trap cleanup EXIT INT TERM

if ! "$GODOT_BIN" --headless --path "$PROJECT_DIR" --log-file "$log_file" \
	--script res://tests/performance_soak_runner.gd; then
	echo "Performance soak runner exited unsuccessfully:" >&2
	tail -n 100 "$log_file" >&2
	exit 1
fi
if rg -q "SCRIPT ERROR|Parse Error|Compile Error|PERFORMANCE_SOAK_FAIL" "$log_file"; then
	rg "SCRIPT ERROR|Parse Error|Compile Error|PERFORMANCE_SOAK_(FAIL|METRIC)" "$log_file" >&2
	exit 1
fi
rg -q "^PERFORMANCE_SOAK_PASS: [0-9]+ games, [0-9]+ moves" "$log_file"
rg "^PERFORMANCE_SOAK_(METRIC|PASS):" "$log_file"
