class_name SteamLobbyAdapter
extends Node

signal lobby_created(status: int, lobby_id: int, request_id: int)
signal lobby_joined(lobby_id: int, response: int, request_id: int)
signal join_requested(lobby_id: int)

const LOBBY_GAME_KEY := "game"
const LOBBY_GAME_VALUE := "fog_chess"
const LOBBY_PROTOCOL_KEY := "version"
const LOBBY_PROTOCOL_VALUE := "3"
const LOBBY_SPECTATOR_LIMIT_KEY := "spectator_limit"
const LOBBY_SPECTATOR_LIMIT_VALUE := "8"
const PLAYER_MEMBER_LIMIT := 2
const SPECTATOR_LIMIT := 8
const LOBBY_MEMBER_LIMIT := PLAYER_MEMBER_LIMIT + SPECTATOR_LIMIT

var steam: Object
var lobby_id := 0
var initialized := false
var _next_request_id := 0
var _pending_create_requests: Array[int] = []
var _pending_join_requests: Array[Dictionary] = []
var _cancelled_requests: Dictionary = {}


func _process(_delta: float) -> void:
	if steam != null:
		steam.call("run_callbacks")


func initialize(app_id := 480) -> Dictionary:
	if initialized:
		return {"ok": true}
	if not Engine.has_singleton("Steam"):
		return {"ok": false, "error": "GodotSteam is not installed for this editor build."}
	if not ClassDB.class_exists("SteamMultiplayerPeer"):
		return {"ok": false, "error": "SteamMultiplayerPeer is not installed for this editor build."}
	steam = Engine.get_singleton("Steam")
	_connect_signal("lobby_created", _on_lobby_created)
	_connect_signal("lobby_joined", _on_lobby_joined)
	_connect_signal("game_lobby_join_requested", _on_join_requested)
	var response = steam.call("steamInitEx", app_id)
	if response is Dictionary and int(response.get("status", 0)) != 0:
		return {"ok": false, "error": "Steam initialization failed: %s" % response.get("verbal", "unknown error")}
	initialized = true
	return {"ok": true}


## Returns a monotonically increasing request identifier so NetworkSession can
## ignore callbacks belonging to a cancelled or superseded lifecycle request.
func create_private_lobby() -> int:
	var request_id := _allocate_request_id()
	_pending_create_requests.append(request_id)
	steam.call("createLobby", 0, LOBBY_MEMBER_LIMIT)
	return request_id


func join_lobby(requested_lobby_id: int) -> int:
	var request_id := _allocate_request_id()
	_pending_join_requests.append({"request_id": request_id, "lobby_id": requested_lobby_id})
	steam.call("joinLobby", requested_lobby_id)
	return request_id


## Explicitly leaves the active lobby and cancels every pending operation.
## Cancelled operations remain tracked until their Steam callback arrives, so a
## new operation cannot mistake an old success callback for its own.
func leave_lobby() -> void:
	for request_id in _pending_create_requests:
		_cancelled_requests[request_id] = true
	for request in _pending_join_requests:
		_cancelled_requests[int(request.request_id)] = true
	_leave_active_lobby()


func invite_friend() -> bool:
	if steam == null or lobby_id == 0:
		return false
	steam.call("activateGameOverlayInviteDialog", lobby_id)
	return true


func validate_lobby_metadata(requested_lobby_id: int) -> Dictionary:
	if steam == null or requested_lobby_id <= 0:
		return {"ok": false}
	var game := str(steam.call("getLobbyData", requested_lobby_id, LOBBY_GAME_KEY))
	var protocol_version := str(steam.call("getLobbyData", requested_lobby_id, LOBBY_PROTOCOL_KEY))
	var spectator_limit := str(steam.call("getLobbyData", requested_lobby_id, LOBBY_SPECTATOR_LIMIT_KEY))
	return {
		"ok": game == LOBBY_GAME_VALUE and protocol_version == LOBBY_PROTOCOL_VALUE and spectator_limit == LOBBY_SPECTATOR_LIMIT_VALUE,
		"game": game,
		"protocol": protocol_version,
		"spectator_limit": spectator_limit
	}


func create_host_peer() -> Dictionary:
	var peer: MultiplayerPeer = ClassDB.instantiate("SteamMultiplayerPeer")
	var error := int(peer.call("create_host", 0, []))
	if error != OK:
		peer.close()
	return {"ok": error == OK, "error_code": error, "peer": peer}


func create_client_peer() -> Dictionary:
	var owner_id := int(steam.call("getLobbyOwner", lobby_id))
	var peer: MultiplayerPeer = ClassDB.instantiate("SteamMultiplayerPeer")
	var error := int(peer.call("create_client", owner_id, 0, []))
	if error != OK:
		peer.close()
	return {"ok": error == OK, "error_code": error, "peer": peer}


## SteamMultiplayerPeer derives this mapping from SteamNetworkingSockets' remote
## identity. The action packet is deliberately not involved in this lookup.
func authenticated_identity_for_peer(peer: MultiplayerPeer, peer_id: int) -> String:
	if peer == null or not peer.has_method("get_steam_id_for_peer_id"):
		return ""
	var steam_id := int(peer.call("get_steam_id_for_peer_id", peer_id))
	return "steam:%d" % steam_id if steam_id > 0 else ""


func local_authenticated_identity() -> String:
	if steam == null or not steam.has_method("getSteamID"):
		return ""
	var steam_id := int(steam.call("getSteamID"))
	return "steam:%d" % steam_id if steam_id > 0 else ""


func _on_lobby_created(status: int, created_lobby_id: int) -> void:
	var request_id: int = _pending_create_requests.pop_front() if not _pending_create_requests.is_empty() else 0
	var cancelled := _consume_cancelled(request_id)
	var emitted_status := status
	if status == 1 and request_id != 0:
		if cancelled:
			_leave_lobby_id(created_lobby_id)
		else:
			lobby_id = created_lobby_id
			var game_set := bool(steam.call("setLobbyData", lobby_id, LOBBY_GAME_KEY, LOBBY_GAME_VALUE))
			var protocol_set := bool(steam.call("setLobbyData", lobby_id, LOBBY_PROTOCOL_KEY, LOBBY_PROTOCOL_VALUE))
			var spectator_limit_set := bool(steam.call("setLobbyData", lobby_id, LOBBY_SPECTATOR_LIMIT_KEY, LOBBY_SPECTATOR_LIMIT_VALUE))
			if not game_set or not protocol_set or not spectator_limit_set:
				emitted_status = 0
				_leave_active_lobby()
			else:
				steam.call("setLobbyJoinable", lobby_id, true)
	lobby_created.emit(emitted_status, created_lobby_id, request_id)


func _on_lobby_joined(joined_lobby_id: int, _permissions: int, _locked: bool, response: int) -> void:
	var request_id := _take_join_request(joined_lobby_id)
	var cancelled := _consume_cancelled(request_id)
	if response == 1 and request_id != 0:
		if cancelled:
			_leave_lobby_id(joined_lobby_id)
		else:
			lobby_id = joined_lobby_id
	lobby_joined.emit(joined_lobby_id, response, request_id)


func _on_join_requested(requested_lobby_id: int, _friend_id: int) -> void:
	join_requested.emit(requested_lobby_id)


func _connect_signal(signal_name: StringName, callable: Callable) -> void:
	if steam.has_signal(signal_name) and not steam.is_connected(signal_name, callable):
		steam.connect(signal_name, callable)


func _allocate_request_id() -> int:
	_next_request_id += 1
	return _next_request_id


func _take_join_request(joined_lobby_id: int) -> int:
	for index in range(_pending_join_requests.size()):
		if int(_pending_join_requests[index].lobby_id) == joined_lobby_id:
			var request_id := int(_pending_join_requests[index].request_id)
			_pending_join_requests.remove_at(index)
			return request_id
	return 0


func _consume_cancelled(request_id: int) -> bool:
	if request_id == 0 or not _cancelled_requests.has(request_id):
		return false
	_cancelled_requests.erase(request_id)
	return true


func _leave_lobby_id(leaving_lobby_id: int) -> void:
	if steam != null and leaving_lobby_id != 0:
		steam.call("leaveLobby", leaving_lobby_id)
	if lobby_id == leaving_lobby_id:
		lobby_id = 0


func _leave_active_lobby() -> void:
	_leave_lobby_id(lobby_id)
