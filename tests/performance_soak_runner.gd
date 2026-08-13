extends SceneTree

const DEFAULT_GAMES := 24
const DEFAULT_MAX_PLIES := 120
const DEFAULT_MIN_MOVES_PER_SECOND := 35.0
const DEFAULT_MAX_MEMORY_GROWTH_MIB := 24.0

var engine
var MatchControllerScript
var failures: Array[String] = []


func _init() -> void:
	engine = load("res://src/core/chess_engine.gd").new()
	MatchControllerScript = load("res://src/match/match_controller.gd")
	var games := _env_positive_int("FOG_SOAK_GAMES", DEFAULT_GAMES)
	var max_plies := _env_positive_int("FOG_SOAK_MAX_PLIES", DEFAULT_MAX_PLIES)
	var minimum_rate := _env_positive_float("FOG_SOAK_MIN_MOVES_PER_SEC", DEFAULT_MIN_MOVES_PER_SECOND)
	var maximum_growth_mib := _env_positive_float("FOG_SOAK_MAX_MEMORY_GROWTH_MIB", DEFAULT_MAX_MEMORY_GROWTH_MIB)

	# Warm engine caches before sampling so the delta focuses on retained state,
	# not one-time class/resource initialization.
	_run_game(0, mini(max_plies, 24))
	var memory_before := float(Performance.get_monitor(Performance.MEMORY_STATIC))
	var objects_before := int(Performance.get_monitor(Performance.OBJECT_COUNT))
	var started_usec := Time.get_ticks_usec()
	var move_count := 0
	var terminal_games := 0
	for game_index in range(games):
		var result := _run_game(game_index + 1, max_plies)
		move_count += int(result.moves)
		terminal_games += 1 if bool(result.terminal) else 0
	var elapsed_seconds := maxf(0.000001, float(Time.get_ticks_usec() - started_usec) / 1000000.0)
	var memory_after := float(Performance.get_monitor(Performance.MEMORY_STATIC))
	var objects_after := int(Performance.get_monitor(Performance.OBJECT_COUNT))
	var moves_per_second := float(move_count) / elapsed_seconds
	var memory_growth_mib := maxf(0.0, memory_after - memory_before) / (1024.0 * 1024.0)
	var object_growth := objects_after - objects_before

	print("PERFORMANCE_SOAK_METRIC: elapsed_seconds=%.3f moves_per_second=%.1f memory_growth_mib=%.2f object_growth=%d terminal_games=%d" % [elapsed_seconds, moves_per_second, memory_growth_mib, object_growth, terminal_games])
	if move_count < games:
		failures.append("only %d moves completed across %d games" % [move_count, games])
	if moves_per_second < minimum_rate:
		failures.append("%.1f moves/s is below the %.1f moves/s local regression floor" % [moves_per_second, minimum_rate])
	if memory_growth_mib > maximum_growth_mib:
		failures.append("%.2f MiB retained growth exceeds the %.2f MiB ceiling" % [memory_growth_mib, maximum_growth_mib])
	# This runner allocates RefCounted dictionaries only; retained engine object
	# growth is therefore expected to stay effectively flat.
	if object_growth > 8:
		failures.append("retained object count grew by %d (ceiling: 8)" % object_growth)

	if failures.is_empty():
		print("PERFORMANCE_SOAK_PASS: %d games, %d moves" % [games, move_count])
		quit(0)
		return
	for failure in failures:
		push_error("PERFORMANCE_SOAK_FAIL: " + failure)
	print("PERFORMANCE_SOAK_FAIL: %d checks failed" % failures.size())
	quit(1)


func _run_game(game_index: int, max_plies: int) -> Dictionary:
	var controller = MatchControllerScript.new()
	var host_id := "soak-host-%d" % game_index
	var guest_id := "soak-guest-%d" % game_index
	controller.configure(host_id, guest_id, {"base_ms": 600000, "increment_ms": 5000})
	var sequences := {host_id: 1, guest_id: 1}
	controller.handle_action(host_id, _action(controller.match_id, 1, "ready-%d-h" % game_index, "ready"))
	controller.handle_action(guest_id, _action(controller.match_id, 1, "ready-%d-g" % game_index, "ready"))
	var move_count := 0
	for ply in range(max_plies):
		if controller.phase != "active":
			break
		var moves: Array[Dictionary] = engine.legal_moves(controller.board_state)
		if moves.is_empty():
			break
		# A deterministic walk exercises captures, promotions, history growth,
		# repetition checks, fog-adjacent position identity, and outcome logic.
		var selected_index := (game_index * 37 + ply * 53 + int(controller.board_state.fullmove) * 11 + moves.size()) % moves.size()
		var player_id: String = controller.player_for_color(str(controller.board_state.turn))
		sequences[player_id] = int(sequences[player_id]) + 1
		var response: Dictionary = controller.handle_action(player_id, _action(controller.match_id, int(sequences[player_id]), "soak-%d-%d" % [game_index, ply], "move", moves[selected_index]))
		if not bool(response.get("ok", false)):
			failures.append("generated legal move failed in game %d ply %d: %s" % [game_index, ply, response])
			break
		controller.tick(6.944444)
		var host_view: Dictionary = controller.view_for(host_id)
		var guest_view: Dictionary = controller.view_for(guest_id)
		if host_view.is_empty() or guest_view.is_empty():
			failures.append("filtered player view disappeared in game %d ply %d" % [game_index, ply])
			break
		if not host_view.get("clocks", {}).get("w", 0) is int or not guest_view.get("clocks", {}).get("b", 0) is int:
			failures.append("public clocks lost integer precision contract in game %d ply %d" % [game_index, ply])
			break
		move_count += 1
	return {"moves": move_count, "terminal": controller.phase == "ended"}


func _action(match_id: String, sequence: int, action_id: String, type: String, payload: Dictionary = {}) -> Dictionary:
	return {
		"v": 2,
		"match_id": match_id,
		"sequence": sequence,
		"action_id": action_id,
		"type": type,
		"payload": payload,
	}


func _env_positive_int(name: String, fallback: int) -> int:
	var value := OS.get_environment(name)
	if value.is_empty():
		return fallback
	if not value.is_valid_int() or int(value) <= 0:
		push_warning("%s must be a positive integer; using %d" % [name, fallback])
		return fallback
	return int(value)


func _env_positive_float(name: String, fallback: float) -> float:
	var value := OS.get_environment(name)
	if value.is_empty():
		return fallback
	if not value.is_valid_float() or float(value) <= 0.0:
		push_warning("%s must be a positive number; using %.2f" % [name, fallback])
		return fallback
	return float(value)
