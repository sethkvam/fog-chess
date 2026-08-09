class_name FilteredView
extends RefCounted

var _fog = preload("res://src/core/fog_visibility.gd").new()
var _engine = preload("res://src/core/chess_engine.gd").new()


func for_player(state: Dictionary, color: String, metadata: Dictionary = {}) -> Dictionary:
	var visible: Dictionary = _fog.visible_squares(state, color)
	var visible_squares: Array[int] = []
	var pieces: Array[Dictionary] = []
	for key in visible.keys():
		visible_squares.append(int(key))
	visible_squares.sort()
	for index in range(64):
		var code: String = state.board[index]
		if code.is_empty():
			continue
		if code[0] == color or visible.has(index):
			pieces.append({"square": index, "code": code})

	var view := {
		"match_id": str(metadata.get("match_id", "")),
		"phase": str(metadata.get("phase", "active")),
		"color": color,
		"turn": state.turn,
		"visible_squares": visible_squares,
		"pieces": pieces,
		"in_check": _engine.is_in_check(state, color),
		"result": metadata.get("result", state.get("result", {})).duplicate(true),
		"clocks": metadata.get("clocks", {}).duplicate(true),
		"players": metadata.get("players", {}).duplicate(true),
		"draw_offer": str(metadata.get("draw_offer", "")),
		"connection": str(metadata.get("connection", "connected")),
		"history": _filtered_history(metadata.get("events", []), color),
		"own_castling": {
			"king": bool(state.castling.get(color + "K", false)),
			"queen": bool(state.castling.get(color + "Q", false))
		}
	}
	return view


func presentation_candidates(view: Dictionary, origin: int) -> Array[int]:
	var candidates: Array[int] = []
	if origin < 0 or origin >= 64:
		return candidates
	var board: Array[String] = []
	board.resize(64)
	board.fill("")
	for piece in view.get("pieces", []):
		var square := int(piece.get("square", -1))
		if square >= 0 and square < 64:
			board[square] = str(piece.get("code", ""))
	if board[origin].is_empty() or board[origin][0] != str(view.get("color", "")):
		return candidates
	var color: String = view.color
	var state := {
		"board": board,
		"turn": color,
		"castling": {"wK": false, "wQ": false, "bK": false, "bQ": false},
		"en_passant": -1
	}
	state.castling[color + "K"] = bool(view.get("own_castling", {}).get("king", false))
	state.castling[color + "Q"] = bool(view.get("own_castling", {}).get("queen", false))
	for move in _engine.pseudo_moves(state, origin):
		var target := int(move.to)
		if not candidates.has(target):
			candidates.append(target)
	candidates.sort()
	return candidates


func _filtered_history(events: Array, color: String) -> Array[String]:
	var history: Array[String] = []
	for event in events:
		if str(event.get("color", "")) == color:
			history.append(_describe(event))
			continue
		var before: Array = event.get("visible_before", {}).get(color, [])
		var after: Array = event.get("visible_after", {}).get(color, [])
		if before.has(int(event.get("from", -1))) and after.has(int(event.get("to", -1))):
			history.append(_describe(event))
		else:
			history.append("Opponent moved")
	return history


func _describe(event: Dictionary) -> String:
	var piece: String = str(event.get("piece", "?"))
	var label := piece.substr(1, 1) if piece.length() == 2 else "?"
	var text := "%s %s-%s" % [label, _engine.square_name(int(event.get("from", -1))), _engine.square_name(int(event.get("to", -1)))]
	if not str(event.get("captured", "")).is_empty():
		text += " capture"
	if not str(event.get("promotion", "")).is_empty():
		text += "=" + str(event.promotion)
	if not str(event.get("castle", "")).is_empty():
		text = "Castle " + str(event.castle)
	return text

