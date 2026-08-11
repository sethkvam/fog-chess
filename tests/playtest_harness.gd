extends Node

var MainScript = preload("res://src/presentation/main.gd")
var EngineScript = preload("res://src/core/chess_engine.gd")
var failures: Array[String] = []
var assertions := 0
var main
var engine


func _ready() -> void:
	engine = EngineScript.new()
	main = MainScript.new()
	add_child(main)
	await get_tree().process_frame
	_test_standard_board_orientation()
	_test_hotseat_draw_handoff()
	_test_promotion_blocks_board_input()
	_test_clock_refresh_preserves_selection()
	_test_keyboard_focus_description()
	await _test_return_to_menu()
	_finish()


func _test_standard_board_orientation() -> void:
	var camera: Camera3D = main.camera_controller.camera
	var a1_screen := camera.unproject_position(main.board_view._square_position(engine.square("a1")))
	var h1_screen := camera.unproject_position(main.board_view._square_position(engine.square("h1")))
	_check(a1_screen.x < h1_screen.x, "white-side camera shows files A through H from left to right")


func _test_hotseat_draw_handoff() -> void:
	main.session.start_hotseat({"base_ms": 10 * 60 * 1000})
	_check(main.session.current_view.get("color", "") == "w", "hot-seat starts on White's filtered view")
	main.reduced_motion = true
	main.camera_controller.reduced_motion = true
	main.session.send_action("offer_draw")
	_check(main.session.current_view.get("color", "") == "b", "draw offer hands the filtered view to the opponent")
	_check(main.hud.has_method("is_handoff_visible") and main.hud.call("is_handoff_visible"), "hot-seat conceals the next player's filtered board until reveal")
	var camera: Camera3D = main.camera_controller.camera
	var h8_screen := camera.unproject_position(main.board_view._square_position(engine.square("h8")))
	var a8_screen := camera.unproject_position(main.board_view._square_position(engine.square("a8")))
	_check(h8_screen.x < a8_screen.x, "Black's hot-seat view is automatically oriented from the black side")
	_check(main.hud.accept_draw_button.visible and main.hud.decline_draw_button.visible, "opponent sees draw response controls")
	if main.hud.has_method("reveal_handoff"):
		main.hud.call("reveal_handoff")
	_check(not main.hud.is_handoff_visible(), "revealing a handoff returns control to the board")
	main.session.send_action("accept_draw")
	_check(main.session.controller.phase == "ended", "hot-seat opponent can accept a draw")
	_check(main.session.controller.result.get("reason", "") == "agreement", "accepted hot-seat draw records agreement")
	main.session.send_action("rematch")
	_check(main.session.controller.phase == "active", "hot-seat rematch starts without an unreachable second ready click")
	if main.hud.is_handoff_visible():
		main.hud.reveal_handoff()


func _test_promotion_blocks_board_input() -> void:
	main.session.start_hotseat({"base_ms": 0})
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
	main._select_piece(engine.square("e2"))
	main.session.controller.tick(1200)
	main.session._emit_hotseat_view()
	_check(main.hud.white_clock.text == "WHITE  09:58", "clock-only snapshots refresh the HUD")
	_check(main.selected_square == engine.square("e2"), "clock-only snapshots preserve the selected piece")


func _test_keyboard_focus_description() -> void:
	main.session.start_hotseat({"base_ms": 10 * 60 * 1000})
	main.board_view._set_keyboard_focus(engine.square("e2"))
	_check(main.hud.board_focus_live.text.contains("E2, White pawn"), "keyboard focus announces a fog-safe square and visible piece")
	main._select_piece(engine.square("e2"))
	main.board_view._set_keyboard_focus(engine.square("e3"))
	_check(main.hud.board_focus_live.text.contains("valid destination"), "keyboard focus announces highlighted legal destinations")


func _test_return_to_menu() -> void:
	main.hud.show_handoff("b")
	main.pending_promotion = {"from": engine.square("a7"), "to": engine.square("a8")}
	main.move_pending = true
	main.hud.leave_requested.emit()
	await get_tree().process_frame
	_check(main.session.mode == "idle" and main.session.current_view.is_empty(), "confirmed Main menu tears down the active session")
	_check(main.hud.in_menu and main.hud.menu_panel.visible, "confirmed Main menu returns to mode selection")
	_check(main.board_view.current_view.get("phase", "") == "preview", "returning to menu restores the safe preview board")
	_check(main.selected_square == -1 and main.candidates.is_empty() and not main.move_pending, "returning to menu clears pending board interaction")
	_check(not main.hud.is_handoff_visible() and not main.hud.has_blocking_dialog(), "returning to menu clears blocking overlays")
	_check(get_viewport().gui_get_focus_owner() == main.hud.menu_focus_target, "returning to menu focuses its primary action")
	main._return_to_menu()
	_check(main.session.mode == "idle" and main.hud.in_menu, "return-to-menu integration remains safe when repeated")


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
	# Give the audio thread one short cycle to release any generated WAV playback
	# stopped during Main/FogAudio teardown before the engine exits.
	await get_tree().create_timer(0.05).timeout
	get_tree().quit(0 if failures.is_empty() else 1)
