class_name NetworkSession
extends Node

signal view_updated(view: Dictionary)
signal notice(message: String)
signal lobby_changed(label: String)
signal recovery_available(state: Dictionary)
signal steam_join_request_handled(result: Dictionary)

const LOCAL_PORT := 29472
const HOST_ID := "host"
const GUEST_ID := "guest"
const IDENTITY_NONE := "none"
const IDENTITY_LOCAL_DEV_TOKEN := "local_dev_reconnect_token"
const IDENTITY_STEAM_AUTHENTICATED := "steam_authenticated_transport"
const ROLE_AUTO := "auto"
const ROLE_PLAYER := "player"
const ROLE_SPECTATOR := "spectator"
const STEAM_SPECTATOR_LIMIT := 8

var protocol = preload("res://src/network/message_protocol.gd")
var controller = preload("res://src/match/match_controller.gd").new()
var SteamAdapterScript = preload("res://src/network/steam_lobby_adapter.gd")
var mode := "idle"
var local_player_id := ""
var local_role := ""
var requested_role := ROLE_AUTO
var current_view: Dictionary = {}
var local_sequences := {HOST_ID: 0, GUEST_ID: 0}
var peer_to_player := {1: HOST_ID}
var player_to_peer := {HOST_ID: 1}
var clock_broadcast_accumulator := 0.0
var steam_adapter
var steam_peer: MultiplayerPeer
var steam_lobby_id := 0
var auto_ready := false
var ready_sent := false
var identity_strategy := IDENTITY_NONE
var identity_to_player: Dictionary = {}
var player_to_identity: Dictionary = {}
var identity_to_spectator: Dictionary = {}
var spectator_to_identity: Dictionary = {}
var peer_to_spectator: Dictionary = {}
var spectator_to_peer: Dictionary = {}
var next_spectator_id := 0
var local_dev_reconnect_token := GUEST_ID
var pending_steam_request_id := 0
var lobby_label := "Not in a match"
var recovery_state: Dictionary = {}
var last_steam_join_request_result: Dictionary = {}


func _ready() -> void:
	if steam_adapter == null:
		steam_adapter = SteamAdapterScript.new()
	if steam_adapter.get_parent() == null:
		add_child(steam_adapter)
	steam_adapter.lobby_created.connect(_on_steam_lobby_created)
	steam_adapter.lobby_joined.connect(_on_steam_lobby_joined)
	steam_adapter.join_requested.connect(_on_steam_join_requested)
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


func _process(delta: float) -> void:
	if mode in ["hotseat", "enet_host", "steam_host"] and controller.phase == "active":
		var changed := controller.tick(delta * 1000.0)
		clock_broadcast_accumulator += delta
		# Terminal state cannot wait for the next periodic snapshot: once the
		# controller leaves active phase, no later process tick will rebroadcast it.
		if changed and (controller.phase != "active" or clock_broadcast_accumulator >= 0.25):
			clock_broadcast_accumulator = 0.0
			_broadcast_views()


func start_hotseat(options: Dictionary = {}) -> void:
	_close_peer()
	_clear_recovery()
	mode = "hotseat"
	local_player_id = HOST_ID
	local_role = ROLE_PLAYER
	requested_role = ROLE_PLAYER
	identity_strategy = IDENTITY_NONE
	identity_to_player = {}
	player_to_identity = {}
	_clear_spectator_bindings()
	controller.configure(HOST_ID, GUEST_ID, options)
	local_sequences = {HOST_ID: 0, GUEST_ID: 0}
	ready_sent = false
	_send_local_for(HOST_ID, "ready")
	_send_local_for(GUEST_ID, "ready")
	_set_lobby_label("Local hot-seat")
	_emit_hotseat_view()


func host_local_pair(options: Dictionary = {}, ready_immediately := false) -> Dictionary:
	var port_result := _local_port_from(options)
	if not port_result.ok:
		return {"ok": false, "error": "Local port must be between 1 and 65535."}
	var port: int = port_result.port
	_close_peer()
	_clear_recovery()
	var peer := ENetMultiplayerPeer.new()
	var error := peer.create_server(port, 1)
	if error != OK:
		return {"ok": false, "error": "Could not host local game on port %d" % port}
	multiplayer.multiplayer_peer = peer
	mode = "enet_host"
	local_player_id = HOST_ID
	local_role = ROLE_PLAYER
	requested_role = ROLE_PLAYER
	identity_strategy = IDENTITY_LOCAL_DEV_TOKEN
	identity_to_player = {"local-dev:%s" % HOST_ID: HOST_ID}
	player_to_identity = {HOST_ID: "local-dev:%s" % HOST_ID}
	_clear_spectator_bindings()
	auto_ready = ready_immediately
	peer_to_player = {1: HOST_ID}
	player_to_peer = {HOST_ID: 1}
	controller.configure(HOST_ID, GUEST_ID, options)
	controller.players[GUEST_ID].connected = false
	local_sequences = {HOST_ID: 0, GUEST_ID: 0}
	if auto_ready:
		_send_local_for(HOST_ID, "ready")
	_set_lobby_label("Local host · waiting on 127.0.0.1:%d" % port)
	_emit_host_view()
	return {"ok": true}


func join_local_pair(ready_immediately := false, options: Dictionary = {}) -> Dictionary:
	var port_result := _local_port_from(options)
	if not port_result.ok:
		return {"ok": false, "error": "Local port must be between 1 and 65535."}
	var token_value = options.get("dev_reconnect_token", GUEST_ID)
	if not token_value is String:
		return {"ok": false, "error": "Local reconnect token is invalid."}
	var reconnect_token: String = token_value
	if reconnect_token.is_empty() or reconnect_token.to_utf8_buffer().size() > protocol.MAX_IDENTIFIER_BYTES or reconnect_token == HOST_ID:
		return {"ok": false, "error": "Local reconnect token is invalid."}
	_close_peer()
	_clear_recovery()
	var peer := ENetMultiplayerPeer.new()
	var error := peer.create_client("127.0.0.1", int(port_result.port))
	if error != OK:
		return {"ok": false, "error": "Could not connect to local host"}
	multiplayer.multiplayer_peer = peer
	mode = "enet_client"
	local_player_id = GUEST_ID
	local_role = ROLE_PLAYER
	requested_role = ROLE_PLAYER
	identity_strategy = IDENTITY_LOCAL_DEV_TOKEN
	_clear_spectator_bindings()
	local_dev_reconnect_token = reconnect_token
	auto_ready = ready_immediately
	ready_sent = false
	_set_lobby_label("Connecting to local host…")
	return {"ok": true}


func initialize_steam(app_id := 480) -> Dictionary:
	return steam_adapter.initialize(app_id)


func host_steam(options: Dictionary = {}) -> Dictionary:
	if mode != "idle":
		return {"ok": false, "error": "Leave the current match before hosting another lobby."}
	var initialized := initialize_steam(int(options.get("app_id", 480)))
	if not initialized.ok:
		return initialized
	_clear_recovery()
	mode = "steam_host_pending"
	local_player_id = HOST_ID
	local_role = ROLE_PLAYER
	requested_role = ROLE_PLAYER
	identity_strategy = IDENTITY_STEAM_AUTHENTICATED
	identity_to_player = {}
	player_to_identity = {}
	_clear_spectator_bindings()
	controller.configure(HOST_ID, GUEST_ID, options)
	controller.players[GUEST_ID].connected = false
	local_sequences = {HOST_ID: 0, GUEST_ID: 0}
	ready_sent = false
	pending_steam_request_id = int(steam_adapter.create_private_lobby())
	_set_lobby_label("Creating private Steam lobby…")
	return {"ok": true}


func join_steam_lobby(lobby_id: int, requested_role_value: String = ROLE_AUTO) -> Dictionary:
	if mode != "idle":
		return {"ok": false, "error": "Leave the current match before joining another lobby."}
	if lobby_id <= 0:
		return {"ok": false, "error": "Steam lobby ID is invalid."}
	if requested_role_value not in protocol.HELLO_ROLES:
		return {"ok": false, "error": "Steam lobby role is invalid."}
	var initialized := initialize_steam()
	if not initialized.ok:
		return initialized
	_clear_recovery()
	mode = "steam_client_pending"
	local_player_id = ""
	local_role = ""
	requested_role = requested_role_value
	identity_strategy = IDENTITY_STEAM_AUTHENTICATED
	identity_to_player = {}
	player_to_identity = {}
	_clear_spectator_bindings()
	ready_sent = false
	pending_steam_request_id = int(steam_adapter.join_lobby(lobby_id))
	_set_lobby_label("Joining Steam lobby %d…" % lobby_id)
	return {"ok": true}


func invite_friend() -> void:
	if not steam_adapter.invite_friend():
		notice.emit("Create or join a Steam lobby first.")


## Explicitly leaves the current match and returns this session to its idle state.
## This is the only session operation that leaves an active Steam lobby.
func leave_match() -> void:
	_reset_to_idle(true)
	_clear_recovery()
	view_updated.emit(current_view)
	_set_lobby_label("Not in a match")


func send_action(type: String, payload: Dictionary = {}) -> void:
	if local_role == ROLE_SPECTATOR:
		notice.emit("Request rejected")
		return
	if mode == "hotseat":
		if type == "rematch":
			_send_local_for(HOST_ID, type, payload)
			_send_local_for(GUEST_ID, type, payload)
			if controller.phase == "lobby":
				_send_local_for(HOST_ID, "ready")
				_send_local_for(GUEST_ID, "ready")
			_emit_hotseat_view()
			return
		var turn_actions := ["move", "descend", "dungeon_move", "ascend"]
		var actor := controller.player_for_color(controller.board_state.turn) if type in turn_actions else local_player_id
		if type == "deathmatch_strike":
			actor = controller.player_for_color(controller.deathmatch_player_color())
		_send_local_for(actor, type, payload)
		_emit_hotseat_view()
		return
	if mode in ["enet_host", "steam_host"]:
		_send_local_for(HOST_ID, type, payload)
		_broadcast_views()
		return
	if mode in ["enet_client", "steam_client"] and local_role == ROLE_PLAYER:
		local_sequences[GUEST_ID] = int(local_sequences[GUEST_ID]) + 1
		var packet := protocol.action(type, str(current_view.get("match_id", "")), local_sequences[GUEST_ID], payload)
		_server_action.rpc_id(1, protocol.encode(packet))


func ready() -> void:
	send_action("ready")


func _send_local_for(player_id: String, type: String, payload: Dictionary = {}) -> Dictionary:
	local_sequences[player_id] = int(local_sequences[player_id]) + 1
	var packet := protocol.action(type, controller.match_id, local_sequences[player_id], payload)
	var response: Dictionary = controller.handle_action(player_id, packet)
	if not response.ok:
		notice.emit(str(response.error))
	return response


@rpc("any_peer", "call_remote", "reliable")
func _server_action(packet_json: String) -> void:
	if not multiplayer.is_server() or mode not in ["enet_host", "steam_host"]:
		return
	var transport_id := multiplayer.get_remote_sender_id()
	var decoded: Dictionary = protocol.decode_checked(packet_json)
	if not decoded.ok:
		_receive_notice.rpc_id(transport_id, "Request rejected")
		return
	var message: Dictionary = decoded.message
	if message.type == "hello":
		var claimed_token := str(message.payload.get("token", ""))
		var hello_role := str(message.payload.get("role", ROLE_AUTO))
		var binding := _bind_transport(transport_id, claimed_token, hello_role, message.payload)
		if not binding.ok:
			_receive_notice.rpc_id(transport_id, "Request rejected")
			return
		_receive_role.rpc_id(transport_id, str(binding.role))
		if binding.role == ROLE_PLAYER:
			_receive_resume.rpc_id(transport_id, int(controller.last_sequence[GUEST_ID]), controller.match_id)
			_send_view_to(GUEST_ID)
		else:
			# Do not make a newly authenticated spectator wait for a clock tick or
			# player action before receiving the dual filtered spectator payload.
			_send_view_to_spectator(str(binding.spectator_id))
		# Refresh presentation counts for everyone already in the lobby without
		# duplicating the initial snapshot just sent to the newly bound peer.
		_broadcast_views(transport_id)
		return
	if not peer_to_player.has(transport_id):
		_receive_notice.rpc_id(transport_id, "Request rejected")
		return
	var player_id: String = peer_to_player[transport_id]
	var response: Dictionary = controller.handle_action(player_id, message)
	if not response.ok:
		_receive_notice.rpc_id(transport_id, "Move rejected" if message.type in ["move", "descend", "dungeon_move", "ascend"] else "Request rejected")
	_broadcast_views()


@rpc("authority", "call_remote", "reliable")
func _receive_view(packet_json: String) -> void:
	if mode not in ["enet_client", "steam_client"]:
		return
	var parsed = JSON.parse_string(packet_json)
	if not parsed is Dictionary:
		return
	current_view = parsed
	var view_role := str(current_view.get("role", ""))
	if view_role in [ROLE_PLAYER, ROLE_SPECTATOR]:
		local_role = view_role
		local_player_id = GUEST_ID if local_role == ROLE_PLAYER else ""
	view_updated.emit(current_view)
	if local_role == ROLE_PLAYER and auto_ready and not ready_sent and current_view.get("phase", "") == "lobby":
		ready_sent = true
		call_deferred("ready")


@rpc("authority", "call_remote", "reliable")
func _receive_role(role: String) -> void:
	if mode not in ["enet_client", "steam_client"] or role not in [ROLE_PLAYER, ROLE_SPECTATOR]:
		return
	local_role = role
	local_player_id = GUEST_ID if role == ROLE_PLAYER else ""
	ready_sent = false
	_set_lobby_label("Connected · awaiting ready" if role == ROLE_PLAYER else "Connected as spectator")


@rpc("authority", "call_remote", "reliable")
func _receive_resume(last_accepted_sequence: int, _match_id: String) -> void:
	if mode not in ["enet_client", "steam_client"]:
		return
	local_sequences[GUEST_ID] = last_accepted_sequence


@rpc("authority", "call_remote", "reliable")
func _receive_notice(message: String) -> void:
	if mode not in ["enet_client", "steam_client"]:
		return
	notice.emit(message)


func _broadcast_views(skip_transport_id := 0) -> void:
	if mode == "hotseat":
		_emit_hotseat_view()
		return
	_emit_host_view()
	for player_id in player_to_peer:
		if player_id != HOST_ID:
			if int(player_to_peer[player_id]) != skip_transport_id:
				_send_view_to(player_id)
	for spectator_id in spectator_to_peer:
		if int(spectator_to_peer[spectator_id]) != skip_transport_id:
			_send_view_to_spectator(spectator_id)


func _send_view_to(player_id: String) -> void:
	if not player_to_peer.has(player_id):
		return
	var transport_id := int(player_to_peer[player_id])
	var view := controller.view_for(player_id)
	view.can_invite = false
	view.role = ROLE_PLAYER
	view.spectator_count = spectator_to_peer.size()
	_receive_view.rpc_id(transport_id, JSON.stringify(view))


func _send_view_to_spectator(spectator_id: String) -> void:
	if not spectator_to_peer.has(spectator_id):
		return
	var transport_id := int(spectator_to_peer[spectator_id])
	var view := _spectator_transport_view()
	if view.is_empty():
		return
	_receive_view.rpc_id(transport_id, JSON.stringify(view))


func _spectator_transport_view() -> Dictionary:
	var view := controller.spectator_view()
	if view.is_empty():
		return {}
	view.role = ROLE_SPECTATOR
	view.spectator_count = spectator_to_peer.size()
	view.can_invite = false
	return view


func _emit_host_view() -> void:
	current_view = controller.view_for(HOST_ID)
	current_view.can_invite = mode == "steam_host"
	current_view.role = ROLE_PLAYER
	current_view.spectator_count = spectator_to_peer.size()
	view_updated.emit(current_view)


func _emit_hotseat_view() -> void:
	var active_player := controller.player_for_color(controller.board_state.turn)
	if not controller.deathmatch_player_color().is_empty():
		active_player = controller.player_for_color(controller.deathmatch_player_color())
	if controller.phase == "active" and not controller.draw_offer.is_empty():
		active_player = GUEST_ID if controller.draw_offer == HOST_ID else HOST_ID
	if controller.phase == "ended":
		active_player = local_player_id
	current_view = controller.view_for(active_player)
	current_view.can_invite = false
	local_player_id = active_player
	view_updated.emit(current_view)


func _on_peer_connected(peer_id: int) -> void:
	if mode in ["enet_host", "steam_host"]:
		_set_lobby_label("Peer connected · authenticating")


func _on_peer_disconnected(peer_id: int) -> void:
	if mode in ["enet_host", "steam_host"] and peer_to_player.has(peer_id):
		var player_id: String = peer_to_player[peer_id]
		controller.disconnect_player(player_id)
		peer_to_player.erase(peer_id)
		player_to_peer.erase(player_id)
		_broadcast_views()
	elif mode == "steam_host" and peer_to_spectator.has(peer_id):
		var spectator_id: String = peer_to_spectator[peer_id]
		peer_to_spectator.erase(peer_id)
		spectator_to_peer.erase(spectator_id)
		_broadcast_views()


func _on_connected_to_server() -> void:
	if mode not in ["enet_client", "steam_client"]:
		return
	_set_lobby_label("Connected · authenticating")
	var hello_payload := {"token": local_dev_reconnect_token} if mode == "enet_client" else {"role": requested_role}
	var hello := protocol.action("hello", "", 0, hello_payload)
	_server_action.rpc_id(1, protocol.encode(hello))


func _on_connection_failed() -> void:
	if mode not in ["enet_client", "steam_client"]:
		return
	_recover_from_failure("Connection failed.", "Not in a match · connection failed", mode.begins_with("steam_"))


func _on_server_disconnected() -> void:
	if mode not in ["enet_client", "steam_client"]:
		return
	current_view.phase = "ended"
	current_view.result = {"type": "aborted", "winner": "", "reason": "host_disconnect"}
	view_updated.emit(current_view)
	notice.emit("The lobby host disconnected.")


func _on_steam_lobby_created(connect_status: int, lobby_id: int, request_id: int) -> void:
	if mode != "steam_host_pending" or request_id != pending_steam_request_id:
		return
	pending_steam_request_id = 0
	if connect_status != 1:
		_recover_from_failure("Steam could not create the lobby.", "Not in a match · lobby creation failed", true)
		return
	steam_lobby_id = lobby_id
	var peer_result: Dictionary = steam_adapter.create_host_peer()
	if not peer_result.ok:
		_recover_from_failure("Steam networking could not start.", "Not in a match · networking failed", true)
		return
	steam_peer = peer_result.peer
	var host_identity := str(steam_adapter.local_authenticated_identity())
	if host_identity.is_empty():
		_recover_from_failure("Steam identity could not be verified.", "Not in a match · identity unavailable", true)
		return
	identity_to_player[host_identity] = HOST_ID
	player_to_identity[HOST_ID] = host_identity
	multiplayer.multiplayer_peer = steam_peer
	mode = "steam_host"
	_set_lobby_label("Private Steam lobby %d" % lobby_id)
	_emit_host_view()


func _on_steam_lobby_joined(lobby_id: int, response: int, request_id: int) -> void:
	if mode != "steam_client_pending" or request_id != pending_steam_request_id:
		return
	pending_steam_request_id = 0
	if response != 1:
		_recover_from_failure("Steam could not join the lobby.", "Not in a match · lobby join failed", true)
		return
	var metadata_result: Dictionary = steam_adapter.validate_lobby_metadata(lobby_id)
	if not metadata_result.ok:
		_recover_from_failure("This Steam lobby is not compatible with Fog Chess.", "Not in a match · incompatible lobby", true)
		return
	steam_lobby_id = lobby_id
	var peer_result: Dictionary = steam_adapter.create_client_peer()
	if not peer_result.ok:
		_recover_from_failure("Steam networking could not connect.", "Not in a match · networking failed", true)
		return
	steam_peer = peer_result.peer
	multiplayer.multiplayer_peer = steam_peer
	mode = "steam_client"
	_set_lobby_label("Steam lobby %d" % lobby_id)


func _on_steam_join_requested(lobby_id: int) -> void:
	last_steam_join_request_result = join_steam_lobby(lobby_id)
	steam_join_request_handled.emit(last_steam_join_request_result.duplicate(true))


## Selects a role only after transport authentication. ENet remains player-only;
## Steam packets can request a role but can never claim an identity.
func _bind_transport(transport_id: int, claimed_token: String, hello_role: String, hello_payload: Dictionary = {}) -> Dictionary:
	if identity_strategy == IDENTITY_STEAM_AUTHENTICATED:
		if hello_payload.has("token") or hello_role not in protocol.HELLO_ROLES:
			return {"ok": false}
		return _bind_authenticated_steam_transport(transport_id, hello_role)
	if hello_payload.has("role"):
		return {"ok": false}
	return _bind_transport_to_player(transport_id, claimed_token)


## Retained as the narrow player-binding seam used by ENet and lifecycle tests.
## Steam identity still comes only from SteamMultiplayerPeer through this path.
func _bind_transport_to_player(transport_id: int, claimed_token: String) -> Dictionary:
	if not controller.players.has(GUEST_ID):
		return {"ok": false}
	var identity := _transport_identity(transport_id, claimed_token)
	if identity.is_empty():
		return {"ok": false}
	if identity_to_spectator.has(identity):
		return {"ok": false}
	if player_to_peer.has(GUEST_ID) and int(player_to_peer[GUEST_ID]) != transport_id:
		return {"ok": false}
	if identity_to_player.has(identity):
		if str(identity_to_player[identity]) != GUEST_ID:
			return {"ok": false}
	elif player_to_identity.has(GUEST_ID):
		# The guest slot is durable for the lifetime of the match. A different
		# authenticated Steam account (or local dev token) cannot reclaim it.
		return {"ok": false}
	else:
		identity_to_player[identity] = GUEST_ID
		player_to_identity[GUEST_ID] = identity
	peer_to_player[transport_id] = GUEST_ID
	player_to_peer[GUEST_ID] = transport_id
	if not controller.reconnect_player(GUEST_ID):
		controller.players[GUEST_ID].connected = true
		controller.disconnected_remaining.erase(GUEST_ID)
	_set_lobby_label("Opponent connected · awaiting ready")
	return {"ok": true, "role": ROLE_PLAYER, "player_id": GUEST_ID, "identity": identity}


func _bind_authenticated_steam_transport(transport_id: int, hello_role: String) -> Dictionary:
	var identity := str(steam_adapter.authenticated_identity_for_peer(steam_peer, transport_id))
	if identity.is_empty():
		return {"ok": false}
	if identity_to_player.has(identity):
		if str(identity_to_player[identity]) != GUEST_ID or hello_role == ROLE_SPECTATOR:
			return {"ok": false}
		return _bind_transport_to_player(transport_id, "")
	if identity_to_spectator.has(identity):
		if hello_role == ROLE_PLAYER:
			return {"ok": false}
		return _bind_transport_to_spectator(transport_id, identity)
	if hello_role == ROLE_SPECTATOR:
		return _bind_transport_to_spectator(transport_id, identity)
	if hello_role == ROLE_PLAYER:
		return _bind_transport_to_player(transport_id, "")
	# Auto preserves the historical first-friend-as-guest behavior. Once that
	# durable slot is owned, subsequent authenticated friends spectate.
	if not player_to_identity.has(GUEST_ID) and not player_to_peer.has(GUEST_ID):
		return _bind_transport_to_player(transport_id, "")
	return _bind_transport_to_spectator(transport_id, identity)


func _bind_transport_to_spectator(transport_id: int, identity: String) -> Dictionary:
	if identity.is_empty() or identity_to_player.has(identity):
		return {"ok": false}
	var spectator_id := str(identity_to_spectator.get(identity, ""))
	if spectator_id.is_empty():
		if identity_to_spectator.size() >= STEAM_SPECTATOR_LIMIT:
			return {"ok": false}
		next_spectator_id += 1
		spectator_id = "spectator-%d" % next_spectator_id
		identity_to_spectator[identity] = spectator_id
		spectator_to_identity[spectator_id] = identity
	if spectator_to_peer.has(spectator_id) and int(spectator_to_peer[spectator_id]) != transport_id:
		return {"ok": false}
	peer_to_spectator[transport_id] = spectator_id
	spectator_to_peer[spectator_id] = transport_id
	_set_lobby_label("Private Steam lobby %d · %d spectator(s)" % [steam_lobby_id, spectator_to_peer.size()])
	return {"ok": true, "role": ROLE_SPECTATOR, "spectator_id": spectator_id, "identity": identity}


func _transport_identity(transport_id: int, claimed_token: String) -> String:
	if identity_strategy == IDENTITY_STEAM_AUTHENTICATED:
		return str(steam_adapter.authenticated_identity_for_peer(steam_peer, transport_id))
	if identity_strategy == IDENTITY_LOCAL_DEV_TOKEN:
		if claimed_token.is_empty() or claimed_token == HOST_ID:
			return ""
		if claimed_token.to_utf8_buffer().size() > protocol.MAX_IDENTIFIER_BYTES:
			return ""
		return "local-dev:%s" % claimed_token
	return ""


func _local_port_from(options: Dictionary) -> Dictionary:
	var port_value = options.get("local_port", LOCAL_PORT)
	if not port_value is int:
		return {"ok": false}
	var port: int = port_value
	return {"ok": port >= 1 and port <= 65535, "port": port}


func _recover_from_failure(message: String, label: String, leave_steam: bool) -> void:
	_reset_to_idle(leave_steam)
	recovery_state = {"recoverable": true, "message": message, "lobby_label": label}
	view_updated.emit(current_view)
	_set_lobby_label(label)
	notice.emit(message)
	recovery_available.emit(recovery_state.duplicate(true))


func _clear_recovery() -> void:
	recovery_state = {}


func _reset_to_idle(leave_steam: bool) -> void:
	# Change modes before closing the peer so any queued disconnect callbacks are
	# treated as teardown noise rather than as an opponent disconnect.
	mode = "idle"
	auto_ready = false
	ready_sent = false
	local_role = ""
	requested_role = ROLE_AUTO
	pending_steam_request_id = 0
	if leave_steam and steam_adapter != null:
		steam_adapter.leave_lobby()
	if steam_peer != null and steam_peer != multiplayer.multiplayer_peer:
		steam_peer.close()
	_close_peer()
	local_player_id = ""
	current_view = {}
	local_sequences = {HOST_ID: 0, GUEST_ID: 0}
	peer_to_player = {}
	player_to_peer = {}
	identity_strategy = IDENTITY_NONE
	identity_to_player = {}
	player_to_identity = {}
	_clear_spectator_bindings()
	local_dev_reconnect_token = GUEST_ID
	clock_broadcast_accumulator = 0.0
	steam_peer = null
	steam_lobby_id = 0
	last_steam_join_request_result = {}
	controller = preload("res://src/match/match_controller.gd").new()


func _clear_spectator_bindings() -> void:
	identity_to_spectator = {}
	spectator_to_identity = {}
	peer_to_spectator = {}
	spectator_to_peer = {}
	next_spectator_id = 0


func _set_lobby_label(label: String) -> void:
	lobby_label = label
	lobby_changed.emit(label)


func _close_peer() -> void:
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
