extends Node

var SessionScript = preload("res://src/network/network_session.gd")
var EngineScript = preload("res://src/core/chess_engine.gd")
var session
var engine
var role := ""
var sent_white := false
var sent_black := false


func _ready() -> void:
	engine = EngineScript.new()
	session = SessionScript.new()
	add_child(session)
	session.view_updated.connect(_on_view)
	session.notice.connect(func(message: String):
		if not sent_black:
			push_error("NETWORK_NOTICE: " + message)
	)
	var args := OS.get_cmdline_user_args()
	role = "server" if args.has("--server") else "client"
	if role == "server":
		var response: Dictionary = session.host_local_pair({"base_ms": 0}, true)
		if not response.ok:
			_fail(response.error)
	else:
		var response: Dictionary = session.join_local_pair(true)
		if not response.ok:
			_fail(response.error)
	get_tree().create_timer(8.0).timeout.connect(func(): _fail("network harness timeout"))


func _on_view(view: Dictionary) -> void:
	if view.get("phase", "") != "active":
		return
	if role == "server" and view.get("turn", "") == "w" and not sent_white:
		if sent_black:
			if not _has_piece(view, engine.square("e5"), "bP"):
				_fail("white did not receive visible black pawn on e5")
				return
			print("NETWORK_PASS server observed legal reply through filtered snapshot")
			get_tree().quit(0)
			return
		sent_white = true
		session.send_action("move", {"from": engine.square("e2"), "to": engine.square("e4"), "promotion": "Q"})
	elif role == "client" and view.get("turn", "") == "b" and not sent_black:
		if _has_piece(view, engine.square("e4"), "wP"):
			_fail("black received hidden white pawn on e4")
			return
		print("NETWORK_PASS client snapshot omitted hidden white pawn")
		sent_black = true
		session.send_action("move", {"from": engine.square("e7"), "to": engine.square("e5"), "promotion": "Q"})
		get_tree().create_timer(0.8).timeout.connect(func(): get_tree().quit(0))
	elif role == "server" and view.get("turn", "") == "w" and sent_white:
		sent_black = true
		if not _has_piece(view, engine.square("e5"), "bP"):
			_fail("white did not receive visible black pawn on e5")
			return
		print("NETWORK_PASS server observed legal reply through filtered snapshot")
		get_tree().quit(0)


func _has_piece(view: Dictionary, square: int, code: String) -> bool:
	for piece in view.get("pieces", []):
		if int(piece.square) == square and str(piece.code) == code:
			return true
	return false


func _fail(message: String) -> void:
	push_error("NETWORK_FAIL: " + message)
	get_tree().quit(1)
