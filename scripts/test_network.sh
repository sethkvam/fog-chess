#!/usr/bin/env bash
set -euo pipefail

source "$(cd "$(dirname "$0")" && pwd)/godot_env.sh"

RUN_DIR="$(mktemp -d "${TMPDIR:-/tmp}/fog-network.XXXXXX")"
HOST_LOG="$RUN_DIR/host.log"
INITIAL_CLIENT_LOG="$RUN_DIR/initial-client.log"
CLIENT_LOG="$RUN_DIR/reconnected-client.log"
: >"$HOST_LOG"
: >"$INITIAL_CLIENT_LOG"
: >"$CLIENT_LOG"

HOST_PID=""
INITIAL_CLIENT_PID=""
CLIENT_PID=""

cleanup() {
	local pid
	for pid in "$CLIENT_PID" "$INITIAL_CLIENT_PID" "$HOST_PID"; do
		if [[ -n "$pid" ]] && kill -0 "$pid" 2>/dev/null; then
			kill "$pid" 2>/dev/null || true
			wait "$pid" 2>/dev/null || true
		fi
	done
	if [[ "${FOG_CHESS_KEEP_TEST_LOGS:-0}" == "1" ]]; then
		echo "Network logs retained at $RUN_DIR"
	else
		rm -f -- "$HOST_LOG" "$INITIAL_CLIENT_LOG" "$CLIENT_LOG"
		rmdir "$RUN_DIR"
	fi
}
trap cleanup EXIT
trap 'exit 130' INT TERM

fail_with_logs() {
	echo "Network harness failed; logs from $RUN_DIR:" >&2
	for log_file in "$HOST_LOG" "$INITIAL_CLIENT_LOG" "$CLIENT_LOG"; do
		echo "== $log_file ==" >&2
		sed -n '1,240p' "$log_file" >&2
	done
	exit 1
}

wait_for_marker() {
	local log_file="$1"
	local marker="$2"
	local pid="$3"
	local timeout_seconds="$4"
	local deadline=$((SECONDS + timeout_seconds))
	while (( SECONDS < deadline )); do
		if rg -q --fixed-strings "$marker" "$log_file"; then
			return 0
		fi
		if ! kill -0 "$pid" 2>/dev/null; then
			return 1
		fi
		sleep 0.05
	done
	return 1
}

wait_for_process() {
	local pid="$1"
	local label="$2"
	if ! wait "$pid"; then
		echo "$label exited unsuccessfully." >&2
		fail_with_logs
	fi
}

PORT="${FOG_CHESS_NETWORK_PORT:-}"
if [[ -z "$PORT" ]]; then
	PORT="$(python3 "$PROJECT_DIR/scripts/find_loopback_port.py")"
fi
if [[ ! "$PORT" =~ ^[0-9]+$ ]] || (( PORT < 1 || PORT > 65535 )); then
	echo "FOG_CHESS_NETWORK_PORT must be an integer between 1 and 65535." >&2
	exit 1
fi

"$GODOT_BIN" --headless --log-file "$HOST_LOG" --path "$PROJECT_DIR" \
	--scene res://scenes/network_harness.tscn -- --server "--port=$PORT" &
HOST_PID=$!
if ! wait_for_marker "$HOST_LOG" "NETWORK_READY port=$PORT" "$HOST_PID" 8; then
	fail_with_logs
fi

"$GODOT_BIN" --headless --log-file "$INITIAL_CLIENT_LOG" --path "$PROJECT_DIR" \
	--scene res://scenes/network_harness.tscn -- --initial-client "--port=$PORT" &
INITIAL_CLIENT_PID=$!
wait_for_process "$INITIAL_CLIENT_PID" "Initial client"
INITIAL_CLIENT_PID=""
if ! wait_for_marker "$HOST_LOG" "NETWORK_RECONNECT_READY" "$HOST_PID" 8; then
	fail_with_logs
fi

"$GODOT_BIN" --headless --log-file "$CLIENT_LOG" --path "$PROJECT_DIR" \
	--scene res://scenes/network_harness.tscn -- --client "--port=$PORT" &
CLIENT_PID=$!
wait_for_process "$CLIENT_PID" "Reconnected client"
CLIENT_PID=""
wait_for_process "$HOST_PID" "Host"
HOST_PID=""

ERROR_PATTERN='SCRIPT ERROR|Parse Error|Compile Error|Invalid call|Invalid access|NETWORK_FAIL|^ERROR:'
if rg "$ERROR_PATTERN" "$HOST_LOG" "$INITIAL_CLIENT_LOG" "$CLIENT_LOG" \
	| rg -v 'ERROR: Condition "ret != noErr" is true\. Returning: ""' >/dev/null; then
	rg "$ERROR_PATTERN" "$HOST_LOG" "$INITIAL_CLIENT_LOG" "$CLIENT_LOG" \
		| rg -v 'ERROR: Condition "ret != noErr" is true\. Returning: ""' >&2
	fail_with_logs
fi

rg -q "NETWORK_PASS server accepted same-token reconnect and legal reply" "$HOST_LOG"
rg -q "NETWORK_PASS initial client established durable reconnect identity" "$INITIAL_CLIENT_LOG"
rg -q "NETWORK_PASS client snapshot omitted hidden white pawn" "$CLIENT_LOG"
rg -q "NETWORK_PASS client rejected malformed, oversized, invalid-shape, and duplicate packets" "$CLIENT_LOG"
rg "NETWORK_PASS" "$HOST_LOG" "$INITIAL_CLIENT_LOG" "$CLIENT_LOG"
