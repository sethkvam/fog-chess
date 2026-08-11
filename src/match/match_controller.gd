class_name MatchController
extends RefCounted

const CLOCK_EPSILON_MS := 0.000001

var engine = preload("res://src/core/chess_engine.gd").new()
var fog = preload("res://src/core/fog_visibility.gd").new()
var filter = preload("res://src/core/filtered_view.gd").new()

var match_id := ""
var phase := "lobby"
var players: Dictionary = {}
var board_state: Dictionary = {}
var clocks := {"w": 0, "b": 0}
var _clock_remaining_ms := {"w": 0.0, "b": 0.0}
var base_ms := 0
var increment_ms := 0
var disconnect_grace_ms := 30000
var disconnected_remaining: Dictionary = {}
var last_sequence: Dictionary = {}
var seen_actions: Dictionary = {}
var events: Array[Dictionary] = []
var draw_offer := ""
var rematch_requests: Dictionary = {}
var result := {"type": "", "winner": "", "reason": ""}
var host_player_id := ""


func configure(host_id: String, guest_id: String, options: Dictionary = {}) -> void:
	host_player_id = host_id
	match_id = "fog-%d" % Time.get_ticks_usec()
	base_ms = int(options.get("base_ms", 0))
	increment_ms = int(options.get("increment_ms", 0))
	disconnect_grace_ms = int(options.get("disconnect_grace_ms", 30000))
	var white_player := str(options.get("white_player", host_id))
	if white_player == "random":
		white_player = host_id if randi() % 2 == 0 else guest_id
	if white_player != host_id and white_player != guest_id:
		white_player = host_id
	var black_player := guest_id if white_player == host_id else host_id
	players = {
		host_id: {"color": "w" if white_player == host_id else "b", "ready": false, "connected": true, "name": str(options.get("host_name", "White" if white_player == host_id else "Black"))},
		guest_id: {"color": "b" if black_player == guest_id else "w", "ready": false, "connected": true, "name": str(options.get("guest_name", "Black" if black_player == guest_id else "White"))}
	}
	last_sequence = {host_id: 0, guest_id: 0}
	seen_actions = {host_id: {}, guest_id: {}}
	_reset_board()


func handle_action(player_id: String, message: Dictionary) -> Dictionary:
	if not players.has(player_id):
		return _error("unauthorized", "Request rejected")
	if int(message.get("v", 0)) != 1:
		return _error("version", "Request rejected")
	var supplied_match := str(message.get("match_id", ""))
	if supplied_match != match_id:
		return _error("match", "Request rejected")
	var sequence := int(message.get("sequence", -1))
	var last := int(last_sequence[player_id])
	if sequence <= last:
		return _error("duplicate", "Request rejected")
	if sequence != last + 1:
		return _error("out_of_order", "Request rejected")
	var action_id := str(message.get("action_id", ""))
	if action_id.is_empty() or seen_actions[player_id].has(action_id):
		return _error("duplicate", "Request rejected")
	last_sequence[player_id] = sequence
	seen_actions[player_id][action_id] = true

	var type := str(message.get("type", ""))
	var payload: Dictionary = message.get("payload", {})
	match type:
		"ready":
			return _ready(player_id)
		"move":
			return _move(player_id, payload)
		"offer_draw":
			return _offer_draw(player_id)
		"accept_draw":
			return _respond_draw(player_id, true)
		"decline_draw":
			return _respond_draw(player_id, false)
		"resign":
			return _resign(player_id)
		"rematch":
			return _rematch(player_id)
		_:
			return _error("unknown", "Request rejected")


func tick(delta_ms: float) -> bool:
	if phase != "active":
		return false
	var elapsed_ms := maxf(0.0, delta_ms)
	var had_active_timer := base_ms > 0 or not disconnected_remaining.is_empty()
	var active_color: String = board_state.turn
	var terminal_at := elapsed_ms + CLOCK_EPSILON_MS
	var terminal_kind := ""
	var terminal_player := ""
	if base_ms > 0 and float(_clock_remaining_ms[active_color]) <= elapsed_ms + CLOCK_EPSILON_MS:
		terminal_at = maxf(0.0, float(_clock_remaining_ms[active_color]))
		terminal_kind = "clock"
	for player_id in disconnected_remaining:
		var remaining := float(disconnected_remaining[player_id])
		# Clock wins an exactly simultaneous tie; otherwise the earlier deadline
		# ends the match even when one delayed frame spans both conditions.
		if remaining <= elapsed_ms + CLOCK_EPSILON_MS and (terminal_kind.is_empty() or remaining < terminal_at - CLOCK_EPSILON_MS):
			terminal_at = maxf(0.0, remaining)
			terminal_kind = "disconnect"
			terminal_player = player_id
	var advanced_ms := elapsed_ms if terminal_kind.is_empty() else terminal_at
	if base_ms > 0:
		_clock_remaining_ms[active_color] = maxf(0.0, float(_clock_remaining_ms[active_color]) - advanced_ms)
		if float(_clock_remaining_ms[active_color]) <= CLOCK_EPSILON_MS:
			_clock_remaining_ms[active_color] = 0.0
		_sync_public_clock(active_color)
	for player_id in disconnected_remaining:
		disconnected_remaining[player_id] = maxf(0.0, float(disconnected_remaining[player_id]) - advanced_ms)
	if terminal_kind == "clock":
		_end_timeout(active_color)
	elif terminal_kind == "disconnect":
		var loser_color: String = players[terminal_player].color
		var reason := "host_disconnect" if terminal_player == host_player_id else "disconnect"
		_end({"type": "win", "winner": engine.opposite(loser_color), "reason": reason})
	return (had_active_timer and advanced_ms > 0.0) or not terminal_kind.is_empty()


func disconnect_player(player_id: String) -> void:
	if not players.has(player_id):
		return
	players[player_id].connected = false
	if phase == "active":
		disconnected_remaining[player_id] = float(disconnect_grace_ms)


func reconnect_player(player_id: String) -> bool:
	if not players.has(player_id) or not disconnected_remaining.has(player_id):
		return false
	players[player_id].connected = true
	disconnected_remaining.erase(player_id)
	return true


func view_for(player_id: String) -> Dictionary:
	if not players.has(player_id):
		return {}
	var public_players := {}
	for id in players:
		public_players[id] = {
			"color": players[id].color,
			"ready": players[id].ready,
			"connected": players[id].connected,
			"name": players[id].name
		}
	var metadata := {
		"match_id": match_id,
		"phase": phase,
		"players": public_players,
		"clocks": clocks,
		"result": result,
		"draw_offer": draw_offer,
		"events": events,
		"connection": "reconnecting" if not players[player_id].connected else "connected"
	}
	return filter.for_player(board_state, players[player_id].color, metadata)


func presentable_moves(player_id: String, origin: int) -> Array[int]:
	return filter.presentation_candidates(view_for(player_id), origin)


func player_for_color(color: String) -> String:
	for player_id in players:
		if players[player_id].color == color:
			return player_id
	return ""


func _ready(player_id: String) -> Dictionary:
	if phase != "lobby":
		return _error("phase", "Request rejected")
	players[player_id].ready = true
	var all_ready := players.size() == 2
	for id in players:
		all_ready = all_ready and bool(players[id].ready)
	if all_ready:
		phase = "active"
		_reset_clocks()
	return {"ok": true, "code": "ready"}


func _move(player_id: String, payload: Dictionary) -> Dictionary:
	if phase != "active" or players[player_id].color != board_state.turn:
		return _error("illegal", "Move rejected")
	var before := board_state
	var applied: Dictionary = engine.apply_move(board_state, payload)
	if not applied.ok:
		return _error("illegal", "Move rejected")
	var moving_color: String = before.turn
	var event: Dictionary = applied.event.duplicate(true)
	event.visible_before = {"w": _visible_array(before, "w"), "b": _visible_array(before, "b")}
	board_state = applied.state
	event.visible_after = {"w": _visible_array(board_state, "w"), "b": _visible_array(board_state, "b")}
	events.append(event)
	if base_ms > 0:
		_clock_remaining_ms[moving_color] = float(_clock_remaining_ms[moving_color]) + float(increment_ms)
		_sync_public_clock(moving_color)
	if applied.outcome.type != "active":
		_end(applied.outcome)
	draw_offer = ""
	return {"ok": true, "code": "moved", "event": event.duplicate(true)}


func _offer_draw(player_id: String) -> Dictionary:
	if phase != "active" or not draw_offer.is_empty():
		return _error("phase", "Request rejected")
	draw_offer = player_id
	return {"ok": true, "code": "draw_offered"}


func _respond_draw(player_id: String, accept: bool) -> Dictionary:
	if phase != "active" or draw_offer.is_empty() or draw_offer == player_id:
		return _error("phase", "Request rejected")
	if accept:
		_end({"type": "draw", "winner": "", "reason": "agreement"})
	else:
		draw_offer = ""
	return {"ok": true, "code": "draw_accepted" if accept else "draw_declined"}


func _resign(player_id: String) -> Dictionary:
	if phase != "active":
		return _error("phase", "Request rejected")
	_end({"type": "win", "winner": engine.opposite(players[player_id].color), "reason": "resignation"})
	return {"ok": true, "code": "resigned"}


func _rematch(player_id: String) -> Dictionary:
	if phase != "ended":
		return _error("phase", "Request rejected")
	rematch_requests[player_id] = true
	if rematch_requests.size() == players.size():
		for id in players:
			players[id].ready = false
			players[id].connected = true
		_reset_board()
	return {"ok": true, "code": "rematch_requested"}


func _reset_board() -> void:
	board_state = engine.new_game()
	phase = "lobby"
	_reset_clocks()
	events.clear()
	draw_offer = ""
	rematch_requests.clear()
	disconnected_remaining.clear()
	result = {"type": "", "winner": "", "reason": ""}


func _end(final_result: Dictionary) -> void:
	phase = "ended"
	result = final_result.duplicate(true)
	board_state.result = result.duplicate(true)
	disconnected_remaining.clear()


func _end_timeout(flagging_color: String) -> void:
	var winner := engine.opposite(flagging_color)
	if engine.has_mating_material(board_state, winner):
		_end({"type": "win", "winner": winner, "reason": "timeout"})
	else:
		_end({"type": "draw", "winner": "", "reason": "timeout"})


func _reset_clocks() -> void:
	_clock_remaining_ms = {"w": float(base_ms), "b": float(base_ms)}
	clocks = {"w": base_ms, "b": base_ms}


func _sync_public_clock(color: String) -> void:
	clocks[color] = maxi(0, int(ceil(float(_clock_remaining_ms[color]) - CLOCK_EPSILON_MS)))


func _visible_array(state: Dictionary, color: String) -> Array[int]:
	var result_array: Array[int] = []
	for square in fog.visible_squares(state, color):
		result_array.append(int(square))
	result_array.sort()
	return result_array


func _error(code: String, message: String) -> Dictionary:
	return {"ok": false, "code": code, "error": message}
