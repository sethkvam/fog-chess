extends Node

var BoardViewScript = preload("res://src/presentation/board_view.gd")
var CameraControllerScript = preload("res://src/presentation/camera_controller.gd")
var HudScript = preload("res://src/ui/game_hud.gd")
var SpectatorDualViewScript = preload("res://src/ui/spectator_dual_view.gd")
var NetworkSessionScript = preload("res://src/network/network_session.gd")
var FilteredViewScript = preload("res://src/core/filtered_view.gd")
var ChessEngineScript = preload("res://src/core/chess_engine.gd")
var AudioScript = preload("res://src/presentation/audio_manager.gd")

var board_view
var camera_controller
var hud
var spectator_view
var session
var filtered
var selected_square := -1
var candidates: Array[int] = []
var pending_promotion := {"from": -1, "to": -1}
var reduced_motion := false
var audio
var observed_history_size := 0
var last_board_signature := ""
var move_pending := false
var last_view_color := ""
var presented_view: Dictionary = {}
var pending_handoff_view: Dictionary = {}
var settings_path_override := ""
var suppress_first_match_explanation := false
var preferred_floors := {"w": "surface", "b": "surface"}
var observed_dungeon_counts := {"w": 0, "b": 0}

const DUCK_BREAK_REMOTE_MODES := ["enet_host", "enet_client", "steam_host", "steam_client"]


func _ready() -> void:
	_create_environment()
	camera_controller = CameraControllerScript.new()
	add_child(camera_controller)
	var camera: Camera3D = camera_controller.setup()
	board_view = BoardViewScript.new()
	add_child(board_view)
	board_view.setup(camera)
	board_view.square_pressed.connect(_on_square_pressed)
	board_view.square_clicked.connect(_on_square_clicked)
	board_view.piece_dropped.connect(_on_piece_dropped)
	board_view.keyboard_focus_changed.connect(_on_board_keyboard_focus_changed)
	filtered = FilteredViewScript.new()
	audio = AudioScript.new()
	add_child(audio)
	session = NetworkSessionScript.new()
	add_child(session)
	session.view_updated.connect(_on_view_updated)
	session.notice.connect(_on_notice)
	session.lobby_changed.connect(_on_lobby_changed)
	session.recovery_available.connect(_on_session_recovery)
	session.steam_join_request_handled.connect(_on_steam_join_request_handled)
	hud = HudScript.new()
	hud.name = "HUD"
	add_child(hud)
	hud.build(settings_path_override, suppress_first_match_explanation)
	spectator_view = SpectatorDualViewScript.new()
	add_child(spectator_view)
	spectator_view.build()
	spectator_view.leave_requested.connect(_return_to_menu)
	_connect_hud()
	reduced_motion = hud.reduced_motion
	camera_controller.reduced_motion = reduced_motion
	_show_preview()
	_handle_launch_arguments()


func _create_environment() -> void:
	var world_environment := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#07101b")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#8fb2c8")
	environment.ambient_light_energy = 0.42
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	world_environment.environment = environment
	add_child(world_environment)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-54, -28, 0)
	key.light_color = Color("#ffe2b0")
	key.light_energy = 1.35
	key.shadow_enabled = true
	add_child(key)
	var fill := OmniLight3D.new()
	fill.position = Vector3(-3, 5, -2)
	fill.light_color = Color("#4aa7c7")
	fill.light_energy = 3.0
	fill.omni_range = 13.0
	add_child(fill)


func _connect_hud() -> void:
	hud.play_local.connect(func(options: Dictionary):
		last_view_color = ""
		session.start_hotseat(options)
	)
	hud.host_local.connect(func(options: Dictionary):
		last_view_color = ""
		var response: Dictionary = session.host_local_pair(options)
		if response.ok:
			hud.enter_game()
		else:
			hud.show_notice(response.error)
	)
	hud.join_local.connect(func():
		last_view_color = ""
		var response: Dictionary = session.join_local_pair()
		if response.ok:
			hud.enter_game()
		else:
			hud.show_notice(response.error)
	)
	hud.host_steam.connect(func(options: Dictionary):
		last_view_color = ""
		var response: Dictionary = session.host_steam(options)
		if response.ok:
			hud.enter_game()
		else:
			hud.show_notice(response.error)
	)
	hud.join_steam.connect(func(lobby_id: int):
		last_view_color = ""
		var response: Dictionary = session.join_steam_lobby(lobby_id)
		if response.ok:
			hud.enter_game()
		else:
			hud.show_notice(response.error)
	)
	hud.spectate_steam.connect(func(lobby_id: int):
		last_view_color = ""
		var response: Dictionary = session.join_steam_lobby(lobby_id, "spectator")
		if response.ok:
			hud.enter_game()
		else:
			hud.show_notice(response.error)
	)
	hud.invite_friend.connect(session.invite_friend)
	hud.ready_pressed.connect(session.ready)
	hud.action_pressed.connect(func(type: String): session.send_action(type))
	hud.promotion_chosen.connect(_on_promotion_chosen)
	hud.promotion_cancelled.connect(_on_promotion_cancelled)
	hud.leave_requested.connect(_return_to_menu)
	hud.handoff_revealed.connect(_on_handoff_revealed)
	hud.descend_requested.connect(_on_descend_requested)
	hud.floor_toggle_requested.connect(_on_floor_toggle_requested)
	hud.ascend_requested.connect(_on_ascend_requested)
	hud.deathmatch_strike_requested.connect(func(): session.send_action("deathmatch_strike"))
	hud.reduced_motion_changed.connect(func(enabled: bool):
		reduced_motion = enabled
		camera_controller.reduced_motion = enabled
		if not presented_view.is_empty():
			board_view.set_view(presented_view, enabled)
	)
	hud.flip_requested.connect(camera_controller.flip_board)


func _return_to_menu() -> void:
	# Tear down transport/lobby state before rebuilding the local preview so no
	# queued network callback can repopulate a view after the player leaves.
	session.leave_match()
	_reset_presentation_to_menu()


func _reset_presentation_to_menu() -> void:
	selected_square = -1
	candidates.clear()
	pending_promotion = {"from": -1, "to": -1}
	move_pending = false
	observed_history_size = 0
	last_board_signature = ""
	last_view_color = ""
	presented_view = {}
	pending_handoff_view = {}
	preferred_floors = {"w": "surface", "b": "surface"}
	observed_dungeon_counts = {"w": 0, "b": 0}
	if spectator_view != null:
		spectator_view.reset()
	board_view.cancel_drag()
	board_view.clear_highlights()
	board_view.clear_keyboard_focus()
	camera_controller.orient_for_color("w")
	board_view.orient_coordinates("w")
	_show_preview()
	hud.set_board_focus_description("")
	hud.set_duck_break_available(false)
	hud.reset_duck_break()
	hud.show_menu()


func _on_session_recovery(state: Dictionary) -> void:
	_reset_presentation_to_menu()
	hud.set_lobby_label(str(state.get("lobby_label", "Not in a match")))
	hud.show_notice(str(state.get("message", "The connection could not be completed.")))


func _on_steam_join_request_handled(result: Dictionary) -> void:
	if result.get("ok", false):
		hud.enter_game()
	else:
		hud.show_notice(str(result.get("error", "The Steam invitation could not be opened.")))


func _show_preview() -> void:
	var engine = ChessEngineScript.new()
	var preview: Dictionary = filtered.for_player(engine.new_game(), "w", {"phase": "preview"})
	board_view.set_view(preview, reduced_motion)
	presented_view = preview.duplicate(true)
	last_board_signature = _view_signature(preview)


func _handle_launch_arguments() -> void:
	var args := OS.get_cmdline_args()
	for user_arg in OS.get_cmdline_user_args():
		if not args.has(user_arg):
			args.append(user_arg)
	var local_port := _launch_local_port(args)
	if args.has("--local-host"):
		var response: Dictionary = session.host_local_pair({"base_ms": 10 * 60 * 1000, "increment_ms": 5000, "local_port": local_port}, true)
		if response.ok:
			print("LOCAL_PAIR_READY port=%d" % local_port)
			hud.enter_game()
		else:
			hud.show_notice(response.error)
	elif args.has("--hotseat"):
		session.start_hotseat({"base_ms": 10 * 60 * 1000, "increment_ms": 5000})
	elif args.has("--local-client"):
		var response: Dictionary = session.join_local_pair(true, {"local_port": local_port})
		if response.ok:
			hud.enter_game()
		else:
			hud.show_notice(response.error)
	else:
		for index in range(args.size() - 1):
			if args[index] != "+connect_lobby":
				continue
			if not str(args[index + 1]).is_valid_int():
				hud.show_notice("Steam lobby ID is invalid.")
				break
			var response: Dictionary = session.join_steam_lobby(int(args[index + 1]))
			if response.ok:
				hud.enter_game()
			else:
				hud.show_notice(response.error)
			break


func _launch_local_port(args: PackedStringArray) -> int:
	for argument in args:
		if argument.begins_with("--local-port="):
			var value := argument.trim_prefix("--local-port=")
			return int(value) if value.is_valid_int() else 0
	return session.LOCAL_PORT


func _on_view_updated(view: Dictionary) -> void:
	if view.is_empty():
		return
	if str(view.get("role", "")) == "spectator":
		_apply_spectator_view(view)
		return
	if spectator_view != null:
		spectator_view.hide_spectator()
	hud.set_spectator_mode(false)
	if session.mode == "hotseat" and _hotseat_view_requires_handoff(view):
		queue_hotseat_view(view)
		return
	_apply_presented_view(view)


func _apply_spectator_view(view: Dictionary) -> void:
	selected_square = -1
	candidates.clear()
	move_pending = false
	pending_promotion = {"from": -1, "to": -1}
	presented_view = {}
	pending_handoff_view = {}
	board_view.cancel_drag()
	board_view.clear_highlights()
	board_view.clear_keyboard_focus()
	hud.set_duck_break_available(false)
	hud.set_board_focus_description("")
	hud.set_spectator_mode(true)
	spectator_view.update_snapshot(view)


func _hotseat_view_requires_handoff(view: Dictionary) -> bool:
	if not pending_handoff_view.is_empty() or hud.is_handoff_visible():
		return true
	if view.get("phase", "") != "active":
		return false
	if str(view.get("match_id", "")) != str(presented_view.get("match_id", "")):
		return true
	if presented_view.get("phase", "") != "active":
		return true
	return str(view.get("color", "")) != str(presented_view.get("color", ""))


func queue_hotseat_view(view: Dictionary) -> void:
	var was_concealed: bool = not pending_handoff_view.is_empty() or hud.is_handoff_visible()
	pending_handoff_view = view.duplicate(true)
	selected_square = -1
	candidates.clear()
	move_pending = false
	board_view.cancel_drag()
	board_view.clear_highlights()
	board_view.clear_keyboard_focus()
	hud.set_board_focus_description("")
	hud.set_duck_break_available(false)
	if not was_concealed:
		hud.show_handoff(str(view.get("color", "w")))
		if hud.handoff_cues_enabled():
			audio.play_handoff()


func _on_handoff_revealed() -> void:
	if pending_handoff_view.is_empty():
		hud.complete_handoff_reveal()
		return
	var revealed_view := pending_handoff_view.duplicate(true)
	pending_handoff_view = {}
	_apply_presented_view(revealed_view)
	hud.complete_handoff_reveal()


func _apply_presented_view(view: Dictionary) -> void:
	view = view.duplicate(true)
	var previous_match_id := str(presented_view.get("match_id", ""))
	var next_match_id := str(view.get("match_id", ""))
	if not next_match_id.is_empty() and next_match_id != previous_match_id:
		hud.reset_duck_break()
	var next_color := str(view.get("color", "w"))
	var dungeon: Dictionary = view.get("dungeon", {})
	var own_count := int(dungeon.get("own_count", 0))
	if own_count > int(observed_dungeon_counts.get(next_color, 0)):
		preferred_floors[next_color] = "dungeon"
	observed_dungeon_counts[next_color] = own_count
	if not bool(dungeon.get("open", false)):
		preferred_floors[next_color] = "surface"
	elif str(preferred_floors.get(next_color, "")) not in ["surface", "dungeon"]:
		preferred_floors[next_color] = str(dungeon.get("active_floor", "surface"))
	dungeon.active_floor = str(preferred_floors[next_color])
	view.dungeon = dungeon
	if next_color != last_view_color:
		camera_controller.orient_for_color(next_color)
		board_view.orient_coordinates(next_color)
	var history_size: int = view.get("history", []).size()
	if history_size < observed_history_size:
		observed_history_size = 0
	if history_size > observed_history_size:
		audio.play_move()
	observed_history_size = history_size
	var board_signature := _view_signature(view)
	if board_signature != last_board_signature:
		move_pending = false
		selected_square = -1
		candidates.clear()
		board_view.clear_highlights()
		board_view.set_view(view, reduced_motion)
		last_board_signature = board_signature
	hud.update_view(view)
	presented_view = view.duplicate(true)
	_refresh_dungeon_action_availability()
	_refresh_duck_break_availability()
	last_view_color = next_color


func _on_square_pressed(square: int) -> void:
	if not _can_interact() or move_pending:
		return
	var view: Dictionary = presented_view
	var code := _piece_at(view, square)
	if not code.is_empty() and code[0] == view.color:
		_select_piece(square)
		board_view.begin_piece_drag(square)


func _on_square_clicked(square: int) -> void:
	if not _can_interact() or move_pending:
		return
	var view: Dictionary = presented_view
	var code := _piece_at(view, square)
	if not code.is_empty() and code[0] == view.color:
		if selected_square != square:
			_select_piece(square)
		return
	_attempt_destination(square)


func _on_piece_dropped(from_square: int, to_square: int) -> void:
	if not _can_interact() or move_pending:
		board_view.cancel_drag()
		return
	if selected_square != from_square:
		_select_piece(from_square)
	if to_square < 0 or not _attempt_destination(to_square):
		board_view.cancel_drag()


func _on_board_keyboard_focus_changed(square: int) -> void:
	if square < 0 or presented_view.is_empty():
		hud.set_board_focus_description("")
		return
	var view: Dictionary = presented_view
	var square_name := str(ChessEngineScript.new().square_name(square)).to_upper()
	var piece_code := _piece_at(view, square)
	var active_visible: Array = view.get("dungeon", {}).get("visible_squares", []) if _active_floor() == "dungeon" else view.get("visible_squares", [])
	var description := "%s, fogged square" % square_name
	if active_visible.has(square):
		description = "%s, empty square" % square_name
	if not piece_code.is_empty():
		var color_name := "White" if piece_code[0] == "w" else "Black"
		var piece_names := {"K": "king", "Q": "queen", "R": "rook", "B": "bishop", "N": "knight", "P": "pawn"}
		description = "%s, %s %s" % [square_name, color_name, piece_names.get(piece_code.substr(1, 1), "piece")]
	if square == selected_square:
		description += ", selected"
	elif candidates.has(square):
		description += ", valid destination"
	hud.set_board_focus_description(description + ".")


func _can_interact() -> bool:
	if hud.in_menu or hud.has_blocking_dialog() or int(pending_promotion.get("from", -1)) >= 0 or presented_view.is_empty():
		return false
	var view: Dictionary = presented_view
	if view.get("phase", "") != "active" or view.get("turn", "") != view.get("color", ""):
		return false
	return true


func _select_piece(square: int) -> void:
	var view: Dictionary = presented_view
	if selected_square != square:
		audio.play_ui()
	selected_square = square
	candidates = filtered.presentation_candidates(view, square)
	board_view.set_highlights(selected_square, candidates)
	_refresh_dungeon_action_availability()


func _attempt_destination(square: int) -> bool:
	if selected_square < 0:
		return false
	var view: Dictionary = presented_view
	var selected_code := _piece_at(view, selected_square)
	var pawn_diagonal_attempt := false
	if selected_code.ends_with("P"):
		var direction := 1 if view.color == "w" else -1
		pawn_diagonal_attempt = abs(square % 8 - selected_square % 8) == 1 and square / 8 - selected_square / 8 == direction
	if not candidates.has(square) and not pawn_diagonal_attempt:
		return false
	if selected_code.ends_with("P") and square / 8 in [0, 7]:
		pending_promotion = {
			"from": selected_square,
			"to": square,
			"action": "dungeon_move" if _active_floor() == "dungeon" else "move"
		}
		hud.request_promotion()
		return true
	if _active_floor() == "dungeon":
		_submit_action("dungeon_move", {"from": selected_square, "to": square, "promotion": "Q"})
	else:
		_submit_move(selected_square, square, "Q")
	return true


func _on_promotion_chosen(piece: String) -> void:
	if str(pending_promotion.get("action", "move")) == "dungeon_move":
		_submit_action("dungeon_move", {"from": int(pending_promotion.from), "to": int(pending_promotion.to), "promotion": piece})
	else:
		_submit_move(int(pending_promotion.from), int(pending_promotion.to), piece)
	pending_promotion = {"from": -1, "to": -1}


func _on_promotion_cancelled() -> void:
	pending_promotion = {"from": -1, "to": -1}
	board_view.cancel_drag()
	if selected_square >= 0:
		board_view.set_highlights(selected_square, candidates)


func _submit_move(from_square: int, to_square: int, promotion: String) -> void:
	_submit_action("move", {"from": from_square, "to": to_square, "promotion": promotion})


func _submit_action(type: String, payload: Dictionary) -> void:
	move_pending = true
	session.send_action(type, payload)


func _piece_at(view: Dictionary, square: int) -> String:
	var visible_pieces: Array = view.get("dungeon", {}).get("pieces", []) if str(view.get("dungeon", {}).get("active_floor", "surface")) == "dungeon" else view.get("pieces", [])
	for piece in visible_pieces:
		if int(piece.square) == square:
			return str(piece.code)
	return ""


func _active_floor() -> String:
	return str(presented_view.get("dungeon", {}).get("active_floor", "surface"))


func _on_descend_requested() -> void:
	if not _can_interact() or move_pending or _active_floor() != "surface" or selected_square < 0:
		return
	var code := _piece_at(presented_view, selected_square)
	if code.is_empty() or code[0] != str(presented_view.get("color", "")):
		return
	_submit_action("descend", {"from": selected_square})


func _on_ascend_requested() -> void:
	if not _can_interact() or move_pending or _active_floor() != "dungeon" or selected_square < 0:
		return
	if not presented_view.get("dungeon", {}).get("can_ascend_squares", []).has(selected_square):
		return
	_submit_action("ascend", {"to": selected_square})


func _on_floor_toggle_requested() -> void:
	if presented_view.is_empty() or not bool(presented_view.get("dungeon", {}).get("open", false)):
		return
	var color := str(presented_view.get("color", "w"))
	preferred_floors[color] = "surface" if _active_floor() == "dungeon" else "dungeon"
	selected_square = -1
	candidates.clear()
	board_view.cancel_drag()
	board_view.clear_highlights()
	var switched := presented_view.duplicate(true)
	switched.dungeon.active_floor = str(preferred_floors[color])
	presented_view = switched
	board_view.set_view(switched, reduced_motion)
	hud.update_view(switched)
	_refresh_dungeon_action_availability()


func _refresh_dungeon_action_availability() -> void:
	if hud == null:
		return
	var selected_code := _piece_at(presented_view, selected_square) if selected_square >= 0 else ""
	var own_selected := not selected_code.is_empty() and selected_code[0] == str(presented_view.get("color", ""))
	hud.set_descend_selection_available(_active_floor() == "surface" and own_selected)
	if hud.has_method("set_ascend_selection_available"):
		hud.set_ascend_selection_available(_active_floor() == "dungeon" and presented_view.get("dungeon", {}).get("can_ascend_squares", []).has(selected_square))


func _refresh_duck_break_availability() -> void:
	if hud == null:
		return
	var deathmatch = presented_view.get("deathmatch", {})
	var deathmatch_active := deathmatch is Dictionary and bool(deathmatch.get("active", false))
	var available: bool = (
		session.mode in DUCK_BREAK_REMOTE_MODES
		and presented_view.get("phase", "") == "active"
		and presented_view.get("turn", "") != presented_view.get("color", "")
		and not deathmatch_active
	)
	hud.set_duck_break_available(available)


func _on_notice(message: String) -> void:
	if move_pending:
		move_pending = false
		board_view.cancel_drag()
		if selected_square >= 0:
			board_view.set_highlights(selected_square, candidates)
	hud.show_notice(message)


func _on_lobby_changed(label: String) -> void:
	hud.set_lobby_label(label)


func _view_signature(view: Dictionary) -> String:
	return JSON.stringify([
		view.get("phase", ""), view.get("color", ""), view.get("turn", ""),
		view.get("visible_squares", []), view.get("pieces", []), view.get("dungeon", {}), view.get("result", {})
	])
