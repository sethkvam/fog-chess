#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "$SCRIPT_DIR/godot_env.sh"

while IFS= read -r shell_script; do
	bash -n "$shell_script"
done < <(find "$PROJECT_DIR/scripts" -type f -name '*.sh' -print | LC_ALL=C sort)

SUITES=(
	test.sh
	test_drag.sh
	test_keyboard_navigation.sh
	test_playtest.sh
	test_responsive_hud.sh
	test_duck_break_ui.sh
	test_spectator_ui.sh
	test_session_teardown.sh
	test_settings.sh
	test_steam_lifecycle.sh
	test_network.sh
)
for suite in "${SUITES[@]}"; do
	echo "Running $suite"
	"$SCRIPT_DIR/$suite"
done

if [[ "${FOG_VALIDATE_EXTENDED:-0}" == "1" ]]; then
	echo "Running extended deterministic state/performance soak"
	"$SCRIPT_DIR/test_performance_soak.sh"
else
	echo "Extended deterministic soak not requested; run FOG_VALIDATE_EXTENDED=1 ./scripts/validate.sh. The rendered hardware gate remains manual."
fi
echo "Renderer-pinned visual baselines are a separate macOS gate: ./scripts/capture_visual_baselines.sh --check"

SMOKE_LOG="$(mktemp "${TMPDIR:-/tmp}/fog-main-smoke.XXXXXX.log")"
cleanup() {
	if [[ "${FOG_CHESS_KEEP_TEST_LOGS:-0}" == "1" ]]; then
		echo "Main-scene smoke log retained at $SMOKE_LOG"
	else
		rm -f -- "$SMOKE_LOG"
	fi
}
trap cleanup EXIT
trap 'exit 130' INT TERM

echo "Running headless main-scene smoke"
"$GODOT_BIN" --headless --log-file "$SMOKE_LOG" --path "$PROJECT_DIR" \
	--scene res://scenes/main.tscn --quit-after 3
SMOKE_ERROR_PATTERN='SCRIPT ERROR|Parse Error|Compile Error|Invalid call|Invalid access|^ERROR:'
if rg "$SMOKE_ERROR_PATTERN" "$SMOKE_LOG" \
	| rg -v 'ERROR: Condition "ret != noErr" is true\. Returning: ""' >/dev/null; then
	rg "$SMOKE_ERROR_PATTERN" "$SMOKE_LOG" \
		| rg -v 'ERROR: Condition "ret != noErr" is true\. Returning: ""' >&2
	exit 1
fi

git -C "$PROJECT_DIR" diff --check
echo "VALIDATION_PASS: all deterministic suites, shell syntax, main smoke, and diff checks passed"
