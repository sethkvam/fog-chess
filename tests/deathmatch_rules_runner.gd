extends SceneTree

var DeathmatchRulesScript = preload("res://src/core/deathmatch_rules.gd")
var failures: Array[String] = []
var assertions := 0
var rules


func _init() -> void:
	rules = DeathmatchRulesScript.new()
	_test_new_state_begin_and_alternation()
	_test_authoritative_scoring_and_copy_boundaries()
	_test_wrong_actor_and_invalid_immutability()
	_test_attempt_elapsed_reset_and_total_time_bank()
	_test_timeout_and_disconnect_cancellation()
	_test_tie_cancellation()
	_test_queen_pawn_override_both_roles()
	_test_rook_upsets_queen_with_better_skill()
	_test_attacker_and_defender_resolutions()
	_test_projection_shape_and_copy_boundary()
	_test_frame_cadence_consistency()
	_finish()


func _test_new_state_begin_and_alternation() -> void:
	var idle: Dictionary = rules.new_state()
	_equal(idle.active, false, "new deathmatch is inactive")
	_equal(idle.result, {"status": "idle"}, "new deathmatch has idle result")
	var state: Dictionary = rules.begin("w", "wR", "bB", 36, 7)
	_check(state.active, "valid contenders begin an active deathmatch")
	_equal(state.current_color, "w", "attacker strikes first")
	_equal(state.remaining_ms, {"w": 15_000, "b": 15_000}, "each participant begins with a fifteen-second bank")
	var expected_order := ["w", "b", "w", "b", "w", "b"]
	for expected_color in expected_order:
		_equal(state.current_color, expected_color, "attempts alternate attacker and defender")
		state = rules.strike(state, expected_color)
	_equal(state.attempt_index, 6, "six alternating strikes complete the duel")
	_equal(state.attempts.w.size(), 3, "attacker receives exactly three attempts")
	_equal(state.attempts.b.size(), 3, "defender receives exactly three attempts")
	_check(not state.active, "sixth strike resolves the duel")


func _test_authoritative_scoring_and_copy_boundaries() -> void:
	var state: Dictionary = rules.begin("w", "wN", "bN", 41, 19)
	var timed: Dictionary = rules.tick(state, 347)
	_equal(state.attempt_elapsed_ms, 0, "tick does not mutate its input state")
	var view: Dictionary = rules.projection(timed, "w")
	var expected := int(round(clampf(100.0 - absf(float(view.marker_value) - float(view.target_center)) * 2.0, 0.0, 100.0)))
	var struck: Dictionary = rules.strike(timed, "w")
	_equal(struck.attempts.w[0], expected, "strike derives accuracy from authoritative elapsed marker position")
	_equal(timed.attempts.w, [], "strike does not mutate its input attempts")
	struck.attempts.w[0] = -1
	_equal(timed.attempts.w, [], "returned nested attempt arrays do not alias input state")


func _test_wrong_actor_and_invalid_immutability() -> void:
	var idle: Dictionary = rules.new_state()
	var idle_strike: Dictionary = rules.strike(idle, "w")
	_equal(idle_strike, idle, "inactive deathmatch rejects a strike")
	idle_strike.attempts.w.append(42)
	_equal(idle.attempts.w, [], "inactive rejection returns a deep copy")
	var state: Dictionary = rules.begin("w", "wB", "bR", 35, 3)
	var before := state.duplicate(true)
	var wrong: Dictionary = rules.strike(state, "b")
	_equal(wrong, before, "wrong participant strike is rejected without a state change")
	_equal(state, before, "wrong participant strike does not mutate its input")
	wrong.attempts.w.append(99)
	_equal(state.attempts.w, [], "rejected call still returns a deep copy")
	_equal(rules.tick(state, -1), before, "negative authoritative time delta is rejected")
	_equal(rules.cancel(state, "client_reason"), before, "unsupported cancellation reason is rejected")
	var invalid_begin: Dictionary = rules.begin("w", "bR", "wQ", 99)
	_equal(invalid_begin, rules.new_state(), "invalid contender ownership and square do not begin a duel")
	var completed: Dictionary = _play_pattern(rules.begin("w", "wN", "bN", 12, 4), "perfect", "miss")
	_equal(rules.strike(completed, "w"), completed, "completed deathmatch rejects further strikes")


func _test_attempt_elapsed_reset_and_total_time_bank() -> void:
	var state: Dictionary = rules.begin("w", "wR", "bR", 40, 23)
	state = rules.tick(state, 1_250)
	_equal(state.attempt_elapsed_ms, 1_250, "current attempt tracks authoritative elapsed time")
	_equal(state.remaining_ms.w, 13_750, "only current participant bank decrements")
	_equal(state.remaining_ms.b, 15_000, "waiting participant bank remains unchanged")
	state = rules.strike(state, "w")
	_equal(state.attempt_elapsed_ms, 0, "strike resets marker elapsed time for the next attempt")
	_equal(state.remaining_ms.w, 13_750, "strike does not reset the total attacker time bank")
	state = rules.tick(state, 800)
	state = rules.strike(state, "b")
	state = rules.tick(state, 500)
	_equal(state.remaining_ms.w, 13_250, "attacker bank continues across later attempts")
	_equal(state.remaining_ms.b, 14_200, "defender bank records only defender thinking time")


func _test_timeout_and_disconnect_cancellation() -> void:
	var state: Dictionary = rules.begin("b", "bN", "wB", 19, 5)
	var before := state.duplicate(true)
	var timed_out: Dictionary = rules.tick(state, 20_000)
	_equal(state, before, "timeout tick leaves its input unchanged")
	_equal(timed_out.remaining_ms.b, 0, "timeout clamps current bank at zero")
	_equal(timed_out.attempt_elapsed_ms, 15_000, "timeout advances marker by only available bank time")
	_equal(timed_out.result, {"status": "cancelled", "reason": "timeout"}, "bank expiry cancels with timeout reason")
	_check(not timed_out.has("survivor") and not timed_out.result.has("survivor"), "timeout emits no survivor mutation instruction")

	var disconnect_source: Dictionary = rules.begin("w", "wK", "bR", 44, 9)
	var disconnected: Dictionary = rules.cancel(disconnect_source, "disconnect")
	_equal(disconnected.result, {"status": "cancelled", "reason": "disconnect"}, "authority can cancel an active duel for disconnect")
	_equal(disconnect_source.result.status, "pending", "disconnect cancellation does not mutate input")
	_check(not disconnected.result.has("remove_role") and not disconnected.result.has("action"), "disconnect leaves both pieces unchanged")


func _test_tie_cancellation() -> void:
	var state: Dictionary = rules.begin("w", "wB", "bN", 52, 13)
	state = _play_pattern(state, "perfect", "perfect")
	_equal(state.result.status, "cancelled", "exact equal modified score cancels")
	_equal(state.result.reason, "tie", "equal final modified score records tie reason")
	_equal(state.result.attacker_modified_score, state.result.defender_modified_score, "tie compares exact integer modified totals")
	_check(not state.result.has("survivor") and not state.result.has("remove_role"), "tie has no survivor mutation instructions")


func _test_queen_pawn_override_both_roles() -> void:
	var pawn_attacks: Dictionary = rules.begin("w", "wP", "bQ", 60, 31)
	pawn_attacks = _play_pattern(pawn_attacks, "perfect", "miss")
	_equal(pawn_attacks.result.reason, "queen_over_pawn", "pawn-queen matchup uses hard queen override")
	_equal(pawn_attacks.result.winner_role, "defender", "defending queen wins despite worse accuracy")
	_equal(pawn_attacks.result.action, "defender_holds", "queen defender remains on the surface")

	var queen_attacks: Dictionary = rules.begin("b", "bQ", "wP", 3, 37)
	queen_attacks = _play_pattern(queen_attacks, "miss", "perfect")
	_equal(queen_attacks.result.reason, "queen_over_pawn", "queen-pawn override is symmetric by role")
	_equal(queen_attacks.result.winner_role, "attacker", "attacking queen wins despite worse accuracy")
	_equal(queen_attacks.result.action, "attacker_surfaces", "queen attacker replaces surface pawn")


func _test_rook_upsets_queen_with_better_skill() -> void:
	var equal_skill: Dictionary = rules.begin("w", "wR", "bQ", 55, 41)
	equal_skill = _play_pattern(equal_skill, "perfect", "perfect")
	_equal(equal_skill.result.winner_role, "defender", "equal skill queen beats rook through bounded modifier")
	_check(equal_skill.result.defender_modified_score > equal_skill.result.attacker_modified_score, "queen modifier raises equal raw score")

	var upset: Dictionary = rules.begin("w", "wR", "bQ", 55, 43)
	upset = _play_pattern(upset, "perfect", "miss")
	_equal(upset.result.winner_role, "attacker", "sufficiently better rook accuracy beats queen")
	_equal(upset.result.action, "attacker_surfaces", "upset winner receives attacker surface instruction")


func _test_attacker_and_defender_resolutions() -> void:
	var attacker: Dictionary = rules.begin("w", "wK", "bK", 32, 47)
	attacker = _play_pattern(attacker, "perfect", "miss")
	_equal(attacker.result.winner_color, "w", "decisive attacker score selects attacker color")
	_equal(attacker.result.survivor, {"role": "attacker", "color": "w", "piece": "wK", "square": 32}, "attacker survivor surfaces on target square")
	_equal(attacker.result.remove_role, "defender", "attacker win removes surface defender")

	var defender: Dictionary = rules.begin("b", "bB", "wB", 15, 53)
	defender = _play_pattern(defender, "miss", "perfect")
	_equal(defender.result.winner_color, "w", "decisive defender score selects defender color")
	_equal(defender.result.survivor, {"role": "defender", "color": "w", "piece": "wB", "square": 15}, "defender survivor stays on target square")
	_equal(defender.result.remove_role, "attacker", "defender win removes underground attacker")


func _test_projection_shape_and_copy_boundary() -> void:
	var state: Dictionary = rules.begin("w", "wR", "bQ", 38, 59)
	state.unrelated_server_secret = {"dungeon_board": ["hidden"], "origin": 7}
	state = rules.tick(state, 275)
	var view: Dictionary = rules.projection(state, "w")
	var expected_keys := ["active", "attempt_counts", "current_color", "marker_phase", "marker_value", "opponent_contender", "own_contender", "remaining_ms", "result", "role", "scores", "target_center", "target_width"]
	var actual_keys: Array = view.keys()
	actual_keys.sort()
	expected_keys.sort()
	_equal(actual_keys, expected_keys, "projection exposes only documented duel UI fields")
	_equal(view.role, "attacker", "projection labels viewer role")
	_equal(view.own_contender, "Rook", "projection reveals own contender label")
	_equal(view.opponent_contender, "Queen", "projection reveals opponent contender label")
	_equal(view.remaining_ms, {"own": 14_725, "opponent": 15_000}, "projection orients time banks to viewer")
	_check(not _contains_key_recursive(view, "square") and not _contains_key_recursive(view, "seed"), "projection omits authoritative targeting inputs")
	_check(not _contains_key_recursive(view, "dungeon_board") and not _contains_key_recursive(view, "attacker_piece"), "projection does not pass through unrelated or coded hidden state")
	view.scores.own.append(77)
	_equal(state.attempts.w, [], "projection score arrays do not alias authoritative attempts")
	var defender_view: Dictionary = rules.projection(state, "b")
	_equal(defender_view.role, "defender", "opponent receives defender-oriented projection")
	_equal(defender_view.own_contender, "Queen", "defender sees own contender label")


func _test_frame_cadence_consistency() -> void:
	var base: Dictionary = rules.begin("w", "wN", "bR", 37, 61)
	var one_frame: Dictionary = rules.tick(base, 999)
	var many_frames := base
	for delta in [17, 33, 5, 144, 200, 300, 300]:
		many_frames = rules.tick(many_frames, delta)
	_equal(many_frames.attempt_elapsed_ms, one_frame.attempt_elapsed_ms, "frame chunking yields identical elapsed time")
	_equal(many_frames.remaining_ms, one_frame.remaining_ms, "frame chunking yields identical time banks")
	var one_view: Dictionary = rules.projection(one_frame, "w")
	var many_view: Dictionary = rules.projection(many_frames, "w")
	_equal(many_view.marker_phase, one_view.marker_phase, "marker phase is frame-cadence independent")
	_equal(many_view.marker_value, one_view.marker_value, "marker value is frame-cadence independent")
	_equal(rules.strike(many_frames, "w").attempts.w, rules.strike(one_frame, "w").attempts.w, "authoritative score is frame-cadence independent")


func _play_pattern(state: Dictionary, attacker_pattern: String, defender_pattern: String) -> Dictionary:
	var next := state
	while next.active:
		var pattern := attacker_pattern if next.current_color == next.attacker_color else defender_pattern
		next = _move_marker(next, pattern)
		next = rules.strike(next, next.current_color)
	return next


func _move_marker(state: Dictionary, pattern: String) -> Dictionary:
	var view: Dictionary = rules.projection(state, state.current_color)
	var current_position := int(round(float(view.marker_phase) * 2_000.0)) % 2_000
	var target_position := int(round(float(view.target_center) * 10.0))
	var candidate_positions := [target_position, 2_000 - target_position]
	if pattern == "miss":
		# The endpoint farthest from the target guarantees a zero score because
		# authoritative accuracy reaches zero at fifty units of distance.
		candidate_positions = [0] if float(view.target_center) >= 50.0 else [1_000]
	var shortest_delta := 2_000
	for position in candidate_positions:
		var delta := _positive_mod(int(position) - current_position, 2_000)
		shortest_delta = mini(shortest_delta, delta)
	return rules.tick(state, shortest_delta)


func _positive_mod(value: int, modulo: int) -> int:
	return ((value % modulo) + modulo) % modulo


func _contains_key_recursive(value: Variant, wanted: String) -> bool:
	if value is Dictionary:
		if value.has(wanted):
			return true
		for nested in value.values():
			if _contains_key_recursive(nested, wanted):
				return true
	elif value is Array:
		for nested in value:
			if _contains_key_recursive(nested, wanted):
				return true
	return false


func _finish() -> void:
	if failures.is_empty():
		print("DEATHMATCH_RULES_PASS: %d assertions" % assertions)
		quit(0)
	else:
		for failure in failures:
			push_error("DEATHMATCH_RULES_FAIL: " + failure)
		quit(1)


func _check(condition: bool, message: String) -> void:
	assertions += 1
	if not condition:
		failures.append(message)


func _equal(actual: Variant, expected: Variant, message: String) -> void:
	_check(actual == expected, "%s (expected %s, got %s)" % [message, str(expected), str(actual)])
