extends Node

var BoardScript = preload("res://src/presentation/board_view.gd")
var CameraScript = preload("res://src/presentation/camera_controller.gd")
var EngineScript = preload("res://src/core/chess_engine.gd")
var FilterScript = preload("res://src/core/filtered_view.gd")

var board
var camera: Camera3D
var engine
var filtered
var failures: Array[String] = []
var activations: Array[String] = []
var focus_changes: Array[int] = []


func _ready() -> void:
	var camera_controller = CameraScript.new()
	add_child(camera_controller)
	camera = camera_controller.setup()
	board = BoardScript.new()
	add_child(board)
	board.setup(camera)
	engine = EngineScript.new()
	filtered = FilterScript.new()
	board.square_pressed.connect(func(square: int): activations.append("pressed:%d" % square))
	board.square_clicked.connect(func(square: int): activations.append("clicked:%d" % square))
	board.keyboard_focus_changed.connect(func(square: int): focus_changes.append(square))
	_run.call_deferred()


func _run() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	_check_navigation_bindings()

	var state: Dictionary = engine.new_game()
	var white_view: Dictionary = filtered.for_player(state, "w", {"phase": "active"})
	board.set_view(white_view, true)
	_test_fog_presentation(white_view)
	var e1: int = engine.square("e1")
	var e2: int = engine.square("e2")
	var f2: int = engine.square("f2")
	board._unhandled_input(_action("board_nav_up"))
	_check(board.keyboard_focus_square == e2, "white Up starts at the king and moves toward rank 2")
	board._unhandled_input(_action("board_nav_right"))
	_check(board.keyboard_focus_square == f2, "white Right moves toward the H-file")
	board._unhandled_input(_action("board_nav_left"))
	_check(board.keyboard_focus_square == e2, "white Left moves toward the A-file")
	_check(board.keyboard_focus_node.visible, "keyboard cursor is visible after navigation")
	_check(board.keyboard_focus_node.get_child_count() == 4, "keyboard cursor is a four-edge outline")
	_check(board.keyboard_focus_node.position.y > board.fog_nodes[e2].position.y + 0.14, "keyboard cursor renders above fog")

	board.set_highlights(e2, [engine.square("e4")])
	_check(board.highlight_nodes[e2].visible and board.keyboard_focus_node.visible, "selection fill and keyboard outline coexist")
	_check(board.keyboard_focus_node != board.highlight_nodes[e2], "keyboard focus has its own visual layer")
	activations.clear()
	board._unhandled_input(_action("board_nav_accept"))
	_check(activations == ["pressed:%d" % e2, "clicked:%d" % e2], "Accept follows the existing press/click activation path")

	var cancel_handled: bool = board._handle_board_navigation(_action("board_nav_cancel"))
	_check(board.keyboard_focus_square == -1 and not board.keyboard_focus_node.visible, "Cancel clears keyboard focus")
	_check(cancel_handled, "board consumes Cancel only when it clears an active cursor")
	_check(not focus_changes.is_empty() and focus_changes.back() == -1, "clearing focus emits -1 for accessibility")

	var black_view: Dictionary = filtered.for_player(state, "b", {"phase": "active"})
	board.set_view(black_view, true)
	var e7: int = engine.square("e7")
	var d7: int = engine.square("d7")
	board._unhandled_input(_action("board_nav_up"))
	_check(board.keyboard_focus_square == e7, "black Up starts at the king and moves toward rank 7")
	board._unhandled_input(_action("board_nav_right"))
	_check(board.keyboard_focus_square == d7, "black Right follows Black's rotated board orientation")

	board.clear_keyboard_focus()
	var blocker := Button.new()
	blocker.text = "Focused HUD control"
	add_child(blocker)
	blocker.grab_focus()
	await get_tree().process_frame
	_check(get_viewport().gui_get_focus_owner() == blocker, "test HUD control owns focus")
	board._unhandled_input(_action("board_nav_up"))
	_check(board.keyboard_focus_square == -1, "focused HUD control blocks board navigation")
	blocker.release_focus()
	blocker.queue_free()
	await get_tree().process_frame

	board.set_view(white_view, true)
	board.clear_highlights()
	board._unhandled_input(_action("board_nav_up"))
	_check(board.keyboard_focus_square == e2, "board navigation resumes when HUD focus is released")
	activations.clear()
	var e2_screen := camera.unproject_position(board._square_position(e2) + Vector3(0, 0.2, 0))
	board._unhandled_input(_mouse_button(e2_screen, true))
	board._unhandled_input(_mouse_button(e2_screen, false))
	_check(board.keyboard_focus_square == -1, "mouse use hides the keyboard cursor")
	_check(activations == ["pressed:%d" % e2, "clicked:%d" % e2], "mouse activation still uses the original input path")

	board._set_keyboard_focus(engine.square("h8"))
	var change_count := focus_changes.size()
	board._unhandled_input(_action("board_nav_right"))
	_check(board.keyboard_focus_square == engine.square("h8"), "navigation clamps at the board edge without wrapping")
	_check(focus_changes.size() == change_count, "an edge clamp does not announce a false cursor move")

	if failures.is_empty():
		print("KEYBOARD_NAV_PASS: actions, relative movement, activation, layered fog, focus guard, visuals, and mouse coexistence")
		get_tree().quit(0)
	else:
		for failure in failures:
			push_error("KEYBOARD_NAV_FAIL: " + failure)
		get_tree().quit(1)


func _check_navigation_bindings() -> void:
	for action in ["board_nav_up", "board_nav_down", "board_nav_left", "board_nav_right", "board_nav_accept", "board_nav_cancel"]:
		_check(InputMap.has_action(action), "%s is registered" % action)
	_check(_has_key("board_nav_up", KEY_UP) and _has_joy_button("board_nav_up", JOY_BUTTON_DPAD_UP), "Up maps to keyboard and D-pad")
	_check(_has_key("board_nav_accept", KEY_ENTER) and _has_joy_button("board_nav_accept", JOY_BUTTON_A), "Accept maps to Enter and gamepad A")
	_check(_has_key("board_nav_cancel", KEY_ESCAPE) and _has_joy_button("board_nav_cancel", JOY_BUTTON_B), "Cancel maps to Escape and gamepad B")


func _test_fog_presentation(white_view: Dictionary) -> void:
	var visible_square: int = engine.square("e2")
	var hidden_square: int = engine.square("e5")
	_check(board.fog_material is ShaderMaterial and board.fog_billow_material is ShaderMaterial and board.fog_mist_material is ShaderMaterial, "fog uses procedural shader materials")
	_check(board.fog_nodes[hidden_square].get_child_count() == 4, "hidden squares combine a dense veil, overlapping billows, and drifting mist")
	_check(not board.fog_nodes[visible_square].visible and board.fog_nodes[hidden_square].visible, "fog visibility follows only the filtered square list")
	_check(is_zero_approx(float(board.fog_material.get_shader_parameter("motion_scale"))), "reduced motion freezes fog shader drift")
	var frozen_height: float = board.fog_nodes[hidden_square].position.y
	board._process(1.0)
	_check(is_equal_approx(board.fog_nodes[hidden_square].position.y, frozen_height), "reduced motion freezes fog layer bobbing")
	board.set_view(white_view, false)
	_check(is_equal_approx(float(board.fog_material.get_shader_parameter("motion_scale")), 1.0), "normal motion enables fog shader drift")
	board._process(1.0)
	_check(not is_equal_approx(board.fog_nodes[hidden_square].position.y, frozen_height), "normal motion gently moves the fog layer")
	board.set_view(white_view, true)


func _has_key(action: StringName, keycode: Key) -> bool:
	for event in InputMap.action_get_events(action):
		if event is InputEventKey and event.physical_keycode == keycode:
			return true
	return false


func _has_joy_button(action: StringName, button: JoyButton) -> bool:
	for event in InputMap.action_get_events(action):
		if event is InputEventJoypadButton and event.button_index == button:
			return true
	return false


func _action(action: StringName) -> InputEventAction:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	return event


func _mouse_button(position: Vector2, pressed: bool) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.position = position
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	return event


func _check(value: bool, label: String) -> void:
	if not value:
		failures.append(label)
