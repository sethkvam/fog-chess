class_name CameraController
extends Node3D

var camera: Camera3D
var distance := 12.5
var elevation := 8.8
var dragging := false
var reduced_motion := false


func setup() -> Camera3D:
	camera = Camera3D.new()
	camera.fov = 42.0
	add_child(camera)
	camera.position = Vector3(0, elevation, -distance)
	camera.look_at(Vector3.ZERO, Vector3.UP)
	return camera


func _unhandled_input(event: InputEvent) -> void:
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


func flip_board() -> void:
	if reduced_motion:
		rotation.y += PI
	else:
		var tween := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		tween.tween_property(self, "rotation:y", rotation.y + PI, 0.45)


func _zoom(amount: float) -> void:
	distance = clamp(distance + amount, 8.5, 17.0)
	elevation = distance * 0.7
	camera.position = Vector3(0, elevation, -distance)
	camera.look_at(Vector3.ZERO, Vector3.UP)
