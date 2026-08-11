extends Node

var BoardScript = preload("res://src/presentation/board_view.gd")
var CameraScript = preload("res://src/presentation/camera_controller.gd")
var EngineScript = preload("res://src/core/chess_engine.gd")
var FilterScript = preload("res://src/core/filtered_view.gd")

var board
var camera: Camera3D
var engine
var filtered
var view: Dictionary
var pressed_square := -1
var clicked_square := -1
var dropped_from := -1
var dropped_to := -1
var failures: Array[String] = []


func _ready() -> void:
	var camera_controller = CameraScript.new()
	add_child(camera_controller)
	camera = camera_controller.setup()
	board = BoardScript.new()
	add_child(board)
	board.setup(camera)
	engine = EngineScript.new()
	filtered = FilterScript.new()
	view = filtered.for_player(engine.new_game(), "w", {"phase": "active"})
	board.set_view(view, true)
	board.square_pressed.connect(_on_square_pressed)
	board.square_clicked.connect(func(square: int): clicked_square = square)
	board.piece_dropped.connect(func(from_square: int, to_square: int):
		dropped_from = from_square
		dropped_to = to_square
	)
	_run.call_deferred()


func _run() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	var e2: int = engine.square("e2")
	var e4: int = engine.square("e4")
	var e2_screen := camera.unproject_position(board._square_position(e2) + Vector3(0, 0.2, 0))
	var e4_screen := camera.unproject_position(board._square_position(e4) + Vector3(0, 0.2, 0))

	board._unhandled_input(_mouse_button(e2_screen, true))
	_check(pressed_square == e2, "pressing the pawn selects e2 immediately")
	_check(board.highlight_nodes[e4].visible, "valid e4 destination appears while the pointer is held")
	board._unhandled_input(_mouse_motion(e4_screen))
	board._unhandled_input(_mouse_button(e4_screen, false))
	_check(dropped_from == e2 and dropped_to == e4, "dragging e2 to e4 emits the intended drop")
	_check(board.drag_pending, "drag remains pending until the authority responds")
	board.cancel_drag()
	await get_tree().create_timer(0.3).timeout
	_check(board.piece_nodes[e2].position.distance_to(board._piece_position(e2)) < 0.02, "cancelled drag returns the pawn to e2")

	board._unhandled_input(_mouse_button(e2_screen, true))
	board._unhandled_input(_mouse_button(e2_screen, false))
	_check(clicked_square == e2, "press and release without movement remains click-to-select")

	if failures.is_empty():
		print("DRAG_PASS: press highlights, drag/drop, and click selection")
		get_tree().quit(0)
	else:
		for failure in failures:
			push_error("DRAG_FAIL: " + failure)
		get_tree().quit(1)


func _on_square_pressed(square: int) -> void:
	pressed_square = square
	var candidates: Array[int] = filtered.presentation_candidates(view, square)
	board.set_highlights(square, candidates)
	board.begin_piece_drag(square)


func _mouse_button(position: Vector2, pressed: bool) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.position = position
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	return event


func _mouse_motion(position: Vector2) -> InputEventMouseMotion:
	var event := InputEventMouseMotion.new()
	event.position = position
	return event


func _check(value: bool, label: String) -> void:
	if not value:
		failures.append(label)
