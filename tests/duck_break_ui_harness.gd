extends Node

var DuckBreakScript = preload("res://src/ui/duck_break.gd")
var failures: Array[String] = []
var assertions := 0
var duck_break
var input_probe: InputProbe


class InputProbe extends Node:
	var unhandled_count := 0

	func _unhandled_input(_event: InputEvent) -> void:
		unhandled_count += 1


func _ready() -> void:
	input_probe = InputProbe.new()
	add_child(input_probe)
	duck_break = DuckBreakScript.new()
	add_child(duck_break)
	duck_break.set_anchors_preset(Control.PRESET_TOP_LEFT)
	duck_break.size = Vector2(1280, 800)
	duck_break._layout()
	await get_tree().process_frame
	_test_availability_and_lifecycle()
	await _test_input_and_pause()
	await _test_layout_and_accessibility()
	_finish()


func _test_availability_and_lifecycle() -> void:
	_check(not duck_break.open(), "unavailable Duck Break refuses open")
	_check(not duck_break.visible, "unavailable Duck Break remains hidden")
	duck_break.set_available(true)
	_check(duck_break.open(), "available Duck Break opens")
	_check(duck_break.snapshot().open, "snapshot reports open state")
	var close_count := [0]
	duck_break.closed.connect(func(): close_count[0] += 1)
	duck_break.set_available(false)
	_check(not duck_break.snapshot().open and not duck_break.visible, "availability loss closes synchronously")
	_check(close_count[0] == 1, "availability loss emits one close")
	duck_break.set_available(true)
	duck_break.open()
	duck_break.close()
	_check(duck_break.snapshot().paused, "close pauses simulation")
	duck_break.reset_for_match()
	var after_reset: Dictionary = duck_break.snapshot()
	_check(after_reset.seed == 0 and after_reset.state.is_empty(), "reset clears seed and local run")


func _test_input_and_pause() -> void:
	duck_break.open()
	var before: Vector2 = duck_break.snapshot().crosshair
	duck_break._input(_key(KEY_RIGHT))
	_check(duck_break.snapshot().crosshair.x > before.x, "right key moves crosshair")
	_check(duck_break.accessibility_description.contains("Crosshair at") and duck_break.accessibility_description == duck_break.playfield.accessibility_description, "focused play surface announces dynamic aim state")
	var announced_aim: String = duck_break.accessibility_description
	duck_break._process(0.1)
	_check(duck_break.accessibility_description == announced_aim, "passive target animation does not flood the aim live region")
	get_viewport().push_input(_key(KEY_LEFT))
	await get_tree().process_frame
	_check(input_probe.unhandled_count == 0, "active Duck Break handles navigation before the board")
	get_viewport().push_input(_key(KEY_F))
	await get_tree().process_frame
	_check(input_probe.unhandled_count == 0, "active Duck Break blocks unrelated shortcuts from the board")
	var motion := InputEventMouseMotion.new()
	motion.position = duck_break.playfield.global_position + duck_break.playfield.size * Vector2(0.25, 0.25)
	duck_break._input(motion)
	_check(duck_break.snapshot().crosshair.distance_to(duck_break.playfield.size * Vector2(0.25, 0.25)) < 2.0, "mouse motion positions crosshair")
	var state_before: Dictionary = duck_break.snapshot().state
	duck_break._input(_key(KEY_SPACE))
	_check(duck_break.snapshot().state != state_before, "keyboard fire drives rules state")
	# Advance a deterministic spawn into the field and shoot its exposed local
	# coordinate through the mouse route. Rules own target placement and scoring.
	duck_break._process(0.25)
	duck_break._process(0.25)
	var ducks: Array = duck_break.snapshot().state.get("ducks", [])
	_check(not ducks.is_empty(), "rules spawn a target for mouse-hit coverage")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	var target: Dictionary = ducks[0] if not ducks.is_empty() else {"position": duck_break.snapshot().crosshair}
	click.position = duck_break.playfield.global_position + target.position
	duck_break._input(click)
	_check(int(duck_break.snapshot().summary.score) > 0, "mouse click on a duck records a hit")
	duck_break.set_reduced_motion(true)
	_check(duck_break.snapshot().reduced_motion, "reduced motion is exposed")
	duck_break._process(0.1)
	_check(is_equal_approx(float(duck_break.snapshot().state.motion_scale), 0.55), "reduced motion applies traversal-only speed to the rules state")
	duck_break._input(_key(KEY_ESCAPE))
	_check(not duck_break.snapshot().open, "Escape closes the blocking surface")
	var opener := Button.new()
	opener.text = "Open waiting game"
	add_child(opener)
	opener.grab_focus()
	duck_break.open()
	await get_tree().process_frame
	_check(get_viewport().gui_get_focus_owner() == duck_break, "opening moves focus to the play surface")
	duck_break.close_button.grab_focus()
	get_viewport().push_input(_key(KEY_ENTER))
	await get_tree().process_frame
	_check(not duck_break.snapshot().open, "focused close control remains keyboard operable")
	_check(get_viewport().gui_get_focus_owner() == opener, "closing restores focus to the opener")
	duck_break.open()
	var gamepad_back := InputEventJoypadButton.new()
	gamepad_back.button_index = JOY_BUTTON_B
	gamepad_back.pressed = true
	duck_break._input(gamepad_back)
	_check(not duck_break.snapshot().open, "gamepad B voluntarily leaves Duck Break")
	opener.queue_free()


func _test_layout_and_accessibility() -> void:
	duck_break.set_available(true)
	duck_break.open()
	for viewport_size in [Vector2(640, 400), Vector2(960, 600), Vector2(1280, 800), Vector2(1600, 900)]:
		duck_break.size = viewport_size
		duck_break._layout()
		await get_tree().process_frame
		var bounds := Rect2(Vector2.ZERO, viewport_size)
		var header := duck_break.score_label.get_parent().get_parent() as Control
		_check(bounds.encloses(duck_break.playfield.get_rect()), "%s playfield stays in bounds" % viewport_size)
		_check(bounds.encloses(header.get_global_rect()), "%s score header stays in bounds" % viewport_size)
		for stat in duck_break.score_label.get_parent().get_children():
			_check(header.get_global_rect().encloses(stat.get_global_rect()), "%s score header contains '%s'" % [viewport_size, stat.text])
		_check(bounds.encloses(duck_break.instruction_label.get_global_rect()), "%s instructions stay in bounds" % viewport_size)
		_check(bounds.encloses(duck_break.close_button.get_global_rect()), "%s close target stays in bounds" % viewport_size)
		_check(duck_break.close_button.size.y >= 44.0, "%s close target meets 44px minimum" % viewport_size)
	_check(duck_break.playfield.accessibility_name == "Duck Break playfield", "playfield has an accessible name")
	_check(duck_break.playfield.accessibility_live == 1, "playfield aim changes use a polite live region")
	_check(duck_break.playfield.accessibility_description.contains("Crosshair at") and duck_break.playfield.accessibility_description.contains("Ducks at"), "playfield exposes crosshair and target positions nonvisually")

	_check(duck_break.close_button.accessibility_description.contains("pauses"), "close control describes pause behavior")
	_check(duck_break.status_label.accessibility_live == 1, "status is a polite live region")
	_check(duck_break.score_label.accessibility_name == "Duck Break score", "score has an accessible name")


func _key(keycode: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.pressed = true
	event.keycode = keycode
	return event


func _check(condition: bool, label: String) -> void:
	assertions += 1
	if not condition:
		failures.append(label)


func _finish() -> void:
	if failures.is_empty():
		print("DUCK_BREAK_UI_PASS: %d assertions" % assertions)
	else:
		for failure in failures:
			push_error("DUCK_BREAK_UI_FAIL: " + failure)
		print("DUCK_BREAK_UI_FAIL: %d of %d assertions" % [failures.size(), assertions])
	get_tree().quit(0 if failures.is_empty() else 1)
