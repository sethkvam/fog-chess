class_name MatchController
extends RefCounted

const CLOCK_EPSILON_MS := 0.000001
const PROTOCOL_VERSION := 3

var engine = preload("res://src/core/chess_engine.gd").new()
var fog = preload("res://src/core/fog_visibility.gd").new()
var filter = preload("res://src/core/filtered_view.gd").new()
var dungeon_rules = preload("res://src/core/dungeon_rules.gd").new()
var deathmatch_rules = preload("res://src/core/deathmatch_rules.gd").new()
var adjudicator = preload("res://src/core/two_floor_adjudicator.gd").new()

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
var dungeon_state: Dictionary = {}
var deathmatch_state: Dictionary = {}
var _deathmatch_fraction_ms := 0.0
var _pending_free_zeroing := {"w": false, "b": false}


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
	if int(message.get("v", 0)) != PROTOCOL_VERSION:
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
		"descend":
			return _descend(player_id, payload)
		"dungeon_move":
			return _dungeon_move(player_id, payload)
		"ascend":
			return _ascend(player_id, payload)
		"deathmatch_strike":
			return _deathmatch_strike(player_id)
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
	if bool(deathmatch_state.get("active", false)):
		var total_deathmatch_ms := maxf(0.0, delta_ms) + _deathmatch_fraction_ms
		var whole_deathmatch_ms := int(floor(total_deathmatch_ms))
		_deathmatch_fraction_ms = total_deathmatch_ms - float(whole_deathmatch_ms)
		deathmatch_state = deathmatch_rules.tick(deathmatch_state, whole_deathmatch_ms)
		if not bool(deathmatch_state.get("active", false)):
			_resolve_deathmatch()
		return true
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
	if bool(deathmatch_state.get("active", false)):
		deathmatch_state = deathmatch_rules.cancel(deathmatch_state, "disconnect")
		_resolve_deathmatch()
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
	var adjudication := _adjudication()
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
		"connection": "reconnecting" if not players[player_id].connected else "connected",
		"dungeon_state": dungeon_state,
		"deathmatch": deathmatch_rules.projection(deathmatch_state, players[player_id].color),
		"in_check": bool(adjudication.checks[players[player_id].color].combined)
	}
	return filter.for_player(board_state, players[player_id].color, metadata)


## Builds the spectator payload from the same disclosure seam used for players.
## There is deliberately no authoritative observer view: each subtree must stay
## byte-for-byte equivalent to what that color's player can receive.
func spectator_view() -> Dictionary:
	var white_player := player_for_color("w")
	var black_player := player_for_color("b")
	if white_player.is_empty() or black_player.is_empty():
		return {}
	return {
		"role": "spectator",
		"match_id": match_id,
		"phase": phase,
		"turn": str(board_state.get("turn", "")),
		"result": result.duplicate(true),
		"perspectives": {
			"w": view_for(white_player),
			"b": view_for(black_player)
		}
	}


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
	if not _can_take_board_action(player_id) or not bool(_adjudication().permitted_move_floors.surface):
		return _error("illegal", "Move rejected")
	var before := board_state
	var applied: Dictionary = engine.apply_move(board_state, payload)
	if not applied.ok:
		return _error("illegal", "Move rejected")
	var moving_color: String = before.turn
	var candidate_board: Dictionary = applied.state
	var candidate_dungeon: Dictionary = dungeon_state.duplicate(true)
	if bool(_pending_free_zeroing.get(moving_color, false)):
		candidate_board.halfmove = 0
	# A move on either floor expires the other floor's en-passant opportunity.
	candidate_dungeon.en_passant = -1
	var candidate_adjudication := _adjudication(candidate_board, candidate_dungeon, false)
	if not candidate_board.position_history.is_empty():
		candidate_board.position_history[candidate_board.position_history.size() - 1] = candidate_adjudication.position_key
		candidate_adjudication = _adjudication(candidate_board, candidate_dungeon, false)
	var event: Dictionary = applied.event.duplicate(true)
	event.visible_before = {"w": _visible_array(before, "w"), "b": _visible_array(before, "b")}
	event.visible_after = {"w": _visible_array(candidate_board, "w"), "b": _visible_array(candidate_board, "b")}
	board_state = candidate_board
	dungeon_state = candidate_dungeon
	_pending_free_zeroing[moving_color] = false
	events.append(event)
	if base_ms > 0:
		_clock_remaining_ms[moving_color] = float(_clock_remaining_ms[moving_color]) + float(increment_ms)
		_sync_public_clock(moving_color)
	var combined_outcome: Dictionary = candidate_adjudication.outcome
	if combined_outcome.type != "active":
		_end(combined_outcome)
	draw_offer = ""
	return {"ok": true, "code": "moved", "event": event.duplicate(true)}


func _descend(player_id: String, payload: Dictionary) -> Dictionary:
	if not _can_take_board_action(player_id):
		return _error("illegal", "Move rejected")
	var color: String = players[player_id].color
	var before_board := board_state.duplicate(true)
	var result_action: Dictionary = dungeon_rules.descend(dungeon_state, board_state, color, int(payload.get("from", -1)))
	return _accept_dungeon_action(result_action, color, before_board, "descended")


func _dungeon_move(player_id: String, payload: Dictionary) -> Dictionary:
	if not _can_take_board_action(player_id) or not bool(_adjudication().permitted_move_floors.dungeon):
		return _error("illegal", "Move rejected")
	var color: String = players[player_id].color
	var before_board := board_state.duplicate(true)
	var result_action: Dictionary = dungeon_rules.move_piece(dungeon_state, color, payload)
	return _accept_dungeon_action(result_action, color, before_board, "dungeon_moved")


func _ascend(player_id: String, payload: Dictionary) -> Dictionary:
	if not _can_take_board_action(player_id):
		return _error("illegal", "Move rejected")
	var color: String = players[player_id].color
	var before_board := board_state.duplicate(true)
	var square := int(payload.get("to", -1))
	var result_action: Dictionary = dungeon_rules.ascend(dungeon_state, board_state, color, square)
	if str(result_action.get("code", "")) == "deathmatch_required":
		var action_contenders: Dictionary = result_action.get("contenders", {})
		var contenders := {
			"dungeon": str(action_contenders.get("dungeon", "")),
			"surface": str(action_contenders.get("surface", "")),
		}
		var verdict: Dictionary = adjudicator.assess_occupied_ascent(
			{"surface": board_state, "dungeon": dungeon_state},
			{"color": color, "square": square, "contenders": contenders}
		)
		if not bool(verdict.allowed):
			return _error("illegal", "Move rejected")
		var defender_id := player_for_color(engine.opposite(color))
		if defender_id.is_empty() or not bool(players[defender_id].connected):
			return _error("illegal", "Move rejected")
		var begun: Dictionary = deathmatch_rules.begin(color, str(contenders.get("dungeon", "")), str(contenders.get("surface", "")), square, hash("%s:%d:%d" % [match_id, events.size(), square]))
		if not bool(begun.get("active", false)):
			return _error("illegal", "Move rejected")
		var event := {
			"action": "deathmatch",
			"floor": "dungeon",
			"color": color,
			"piece": str(contenders.get("dungeon", "")),
			"from": square,
			"to": square,
			"captured": ""
		}
		_complete_variant_turn(color, event, before_board, board_state, dungeon_state, true)
		deathmatch_state = begun
		_deathmatch_fraction_ms = 0.0
		return {"ok": true, "code": "deathmatch_started"}
	return _accept_dungeon_action(result_action, color, before_board, "ascended")


func _deathmatch_strike(player_id: String) -> Dictionary:
	if phase != "active" or not bool(deathmatch_state.get("active", false)):
		return _error("phase", "Request rejected")
	var color: String = players[player_id].color
	var before_attempt := int(deathmatch_state.get("attempt_index", -1))
	var struck: Dictionary = deathmatch_rules.strike(deathmatch_state, color)
	if int(struck.get("attempt_index", -1)) == before_attempt:
		return _error("illegal", "Request rejected")
	deathmatch_state = struck
	# Fractions belong to the participant whose input just arrived; never carry
	# an outgoing sub-millisecond remainder into the next player's time bank.
	_deathmatch_fraction_ms = 0.0
	if not bool(deathmatch_state.get("active", false)):
		_resolve_deathmatch()
	return {"ok": true, "code": "deathmatch_struck"}


func _accept_dungeon_action(action_result: Dictionary, color: String, before_board: Dictionary, code: String) -> Dictionary:
	if not bool(action_result.get("ok", false)):
		return _error("illegal", "Move rejected")
	var candidate_board: Dictionary = action_result.get("board", board_state)
	var candidate_dungeon: Dictionary = action_result.state
	var candidate_adjudication := _adjudication(candidate_board, candidate_dungeon, false)
	if bool(candidate_adjudication.checks[color].combined):
		return _error("illegal", "Move rejected")
	var event: Dictionary = action_result.get("event", {}).duplicate(true)
	if bool(action_result.get("consumes_turn", true)):
		event = _complete_variant_turn(color, event, before_board, candidate_board, candidate_dungeon, false)
	else:
		var pending_free_zeroing := bool(_pending_free_zeroing.get(color, false))
		if str(event.get("piece", "")).ends_with("P") or not str(event.get("captured", "")).is_empty():
			pending_free_zeroing = true
		event.hidden_from_opponent = true
		board_state = candidate_board
		dungeon_state = candidate_dungeon
		_pending_free_zeroing[color] = pending_free_zeroing
		events.append(event)
		var free_action_outcome: Dictionary = candidate_adjudication.outcome
		if str(free_action_outcome.get("type", "active")) != "active":
			_end(free_action_outcome)
	draw_offer = ""
	return {"ok": true, "code": code, "event": event.duplicate(true)}


func _complete_variant_turn(color: String, event: Dictionary, before_board: Dictionary, candidate_board: Dictionary, candidate_dungeon: Dictionary, unresolved_deathmatch: bool) -> Dictionary:
	var next_board := candidate_board.duplicate(true)
	var next_dungeon := candidate_dungeon.duplicate(true)
	var next_event := event.duplicate(true)
	next_event.visible_before = {"w": _visible_array(before_board, "w"), "b": _visible_array(before_board, "b")}
	next_board.en_passant = -1
	if str(next_event.get("action", "")) != "dungeon_move":
		next_dungeon.en_passant = -1
	var piece := str(next_event.get("piece", ""))
	var captured := str(next_event.get("captured", ""))
	next_board.halfmove = 0 if bool(_pending_free_zeroing.get(color, false)) or piece.ends_with("P") or not captured.is_empty() else int(next_board.halfmove) + 1
	if color == "b":
		next_board.fullmove = int(next_board.fullmove) + 1
	next_board.turn = engine.opposite(color)
	var next_adjudication := _adjudication(next_board, next_dungeon, unresolved_deathmatch)
	next_board.position_history.append(next_adjudication.position_key)
	next_adjudication = _adjudication(next_board, next_dungeon, unresolved_deathmatch)
	next_event.visible_after = {"w": _visible_array(next_board, "w"), "b": _visible_array(next_board, "b")}
	board_state = next_board
	dungeon_state = next_dungeon
	_pending_free_zeroing[color] = false
	events.append(next_event)
	if base_ms > 0:
		_clock_remaining_ms[color] = float(_clock_remaining_ms[color]) + float(increment_ms)
		_sync_public_clock(color)
	draw_offer = ""
	var next_outcome: Dictionary = next_adjudication.outcome
	if next_outcome.type != "active":
		_end(next_outcome)
	return next_event


func _resolve_deathmatch() -> void:
	_deathmatch_fraction_ms = 0.0
	_pending_free_zeroing = {"w": false, "b": false}
	var resolution: Dictionary = deathmatch_state.get("result", {})
	var resolution_status := str(resolution.get("status", ""))
	if resolution_status == "cancelled":
		var cancelled_outcome: Dictionary = _adjudication().outcome
		if str(cancelled_outcome.get("type", "active")) != "active":
			_end(cancelled_outcome)
		return
	if resolution_status != "resolved":
		return
	var square := int(deathmatch_state.get("square", -1))
	var attacker_color := str(deathmatch_state.get("attacker_color", ""))
	var defender_color := str(deathmatch_state.get("defender_color", ""))
	var attacker_piece := str(deathmatch_state.get("attacker_piece", ""))
	var defender_piece := str(deathmatch_state.get("defender_piece", ""))
	if square < 0 or square >= 64 or dungeon_state.board[square] != attacker_piece or board_state.board[square] != defender_piece:
		return

	var candidate_board := board_state.duplicate(true)
	var candidate_dungeon := dungeon_state.duplicate(true)
	candidate_dungeon.board[square] = ""
	candidate_dungeon.en_passant = -1
	var attacker_won := str(resolution.get("winner_role", "")) == "attacker"
	if attacker_won:
		candidate_board.board[square] = attacker_piece
		_disable_surface_rook_right(candidate_board, defender_piece, square)
		if attacker_piece.ends_with("K"):
			candidate_board.sheltered_kings[attacker_color] = false
	else:
		# Defender holds the surface square; the defeated attacker is removed.
		candidate_board.board[square] = defender_piece
		if attacker_piece.ends_with("K"):
			candidate_board.sheltered_kings[attacker_color] = false
	candidate_board.halfmove = 0
	var candidate_adjudication := _adjudication(candidate_board, candidate_dungeon, false)
	if not candidate_board.position_history.is_empty():
		candidate_board.position_history[candidate_board.position_history.size() - 1] = candidate_adjudication.position_key
		candidate_adjudication = _adjudication(candidate_board, candidate_dungeon, false)
	var resolution_event := {
		"action": "deathmatch_result",
		"floor": "surface",
		"color": str(resolution.get("winner_color", "")),
		"piece": attacker_piece if attacker_won else defender_piece,
		"from": square,
		"to": square,
		"captured": defender_piece if attacker_won else attacker_piece
	}
	board_state = candidate_board
	dungeon_state = candidate_dungeon
	events.append(resolution_event)
	if (attacker_won and defender_piece.ends_with("K")) or (not attacker_won and attacker_piece.ends_with("K")):
		_end({
			"type": "win",
			"winner": attacker_color if attacker_won else defender_color,
			"reason": "deathmatch"
		})
		return
	var next_outcome: Dictionary = candidate_adjudication.outcome
	if next_outcome.type != "active":
		_end(next_outcome)


func _disable_surface_rook_right(surface: Dictionary, captured_piece: String, square: int) -> void:
	if not captured_piece.ends_with("R"):
		return
	match square:
		0: surface.castling.wQ = false
		7: surface.castling.wK = false
		56: surface.castling.bQ = false
		63: surface.castling.bK = false


func _offer_draw(player_id: String) -> Dictionary:
	if phase != "active" or bool(deathmatch_state.get("active", false)) or not draw_offer.is_empty():
		return _error("phase", "Request rejected")
	draw_offer = player_id
	return {"ok": true, "code": "draw_offered"}


func _respond_draw(player_id: String, accept: bool) -> Dictionary:
	if phase != "active" or bool(deathmatch_state.get("active", false)) or draw_offer.is_empty() or draw_offer == player_id:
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
	dungeon_state = dungeon_rules.new_state()
	deathmatch_state = deathmatch_rules.new_state()
	_deathmatch_fraction_ms = 0.0
	_pending_free_zeroing = {"w": false, "b": false}
	phase = "lobby"
	_reset_clocks()
	events.clear()
	draw_offer = ""
	rematch_requests.clear()
	disconnected_remaining.clear()
	result = {"type": "", "winner": "", "reason": ""}


func _end(final_result: Dictionary) -> void:
	if bool(deathmatch_state.get("active", false)):
		deathmatch_state = deathmatch_rules.cancel(deathmatch_state, "disconnect")
	phase = "ended"
	result = final_result.duplicate(true)
	board_state.result = result.duplicate(true)
	disconnected_remaining.clear()


func _end_timeout(flagging_color: String) -> void:
	var winner := engine.opposite(flagging_color)
	if bool(_adjudication().mating_material[winner]):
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


func deathmatch_player_color() -> String:
	return str(deathmatch_state.get("current_color", "")) if bool(deathmatch_state.get("active", false)) else ""


func _can_take_board_action(player_id: String) -> bool:
	return (
		phase == "active"
		and not bool(deathmatch_state.get("active", false))
		and players[player_id].color == board_state.turn
	)


func _adjudication(surface: Dictionary = {}, dungeon: Dictionary = {}, unresolved_deathmatch: Variant = null) -> Dictionary:
	var surface_state := board_state if surface.is_empty() else surface
	var dungeon_floor := dungeon_state if dungeon.is_empty() else dungeon
	var unresolved := bool(deathmatch_state.get("active", false)) if unresolved_deathmatch == null else bool(unresolved_deathmatch)
	return adjudicator.adjudicate(
		{"surface": surface_state, "dungeon": dungeon_floor},
		{
			"position_history": surface_state.get("position_history", []),
			"unresolved_deathmatch": unresolved,
		}
	)


func _error(code: String, message: String) -> Dictionary:
	return {"ok": false, "code": code, "error": message}
