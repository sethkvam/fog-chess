extends Node

const TEST_SETTINGS_PATH := "/private/tmp/fog-playtest-settings.cfg"

var MainScript = preload("res://src/presentation/main.gd")
var EngineScript = preload("res://src/core/chess_engine.gd")
var failures: Array[String] = []
var assertions := 0
var main
var engine


func _ready() -> void:
	engine = EngineScript.new()
	main = MainScript.new()
	main.settings_path_override = TEST_SETTINGS_PATH
	main.suppress_first_match_explanation = true
	add_child(main)
	await get_tree().process_frame
	_test_standard_board_orientation()
	_test_initial_hotseat_privacy()
	_test_hotseat_draw_handoff()
	_test_same_color_rematch_handoff()
	_test_clock_terminal_view_is_immediate()
	_test_promotion_blocks_board_input()
	_test_clock_refresh_preserves_selection()
	_test_keyboard_focus_description()
	await _test_pointer_input_routes_to_board()
	_test_spectator_integration()
	await _test_remote_waiting_game_lifecycle()
	await _test_return_to_menu()
	_finish()


func _test_standard_board_orientation() -> void:
	var camera: Camera3D = main.camera_controller.camera
	var a1_screen := camera.unproject_position(main.board_view._square_position(engine.square("a1")))
	var h1_screen := camera.unproject_position(main.board_view._square_position(engine.square("h1")))
	_check(a1_screen.x < h1_screen.x, "white-side camera shows files A through H from left to right")


func _test_initial_hotseat_privacy() -> void:
	var preview_signature: String = main._view_signature(main.board_view.current_view)
	var previous_turn_text: String = main.hud.turn_label.text
	main.session.start_hotseat({"base_ms": 10 * 60 * 1000, "white_player": "guest"})
	_check(main.session.current_view.get("color", "") == "w", "hot-seat authority prepares White's initial filtered view")
	_check(main.hud.is_handoff_visible(), "initial hot-seat entry is concealed before the first reveal")
	_check(not main.hud.game_ui.visible and not main.hud.menu_panel.visible, "concealment removes underlying status and controls from visual and accessibility navigation")
	_check(main._view_signature(main.board_view.current_view) == preview_signature, "initial concealed entry does not render the incoming filtered board")
	_check(main.hud.turn_label.text == previous_turn_text, "initial concealed entry does not announce incoming turn status")
	_check(main.pending_handoff_view.get("color", "") == "w", "initial concealment queues the correct receiving player")
	main.queue_hotseat_view(main.session.current_view)
	_check(main.hud.is_handoff_visible() and main.pending_handoff_view.get("color", "") == "w", "refreshing a concealed view leaves the handoff state stable")
	main.hud.reveal_handoff()
	_check(not main.hud.is_handoff_visible(), "explicit initial reveal opens the receiving player's board")
	_check(main.hud.game_ui.visible and not main.hud.menu_panel.visible, "reveal restores only the receiving player's game UI")
	_check(main.presented_view.get("color", "") == "w" and main.presented_view.get("phase", "") == "active", "initial reveal applies the queued active view")
	main.hud.reveal_handoff()
	_check(not main.hud.is_handoff_visible() and main.pending_handoff_view.is_empty(), "repeated reveal is idempotent")
	main.session.start_hotseat({"base_ms": 0, "white_player": "random"})
	_check(main.hud.is_handoff_visible(), "random color assignment starts concealed")
	_check(main.session.controller.players.host.color != main.session.controller.players.guest.color, "random assignment gives opposite colors")
	_check(main.pending_handoff_view.get("color", "") == "w", "random assignment still queues only the side-to-move view")
	main.hud.reveal_handoff()


func _test_hotseat_draw_handoff() -> void:
	main.session.start_hotseat({"base_ms": 10 * 60 * 1000})
	_check(main.session.current_view.get("color", "") == "w", "hot-seat starts on White's filtered view")
	_check(main.hud.is_handoff_visible(), "a new hot-seat match re-enters through the privacy boundary")
	main.hud.reveal_handoff()
	main.reduced_motion = true
	main.camera_controller.reduced_motion = true
	var visible_turn_text: String = main.hud.turn_label.text
	var visible_board_signature: String = main._view_signature(main.board_view.current_view)
	main.session.send_action("offer_draw")
	_check(main.session.current_view.get("color", "") == "b", "draw offer hands the filtered view to the opponent")
	_check(main.hud.has_method("is_handoff_visible") and main.hud.call("is_handoff_visible"), "hot-seat conceals the next player's filtered board until reveal")
	_check(main.hud.turn_label.text == visible_turn_text, "concealed draw response does not announce the incoming status")
	_check(main._view_signature(main.board_view.current_view) == visible_board_signature, "concealed draw response does not render the incoming board")
	var camera: Camera3D = main.camera_controller.camera
	var h8_screen := camera.unproject_position(main.board_view._square_position(engine.square("h8")))
	var a8_screen := camera.unproject_position(main.board_view._square_position(engine.square("a8")))
	_check(h8_screen.x > a8_screen.x, "concealed draw response retains the previous player's orientation")
	main.hud.reveal_handoff()
	_check(not main.hud.is_handoff_visible(), "revealing a handoff returns control to the board")
	h8_screen = camera.unproject_position(main.board_view._square_position(engine.square("h8")))
	a8_screen = camera.unproject_position(main.board_view._square_position(engine.square("a8")))
	_check(h8_screen.x < a8_screen.x, "Black's hot-seat view is oriented only after reveal")
	_check(main.hud.accept_draw_button.visible and main.hud.decline_draw_button.visible, "opponent sees draw response controls only after reveal")
	main.session.send_action("accept_draw")
	_check(main.session.controller.phase == "ended", "hot-seat opponent can accept a draw")
	_check(main.session.controller.result.get("reason", "") == "agreement", "accepted hot-seat draw records agreement")
	main.session.send_action("rematch")
	_check(main.session.controller.phase == "active", "hot-seat rematch starts without an unreachable second ready click")
	_check(main.hud.is_handoff_visible(), "hot-seat rematch starts behind a fresh privacy handoff")
	main.hud.reveal_handoff()


func _test_same_color_rematch_handoff() -> void:
	main.session.start_hotseat({"base_ms": 0, "white_player": "host"})
	main.hud.reveal_handoff()
	_check(main.presented_view.get("color", "") == "w", "White is revealed for same-color rematch setup")
	main.session.send_action("resign")
	_check(main.presented_view.get("phase", "") == "ended" and main.presented_view.get("color", "") == "w", "resigning player retains the ended view")
	main.session.send_action("rematch")
	_check(main.session.controller.phase == "active" and main.hud.is_handoff_visible(), "same-color rematch still requires a reveal")
	_check(main.presented_view.get("phase", "") == "ended", "same-color rematch does not expose its active view early")
	main.hud.reveal_handoff()
	_check(main.presented_view.get("phase", "") == "active" and main.presented_view.get("color", "") == "w", "same-color rematch applies after reveal")


func _test_clock_terminal_view_is_immediate() -> void:
	main.session.start_hotseat({"base_ms": 1000, "white_player": "host"})
	main.hud.reveal_handoff()
	main.session.controller._clock_remaining_ms.w = 10.0
	main.session.controller.clocks.w = 10
	main.session.clock_broadcast_accumulator = 0.0
	main.session._process(0.02)
	_check(main.session.controller.phase == "ended", "sub-snapshot clock expiry ends authoritatively")
	_check(main.presented_view.get("phase", "") == "ended" and main.presented_view.get("result", {}).get("reason", "") == "timeout", "terminal clock view publishes immediately without waiting for another active tick")


func _test_promotion_blocks_board_input() -> void:
	main.session.start_hotseat({"base_ms": 0})
	main.hud.reveal_handoff()
	main.pending_promotion = {"from": engine.square("a7"), "to": engine.square("a8")}
	main.hud.request_promotion()
	_check(not main._can_interact(), "promotion choice blocks conflicting board input")
	var focus_owner := get_viewport().gui_get_focus_owner()
	_check(focus_owner is Button and focus_owner.text == "Queen", "promotion choice moves keyboard focus to a named piece button")
	var gamepad_cancel := InputEventAction.new()
	gamepad_cancel.action = "board_nav_cancel"
	gamepad_cancel.pressed = true
	main.hud._unhandled_input(gamepad_cancel)
	_check(int(main.pending_promotion.get("from", -1)) == -1 and main._can_interact(), "promotion can be cancelled with keyboard or gamepad B without submitting a move")


func _test_clock_refresh_preserves_selection() -> void:
	main.pending_promotion = {"from": -1, "to": -1}
	main.session.start_hotseat({"base_ms": 10 * 60 * 1000})
	main.hud.reveal_handoff()
	main._select_piece(engine.square("e2"))
	main.session.controller.tick(1200)
	main.session._emit_hotseat_view()
	_check(main.hud.white_clock.text == "WHITE  09:58", "clock-only snapshots refresh the HUD")
	_check(main.selected_square == engine.square("e2"), "clock-only snapshots preserve the selected piece")


func _test_keyboard_focus_description() -> void:
	main.session.start_hotseat({"base_ms": 10 * 60 * 1000})
	main.hud.reveal_handoff()
	main.board_view._set_keyboard_focus(engine.square("e2"))
	_check(main.hud.board_focus_live.text.contains("E2, White pawn"), "keyboard focus announces a fog-safe square and visible piece")
	main._select_piece(engine.square("e2"))
	main.board_view._set_keyboard_focus(engine.square("e3"))
	_check(main.hud.board_focus_live.text.contains("valid destination"), "keyboard focus announces highlighted legal destinations")


func _test_pointer_input_routes_to_board() -> void:
	main.session.start_hotseat({"base_ms": 10 * 60 * 1000})
	main.hud.reveal_handoff()
	main.selected_square = -1
	main.candidates.clear()
	main.board_view.clear_highlights()
	await get_tree().physics_frame
	var e2: int = engine.square("e2")
	var screen_position: Vector2 = main.camera_controller.camera.unproject_position(main.board_view._square_position(e2) + Vector3(0, 0.2, 0))
	_check(main.hud.game_ui.mouse_filter == Control.MOUSE_FILTER_IGNORE, "transparent full-viewport HUD background passes pointer input through to the board")
	var press := _mouse_button(screen_position, true)
	main.board_view._unhandled_input(press)
	await get_tree().process_frame
	_check(main.selected_square == e2 and not main.candidates.is_empty(), "viewport pointer press reaches the board and selects a movable surface piece")
	var release := _mouse_button(screen_position, false)
	main.board_view._unhandled_input(release)
	await get_tree().process_frame


func _mouse_button(position: Vector2, pressed: bool) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.position = position
	event.global_position = position
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	return event


func _key(keycode: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.pressed = true
	event.keycode = keycode
	return event


func _test_spectator_integration() -> void:
	main.session.start_hotseat({"base_ms": 10 * 60 * 1000})
	var spectator_snapshot: Dictionary = main.session.controller.spectator_view()
	spectator_snapshot.spectator_count = 1
	main._on_view_updated(spectator_snapshot)
	_check(main.spectator_view.is_visible(), "spectator snapshot opens the opaque side-by-side presentation")
	_check(not main.hud.game_ui.visible and not main.hud.menu_panel.visible, "spectator mode removes player controls and menu from visual and accessibility navigation")
	_check(main.presented_view.is_empty() and not main._can_interact(), "spectator mode keeps player interaction state empty")
	_check(main.spectator_view.piece_at("w", engine.square("e1")) == "wK", "spectator integration renders the White filtered perspective")
	_check(main.spectator_view.piece_at("b", engine.square("e8")) == "bK", "spectator integration renders the Black filtered perspective")
	main.spectator_view.main_menu_button.pressed.emit()
	_check(main.session.mode == "idle" and not main.spectator_view.is_visible(), "spectator Main menu tears down the session and clears its snapshots")
	_check(main.hud.in_menu and main.hud.menu_panel.visible, "leaving spectator mode restores the safe mode-selection menu")


func _test_remote_waiting_game_lifecycle() -> void:
	main.session.start_hotseat({"base_ms": 10 * 60 * 1000})
	main.hud.reveal_handoff()
	var waiting_view: Dictionary = main.presented_view.duplicate(true)
	waiting_view.turn = "b"
	main._apply_presented_view(waiting_view)
	_check(not main.hud.duck_break_button.visible, "hot-seat never offers the waiting game on the active shared device")
	main.session.mode = "enet_host"
	main.session.controller.board_state.turn = "b"
	main._apply_presented_view(waiting_view)
	_check(main.hud.duck_break_button.visible, "remote player receives Duck Break only while waiting for the opponent")
	_check(not main.hud.is_duck_break_visible(), "waiting eligibility shows only the entry button and never auto-opens Duck Break")
	main._apply_presented_view(waiting_view)
	_check(not main.hud.is_duck_break_visible(), "repeated waiting-state updates never auto-open Duck Break")
	_check(not waiting_view.has("duck_break") and not main.session.current_view.has("duck_break"), "waiting game state is absent from filtered and network player views")
	var authority_before := JSON.stringify({
		"phase": main.session.controller.phase,
		"board": main.session.controller.board_state,
		"dungeon": main.session.controller.dungeon_state,
		"deathmatch": main.session.controller.deathmatch_state,
		"events": main.session.controller.events,
		"result": main.session.controller.result,
		"sequences": main.session.local_sequences,
	})
	var waiting_color := str(waiting_view.get("color", "w"))
	var active_color := str(waiting_view.get("turn", "b"))
	var waiting_clock_before := int(main.session.controller.clocks[waiting_color])
	var active_clock_before := int(main.session.controller.clocks[active_color])
	main.hud.duck_break_button.pressed.emit()
	main.session._process(0.03)
	await get_tree().process_frame
	_check(main.hud.is_duck_break_visible() and main.hud.has_blocking_dialog(), "explicit entry-button activation opens Duck Break and blocks chessboard interaction")
	main.hud.duck_break.close_button.pressed.emit()
	await get_tree().process_frame
	_check(not main.hud.is_duck_break_visible() and main.hud.duck_break_button.visible and not main.hud.has_blocking_dialog(), "Back to board voluntarily leaves Duck Break while keeping re-entry available")
	main.hud.duck_break_button.pressed.emit()
	await get_tree().process_frame
	_check(main.hud.is_duck_break_visible(), "waiting player may explicitly re-enter after leaving")
	main.hud.duck_break._process(0.25)
	main.hud.duck_break._input(_key(KEY_SPACE))
	var authority_after := JSON.stringify({
		"phase": main.session.controller.phase,
		"board": main.session.controller.board_state,
		"dungeon": main.session.controller.dungeon_state,
		"deathmatch": main.session.controller.deathmatch_state,
		"events": main.session.controller.events,
		"result": main.session.controller.result,
		"sequences": main.session.local_sequences,
	})
	_check(authority_after == authority_before, "playing the local waiting game does not mutate board authority, history, result, or outbound action sequence")
	_check(int(main.session.controller.clocks[waiting_color]) == waiting_clock_before and int(main.session.controller.clocks[active_color]) < active_clock_before, "the waiting player's clock stays fixed while the active opponent's clock continues under Duck Break")
	var camera_rotation_before: float = main.camera_controller.rotation.y
	var camera_distance_before: float = main.camera_controller.distance
	main.camera_controller._unhandled_input(_key(KEY_F))
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	main.camera_controller._unhandled_input(wheel)
	_check(is_equal_approx(main.camera_controller.rotation.y, camera_rotation_before) and is_equal_approx(main.camera_controller.distance, camera_distance_before), "Duck Break blocks board-camera flip and zoom shortcuts")
	var duel_view: Dictionary = waiting_view.duplicate(true)
	duel_view.deathmatch = {"active": true}
	main._apply_presented_view(duel_view)
	_check(not main.hud.duck_break_button.visible and not main.hud.is_duck_break_visible(), "deathmatch participation preempts the waiting game")
	var own_turn_view: Dictionary = waiting_view.duplicate(true)
	own_turn_view.turn = "w"
	main._apply_presented_view(own_turn_view)
	_check(not main.hud.duck_break_button.visible and not main.hud.is_duck_break_visible(), "local turn arrival closes and removes the waiting game immediately")
	_check(main._can_interact(), "chessboard interaction resumes when the local turn arrives")
	main._apply_presented_view(waiting_view)
	main.hud.duck_break_button.pressed.emit()
	var ended_view: Dictionary = waiting_view.duplicate(true)
	ended_view.phase = "ended"
	main._apply_presented_view(ended_view)
	_check(not main.hud.duck_break_button.visible and not main.hud.is_duck_break_visible(), "match completion closes and removes the waiting game")
	main._apply_presented_view(waiting_view)
	main.hud.duck_break_button.pressed.emit()
	main._return_to_menu()
	_check(main.session.mode == "idle" and not main.hud.is_duck_break_visible(), "session leave closes Duck Break and resets remote eligibility")



func _test_return_to_menu() -> void:
	main.session.start_hotseat({"base_ms": 0})
	_check(main.hud.is_handoff_visible(), "return-to-menu test starts with a pending concealed view")
	main.pending_promotion = {"from": engine.square("a7"), "to": engine.square("a8")}
	main.move_pending = true
	main.hud.leave_requested.emit()
	await get_tree().process_frame
	_check(main.session.mode == "idle" and main.session.current_view.is_empty(), "confirmed Main menu tears down the active session")
	_check(main.hud.in_menu and main.hud.menu_panel.visible, "confirmed Main menu returns to mode selection")
	_check(main.board_view.current_view.get("phase", "") == "preview", "returning to menu restores the safe preview board")
	_check(main.selected_square == -1 and main.candidates.is_empty() and not main.move_pending, "returning to menu clears pending board interaction")
	_check(main.pending_handoff_view.is_empty(), "returning to menu discards the unrevealed filtered view")
	_check(not main.hud.is_handoff_visible() and not main.hud.has_blocking_dialog(), "returning to menu clears blocking overlays")
	_check(get_viewport().gui_get_focus_owner() == main.hud.menu_focus_target, "returning to menu focuses its primary action")
	main._return_to_menu()
	_check(main.session.mode == "idle" and main.hud.in_menu, "return-to-menu integration remains safe when repeated")
	main.hud.enter_game()
	main.session.steam_join_request_handled.emit({"ok": false, "error": "Invitation is no longer available."})
	_check(not main.hud.in_menu and main.hud.toast_label.text.contains("no longer available"), "failed in-app Steam invitation remains visible without changing the active screen")
	main._on_session_recovery({"lobby_label": "Not in a match · lobby join failed", "message": "Steam could not join the lobby."})
	_check(main.hud.in_menu and main.board_view.current_view.get("phase", "") == "preview", "asynchronous Steam failure restores the safe menu preview")
	_check(main.hud.menu_notice_label.visible and main.hud.menu_notice_label.text.contains("could not join"), "asynchronous Steam failure presents a recoverable menu error")


func _check(condition: bool, label: String) -> void:
	assertions += 1
	if not condition:
		failures.append(label)


func _finish() -> void:
	if failures.is_empty():
		print("PLAYTEST_PASS: %d assertions" % assertions)
	else:
		for failure in failures:
			push_error("PLAYTEST_FAIL: " + failure)
		print("PLAYTEST_FAIL: %d of %d assertions" % [failures.size(), assertions])
	main.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	if FileAccess.file_exists(TEST_SETTINGS_PATH):
		DirAccess.remove_absolute(TEST_SETTINGS_PATH)
	# Give the audio thread one short cycle to release any generated WAV playback
	# stopped during Main/FogAudio teardown before the engine exits.
	await get_tree().create_timer(0.05).timeout
	get_tree().quit(0 if failures.is_empty() else 1)
