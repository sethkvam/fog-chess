extends Node

var SessionScript = preload("res://src/network/network_session.gd")
var EngineScript = preload("res://src/core/chess_engine.gd")
var session
var engine
var role := ""
var port := 0
var sent_white := false
var sent_black := false
var guest_was_connected := false
var reconnect_ready := false
var probes_sent := false
var rejection_notices := 0
var legal_reply_seen := false
var finish_scheduled := false
var client_finished := false


func _ready() -> void:
	engine = EngineScript.new()
	session = SessionScript.new()
	add_child(session)
	session.view_updated.connect(_on_view)
	session.notice.connect(_on_notice)
	session.lobby_changed.connect(_on_lobby_changed)
	var args := OS.get_cmdline_user_args()
	port = _port_from_args(args)
	if port == 0:
		_fail("network harness requires --port=<1-65535>")
		return
	if args.has("--server"):
		role = "server"
	elif args.has("--initial-client"):
		role = "initial_client"
	elif args.has("--client"):
		role = "client"
	else:
		_fail("network harness requires an explicit role")
		return
	if role == "server":
		var response: Dictionary = session.host_local_pair({"base_ms": 0, "disconnect_grace_ms": 10000, "local_port": port}, true)
		if not response.ok:
			_fail(response.error)
			return
		print("NETWORK_READY port=%d" % port)
	else:
		var response: Dictionary = session.join_local_pair(true, {"local_port": port, "dev_reconnect_token": "network-harness-guest"})
		if not response.ok:
			_fail(response.error)
			return
	get_tree().create_timer(12.0).timeout.connect(func(): _fail("network harness timeout"))


func _on_view(view: Dictionary) -> void:
	if view.get("phase", "") != "active":
		return
	if role == "initial_client":
		print("NETWORK_PASS initial client established durable reconnect identity")
		get_tree().quit(0)
		return
	if role == "server":
		var guest: Dictionary = view.get("players", {}).get("guest", {})
		if bool(guest.get("connected", false)):
			guest_was_connected = true
		elif guest_was_connected and not reconnect_ready:
			reconnect_ready = true
			print("NETWORK_RECONNECT_READY")
		if view.get("turn", "") == "w" and sent_white and not sent_black:
			sent_black = true
			if not bool(guest.get("connected", false)):
				_fail("same-token reconnect was not bound to the guest slot")
				return
			if not _has_piece(view, engine.square("e5"), "bP"):
				_fail("white did not receive visible black pawn on e5")
				return
			print("NETWORK_PASS server accepted same-token reconnect and legal reply")
			_schedule_success()
		return
	if role == "client" and view.get("turn", "") == "b" and not sent_black:
		if _has_piece(view, engine.square("e4"), "wP"):
			_fail("black received hidden white pawn on e4")
			return
		print("NETWORK_PASS client snapshot omitted hidden white pawn")
		sent_black = true
		_send_adversarial_packets(view)
	elif role == "client" and view.get("turn", "") == "w" and sent_black:
		legal_reply_seen = _has_piece(view, engine.square("e5"), "bP")
		_maybe_finish_client()


func _on_lobby_changed(label: String) -> void:
	if role != "server" or not reconnect_ready or sent_white:
		return
	if not label.begins_with("Opponent connected"):
		return
	sent_white = true
	session.send_action("move", {"from": engine.square("e2"), "to": engine.square("e4"), "promotion": "Q"})


func _on_notice(message: String) -> void:
	if role == "client" and probes_sent and message in ["Request rejected", "Move rejected"]:
		rejection_notices += 1
		_maybe_finish_client()
		return
	_fail("unexpected network notice: %s" % message)


func _send_adversarial_packets(view: Dictionary) -> void:
	probes_sent = true
	session._server_action.rpc_id(1, "{")
	session._server_action.rpc_id(1, "x".repeat(session.protocol.MAX_PACKET_BYTES + 1))
	var malformed_move: Dictionary = session.protocol.action("move", str(view.get("match_id", "")), 2, {"from": engine.square("e7"), "to": engine.square("e5"), "extra": true}, "malformed-move")
	session._server_action.rpc_id(1, session.protocol.encode(malformed_move))
	var legal_move: Dictionary = session.protocol.action("move", str(view.get("match_id", "")), 2, {"from": engine.square("e7"), "to": engine.square("e5"), "promotion": "Q"}, "duplicate-move")
	var encoded_move: String = session.protocol.encode(legal_move)
	session.local_sequences["guest"] = 2
	session._server_action.rpc_id(1, encoded_move)
	session._server_action.rpc_id(1, encoded_move)


func _maybe_finish_client() -> void:
	if role != "client" or client_finished or not legal_reply_seen or rejection_notices < 4:
		return
	client_finished = true
	print("NETWORK_PASS client rejected malformed, oversized, invalid-shape, and duplicate packets")
	get_tree().quit(0)


func _schedule_success() -> void:
	if finish_scheduled:
		return
	finish_scheduled = true
	get_tree().create_timer(2.0).timeout.connect(func(): get_tree().quit(0))


func _port_from_args(args: PackedStringArray) -> int:
	for argument in args:
		if argument.begins_with("--port="):
			var raw_port := argument.trim_prefix("--port=")
			if raw_port.is_valid_int():
				var parsed_port := raw_port.to_int()
				if parsed_port >= 1 and parsed_port <= 65535:
					return parsed_port
	return 0


func _has_piece(view: Dictionary, square: int, code: String) -> bool:
	for piece in view.get("pieces", []):
		if int(piece.square) == square and str(piece.code) == code:
			return true
	return false


func _fail(message: String) -> void:
	push_error("NETWORK_FAIL: " + message)
	get_tree().quit(1)
