class_name CameraController
extends Node3D

var camera: Camera3D
var distance := 12.5
var elevation := 8.8
var dragging := false
var reduced_motion := false
var view_color := "w"


func setup() -> Camera3D:
	camera = Camera3D.new()
	camera.fov = 42.0
	# Reserve the right side of the viewport for the persistent match rail.
	# Camera3D's projection offset keeps every file visible without changing the
	# board geometry or player-relative rotation.
	camera.h_offset = 1.5
	add_child(camera)
	camera.position = Vector3(0, elevation, -distance)
	camera.look_at(Vector3.ZERO, Vector3.UP)
	return camera


func _unhandled_input(event: InputEvent) -> void:
	if _hud_has_blocking_dialog():
		dragging = false
		return
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT or event.button_index == MOUSE_BUTTON_MIDDLE:
			dragging = event.pressed
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom(-0.8)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom(0.8)
	elif event is InputEventMouseMotion and dragging:
		rotate_y(-event.relative.x * 0.006)
	if event.is_action_pressed("camera_flip"):
		flip_board()
	elif event.is_action_pressed("camera_orbit_left"):
		rotate_y(-0.12)
	elif event.is_action_pressed("camera_orbit_right"):
		rotate_y(0.12)


func _hud_has_blocking_dialog() -> bool:
	var hud := get_tree().root.find_child("HUD", true, false)
	return hud != null and hud.has_method("has_blocking_dialog") and hud.has_blocking_dialog()


func flip_board() -> void:
	if reduced_motion:
		rotation.y += PI
	else:
		var tween := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		tween.tween_property(self, "rotation:y", rotation.y + PI, 0.45)


func orient_for_color(color: String) -> void:
	if color not in ["w", "b"] or color == view_color:
		return
	view_color = color
	flip_board()


func _zoom(amount: float) -> void:
	distance = clamp(distance + amount, 8.5, 17.0)
	elevation = distance * 0.7
	camera.position = Vector3(0, elevation, -distance)
	camera.look_at(Vector3.ZERO, Vector3.UP)
