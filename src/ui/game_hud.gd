class_name GameHUD
extends CanvasLayer

signal play_local(options: Dictionary)
signal host_local(options: Dictionary)
signal join_local
signal host_steam(options: Dictionary)
signal join_steam(lobby_id: int)
signal invite_friend
signal ready_pressed
signal action_pressed(type: String)
signal promotion_chosen(piece: String)
signal reduced_motion_changed(enabled: bool)
signal flip_requested

var menu_panel: PanelContainer
var game_ui: Control
var title_label: Label
var turn_label: Label
var connection_label: Label
var white_clock: Label
var black_clock: Label
var history_label: RichTextLabel
var result_label: Label
var toast_label: Label
var control_hint: Label
var ready_button: Button
var rematch_button: Button
var invite_button: Button
var draw_button: Button
var accept_draw_button: Button
var decline_draw_button: Button
var promotion_panel: PanelContainer
var settings_panel: PanelContainer
var time_control: OptionButton
var color_choice: OptionButton
var lobby_id_input: LineEdit
var in_menu := true
var reduced_motion := false


func build() -> void:
	_create_game_ui()
	_create_menu()
	_create_promotion_panel()
	_create_settings_panel()
	show_menu()


func show_menu() -> void:
	in_menu = true
	menu_panel.visible = true
	game_ui.visible = false


func enter_game() -> void:
	in_menu = false
	menu_panel.visible = false
	game_ui.visible = true


func update_view(view: Dictionary) -> void:
	if view.is_empty():
		return
	enter_game()
	var color_name := "White" if view.get("color", "w") == "w" else "Black"
	var turn_name := "White" if view.get("turn", "w") == "w" else "Black"
	var phase: String = view.get("phase", "")
	if phase == "lobby":
		turn_label.text = "%s · Lobby" % color_name
		control_hint.text = "Ready up when both players are connected"
	elif phase == "active":
		turn_label.text = "%s view · %s to move%s" % [color_name, turn_name, " · CHECK" if view.get("in_check", false) else ""]
		control_hint.text = "Click a piece to preview moves · drag it onto a highlighted square" if view.get("turn", "") == view.get("color", "") else "Waiting for the opponent to move…"
	else:
		turn_label.text = "%s view · Match ended" % color_name
		control_hint.text = "Request a rematch or return to the lobby"
	var connection_text := str(view.get("connection", "connected")).capitalize()
	for player_id in view.get("players", {}):
		if not bool(view.players[player_id].connected):
			connection_text = "%s reconnecting…" % str(view.players[player_id].name)
			break
	connection_label.text = connection_text
	white_clock.text = "WHITE  " + _format_clock(int(view.get("clocks", {}).get("w", 0)))
	black_clock.text = "BLACK  " + _format_clock(int(view.get("clocks", {}).get("b", 0)))
	history_label.text = "[color=#91a8bb][b]OBSERVED MOVES[/b][/color]\n"
	var history: Array = view.get("history", [])
	for index in range(history.size()):
		history_label.text += "%d. %s\n" % [index + 1, history[index]]
	var final_result: Dictionary = view.get("result", {})
	if phase == "ended":
		result_label.text = _result_text(final_result)
		result_label.visible = true
	else:
		result_label.visible = false
	ready_button.visible = phase == "lobby"
	rematch_button.visible = phase == "ended"
	var offerer := str(view.get("draw_offer", ""))
	var offerer_color := str(view.get("players", {}).get(offerer, {}).get("color", ""))
	var opponent_offer := not offerer.is_empty() and offerer_color != str(view.get("color", ""))
	draw_button.visible = phase == "active" and offerer.is_empty()
	accept_draw_button.visible = phase == "active" and opponent_offer
	decline_draw_button.visible = phase == "active" and opponent_offer


func set_lobby_label(text: String) -> void:
	connection_label.text = text


func show_notice(message: String) -> void:
	toast_label.text = message
	toast_label.visible = true
	var tween := create_tween()
	tween.tween_interval(2.4)
	tween.tween_property(toast_label, "modulate:a", 0.0, 0.35)
	tween.tween_callback(func():
		toast_label.visible = false
		toast_label.modulate.a = 1.0
	)


func request_promotion() -> void:
	promotion_panel.visible = true


func selected_options() -> Dictionary:
	var base_ms := 0
	var increment_ms := 0
	match time_control.selected:
		1: base_ms = 5 * 60 * 1000
		2:
			base_ms = 10 * 60 * 1000
			increment_ms = 5 * 1000
		3:
			base_ms = 15 * 60 * 1000
			increment_ms = 10 * 1000
	var white_player := "host"
	if color_choice.selected == 1:
		white_player = "guest"
	elif color_choice.selected == 2:
		white_player = "random"
	return {"base_ms": base_ms, "increment_ms": increment_ms, "white_player": white_player}


func _create_game_ui() -> void:
	game_ui = Control.new()
	game_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(game_ui)

	var top := PanelContainer.new()
	top.position = Vector2(24, 20)
	top.size = Vector2(880, 76)
	top.add_theme_stylebox_override("panel", _panel_style(Color(0.035, 0.055, 0.08, 0.94), 16))
	game_ui.add_child(top)
	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 24)
	top.add_child(top_row)
	title_label = _label("FOG CHESS", 24, Color("#f3e7c9"))
	title_label.custom_minimum_size.x = 180
	top_row.add_child(title_label)
	turn_label = _label("Awaiting match", 18, Color("#d7e6ef"))
	turn_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(turn_label)
	white_clock = _label("WHITE  —", 18, Color("#f3e7c9"))
	black_clock = _label("BLACK  —", 18, Color("#91a8bb"))
	top_row.add_child(white_clock)
	top_row.add_child(black_clock)

	var right := PanelContainer.new()
	right.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	right.position = Vector2(-330, 112)
	right.size = Vector2(306, 570)
	right.add_theme_stylebox_override("panel", _panel_style(Color(0.035, 0.055, 0.08, 0.94), 16))
	game_ui.add_child(right)
	var right_box := VBoxContainer.new()
	right_box.add_theme_constant_override("separation", 12)
	right.add_child(right_box)
	connection_label = _label("Offline", 14, Color("#56d9b0"))
	right_box.add_child(connection_label)
	control_hint = _label("Click a piece to preview moves · drag it onto a highlighted square", 13, Color("#91a8bb"))
	control_hint.custom_minimum_size = Vector2(270, 42)
	control_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right_box.add_child(control_hint)
	history_label = RichTextLabel.new()
	history_label.bbcode_enabled = true
	history_label.fit_content = false
	history_label.scroll_active = true
	history_label.custom_minimum_size = Vector2(270, 350)
	history_label.add_theme_font_size_override("normal_font_size", 15)
	right_box.add_child(history_label)
	result_label = _label("", 20, Color("#ffd166"))
	result_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right_box.add_child(result_label)

	var actions := HBoxContainer.new()
	actions.position = Vector2(24, 710)
	actions.add_theme_constant_override("separation", 10)
	game_ui.add_child(actions)
	ready_button = _button("Ready", func(): ready_pressed.emit(), true)
	draw_button = _button("Offer draw", func(): action_pressed.emit("offer_draw"))
	accept_draw_button = _button("Accept draw", func(): action_pressed.emit("accept_draw"), true)
	decline_draw_button = _button("Decline draw", func(): action_pressed.emit("decline_draw"))
	var resign_button := _button("Resign", func(): action_pressed.emit("resign"))
	rematch_button = _button("Rematch", func(): action_pressed.emit("rematch"), true)
	invite_button = _button("Invite friend", func(): invite_friend.emit())
	var flip_button := _button("Flip board  F", func(): flip_requested.emit())
	var settings_button := _button("Settings", func(): settings_panel.visible = not settings_panel.visible)
	for button in [ready_button, draw_button, accept_draw_button, decline_draw_button, resign_button, rematch_button, invite_button, flip_button, settings_button]:
		actions.add_child(button)

	toast_label = _label("", 17, Color.WHITE)
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.position = Vector2(430, 112)
	toast_label.size = Vector2(500, 44)
	toast_label.add_theme_stylebox_override("normal", _panel_style(Color(0.08, 0.12, 0.17, 0.96), 12))
	toast_label.visible = false
	game_ui.add_child(toast_label)


func _create_menu() -> void:
	menu_panel = PanelContainer.new()
	menu_panel.set_anchors_preset(Control.PRESET_CENTER)
	menu_panel.position = Vector2(-270, -340)
	menu_panel.size = Vector2(540, 680)
	menu_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.025, 0.045, 0.07, 0.97), 24))
	add_child(menu_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	menu_panel.add_child(box)
	var heading := _label("FOG CHESS", 42, Color("#f3e7c9"))
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(heading)
	var subtitle := _label("The board remembers nothing you cannot see.", 16, Color("#91a8bb"))
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(subtitle)
	box.add_child(HSeparator.new())
	time_control = OptionButton.new()
	for label in ["No clock", "5 min", "10 min + 5 sec", "15 min + 10 sec"]:
		time_control.add_item(label)
	time_control.selected = 2
	box.add_child(_field("Time control", time_control))
	color_choice = OptionButton.new()
	for label in ["Host plays White", "Host plays Black", "Random colors"]:
		color_choice.add_item(label)
	box.add_child(_field("Colors", color_choice))
	box.add_child(_button("Play local hot-seat", func(): play_local.emit(selected_options()), true))
	box.add_child(_button("Host local pair", func(): host_local.emit(selected_options())))
	box.add_child(_button("Join local pair", func(): join_local.emit()))
	box.add_child(HSeparator.new())
	box.add_child(_button("Host private Steam game", func(): host_steam.emit(selected_options()), true))
	var join_row := HBoxContainer.new()
	lobby_id_input = LineEdit.new()
	lobby_id_input.placeholder_text = "Steam lobby ID"
	lobby_id_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	join_row.add_child(lobby_id_input)
	join_row.add_child(_button("Join", func():
		if lobby_id_input.text.is_valid_int():
			join_steam.emit(int(lobby_id_input.text))
	))
	box.add_child(join_row)
	var setup_note := _label("Steam buttons require matching GodotSteam and SteamMultiplayerPeer extensions. Local play works without Steam.", 13, Color("#71899c"))
	setup_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(setup_note)


func _create_promotion_panel() -> void:
	promotion_panel = PanelContainer.new()
	promotion_panel.set_anchors_preset(Control.PRESET_CENTER)
	promotion_panel.position = Vector2(-220, -75)
	promotion_panel.size = Vector2(440, 150)
	promotion_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.03, 0.055, 0.08, 0.99), 18))
	promotion_panel.visible = false
	add_child(promotion_panel)
	var box := VBoxContainer.new()
	promotion_panel.add_child(box)
	var label := _label("Choose promotion", 20, Color("#f3e7c9"))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(label)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	for piece in ["Q", "R", "B", "N"]:
		row.add_child(_button(piece, func(choice = piece):
			promotion_panel.visible = false
			promotion_chosen.emit(choice)
		, true))
	box.add_child(row)


func _create_settings_panel() -> void:
	settings_panel = PanelContainer.new()
	settings_panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	settings_panel.position = Vector2(-350, -300)
	settings_panel.size = Vector2(326, 220)
	settings_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.03, 0.055, 0.08, 0.99), 18))
	settings_panel.visible = false
	add_child(settings_panel)
	var box := VBoxContainer.new()
	settings_panel.add_child(box)
	box.add_child(_label("SETTINGS", 20, Color("#f3e7c9")))
	var motion := CheckBox.new()
	motion.text = "Reduced motion"
	motion.toggled.connect(func(enabled: bool):
		reduced_motion = enabled
		reduced_motion_changed.emit(enabled)
	)
	box.add_child(motion)
	var volume_label := _label("Audio volume", 14, Color("#91a8bb"))
	box.add_child(volume_label)
	var volume := HSlider.new()
	volume.min_value = -30
	volume.max_value = 0
	volume.value = -8
	volume.value_changed.connect(func(value: float): AudioServer.set_bus_volume_db(0, value))
	box.add_child(volume)
	var graphics := OptionButton.new()
	graphics.add_item("Balanced graphics")
	graphics.add_item("High graphics")
	graphics.item_selected.connect(func(index: int):
		get_viewport().msaa_3d = Viewport.MSAA_4X if index == 1 else Viewport.MSAA_DISABLED
	)
	box.add_child(graphics)
	var controls := _label("Camera: right-drag to orbit · wheel to zoom · F to flip\nControls: click a piece or drag it to a highlighted destination", 12, Color("#71899c"))
	controls.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(controls)


func _field(label_text: String, control: Control) -> Control:
	var box := VBoxContainer.new()
	box.add_child(_label(label_text.to_upper(), 12, Color("#71899c")))
	box.add_child(control)
	return box


func _label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label


func _button(text: String, callback: Callable, accent := false) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0, 44)
	button.add_theme_font_size_override("font_size", 15)
	button.add_theme_stylebox_override("normal", _panel_style(Color("#1f9d7a") if accent else Color("#183047"), 10))
	button.add_theme_stylebox_override("hover", _panel_style(Color("#2bbf95") if accent else Color("#24455f"), 10))
	button.pressed.connect(callback)
	return button


func _panel_style(color: Color, radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.corner_radius_top_left = radius
	style.corner_radius_top_right = radius
	style.corner_radius_bottom_left = radius
	style.corner_radius_bottom_right = radius
	style.content_margin_left = 18
	style.content_margin_right = 18
	style.content_margin_top = 14
	style.content_margin_bottom = 14
	return style


func _format_clock(milliseconds: int) -> String:
	if milliseconds <= 0:
		return "—"
	var seconds := milliseconds / 1000
	return "%02d:%02d" % [seconds / 60, seconds % 60]


func _result_text(final_result: Dictionary) -> String:
	var reason := str(final_result.get("reason", "match ended")).replace("_", " ").capitalize()
	if str(final_result.get("type", "")) == "aborted":
		return "MATCH ABORTED\n" + reason
	var winner := str(final_result.get("winner", ""))
	if winner.is_empty():
		return "DRAW\n" + reason
	return "%s WINS\n%s" % ["WHITE" if winner == "w" else "BLACK", reason]
