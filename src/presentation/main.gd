extends Node

var BoardViewScript = preload("res://src/presentation/board_view.gd")
var CameraControllerScript = preload("res://src/presentation/camera_controller.gd")
var HudScript = preload("res://src/ui/game_hud.gd")
var NetworkSessionScript = preload("res://src/network/network_session.gd")
var FilteredViewScript = preload("res://src/core/filtered_view.gd")
var ChessEngineScript = preload("res://src/core/chess_engine.gd")
var AudioScript = preload("res://src/presentation/audio_manager.gd")

var board_view
var camera_controller
var hud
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
	hud = HudScript.new()
	add_child(hud)
	hud.build()
	_connect_hud()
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
	hud.invite_friend.connect(session.invite_friend)
	hud.ready_pressed.connect(session.ready)
	hud.action_pressed.connect(func(type: String): session.send_action(type))
	hud.promotion_chosen.connect(_on_promotion_chosen)
	hud.promotion_cancelled.connect(_on_promotion_cancelled)
	hud.leave_requested.connect(_return_to_menu)
	hud.reduced_motion_changed.connect(func(enabled: bool):
		reduced_motion = enabled
		camera_controller.reduced_motion = enabled
		if not session.current_view.is_empty():
			board_view.set_view(session.current_view, enabled)
	)
	hud.flip_requested.connect(camera_controller.flip_board)


func _return_to_menu() -> void:
	# Tear down transport/lobby state before rebuilding the local preview so no
	# queued network callback can repopulate a view after the player leaves.
	session.leave_match()
	selected_square = -1
	candidates.clear()
	pending_promotion = {"from": -1, "to": -1}
	move_pending = false
	observed_history_size = 0
	last_board_signature = ""
	last_view_color = ""
	board_view.cancel_drag()
	board_view.clear_highlights()
	board_view.clear_keyboard_focus()
	camera_controller.orient_for_color("w")
	board_view.orient_coordinates("w")
	_show_preview()
	hud.set_board_focus_description("")
	hud.show_menu()


func _show_preview() -> void:
	var engine = ChessEngineScript.new()
	var preview: Dictionary = filtered.for_player(engine.new_game(), "w", {"phase": "preview"})
	board_view.set_view(preview)
	last_board_signature = _view_signature(preview)


func _handle_launch_arguments() -> void:
	var args := OS.get_cmdline_args()
	for user_arg in OS.get_cmdline_user_args():
		if not args.has(user_arg):
			args.append(user_arg)
	if args.has("--local-host"):
		var response: Dictionary = session.host_local_pair({"base_ms": 10 * 60 * 1000, "increment_ms": 5000}, true)
		if response.ok:
			hud.enter_game()
	elif args.has("--hotseat"):
		session.start_hotseat({"base_ms": 10 * 60 * 1000, "increment_ms": 5000})
	elif args.has("--local-client"):
		var response: Dictionary = session.join_local_pair(true)
		if response.ok:
			hud.enter_game()
	else:
		for index in range(args.size() - 1):
			if args[index] == "+connect_lobby" and str(args[index + 1]).is_valid_int():
				session.join_steam_lobby(int(args[index + 1]))
				hud.enter_game()
				break


func _on_view_updated(view: Dictionary) -> void:
	var next_color := str(view.get("color", ""))
	var color_changed := not last_view_color.is_empty() and next_color != last_view_color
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
	if session.mode == "hotseat" and color_changed and view.get("phase", "") == "active":
		hud.show_handoff(next_color)
	elif view.get("phase", "") != "active" and hud.is_handoff_visible():
		hud.reveal_handoff()
	last_view_color = next_color


func _on_square_pressed(square: int) -> void:
	if not _can_interact() or move_pending:
		return
	var view: Dictionary = session.current_view
	var code := _piece_at(view, square)
	if not code.is_empty() and code[0] == view.color:
		_select_piece(square)
		board_view.begin_piece_drag(square)


func _on_square_clicked(square: int) -> void:
	if not _can_interact() or move_pending:
		return
	var view: Dictionary = session.current_view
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
	if square < 0 or session.current_view.is_empty():
		hud.set_board_focus_description("")
		return
	var view: Dictionary = session.current_view
	var square_name := str(ChessEngineScript.new().square_name(square)).to_upper()
	var piece_code := _piece_at(view, square)
	var description := "%s, fogged square" % square_name
	if view.get("visible_squares", []).has(square):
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
	if hud.in_menu or hud.has_blocking_dialog() or int(pending_promotion.get("from", -1)) >= 0 or session.current_view.is_empty():
		return false
	var view: Dictionary = session.current_view
	if view.get("phase", "") != "active" or view.get("turn", "") != view.get("color", ""):
		return false
	return true


func _select_piece(square: int) -> void:
	var view: Dictionary = session.current_view
	if selected_square != square:
		audio.play_ui()
	selected_square = square
	candidates = filtered.presentation_candidates(view, square)
	board_view.set_highlights(selected_square, candidates)


func _attempt_destination(square: int) -> bool:
	if selected_square < 0:
		return false
	var view: Dictionary = session.current_view
	var selected_code := _piece_at(view, selected_square)
	var pawn_diagonal_attempt := false
	if selected_code.ends_with("P"):
		var direction := 1 if view.color == "w" else -1
		pawn_diagonal_attempt = abs(square % 8 - selected_square % 8) == 1 and square / 8 - selected_square / 8 == direction
	if not candidates.has(square) and not pawn_diagonal_attempt:
		return false
	if selected_code.ends_with("P") and square / 8 in [0, 7]:
		pending_promotion = {"from": selected_square, "to": square}
		hud.request_promotion()
		return true
	_submit_move(selected_square, square, "Q")
	return true


func _on_promotion_chosen(piece: String) -> void:
	_submit_move(int(pending_promotion.from), int(pending_promotion.to), piece)
	pending_promotion = {"from": -1, "to": -1}


func _on_promotion_cancelled() -> void:
	pending_promotion = {"from": -1, "to": -1}
	board_view.cancel_drag()
	if selected_square >= 0:
		board_view.set_highlights(selected_square, candidates)


func _submit_move(from_square: int, to_square: int, promotion: String) -> void:
	move_pending = true
	session.send_action("move", {"from": from_square, "to": to_square, "promotion": promotion})


func _piece_at(view: Dictionary, square: int) -> String:
	for piece in view.get("pieces", []):
		if int(piece.square) == square:
			return str(piece.code)
	return ""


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
		view.get("visible_squares", []), view.get("pieces", []), view.get("result", {})
	])
