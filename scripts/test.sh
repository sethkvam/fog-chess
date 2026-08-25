#!/usr/bin/env bash
set -euo pipefail

source "$(cd "$(dirname "$0")" && pwd)/godot_env.sh"

runners=(
	"test_runner:PASS: [0-9]+ assertions"
	"dungeon_rules_runner:DUNGEON_RULES_PASS: [0-9]+ assertions"
	"two_floor_adjudicator_runner:TWO_FLOOR_ADJUDICATOR_PASS: [0-9]+ assertions"
	"two_floor_integration_runner:TWO_FLOOR_INTEGRATION_PASS: [0-9]+ assertions"
	"deathmatch_rules_runner:DEATHMATCH_RULES_PASS: [0-9]+ assertions"
	"duck_break_rules_runner:DUCK_BREAK_RULES_PASS: [0-9]+ assertions"
)

for runner_spec in "${runners[@]}"; do
	IFS=: read -r runner pass_marker <<<"$runner_spec"
	log_path="/private/tmp/fog-chess-${runner}.log"
	"$GODOT_BIN" --headless --log-file "$log_path" \
		--path "$PROJECT_DIR" --script "res://tests/${runner}.gd"
	if rg -q "SCRIPT ERROR|Parse Error|Compile Error" "$log_path"; then
		rg "SCRIPT ERROR|Parse Error|Compile Error" "$log_path"
		exit 1
	fi
	rg -q "^${pass_marker}$" "$log_path"
done
