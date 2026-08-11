extends Node

var MainScript = preload("res://src/presentation/main.gd")
var EngineScript = preload("res://src/core/chess_engine.gd")


func _ready() -> void:
	var state := "selected"
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--state="):
			state = argument.trim_prefix("--state=")
	var main = MainScript.new()
	main.settings_path_override = "/private/tmp/fog-visual-settings.cfg"
	main.suppress_first_match_explanation = true
	add_child(main)
	await get_tree().process_frame
	main.reduced_motion = state != "fog"
	main.camera_controller.reduced_motion = state != "fog"
	main.session.start_hotseat({"base_ms": 10 * 60 * 1000})
	main.hud.reveal_handoff()
	var engine = EngineScript.new()
	match state:
		"fog":
			pass
		"keyboard":
			main._select_piece(engine.square("e2"))
			main.board_view._set_keyboard_focus(engine.square("e3"))
		"leave":
			main.hud.leave_button.pressed.emit()
		"handoff":
			main.session.send_action("move", {"from": engine.square("e2"), "to": engine.square("e4"), "promotion": "Q"})
		"black":
			main.session.send_action("move", {"from": engine.square("e2"), "to": engine.square("e4"), "promotion": "Q"})
			main.hud.reveal_handoff()
		"promotion":
			main.session.controller.board_state = engine.from_fen("4k3/P7/8/8/8/8/8/4K3 w - - 0 1")
			main.session._emit_hotseat_view()
			main._select_piece(engine.square("a7"))
			main._attempt_destination(engine.square("a8"))
		"settings":
			main.hud.settings_panel.visible = true
		_:
			main._select_piece(engine.square("e2"))
