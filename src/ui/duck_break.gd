class_name DuckBreak
extends Control

## A local-only presentation adapter for DuckBreakRules.  This node deliberately
## receives no match view: Main decides whether it may be opened.

signal closed

const RULES_PATH := "res://src/minigame/duck_break_rules.gd"
const CROSSHAIR_STEP := 34.0
const REDUCED_MOTION_SPEED := 0.55

var playfield: Control
var close_button: Button
var score_label: Label
var status_label: Label
var combo_label: Label
var shells_label: Label
var reload_label: Label
var instruction_label: Label

var _rules: Object
var _state: Dictionary = {}
var _available := false
var _is_open := false
var _reduced_motion := false
var _seed := 0
var _crosshair := Vector2.ZERO
var _feedback_point := Vector2(-1000, -1000)
var _feedback_text := ""
var _feedback_ms := 0
var _built := false
var _return_focus: Control
var _announce_aim := false


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	accessibility_name = "Duck Break"
	accessibility_description = "Local shooting game shown only while waiting for the opponent's chess move."
	visible = false
	set_process(false)


func _ready() -> void:
	_ensure_built()
	resized.connect(_layout)
	_layout()


func set_available(available: bool) -> void:
	_available = available
	if not _available and _is_open:
		close()
	elif not _available:
		visible = false


func open() -> bool:
	_ensure_built()
	if not _available or not _ensure_rules():
		return false
	if _state.is_empty():
		_seed += 1
		_state = _rules.new_state(_seed)
	_return_focus = get_viewport().gui_get_focus_owner()
	_is_open = true
	visible = true
	set_process(true)
	_crosshair = playfield.size * 0.5 if playfield.size.length_squared() > 0.0 else Vector2(320, 220)
	_refresh_presentation()
	call_deferred("_focus_play_surface")
	return true


func close() -> void:
	if not _is_open:
		visible = false
		return
	_is_open = false
	set_process(false)
	visible = false
	_feedback_ms = 0
	closed.emit()
	if is_instance_valid(_return_focus) and _return_focus.is_visible_in_tree():
		_return_focus.call_deferred("grab_focus")
	_return_focus = null


func set_reduced_motion(enabled: bool) -> void:
	_reduced_motion = enabled
	queue_redraw()


func reset_for_match() -> void:
	if _is_open:
		close()
	_state = {}
	_seed = 0
	set_meta("best_score", 0)
	_crosshair = Vector2.ZERO
	_feedback_ms = 0
	_feedback_text = ""
	_refresh_presentation()


func snapshot() -> Dictionary:
	var summary := _summary()
	return {
		"available": _available,
		"open": _is_open,
		"reduced_motion": _reduced_motion,
		"seed": _seed,
		"state": _state.duplicate(true),
		"summary": summary,
		"crosshair": _crosshair,
		"paused": not _is_open,
	}


func _process(delta: float) -> void:
	if not _is_open or _rules == null:
		return
	var delta_ms: int = max(0, int(round(delta * 1000.0)))
	if delta_ms > 0:
		var tick_state := _state.duplicate(true)
		tick_state["motion_scale"] = REDUCED_MOTION_SPEED if _reduced_motion else 1.0
		_state = _rules.tick(tick_state, delta_ms, _rules_bounds())
	if _feedback_ms > 0:
		_feedback_ms = max(0, _feedback_ms - delta_ms)
	_refresh_presentation()
	queue_redraw()


func _input(event: InputEvent) -> void:
	if not _is_open:
		return
	if event is InputEventMouseMotion:
		var local: Vector2 = event.position - playfield.global_position
		if Rect2(Vector2.ZERO, playfield.size).has_point(local):
			_crosshair = _clamp_crosshair(local)
			_announce_aim = true
			get_viewport().set_input_as_handled()
			queue_redraw()
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var shot: Vector2 = event.position - playfield.global_position
		if Rect2(Vector2.ZERO, playfield.size).has_point(shot):
			_crosshair = _clamp_crosshair(shot)
			_announce_aim = true
			_shoot_at(_crosshair)
			get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton or event is InputEventMouseMotion:
		# Suppress board-camera wheel, drag, and hover routes outside the local
		# playfield while this full-screen surface is open.
		get_viewport().set_input_as_handled()
		return
	if not event.is_pressed():
		return
	if _is_cancel_event(event):
		close()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_focus_next") or event.is_action_pressed("ui_focus_prev"):
		return
	var direction := _direction_for_event(event)
	if direction != Vector2.ZERO:
		_crosshair = _clamp_crosshair(_crosshair + direction * CROSSHAIR_STEP)
		_announce_aim = true
		_refresh_presentation()
		get_viewport().set_input_as_handled()
		queue_redraw()
		return
	if _is_fire_event(event):
		if get_viewport().gui_get_focus_owner() == close_button:
			close()
			get_viewport().set_input_as_handled()
			return
		_shoot_at(_crosshair)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey or event is InputEventJoypadButton:
		# Keep unrelated gameplay shortcuts from acting on the chessboard behind
		# this blocking surface while still allowing Tab focus navigation above.
		get_viewport().set_input_as_handled()


func _ensure_built() -> void:
	if _built:
		return
	_built = true
	var dimmer := ColorRect.new()
	# Root drawing supplies the opaque surface. This transparent child keeps the
	# overlay's full-screen Control layering without covering procedural art.
	dimmer.color = Color.TRANSPARENT
	dimmer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dimmer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dimmer)
	playfield = Control.new()
	playfield.name = "playfield"
	playfield.mouse_filter = Control.MOUSE_FILTER_IGNORE
	playfield.accessibility_name = "Duck Break playfield"
	playfield.accessibility_description = "Shoot ducks with the mouse or move the crosshair with arrow keys or WASD."
	playfield.accessibility_live = 1
	add_child(playfield)
	var header := PanelContainer.new()
	header.add_theme_stylebox_override("panel", _panel_style(Color("#0b1b2aee"), 14, 12))
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(header)
	var stats := HBoxContainer.new()
	stats.add_theme_constant_override("separation", 16)
	header.add_child(stats)
	score_label = _label("SCORE 0000", 20, Color("#f3e7c9"))
	score_label.name = "score_label"
	score_label.accessibility_name = "Duck Break score"
	score_label.accessibility_live = 1
	stats.add_child(score_label)
	combo_label = _label("COMBO ×0", 16, Color("#ffd166"))
	combo_label.accessibility_name = "Hit combo"
	stats.add_child(combo_label)
	shells_label = _label("SHELLS ●●●", 16, Color("#d7e6ef"))
	shells_label.accessibility_name = "Shells remaining"
	stats.add_child(shells_label)
	reload_label = _label("READY", 14, Color("#56d9b0"))
	reload_label.accessibility_name = "Reload status"
	stats.add_child(reload_label)
	var best_label := _label("BEST 0000", 15, Color("#91a8bb"))
	best_label.name = "best_label"
	best_label.accessibility_name = "Best Duck Break score"
	stats.add_child(best_label)
	var footer := PanelContainer.new()
	footer.add_theme_stylebox_override("panel", _panel_style(Color("#0b1b2aee"), 14, 12))
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(footer)
	var footer_row := HBoxContainer.new()
	footer_row.add_theme_constant_override("separation", 12)
	footer.add_child(footer_row)
	status_label = _label("WAITING FOR DUCKS", 16, Color("#d7e6ef"))
	status_label.name = "status_label"
	status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_label.accessibility_name = "Duck Break status"
	status_label.accessibility_live = 1
	footer_row.add_child(status_label)
	close_button = _button("Back to board", close, false)
	close_button.name = "close_button"
	close_button.accessibility_name = "Close Duck Break"
	close_button.accessibility_description = "Returns to the chessboard and pauses Duck Break."
	footer_row.add_child(close_button)
	instruction_label = _label("Click to shoot · Arrows/WASD move · Enter/Space fire · Esc/B back", 13, Color("#91a8bb"))
	instruction_label.accessibility_name = "Duck Break controls"
	instruction_label.accessibility_description = instruction_label.text
	instruction_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(instruction_label)
	set_meta("best_label", best_label)


func _layout() -> void:
	if not _built:
		return
	var area := size
	if area.x <= 0.0 or area.y <= 0.0:
		return
	var edge: float = max(16.0, min(area.x, area.y) * 0.025)
	var header_height := 58.0
	var footer_height := 64.0
	var compact := area.x < 1100.0 or area.y < 680.0
	var extra_compact := area.x < 760.0
	if compact:
		header_height = 52.0
		footer_height = 58.0
	var stats := score_label.get_parent() as HBoxContainer
	stats.add_theme_constant_override("separation", 6 if extra_compact else 16)
	score_label.add_theme_font_size_override("font_size", 16 if extra_compact else 20)
	combo_label.add_theme_font_size_override("font_size", 11 if extra_compact else 16)
	shells_label.add_theme_font_size_override("font_size", 11 if extra_compact else 16)
	reload_label.add_theme_font_size_override("font_size", 10 if extra_compact else 14)
	var best_label := get_meta("best_label") as Label
	best_label.add_theme_font_size_override("font_size", 11 if extra_compact else 15)
	var header := score_label.get_parent().get_parent() as Control
	var footer := status_label.get_parent().get_parent() as Control
	header.position = Vector2(edge, edge)
	header.size = Vector2(area.x - edge * 2.0, header_height)
	footer.position = Vector2(edge, area.y - edge - footer_height)
	footer.size = Vector2(area.x - edge * 2.0, footer_height)
	playfield.position = Vector2(edge, edge + header_height + 12.0)
	playfield.size = Vector2(area.x - edge * 2.0, max(100.0, footer.position.y - (edge + header_height + 24.0)))
	instruction_label.position = Vector2(edge + 8.0, footer.position.y - 25.0)
	instruction_label.size = Vector2(area.x - edge * 2.0 - 16.0, 20.0)
	_crosshair = _clamp_crosshair(_crosshair if _crosshair != Vector2.ZERO else playfield.size * 0.5)
	queue_redraw()


func _ensure_rules() -> bool:
	if _rules != null:
		return true
	var script := load(RULES_PATH)
	if script == null:
		push_error("Duck Break rules are unavailable at " + RULES_PATH)
		return false
	_rules = script.new()
	return _rules != null


func _rules_bounds() -> Vector2:
	return playfield.size


func _shoot_at(point: Vector2) -> void:
	if _rules == null:
		return
	var result: Dictionary = _rules.shoot(_state, point)
	_state = result.get("state", _state).duplicate(true)
	if bool(result.get("accepted", false)):
		_feedback_point = point
		_feedback_text = "HIT +%d" % int(result.get("points", 0)) if bool(result.get("hit", false)) else "MISS"
		_feedback_ms = 550
	_refresh_presentation()
	queue_redraw()


func _summary() -> Dictionary:
	if _rules == null or _state.is_empty():
		return {"score": 0, "combo": 0, "shells": 3, "reload": 0, "targets": 0, "best": 0}
	var result: Dictionary = _rules.summary(_state)
	result["best"] = max(int(result.get("best", 0)), _best_score())
	return result


func _best_score() -> int:
	return int(get_meta("best_score", 0))


func _refresh_presentation() -> void:
	if not _built:
		return
	var info := _summary()
	var score := int(info.get("score", 0))
	if score > _best_score():
		set_meta("best_score", score)
	score_label.text = "SCORE %04d" % score
	combo_label.text = "COMBO ×%d" % int(info.get("combo", 0))
	var shells := int(info.get("shells", info.get("shell", 3)))
	shells_label.text = "SHELLS " + "●".repeat(clampi(shells, 0, 3)) + "○".repeat(3 - clampi(shells, 0, 3))
	var reload := int(info.get("reload", info.get("reload_ms", 0)))
	reload_label.text = "RELOADING" if reload > 0 else "READY"
	var best_label := get_meta("best_label") as Label
	best_label.text = "BEST %04d" % _best_score()
	status_label.text = _feedback_text if _feedback_ms > 0 else ("%d DUCKS IN FLIGHT" % int(info.get("targets", info.get("target_count", 0))))
	status_label.accessibility_description = status_label.text
	score_label.accessibility_description = score_label.text
	combo_label.accessibility_description = combo_label.text
	shells_label.accessibility_description = shells_label.text
	reload_label.accessibility_description = reload_label.text
	if _announce_aim:
		playfield.accessibility_description = _accessible_playfield_description()
		accessibility_description = playfield.accessibility_description
		_announce_aim = false


func _accessible_playfield_description() -> String:
	var description := "Crosshair at %d percent across and %d percent down." % [
		int(round(_crosshair.x / maxf(1.0, playfield.size.x) * 100.0)),
		int(round(_crosshair.y / maxf(1.0, playfield.size.y) * 100.0)),
	]
	var ducks: Array = _state.get("ducks", [])
	if ducks.is_empty():
		return description + " No ducks are in flight."
	var positions: Array[String] = []
	for duck_value in ducks:
		if not duck_value is Dictionary:
			continue
		var point := _duck_point(duck_value)
		positions.append("%d percent across and %d percent down" % [
			int(round(point.x / maxf(1.0, playfield.size.x) * 100.0)),
			int(round(point.y / maxf(1.0, playfield.size.y) * 100.0)),
		])
	return description + " Ducks at " + ", ".join(positions) + "."


func _draw() -> void:
	if not _is_open or playfield == null:
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color("#06101b"), true)
	var field := playfield.get_rect()
	draw_rect(field, Color("#58a9d1"), true)
	var horizon := field.position.y + field.size.y * 0.62
	draw_rect(Rect2(field.position.x, horizon, field.size.x, field.end.y - horizon), Color("#447f3e"), true)
	for stripe in range(7):
		var y := horizon + 12.0 + float(stripe) * (field.size.y - (horizon - field.position.y)) / 7.0
		draw_line(Vector2(field.position.x, y), Vector2(field.end.x, y - 18.0), Color("#356d36"), 2.0)
	draw_rect(Rect2(instruction_label.position - Vector2(4.0, 2.0), instruction_label.size + Vector2(8.0, 4.0)), Color("#0b1b2add"), true)
	_draw_ducks(field)
	var cross := field.position + _crosshair
	draw_arc(cross, 13.0, 0.0, TAU, 20, Color.WHITE, 2.0)
	draw_line(cross - Vector2(20, 0), cross + Vector2(20, 0), Color.WHITE, 2.0)
	draw_line(cross - Vector2(0, 20), cross + Vector2(0, 20), Color.WHITE, 2.0)
	if _feedback_ms > 0:
		draw_circle(field.position + _feedback_point, 26.0 * (1.0 - float(_feedback_ms) / 1000.0), Color("#ffd16688"), false, 3.0)
		draw_string(get_theme_default_font(), field.position + _feedback_point + Vector2(16, -20), _feedback_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color("#fff1bd"))


func _draw_ducks(field: Rect2) -> void:
	for duck_value in _state.get("ducks", _state.get("targets", [])):
		if not duck_value is Dictionary:
			continue
		var duck: Dictionary = duck_value
		var point := _duck_point(duck)
		if point.x < -50.0 or point.x > field.size.x + 50.0:
			continue
		var center := field.position + point
		var velocity_value: Variant = duck.get("velocity", Vector2(float(duck.get("vx", 1.0)), 0.0))
		var velocity_x: float = velocity_value.x if velocity_value is Vector2 else float(duck.get("vx", 1.0))
		var facing := -1.0 if velocity_x < 0.0 else 1.0
		var flap := 0.0 if _reduced_motion else sin(float(duck.get("wing_phase", 0.0)) * TAU) * 5.0
		var body := PackedVector2Array([center + Vector2(-16 * facing, 0), center + Vector2(-5 * facing, -9), center + Vector2(15 * facing, -3), center + Vector2(12 * facing, 7), center + Vector2(-10 * facing, 8)])
		draw_colored_polygon(body, Color("#172331"))
		draw_colored_polygon(PackedVector2Array([center + Vector2(-4 * facing, -3), center + Vector2(-22 * facing, -13 - flap), center + Vector2(-12 * facing, 5)]), Color("#24455f"))
		draw_colored_polygon(PackedVector2Array([center + Vector2(15 * facing, -2), center + Vector2(26 * facing, 2), center + Vector2(15 * facing, 5)]), Color("#ffd166"))
		draw_circle(center + Vector2(9 * facing, -5), 1.8, Color.WHITE)


func _duck_point(duck: Dictionary) -> Vector2:
	var value = duck.get("position", duck.get("point", duck.get("pos", Vector2(duck.get("x", 0.0), duck.get("y", 0.0)))))
	if value is Vector2:
		return value
	if value is Dictionary:
		return Vector2(float(value.get("x", 0.0)), float(value.get("y", 0.0)))
	if value is Array and value.size() >= 2:
		return Vector2(float(value[0]), float(value[1]))
	return Vector2.ZERO


func _clamp_crosshair(point: Vector2) -> Vector2:
	return Vector2(clampf(point.x, 14.0, max(14.0, playfield.size.x - 14.0)), clampf(point.y, 14.0, max(14.0, playfield.size.y - 14.0)))


func _direction_for_event(event: InputEvent) -> Vector2:
	if _action_pressed(event, "board_nav_up") or _key_pressed(event, KEY_UP) or _key_pressed(event, KEY_W): return Vector2.UP
	if _action_pressed(event, "board_nav_down") or _key_pressed(event, KEY_DOWN) or _key_pressed(event, KEY_S): return Vector2.DOWN
	if _action_pressed(event, "board_nav_left") or _key_pressed(event, KEY_LEFT) or _key_pressed(event, KEY_A): return Vector2.LEFT
	if _action_pressed(event, "board_nav_right") or _key_pressed(event, KEY_RIGHT) or _key_pressed(event, KEY_D): return Vector2.RIGHT
	return Vector2.ZERO


func _is_fire_event(event: InputEvent) -> bool:
	return _action_pressed(event, "board_nav_accept") or _key_pressed(event, KEY_ENTER) or _key_pressed(event, KEY_SPACE) or (event is InputEventJoypadButton and event.button_index == JOY_BUTTON_A)


func _is_cancel_event(event: InputEvent) -> bool:
	return event.is_action_pressed("ui_cancel") or _action_pressed(event, "board_nav_cancel") or _key_pressed(event, KEY_ESCAPE) or (event is InputEventJoypadButton and event.button_index == JOY_BUTTON_B)


func _action_pressed(event: InputEvent, action: StringName) -> bool:
	return InputMap.has_action(action) and event.is_action_pressed(action, true)


func _key_pressed(event: InputEvent, code: Key) -> bool:
	return event is InputEventKey and (event.keycode == code or event.physical_keycode == code)


func _focus_play_surface() -> void:
	if _is_open:
		grab_focus()



func _label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return label


func _button(text: String, callback: Callable, accent: bool) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(150, 44)
	button.add_theme_font_size_override("font_size", 15)
	button.add_theme_stylebox_override("normal", _panel_style(Color("#1f9d7a") if accent else Color("#183047"), 10, 8))
	button.add_theme_stylebox_override("hover", _panel_style(Color("#2bbf95") if accent else Color("#24455f"), 10, 8))
	button.pressed.connect(callback)
	return button


func _panel_style(color: Color, radius: int, padding: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.corner_radius_top_left = radius
	style.corner_radius_top_right = radius
	style.corner_radius_bottom_left = radius
	style.corner_radius_bottom_right = radius
	style.content_margin_left = padding
	style.content_margin_right = padding
	style.content_margin_top = padding
	style.content_margin_bottom = padding
	return style
