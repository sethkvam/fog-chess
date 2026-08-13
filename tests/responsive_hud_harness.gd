extends Node

const TEST_SETTINGS_PATH := "/private/tmp/fog-responsive-hud-settings.cfg"

var HudScript = preload("res://src/ui/game_hud.gd")
var failures: Array[String] = []
var assertions := 0
var hud: GameHUD


func _ready() -> void:
	hud = HudScript.new()
	add_child(hud)
	if FileAccess.file_exists(TEST_SETTINGS_PATH):
		DirAccess.remove_absolute(TEST_SETTINGS_PATH)
	hud.build(TEST_SETTINGS_PATH, true)
	hud.enter_game()
	hud.update_view(_active_view())
	await get_tree().process_frame
	for viewport_size in [Vector2(960, 600), Vector2(1280, 800), Vector2(1600, 900)]:
		await _test_layout(viewport_size)
	hud.set_duck_break_available(false)
	await _test_leave_confirmation()
	await _test_accessibility_contract()
	await _test_how_to_play_and_lobby_state()
	await _test_duck_break_hud_contract()
	await _test_escape_releases_hud_focus()
	await _test_menu_focus_and_overlay_cleanup()
	_finish()


func _test_layout(viewport_size: Vector2) -> void:
	hud._apply_responsive_layout(viewport_size)
	hud.set_duck_break_available(true)
	await get_tree().process_frame
	await get_tree().process_frame
	hud._apply_responsive_layout(viewport_size)
	var viewport_rect := Rect2(Vector2.ZERO, viewport_size)
	_check(viewport_rect.encloses(hud.top_panel.get_rect()), "%s top status stays in the viewport" % viewport_size)
	_check(viewport_rect.encloses(hud.right_panel.get_rect()), "%s right rail stays in the viewport" % viewport_size)
	_check(viewport_rect.encloses(hud.actions_panel.get_rect()), "%s actions %s stay in the viewport" % [viewport_size, hud.actions_panel.get_rect()])
	_check(not hud.right_panel.get_rect().intersects(hud.actions_panel.get_rect()), "%s right rail does not overlap actions" % viewport_size)
	var action_rect := hud.actions_panel.get_global_rect()
	_check(action_rect.encloses(hud.actions_scroll.get_global_rect()), "%s action scroll surface stays inside its panel" % viewport_size)
	for child in hud.actions_flow.get_children():
		if child is Button and child.visible:
			_check(hud.actions_flow.get_global_rect().encloses(child.get_global_rect()), "%s action strip contains '%s'" % [viewport_size, child.text])
	_check(action_rect.encloses(hud.duck_break_button.get_global_rect()), "%s keeps the waiting-game action immediately visible" % viewport_size)
	hud.show_menu()
	await get_tree().process_frame
	_check(viewport_rect.encloses(hud.menu_panel.get_rect()), "%s menu stays in the viewport" % viewport_size)
	_check(hud.menu_panel.get_global_rect().encloses(hud.menu_scroll.get_global_rect()), "%s menu scroll surface stays inside its panel" % viewport_size)
	hud.enter_game()
	if viewport_size == Vector2(960, 600):
		await _test_compact_match_states(viewport_size)


func _test_compact_match_states(viewport_size: Vector2) -> void:
	var ended_view := _active_view()
	ended_view.phase = "ended"
	ended_view.result = {"type": "draw", "reason": "agreement"}
	hud.update_view(ended_view)
	await get_tree().process_frame
	_check(hud.leave_button.visible, "%s Main menu remains visible after the match" % viewport_size)
	_check(hud.actions_panel.get_global_rect().encloses(hud.leave_button.get_global_rect()), "%s ended-state Main menu remains inside actions" % viewport_size)
	var disconnected_view := _active_view()
	disconnected_view.players.guest.connected = false
	hud.update_view(disconnected_view)
	await get_tree().process_frame
	_check(hud.leave_button.visible, "%s Main menu remains visible while disconnected" % viewport_size)
	_check(hud.connection_label.text.contains("reconnecting"), "%s disconnected status remains readable" % viewport_size)
	hud.update_view(_active_view())


func _test_leave_confirmation() -> void:
	var leave_emissions := [0]
	hud.leave_requested.connect(func(): leave_emissions[0] += 1)
	hud.leave_button.pressed.emit()
	await get_tree().process_frame
	_check(hud.leave_confirmation.visible, "Main menu opens a leave confirmation")
	_check(leave_emissions[0] == 0, "opening leave confirmation does not leave immediately")
	hud.leave_confirmation.hide()
	_check(leave_emissions[0] == 0, "cancelling leave confirmation does not emit")
	hud.leave_button.pressed.emit()
	await get_tree().process_frame
	hud.leave_confirmation.confirmed.emit()
	_check(leave_emissions[0] == 1, "confirming leave emits exactly once")
	hud.leave_confirmation.hide()


func _test_accessibility_contract() -> void:
	_check(hud.turn_label.accessibility_name == "Turn status", "turn status has an accessible name")
	_check(hud.connection_label.accessibility_name == "Connection status", "connection status has an accessible name")
	_check(hud.history_label.accessibility_description.contains("observed"), "fog-safe move history has an accessible description")
	_check(hud.board_focus_live.accessibility_live == 1, "board focus uses a polite live region")
	hud.set_board_focus_description("White knight on f3. Valid destinations: d4, e5, g5, h4.")
	_check(hud.board_focus_live.text.begins_with("White knight on f3"), "board focus description updates the live region")
	_check(hud.duck_break_button.accessibility_name.contains("Duck Break"), "waiting-game action has a descriptive accessible name")


func _test_how_to_play_and_lobby_state() -> void:
	hud.show_menu()
	_check(not hud.advanced_join_row.visible, "raw Steam lobby ID entry is hidden behind the advanced affordance")
	hud.show_how_to_play()
	_check(hud.how_to_play_screen.visible and hud.has_blocking_dialog(), "How to play opens as a blocking accessible explanation")
	_check(hud.how_to_play_close_button.has_focus(), "How to play moves focus to its dismissal control")
	hud.hide_how_to_play()
	_check(not hud.how_to_play_screen.visible, "How to play can be dismissed")
	hud.show_how_to_play(true)
	hud.hide_how_to_play()
	_check(hud.settings_store.first_match_explanation_dismissed(), "first-match explanation dismissal is persisted")
	hud.show_notice("Steam join failed; try again.")
	_check(hud.menu_notice_label.visible and hud.menu_notice_label.text.contains("try again"), "recoverable connection failures remain visible on the menu")
	var lobby_view := _active_view()
	lobby_view.phase = "lobby"
	lobby_view.players.host.ready = true
	lobby_view.players.guest.ready = false
	hud.update_view(lobby_view)
	_check(hud.lobby_detail_label.visible, "lobby player details are visible before the match")
	_check(hud.lobby_detail_label.text.contains("You are White"), "lobby identifies the local assigned color")
	_check(hud.lobby_detail_label.text.contains("ready") and hud.lobby_detail_label.text.contains("not ready"), "lobby identifies each ready state")
	var draw_view := _active_view()
	draw_view.draw_offer = "guest"
	hud.update_view(draw_view)
	_check(hud.draw_offer_banner.visible and hud.draw_offer_banner.text.contains("offered a draw"), "pending draw intent remains visible outside the response buttons")
	_check(hud.accept_draw_button.visible and hud.decline_draw_button.visible, "persistent draw banner accompanies both response actions")


func _test_duck_break_hud_contract() -> void:
	hud.enter_game()
	hud.update_view(_active_view())
	hud.set_duck_break_available(true)
	_check(hud.duck_break_button.visible, "HUD can expose the optional waiting-game action")
	_check(not hud.is_duck_break_visible(), "availability never auto-opens the optional waiting game")
	hud.duck_break_button.grab_focus()
	await get_tree().process_frame
	_push_action("ui_accept", true)
	_push_action("ui_accept", false)
	await get_tree().process_frame
	_check(hud.is_duck_break_visible() and hud.has_blocking_dialog(), "focused entry-button activation opens Duck Break as a blocking play surface")
	hud.duck_break.close_button.pressed.emit()
	await get_tree().process_frame
	_check(not hud.is_duck_break_visible() and hud.duck_break_button.visible, "Back to board leaves Duck Break without removing the optional entry action")
	hud.duck_break_button.pressed.emit()
	hud.set_duck_break_available(false)
	_check(not hud.duck_break_button.visible and not hud.is_duck_break_visible(), "losing waiting eligibility synchronously closes Duck Break")


func _push_action(action: StringName, pressed: bool) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = pressed
	get_viewport().push_input(event)



func _test_escape_releases_hud_focus() -> void:
	hud.enter_game()
	hud.leave_button.grab_focus()
	await get_tree().process_frame
	_check(get_viewport().gui_get_focus_owner() == hud.leave_button, "HUD control can receive keyboard focus")
	var escape := InputEventAction.new()
	escape.action = "ui_cancel"
	escape.pressed = true
	hud._unhandled_input(escape)
	_check(get_viewport().gui_get_focus_owner() == null, "Escape releases ordinary HUD focus back to the board")


func _test_menu_focus_and_overlay_cleanup() -> void:
	hud.settings_panel.visible = true
	hud.show_menu()
	await get_tree().process_frame
	_check(not hud.settings_panel.visible, "returning to menu clears HUD overlays")
	_check(get_viewport().gui_get_focus_owner() == hud.menu_focus_target, "returning to menu focuses its primary action")


func _active_view() -> Dictionary:
	return {
		"phase": "active",
		"color": "w",
		"turn": "w",
		"connection": "connected",
		"players": {
			"host": {"color": "w", "name": "White", "connected": true},
			"guest": {"color": "b", "name": "Black", "connected": true},
		},
		"clocks": {"w": 600000, "b": 600000},
		"history": ["e2-e4", "e7-e5"],
		"draw_offer": "",
		"can_invite": true,
	}


func _check(condition: bool, label: String) -> void:
	assertions += 1
	if not condition:
		failures.append(label)


func _finish() -> void:
	if failures.is_empty():
		print("RESPONSIVE_HUD_PASS: %d assertions" % assertions)
	else:
		for failure in failures:
			push_error("RESPONSIVE_HUD_FAIL: " + failure)
		print("RESPONSIVE_HUD_FAIL: %d of %d assertions" % [failures.size(), assertions])
	if FileAccess.file_exists(TEST_SETTINGS_PATH):
		DirAccess.remove_absolute(TEST_SETTINGS_PATH)
	get_tree().quit(0 if failures.is_empty() else 1)
