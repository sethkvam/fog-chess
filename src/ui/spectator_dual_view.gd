class_name SpectatorDualView
extends CanvasLayer

## An opaque, read-only presentation of the two server-filtered spectator views.
## This component deliberately accepts only the spectator snapshot contract; it
## never joins, combines, or infers either player's hidden board information.

signal leave_requested

const BACKGROUND := Color("#07101b")
const CREAM := Color("#f3e7c9")
const MUTED := Color("#91a8bb")
const ACCENT := Color("#1f9d7a")
const SURFACE_LIGHT := Color("#d6c49a")
const SURFACE_DARK := Color("#607d91")
const FOG_LIGHT := Color("#10253a")
const FOG_DARK := Color("#0a1928")

var screen: ColorRect
var content: VBoxContainer
var title_label: Label
var match_status_label: Label
var spectator_count_label: Label
var perspectives_scroll: ScrollContainer
var perspectives_row: HBoxContainer
var main_menu_button: Button

# Public, test-friendly references. Keys are "w" and "b".
var perspective_panels := {}
var perspective_headings := {}
var perspective_statuses := {}
var floor_toggle_buttons := {}
var floor_labels := {}
var board_grids := {}
var board_cells := {}
var current_floor := {"w": "surface", "b": "surface"}
var snapshot: Dictionary = {}


func build() -> void:
	if screen != null:
		return
	layer = 30
	screen = ColorRect.new()
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.color = BACKGROUND
	screen.mouse_filter = Control.MOUSE_FILTER_STOP
	screen.accessibility_name = "Spectator match views"
	screen.accessibility_description = "Read-only White and Black fog perspectives are shown side by side."
	add_child(screen)

	content = VBoxContainer.new()
	content.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	content.add_theme_constant_override("separation", 10)
	screen.add_child(content)

	var header := HBoxContainer.new()
	header.custom_minimum_size.y = 48
	header.add_theme_constant_override("separation", 14)
	content.add_child(header)
	title_label = _label("SPECTATOR · DUAL FOG VIEW", 19, CREAM)
	title_label.accessibility_name = "Spectator mode"
	header.add_child(title_label)
	match_status_label = _label("Awaiting spectator snapshot", 14, MUTED)
	match_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	match_status_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	match_status_label.accessibility_name = "Spectator match status"
	match_status_label.accessibility_live = 1
	header.add_child(match_status_label)
	spectator_count_label = _label("", 13, MUTED)
	spectator_count_label.accessibility_name = "Spectator count"
	header.add_child(spectator_count_label)

	perspectives_scroll = ScrollContainer.new()
	perspectives_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	perspectives_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	perspectives_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	perspectives_scroll.accessibility_name = "White and Black board perspectives"
	perspectives_scroll.accessibility_description = "Scroll horizontally on compact displays. Both fog perspectives remain available."
	content.add_child(perspectives_scroll)
	perspectives_row = HBoxContainer.new()
	perspectives_row.add_theme_constant_override("separation", 16)
	perspectives_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	perspectives_scroll.add_child(perspectives_row)
	_create_perspective("w")
	_create_perspective("b")

	var footer := HBoxContainer.new()
	footer.custom_minimum_size.y = 54
	footer.alignment = BoxContainer.ALIGNMENT_END
	content.add_child(footer)
	main_menu_button = _button("Main menu", _request_leave)
	main_menu_button.accessibility_name = "Main menu"
	main_menu_button.accessibility_description = "Leave spectator mode and return to the main menu."
	footer.add_child(main_menu_button)

	get_viewport().size_changed.connect(_apply_responsive_layout)
	_apply_responsive_layout()
	hide_spectator()


func update_snapshot(incoming: Dictionary) -> void:
	if screen == null:
		build()
	if str(incoming.get("role", "")) != "spectator":
		reset()
		return
	var perspectives = incoming.get("perspectives", {})
	if not perspectives is Dictionary or not perspectives.has("w") or not perspectives.has("b"):
		reset()
		return
	snapshot = incoming.duplicate(true)
	for side in ["w", "b"]:
		var view = snapshot.perspectives.get(side, {})
		if not view is Dictionary:
			reset()
			return
		var dungeon = view.get("dungeon", {})
		if not dungeon is Dictionary or not bool(dungeon.get("open", false)):
			current_floor[side] = "surface"
		elif current_floor.get(side, "") not in ["surface", "dungeon"]:
			current_floor[side] = str(dungeon.get("active_floor", "surface"))
	_render_snapshot()


func show_spectator() -> void:
	if screen == null:
		build()
	visible = true
	screen.visible = true


func hide_spectator() -> void:
	if screen == null:
		return
	if main_menu_button != null and main_menu_button.has_focus():
		main_menu_button.release_focus()
	screen.visible = false
	visible = false


func reset() -> void:
	snapshot = {}
	current_floor = {"w": "surface", "b": "surface"}
	if screen != null:
		match_status_label.text = "Awaiting spectator snapshot"
		match_status_label.accessibility_description = match_status_label.text
		spectator_count_label.text = ""
		for side in ["w", "b"]:
			_render_perspective(side, {})
	hide_spectator()


func piece_at(side: String, square: int) -> String:
	if not board_cells.has(side) or square < 0 or square >= 64:
		return ""
	for cell in board_cells[side]:
		if int(cell.get_meta("square", -1)) == square:
			return str(cell.get_meta("piece", ""))
	return ""


func _create_perspective(side: String) -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _panel_style(Color("#0d1d2d"), 16, 12))
	panel.custom_minimum_size = Vector2(440, 430)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.accessibility_name = "%s fog perspective" % _color_name(side)
	perspectives_row.add_child(panel)
	perspective_panels[side] = panel

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 7)
	panel.add_child(box)
	var heading_row := HBoxContainer.new()
	heading_row.add_theme_constant_override("separation", 10)
	box.add_child(heading_row)
	var heading := _label("%s PERSPECTIVE" % _color_name(side).to_upper(), 17, CREAM)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.accessibility_name = "%s perspective heading" % _color_name(side)
	heading_row.add_child(heading)
	perspective_headings[side] = heading
	var floor_button := _button("View dungeon", func(): _toggle_floor(side), true)
	floor_button.custom_minimum_size = Vector2(120, 34)
	floor_button.accessibility_name = "%s floor view" % _color_name(side)
	heading_row.add_child(floor_button)
	floor_toggle_buttons[side] = floor_button

	var status := _label("", 13, MUTED)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.custom_minimum_size.y = 38
	status.accessibility_name = "%s perspective status" % _color_name(side)
	status.accessibility_live = 1
	box.add_child(status)
	perspective_statuses[side] = status
	var floor_label := _label("SURFACE · White-up" if side == "w" else "SURFACE · Black-up", 12, ACCENT)
	floor_label.accessibility_name = "%s board orientation" % _color_name(side)
	box.add_child(floor_label)
	floor_labels[side] = floor_label

	var grid := GridContainer.new()
	grid.columns = 8
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	grid.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	grid.accessibility_name = "%s filtered chessboard" % _color_name(side)
	grid.accessibility_description = "%s-oriented board. Dark fog squares are unavailable in this player's filtered snapshot." % _color_name(side)
	box.add_child(grid)
	board_grids[side] = grid
	board_cells[side] = []
	for _index in range(64):
		var cell := Label.new()
		cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cell.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_theme_font_size_override("font_size", 24)
		cell.accessibility_name = "%s board square" % _color_name(side)
		grid.add_child(cell)
		board_cells[side].append(cell)

	var coordinates := _label("Files and ranks follow the %s player's orientation." % _color_name(side), 11, MUTED)
	coordinates.accessibility_name = "%s board coordinates" % _color_name(side)
	box.add_child(coordinates)


func _render_snapshot() -> void:
	var phase := str(snapshot.get("phase", "active"))
	var turn := _color_name(str(snapshot.get("turn", "")))
	var result = snapshot.get("result", {})
	var result_text := _result_copy(result) if result is Dictionary and not result.is_empty() else ""
	match_status_label.text = "%s · %s%s" % [phase.capitalize(), turn + " to move" if not turn.is_empty() else "Waiting", " · " + result_text if not result_text.is_empty() else ""]
	match_status_label.accessibility_description = match_status_label.text
	var count = snapshot.get("spectator_count", null)
	spectator_count_label.text = "%d watching" % int(count) if count != null else "Read-only"
	spectator_count_label.accessibility_description = spectator_count_label.text
	for side in ["w", "b"]:
		_render_perspective(side, snapshot.perspectives.get(side, {}))
	show_spectator()


func _render_perspective(side: String, view: Dictionary) -> void:
	var color := _color_name(side)
	var dungeon = view.get("dungeon", {})
	if not dungeon is Dictionary:
		dungeon = {}
	var dungeon_open := bool(dungeon.get("open", false))
	var floor := str(current_floor.get(side, "surface"))
	if floor == "dungeon" and not dungeon_open:
		floor = "surface"
		current_floor[side] = floor
	var board_source = dungeon if floor == "dungeon" else view
	var turn_text := "%s to move" % _color_name(str(view.get("turn", snapshot.get("turn", ""))))
	var check_text := " · CHECK" if bool(view.get("in_check", false)) else ""
	var clock_text := _clock_copy(view.get("clocks", {}))
	var status_text := "%s%s · %s" % [turn_text, check_text, clock_text]
	if str(view.get("phase", snapshot.get("phase", "active"))) == "ended":
		status_text = _result_copy(view.get("result", snapshot.get("result", {})))
	perspective_statuses[side].text = status_text
	perspective_statuses[side].accessibility_description = "%s. This is only %s's filtered information." % [status_text, color]
	floor_labels[side].text = "%s · %s-up · filtered fog" % [floor.to_upper(), color]
	floor_labels[side].accessibility_description = "%s board, oriented with %s at the bottom." % [floor, color]
	var toggle: Button = floor_toggle_buttons[side]
	toggle.visible = dungeon_open
	toggle.text = "View surface" if floor == "dungeon" else "View dungeon"
	toggle.accessibility_description = "Switch this read-only %s perspective to the %s board." % [color, "surface" if floor == "dungeon" else "dungeon"]
	_render_board(side, view, board_source, floor)


func _render_board(side: String, view: Dictionary, board_source: Dictionary, floor: String) -> void:
	var visible_squares = board_source.get("visible_squares", [])
	if not visible_squares is Array:
		visible_squares = []
	var piece_map := {}
	var pieces = board_source.get("pieces", [])
	if pieces is Array:
		for piece in pieces:
			if piece is Dictionary:
				var square := int(piece.get("square", -1))
				if square >= 0 and square < 64:
					piece_map[square] = str(piece.get("code", ""))
	var ordered_squares := _ordered_squares(side)
	for index in range(64):
		var square: int = ordered_squares[index]
		var piece := str(piece_map.get(square, ""))
		var own_piece := not piece.is_empty() and piece.begins_with(side)
		var visible_square: bool = visible_squares.has(square) or own_piece
		var cell: Label = board_cells[side][index]
		cell.set_meta("square", square)
		cell.set_meta("piece", piece)
		cell.set_meta("floor", floor)
		cell.text = _piece_glyph(piece)
		cell.tooltip_text = "%s · %s" % [_square_name(square), _square_description(piece, visible_square, side)]
		cell.accessibility_name = "%s %s square" % [_color_name(side), _square_name(square)]
		cell.accessibility_description = "%s on the %s board: %s." % [_square_name(square), floor, _square_description(piece, visible_square, side)]
		cell.add_theme_stylebox_override("normal", _square_style(square, visible_square))
		cell.add_theme_color_override("font_color", CREAM if piece.is_empty() or piece.begins_with("w") else Color("#d6e5ef"))


func _toggle_floor(side: String) -> void:
	if snapshot.is_empty():
		return
	var view = snapshot.get("perspectives", {}).get(side, {})
	var dungeon = view.get("dungeon", {}) if view is Dictionary else {}
	if not dungeon is Dictionary or not bool(dungeon.get("open", false)):
		return
	current_floor[side] = "surface" if current_floor.get(side, "surface") == "dungeon" else "dungeon"
	_render_perspective(side, view)


func _apply_responsive_layout(for_size := Vector2.ZERO) -> void:
	if screen == null:
		return
	var viewport_size := for_size if for_size != Vector2.ZERO else get_viewport().get_visible_rect().size
	var edge := 14.0 if viewport_size.x < 1200.0 else 24.0
	content.position = Vector2(edge, edge)
	content.size = Vector2(maxf(1.0, viewport_size.x - edge * 2.0), maxf(1.0, viewport_size.y - edge * 2.0))
	var card_width := maxf(440.0, floor((viewport_size.x - edge * 2.0 - 16.0) * 0.5))
	var cell_size := clampf(floor(minf((viewport_size.y - 250.0) / 8.0, (card_width - 42.0) / 8.0)), 34.0, 52.0)
	for side in ["w", "b"]:
		perspective_panels[side].custom_minimum_size = Vector2(card_width, maxf(410.0, cell_size * 8.0 + 106.0))
		board_grids[side].custom_minimum_size = Vector2(cell_size * 8.0, cell_size * 8.0)
		for cell in board_cells[side]:
			cell.custom_minimum_size = Vector2(cell_size, cell_size)
			cell.add_theme_font_size_override("font_size", int(maxf(18.0, cell_size * 0.58)))
	perspectives_row.custom_minimum_size.x = card_width * 2.0 + 16.0


func _request_leave() -> void:
	leave_requested.emit()


func _ordered_squares(side: String) -> Array[int]:
	var squares: Array[int] = []
	var ranks = range(7, -1, -1) if side == "w" else range(0, 8)
	var files = range(0, 8) if side == "w" else range(7, -1, -1)
	for rank in ranks:
		for file in files:
			squares.append(rank * 8 + file)
	return squares


func _square_style(square: int, visible_square: bool) -> StyleBoxFlat:
	var file := square % 8
	var rank := square / 8
	var color := (SURFACE_LIGHT if (file + rank) % 2 == 0 else SURFACE_DARK) if visible_square else (FOG_LIGHT if (file + rank) % 2 == 0 else FOG_DARK)
	return _panel_style(color, 0, 1)


func _square_description(piece: String, visible_square: bool, side: String) -> String:
	if not visible_square:
		return "fogged; no information is available"
	if piece.is_empty():
		return "visible and empty"
	return "%s %s" % [_color_name(piece.left(1)), _piece_name(piece.right(1))]


func _piece_glyph(code: String) -> String:
	var glyphs := {"K": "♔", "Q": "♕", "R": "♖", "B": "♗", "N": "♘", "P": "♙"}
	if code.length() != 2:
		return ""
	var glyph := str(glyphs.get(code.right(1), "?"))
	return glyph if code.begins_with("w") else {"♔": "♚", "♕": "♛", "♖": "♜", "♗": "♝", "♘": "♞", "♙": "♟"}.get(glyph, glyph)


func _piece_name(letter: String) -> String:
	return {"K": "king", "Q": "queen", "R": "rook", "B": "bishop", "N": "knight", "P": "pawn"}.get(letter, "piece")


func _square_name(square: int) -> String:
	if square < 0 or square >= 64:
		return "unknown square"
	return "%s%d" % [char(97 + square % 8), square / 8 + 1]


func _clock_copy(clocks) -> String:
	if not clocks is Dictionary:
		return "Clocks unavailable"
	return "White %s · Black %s" % [_format_clock(int(clocks.get("w", 0))), _format_clock(int(clocks.get("b", 0)))]


func _format_clock(milliseconds: int) -> String:
	if milliseconds <= 0:
		return "—"
	var seconds := milliseconds / 1000
	return "%02d:%02d" % [seconds / 60, seconds % 60]


func _result_copy(result: Dictionary) -> String:
	if result.is_empty():
		return "Match ended"
	var winner := str(result.get("winner", ""))
	if winner in ["w", "b"]:
		return "%s wins" % _color_name(winner)
	var reason := str(result.get("reason", "match ended")).replace("_", " ")
	return reason.capitalize()


func _color_name(side: String) -> String:
	return "White" if side == "w" else "Black" if side == "b" else ""


func _label(text_value: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text_value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _button(text_value: String, callback: Callable, accent := false) -> Button:
	var button := Button.new()
	button.text = text_value
	button.custom_minimum_size = Vector2(0, 40)
	button.add_theme_font_size_override("font_size", 14)
	button.add_theme_stylebox_override("normal", _panel_style(ACCENT if accent else Color("#183047"), 9, 8))
	button.add_theme_stylebox_override("hover", _panel_style(Color("#2bbf95") if accent else Color("#24455f"), 9, 8))
	button.pressed.connect(callback)
	return button


func _panel_style(color: Color, radius: int, padding := 10) -> StyleBoxFlat:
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
