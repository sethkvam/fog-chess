#!/usr/bin/env bash
set -euo pipefail

source "$(cd "$(dirname "$0")" && pwd)/godot_env.sh"

PORT="${FOG_CHESS_NETWORK_PORT:-}"
if [[ -z "$PORT" ]]; then
	PORT="$(python3 "$PROJECT_DIR/scripts/find_loopback_port.py")"
fi
if [[ ! "$PORT" =~ ^[0-9]+$ ]] || (( PORT < 1 || PORT > 65535 )); then
	echo "FOG_CHESS_NETWORK_PORT must be an integer between 1 and 65535." >&2
	exit 1
fi

HOST_PID=""
RUN_DIR="$(mktemp -d "${TMPDIR:-/tmp}/fog-local-pair.XXXXXX")"
HOST_LOG="$RUN_DIR/host.log"
: >"$HOST_LOG"
cleanup() {
	if [[ -n "$HOST_PID" ]] && kill -0 "$HOST_PID" 2>/dev/null; then
		kill "$HOST_PID" 2>/dev/null || true
		wait "$HOST_PID" 2>/dev/null || true
	fi
	if [[ "${FOG_CHESS_KEEP_TEST_LOGS:-0}" == "1" ]]; then
		echo "Local-pair host log retained at $HOST_LOG"
	else
		rm -f -- "$HOST_LOG"
		rmdir "$RUN_DIR"
	fi
}
trap cleanup EXIT
trap 'exit 130' INT TERM

"$GODOT_BIN" --log-file "$HOST_LOG" --path "$PROJECT_DIR" --position 80,100 \
	-- --local-host "--local-port=$PORT" &
HOST_PID=$!

deadline=$((SECONDS + 8))
while ! rg -q --fixed-strings "LOCAL_PAIR_READY port=$PORT" "$HOST_LOG"; do
	if ! kill -0 "$HOST_PID" 2>/dev/null; then
		echo "Local host exited before binding 127.0.0.1:$PORT." >&2
		sed -n '1,160p' "$HOST_LOG" >&2
		wait "$HOST_PID" || true
		exit 1
	fi
	if (( SECONDS >= deadline )); then
		echo "Timed out waiting for local host on 127.0.0.1:$PORT." >&2
		sed -n '1,160p' "$HOST_LOG" >&2
		exit 1
	fi
	sleep 0.05
done

"$GODOT_BIN" --path "$PROJECT_DIR" --position 760,100 -- --local-client "--local-port=$PORT"
wait "$HOST_PID"
HOST_PID=""
