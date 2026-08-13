extends SceneTree

const SAMPLE_WIDTH := 48
const SAMPLE_HEIGHT := 30
const DEFAULT_MAX_MEAN_CHANNEL_DELTA := 0.03

var MainScript = preload("res://src/presentation/main.gd")
var EngineScript = preload("res://src/core/chess_engine.gd")
var failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var options := _parse_options()
	var case_name := str(options.get("case", ""))
	var output_path := str(options.get("output", ""))
	var scale := float(options.get("scale", "1.0"))
	if not _known_cases().has(case_name):
		_fail("unknown --case '%s'" % case_name)
	if output_path.is_empty() or not output_path.is_absolute_path():
		_fail("--output must be an absolute PNG path")
	if scale <= 0.0:
		_fail("--scale must be positive")
	if not failures.is_empty():
		_finish(case_name)
		return

	root.content_scale_factor = scale
	var main = MainScript.new()
	main.settings_path_override = "/private/tmp/fog-visual-regression-%s.cfg" % case_name
	main.suppress_first_match_explanation = true
	root.add_child(main)
	await process_frame
	await process_frame
	_configure_case(main, case_name)
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	_check_semantics(main, case_name)

	var image := root.get_texture().get_image()
	if image == null or image.is_empty():
		_fail("renderer returned an empty image")
	else:
		if image.get_width() != root.size.x or image.get_height() != root.size.y:
			_fail("capture dimensions %dx%d differ from viewport %dx%d" % [image.get_width(), image.get_height(), root.size.x, root.size.y])
		var image_stats := _image_stats(image)
		print("VISUAL_BASELINE_METRIC: %s %dx%d scale=%.2f luma_mean=%.3f luma_range=%.3f" % [case_name, image.get_width(), image.get_height(), scale, image_stats.mean, image_stats.range])
		if float(image_stats.range) < 0.08:
			_fail("capture has insufficient luminance range and may be blank")
		var save_error := image.save_png(output_path)
		if save_error != OK:
			_fail("could not save capture to %s (error %d)" % [output_path, save_error])
		var baseline_path := str(options.get("baseline", ""))
		if not baseline_path.is_empty():
			_compare_baseline(image, baseline_path, case_name)

	if FileAccess.file_exists(main.settings_path_override):
		DirAccess.remove_absolute(main.settings_path_override)
	main.queue_free()
	_finish(case_name)


func _parse_options() -> Dictionary:
	var parsed := {}
	for argument in OS.get_cmdline_user_args():
		if not argument.begins_with("--") or not argument.contains("="):
			continue
		var separator := argument.find("=")
		parsed[argument.substr(2, separator - 2)] = argument.substr(separator + 1)
	return parsed


func _known_cases() -> Array[String]:
	return ["menu", "selected", "handoff", "draw_offer", "promotion", "settings", "compact", "wide_black", "reduced_motion", "ui_scale_150", "ui_scale_200", "how_to_play_scale_200", "dungeon", "dungeon_compact", "deathmatch", "deathmatch_scale_200", "duck_break", "duck_break_compact", "duck_break_scale_200", "spectator"]



func _configure_case(main, case_name: String) -> void:
	main.reduced_motion = true
	main.camera_controller.reduced_motion = true
	if case_name == "menu":
		return
	if case_name == "how_to_play_scale_200":
		main.hud.show_how_to_play()
		return
	main.session.start_hotseat({"base_ms": 10 * 60 * 1000, "increment_ms": 5000})
	main.hud.reveal_handoff()
	var engine = EngineScript.new()
	match case_name:
		"selected":
			main._select_piece(engine.square("e2"))
		"handoff":
			main.session.send_action("move", {"from": engine.square("e2"), "to": engine.square("e4"), "promotion": "Q"})
		"draw_offer":
			main.session.send_action("offer_draw")
			main.hud.reveal_handoff()
		"promotion":
			main.session.controller.board_state = engine.from_fen("4k3/P7/8/8/8/8/8/4K3 w - - 0 1")
			main.session._emit_hotseat_view()
			main._select_piece(engine.square("a7"))
			main._attempt_destination(engine.square("a8"))
		"settings":
			main.hud.settings_panel.visible = true
		"dungeon", "dungeon_compact":
			main.session.send_action("descend", {"from": engine.square("e2")})
			main.hud.reveal_handoff()
			main.session.send_action("descend", {"from": engine.square("e7")})
			main.session.send_action("dungeon_move", {"from": engine.square("e7"), "to": engine.square("e5"), "promotion": "Q"})
			main.hud.reveal_handoff()
		"deathmatch", "deathmatch_scale_200":
			main.session.controller.board_state = engine.from_fen("4k3/8/8/4r3/8/8/8/K7 w - - 0 1")
			main.session.controller.dungeon_state = main.session.controller.dungeon_rules.new_state()
			main.session.controller.dungeon_state.open = true
			main.session.controller.dungeon_state.board[engine.square("e5")] = "wQ"
			main.session.controller.dungeon_state.board[engine.square("a8")] = "bP"
			main.session.controller._sync_variant_key()
			main.session._emit_hotseat_view()
			main.session.send_action("ascend", {"to": engine.square("e5")})
			# Freeze both authority time and the client-side marker tween so this
			# golden state stays bit-stable across renderer startup speeds.
			main.session.process_mode = Node.PROCESS_MODE_DISABLED
			main.hud.process_mode = Node.PROCESS_MODE_DISABLED
		"duck_break", "duck_break_compact", "duck_break_scale_200":
			main.session.mode = "enet_host"
			var waiting_view: Dictionary = main.presented_view.duplicate(true)
			waiting_view.turn = "b"
			main._apply_presented_view(waiting_view)
			main.hud.duck_break_button.pressed.emit()
			for _step in range(5):
				main.hud.duck_break._process(0.25)
			main.hud.duck_break.set_process(false)
		"spectator":
			var spectator_snapshot: Dictionary = main.session.controller.spectator_view()
			spectator_snapshot.spectator_count = 3
			main._on_view_updated(spectator_snapshot)

		"wide_black":
			main.session.send_action("move", {"from": engine.square("e2"), "to": engine.square("e4"), "promotion": "Q"})
			main.hud.reveal_handoff()
		"reduced_motion":
			main._select_piece(engine.square("g1"))
		"compact", "ui_scale_150", "ui_scale_200":
			pass


func _check_semantics(main, case_name: String) -> void:
	match case_name:
		"menu":
			_check(main.hud.menu_panel.visible and not main.hud.game_ui.visible, "menu case shows only the menu surface")
		"selected":
			_check(main.selected_square >= 0 and not main.candidates.is_empty(), "selected case exposes candidate highlights")
		"handoff":
			_check(main.hud.is_handoff_visible(), "handoff case keeps the next filtered view concealed")
		"draw_offer":
			_check(main.hud.draw_offer_banner.visible, "draw-offer case keeps response intent persistently visible")
			_check(main.hud.accept_draw_button.visible and main.hud.decline_draw_button.visible, "draw-offer case exposes both response actions")
		"promotion":
			_check(main.hud.promotion_screen.visible, "promotion case shows its blocking chooser")
		"settings":
			_check(main.hud.settings_panel.visible, "settings case shows persisted preference controls")
		"dungeon", "dungeon_compact":
			_check(str(main.presented_view.get("dungeon", {}).get("active_floor", "")) == "dungeon", "dungeon case presents the lower floor")
			_check(main.board_view.active_floor == "dungeon" and main.board_view.dungeon_root.visible, "dungeon case renders and activates the aligned lower board")
			_check(main.board_view.dungeon_piece_nodes.has(EngineScript.new().square("e2")), "dungeon case renders only the filtered friendly pawn below")
		"deathmatch", "deathmatch_scale_200":
			_check(main.hud.is_deathmatch_visible(), "deathmatch case shows the blocking timing duel")
			_check(main.hud.deathmatch_strike_button.visible and not main.hud.deathmatch_strike_button.disabled, "deathmatch attacker can submit the first strike")
		"duck_break", "duck_break_compact", "duck_break_scale_200":
			_check(main.hud.is_duck_break_visible(), "Duck Break case shows the waiting-only shooting surface")
			_check(main.hud.duck_break.snapshot().summary.target_count > 0, "Duck Break case renders at least one deterministic target")
			var duck_rect: Rect2 = main.hud.duck_break.get_global_rect()
			var duck_viewport: Vector2 = root.get_visible_rect().size
			_check(duck_rect.position.x >= 0.0 and duck_rect.position.y >= 0.0 and duck_rect.end.x <= duck_viewport.x and duck_rect.end.y <= duck_viewport.y, "Duck Break stays inside viewport: panel=%s viewport=%s" % [duck_rect, duck_viewport])
		"spectator":
			_check(main.spectator_view.is_visible(), "spectator case shows its opaque dual-perspective surface")
			_check(main.spectator_view.perspective_panels.w.visible and main.spectator_view.perspective_panels.b.visible, "spectator case keeps both filtered perspectives visible")
			_check(not main.hud.game_ui.visible and main.presented_view.is_empty(), "spectator case exposes no player interaction surface")

		"wide_black":
			_check(str(main.presented_view.get("color", "")) == "b", "wide case presents Black's filtered view")
			var engine = EngineScript.new()
			var h8_screen: Vector2 = main.camera_controller.camera.unproject_position(main.board_view._square_position(engine.square("h8")))
			var a8_screen: Vector2 = main.camera_controller.camera.unproject_position(main.board_view._square_position(engine.square("a8")))
			_check(h8_screen.x < a8_screen.x, "wide Black case preserves player-relative camera orientation")
		"reduced_motion":
			_check(main.reduced_motion and main.board_view.reduced_motion, "reduced-motion case disables board motion")
		"compact", "ui_scale_150", "ui_scale_200":
			_check(main.hud.game_ui.visible and not main.hud.menu_panel.visible, "%s case shows the active match" % case_name)
		"how_to_play_scale_200":
			_check(main.hud.how_to_play_screen.visible and main.hud.how_to_play_close_button.has_focus(), "200% explanation remains visible and keyboard focused")
	if case_name in ["ui_scale_150", "ui_scale_200"]:
		var right_rect: Rect2 = main.hud.right_panel.get_global_rect()
		var actions_rect: Rect2 = main.hud.actions_panel.get_global_rect()
		_check(not right_rect.intersects(actions_rect), "%s overlap: actions=%s right_rail=%s" % [case_name, actions_rect, right_rect])
	if case_name == "how_to_play_scale_200":
		var panel_rect: Rect2 = main.hud.how_to_play_panel.get_global_rect()
		var viewport_size: Vector2 = root.get_visible_rect().size
		_check(panel_rect.position.x >= 0.0 and panel_rect.position.y >= 0.0 and panel_rect.end.x <= viewport_size.x and panel_rect.end.y <= viewport_size.y, "200%% explanation stays inside viewport: panel=%s viewport=%s" % [panel_rect, viewport_size])
	if case_name == "deathmatch_scale_200":
		var deathmatch_rect: Rect2 = main.hud.deathmatch_panel.get_global_rect()
		var deathmatch_viewport: Vector2 = root.get_visible_rect().size
		_check(deathmatch_rect.position.x >= 0.0 and deathmatch_rect.position.y >= 0.0 and deathmatch_rect.end.x <= deathmatch_viewport.x and deathmatch_rect.end.y <= deathmatch_viewport.y, "200%% deathmatch stays inside viewport: panel=%s viewport=%s" % [deathmatch_rect, deathmatch_viewport])
	if case_name != "spectator":
		_check(not main.presented_view.is_empty(), "%s case has a filtered presentation view" % case_name)


func _image_stats(source: Image) -> Dictionary:
	var image: Image = source.duplicate()
	image.resize(SAMPLE_WIDTH, SAMPLE_HEIGHT, Image.INTERPOLATE_LANCZOS)
	var total := 0.0
	var minimum := 1.0
	var maximum := 0.0
	for y in range(image.get_height()):
		for x in range(image.get_width()):
			var color: Color = image.get_pixel(x, y)
			var luma: float = color.r * 0.2126 + color.g * 0.7152 + color.b * 0.0722
			total += luma
			minimum = minf(minimum, luma)
			maximum = maxf(maximum, luma)
	return {"mean": total / float(SAMPLE_WIDTH * SAMPLE_HEIGHT), "range": maximum - minimum}


func _compare_baseline(captured: Image, baseline_path: String, case_name: String) -> void:
	var baseline: Image = Image.load_from_file(baseline_path)
	if baseline == null or baseline.is_empty():
		_fail("could not load baseline %s" % baseline_path)
		return
	if baseline.get_size() != captured.get_size():
		_fail("baseline dimensions %s differ from capture %s" % [baseline.get_size(), captured.get_size()])
		return
	var sample_capture: Image = captured.duplicate()
	var sample_baseline: Image = baseline.duplicate()
	sample_capture.resize(SAMPLE_WIDTH, SAMPLE_HEIGHT, Image.INTERPOLATE_LANCZOS)
	sample_baseline.resize(SAMPLE_WIDTH, SAMPLE_HEIGHT, Image.INTERPOLATE_LANCZOS)
	var channel_delta := 0.0
	for y in range(SAMPLE_HEIGHT):
		for x in range(SAMPLE_WIDTH):
			var actual: Color = sample_capture.get_pixel(x, y)
			var expected: Color = sample_baseline.get_pixel(x, y)
			channel_delta += absf(actual.r - expected.r) + absf(actual.g - expected.g) + absf(actual.b - expected.b)
	var mean_delta := channel_delta / float(SAMPLE_WIDTH * SAMPLE_HEIGHT * 3)
	var maximum_delta := DEFAULT_MAX_MEAN_CHANNEL_DELTA
	var configured_delta := OS.get_environment("FOG_VISUAL_MAX_MEAN_DELTA")
	if configured_delta.is_valid_float() and float(configured_delta) > 0.0:
		maximum_delta = float(configured_delta)
	print("VISUAL_BASELINE_METRIC: %s mean_channel_delta=%.5f ceiling=%.5f" % [case_name, mean_delta, maximum_delta])
	if mean_delta > maximum_delta:
		_fail("mean channel delta %.5f exceeds %.5f; inspect the new render and update explicitly if intentional" % [mean_delta, maximum_delta])


func _check(condition: bool, message: String) -> void:
	if not condition:
		_fail(message)


func _fail(message: String) -> void:
	failures.append(message)


func _finish(case_name: String) -> void:
	if failures.is_empty():
		print("VISUAL_BASELINE_PASS: " + case_name)
		quit(0)
		return
	for failure in failures:
		push_error("VISUAL_BASELINE_FAIL: %s: %s" % [case_name, failure])
	print("VISUAL_BASELINE_FAIL: %s: %d checks failed" % [case_name, failures.size()])
	quit(1)
