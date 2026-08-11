class_name NetworkSession
extends Node

signal view_updated(view: Dictionary)
signal notice(message: String)
signal lobby_changed(label: String)

const LOCAL_PORT := 29472
const HOST_ID := "host"
const GUEST_ID := "guest"

var protocol = preload("res://src/network/message_protocol.gd")
var controller = preload("res://src/match/match_controller.gd").new()
var SteamAdapterScript = preload("res://src/network/steam_lobby_adapter.gd")
var mode := "idle"
var local_player_id := ""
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


func _ready() -> void:
	steam_adapter = SteamAdapterScript.new()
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
		var changed := controller.tick(int(delta * 1000.0))
		clock_broadcast_accumulator += delta
		if changed and clock_broadcast_accumulator >= 0.25:
			clock_broadcast_accumulator = 0.0
			_broadcast_views()


func start_hotseat(options: Dictionary = {}) -> void:
	_close_peer()
	mode = "hotseat"
	local_player_id = HOST_ID
	controller.configure(HOST_ID, GUEST_ID, options)
	local_sequences = {HOST_ID: 0, GUEST_ID: 0}
	ready_sent = false
	_send_local_for(HOST_ID, "ready")
	_send_local_for(GUEST_ID, "ready")
	lobby_changed.emit("Local hot-seat")
	_emit_hotseat_view()


func host_local_pair(options: Dictionary = {}, ready_immediately := false) -> Dictionary:
	_close_peer()
	var peer := ENetMultiplayerPeer.new()
	var error := peer.create_server(LOCAL_PORT, 1)
	if error != OK:
		return {"ok": false, "error": "Could not host local game on port %d" % LOCAL_PORT}
	multiplayer.multiplayer_peer = peer
	mode = "enet_host"
	local_player_id = HOST_ID
	auto_ready = ready_immediately
	peer_to_player = {1: HOST_ID}
	player_to_peer = {HOST_ID: 1}
	controller.configure(HOST_ID, GUEST_ID, options)
	controller.players[GUEST_ID].connected = false
	local_sequences = {HOST_ID: 0, GUEST_ID: 0}
	if auto_ready:
		_send_local_for(HOST_ID, "ready")
	lobby_changed.emit("Local host · waiting on 127.0.0.1:%d" % LOCAL_PORT)
	_emit_host_view()
	return {"ok": true}


func join_local_pair(ready_immediately := false) -> Dictionary:
	_close_peer()
	var peer := ENetMultiplayerPeer.new()
	var error := peer.create_client("127.0.0.1", LOCAL_PORT)
	if error != OK:
		return {"ok": false, "error": "Could not connect to local host"}
	multiplayer.multiplayer_peer = peer
	mode = "enet_client"
	local_player_id = GUEST_ID
	auto_ready = ready_immediately
	ready_sent = false
	lobby_changed.emit("Connecting to local host…")
	return {"ok": true}


func initialize_steam(app_id := 480) -> Dictionary:
	return steam_adapter.initialize(app_id)


func host_steam(options: Dictionary = {}) -> Dictionary:
	var initialized := initialize_steam(int(options.get("app_id", 480)))
	if not initialized.ok:
		return initialized
	mode = "steam_host_pending"
	local_player_id = HOST_ID
	controller.configure(HOST_ID, GUEST_ID, options)
	controller.players[GUEST_ID].connected = false
	local_sequences = {HOST_ID: 0, GUEST_ID: 0}
	ready_sent = false
	steam_adapter.create_private_lobby()
	lobby_changed.emit("Creating private Steam lobby…")
	return {"ok": true}


func join_steam_lobby(lobby_id: int) -> Dictionary:
	var initialized := initialize_steam()
	if not initialized.ok:
		return initialized
	mode = "steam_client_pending"
	local_player_id = GUEST_ID
	ready_sent = false
	steam_adapter.join_lobby(lobby_id)
	lobby_changed.emit("Joining Steam lobby %d…" % lobby_id)
	return {"ok": true}


func invite_friend() -> void:
	if not steam_adapter.invite_friend():
		notice.emit("Create or join a Steam lobby first.")


## Explicitly leaves the current match and returns this session to its idle state.
## This is the only session operation that leaves an active Steam lobby.
func leave_match() -> void:
	# Change modes before closing the peer so any queued disconnect callbacks are
	# treated as teardown noise rather than as an opponent disconnect.
	mode = "idle"
	auto_ready = false
	ready_sent = false
	if steam_adapter != null:
		steam_adapter.leave_lobby()
	_close_peer()

	local_player_id = ""
	current_view = {}
	local_sequences = {HOST_ID: 0, GUEST_ID: 0}
	peer_to_player = {}
	player_to_peer = {}
	clock_broadcast_accumulator = 0.0
	steam_peer = null
	steam_lobby_id = 0
	controller = preload("res://src/match/match_controller.gd").new()

	view_updated.emit(current_view)
	lobby_changed.emit("Not in a match")


func send_action(type: String, payload: Dictionary = {}) -> void:
	if mode == "hotseat":
		if type == "rematch":
			_send_local_for(HOST_ID, type, payload)
			_send_local_for(GUEST_ID, type, payload)
			if controller.phase == "lobby":
				_send_local_for(HOST_ID, "ready")
				_send_local_for(GUEST_ID, "ready")
			_emit_hotseat_view()
			return
		var actor := controller.player_for_color(controller.board_state.turn) if type == "move" else local_player_id
		_send_local_for(actor, type, payload)
		_emit_hotseat_view()
		return
	if mode in ["enet_host", "steam_host"]:
		_send_local_for(HOST_ID, type, payload)
		_broadcast_views()
		return
	if mode in ["enet_client", "steam_client"]:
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
	var message: Dictionary = protocol.decode(packet_json)
	var validation: Dictionary = protocol.validate(message)
	if not validation.ok:
		_receive_notice.rpc_id(transport_id, "Request rejected")
		return
	if message.type == "hello":
		var requested := str(message.payload.get("token", GUEST_ID))
		var logical_id := GUEST_ID if requested != HOST_ID else GUEST_ID
		peer_to_player[transport_id] = logical_id
		player_to_peer[logical_id] = transport_id
		controller.players[logical_id].connected = true
		controller.disconnected_remaining.erase(logical_id)
		_receive_resume.rpc_id(transport_id, int(controller.last_sequence[logical_id]), controller.match_id)
		_send_view_to(logical_id)
		return
	if not peer_to_player.has(transport_id):
		_receive_notice.rpc_id(transport_id, "Request rejected")
		return
	var player_id: String = peer_to_player[transport_id]
	var response: Dictionary = controller.handle_action(player_id, message)
	if not response.ok:
		_receive_notice.rpc_id(transport_id, str(response.error))
	_broadcast_views()


@rpc("authority", "call_remote", "reliable")
func _receive_view(packet_json: String) -> void:
	if mode not in ["enet_client", "steam_client"]:
		return
	var parsed = JSON.parse_string(packet_json)
	if not parsed is Dictionary:
		return
	current_view = parsed
	view_updated.emit(current_view)
	if auto_ready and not ready_sent and current_view.get("phase", "") == "lobby":
		ready_sent = true
		call_deferred("ready")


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


func _broadcast_views() -> void:
	if mode == "hotseat":
		_emit_hotseat_view()
		return
	_emit_host_view()
	for player_id in player_to_peer:
		if player_id != HOST_ID:
			_send_view_to(player_id)


func _send_view_to(player_id: String) -> void:
	if not player_to_peer.has(player_id):
		return
	var transport_id := int(player_to_peer[player_id])
	var view := controller.view_for(player_id)
	view.can_invite = false
	_receive_view.rpc_id(transport_id, JSON.stringify(view))


func _emit_host_view() -> void:
	current_view = controller.view_for(HOST_ID)
	current_view.can_invite = mode == "steam_host"
	view_updated.emit(current_view)


func _emit_hotseat_view() -> void:
	var active_player := controller.player_for_color(controller.board_state.turn)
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
		lobby_changed.emit("Opponent connected · awaiting ready")


func _on_peer_disconnected(peer_id: int) -> void:
	if mode in ["enet_host", "steam_host"] and peer_to_player.has(peer_id):
		var player_id: String = peer_to_player[peer_id]
		controller.disconnect_player(player_id)
		peer_to_player.erase(peer_id)
		player_to_peer.erase(player_id)
		_broadcast_views()


func _on_connected_to_server() -> void:
	if mode not in ["enet_client", "steam_client"]:
		return
	lobby_changed.emit("Connected · awaiting ready")
	var hello := protocol.action("hello", "", 0, {"token": GUEST_ID})
	_server_action.rpc_id(1, protocol.encode(hello))


func _on_connection_failed() -> void:
	if mode not in ["enet_client", "steam_client_pending", "steam_client"]:
		return
	notice.emit("Connection failed.")


func _on_server_disconnected() -> void:
	if mode not in ["enet_client", "steam_client"]:
		return
	current_view.phase = "ended"
	current_view.result = {"type": "aborted", "winner": "", "reason": "host_disconnect"}
	view_updated.emit(current_view)
	notice.emit("The lobby host disconnected.")


func _on_steam_lobby_created(connect_status: int, lobby_id: int) -> void:
	if mode != "steam_host_pending":
		return
	if connect_status != 1:
		notice.emit("Steam could not create the lobby.")
		return
	steam_lobby_id = lobby_id
	var peer_result: Dictionary = steam_adapter.create_host_peer()
	if not peer_result.ok:
		notice.emit("Steam networking host failed (%d)." % peer_result.error_code)
		return
	steam_peer = peer_result.peer
	multiplayer.multiplayer_peer = steam_peer
	mode = "steam_host"
	lobby_changed.emit("Private Steam lobby %d" % lobby_id)
	_emit_host_view()


func _on_steam_lobby_joined(lobby_id: int, response: int) -> void:
	if response != 1 or mode != "steam_client_pending":
		return
	steam_lobby_id = lobby_id
	var peer_result: Dictionary = steam_adapter.create_client_peer()
	if not peer_result.ok:
		notice.emit("Steam networking connection failed (%d)." % peer_result.error_code)
		return
	steam_peer = peer_result.peer
	multiplayer.multiplayer_peer = steam_peer
	mode = "steam_client"
	lobby_changed.emit("Steam lobby %d" % lobby_id)


func _on_steam_join_requested(lobby_id: int) -> void:
	join_steam_lobby(lobby_id)


func _close_peer() -> void:
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
