extends SceneTree

var SessionScript = preload("res://src/network/network_session.gd")
var ProtocolScript = preload("res://src/network/message_protocol.gd")
var AdapterScript = preload("res://src/network/steam_lobby_adapter.gd")
var failures: Array[String] = []
var assertions := 0


class FakeSteamAdapter extends Node:
	signal lobby_created(status: int, lobby_id: int, request_id: int)
	signal lobby_joined(lobby_id: int, response: int, request_id: int)
	signal join_requested(lobby_id: int)

	var next_request_id := 0
	var leave_calls := 0
	var host_peer_calls := 0
	var client_peer_calls := 0
	var host_peer_ok := true
	var client_peer_ok := true
	var metadata_ok := true
	var local_identity := "steam:100"
	var peer_identities: Dictionary = {}

	func initialize(_app_id := 480) -> Dictionary:
		return {"ok": true}

	func create_private_lobby() -> int:
		next_request_id += 1
		return next_request_id

	func join_lobby(_lobby_id: int) -> int:
		next_request_id += 1
		return next_request_id

	func leave_lobby() -> void:
		leave_calls += 1

	func invite_friend() -> bool:
		return false

	func validate_lobby_metadata(_lobby_id: int) -> Dictionary:
		return {"ok": metadata_ok}

	func create_host_peer() -> Dictionary:
		host_peer_calls += 1
		return {"ok": host_peer_ok, "error_code": ERR_CANT_CREATE, "peer": OfflineMultiplayerPeer.new()}

	func create_client_peer() -> Dictionary:
		client_peer_calls += 1
		return {"ok": client_peer_ok, "error_code": ERR_CANT_CONNECT, "peer": OfflineMultiplayerPeer.new()}

	func local_authenticated_identity() -> String:
		return local_identity

	func authenticated_identity_for_peer(_peer: MultiplayerPeer, peer_id: int) -> String:
		return str(peer_identities.get(peer_id, ""))

	func complete_create(status: int, lobby_id: int, request_id: int) -> void:
		lobby_created.emit(status, lobby_id, request_id)

	func complete_join(lobby_id: int, response: int, request_id: int) -> void:
		lobby_joined.emit(lobby_id, response, request_id)


class FakeSteamApi extends RefCounted:
	var lobby_data: Dictionary = {}
	var left_lobbies: Array[int] = []
	var joinable_lobbies: Array[int] = []
	var created_lobby_slots: Array[int] = []

	func createLobby(_lobby_type: int, slots: int) -> void:
		created_lobby_slots.append(slots)

	func joinLobby(_lobby_id: int) -> void:
		pass

	func leaveLobby(lobby_id: int) -> void:
		left_lobbies.append(lobby_id)

	func setLobbyData(lobby_id: int, key: String, value: String) -> bool:
		if not lobby_data.has(lobby_id):
			lobby_data[lobby_id] = {}
		lobby_data[lobby_id][key] = value
		return true

	func getLobbyData(lobby_id: int, key: String) -> String:
		return str(lobby_data.get(lobby_id, {}).get(key, ""))

	func setLobbyJoinable(lobby_id: int, joinable: bool) -> bool:
		if joinable:
			joinable_lobbies.append(lobby_id)
		return true


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	await process_frame
	_test_protocol_bounds()
	_test_adapter_request_tracking()
	await _test_lifecycle_recovery()
	await _test_identity_binding()
	await _test_spectator_binding()
	if failures.is_empty():
		print("STEAM_LIFECYCLE_PASS: %d assertions" % assertions)
		quit(0)
	else:
		for failure in failures:
			push_error("STEAM_LIFECYCLE_FAIL: " + failure)
		quit(1)


func _test_protocol_bounds() -> void:
	var message: Dictionary = ProtocolScript.action("move", "match", 1, {"from": 12, "to": 28, "promotion": "Q"}, "action-1")
	var round_trip: Dictionary = ProtocolScript.decode_checked(ProtocolScript.encode(message))
	_check(round_trip.ok, "integer-valued JSON numbers pass bounded decoding")

	var oversized := "é".repeat(ProtocolScript.MAX_PACKET_BYTES)
	var oversized_result: Dictionary = ProtocolScript.decode_checked(oversized)
	_check(not oversized_result.ok and oversized_result.stage == "size", "oversized UTF-8 packets fail before JSON parsing")
	var malformed: Dictionary = ProtocolScript.decode_checked("{not-json")
	_check(not malformed.ok and malformed.stage == "json", "malformed JSON packets are rejected")

	var fractional := message.duplicate(true)
	fractional.sequence = 1.5
	_check(ProtocolScript.validate(fractional).code == "sequence", "fractional sequences are rejected")
	var extra_field := message.duplicate(true)
	extra_field.debug = "unexpected"
	_check(ProtocolScript.validate(extra_field).code == "shape", "unexpected top-level fields are rejected")
	var malformed_move := message.duplicate(true)
	malformed_move.payload = {"from": 12, "to": 64}
	_check(ProtocolScript.validate(malformed_move).code == "payload", "out-of-board move payloads are rejected")
	var nested_payload := ProtocolScript.action("ready", "match", 2, {"internal": {"board": []}}, "action-2")
	_check(ProtocolScript.validate(nested_payload).code == "payload", "action-specific payload shape is bounded")
	for role in ProtocolScript.HELLO_ROLES:
		var hello := ProtocolScript.action("hello", "", 0, {"role": role}, "hello-" + role)
		_check(ProtocolScript.validate(hello).ok, "Steam hello accepts bounded role " + role)
	var invalid_role := ProtocolScript.action("hello", "", 0, {"role": "admin"}, "hello-invalid")
	_check(ProtocolScript.validate(invalid_role).code == "payload", "Steam hello rejects unknown roles")
	var mixed_claim := ProtocolScript.action("hello", "", 0, {"role": "spectator", "token": "claimed"}, "hello-mixed")
	_check(ProtocolScript.validate(mixed_claim).code == "payload", "hello cannot combine authenticated role and claimed token")
	var token_hello := ProtocolScript.action("hello", "", 0, {"token": "bounded-dev-token"}, "hello-token")
	_check(ProtocolScript.validate(token_hello).ok, "bounded ENet development token remains valid")
	var optional_role_hello := ProtocolScript.action("hello", "", 0, {}, "hello-default-role")
	_check(ProtocolScript.validate(optional_role_hello).ok, "Steam hello role remains optional for auto negotiation")
	_check(ProtocolScript.VERSION == 3, "message protocol advertises version 3")
	_check(AdapterScript.LOBBY_GAME_VALUE == "fog_chess" and AdapterScript.LOBBY_PROTOCOL_KEY == "version" and AdapterScript.LOBBY_PROTOCOL_VALUE == "3", "Steam lobby metadata advertises the game and protocol v3")
	_check(AdapterScript.LOBBY_SPECTATOR_LIMIT_KEY == "spectator_limit" and AdapterScript.LOBBY_SPECTATOR_LIMIT_VALUE == "8", "Steam lobby metadata advertises eight spectators")
	_check(AdapterScript.SPECTATOR_LIMIT == 8 and AdapterScript.LOBBY_MEMBER_LIMIT == 10, "Steam lobby advertises two players plus eight spectators")


func _test_adapter_request_tracking() -> void:
	var adapter = AdapterScript.new()
	var steam_api := FakeSteamApi.new()
	adapter.steam = steam_api
	adapter.initialized = true
	var completions: Array[Dictionary] = []
	adapter.lobby_created.connect(func(status: int, lobby_id: int, request_id: int):
		completions.append({"status": status, "lobby_id": lobby_id, "request_id": request_id})
	)
	var cancelled_request: int = adapter.create_private_lobby()
	_check(steam_api.created_lobby_slots == [AdapterScript.LOBBY_MEMBER_LIMIT], "Steam lobby creation requests the advertised ten-member capacity")
	adapter.leave_lobby()
	var active_request: int = adapter.create_private_lobby()
	adapter._on_lobby_created(1, 70)
	_check(completions[0].request_id == cancelled_request, "adapter attributes late create callback to cancelled request")
	_check(steam_api.left_lobbies.has(70) and adapter.lobby_id == 0, "adapter leaves a lobby created by a cancelled request")
	adapter._on_lobby_created(1, 71)
	_check(completions[1].request_id == active_request and adapter.lobby_id == 71, "adapter keeps newer create request distinct")
	_check(adapter.validate_lobby_metadata(71).ok, "adapter validates metadata it publishes")
	_check(steam_api.joinable_lobbies.has(71), "adapter publishes metadata before making lobby joinable")
	adapter.leave_lobby()
	adapter.queue_free()


func _test_lifecycle_recovery() -> void:
	var fixture: Dictionary = await _new_fixture()
	var session = fixture.session
	var fake: FakeSteamAdapter = fixture.fake

	var response: Dictionary = session.host_steam()
	var failed_create_request: int = session.pending_steam_request_id
	_check(response.ok and session.mode == "steam_host_pending", "Steam host enters a pending state")
	fake.complete_create(0, 0, failed_create_request)
	_assert_recoverable(session, "lobby creation failure")

	response = session.host_steam()
	var cancelled_request: int = session.pending_steam_request_id
	session.leave_match()
	response = session.host_steam()
	var active_request: int = session.pending_steam_request_id
	var host_peer_calls_before := fake.host_peer_calls
	fake.complete_create(1, 41, cancelled_request)
	_check(session.mode == "steam_host_pending" and session.pending_steam_request_id == active_request, "late create callback cannot replace a newer pending request")
	_check(fake.host_peer_calls == host_peer_calls_before, "late create callback does not create a transport peer")
	fake.complete_create(1, 42, active_request)
	_check(session.mode == "steam_host", "current create callback activates the Steam host")
	_check(session.player_to_identity.get(session.HOST_ID, "") == fake.local_identity, "Steam host slot binds to local authenticated identity")
	session.leave_match()

	fake.host_peer_ok = false
	response = session.host_steam()
	fake.complete_create(1, 43, session.pending_steam_request_id)
	_assert_recoverable(session, "host peer creation failure")
	fake.host_peer_ok = true

	response = session.join_steam_lobby(50)
	session._on_connection_failed()
	_check(session.mode == "steam_client_pending", "stale transport failure cannot cancel a pending Steam lobby join")
	fake.complete_join(50, 2, session.pending_steam_request_id)
	_assert_recoverable(session, "lobby join failure")

	fake.metadata_ok = false
	var client_calls_before := fake.client_peer_calls
	response = session.join_steam_lobby(51)
	fake.complete_join(51, 1, session.pending_steam_request_id)
	_assert_recoverable(session, "incompatible lobby metadata")
	_check(fake.client_peer_calls == client_calls_before, "metadata is validated before client peer creation")
	fake.metadata_ok = true

	fake.client_peer_ok = false
	response = session.join_steam_lobby(52)
	fake.complete_join(52, 1, session.pending_steam_request_id)
	_assert_recoverable(session, "client peer creation failure")
	fake.client_peer_ok = true

	response = session.join_steam_lobby(53, session.ROLE_SPECTATOR)
	_check(response.ok and session.requested_role == session.ROLE_SPECTATOR and session.local_role.is_empty() and session.local_player_id.is_empty(), "Steam client retains requested spectator role until host assignment")
	fake.complete_join(53, 1, session.pending_steam_request_id)
	_check(session.mode == "steam_client", "compatible lobby creates a Steam client peer")
	session._receive_role(session.ROLE_SPECTATOR)
	session.auto_ready = true
	session._receive_view(JSON.stringify({"role": "spectator", "phase": "lobby", "match_id": "spectator-test", "perspectives": {"w": {}, "b": {}}}))
	var sequences_before: Dictionary = session.local_sequences.duplicate(true)
	session.send_action("ready")
	_check(session.local_role == session.ROLE_SPECTATOR and session.local_player_id.is_empty(), "assigned spectator client has no local player authority")
	_check(not session.ready_sent and session.local_sequences == sequences_before, "spectator client neither auto-readies nor transmits actions")
	session._on_connection_failed()
	_assert_recoverable(session, "transport connection failure")

	fake.join_requested.emit(54)
	_check(session.last_steam_join_request_result.get("ok", false), "direct Steam join request exposes its accepted result")
	_check(session.mode == "steam_client_pending", "direct Steam join request starts the recoverable pending flow")
	session.leave_match()

	root.remove_child(session)
	session.queue_free()
	await process_frame


func _test_identity_binding() -> void:
	var fixture: Dictionary = await _new_fixture()
	var session = fixture.session
	var fake: FakeSteamAdapter = fixture.fake
	_check(session._local_port_from({"local_port": 31001}).get("port", 0) == 31001, "local harness accepts a validated custom port")
	_check(not session._local_port_from({"local_port": 0}).ok, "local harness rejects an out-of-range port")
	_check(not session._local_port_from({"local_port": 31001.5}).ok, "local harness rejects a non-integer port")

	_prepare_identity_host(session, session.IDENTITY_STEAM_AUTHENTICATED)
	session.steam_peer = OfflineMultiplayerPeer.new()
	session.identity_to_player = {fake.local_identity: session.HOST_ID}
	session.player_to_identity = {session.HOST_ID: fake.local_identity}
	fake.peer_identities = {20: "steam:200", 21: "steam:201", 22: "steam:200", 23: fake.local_identity}
	var first_steam: Dictionary = session._bind_transport_to_player(20, "client-claimed-token")
	_check(first_steam.ok and first_steam.identity == "steam:200", "Steam guest binding ignores client-claimed token")
	_disconnect_guest_mapping(session, 20)
	var mismatch_steam: Dictionary = session._bind_transport_to_player(21, "steam:200")
	_check(not mismatch_steam.ok, "different authenticated Steam account cannot reclaim guest slot")
	var same_steam: Dictionary = session._bind_transport_to_player(22, "anything")
	_check(same_steam.ok, "same authenticated Steam account can reclaim guest slot")
	_disconnect_guest_mapping(session, 22)
	var host_reclaim: Dictionary = session._bind_transport_to_player(23, "guest")
	_check(not host_reclaim.ok, "host Steam identity cannot claim guest slot")

	_prepare_identity_host(session, session.IDENTITY_LOCAL_DEV_TOKEN)
	session.identity_to_player = {"local-dev:host": session.HOST_ID}
	session.player_to_identity = {session.HOST_ID: "local-dev:host"}
	var first_local: Dictionary = session._bind_transport_to_player(30, "dev-a")
	_check(first_local.ok, "explicit local development reconnect token binds guest")
	_disconnect_guest_mapping(session, 30)
	_check(not session._bind_transport_to_player(31, "dev-b").ok, "different local development token cannot reclaim guest slot")
	_check(session._bind_transport_to_player(32, "dev-a").ok, "same local development token can reconnect")
	_disconnect_guest_mapping(session, 32)
	_check(not session._bind_transport_to_player(33, session.HOST_ID).ok, "reserved host token is rejected in local development mode")
	_check(not session._bind_transport(34, "dev-a", session.ROLE_SPECTATOR, {"role": session.ROLE_SPECTATOR}).ok, "ENet transport rejects spectator role negotiation")

	session.leave_match()
	root.remove_child(session)
	session.queue_free()
	await process_frame


func _test_spectator_binding() -> void:
	var fixture: Dictionary = await _new_fixture()
	var session = fixture.session
	var fake: FakeSteamAdapter = fixture.fake
	_prepare_identity_host(session, session.IDENTITY_STEAM_AUTHENTICATED)
	session.steam_peer = OfflineMultiplayerPeer.new()
	session.identity_to_player = {fake.local_identity: session.HOST_ID}
	session.player_to_identity = {session.HOST_ID: fake.local_identity}
	fake.peer_identities = {
		20: "steam:200",
		21: "steam:201",
		22: "steam:201",
		23: fake.local_identity,
		24: "steam:202"
	}

	var explicit_spectator: Dictionary = session._bind_transport(21, "packet-claim", session.ROLE_SPECTATOR, {"role": session.ROLE_SPECTATOR})
	_check(explicit_spectator.ok and explicit_spectator.role == session.ROLE_SPECTATOR, "explicit Steam spectator request spectates while guest slot is open")
	_check(not session.player_to_identity.has(session.GUEST_ID), "explicit spectator does not consume the guest player identity")
	var player: Dictionary = session._bind_transport(20, "packet-claim", session.ROLE_AUTO, {"role": session.ROLE_AUTO})
	_check(player.ok and player.role == session.ROLE_PLAYER and player.identity == "steam:200", "first auto Steam friend takes unowned guest slot using authenticated identity")
	var auto_spectator: Dictionary = session._bind_transport(24, "packet-claim", session.ROLE_AUTO, {"role": session.ROLE_AUTO})
	_check(auto_spectator.ok and auto_spectator.role == session.ROLE_SPECTATOR, "auto Steam friend spectates after guest slot is owned")
	_check(not session.peer_to_player.has(21) and not session.controller.players.has(explicit_spectator.spectator_id), "spectator never enters player bindings or controller players")
	var unauthorized_action := ProtocolScript.action("ready", session.controller.match_id, 1, {}, "spectator-ready")
	var unauthorized_response: Dictionary = session.controller.handle_action(explicit_spectator.spectator_id, unauthorized_action)
	_check(not unauthorized_response.ok and unauthorized_response.error == "Request rejected", "spectator identity has only generic action rejection")

	var initial_view: Dictionary = session._spectator_transport_view()
	_check(initial_view.role == session.ROLE_SPECTATOR and initial_view.perspectives.keys().size() == 2, "initial spectator payload contains both filtered controller perspectives")
	_check(initial_view.perspectives.w == session.controller.view_for(session.controller.player_for_color("w")), "spectator transport sends the exact White player projection")
	_check(initial_view.perspectives.b == session.controller.view_for(session.controller.player_for_color("b")), "spectator transport sends the exact Black player projection")
	var allowed_transport_keys := ["role", "match_id", "phase", "turn", "result", "perspectives", "spectator_count", "can_invite"]
	_check(initial_view.keys().all(func(key): return key in allowed_transport_keys), "spectator transport appends presentation metadata only")

	_disconnect_spectator_mapping(session, 21)
	var reconnected: Dictionary = session._bind_transport(22, "different-claim", session.ROLE_AUTO, {"role": session.ROLE_AUTO})
	_check(reconnected.ok and reconnected.spectator_id == explicit_spectator.spectator_id, "authenticated spectator identity reconnects to durable spectator role")
	_check(not session._bind_transport(23, "", session.ROLE_SPECTATOR, {"role": session.ROLE_SPECTATOR}).ok, "host identity cannot claim spectator role")
	_check(not session._bind_transport(20, "", session.ROLE_SPECTATOR, {"role": session.ROLE_SPECTATOR}).ok, "player identity cannot switch to spectator role")

	for index in range(3, session.STEAM_SPECTATOR_LIMIT + 1):
		var peer_id := 30 + index
		fake.peer_identities[peer_id] = "steam:%d" % (300 + index)
		_check(session._bind_transport(peer_id, "", session.ROLE_SPECTATOR, {"role": session.ROLE_SPECTATOR}).ok, "spectator capacity accepts durable identity %d" % index)
	fake.peer_identities[99] = "steam:999"
	_check(session.identity_to_spectator.size() == session.STEAM_SPECTATOR_LIMIT, "durable spectator identities are capped at advertised limit")
	_check(not session._bind_transport(99, "", session.ROLE_SPECTATOR, {"role": session.ROLE_SPECTATOR}).ok, "spectator beyond advertised capacity is rejected")

	session.leave_match()
	root.remove_child(session)
	session.queue_free()
	await process_frame


func _new_fixture() -> Dictionary:
	var fake := FakeSteamAdapter.new()
	var session = SessionScript.new()
	session.steam_adapter = fake
	root.add_child(session)
	await process_frame
	return {"session": session, "fake": fake}


func _prepare_identity_host(session, strategy: String) -> void:
	session._reset_to_idle(false)
	session.mode = "steam_host" if strategy == session.IDENTITY_STEAM_AUTHENTICATED else "enet_host"
	session.identity_strategy = strategy
	session.controller.configure(session.HOST_ID, session.GUEST_ID)
	session.controller.players[session.GUEST_ID].connected = false
	session.peer_to_player = {1: session.HOST_ID}
	session.player_to_peer = {session.HOST_ID: 1}


func _disconnect_guest_mapping(session, peer_id: int) -> void:
	session.controller.disconnect_player(session.GUEST_ID)
	session.peer_to_player.erase(peer_id)
	session.player_to_peer.erase(session.GUEST_ID)


func _disconnect_spectator_mapping(session, peer_id: int) -> void:
	var spectator_id := str(session.peer_to_spectator.get(peer_id, ""))
	session.peer_to_spectator.erase(peer_id)
	if not spectator_id.is_empty():
		session.spectator_to_peer.erase(spectator_id)


func _assert_recoverable(session, context: String) -> void:
	_check(session.mode == "idle", context + " returns to idle")
	_check(session.recovery_state.get("recoverable", false), context + " exposes recoverable state")
	_check(session.lobby_label.begins_with("Not in a match"), context + " publishes a clear lobby label")
	_check(session.pending_steam_request_id == 0, context + " clears pending request")


func _check(condition: bool, message: String) -> void:
	assertions += 1
	if not condition:
		failures.append(message)
