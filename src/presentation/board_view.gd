class_name BoardView
extends Node3D

signal square_clicked(square: int)
signal square_pressed(square: int)
signal piece_dropped(from_square: int, to_square: int)
signal keyboard_focus_changed(square: int)

var camera: Camera3D
var light_material: StandardMaterial3D
var dark_material: StandardMaterial3D
var white_piece_material: StandardMaterial3D
var black_piece_material: StandardMaterial3D
var selected_material: StandardMaterial3D
var candidate_material: StandardMaterial3D
var drop_target_material: StandardMaterial3D
var keyboard_focus_material: StandardMaterial3D
var fog_material: ShaderMaterial
var fog_billow_material: ShaderMaterial
var fog_mist_material: ShaderMaterial
var piece_nodes: Dictionary = {}
var fog_nodes: Dictionary = {}
var highlight_nodes: Dictionary = {}
var dungeon_piece_nodes: Dictionary = {}
var dungeon_fog_nodes: Dictionary = {}
var dungeon_highlight_nodes: Dictionary = {}
var surface_root: Node3D
var dungeon_root: Node3D
var active_floor := "surface"
var surface_light_faint_material: StandardMaterial3D
var surface_dark_faint_material: StandardMaterial3D
var surface_base_material: StandardMaterial3D
var surface_base_faint_material: StandardMaterial3D
var surface_white_piece_faint_material: StandardMaterial3D
var surface_black_piece_faint_material: StandardMaterial3D
var keyboard_focus_node: Node3D
var coordinate_labels: Array[Label3D] = []
var white_file_labels: Array[Label3D] = []
var black_file_labels: Array[Label3D] = []
var current_view: Dictionary = {}
var reduced_motion := false
var elapsed := 0.0
var highlighted_candidates: Array[int] = []
var selected_highlight_square := -1
var keyboard_focus_square := -1
var pointer_down := false
var press_screen_position := Vector2.ZERO
var pressed_square := -1
var dragged_piece: Node3D
var drag_origin_square := -1
var drag_original_position := Vector3.ZERO
var drag_grab_offset := Vector3.ZERO
var drag_active := false
var drag_pending := false
var drag_hover_square := -1
var drag_tween: Tween


func setup(active_camera: Camera3D) -> void:
	camera = active_camera
	_ensure_navigation_actions()
	_create_materials()
	_build_board()


func _process(delta: float) -> void:
	if reduced_motion:
		return
	elapsed += delta
	for square in fog_nodes:
		var node: Node3D = fog_nodes[square]
		node.position.y = 0.32 + sin(elapsed * 0.72 + int(square) * 0.83) * 0.018
	for square in dungeon_fog_nodes:
		var dungeon_node: Node3D = dungeon_fog_nodes[square]
		dungeon_node.position.y = 0.32 + sin(elapsed * 0.72 + int(square) * 0.83) * 0.018


func set_view(view: Dictionary, motion_reduced := false) -> void:
	var previous_color := str(current_view.get("color", ""))
	var previous_floor := active_floor
	reduced_motion = motion_reduced
	if reduced_motion:
		elapsed = 0.0
		for square in fog_nodes:
			fog_nodes[square].position.y = 0.32
		for square in dungeon_fog_nodes:
			dungeon_fog_nodes[square].position.y = 0.32
	_set_fog_motion(0.0 if reduced_motion else 1.0)
	current_view = view.duplicate(true)
	var dungeon: Dictionary = current_view.get("dungeon", {})
	var dungeon_open: bool = bool(dungeon.get("open", false))
	var requested_floor := str(dungeon.get("active_floor", "surface"))
	active_floor = "dungeon" if requested_floor == "dungeon" and dungeon_open else "surface"
	var next_color := str(current_view.get("color", ""))
	if keyboard_focus_square >= 0 and (next_color != previous_color or current_view.get("phase", "") != "active" or active_floor != previous_floor):
		clear_keyboard_focus()
	var surface_visible: Array = current_view.get("visible_squares", [])
	piece_nodes = _update_floor_pieces(piece_nodes, current_view.get("pieces", []), surface_visible, surface_root, "surface")
	dungeon_piece_nodes = _update_floor_pieces(dungeon_piece_nodes, dungeon.get("pieces", []), dungeon.get("visible_squares", []), dungeon_root, "dungeon")
	_update_fog(surface_visible, fog_nodes)
	_update_fog(dungeon.get("visible_squares", []), dungeon_fog_nodes)
	dungeon_root.visible = dungeon_open
	_set_floor_presentation(active_floor == "dungeon" and dungeon_open)
	if drag_origin_square >= 0:
		var dragged_code := str(dragged_piece.get_meta("code", "")) if is_instance_valid(dragged_piece) else ""
		var active_pieces := _active_pieces()
		if not active_pieces.has(drag_origin_square) or str(active_pieces[drag_origin_square]) != dragged_code:
			_clear_drag_tracking()


func set_active_floor(floor: String) -> void:
	if floor not in ["surface", "dungeon"]:
		return
	if floor == "dungeon" and not dungeon_root.visible:
		return
	if active_floor == floor:
		return
	active_floor = floor
	clear_keyboard_focus()
	clear_highlights()
	_set_floor_presentation(active_floor == "dungeon")


func _update_floor_pieces(existing_nodes: Dictionary, pieces: Array, visible: Array, parent: Node3D, floor: String) -> Dictionary:
	var next_pieces := {}
	for piece in pieces:
		if piece is Dictionary and piece.has("square") and piece.has("code"):
			next_pieces[int(piece.square)] = str(piece.code)
	var used_old := {}
	var next_nodes := {}
	for square in next_pieces:
		var code: String = next_pieces[square]
		if existing_nodes.has(square) and str(existing_nodes[square].get_meta("code")) == code:
			next_nodes[square] = existing_nodes[square]
			used_old[square] = true
			continue
		var source_square := -1
		for old_square in existing_nodes:
			if used_old.has(old_square) or next_pieces.has(old_square):
				continue
			if str(existing_nodes[old_square].get_meta("code")) == code and visible.has(old_square) and visible.has(square):
				source_square = int(old_square)
				break
		if source_square >= 0:
			var reused: Node3D = existing_nodes[source_square]
			reused.scale = Vector3.ONE
			used_old[source_square] = true
			next_nodes[square] = reused
			if reduced_motion:
				reused.position = _piece_position(square, floor)
			else:
				var tween := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
				tween.tween_property(reused, "position", _piece_position(square, floor), 0.24)
		else:
			var created := _create_piece(code)
			created.position = _piece_position(square, floor)
			parent.add_child(created)
			next_nodes[square] = created
	for old_square in existing_nodes:
		if used_old.has(old_square):
			continue
		var old_node: Node3D = existing_nodes[old_square]
		if visible.has(old_square) and not reduced_motion:
			var tween := create_tween()
			tween.tween_property(old_node, "scale", Vector3.ZERO, 0.14)
			tween.tween_callback(old_node.queue_free)
		else:
			old_node.queue_free()
	return next_nodes


func set_highlights(selected: int, candidates: Array) -> void:
	selected_highlight_square = selected
	highlighted_candidates.clear()
	for candidate in candidates:
		highlighted_candidates.append(int(candidate))
	for nodes in [highlight_nodes, dungeon_highlight_nodes]:
		for square in nodes:
			nodes[square].visible = false
	var active_highlights := _active_highlight_nodes()
	if selected >= 0 and active_highlights.has(selected):
		active_highlights[selected].material_override = selected_material
		active_highlights[selected].scale = Vector3.ONE
		active_highlights[selected].visible = true
	for square in candidates:
		if active_highlights.has(square):
			active_highlights[square].material_override = candidate_material
			active_highlights[square].scale = Vector3(0.38, 1.0, 0.38)
			active_highlights[square].visible = true


func clear_highlights() -> void:
	set_highlights(-1, [])


func clear_keyboard_focus() -> void:
	if keyboard_focus_square < 0:
		return
	keyboard_focus_square = -1
	if is_instance_valid(keyboard_focus_node):
		keyboard_focus_node.visible = false
	keyboard_focus_changed.emit(-1)


func orient_coordinates(color: String) -> void:
	for label in coordinate_labels:
		label.rotation_degrees = Vector3(-90, 0, 0 if color == "b" else 180)
	for label in white_file_labels:
		label.visible = color != "b"
	for label in black_file_labels:
		label.visible = color == "b"


func begin_piece_drag(square: int) -> void:
	var active_nodes := _active_piece_nodes()
	if not pointer_down or not active_nodes.has(square):
		return
	if drag_tween != null and drag_tween.is_valid():
		drag_tween.kill()
	dragged_piece = active_nodes[square]
	drag_origin_square = square
	drag_original_position = dragged_piece.position
	var pointer_world := _point_on_drag_plane(press_screen_position, drag_original_position.y + 0.42)
	drag_grab_offset = Vector3(drag_original_position.x - pointer_world.x, 0.0, drag_original_position.z - pointer_world.z)
	drag_active = false
	drag_pending = false
	dragged_piece.position.y = drag_original_position.y + (0.08 if reduced_motion else 0.18)
	dragged_piece.scale = Vector3.ONE * (1.02 if reduced_motion else 1.07)
	Input.set_default_cursor_shape(Input.CURSOR_DRAG)


func cancel_drag() -> void:
	if not is_instance_valid(dragged_piece):
		_clear_drag_tracking()
		return
	var piece := dragged_piece
	var destination := drag_original_position
	_clear_drag_tracking()
	piece.scale = Vector3.ONE
	if reduced_motion:
		piece.position = destination
	else:
		drag_tween = create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		drag_tween.tween_property(piece, "position", destination, 0.22)


func _unhandled_input(event: InputEvent) -> void:
	if camera == null:
		return
	if _handle_board_navigation(event):
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_pointer_pressed(event.position)
		else:
			_pointer_released(event.position)
	elif event is InputEventMouseMotion:
		if pointer_down:
			_pointer_moved(event.position)
		else:
			_update_pointer_cursor(event.position)


func _pointer_pressed(screen_position: Vector2) -> void:
	pointer_down = true
	press_screen_position = screen_position
	pressed_square = _square_from_screen(screen_position)
	if pressed_square >= 0:
		var focused_control := get_viewport().gui_get_focus_owner()
		if focused_control != null:
			focused_control.release_focus()
		clear_keyboard_focus()
		square_pressed.emit(pressed_square)


func _pointer_moved(screen_position: Vector2) -> void:
	if not is_instance_valid(dragged_piece):
		return
	if not drag_active and screen_position.distance_to(press_screen_position) >= 7.0:
		drag_active = true
	if not drag_active:
		return
	var drag_height := drag_original_position.y + (0.10 if reduced_motion else 0.42)
	var pointer_world := _point_on_drag_plane(screen_position, drag_height)
	dragged_piece.position = Vector3(pointer_world.x + drag_grab_offset.x, drag_height, pointer_world.z + drag_grab_offset.z)
	_set_drop_hover(_square_from_screen(screen_position))


func _pointer_released(screen_position: Vector2) -> void:
	if not pointer_down:
		return
	pointer_down = false
	var release_square := _square_from_screen(screen_position)
	if is_instance_valid(dragged_piece):
		if drag_active:
			_pointer_moved(screen_position)
			drag_active = false
			drag_pending = true
			dragged_piece.scale = Vector3.ONE * (1.0 if reduced_motion else 1.035)
			piece_dropped.emit(drag_origin_square, release_square)
		else:
			cancel_drag()
			square_clicked.emit(release_square if release_square >= 0 else pressed_square)
	elif release_square >= 0:
		square_clicked.emit(release_square)
	pressed_square = -1
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)


func _set_drop_hover(square: int) -> void:
	if drag_hover_square == square:
		return
	var active_highlights := _active_highlight_nodes()
	if drag_hover_square >= 0 and highlighted_candidates.has(drag_hover_square) and active_highlights.has(drag_hover_square):
		active_highlights[drag_hover_square].material_override = candidate_material
		active_highlights[drag_hover_square].scale = Vector3(0.38, 1.0, 0.38)
	drag_hover_square = square
	if highlighted_candidates.has(square) and active_highlights.has(square):
		active_highlights[square].material_override = drop_target_material
		active_highlights[square].scale = Vector3(0.72, 1.0, 0.72)


func _clear_drag_tracking() -> void:
	_set_drop_hover(-1)
	dragged_piece = null
	drag_origin_square = -1
	drag_original_position = Vector3.ZERO
	drag_grab_offset = Vector3.ZERO
	drag_active = false
	drag_pending = false
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)


func _square_from_screen(screen_position: Vector2) -> int:
	var origin := camera.project_ray_origin(screen_position)
	var end := origin + camera.project_ray_normal(screen_position) * 100.0
	var query := PhysicsRayQueryParameters3D.create(origin, end)
	query.collision_mask = 2 if active_floor == "dungeon" else 1
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty() and hit.collider.has_meta("square"):
		return int(hit.collider.get_meta("square"))
	return -1


func _point_on_drag_plane(screen_position: Vector2, height: float) -> Vector3:
	var origin := camera.project_ray_origin(screen_position)
	var direction := camera.project_ray_normal(screen_position)
	if abs(direction.y) < 0.0001:
		return Vector3(origin.x, height, origin.z)
	var distance := (height - origin.y) / direction.y
	return origin + direction * distance


func _update_pointer_cursor(screen_position: Vector2) -> void:
	var square := _square_from_screen(screen_position)
	var piece_code := ""
	for piece in _active_piece_list():
		if int(piece.square) == square:
			piece_code = str(piece.code)
			break
	var movable: bool = not piece_code.is_empty() and piece_code[0] == str(current_view.get("color", "")) and current_view.get("turn", "") == current_view.get("color", "") and current_view.get("phase", "") == "active"
	Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND if movable else Input.CURSOR_ARROW)


func _handle_board_navigation(event: InputEvent) -> bool:
	var direction := Vector2i.ZERO
	if event.is_action_pressed("board_nav_up", true):
		direction = Vector2i.UP
	elif event.is_action_pressed("board_nav_down", true):
		direction = Vector2i.DOWN
	elif event.is_action_pressed("board_nav_left", true):
		direction = Vector2i.LEFT
	elif event.is_action_pressed("board_nav_right", true):
		direction = Vector2i.RIGHT
	elif event.is_action_pressed("board_nav_cancel"):
		if _ui_owns_navigation():
			return false
		if keyboard_focus_square < 0:
			return false
		clear_keyboard_focus()
		get_viewport().set_input_as_handled()
		return true
	elif event.is_action_pressed("board_nav_accept"):
		if _ui_owns_navigation() or not _board_navigation_available():
			return false
		if keyboard_focus_square < 0:
			_set_keyboard_focus(_navigation_start_square())
		if keyboard_focus_square >= 0:
			square_pressed.emit(keyboard_focus_square)
			square_clicked.emit(keyboard_focus_square)
			return true
		return false
	else:
		return false

	if _ui_owns_navigation() or not _board_navigation_available():
		return false
	var origin := keyboard_focus_square
	if origin < 0:
		origin = _navigation_start_square()
	if origin < 0:
		return false
	_set_keyboard_focus(_relative_square(origin, direction))
	return true


func _ui_owns_navigation() -> bool:
	var focused_control := get_viewport().gui_get_focus_owner()
	return focused_control != null and focused_control.is_visible_in_tree()


func _board_navigation_available() -> bool:
	return (
		current_view.get("phase", "") == "active"
		and current_view.get("color", "") in ["w", "b"]
		and not bool(current_view.get("deathmatch", {}).get("active", false))
	)


func _navigation_start_square() -> int:
	var color := str(current_view.get("color", ""))
	if selected_highlight_square >= 0:
		for piece in _active_piece_list():
			if int(piece.get("square", -1)) == selected_highlight_square and str(piece.get("code", "")).begins_with(color):
				return selected_highlight_square
	for piece in _active_piece_list():
		if str(piece.get("code", "")) == color + "K":
			return int(piece.get("square", -1))
	for piece in _active_piece_list():
		if str(piece.get("code", "")).begins_with(color):
			return int(piece.get("square", -1))
	return 4 if color == "w" else 60


func _relative_square(square: int, direction: Vector2i) -> int:
	var orientation := -1 if current_view.get("color", "w") == "b" else 1
	var file := clampi(square % 8 + direction.x * orientation, 0, 7)
	var rank := clampi(square / 8 - direction.y * orientation, 0, 7)
	return rank * 8 + file


func _set_keyboard_focus(square: int) -> void:
	if square < 0 or square >= 64:
		return
	if keyboard_focus_square == square and keyboard_focus_node.visible:
		return
	keyboard_focus_square = square
	keyboard_focus_node.position = _square_position(square, active_floor) + Vector3(0, 0.86, 0)
	keyboard_focus_node.visible = true
	keyboard_focus_changed.emit(square)


func _ensure_navigation_actions() -> void:
	_ensure_action("board_nav_up", [KEY_UP, KEY_W], [JOY_BUTTON_DPAD_UP])
	_ensure_action("board_nav_down", [KEY_DOWN, KEY_S], [JOY_BUTTON_DPAD_DOWN])
	_ensure_action("board_nav_left", [KEY_LEFT, KEY_A], [JOY_BUTTON_DPAD_LEFT])
	_ensure_action("board_nav_right", [KEY_RIGHT, KEY_D], [JOY_BUTTON_DPAD_RIGHT])
	_ensure_action("board_nav_accept", [KEY_ENTER, KEY_SPACE], [JOY_BUTTON_A])
	_ensure_action("board_nav_cancel", [KEY_ESCAPE], [JOY_BUTTON_B])


func _ensure_action(action: StringName, keys: Array, joy_buttons: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for keycode in keys:
		var key_event := InputEventKey.new()
		key_event.physical_keycode = int(keycode)
		if not InputMap.action_has_event(action, key_event):
			InputMap.action_add_event(action, key_event)
	for button in joy_buttons:
		var joy_event := InputEventJoypadButton.new()
		joy_event.button_index = int(button)
		if not InputMap.action_has_event(action, joy_event):
			InputMap.action_add_event(action, joy_event)


func _create_materials() -> void:
	light_material = _material(Color("#d9c8a2"), 0.72, 0.05)
	dark_material = _material(Color("#374b5d"), 0.66, 0.15)
	white_piece_material = _material(Color("#f2ead7"), 0.36, 0.08)
	black_piece_material = _material(Color("#192532"), 0.3, 0.32)
	black_piece_material.emission_enabled = true
	black_piece_material.emission = Color("#203e52")
	black_piece_material.emission_energy_multiplier = 0.18
	surface_light_faint_material = _faint_material(light_material, 0.055)
	surface_dark_faint_material = _faint_material(dark_material, 0.055)
	surface_base_material = _material(Color("#14202c"), 0.5, 0.35)
	surface_base_faint_material = _faint_material(surface_base_material, 0.065)
	surface_white_piece_faint_material = _faint_material(white_piece_material, 0.075)
	surface_black_piece_faint_material = _faint_material(black_piece_material, 0.075)
	selected_material = _material(Color("#ffd166"), 0.4, 0.0)
	selected_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	selected_material.albedo_color.a = 0.72
	candidate_material = _material(Color("#38d9a9"), 0.4, 0.0)
	candidate_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	candidate_material.albedo_color.a = 0.58
	drop_target_material = _material(Color("#9ef5d9"), 0.3, 0.0)
	drop_target_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	drop_target_material.albedo_color.a = 0.82
	keyboard_focus_material = _material(Color("#7dd3fc"), 0.25, 0.0)
	keyboard_focus_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	keyboard_focus_material.emission_enabled = true
	keyboard_focus_material.emission = Color("#38bdf8")
	keyboard_focus_material.emission_energy_multiplier = 1.4
	var fog_volume_shader := _fog_volume_shader()
	fog_material = ShaderMaterial.new()
	fog_material.shader = fog_volume_shader
	fog_material.set_shader_parameter("base_opacity", 0.82)
	fog_material.set_shader_parameter("alpha_floor", 0.68)
	fog_material.set_shader_parameter("alpha_ceiling", 0.93)
	fog_billow_material = ShaderMaterial.new()
	fog_billow_material.shader = fog_volume_shader
	fog_billow_material.set_shader_parameter("base_opacity", 0.28)
	fog_billow_material.set_shader_parameter("alpha_floor", 0.02)
	fog_billow_material.set_shader_parameter("alpha_ceiling", 0.42)
	fog_mist_material = ShaderMaterial.new()
	fog_mist_material.shader = _fog_mist_shader()


func _build_board() -> void:
	surface_root = Node3D.new()
	surface_root.name = "SurfaceFloor"
	add_child(surface_root)
	dungeon_root = Node3D.new()
	dungeon_root.name = "DungeonFloor"
	dungeon_root.position.y = -1.45
	dungeon_root.visible = false
	add_child(dungeon_root)
	_build_floor(surface_root, "surface", 1, piece_nodes, fog_nodes, highlight_nodes)
	_build_floor(dungeon_root, "dungeon", 2, dungeon_piece_nodes, dungeon_fog_nodes, dungeon_highlight_nodes)

	keyboard_focus_node = Node3D.new()
	keyboard_focus_node.name = "KeyboardFocusCursor"
	keyboard_focus_node.visible = false
	add_child(keyboard_focus_node)
	_add_focus_edge(Vector3(0.0, 0.0, -0.44), Vector3(0.94, 0.035, 0.065))
	_add_focus_edge(Vector3(0.0, 0.0, 0.44), Vector3(0.94, 0.035, 0.065))
	_add_focus_edge(Vector3(-0.44, 0.0, 0.0), Vector3(0.065, 0.035, 0.94))
	_add_focus_edge(Vector3(0.44, 0.0, 0.0), Vector3(0.065, 0.035, 0.94))
	_build_coordinate_labels()


func _build_floor(parent: Node3D, floor: String, collision_layer: int, floor_piece_nodes: Dictionary, floor_fog_nodes: Dictionary, floor_highlight_nodes: Dictionary) -> void:
	var base := MeshInstance3D.new()
	var base_mesh := BoxMesh.new()
	base_mesh.size = Vector3(9.0, 0.42, 9.0)
	base.mesh = base_mesh
	base.position.y = -0.22
	base.material_override = surface_base_material.duplicate() if floor == "surface" else _material(Color("#14202c"), 0.5, 0.35)
	base.name = "BoardBase"
	parent.add_child(base)

	var square_mesh := BoxMesh.new()
	square_mesh.size = Vector3(0.98, 0.16, 0.98)
	var collision_shape := BoxShape3D.new()
	collision_shape.size = Vector3(0.98, 0.18, 0.98)
	var highlight_mesh := BoxMesh.new()
	highlight_mesh.size = Vector3(0.88, 0.035, 0.88)
	var fog_mesh := PlaneMesh.new()
	fog_mesh.size = Vector2(1.06, 1.06)
	var fog_billow_mesh := SphereMesh.new()
	fog_billow_mesh.radius = 0.62
	fog_billow_mesh.height = 1.24
	fog_billow_mesh.radial_segments = 16
	fog_billow_mesh.rings = 8
	var fog_mist_mesh := PlaneMesh.new()
	fog_mist_mesh.size = Vector2(1.34, 1.34)

	for rank in range(8):
		for file in range(8):
			var square := rank * 8 + file
			var body := StaticBody3D.new()
			body.position = _floor_local_square_position(square)
			body.set_meta("square", square)
			body.collision_layer = collision_layer
			var mesh_instance := MeshInstance3D.new()
			mesh_instance.mesh = square_mesh
			mesh_instance.material_override = light_material if (file + rank) % 2 == 0 else dark_material
			body.add_child(mesh_instance)
			var collision := CollisionShape3D.new()
			collision.shape = collision_shape
			body.add_child(collision)
			parent.add_child(body)

			var highlight := MeshInstance3D.new()
			highlight.mesh = highlight_mesh
			highlight.position = _floor_local_square_position(square) + Vector3(0, 0.105, 0)
			highlight.visible = false
			highlight.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(highlight)
			floor_highlight_nodes[square] = highlight

			var fog_tile := Node3D.new()
			fog_tile.name = "Fog_%d" % square
			fog_tile.position = _floor_local_square_position(square) + Vector3(0, 0.32, 0)
			var fog_volume := MeshInstance3D.new()
			fog_volume.name = "DenseVeil"
			fog_volume.mesh = fog_mesh
			fog_volume.position.y = -0.1
			fog_volume.material_override = fog_material
			fog_volume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			fog_tile.add_child(fog_volume)
			for billow_index in range(2):
				var billow := MeshInstance3D.new()
				billow.name = "Billow%d" % (billow_index + 1)
				billow.mesh = fog_billow_mesh
				var phase := float(square * 2 + billow_index) * 2.399
				var width: float = 0.72 + absf(sin(phase * 1.71)) * 0.55
				var depth: float = 0.68 + absf(cos(phase * 1.13)) * 0.58
				var height: float = 0.22 + absf(sin(phase * 0.79)) * 0.13
				billow.position = Vector3(sin(phase) * 0.31, 0.06 + absf(cos(phase * 0.73)) * 0.13, cos(phase) * 0.31)
				billow.scale = Vector3(width, height, depth)
				billow.material_override = fog_billow_material
				billow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				fog_tile.add_child(billow)
			var fog_mist := MeshInstance3D.new()
			fog_mist.name = "DriftingMist"
			fog_mist.mesh = fog_mist_mesh
			fog_mist.position.y = 0.31
			fog_mist.material_override = fog_mist_material
			fog_mist.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			fog_tile.add_child(fog_mist)
			parent.add_child(fog_tile)
			floor_fog_nodes[square] = fog_tile


func _build_coordinate_labels() -> void:

	for file in range(8):
		var file_label := Label3D.new()
		file_label.text = String.chr("A".unicode_at(0) + file)
		file_label.font_size = 36
		file_label.modulate = Color("#a9bed0")
		file_label.position = Vector3(3.5 - file, 0.04, -4.36)
		file_label.rotation_degrees = Vector3(-90, 0, 180)
		surface_root.add_child(file_label)
		coordinate_labels.append(file_label)
		white_file_labels.append(file_label)
		var black_file_label := Label3D.new()
		black_file_label.text = file_label.text
		black_file_label.font_size = file_label.font_size
		black_file_label.modulate = file_label.modulate
		black_file_label.position = Vector3(3.5 - file, 0.04, 4.36)
		black_file_label.rotation_degrees = Vector3(-90, 0, 0)
		black_file_label.visible = false
		surface_root.add_child(black_file_label)
		coordinate_labels.append(black_file_label)
		black_file_labels.append(black_file_label)
	for rank in range(8):
		var rank_label := Label3D.new()
		rank_label.text = str(rank + 1)
		rank_label.font_size = 36
		rank_label.modulate = Color("#a9bed0")
		rank_label.position = Vector3(4.36, 0.04, rank - 3.5)
		rank_label.rotation_degrees = Vector3(-90, 0, 180)
		surface_root.add_child(rank_label)
		coordinate_labels.append(rank_label)


func _add_focus_edge(position: Vector3, size: Vector3) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var edge := MeshInstance3D.new()
	edge.mesh = mesh
	edge.position = position
	edge.material_override = keyboard_focus_material
	edge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	keyboard_focus_node.add_child(edge)


func _update_fog(visible: Array, nodes: Dictionary) -> void:
	for square in nodes:
		nodes[square].visible = not visible.has(square)


func _set_floor_presentation(dungeon_active: bool) -> void:
	if surface_root == null or dungeon_root == null:
		return
	_set_surface_faint(dungeon_active)
	for square in fog_nodes:
		fog_nodes[square].visible = not dungeon_active and not current_view.get("visible_squares", []).has(square)
	for square in dungeon_fog_nodes:
		dungeon_fog_nodes[square].visible = dungeon_active and not _dungeon_visible_squares().has(square)


func _set_surface_faint(faint: bool) -> void:
	var base := surface_root.get_node_or_null("BoardBase") as MeshInstance3D
	if base != null:
		base.material_override = surface_base_faint_material if faint else surface_base_material
	for child in surface_root.get_children():
		if child is StaticBody3D:
			var tile: MeshInstance3D = child.get_child(0) as MeshInstance3D
			if tile != null:
				var square := int(child.get_meta("square", 0))
				tile.material_override = _surface_tile_material(square, faint)
	for piece in piece_nodes.values():
		_set_piece_faint(piece, faint)
	for label in coordinate_labels:
		label.modulate.a = 0.22 if faint else 1.0


func _surface_tile_material(square: int, faint: bool) -> Material:
	if faint:
		return surface_light_faint_material if (square % 8 + square / 8) % 2 == 0 else surface_dark_faint_material
	return light_material if (square % 8 + square / 8) % 2 == 0 else dark_material


func _set_piece_faint(piece: Node3D, faint: bool) -> void:
	var code := str(piece.get_meta("code", ""))
	var material: Material = white_piece_material if code.begins_with("w") else black_piece_material
	if faint:
		material = surface_white_piece_faint_material if code.begins_with("w") else surface_black_piece_faint_material
	for child in piece.get_children():
		if child is MeshInstance3D:
			child.material_override = material


func _active_piece_nodes() -> Dictionary:
	return dungeon_piece_nodes if active_floor == "dungeon" else piece_nodes


func _active_highlight_nodes() -> Dictionary:
	return dungeon_highlight_nodes if active_floor == "dungeon" else highlight_nodes


func _active_pieces() -> Dictionary:
	var pieces := {}
	for square in _active_piece_nodes():
		pieces[int(square)] = str(_active_piece_nodes()[square].get_meta("code", ""))
	return pieces


func _active_piece_list() -> Array:
	var dungeon: Dictionary = current_view.get("dungeon", {})
	return dungeon.get("pieces", []) if active_floor == "dungeon" else current_view.get("pieces", [])


func _dungeon_visible_squares() -> Array:
	var dungeon: Dictionary = current_view.get("dungeon", {})
	return dungeon.get("visible_squares", [])


func _set_fog_motion(amount: float) -> void:
	if fog_material != null:
		fog_material.set_shader_parameter("motion_scale", amount)
	if fog_billow_material != null:
		fog_billow_material.set_shader_parameter("motion_scale", amount)
	if fog_mist_material != null:
		fog_mist_material.set_shader_parameter("motion_scale", amount)


func _fog_volume_shader() -> Shader:
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_prepass_alpha;

uniform vec4 deep_color : source_color = vec4(0.025, 0.075, 0.11, 1.0);
uniform vec4 light_color : source_color = vec4(0.34, 0.55, 0.61, 1.0);
uniform float base_opacity : hint_range(0.0, 1.0) = 0.84;
uniform float alpha_floor : hint_range(0.0, 1.0) = 0.72;
uniform float alpha_ceiling : hint_range(0.0, 1.0) = 0.96;
uniform float motion_scale : hint_range(0.0, 1.0) = 1.0;

varying vec3 world_position;

float fog_hash(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float fog_noise(vec3 p) {
	vec3 cell = floor(p);
	vec3 local = fract(p);
	local = local * local * (3.0 - 2.0 * local);
	return mix(
		mix(mix(fog_hash(cell + vec3(0.0, 0.0, 0.0)), fog_hash(cell + vec3(1.0, 0.0, 0.0)), local.x),
			mix(fog_hash(cell + vec3(0.0, 1.0, 0.0)), fog_hash(cell + vec3(1.0, 1.0, 0.0)), local.x), local.y),
		mix(mix(fog_hash(cell + vec3(0.0, 0.0, 1.0)), fog_hash(cell + vec3(1.0, 0.0, 1.0)), local.x),
			mix(fog_hash(cell + vec3(0.0, 1.0, 1.0)), fog_hash(cell + vec3(1.0, 1.0, 1.0)), local.x), local.y), local.z);
}

float fog_fbm(vec3 p) {
	float value = 0.0;
	float amplitude = 0.52;
	for (int index = 0; index < 4; index++) {
		value += fog_noise(p) * amplitude;
		p = p * 2.03 + vec3(17.1, 9.2, 13.7);
		amplitude *= 0.5;
	}
	return value;
}

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float drift = TIME * 0.12 * motion_scale;
	vec3 sample_position = world_position * vec3(1.15, 2.25, 1.15) + vec3(drift, drift * 0.19, -drift * 0.73);
	float broad = fog_fbm(sample_position);
	float detail = fog_fbm(sample_position * 2.1 + vec3(4.7, 1.3, 8.1));
	float cloud = smoothstep(0.24, 0.84, broad * 0.72 + detail * 0.28);
	float height = clamp((world_position.y - 0.08) / 0.75, 0.0, 1.0);
	vec3 fog_color = mix(deep_color.rgb, light_color.rgb, cloud * 0.72 + height * 0.12);
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float silhouette_fade = mix(0.38, 1.0, smoothstep(0.02, 0.58, facing));
	ALBEDO = fog_color;
	EMISSION = fog_color * 0.24;
	ROUGHNESS = 1.0;
	ALPHA = clamp(base_opacity + (cloud - 0.5) * 0.22 - height * 0.05, alpha_floor, alpha_ceiling) * silhouette_fade;
}
"""
	return shader


func _fog_mist_shader() -> Shader:
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never;

uniform vec4 mist_color : source_color = vec4(0.48, 0.69, 0.72, 1.0);
uniform float motion_scale : hint_range(0.0, 1.0) = 1.0;

varying vec3 world_position;

float mist_hash(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float mist_noise(vec3 p) {
	vec3 cell = floor(p);
	vec3 local = fract(p);
	local = local * local * (3.0 - 2.0 * local);
	return mix(
		mix(mix(mist_hash(cell + vec3(0.0, 0.0, 0.0)), mist_hash(cell + vec3(1.0, 0.0, 0.0)), local.x),
			mix(mist_hash(cell + vec3(0.0, 1.0, 0.0)), mist_hash(cell + vec3(1.0, 1.0, 0.0)), local.x), local.y),
		mix(mix(mist_hash(cell + vec3(0.0, 0.0, 1.0)), mist_hash(cell + vec3(1.0, 0.0, 1.0)), local.x),
			mix(mist_hash(cell + vec3(0.0, 1.0, 1.0)), mist_hash(cell + vec3(1.0, 1.0, 1.0)), local.x), local.y), local.z);
}

float mist_fbm(vec3 p) {
	float value = 0.0;
	float amplitude = 0.55;
	for (int index = 0; index < 3; index++) {
		value += mist_noise(p) * amplitude;
		p = p * 2.07 + vec3(11.7, 5.4, 19.2);
		amplitude *= 0.48;
	}
	return value;
}

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float drift = TIME * 0.1 * motion_scale;
	float cloud = mist_fbm(vec3(world_position.x * 1.2 + drift, 2.4, world_position.z * 1.2 - drift * 0.67));
	float breakup = smoothstep(0.3, 0.76, cloud);
	vec2 centered = UV * 2.0 - 1.0;
	float feather = 1.0 - smoothstep(0.42, 1.08, length(centered));
	ALBEDO = mix(mist_color.rgb * 0.58, mist_color.rgb, breakup);
	EMISSION = ALBEDO * 0.18;
	ALPHA = feather * mix(0.08, 0.34, breakup);
}
"""
	return shader


func _create_piece(code: String) -> Node3D:
	var root := Node3D.new()
	root.set_meta("code", code)
	var material := white_piece_material if code[0] == "w" else black_piece_material
	_add_cylinder(root, 0.31, 0.34, 0.12, 0.06, material)
	_add_cylinder(root, 0.25, 0.29, 0.12, 0.16, material)
	match code[1]:
		"P":
			_add_cylinder(root, 0.12, 0.22, 0.38, 0.39, material)
			_add_sphere(root, 0.17, 0.62, material)
		"N":
			_add_cylinder(root, 0.15, 0.24, 0.34, 0.38, material)
			_add_box(root, Vector3(0.26, 0.38, 0.18), Vector3(0.07, 0.66, -0.03), material, Vector3(0, 0, -18))
			_add_box(root, Vector3(0.16, 0.23, 0.27), Vector3(0.1, 0.84, -0.08), material, Vector3(16, 0, -24))
		"B":
			_add_cylinder(root, 0.08, 0.23, 0.58, 0.46, material)
			_add_sphere(root, 0.15, 0.78, material)
			_add_box(root, Vector3(0.045, 0.25, 0.045), Vector3(0.05, 0.83, 0), material, Vector3(0, 0, 35))
		"R":
			_add_cylinder(root, 0.21, 0.25, 0.5, 0.45, material)
			_add_box(root, Vector3(0.5, 0.16, 0.5), Vector3(0, 0.73, 0), material)
			for offset in [Vector3(0.19, 0.88, 0.19), Vector3(-0.19, 0.88, 0.19), Vector3(0.19, 0.88, -0.19), Vector3(-0.19, 0.88, -0.19)]:
				_add_box(root, Vector3(0.13, 0.18, 0.13), offset, material)
		"Q":
			_add_cylinder(root, 0.1, 0.25, 0.6, 0.48, material)
			_add_sphere(root, 0.12, 0.8, material)
			for index in range(6):
				var angle := TAU * index / 6.0
				_add_sphere_at(root, 0.065, Vector3(cos(angle) * 0.19, 0.91, sin(angle) * 0.19), material)
		"K":
			_add_cylinder(root, 0.1, 0.25, 0.64, 0.49, material)
			_add_sphere(root, 0.13, 0.83, material)
			_add_box(root, Vector3(0.09, 0.32, 0.09), Vector3(0, 1.02, 0), material)
			_add_box(root, Vector3(0.28, 0.085, 0.09), Vector3(0, 1.07, 0), material)
	return root


func _add_cylinder(parent: Node3D, top_radius: float, bottom_radius: float, height: float, y: float, material: Material) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top_radius
	mesh.bottom_radius = bottom_radius
	mesh.height = height
	mesh.radial_segments = 18
	_add_mesh(parent, mesh, Vector3(0, y, 0), material)


func _add_sphere(parent: Node3D, radius: float, y: float, material: Material) -> void:
	_add_sphere_at(parent, radius, Vector3(0, y, 0), material)


func _add_sphere_at(parent: Node3D, radius: float, position: Vector3, material: Material) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 16
	mesh.rings = 8
	_add_mesh(parent, mesh, position, material)


func _add_box(parent: Node3D, size: Vector3, position: Vector3, material: Material, rotation := Vector3.ZERO) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_add_mesh(parent, mesh, position, material, rotation)


func _add_mesh(parent: Node3D, mesh: Mesh, position: Vector3, material: Material, rotation := Vector3.ZERO) -> void:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = position
	instance.rotation_degrees = rotation
	instance.material_override = material
	parent.add_child(instance)


func _material(color: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	return material


func _faint_material(source: StandardMaterial3D, alpha: float) -> StandardMaterial3D:
	var material := source.duplicate() as StandardMaterial3D
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color.a = alpha
	material.emission_enabled = false
	return material


func _floor_local_square_position(square: int) -> Vector3:
	return Vector3(3.5 - square % 8, 0.0, square / 8 - 3.5)


func _square_position(square: int, floor := "surface") -> Vector3:
	return _floor_local_square_position(square) + Vector3(0, -1.45 if floor == "dungeon" else 0.0, 0)


func _piece_position(square: int, _floor := "surface") -> Vector3:
	return _floor_local_square_position(square) + Vector3(0, 0.13, 0)
