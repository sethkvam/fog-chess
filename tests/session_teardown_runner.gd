extends SceneTree

var SessionScript = preload("res://src/network/network_session.gd")
var failures: Array[String] = []
var assertions := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	await process_frame
	var session = SessionScript.new()
	root.add_child(session)
	await process_frame

	session.start_hotseat({"base_ms": 60000})
	_check(session.mode == "hotseat", "hot-seat session starts")
	_check(not session.current_view.is_empty(), "hot-seat publishes a current view")
	_check(not session.controller.match_id.is_empty(), "hot-seat owns an active match identifier")

	session.leave_match()
	_assert_reset(session, "first leave")

	# Repeating the public command must neither fail nor resurrect any session state.
	session.leave_match()
	_assert_reset(session, "second leave")

	# Packets and transport signals already queued before peer closure must not
	# repopulate an intentionally abandoned session.
	session._receive_view(JSON.stringify({"phase": "active", "match_id": "stale"}))
	session._receive_resume(99, "stale")
	session._on_server_disconnected()
	_assert_reset(session, "late callback")

	root.remove_child(session)
	session.queue_free()
	if failures.is_empty():
		print("TEARDOWN_PASS: %d assertions" % assertions)
		quit(0)
	else:
		for failure in failures:
			push_error("TEARDOWN_FAIL: " + failure)
		quit(1)


func _assert_reset(session, context: String) -> void:
	_check(session.mode == "idle", context + " resets mode")
	_check(session.local_player_id.is_empty(), context + " clears local player")
	_check(session.local_role.is_empty(), context + " clears assigned local role")
	_check(session.requested_role == session.ROLE_AUTO, context + " resets requested role to auto")
	_check(session.current_view.is_empty(), context + " clears filtered view")
	_check(session.local_sequences == {session.HOST_ID: 0, session.GUEST_ID: 0}, context + " resets action sequences")
	_check(session.peer_to_player.is_empty(), context + " clears peer mapping")
	_check(session.player_to_peer.is_empty(), context + " clears player mapping")
	_check(session.steam_peer == null, context + " releases Steam peer reference")
	_check(session.steam_lobby_id == 0, context + " clears Steam lobby identifier")
	_check(session.pending_steam_request_id == 0, context + " clears pending Steam request")
	_check(session.identity_strategy == session.IDENTITY_NONE, context + " clears identity strategy")
	_check(session.identity_to_player.is_empty(), context + " clears identity-to-player bindings")
	_check(session.player_to_identity.is_empty(), context + " clears player-to-identity bindings")
	_check(session.identity_to_spectator.is_empty(), context + " clears identity-to-spectator bindings")
	_check(session.spectator_to_identity.is_empty(), context + " clears spectator-to-identity bindings")
	_check(session.peer_to_spectator.is_empty(), context + " clears peer-to-spectator bindings")
	_check(session.spectator_to_peer.is_empty(), context + " clears spectator-to-peer bindings")
	_check(session.next_spectator_id == 0, context + " resets spectator identifier sequence")
	_check(session.recovery_state.is_empty(), context + " clears recoverable failure state")
	_check(session.last_steam_join_request_result.is_empty(), context + " clears direct join result")
	_check(not session.auto_ready and not session.ready_sent, context + " clears ready state")
	_check(session.clock_broadcast_accumulator == 0.0, context + " resets broadcast timing")
	_check(session.controller.match_id.is_empty(), context + " discards the previous match")
	_check(session.controller.players.is_empty(), context + " discards previous players")
	_check(session.multiplayer.multiplayer_peer is OfflineMultiplayerPeer, context + " closes the transport peer")


func _check(condition: bool, message: String) -> void:
	assertions += 1
	if not condition:
		failures.append(message)
