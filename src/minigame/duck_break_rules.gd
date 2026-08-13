class_name DuckBreakRules
extends RefCounted

# A deliberately local, deterministic shooting-game model.  It has no scene,
# input, networking, or chess dependencies, so callers can freely discard a
# returned state when the waiting surface closes.
const MAX_DUCKS := 3
const MAGAZINE_SIZE := 3
const RELOAD_MS := 900.0
const MAX_TICK_MS := 250.0
const DEFAULT_BOUNDS := Vector2(960.0, 540.0)
const RNG_MODULUS := 2_147_483_647
const RNG_MULTIPLIER := 48_271


func new_state(seed: int = 1) -> Dictionary:
	return {
		"seed": _normal_seed(seed),
		"rng": _normal_seed(seed),
		"next_duck_id": 1,
		"ducks": [],
		"spawn_ms": 0.0,
		"score": 0,
		"combo": 0,
		"shells": MAGAZINE_SIZE,
		"reload_ms": 0.0,
		"escaped": 0,
		"motion_scale": 1.0,
	}.duplicate(true)


func tick(state: Dictionary, delta_ms: float, bounds: Vector2) -> Dictionary:
	var playfield := _safe_bounds(bounds)
	var next := _canonical_state(state)
	var elapsed := _bounded_delta(delta_ms)

	_update_reload_in_place(next, elapsed)
	_move_ducks_in_place(next, elapsed * float(next.motion_scale), playfield)
	next.spawn_ms = float(next.spawn_ms) - elapsed
	while float(next.spawn_ms) <= 0.0 and next.ducks.size() < MAX_DUCKS:
		_spawn_duck_in_place(next, playfield)
		next.spawn_ms = float(next.spawn_ms) + _spawn_delay(next)
	return next.duplicate(true)


func shoot(state: Dictionary, point: Vector2) -> Dictionary:
	var next := _canonical_state(state)
	var result := {
		"state": next.duplicate(true),
		"accepted": false,
		"hit": false,
		"points": 0,
		"duck_id": -1,
	}
	if not _finite_vector(point) or int(next.shells) <= 0 or float(next.reload_ms) > 0.0:
		return result.duplicate(true)

	next.shells = int(next.shells) - 1
	var hit_index := -1
	var hit_distance := INF
	var hit_id := -1
	for index in range(next.ducks.size()):
		var duck: Dictionary = next.ducks[index]
		var distance := point.distance_squared_to(duck.position)
		var radius := float(duck.radius)
		if distance <= radius * radius and (distance < hit_distance or (is_equal_approx(distance, hit_distance) and int(duck.id) < hit_id)):
			hit_index = index
			hit_distance = distance
			hit_id = int(duck.id)

	var awarded := 0
	if hit_index >= 0:
		var target: Dictionary = next.ducks[hit_index]
		awarded = int(target.value) + mini(int(next.combo), 5) * 5
		next.score = mini(int(next.score) + awarded, 1_000_000_000)
		next.combo = mini(int(next.combo) + 1, 99)
		next.ducks.remove_at(hit_index)
	else:
		next.combo = 0
	if int(next.shells) == 0:
		next.reload_ms = RELOAD_MS

	result.state = next.duplicate(true)
	result.accepted = true
	result.hit = hit_index >= 0
	result.points = awarded
	result.duck_id = hit_id
	return result.duplicate(true)


func summary(state: Dictionary) -> Dictionary:
	var snapshot := _canonical_state(state)
	return {
		"score": int(snapshot.score),
		"combo": int(snapshot.combo),
		"shells": int(snapshot.shells),
		"reload_ms": float(snapshot.reload_ms),
		"target_count": snapshot.ducks.size(),
		"escaped": int(snapshot.escaped),
	}.duplicate(true)


func _update_reload_in_place(state: Dictionary, elapsed: float) -> void:
	if int(state.shells) > 0:
		state.reload_ms = 0.0
		return
	if float(state.reload_ms) <= 0.0:
		state.reload_ms = RELOAD_MS
	state.reload_ms = maxf(0.0, float(state.reload_ms) - elapsed)
	if float(state.reload_ms) <= 0.0:
		state.shells = MAGAZINE_SIZE
		state.reload_ms = 0.0


func _move_ducks_in_place(state: Dictionary, elapsed: float, bounds: Vector2) -> void:
	var survivors: Array = []
	var broke_combo := false
	for duck_value in state.ducks:
		var duck: Dictionary = duck_value.duplicate(true)
		duck.position = duck.position + duck.velocity * (elapsed / 1000.0)
		duck.wing_phase = fposmod(float(duck.wing_phase) + elapsed * 0.004, 1.0)
		var escaped_left: bool = duck.velocity.x < 0.0 and duck.position.x < -float(duck.radius)
		var escaped_right: bool = duck.velocity.x > 0.0 and duck.position.x > bounds.x + float(duck.radius)
		if escaped_left or escaped_right:
			state.escaped = int(state.escaped) + 1
			broke_combo = true
		else:
			survivors.append(duck)
	state.ducks = survivors
	if broke_combo:
		state.combo = 0


func _spawn_duck_in_place(state: Dictionary, bounds: Vector2) -> void:
	var radius := 18.0 + _random_unit(state) * 16.0
	var from_left := _next_random(state) % 2 == 0
	var speed := 110.0 + _random_unit(state) * 150.0
	var y := bounds.y * (0.16 + _random_unit(state) * 0.68)
	var direction := 1.0 if from_left else -1.0
	var position := Vector2(-radius - 2.0 if from_left else bounds.x + radius + 2.0, y)
	var values := [10, 15, 20]
	state.ducks.append({
		"id": int(state.next_duck_id),
		"position": position,
		"radius": radius,
		"velocity": Vector2(speed * direction, 0.0),
		"facing": int(direction),
		"wing_phase": _random_unit(state),
		"value": values[_next_random(state) % values.size()],
	})
	state.next_duck_id = int(state.next_duck_id) + 1


func _spawn_delay(state: Dictionary) -> float:
	return 320.0 + _random_unit(state) * 300.0


func _canonical_state(source: Dictionary) -> Dictionary:
	var seed := _normal_seed(_safe_int(source.get("seed", 1), 1, -RNG_MODULUS, RNG_MODULUS))
	var rng := _normal_seed(_safe_int(source.get("rng", seed), seed, -RNG_MODULUS, RNG_MODULUS))
	var ducks := _copy_ducks(source.get("ducks", []))
	var next_id := _safe_int(source.get("next_duck_id", 1), 1, 1, 1_000_000_000)
	for duck in ducks:
		next_id = maxi(next_id, int(duck.id) + 1)
	var shells := _safe_int(source.get("shells", MAGAZINE_SIZE), MAGAZINE_SIZE, 0, MAGAZINE_SIZE)
	return {
		"seed": seed,
		"rng": rng,
		"next_duck_id": next_id,
		"ducks": ducks,
		"spawn_ms": _safe_float(source.get("spawn_ms", 0.0), 0.0, -MAX_TICK_MS, 10_000.0),
		"score": _safe_int(source.get("score", 0), 0, 0, 1_000_000_000),
		"combo": _safe_int(source.get("combo", 0), 0, 0, 99),
		"shells": shells,
		"reload_ms": 0.0 if shells > 0 else _safe_float(source.get("reload_ms", RELOAD_MS), RELOAD_MS, 0.0, RELOAD_MS),
		"escaped": _safe_int(source.get("escaped", 0), 0, 0, 1_000_000_000),
		"motion_scale": _safe_float(source.get("motion_scale", 1.0), 1.0, 0.25, 1.0),

	}


func _copy_ducks(value: Variant) -> Array:
	var copied: Array = []
	var seen := {}
	if not value is Array:
		return copied
	for raw_value in value:
		if copied.size() >= MAX_DUCKS or not raw_value is Dictionary:
			continue
		var raw: Dictionary = raw_value
		var position_value: Variant = raw.get("position", Vector2.ZERO)
		var velocity_value: Variant = raw.get("velocity", Vector2.ZERO)
		if not position_value is Vector2 or not velocity_value is Vector2:
			continue
		var position: Vector2 = position_value
		var velocity: Vector2 = velocity_value
		if not _finite_vector(position) or not _finite_vector(velocity):
			continue
		var id := _safe_int(raw.get("id", -1), -1, 1, 1_000_000_000)
		if id < 1 or seen.has(id):
			continue
		seen[id] = true
		copied.append({
			"id": id,
			"position": Vector2(clampf(position.x, -100_000.0, 100_000.0), clampf(position.y, -100_000.0, 100_000.0)),
			"radius": _safe_float(raw.get("radius", 24.0), 24.0, 8.0, 64.0),
			"velocity": Vector2(clampf(velocity.x, -1_000.0, 1_000.0), clampf(velocity.y, -1_000.0, 1_000.0)),
			"facing": -1 if velocity.x < 0.0 else 1,
			"wing_phase": fposmod(_safe_float(raw.get("wing_phase", 0.0), 0.0, -100_000.0, 100_000.0), 1.0),
			"value": _safe_int(raw.get("value", 10), 10, 5, 100),
		})
	return copied


func _safe_bounds(bounds: Vector2) -> Vector2:
	if not _finite_vector(bounds):
		return DEFAULT_BOUNDS
	return Vector2(clampf(bounds.x, 64.0, 8192.0), clampf(bounds.y, 64.0, 8192.0))


func _bounded_delta(value: float) -> float:
	if is_nan(value) or is_inf(value):
		return 0.0
	return clampf(value, 0.0, MAX_TICK_MS)


func _safe_float(value: Variant, fallback: float, minimum: float, maximum: float) -> float:
	if not (value is float or value is int):
		return fallback
	var number := float(value)
	if is_nan(number) or is_inf(number):
		return fallback
	return clampf(number, minimum, maximum)


func _safe_int(value: Variant, fallback: int, minimum: int, maximum: int) -> int:
	if not (value is float or value is int):
		return fallback
	var number := float(value)
	if is_nan(number) or is_inf(number):
		return fallback
	return clampi(int(number), minimum, maximum)


func _finite_vector(value: Vector2) -> bool:
	return not is_nan(value.x) and not is_inf(value.x) and not is_nan(value.y) and not is_inf(value.y)


func _normal_seed(value: int) -> int:
	var normalized := value % RNG_MODULUS
	if normalized <= 0:
		normalized += RNG_MODULUS - 1
	return normalized


func _next_random(state: Dictionary) -> int:
	var value := (int(state.rng) * RNG_MULTIPLIER) % RNG_MODULUS
	if value <= 0:
		value = 1
	state.rng = value
	return value


func _random_unit(state: Dictionary) -> float:
	return float(_next_random(state)) / float(RNG_MODULUS)
