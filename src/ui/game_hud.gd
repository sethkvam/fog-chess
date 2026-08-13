class_name GameHUD
extends CanvasLayer

var UserSettingsScript = preload("res://src/ui/user_settings.gd")
var DuckBreakScript = preload("res://src/ui/duck_break.gd")

signal play_local(options: Dictionary)
signal host_local(options: Dictionary)
signal join_local
signal host_steam(options: Dictionary)
signal join_steam(lobby_id: int)
signal spectate_steam(lobby_id: int)
signal invite_friend
signal ready_pressed
signal action_pressed(type: String)
signal promotion_chosen(piece: String)
signal promotion_cancelled
signal reduced_motion_changed(enabled: bool)
signal flip_requested
signal leave_requested
signal handoff_revealed
signal descend_requested
signal floor_toggle_requested
signal ascend_requested
signal deathmatch_strike_requested

var menu_panel: PanelContainer
var menu_scroll: ScrollContainer
var game_ui: Control
var top_panel: PanelContainer
var right_panel: PanelContainer
var actions_panel: PanelContainer
var actions_scroll: ScrollContainer
var actions_flow: HBoxContainer
var title_label: Label
var turn_label: Label
var connection_label: Label
var lobby_detail_label: Label
var draw_offer_banner: Label
var dungeon_status_label: Label
var white_clock: Label
var black_clock: Label
var history_label: RichTextLabel
var result_label: Label
var toast_label: Label
var toast_tween: Tween
var control_hint: Label
var ready_button: Button
var rematch_button: Button
var invite_button: Button
var draw_button: Button
var accept_draw_button: Button
var decline_draw_button: Button
var resign_button: Button
var leave_button: Button
var descend_button: Button
var floor_toggle_button: Button
var ascend_button: Button
var duck_break_button: Button
var duck_break
var promotion_panel: PanelContainer
var promotion_screen: ColorRect
var settings_panel: PanelContainer
var motion_checkbox: CheckBox
var volume_slider: HSlider
var mute_checkbox: CheckBox
var graphics_choice: OptionButton
var handoff_cues_checkbox: CheckBox
var leave_confirmation: ConfirmationDialog
var handoff_screen: ColorRect
var handoff_label: Label
var handoff_button: Button
var deathmatch_screen: ColorRect
var deathmatch_panel: PanelContainer
var deathmatch_summary_label: Label
var deathmatch_turn_label: Label
var deathmatch_time_label: Label
var deathmatch_instruction_label: Label
var deathmatch_track: Control
var deathmatch_target: ColorRect
var deathmatch_marker: ColorRect
var deathmatch_strike_button: Button
var deathmatch_return_focus: Control
var deathmatch_attacker_attempts: Array[ColorRect] = []
var deathmatch_defender_attempts: Array[ColorRect] = []
var how_to_play_screen: ColorRect
var how_to_play_panel: PanelContainer
var how_to_play_close_button: Button
var how_to_play_return_focus: Control
var time_control: OptionButton
var color_choice: OptionButton
var lobby_id_input: LineEdit
var advanced_join_row: HBoxContainer
var menu_status_label: Label
var menu_notice_label: Label
var menu_focus_target: Button
var board_focus_live: Label
var in_menu := true
var reduced_motion := false
var settings_store
var suppress_first_match_explanation := false
var how_to_play_is_first_match := false
var dungeon_view: Dictionary = {}
var descend_selection_available := false
var ascend_selection_available := false
var dungeon_phase := ""
var dungeon_own_turn := false
var deathmatch_view: Dictionary = {}
var deathmatch_local_color := ""
var deathmatch_marker_snapshot_ms := 0
var deathmatch_marker_snapshot_value := 0.0
var deathmatch_marker_snapshot_phase := 0.0
var deathmatch_result_signature := ""
var deathmatch_strike_available := false
var duck_break_available := false


func build(settings_path := "", suppress_first_match := false) -> void:
	suppress_first_match_explanation = suppress_first_match
	settings_store = UserSettingsScript.new(settings_path) if not settings_path.is_empty() else UserSettingsScript.new()
	settings_store.load()
	reduced_motion = settings_store.reduced_motion()
	_create_game_ui()
	_create_menu()
	_create_how_to_play()
	_create_promotion_panel()
	_create_settings_panel()
	_create_leave_confirmation()
	_create_deathmatch_overlay()
	_create_duck_break_overlay()
	_create_handoff_screen()
	get_viewport().size_changed.connect(_apply_responsive_layout)
	_apply_responsive_layout()
	show_menu()
	_apply_loaded_settings()
	if not suppress_first_match_explanation and not settings_store.first_match_explanation_dismissed():
		call_deferred("show_how_to_play", true)


func show_menu() -> void:
	in_menu = true
	clear_overlays()
	menu_panel.visible = true
	game_ui.visible = false
	call_deferred("focus_menu")


func clear_overlays() -> void:
	if leave_confirmation != null:
		leave_confirmation.hide()
	if settings_panel != null:
		settings_panel.visible = false
	if promotion_screen != null:
		promotion_screen.visible = false
	if how_to_play_screen != null:
		how_to_play_screen.visible = false
	if handoff_screen != null:
		handoff_screen.visible = false
	if deathmatch_screen != null:
		deathmatch_screen.visible = false
	if duck_break != null:
		duck_break.set_available(false)
	duck_break_available = false
	if duck_break_button != null:
		duck_break_button.visible = false
	if toast_label != null:
		toast_label.visible = false
	if toast_tween != null and toast_tween.is_valid():
		toast_tween.kill()
	toast_tween = null


func focus_menu() -> void:
	if menu_panel.visible and menu_focus_target != null:
		menu_focus_target.grab_focus()


func enter_game() -> void:
	in_menu = false
	menu_panel.visible = false
	game_ui.visible = true
	if menu_notice_label != null:
		menu_notice_label.visible = false


func set_spectator_mode(enabled: bool) -> void:
	if enabled:
		in_menu = false
		clear_overlays()
		menu_panel.visible = false
		game_ui.visible = false
	elif not in_menu:
		game_ui.visible = true


func update_view(view: Dictionary) -> void:
	if view.is_empty():
		return
	var incoming_dungeon = view.get("dungeon", {})
	dungeon_view = incoming_dungeon.duplicate(true) if incoming_dungeon is Dictionary else {}
	var incoming_deathmatch = view.get("deathmatch", {})
	deathmatch_view = incoming_deathmatch.duplicate(true) if incoming_deathmatch is Dictionary else {}
	deathmatch_local_color = str(view.get("color", ""))
	dungeon_phase = str(view.get("phase", ""))
	dungeon_own_turn = view.get("turn", "") == view.get("color", "")
	# Network delivery can race HUD construction during startup. Retain the
	# safe dungeon projection above, but do not touch controls until built.
	if game_ui == null:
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
		if not dungeon_own_turn:
			control_hint.text = "Waiting for the opponent to move…"
		elif str(dungeon_view.get("active_floor", "surface")) == "dungeon":
			control_hint.text = "Dungeon: each piece follows normal chess movement. On the opponent’s side, use Ascend here; an occupied ascent starts a deathmatch."
		else:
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
	connection_label.accessibility_description = connection_text
	lobby_detail_label.visible = phase == "lobby"
	lobby_detail_label.text = _lobby_summary(view) if phase == "lobby" else ""
	lobby_detail_label.accessibility_description = lobby_detail_label.text
	white_clock.text = "WHITE  " + _format_clock(int(view.get("clocks", {}).get("w", 0)))
	black_clock.text = "BLACK  " + _format_clock(int(view.get("clocks", {}).get("b", 0)))
	white_clock.accessibility_description = white_clock.text
	black_clock.accessibility_description = black_clock.text
	turn_label.accessibility_description = turn_label.text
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
	resign_button.visible = phase == "active"
	var offerer := str(view.get("draw_offer", ""))
	var offerer_color := str(view.get("players", {}).get(offerer, {}).get("color", ""))
	var opponent_offer := not offerer.is_empty() and offerer_color != str(view.get("color", ""))
	var offerer_name := str(view.get("players", {}).get(offerer, {}).get("name", "Opponent"))
	draw_offer_banner.text = "%s offered a draw. Accept or decline below." % offerer_name
	draw_offer_banner.accessibility_description = draw_offer_banner.text
	draw_offer_banner.visible = phase == "active" and opponent_offer
	draw_button.visible = phase == "active" and offerer.is_empty()
	accept_draw_button.visible = phase == "active" and opponent_offer
	decline_draw_button.visible = phase == "active" and opponent_offer
	invite_button.visible = bool(view.get("can_invite", false))
	_refresh_dungeon_presentation()
	_refresh_deathmatch_presentation()


func set_descend_selection_available(available: bool) -> void:
	descend_selection_available = available
	_refresh_dungeon_presentation()


func set_ascend_selection_available(available: bool) -> void:
	ascend_selection_available = available
	_refresh_dungeon_presentation()


func set_duck_break_available(available: bool) -> void:
	duck_break_available = available
	if duck_break_button != null:
		duck_break_button.visible = available
	if duck_break != null:
		duck_break.set_available(available)
	if available and control_hint != null:
		control_hint.text = "Waiting for the opponent to move… Play Duck Break while you wait."
	elif not available and control_hint != null and control_hint.text.contains("Play Duck Break"):
		control_hint.text = "Click a piece to preview moves · drag it onto a highlighted square" if dungeon_own_turn else "Waiting for the opponent to move…"


func reset_duck_break() -> void:
	if duck_break != null:
		duck_break.reset_for_match()


func is_duck_break_visible() -> bool:
	return duck_break != null and duck_break.visible


func _open_duck_break_from_button() -> void:
	if not duck_break_available or duck_break_button == null or not duck_break_button.visible or duck_break == null:
		return
	duck_break.open()


func _refresh_dungeon_presentation() -> void:
	if dungeon_status_label == null or descend_button == null or floor_toggle_button == null or ascend_button == null:
		return
	var is_open := bool(dungeon_view.get("open", false))
	var own_count := int(dungeon_view.get("own_count", 0))
	var active_floor := str(dungeon_view.get("active_floor", "surface"))
	if not is_open:
		dungeon_status_label.text = "Dungeon: Closed"
	elif own_count == 0:
		dungeon_status_label.text = "Dungeon: Open - entry available"
	else:
		dungeon_status_label.text = "Dungeon: Your underground pieces: %d" % own_count
	dungeon_status_label.accessibility_description = dungeon_status_label.text
	dungeon_status_label.visible = dungeon_phase == "active"

	var can_descend := bool(dungeon_view.get("can_descend", false))
	descend_button.visible = dungeon_phase == "active" and dungeon_own_turn and can_descend
	descend_button.disabled = not descend_selection_available
	var turn_cost := "This descent ends your turn." if bool(dungeon_view.get("descent_consumes_turn", true)) else "This descent is free."
	var selection_requirement := "Select an eligible surface piece first." if not descend_selection_available else "The selected surface piece can descend."
	var descend_description := "%s %s" % [selection_requirement, turn_cost]
	descend_button.tooltip_text = descend_description
	descend_button.accessibility_description = descend_description

	floor_toggle_button.visible = is_open
	floor_toggle_button.text = "View surface" if active_floor == "dungeon" else "View dungeon"
	var floor_description := "Switch to the surface board." if active_floor == "dungeon" else "Switch to your filtered dungeon board."
	floor_toggle_button.tooltip_text = floor_description
	floor_toggle_button.accessibility_description = floor_description

	ascend_button.visible = dungeon_phase == "active" and dungeon_own_turn and active_floor == "dungeon" and bool(dungeon_view.get("can_ascend", false))
	ascend_button.disabled = not ascend_selection_available
	ascend_button.tooltip_text = "Select an eligible underground piece first." if not ascend_selection_available else "Ascend at this dungeon square. An occupied ascent starts a deathmatch."
	ascend_button.accessibility_description = ascend_button.tooltip_text


func _refresh_deathmatch_presentation() -> void:
	if deathmatch_screen == null or deathmatch_strike_button == null:
		return
	var active := bool(deathmatch_view.get("active", false))
	if not active:
		_dismiss_deathmatch()
		return
	var was_visible := deathmatch_screen.visible
	if not was_visible and not is_handoff_visible():
		deathmatch_return_focus = get_viewport().gui_get_focus_owner() as Control
	deathmatch_screen.visible = true
	var role := str(deathmatch_view.get("role", ""))
	var own_contender := str(deathmatch_view.get("own_contender", "Your contender"))
	var opponent_contender := str(deathmatch_view.get("opponent_contender", "Opponent contender"))
	var attacker_piece := own_contender if role == "attacker" else opponent_contender
	var defender_piece := own_contender if role == "defender" else opponent_contender
	deathmatch_summary_label.text = "DEATHMATCH\nAttacker: %s · Defender: %s" % [attacker_piece, defender_piece]
	deathmatch_summary_label.accessibility_description = deathmatch_summary_label.text
	var current_color := str(deathmatch_view.get("current_color", ""))
	var participant := _deathmatch_color_name(current_color)
	deathmatch_turn_label.text = "%s to strike · You are the %s" % [participant, role if not role.is_empty() else "participant"]
	deathmatch_turn_label.accessibility_description = deathmatch_turn_label.text
	var attempt_counts = deathmatch_view.get("attempt_counts", {})
	var own_attempts := _deathmatch_count(attempt_counts, "own")
	var opponent_attempts := _deathmatch_count(attempt_counts, "opponent")
	_set_deathmatch_attempts(deathmatch_attacker_attempts, own_attempts if role == "attacker" else opponent_attempts)
	_set_deathmatch_attempts(deathmatch_defender_attempts, own_attempts if role == "defender" else opponent_attempts)
	var remaining = deathmatch_view.get("remaining_ms", {})
	var own_time := _deathmatch_time(remaining, "own")
	var opponent_time := _deathmatch_time(remaining, "opponent")
	deathmatch_time_label.text = "Attacker: %s · Defender: %s" % [_format_deathmatch_time(own_time if role == "attacker" else opponent_time), _format_deathmatch_time(own_time if role == "defender" else opponent_time)]
	deathmatch_time_label.accessibility_description = deathmatch_time_label.text
	deathmatch_instruction_label.text = "Press Strike when the marker is inside the target. Attacker strikes first; each side has three attempts."
	deathmatch_marker_snapshot_value = clampf(float(deathmatch_view.get("marker_value", 0.0)) / 100.0, 0.0, 1.0)
	deathmatch_marker_snapshot_phase = fposmod(float(deathmatch_view.get("marker_phase", 0.0)), 1.0)
	deathmatch_marker_snapshot_ms = Time.get_ticks_msec()
	_layout_deathmatch_meter(deathmatch_marker_snapshot_value)
	var strike_available := _can_request_deathmatch_strike()
	deathmatch_strike_button.disabled = not strike_available
	deathmatch_strike_button.text = "Strike now" if strike_available else "Waiting for %s" % participant
	deathmatch_strike_button.tooltip_text = "Submit one timing strike to the authority." if strike_available else "Wait for your turn to strike."
	deathmatch_strike_button.accessibility_description = deathmatch_strike_button.tooltip_text
	if strike_available and (not was_visible or not deathmatch_strike_available) and not is_handoff_visible():
		deathmatch_strike_button.grab_focus()
	deathmatch_strike_available = strike_available


func _dismiss_deathmatch() -> void:
	if deathmatch_screen == null or not deathmatch_screen.visible:
		return
	deathmatch_screen.visible = false
	deathmatch_strike_available = false
	var result = deathmatch_view.get("result", {})
	if result is Dictionary and not result.is_empty():
		var signature := JSON.stringify(result)
		if signature != deathmatch_result_signature:
			deathmatch_result_signature = signature
			show_notice(_deathmatch_result_copy(result))
	if is_instance_valid(deathmatch_return_focus) and deathmatch_return_focus.is_visible_in_tree() and not is_handoff_visible():
		deathmatch_return_focus.grab_focus()
	elif deathmatch_strike_button.has_focus():
		deathmatch_strike_button.release_focus()
	deathmatch_return_focus = null


func _can_request_deathmatch_strike() -> bool:
	return is_deathmatch_visible() and not is_handoff_visible() and bool(deathmatch_view.get("active", false)) and deathmatch_local_color == str(deathmatch_view.get("current_color", ""))


func _request_deathmatch_strike() -> void:
	if _can_request_deathmatch_strike():
		deathmatch_strike_requested.emit()


func _is_deathmatch_strike_event(event: InputEvent) -> bool:
	if not event.is_pressed():
		return false
	if event is InputEventKey and (event as InputEventKey).echo:
		return false
	if event.is_action_pressed("ui_accept"):
		return true
	return event is InputEventKey and (event as InputEventKey).keycode == KEY_SPACE


func _process(_delta: float) -> void:
	if not is_deathmatch_visible() or is_handoff_visible() or not bool(deathmatch_view.get("active", false)):
		return
	var phase := fposmod(deathmatch_marker_snapshot_phase + float(Time.get_ticks_msec() - deathmatch_marker_snapshot_ms) / 2000.0, 1.0)
	_layout_deathmatch_meter(_deathmatch_marker_value_for_phase(phase))


func _deathmatch_marker_value_for_phase(phase: float) -> float:
	var normalized := fposmod(phase, 1.0)
	return normalized * 2.0 if normalized <= 0.5 else 2.0 - normalized * 2.0


func _layout_deathmatch_meter(marker_value: float) -> void:
	if deathmatch_track == null or deathmatch_target == null or deathmatch_marker == null:
		return
	var width := deathmatch_track.size.x
	var height := deathmatch_track.size.y
	if width <= 0.0 or height <= 0.0:
		return
	var target_width := clampf(float(deathmatch_view.get("target_width", 16.0)) / 100.0, 0.0, 1.0)
	var target_center := clampf(float(deathmatch_view.get("target_center", 50.0)) / 100.0, 0.0, 1.0)
	var target_left := clampf(target_center - target_width * 0.5, 0.0, 1.0)
	var target_right := clampf(target_center + target_width * 0.5, 0.0, 1.0)
	deathmatch_target.position = Vector2(target_left * width, 6.0)
	deathmatch_target.size = Vector2((target_right - target_left) * width, maxf(4.0, height - 12.0))
	var marker_width := deathmatch_marker.size.x
	deathmatch_marker.position = Vector2(clampf(marker_value * width - marker_width * 0.5, 0.0, width - marker_width), 2.0)
	deathmatch_marker.size.y = maxf(4.0, height - 4.0)


func _set_deathmatch_attempts(indicators: Array[ColorRect], attempts: int) -> void:
	for index in range(indicators.size()):
		indicators[index].color = Color("#ffd166") if index < attempts else Color("#24455f")


func _deathmatch_count(attempt_counts, key: String) -> int:
	if not attempt_counts is Dictionary:
		return 0
	return clampi(int(attempt_counts.get(key, 0)), 0, 3)


func _deathmatch_time(remaining, key: String) -> int:
	if not remaining is Dictionary:
		return 0
	return int(remaining.get(key, 0))


func _deathmatch_color_name(color: String) -> String:
	return "White" if color == "w" else "Black" if color == "b" else "Current player"


func _format_deathmatch_time(milliseconds: int) -> String:
	return "%.1fs" % (maxi(milliseconds, 0) / 1000.0)


func _deathmatch_result_copy(result: Dictionary) -> String:
	var outcome := "%s %s" % [str(result.get("type", "")), str(result.get("reason", ""))]
	if outcome.contains("timeout") or outcome.contains("disconnect") or outcome.contains("tie") or outcome.contains("draw"):
		return "Deathmatch ended. Both pieces survived."
	var winner := str(result.get("winner_color", result.get("winner", "")))
	if winner in ["w", "b"]:
		return "Deathmatch resolved: %s piece survived." % _deathmatch_color_name(winner)
	return "Deathmatch ended. Both pieces survived."


func set_lobby_label(text: String) -> void:
	connection_label.text = text
	connection_label.accessibility_description = text
	if menu_status_label != null:
		menu_status_label.text = text
		menu_status_label.visible = not text.is_empty() and text != "Not in a match"


func show_notice(message: String) -> void:
	if in_menu and menu_notice_label != null:
		menu_notice_label.text = message
		menu_notice_label.accessibility_description = message
		menu_notice_label.visible = true
		return
	toast_label.text = message
	toast_label.visible = true
	if toast_tween != null and toast_tween.is_valid():
		toast_tween.kill()
	toast_tween = create_tween()
	toast_tween.tween_interval(2.4)
	toast_tween.tween_property(toast_label, "modulate:a", 0.0, 0.35)
	toast_tween.tween_callback(func():
		toast_label.visible = false
		toast_label.modulate.a = 1.0
		toast_tween = null
	)


func request_promotion() -> void:
	promotion_screen.visible = true
	promotion_panel.visible = true
	var buttons: Array[Node] = promotion_panel.find_children("", "Button", true, false)
	var first_button: Button = buttons.front() as Button
	if first_button != null:
		first_button.grab_focus()


func cancel_promotion() -> void:
	promotion_screen.visible = false
	promotion_panel.visible = false
	promotion_cancelled.emit()


func show_handoff(color: String) -> void:
	var color_name := "White" if color == "w" else "Black"
	set_duck_break_available(false)
	handoff_label.text = "PASS TO %s\n\nThe next player’s fog view is concealed." % color_name.to_upper()
	handoff_button.text = "Reveal %s's board" % color_name
	# The opaque screen is also an accessibility boundary: neither the stale
	# game HUD nor the menu remains navigable while a filtered view is queued.
	in_menu = false
	menu_panel.visible = false
	game_ui.visible = false
	settings_panel.visible = false
	promotion_screen.visible = false
	how_to_play_screen.visible = false
	leave_confirmation.hide()
	handoff_screen.visible = true
	handoff_button.grab_focus()


func reveal_handoff() -> void:
	if not is_handoff_visible():
		return
	handoff_revealed.emit()


func complete_handoff_reveal() -> void:
	handoff_screen.visible = false
	if handoff_button.has_focus():
		handoff_button.release_focus()
	_refresh_deathmatch_presentation()


func is_handoff_visible() -> bool:
	return handoff_screen != null and handoff_screen.visible


func is_deathmatch_visible() -> bool:
	return deathmatch_screen != null and deathmatch_screen.visible


func handoff_cues_enabled() -> bool:
	return settings_store != null and settings_store.handoff_cues_enabled()


func has_blocking_dialog() -> bool:
	return promotion_screen.visible or settings_panel.visible or is_handoff_visible() or is_deathmatch_visible() or is_duck_break_visible() or leave_confirmation.visible or how_to_play_screen.visible


func show_how_to_play(first_match := false) -> void:
	if first_match and (not in_menu or is_handoff_visible()):
		return
	how_to_play_is_first_match = first_match
	how_to_play_return_focus = get_viewport().gui_get_focus_owner()
	how_to_play_screen.visible = true
	how_to_play_close_button.grab_focus()


func hide_how_to_play() -> void:
	if not how_to_play_screen.visible:
		return
	how_to_play_screen.visible = false
	if how_to_play_is_first_match:
		how_to_play_is_first_match = false
		settings_store.set_first_match_explanation_dismissed(true)
		_persist_settings()
	if is_instance_valid(how_to_play_return_focus) and how_to_play_return_focus.is_visible_in_tree():
		how_to_play_return_focus.grab_focus()


func set_board_focus_description(text: String) -> void:
	board_focus_live.text = text
	board_focus_live.accessibility_description = text


func _unhandled_input(event: InputEvent) -> void:
	if _can_request_deathmatch_strike() and _is_deathmatch_strike_event(event):
		_request_deathmatch_strike()
		get_viewport().set_input_as_handled()
		return
	var cancel_pressed := event.is_action_pressed("ui_cancel") or (InputMap.has_action("board_nav_cancel") and event.is_action_pressed("board_nav_cancel"))
	if cancel_pressed and promotion_screen.visible:
		cancel_promotion()
		get_viewport().set_input_as_handled()
	elif cancel_pressed and how_to_play_screen.visible:
		hide_how_to_play()
		get_viewport().set_input_as_handled()
	elif cancel_pressed and settings_panel.visible:
		settings_panel.visible = false
		get_viewport().set_input_as_handled()
	elif cancel_pressed and not in_menu and not leave_confirmation.visible and not is_handoff_visible():
		var focus_owner := get_viewport().gui_get_focus_owner()
		if focus_owner != null and focus_owner is Control:
			focus_owner.release_focus()
			get_viewport().set_input_as_handled()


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
	# The HUD root covers the viewport for responsive layout, but its transparent
	# background must not consume board pointer events. Interactive panels and
	# blocking overlays remain normal STOP controls in their own bounds.
	game_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(game_ui)

	top_panel = PanelContainer.new()
	top_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.035, 0.055, 0.08, 0.94), 16))
	game_ui.add_child(top_panel)
	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 24)
	top_panel.add_child(top_row)
	title_label = _label("FOG CHESS", 24, Color("#f3e7c9"))
	title_label.custom_minimum_size.x = 150
	top_row.add_child(title_label)
	turn_label = _label("Awaiting match", 18, Color("#d7e6ef"))
	turn_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	turn_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	turn_label.accessibility_name = "Turn status"
	turn_label.accessibility_live = 1 # AccessibilityLiveMode: polite.
	top_row.add_child(turn_label)
	white_clock = _label("WHITE  —", 18, Color("#f3e7c9"))
	white_clock.accessibility_name = "White clock"
	black_clock = _label("BLACK  —", 18, Color("#91a8bb"))
	black_clock.accessibility_name = "Black clock"
	top_row.add_child(white_clock)
	top_row.add_child(black_clock)

	right_panel = PanelContainer.new()
	right_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.035, 0.055, 0.08, 0.94), 16))
	game_ui.add_child(right_panel)
	var right_scroll := ScrollContainer.new()
	right_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	right_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_panel.add_child(right_scroll)
	var right_box := VBoxContainer.new()
	right_box.add_theme_constant_override("separation", 12)
	right_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_scroll.add_child(right_box)
	connection_label = _label("Offline", 14, Color("#56d9b0"))
	connection_label.accessibility_name = "Connection status"
	connection_label.accessibility_live = 1 # AccessibilityLiveMode: polite.
	right_box.add_child(connection_label)
	lobby_detail_label = _label("", 13, Color("#b8c9d6"))
	lobby_detail_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lobby_detail_label.accessibility_name = "Lobby players and ready state"
	lobby_detail_label.visible = false
	right_box.add_child(lobby_detail_label)
	draw_offer_banner = _label("", 14, Color("#ffd166"))
	draw_offer_banner.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	draw_offer_banner.add_theme_stylebox_override("normal", _panel_style(Color(0.16, 0.11, 0.04, 0.96), 10, 10))
	draw_offer_banner.accessibility_name = "Pending draw offer"
	draw_offer_banner.accessibility_live = 1 # AccessibilityLiveMode: polite.
	draw_offer_banner.visible = false
	right_box.add_child(draw_offer_banner)
	dungeon_status_label = _label("", 14, Color("#b8c9d6"))
	dungeon_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dungeon_status_label.accessibility_name = "Dungeon status"
	dungeon_status_label.accessibility_live = 1 # AccessibilityLiveMode: polite.
	dungeon_status_label.visible = false
	right_box.add_child(dungeon_status_label)
	control_hint = _label("Click a piece to preview moves · drag it onto a highlighted square", 13, Color("#91a8bb"))
	control_hint.custom_minimum_size = Vector2(0, 42)
	control_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	control_hint.accessibility_name = "Board controls"
	right_box.add_child(control_hint)
	history_label = RichTextLabel.new()
	history_label.bbcode_enabled = true
	history_label.fit_content = false
	history_label.scroll_active = true
	history_label.custom_minimum_size = Vector2(0, 120)
	history_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	history_label.add_theme_font_size_override("normal_font_size", 15)
	history_label.accessibility_name = "Observed move history"
	history_label.accessibility_description = "Only moves this player has observed are listed."
	right_box.add_child(history_label)
	result_label = _label("", 20, Color("#ffd166"))
	result_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	result_label.accessibility_name = "Match result"
	result_label.accessibility_live = 1 # AccessibilityLiveMode: polite.
	right_box.add_child(result_label)

	actions_panel = PanelContainer.new()
	actions_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.035, 0.055, 0.08, 0.94), 12, 10))
	game_ui.add_child(actions_panel)
	actions_scroll = ScrollContainer.new()
	actions_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	actions_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	actions_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions_panel.add_child(actions_scroll)
	actions_flow = HBoxContainer.new()
	actions_flow.add_theme_constant_override("separation", 10)
	actions_scroll.add_child(actions_flow)
	ready_button = _button("Ready", func(): ready_pressed.emit(), true)
	duck_break_button = _button("Play Duck Break", _open_duck_break_from_button, true)
	duck_break_button.accessibility_name = "Play Duck Break while waiting"
	duck_break_button.accessibility_description = "Explicitly open a local shooting game while the opponent owns the chess turn. Choose Back to board whenever you want to leave."
	duck_break_button.tooltip_text = "Opens only when you choose it; leave anytime with Back to board, Escape, or gamepad B."


	duck_break_button.visible = false
	descend_button = _button("Descend into the dungeon", func(): descend_requested.emit(), true)
	descend_button.accessibility_name = "Descend into the dungeon"
	descend_button.visible = false
	floor_toggle_button = _button("View dungeon", func(): floor_toggle_requested.emit())
	floor_toggle_button.accessibility_name = "Dungeon floor view"
	floor_toggle_button.visible = false
	ascend_button = _button("Ascend here", func(): ascend_requested.emit(), true)
	ascend_button.accessibility_name = "Ascend here"
	ascend_button.visible = false
	draw_button = _button("Offer draw", func(): action_pressed.emit("offer_draw"))
	accept_draw_button = _button("Accept draw", func(): action_pressed.emit("accept_draw"), true)
	decline_draw_button = _button("Decline draw", func(): action_pressed.emit("decline_draw"))
	resign_button = _button("Resign", func(): action_pressed.emit("resign"))
	rematch_button = _button("Rematch", func(): action_pressed.emit("rematch"), true)
	invite_button = _button("Invite friend", func(): invite_friend.emit())
	invite_button.visible = false
	var flip_button := _button("Flip board  F", func(): flip_requested.emit())
	var how_button := _button("How to play", show_how_to_play)
	var settings_button := _button("Settings", func(): settings_panel.visible = not settings_panel.visible)
	leave_button = _button("Main menu", _request_leave)
	leave_button.tooltip_text = "Leave this match and return to the main menu"
	leave_button.accessibility_description = "Opens a confirmation before leaving the current match."
	for button in [ready_button, duck_break_button, descend_button, floor_toggle_button, ascend_button, draw_button, accept_draw_button, decline_draw_button, resign_button, rematch_button, invite_button, flip_button, how_button, settings_button, leave_button]:
		actions_flow.add_child(button)
	for phase_button in [ready_button, duck_break_button, descend_button, floor_toggle_button, ascend_button, draw_button, accept_draw_button, decline_draw_button, resign_button, rematch_button, invite_button]:
		phase_button.visible = false

	toast_label = _label("", 17, Color.WHITE)
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.position = Vector2(430, 112)
	toast_label.size = Vector2(500, 44)
	toast_label.add_theme_stylebox_override("normal", _panel_style(Color(0.08, 0.12, 0.17, 0.96), 12))
	toast_label.visible = false
	game_ui.add_child(toast_label)

	board_focus_live = _label("", 1, Color.TRANSPARENT)
	board_focus_live.position = Vector2(1, 1)
	board_focus_live.size = Vector2(1, 1)
	board_focus_live.mouse_filter = Control.MOUSE_FILTER_IGNORE
	board_focus_live.accessibility_name = "Chessboard focus"
	board_focus_live.accessibility_description = "Use the arrow keys to navigate board squares."
	board_focus_live.accessibility_live = 1 # AccessibilityLiveMode: polite.
	game_ui.add_child(board_focus_live)


func _create_menu() -> void:
	menu_panel = PanelContainer.new()
	menu_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	menu_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.025, 0.045, 0.07, 0.97), 24))
	add_child(menu_panel)
	menu_scroll = ScrollContainer.new()
	menu_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	menu_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	menu_panel.add_child(menu_scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 12)
	menu_scroll.add_child(box)
	var heading := _label("FOG CHESS", 42, Color("#f3e7c9"))
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(heading)
	var subtitle := _label("The board remembers nothing you cannot see.", 16, Color("#91a8bb"))
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(subtitle)
	box.add_child(HSeparator.new())
	time_control = OptionButton.new()
	time_control.accessibility_name = "Time control"
	for label in ["No clock", "5 min", "10 min + 5 sec", "15 min + 10 sec"]:
		time_control.add_item(label)
	time_control.selected = 2
	box.add_child(_field("Time control", time_control))
	color_choice = OptionButton.new()
	color_choice.accessibility_name = "Host color"
	for label in ["Host plays White", "Host plays Black", "Random colors"]:
		color_choice.add_item(label)
	box.add_child(_field("Colors", color_choice))
	menu_focus_target = _button("Play local hot-seat", func(): play_local.emit(selected_options()), true)
	box.add_child(menu_focus_target)
	box.add_child(_button("Host local pair", func(): host_local.emit(selected_options())))
	box.add_child(_button("Join local pair", func(): join_local.emit()))
	box.add_child(_button("How to play", show_how_to_play))
	box.add_child(HSeparator.new())
	box.add_child(_button("Host private Steam game", func(): host_steam.emit(selected_options()), true))
	var advanced_toggle := CheckBox.new()
	advanced_toggle.text = "Advanced / development connection"
	advanced_toggle.accessibility_description = "Shows raw Steam lobby ID entry intended for development and recovery."
	box.add_child(advanced_toggle)
	advanced_join_row = HBoxContainer.new()
	advanced_join_row.visible = false
	lobby_id_input = LineEdit.new()
	lobby_id_input.placeholder_text = "Steam lobby ID"
	lobby_id_input.accessibility_name = "Steam lobby ID"
	lobby_id_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	advanced_join_row.add_child(lobby_id_input)
	advanced_join_row.add_child(_button("Join", func():
		if lobby_id_input.text.is_valid_int():
			join_steam.emit(int(lobby_id_input.text))
	))
	var spectate_button := _button("Spectate", func():
		if lobby_id_input.text.is_valid_int():
			spectate_steam.emit(int(lobby_id_input.text))
	)
	spectate_button.accessibility_description = "Join the Steam lobby as a read-only spectator with both player fog perspectives shown side by side."
	advanced_join_row.add_child(spectate_button)
	advanced_toggle.toggled.connect(func(enabled: bool):
		advanced_join_row.visible = enabled
		if enabled:
			lobby_id_input.grab_focus()
	)
	box.add_child(advanced_join_row)
	var setup_note := _label("Steam buttons require matching GodotSteam and SteamMultiplayerPeer extensions. Local play works without Steam.", 13, Color("#71899c"))
	setup_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(setup_note)
	menu_status_label = _label("", 13, Color("#56d9b0"))
	menu_status_label.accessibility_name = "Connection progress"
	menu_status_label.accessibility_live = 1 # AccessibilityLiveMode: polite.
	menu_status_label.visible = false
	box.add_child(menu_status_label)
	menu_notice_label = _label("", 13, Color("#ffd166"))
	menu_notice_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	menu_notice_label.accessibility_name = "Recoverable connection error"
	menu_notice_label.accessibility_live = 1 # AccessibilityLiveMode: polite.
	menu_notice_label.visible = false
	box.add_child(menu_notice_label)


func _create_how_to_play() -> void:
	how_to_play_screen = ColorRect.new()
	how_to_play_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	how_to_play_screen.color = Color(0.01, 0.02, 0.03, 0.86)
	how_to_play_screen.mouse_filter = Control.MOUSE_FILTER_STOP
	how_to_play_screen.visible = false
	add_child(how_to_play_screen)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	how_to_play_screen.add_child(center)
	how_to_play_panel = PanelContainer.new()
	how_to_play_panel.custom_minimum_size = Vector2(620, 430)
	how_to_play_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.025, 0.045, 0.07, 0.99), 24))
	center.add_child(how_to_play_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	how_to_play_panel.add_child(box)
	var heading := _label("HOW FOG CHESS WORKS", 24, Color("#f3e7c9"))
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(heading)
	var explanation := Label.new()
	explanation.text = "Visibility\nYou always see your pieces and the squares they can see. Sliding pieces reveal through the first occupied square; pawns reveal forward movement squares and capture diagonals.\n\nMoves under fog\nHighlights are possibilities calculated only from what you can see. A hidden blocker or attack can still make a move illegal, so the authority replies only ‘Move rejected’ without identifying the hidden cause. ‘Opponent moved’ means you could not observe both ends of that move.\n\nDungeon\nSelect a surface piece and choose Descend into the dungeon. Each player may keep multiple underground pieces, with their counts never more than one apart. A descent uses your turn when the counts are equal and is free when you trail by one. Underground, each piece follows normal chess movement. You may ascend only on the opponent’s side.\n\nDeathmatch\nAn occupied ascent starts an alternating timing duel. Each player has three attempts and a 15-second time bank. Press Space, Enter, or Strike now when the marker reaches the target. Piece matchups modify the score: queen always defeats pawn, while skill can overturn every other mismatch. Timeout, disconnect, or tie leaves both pieces alive; a decisive winner keeps the contested square.\n\nDuck Break\nIn remote play, the game never opens automatically: activate Play Duck Break while the opponent owns the chess turn. Click ducks, or move the crosshair with arrows/WASD/D-pad and fire with Enter, Space, or gamepad A. Choose Back to board, press Escape, or press gamepad B to leave whenever you want; you may re-enter while still waiting. The local-only game also closes automatically when your turn begins and never changes the match.\n\nPrivate handoff\nIn hot-seat play, the next filtered view remains sealed—including status and announcements—until the receiving player chooses Reveal.\n\nPlay modes\nHot-seat shares one device. Local pair is a loopback development mode. Steam uses a private invite; raw lobby IDs are kept under Advanced for development and recovery."

	explanation.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	explanation.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	explanation.size_flags_vertical = Control.SIZE_EXPAND_FILL
	explanation.accessibility_name = "Fog Chess rules and play modes"
	var explanation_scroll := ScrollContainer.new()
	explanation_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	explanation_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	explanation_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(explanation_scroll)
	explanation_scroll.add_child(explanation)
	how_to_play_close_button = _button("Got it", hide_how_to_play, true)
	box.add_child(how_to_play_close_button)


func _create_promotion_panel() -> void:
	promotion_screen = ColorRect.new()
	promotion_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	promotion_screen.color = Color(0.01, 0.02, 0.03, 0.68)
	promotion_screen.mouse_filter = Control.MOUSE_FILTER_STOP
	promotion_screen.visible = false
	add_child(promotion_screen)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	promotion_screen.add_child(center)
	promotion_panel = PanelContainer.new()
	promotion_panel.custom_minimum_size = Vector2(440, 150)
	promotion_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.03, 0.055, 0.08, 0.99), 18))
	center.add_child(promotion_panel)
	var box := VBoxContainer.new()
	promotion_panel.add_child(box)
	var label := _label("Choose promotion", 20, Color("#f3e7c9"))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(label)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	for option in [{"code": "Q", "label": "Queen"}, {"code": "R", "label": "Rook"}, {"code": "B", "label": "Bishop"}, {"code": "N", "label": "Knight"}]:
		row.add_child(_button(option.label, func(choice = option.code):
			promotion_screen.visible = false
			promotion_panel.visible = false
			promotion_chosen.emit(choice)
		, true))
	box.add_child(row)
	var cancel := _button("Cancel", cancel_promotion)
	cancel.tooltip_text = "Cancel this promotion move"
	box.add_child(cancel)


func _create_settings_panel() -> void:
	settings_panel = PanelContainer.new()
	settings_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	settings_panel.size = Vector2(326, 330)
	settings_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.03, 0.055, 0.08, 0.99), 18))
	settings_panel.visible = false
	add_child(settings_panel)
	var box := VBoxContainer.new()
	settings_panel.add_child(box)
	box.add_child(_label("SETTINGS", 20, Color("#f3e7c9")))
	motion_checkbox = CheckBox.new()
	motion_checkbox.text = "Reduced motion"
	motion_checkbox.button_pressed = settings_store.reduced_motion()
	motion_checkbox.toggled.connect(func(enabled: bool):
		reduced_motion = enabled
		settings_store.set_reduced_motion(enabled)
		if duck_break != null:
			duck_break.set_reduced_motion(enabled)
		_persist_settings()
		reduced_motion_changed.emit(enabled)
	)
	box.add_child(motion_checkbox)
	var volume_label := _label("Audio volume", 14, Color("#91a8bb"))
	box.add_child(volume_label)
	volume_slider = HSlider.new()
	volume_slider.min_value = UserSettingsScript.AUDIO_DB_MIN
	volume_slider.max_value = UserSettingsScript.AUDIO_DB_MAX
	volume_slider.value = settings_store.audio_db()
	volume_slider.accessibility_name = "Audio volume in decibels"
	volume_slider.value_changed.connect(func(value: float):
		settings_store.set_audio_db(value)
		AudioServer.set_bus_volume_db(0, settings_store.audio_db())
		_persist_settings()
	)
	box.add_child(volume_slider)
	mute_checkbox = CheckBox.new()
	mute_checkbox.text = "Mute audio"
	mute_checkbox.button_pressed = settings_store.audio_muted()
	mute_checkbox.toggled.connect(func(enabled: bool):
		settings_store.set_audio_muted(enabled)
		AudioServer.set_bus_mute(0, enabled)
		_persist_settings()
	)
	box.add_child(mute_checkbox)
	graphics_choice = OptionButton.new()
	graphics_choice.accessibility_name = "Graphics preference"
	for label in ["Automatic graphics", "Performance graphics", "Quality graphics"]:
		graphics_choice.add_item(label)
	graphics_choice.selected = UserSettingsScript.GRAPHICS_PREFERENCES.find(settings_store.graphics_preference())
	graphics_choice.item_selected.connect(func(index: int):
		settings_store.set_graphics_preference(UserSettingsScript.GRAPHICS_PREFERENCES[index])
		_apply_graphics_preference()
		_persist_settings()
	)
	box.add_child(graphics_choice)
	handoff_cues_checkbox = CheckBox.new()
	handoff_cues_checkbox.text = "Handoff cues"
	handoff_cues_checkbox.tooltip_text = "Reserve independent audio cues for private pass-device handoffs"
	handoff_cues_checkbox.button_pressed = settings_store.handoff_cues_enabled()
	handoff_cues_checkbox.toggled.connect(func(enabled: bool):
		settings_store.set_handoff_cues_enabled(enabled)
		_persist_settings()
	)
	box.add_child(handoff_cues_checkbox)
	var controls := _label("Camera: right-drag to orbit · wheel to zoom · F to flip\nControls: click a piece or drag it to a highlighted destination", 12, Color("#71899c"))
	controls.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(controls)


func _create_leave_confirmation() -> void:
	leave_confirmation = ConfirmationDialog.new()
	leave_confirmation.title = "Leave match?"
	leave_confirmation.dialog_text = "Leave this match and return to the main menu?"
	leave_confirmation.ok_button_text = "Leave match"
	leave_confirmation.cancel_button_text = "Keep playing"
	leave_confirmation.accessibility_name = "Leave match confirmation"
	leave_confirmation.confirmed.connect(func(): leave_requested.emit())
	add_child(leave_confirmation)


func _request_leave() -> void:
	leave_confirmation.popup_centered(Vector2i(460, 220))


func _create_deathmatch_overlay() -> void:
	deathmatch_screen = ColorRect.new()
	deathmatch_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	deathmatch_screen.color = Color(0.01, 0.02, 0.03, 0.88)
	deathmatch_screen.mouse_filter = Control.MOUSE_FILTER_STOP
	deathmatch_screen.accessibility_name = "Deathmatch timing duel"
	deathmatch_screen.accessibility_description = "A private timing duel is active. Board controls are unavailable until it resolves."
	deathmatch_screen.visible = false
	add_child(deathmatch_screen)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	deathmatch_screen.add_child(center)
	deathmatch_panel = PanelContainer.new()
	deathmatch_panel.custom_minimum_size = Vector2(580, 400)
	deathmatch_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.025, 0.045, 0.07, 0.99), 24))
	center.add_child(deathmatch_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	deathmatch_panel.add_child(box)
	deathmatch_summary_label = _label("DEATHMATCH", 22, Color("#f3e7c9"))
	deathmatch_summary_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	deathmatch_summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	deathmatch_summary_label.accessibility_name = "Deathmatch contenders"
	deathmatch_summary_label.accessibility_live = 1 # AccessibilityLiveMode: polite.
	box.add_child(deathmatch_summary_label)
	deathmatch_turn_label = _label("", 16, Color("#ffd166"))
	deathmatch_turn_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	deathmatch_turn_label.accessibility_name = "Deathmatch turn"
	deathmatch_turn_label.accessibility_live = 1 # AccessibilityLiveMode: assertive.
	box.add_child(deathmatch_turn_label)
	box.add_child(_deathmatch_attempt_row("ATTACKER ATTEMPTS", deathmatch_attacker_attempts))
	box.add_child(_deathmatch_attempt_row("DEFENDER ATTEMPTS", deathmatch_defender_attempts))
	deathmatch_time_label = _label("", 15, Color("#b8c9d6"))
	deathmatch_time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	deathmatch_time_label.accessibility_name = "Deathmatch remaining time"
	deathmatch_time_label.accessibility_live = 1 # AccessibilityLiveMode: polite.
	box.add_child(deathmatch_time_label)
	deathmatch_track = Control.new()
	deathmatch_track.custom_minimum_size = Vector2(480, 42)
	deathmatch_track.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	deathmatch_track.accessibility_name = "Deathmatch timing meter"
	deathmatch_track.accessibility_description = "Strike when the moving marker reaches the target zone."
	box.add_child(deathmatch_track)
	var track_background := ColorRect.new()
	track_background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	track_background.color = Color("#183047")
	track_background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	deathmatch_track.add_child(track_background)
	deathmatch_target = ColorRect.new()
	deathmatch_target.color = Color("#1f9d7a")
	deathmatch_target.mouse_filter = Control.MOUSE_FILTER_IGNORE
	deathmatch_track.add_child(deathmatch_target)
	deathmatch_marker = ColorRect.new()
	deathmatch_marker.color = Color("#ffd166")
	deathmatch_marker.size = Vector2(6, 38)
	deathmatch_marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	deathmatch_track.add_child(deathmatch_marker)
	deathmatch_track.resized.connect(func(): _layout_deathmatch_meter(deathmatch_marker_snapshot_value))
	deathmatch_instruction_label = _label("", 14, Color("#91a8bb"))
	deathmatch_instruction_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	deathmatch_instruction_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	deathmatch_instruction_label.accessibility_name = "Deathmatch instructions"
	box.add_child(deathmatch_instruction_label)
	deathmatch_strike_button = _button("Strike now", _request_deathmatch_strike, true)
	deathmatch_strike_button.accessibility_name = "Strike now"
	box.add_child(deathmatch_strike_button)


func _deathmatch_attempt_row(label_text: String, indicators: Array[ColorRect]) -> Control:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	row.add_child(_label(label_text, 13, Color("#71899c")))
	for index in range(3):
		var indicator := ColorRect.new()
		indicator.custom_minimum_size = Vector2(16, 16)
		indicator.color = Color("#24455f")
		indicator.mouse_filter = Control.MOUSE_FILTER_IGNORE
		indicator.accessibility_name = "%s attempt %d" % [label_text.capitalize(), index + 1]
		row.add_child(indicator)
		indicators.append(indicator)
	return row


func _create_duck_break_overlay() -> void:
	duck_break = DuckBreakScript.new()
	duck_break.name = "DuckBreak"
	add_child(duck_break)
	duck_break.set_reduced_motion(reduced_motion)
	duck_break.set_available(false)


func _apply_responsive_layout(for_size := Vector2.ZERO) -> void:
	if top_panel == null:
		return
	var viewport_size := for_size
	if viewport_size == Vector2.ZERO:
		viewport_size = get_viewport().get_visible_rect().size
	var compact := viewport_size.x < 1200.0 or viewport_size.y < 720.0
	var edge := 16.0 if compact else 24.0
	var top_height := 72.0 if compact else 76.0
	var actions_height := 72.0
	actions_panel.reset_size()
	title_label.visible = viewport_size.x >= 720.0
	top_panel.position = Vector2(edge, edge)
	top_panel.size = Vector2(viewport_size.x - edge * 2.0, top_height)
	actions_panel.position = Vector2(edge, viewport_size.y - edge - actions_height)
	actions_panel.size = Vector2(viewport_size.x - edge * 2.0, actions_height)
	var rail_width := 180.0 if viewport_size.x < 720.0 else (260.0 if compact else 306.0)
	var rail_top := edge + top_height + 12.0
	var rail_bottom := actions_panel.position.y - 12.0
	right_panel.position = Vector2(viewport_size.x - edge - rail_width, rail_top)
	right_panel.size = Vector2(rail_width, max(120.0, rail_bottom - rail_top))
	history_label.custom_minimum_size.y = 120.0 if compact else 260.0
	var menu_size := Vector2(min(540.0, viewport_size.x - edge * 2.0), min(680.0, viewport_size.y - edge * 2.0))
	menu_panel.position = (viewport_size - menu_size) * 0.5
	menu_panel.size = menu_size
	var settings_size := Vector2(min(326.0, viewport_size.x - edge * 2.0), min(330.0, viewport_size.y - actions_height - edge * 3.0))
	settings_panel.position = Vector2(edge, viewport_size.y - edge * 2.0 - actions_height - settings_size.y)
	settings_panel.size = settings_size
	if how_to_play_panel != null:
		how_to_play_panel.custom_minimum_size = Vector2(min(620.0, viewport_size.x - edge * 2.0), min(430.0, viewport_size.y - edge * 2.0))
	if deathmatch_panel != null:
		deathmatch_panel.custom_minimum_size = Vector2(min(580.0, viewport_size.x - edge * 2.0), min(400.0, viewport_size.y - edge * 2.0))
	toast_label.position = Vector2(max(edge, (viewport_size.x - 500.0) * 0.5), rail_top)
	toast_label.size.x = min(500.0, viewport_size.x - edge * 2.0)


func _create_handoff_screen() -> void:
	handoff_screen = ColorRect.new()
	handoff_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	handoff_screen.color = Color("#07101b")
	handoff_screen.mouse_filter = Control.MOUSE_FILTER_STOP
	handoff_screen.visible = false
	add_child(handoff_screen)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	handoff_screen.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(520, 240)
	panel.add_theme_stylebox_override("panel", _panel_style(Color(0.025, 0.045, 0.07, 0.99), 24))
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 24)
	panel.add_child(box)
	handoff_label = _label("PASS TO THE NEXT PLAYER", 24, Color("#f3e7c9"))
	handoff_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(handoff_label)
	handoff_button = _button("Reveal board", reveal_handoff, true)
	box.add_child(handoff_button)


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


func _panel_style(color: Color, radius: int, padding := 14) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.corner_radius_top_left = radius
	style.corner_radius_top_right = radius
	style.corner_radius_bottom_left = radius
	style.corner_radius_bottom_right = radius
	style.content_margin_left = padding + 4
	style.content_margin_right = padding + 4
	style.content_margin_top = padding
	style.content_margin_bottom = padding
	return style


func _lobby_summary(view: Dictionary) -> String:
	var own_color := "White" if view.get("color", "w") == "w" else "Black"
	var lines: Array[String] = ["You are %s" % own_color]
	for player_id in view.get("players", {}):
		var player: Dictionary = view.players[player_id]
		var color_name := "White" if player.get("color", "w") == "w" else "Black"
		var connection := "connected" if player.get("connected", false) else "disconnected"
		var readiness := "ready" if player.get("ready", false) else "not ready"
		lines.append("%s · %s · %s · %s" % [str(player.get("name", color_name)), color_name, connection, readiness])
	var spectator_count := int(view.get("spectator_count", 0))
	if spectator_count > 0:
		lines.append("%d Steam friend%s watching" % [spectator_count, "" if spectator_count == 1 else "s"])
	return "\n".join(lines)


func _apply_loaded_settings() -> void:
	AudioServer.set_bus_volume_db(0, settings_store.audio_db())
	AudioServer.set_bus_mute(0, settings_store.audio_muted())
	_apply_graphics_preference()
	if duck_break != null:
		duck_break.set_reduced_motion(reduced_motion)


func _apply_graphics_preference() -> void:
	match settings_store.graphics_preference():
		"quality":
			get_viewport().msaa_3d = Viewport.MSAA_4X
		"auto":
			get_viewport().msaa_3d = Viewport.MSAA_2X
		_:
			get_viewport().msaa_3d = Viewport.MSAA_DISABLED


func _persist_settings() -> void:
	var result: Error = settings_store.save()
	if result != OK:
		show_notice("Settings could not be saved on this device.")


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
