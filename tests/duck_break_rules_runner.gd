extends SceneTree

var DuckBreakRulesScript = preload("res://src/minigame/duck_break_rules.gd")
var failures: Array[String] = []
var assertions := 0
var rules
const BOUNDS := Vector2(800.0, 480.0)


func _init() -> void:
	rules = DuckBreakRulesScript.new()
	_test_determinism_and_immutability()
	_test_spawn_motion_and_public_duck_shape()
	_test_hit_miss_and_combo()
	_test_ammo_and_reload()
	_test_motion_scale_preserves_timers()
	_test_escape_breaks_combo()
	_test_bounds_and_extreme_delta_canonicalization()
	_finish()


func _test_determinism_and_immutability() -> void:
	var base: Dictionary = rules.new_state(73)
	var left: Dictionary = rules.tick(base, 16.0, BOUNDS)
	var right: Dictionary = rules.tick(rules.new_state(73), 16.0, BOUNDS)
	_equal(left, right, "same seed and input produce identical state")
	_equal(base.ducks, [], "tick does not mutate source state")
	var before: Dictionary = left.duplicate(true)
	var rejected: Dictionary = rules.shoot(left, Vector2(NAN, 2.0))
	_equal(rejected.state, before, "invalid shot is a copied no-op")
	rejected.state.ducks.clear()
	_equal(left, before, "returned no-op state does not alias source")


func _test_spawn_motion_and_public_duck_shape() -> void:
	var state: Dictionary = rules.tick(rules.new_state(11), 0.0, BOUNDS)
	_equal(state.ducks.size(), 1, "initial tick creates a target promptly")
	var duck: Dictionary = state.ducks[0]
	for key in ["id", "position", "radius", "velocity", "facing", "wing_phase"]:
		_check(duck.has(key), "spawned duck exposes %s" % key)
	var moved: Dictionary = rules.tick(state, 100.0, BOUNDS)
	_check(moved.ducks[0].position != duck.position, "duck moves across the field")
	_equal(state.ducks[0].position, duck.position, "motion does not mutate input duck")
	var populated := moved
	for _step in range(20):
		populated = rules.tick(populated, 250.0, BOUNDS)
	_check(populated.ducks.size() <= 3, "moving target count is capped at three")


func _test_hit_miss_and_combo() -> void:
	var state: Dictionary = rules.tick(rules.new_state(19), 0.0, BOUNDS)
	var target: Dictionary = state.ducks[0]
	var hit: Dictionary = rules.shoot(state, target.position)
	_check(hit.accepted and hit.hit, "shot on duck is accepted as a hit")
	_equal(hit.duck_id, target.id, "hit reports stable duck id")
	_equal(hit.points, target.value, "first hit awards duck value")
	_equal(hit.state.combo, 1, "hit starts combo")
	_equal(state.ducks.size(), 1, "hit does not mutate source")
	var next: Dictionary = rules.tick(hit.state, 250.0, BOUNDS)
	while next.ducks.is_empty():
		next = rules.tick(next, 250.0, BOUNDS)
	var combo_hit: Dictionary = rules.shoot(next, next.ducks[0].position)
	_equal(combo_hit.points, int(next.ducks[0].value) + 5, "second consecutive hit has combo bonus")
	var miss: Dictionary = rules.shoot(combo_hit.state, Vector2(-99.0, -99.0))
	_check(miss.accepted and not miss.hit, "off-target shell is an accepted miss")
	_equal(miss.state.combo, 0, "miss resets combo")


func _test_ammo_and_reload() -> void:
	var state: Dictionary = rules.tick(rules.new_state(31), 0.0, BOUNDS)
	state = rules.shoot(state, Vector2(-10.0, -10.0)).state
	state = rules.shoot(state, Vector2(-10.0, -10.0)).state
	var third: Dictionary = rules.shoot(state, Vector2(-10.0, -10.0))
	_equal(third.state.shells, 0, "third shell empties magazine")
	_equal(third.state.reload_ms, 900.0, "empty magazine begins automatic reload")
	var during: Dictionary = rules.shoot(third.state, Vector2.ZERO)
	_check(not during.accepted, "cannot fire during reload")
	var almost: Dictionary = rules.tick(third.state, 250.0, BOUNDS)
	almost = rules.tick(almost, 250.0, BOUNDS)
	almost = rules.tick(almost, 250.0, BOUNDS)
	almost = rules.tick(almost, 149.0, BOUNDS)
	_equal(almost.shells, 0, "reload remains empty before 900ms")
	var loaded: Dictionary = rules.tick(almost, 1.0, BOUNDS)
	_equal(loaded.shells, 3, "reload restores all three shells at 900ms")
	_equal(loaded.reload_ms, 0.0, "completed reload clears timer")


func _test_escape_breaks_combo() -> void:
	var state: Dictionary = rules.tick(rules.new_state(41), 0.0, BOUNDS)
	var hit: Dictionary = rules.shoot(state, state.ducks[0].position)
	var escaped: Dictionary = hit.state
	for _step in range(50):
		escaped = rules.tick(escaped, 250.0, BOUNDS)
		if int(escaped.escaped) > 0:
			break
	_check(int(escaped.escaped) > 0, "crossing duck eventually escapes")
	_equal(escaped.combo, 0, "escape resets combo")


func _test_motion_scale_preserves_timers() -> void:
	var spawned: Dictionary = rules.tick(rules.new_state(37), 0.0, BOUNDS)
	var origin: Vector2 = spawned.ducks[0].position
	var full_speed: Dictionary = spawned.duplicate(true)
	full_speed.motion_scale = 1.0
	full_speed = rules.tick(full_speed, 200.0, BOUNDS)
	var reduced_speed: Dictionary = spawned.duplicate(true)
	reduced_speed.motion_scale = 0.5
	reduced_speed = rules.tick(reduced_speed, 200.0, BOUNDS)
	_check(reduced_speed.ducks[0].position.distance_to(origin) < full_speed.ducks[0].position.distance_to(origin), "motion scale slows target traversal")
	_equal(reduced_speed.spawn_ms, full_speed.spawn_ms, "motion scale does not alter spawn timing")
	var reloading: Dictionary = spawned.duplicate(true)
	reloading.shells = 0
	reloading.reload_ms = 900.0
	reloading.motion_scale = 0.5
	var elapsed: Dictionary = rules.tick(reloading, 200.0, BOUNDS)
	_equal(elapsed.reload_ms, 700.0, "motion scale does not alter reload timing")



func _test_bounds_and_extreme_delta_canonicalization() -> void:
	var state: Dictionary = rules.new_state(5)
	var bad_bounds: Dictionary = rules.tick(state, -500.0, Vector2(-1.0, NAN))
	_equal(bad_bounds.ducks.size(), 1, "invalid bounds fall back safely and still spawn")
	var huge: Dictionary = rules.tick(bad_bounds, INF, Vector2(1e20, 1e20))
	_equal(huge.ducks[0].position, bad_bounds.ducks[0].position, "infinite delta is bounded to no elapsed time")
	var malformed := {"ducks": ["nope", {"id": 1, "position": Vector2(INF, 0), "velocity": Vector2.ZERO}], "shells": "bad", "score": INF}
	var safe: Dictionary = rules.tick(malformed, 1e20, BOUNDS)
	_check(safe.ducks.size() <= 3 and safe.shells >= 0 and safe.shells <= 3, "malformed and huge state values are canonicalized safely")
	_check(float(safe.spawn_ms) >= 0.0, "extreme delta leaves normalized spawn timer")


func _finish() -> void:
	if failures.is_empty():
		print("DUCK_BREAK_RULES_PASS: %d assertions" % assertions)
		quit(0)
	else:
		for failure in failures:
			push_error("DUCK_BREAK_RULES_FAIL: " + failure)
		quit(1)


func _check(condition: bool, message: String) -> void:
	assertions += 1
	if not condition:
		failures.append(message)


func _equal(actual: Variant, expected: Variant, message: String) -> void:
	_check(actual == expected, "%s (expected %s, got %s)" % [message, str(expected), str(actual)])
