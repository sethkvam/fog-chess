class_name BoardView
extends Node3D

signal square_clicked(square: int)
signal square_pressed(square: int)
signal piece_dropped(from_square: int, to_square: int)

var camera: Camera3D
var light_material: StandardMaterial3D
var dark_material: StandardMaterial3D
var white_piece_material: StandardMaterial3D
var black_piece_material: StandardMaterial3D
var selected_material: StandardMaterial3D
var candidate_material: StandardMaterial3D
var drop_target_material: StandardMaterial3D
var fog_material: StandardMaterial3D
var piece_nodes: Dictionary = {}
var fog_nodes: Dictionary = {}
var highlight_nodes: Dictionary = {}
var current_view: Dictionary = {}
var reduced_motion := false
var elapsed := 0.0
var highlighted_candidates: Array[int] = []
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
	_create_materials()
	_build_board()


func _process(delta: float) -> void:
	if reduced_motion:
		return
	elapsed += delta
	for square in fog_nodes:
		var node: MeshInstance3D = fog_nodes[square]
		node.position.y = 0.43 + sin(elapsed * 1.7 + int(square) * 0.83) * 0.035


func set_view(view: Dictionary, motion_reduced := false) -> void:
	reduced_motion = motion_reduced
	current_view = view.duplicate(true)
	var next_pieces := {}
	for piece in view.get("pieces", []):
		next_pieces[int(piece.square)] = str(piece.code)
	var used_old := {}
	var next_nodes := {}
	var visible: Array = view.get("visible_squares", [])

	for square in next_pieces:
		var code: String = next_pieces[square]
		if piece_nodes.has(square) and str(piece_nodes[square].get_meta("code")) == code:
			next_nodes[square] = piece_nodes[square]
			used_old[square] = true
			continue
		var source_square := -1
		for old_square in piece_nodes:
			if used_old.has(old_square) or next_pieces.has(old_square):
				continue
			if str(piece_nodes[old_square].get_meta("code")) == code and visible.has(old_square) and visible.has(square):
				source_square = int(old_square)
				break
		if source_square >= 0:
			var reused: Node3D = piece_nodes[source_square]
			reused.scale = Vector3.ONE
			used_old[source_square] = true
			next_nodes[square] = reused
			if reduced_motion:
				reused.position = _piece_position(square)
			else:
				var tween := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
				tween.tween_property(reused, "position", _piece_position(square), 0.24)
		else:
			var created := _create_piece(code)
			created.position = _piece_position(square)
			add_child(created)
			next_nodes[square] = created

	for old_square in piece_nodes:
		if used_old.has(old_square):
			continue
		var old_node: Node3D = piece_nodes[old_square]
		if visible.has(old_square) and not reduced_motion:
			var tween := create_tween()
			tween.tween_property(old_node, "scale", Vector3.ZERO, 0.14)
			tween.tween_callback(old_node.queue_free)
		else:
			old_node.queue_free()
	piece_nodes = next_nodes
	_update_fog(visible)
	if drag_origin_square >= 0:
		var dragged_code := str(dragged_piece.get_meta("code", "")) if is_instance_valid(dragged_piece) else ""
		if not next_pieces.has(drag_origin_square) or str(next_pieces[drag_origin_square]) != dragged_code:
			_clear_drag_tracking()


func set_highlights(selected: int, candidates: Array) -> void:
	highlighted_candidates.clear()
	for candidate in candidates:
		highlighted_candidates.append(int(candidate))
	for square in highlight_nodes:
		highlight_nodes[square].visible = false
	if selected >= 0 and highlight_nodes.has(selected):
		highlight_nodes[selected].material_override = selected_material
		highlight_nodes[selected].scale = Vector3.ONE
		highlight_nodes[selected].visible = true
	for square in candidates:
		if highlight_nodes.has(square):
			highlight_nodes[square].material_override = candidate_material
			highlight_nodes[square].scale = Vector3(0.38, 1.0, 0.38)
			highlight_nodes[square].visible = true


func clear_highlights() -> void:
	set_highlights(-1, [])


func begin_piece_drag(square: int) -> void:
	if not pointer_down or not piece_nodes.has(square):
		return
	if drag_tween != null and drag_tween.is_valid():
		drag_tween.kill()
	dragged_piece = piece_nodes[square]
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
	if drag_hover_square >= 0 and highlighted_candidates.has(drag_hover_square) and highlight_nodes.has(drag_hover_square):
		highlight_nodes[drag_hover_square].material_override = candidate_material
		highlight_nodes[drag_hover_square].scale = Vector3(0.38, 1.0, 0.38)
	drag_hover_square = square
	if highlighted_candidates.has(square) and highlight_nodes.has(square):
		highlight_nodes[square].material_override = drop_target_material
		highlight_nodes[square].scale = Vector3(0.72, 1.0, 0.72)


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
	query.collision_mask = 1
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
	for piece in current_view.get("pieces", []):
		if int(piece.square) == square:
			piece_code = str(piece.code)
			break
	var movable: bool = not piece_code.is_empty() and piece_code[0] == str(current_view.get("color", "")) and current_view.get("turn", "") == current_view.get("color", "") and current_view.get("phase", "") == "active"
	Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND if movable else Input.CURSOR_ARROW)


func _create_materials() -> void:
	light_material = _material(Color("#d9c8a2"), 0.72, 0.05)
	dark_material = _material(Color("#374b5d"), 0.66, 0.15)
	white_piece_material = _material(Color("#f2ead7"), 0.36, 0.08)
	black_piece_material = _material(Color("#192532"), 0.3, 0.32)
	black_piece_material.emission_enabled = true
	black_piece_material.emission = Color("#203e52")
	black_piece_material.emission_energy_multiplier = 0.18
	selected_material = _material(Color("#ffd166"), 0.4, 0.0)
	selected_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	selected_material.albedo_color.a = 0.72
	candidate_material = _material(Color("#38d9a9"), 0.4, 0.0)
	candidate_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	candidate_material.albedo_color.a = 0.58
	drop_target_material = _material(Color("#9ef5d9"), 0.3, 0.0)
	drop_target_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	drop_target_material.albedo_color.a = 0.82
	fog_material = _material(Color(0.035, 0.075, 0.12, 0.9), 1.0, 0.0)
	fog_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fog_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fog_material.emission_enabled = true
	fog_material.emission = Color("#0a2033")
	fog_material.emission_energy_multiplier = 0.55


func _build_board() -> void:
	var base := MeshInstance3D.new()
	var base_mesh := BoxMesh.new()
	base_mesh.size = Vector3(9.0, 0.42, 9.0)
	base.mesh = base_mesh
	base.position.y = -0.22
	base.material_override = _material(Color("#14202c"), 0.5, 0.35)
	add_child(base)

	var square_mesh := BoxMesh.new()
	square_mesh.size = Vector3(0.98, 0.16, 0.98)
	var collision_shape := BoxShape3D.new()
	collision_shape.size = Vector3(0.98, 0.18, 0.98)
	var highlight_mesh := BoxMesh.new()
	highlight_mesh.size = Vector3(0.88, 0.035, 0.88)
	var fog_mesh := BoxMesh.new()
	fog_mesh.size = Vector3(0.96, 0.28, 0.96)

	for rank in range(8):
		for file in range(8):
			var square := rank * 8 + file
			var body := StaticBody3D.new()
			body.position = _square_position(square)
			body.set_meta("square", square)
			body.collision_layer = 1
			var mesh_instance := MeshInstance3D.new()
			mesh_instance.mesh = square_mesh
			mesh_instance.material_override = light_material if (file + rank) % 2 == 0 else dark_material
			body.add_child(mesh_instance)
			var collision := CollisionShape3D.new()
			collision.shape = collision_shape
			body.add_child(collision)
			add_child(body)

			var highlight := MeshInstance3D.new()
			highlight.mesh = highlight_mesh
			highlight.position = _square_position(square) + Vector3(0, 0.105, 0)
			highlight.visible = false
			highlight.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(highlight)
			highlight_nodes[square] = highlight

			var fog_tile := MeshInstance3D.new()
			fog_tile.mesh = fog_mesh
			fog_tile.position = _square_position(square) + Vector3(0, 0.43, 0)
			fog_tile.material_override = fog_material
			fog_tile.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(fog_tile)
			fog_nodes[square] = fog_tile

	for file in range(8):
		var file_label := Label3D.new()
		file_label.text = String.chr("A".unicode_at(0) + file)
		file_label.font_size = 36
		file_label.modulate = Color("#a9bed0")
		file_label.position = Vector3(file - 3.5, 0.04, -4.36)
		file_label.rotation_degrees = Vector3(-90, 0, 0)
		add_child(file_label)
	for rank in range(8):
		var rank_label := Label3D.new()
		rank_label.text = str(rank + 1)
		rank_label.font_size = 36
		rank_label.modulate = Color("#a9bed0")
		rank_label.position = Vector3(-4.36, 0.04, rank - 3.5)
		rank_label.rotation_degrees = Vector3(-90, 0, 0)
		add_child(rank_label)


func _update_fog(visible: Array) -> void:
	for square in fog_nodes:
		fog_nodes[square].visible = not visible.has(square)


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


func _square_position(square: int) -> Vector3:
	return Vector3(square % 8 - 3.5, 0.0, square / 8 - 3.5)


func _piece_position(square: int) -> Vector3:
	return _square_position(square) + Vector3(0, 0.13, 0)
