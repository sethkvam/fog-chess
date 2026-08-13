extends SceneTree

var SpectatorViewScript = preload("res://src/ui/spectator_dual_view.gd")
var failures: Array[String] = []
var assertions := 0
var spectator


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	spectator = SpectatorViewScript.new()
	root.add_child(spectator)
	spectator.build()
	spectator.update_snapshot(_snapshot())
	await process_frame
	_test_two_filtered_perspectives()
	_test_orientation_and_fog_separation()
	_test_status_and_dungeon_toggles()
	await _test_responsive_layouts()
	_test_lifecycle_and_read_only_exit()
	_finish()


func _test_two_filtered_perspectives() -> void:
	_check(spectator.is_visible(), "spectator view becomes visible after a valid snapshot")
	_check(spectator.perspective_panels.size() == 2 and spectator.perspective_panels.w.visible and spectator.perspective_panels.b.visible, "both perspectives are present simultaneously")
	_check(spectator.board_cells.w.size() == 64 and spectator.board_cells.b.size() == 64, "each perspective renders an eight by eight board")
	_check(spectator.perspective_headings.w.text.contains("WHITE") and spectator.perspective_headings.b.text.contains("BLACK"), "each board has a clear perspective heading")
	_check(spectator.main_menu_button.accessibility_description.contains("Leave spectator"), "read-only exit has an accessible description")


func _test_orientation_and_fog_separation() -> void:
	_check(int(spectator.board_cells.w[0].get_meta("square")) == 56, "White board starts at a8 for White-up orientation")
	_check(int(spectator.board_cells.w[63].get_meta("square")) == 7, "White board ends at h1 for White-up orientation")
	_check(int(spectator.board_cells.b[0].get_meta("square")) == 7, "Black board starts at h1 for Black-up orientation")
	_check(int(spectator.board_cells.b[63].get_meta("square")) == 56, "Black board ends at a8 for Black-up orientation")
	_check(spectator.piece_at("w", 42) == "bN", "White perspective shows its independently visible enemy knight")
	_check(spectator.piece_at("b", 42).is_empty(), "Black perspective does not inherit White-only enemy information")
	_check(spectator.piece_at("b", 18) == "wP", "Black perspective shows its own independently visible enemy pawn")
	_check(spectator.piece_at("w", 18).is_empty(), "White perspective does not inherit Black-only enemy information")
	var hidden_cell: Label = _cell_for("w", 7)
	_check(hidden_cell.accessibility_description.contains("fogged"), "hidden squares announce fog rather than a fabricated empty state")


func _test_status_and_dungeon_toggles() -> void:
	_check(spectator.match_status_label.text.contains("White to move"), "global spectator status includes turn state")
	_check(spectator.perspective_statuses.w.text.contains("CHECK"), "per-perspective check state remains visible")
	_check(spectator.perspective_statuses.b.text.contains("White 05:00"), "per-perspective clocks remain visible")
	_check(spectator.floor_toggle_buttons.w.visible and spectator.floor_toggle_buttons.b.visible, "open dungeon exposes independent read-only floor toggles")
	spectator.floor_toggle_buttons.w.pressed.emit()
	_check(spectator.current_floor.w == "dungeon" and spectator.current_floor.b == "surface", "White floor toggle does not change Black perspective")
	_check(spectator.piece_at("w", 27) == "wN", "White dungeon board renders its filtered dungeon pieces")
	_check(spectator.piece_at("b", 27).is_empty(), "White dungeon information is not merged into Black surface board")
	spectator.floor_toggle_buttons.b.pressed.emit()
	_check(spectator.current_floor.b == "dungeon", "Black floor toggle is independently available")
	_check(spectator.piece_at("b", 36) == "bB", "Black dungeon board renders its own filtered dungeon pieces")


func _test_responsive_layouts() -> void:
	for viewport_size in [Vector2(960, 600), Vector2(1440, 900)]:
		spectator._apply_responsive_layout(viewport_size)
		await process_frame
		_check(spectator.perspectives_row.visible and spectator.perspective_panels.w.visible and spectator.perspective_panels.b.visible, "%s keeps both perspectives side by side" % viewport_size)
		_check(spectator.perspectives_row.custom_minimum_size.x >= 896.0, "%s preserves a two-board minimum width" % viewport_size)
		_check(spectator.perspectives_scroll.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_AUTO, "%s retains horizontal scrolling for compact safety" % viewport_size)
		_check(spectator.board_grids.w.custom_minimum_size.x >= 272.0 and spectator.board_grids.b.custom_minimum_size.x >= 272.0, "%s retains usable board cells" % viewport_size)


func _test_lifecycle_and_read_only_exit() -> void:
	var leave_count := [0]
	spectator.leave_requested.connect(func(): leave_count[0] += 1)
	spectator.main_menu_button.pressed.emit()
	_check(leave_count[0] == 1, "Main menu emits the sole leave signal")
	_check(not spectator.has_signal("action_pressed") and not spectator.has_signal("move_requested"), "component exposes no game-action signals")
	spectator.hide_spectator()
	_check(not spectator.is_visible(), "hide_spectator hides the opaque screen")
	spectator.show_spectator()
	_check(spectator.is_visible(), "show_spectator restores the opaque screen")
	spectator.reset()
	_check(spectator.snapshot.is_empty() and not spectator.is_visible(), "reset clears private snapshots and hides the view")


func _cell_for(side: String, square: int) -> Label:
	for cell in spectator.board_cells[side]:
		if int(cell.get_meta("square", -1)) == square:
			return cell
	return Label.new()


func _snapshot() -> Dictionary:
	return {
		"role": "spectator",
		"match_id": "spectator-ui-test",
		"phase": "active",
		"turn": "w",
		"spectator_count": 3,
		"result": {},
		"perspectives": {
			"w": {
				"color": "w", "turn": "w", "phase": "active", "in_check": true,
				"clocks": {"w": 300000, "b": 298000},
				"visible_squares": [4, 12, 42],
				"pieces": [{"square": 4, "code": "wK"}, {"square": 12, "code": "wP"}, {"square": 42, "code": "bN"}],
				"dungeon": {"open": true, "active_floor": "dungeon", "visible_squares": [27], "pieces": [{"square": 27, "code": "wN"}]},
			},
			"b": {
				"color": "b", "turn": "w", "phase": "active", "in_check": false,
				"clocks": {"w": 300000, "b": 298000},
				"visible_squares": [60, 52, 18],
				"pieces": [{"square": 60, "code": "bK"}, {"square": 52, "code": "bP"}, {"square": 18, "code": "wP"}],
				"dungeon": {"open": true, "active_floor": "surface", "visible_squares": [36], "pieces": [{"square": 36, "code": "bB"}]},
			},
		},
	}


func _check(condition: bool, label: String) -> void:
	assertions += 1
	if not condition:
		failures.append(label)


func _finish() -> void:
	if failures.is_empty():
		print("SPECTATOR_UI_PASS: %d assertions" % assertions)
		quit(0)
	else:
		for failure in failures:
			push_error("SPECTATOR_UI_FAIL: " + failure)
		print("SPECTATOR_UI_FAIL: %d of %d assertions" % [failures.size(), assertions])
		quit(1)
