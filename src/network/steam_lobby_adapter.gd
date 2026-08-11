class_name SteamLobbyAdapter
extends Node

signal lobby_created(status: int, lobby_id: int)
signal lobby_joined(lobby_id: int, response: int)
signal join_requested(lobby_id: int)

var steam: Object
var lobby_id := 0
var initialized := false
var leave_requested := false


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


func create_private_lobby() -> void:
	leave_requested = false
	steam.call("createLobby", 0, 2)


func join_lobby(requested_lobby_id: int) -> void:
	leave_requested = false
	steam.call("joinLobby", requested_lobby_id)


## Explicitly leaves the active lobby, or cancels a pending create/join request.
## Repeated calls are safe and result in at most one Steam leaveLobby call.
func leave_lobby() -> void:
	leave_requested = true
	_leave_active_lobby()


func invite_friend() -> bool:
	if steam == null or lobby_id == 0:
		return false
	steam.call("activateGameOverlayInviteDialog", lobby_id)
	return true


func create_host_peer() -> Dictionary:
	var peer: MultiplayerPeer = ClassDB.instantiate("SteamMultiplayerPeer")
	var error := int(peer.call("create_host", 0, []))
	return {"ok": error == OK, "error_code": error, "peer": peer}


func create_client_peer() -> Dictionary:
	var owner_id := int(steam.call("getLobbyOwner", lobby_id))
	var peer: MultiplayerPeer = ClassDB.instantiate("SteamMultiplayerPeer")
	var error := int(peer.call("create_client", owner_id, 0, []))
	return {"ok": error == OK, "error_code": error, "peer": peer}


func _on_lobby_created(status: int, created_lobby_id: int) -> void:
	if status == 1:
		lobby_id = created_lobby_id
		if leave_requested:
			_leave_active_lobby()
		else:
			steam.call("setLobbyJoinable", lobby_id, true)
			steam.call("setLobbyData", lobby_id, "game", "fog_chess")
			steam.call("setLobbyData", lobby_id, "version", "1")
	lobby_created.emit(status, created_lobby_id)


func _on_lobby_joined(joined_lobby_id: int, _permissions: int, _locked: bool, response: int) -> void:
	if response == 1:
		lobby_id = joined_lobby_id
		if leave_requested:
			_leave_active_lobby()
	lobby_joined.emit(joined_lobby_id, response)


func _on_join_requested(requested_lobby_id: int, _friend_id: int) -> void:
	join_requested.emit(requested_lobby_id)


func _connect_signal(signal_name: StringName, callable: Callable) -> void:
	if steam.has_signal(signal_name) and not steam.is_connected(signal_name, callable):
		steam.connect(signal_name, callable)


func _leave_active_lobby() -> void:
	if steam != null and lobby_id != 0:
		steam.call("leaveLobby", lobby_id)
	lobby_id = 0
