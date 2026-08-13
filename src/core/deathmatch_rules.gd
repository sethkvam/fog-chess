class_name DeathmatchRules
extends RefCounted

const ATTEMPTS_PER_PLAYER := 3
const TOTAL_ATTEMPTS := ATTEMPTS_PER_PLAYER * 2
const TIME_BANK_MS := 15_000

# The marker traverses 0 -> 100 -> 0 once every two seconds. Its starting
# offset and the target are deterministic authority-owned functions of the
# match seed, surface square, and attempt index.
const MARKER_PERIOD_MS := 2_000
# The displayed band spans the high-accuracy region around its center; the
# exact integer score remains based on distance from that center.
const TARGET_WIDTH := 16.0

# Bonuses are deliberately small beside the 0..300 raw three-attempt total.
# Each value is applied once per attempt, so equal skill favors stronger
# pieces while a little over four average accuracy lets a rook upset a queen.
# The king is explicit because its chess value is otherwise situational.
const PIECE_MODIFIERS := {
	"P": 0,
	"N": 2,
	"B": 2,
	"R": 6,
	"Q": 10,
	"K": 8,
}

const PIECE_LABELS := {
	"P": "Pawn",
	"N": "Knight",
	"B": "Bishop",
	"R": "Rook",
	"Q": "Queen",
	"K": "King",
}


func new_state() -> Dictionary:
	return {
		"active": false,
		"attacker_color": "",
		"defender_color": "",
		"attacker_piece": "",
		"defender_piece": "",
		"square": -1,
		"seed": 0,
		"current_color": "",
		"attempt_index": 0,
		"attempts": {"w": [], "b": []},
		"remaining_ms": {"w": TIME_BANK_MS, "b": TIME_BANK_MS},
		"attempt_elapsed_ms": 0,
		"result": {"status": "idle"},
	}.duplicate(true)


func begin(attacker_color: String, attacker_piece: String, defender_piece: String, square: int, seed: int = 0) -> Dictionary:
	var state := new_state()
	var defender_color := _opposite(attacker_color)
	if not _valid_color(attacker_color):
		return state.duplicate(true)
	if not _valid_piece(attacker_piece) or not _valid_piece(defender_piece):
		return state.duplicate(true)
	if attacker_piece[0] != attacker_color or defender_piece[0] != defender_color:
		return state.duplicate(true)
	if square < 0 or square >= 64:
		return state.duplicate(true)

	state.active = true
	state.attacker_color = attacker_color
	state.defender_color = defender_color
	state.attacker_piece = attacker_piece
	state.defender_piece = defender_piece
	state.square = square
	state.seed = seed
	state.current_color = attacker_color
	state.result = {"status": "pending"}
	return state.duplicate(true)


func tick(state: Dictionary, delta_ms: int) -> Dictionary:
	var next := state.duplicate(true)
	if delta_ms < 0 or not _active_state(next):
		return next.duplicate(true)

	var color: String = next.current_color
	var available := int(next.remaining_ms[color])
	var consumed := mini(delta_ms, available)
	next.remaining_ms[color] = available - consumed
	next.attempt_elapsed_ms = int(next.attempt_elapsed_ms) + consumed
	if int(next.remaining_ms[color]) <= 0:
		_cancel_in_place(next, "timeout")
	return next.duplicate(true)


func strike(state: Dictionary, color: String) -> Dictionary:
	var next := state.duplicate(true)
	if not _active_state(next) or color != next.current_color:
		return next.duplicate(true)
	if not _valid_color(color) or next.attempts[color].size() >= ATTEMPTS_PER_PLAYER:
		return next.duplicate(true)

	var accuracy := _accuracy(_marker_value(next), _target_center(next))
	next.attempts[color].append(accuracy)
	next.attempt_index = int(next.attempt_index) + 1
	next.attempt_elapsed_ms = 0

	if int(next.attempt_index) >= TOTAL_ATTEMPTS:
		_resolve_in_place(next)
	else:
		next.current_color = next.attacker_color if int(next.attempt_index) % 2 == 0 else next.defender_color
	return next.duplicate(true)


func cancel(state: Dictionary, reason: String) -> Dictionary:
	var next := state.duplicate(true)
	if not _active_state(next) or not reason in ["timeout", "disconnect", "tie"]:
		return next.duplicate(true)
	_cancel_in_place(next, reason)
	return next.duplicate(true)


func projection(state: Dictionary, color: String) -> Dictionary:
	var snapshot := state.duplicate(true)
	var participant := _valid_color(color) and color in [snapshot.get("attacker_color", ""), snapshot.get("defender_color", "")]
	var role := "spectator"
	var opponent_color := ""
	var own_piece := ""
	var opponent_piece := ""
	if participant and color == snapshot.attacker_color:
		role = "attacker"
		opponent_color = snapshot.defender_color
		own_piece = snapshot.attacker_piece
		opponent_piece = snapshot.defender_piece
	elif participant:
		role = "defender"
		opponent_color = snapshot.attacker_color
		own_piece = snapshot.defender_piece
		opponent_piece = snapshot.attacker_piece

	var own_scores: Array = []
	var opponent_scores: Array = []
	var own_remaining := 0
	var opponent_remaining := 0
	if participant:
		own_scores = snapshot.attempts[color].duplicate(true)
		opponent_scores = snapshot.attempts[opponent_color].duplicate(true)
		own_remaining = int(snapshot.remaining_ms[color])
		opponent_remaining = int(snapshot.remaining_ms[opponent_color])

	var marker_phase := 0.0
	var marker_value := 0.0
	var target_center := 0.0
	if bool(snapshot.get("active", false)):
		marker_phase = _marker_phase(snapshot)
		marker_value = _marker_value(snapshot)
		target_center = _target_center(snapshot)

	return {
		"active": bool(snapshot.get("active", false)),
		"role": role,
		"current_color": str(snapshot.get("current_color", "")),
		"own_contender": _piece_label(own_piece),
		"opponent_contender": _piece_label(opponent_piece),
		"attempt_counts": {"own": own_scores.size(), "opponent": opponent_scores.size()},
		"scores": {"own": own_scores, "opponent": opponent_scores},
		"remaining_ms": {"own": own_remaining, "opponent": opponent_remaining},
		"marker_phase": marker_phase,
		"marker_value": marker_value,
		"target_center": target_center,
		"target_width": TARGET_WIDTH,
		"result": _project_result(snapshot.get("result", {})),
	}.duplicate(true)


func _resolve_in_place(state: Dictionary) -> void:
	var attacker_kind: String = state.attacker_piece[1]
	var defender_kind: String = state.defender_piece[1]
	var attacker_raw := _score_total(state.attempts[state.attacker_color])
	var defender_raw := _score_total(state.attempts[state.defender_color])
	var attacker_modified := attacker_raw + int(PIECE_MODIFIERS[attacker_kind]) * ATTEMPTS_PER_PLAYER
	var defender_modified := defender_raw + int(PIECE_MODIFIERS[defender_kind]) * ATTEMPTS_PER_PLAYER
	var winner_role := ""
	var reason := "modified_score"

	if _queen_pawn_matchup(attacker_kind, defender_kind):
		winner_role = "attacker" if attacker_kind == "Q" else "defender"
		reason = "queen_over_pawn"
	elif attacker_modified == defender_modified:
		_cancel_in_place(state, "tie")
		state.result.attacker_raw_score = attacker_raw
		state.result.defender_raw_score = defender_raw
		state.result.attacker_modified_score = attacker_modified
		state.result.defender_modified_score = defender_modified
		return
	else:
		winner_role = "attacker" if attacker_modified > defender_modified else "defender"

	var attacker_wins := winner_role == "attacker"
	var winner_color: String = state.attacker_color if attacker_wins else state.defender_color
	var loser_color: String = state.defender_color if attacker_wins else state.attacker_color
	var winner_piece: String = state.attacker_piece if attacker_wins else state.defender_piece
	var action := "attacker_surfaces" if attacker_wins else "defender_holds"
	state.active = false
	state.current_color = ""
	state.result = {
		"status": "resolved",
		"reason": reason,
		"winner_color": winner_color,
		"winner_role": winner_role,
		"loser_color": loser_color,
		"loser_role": "defender" if attacker_wins else "attacker",
		"attacker_raw_score": attacker_raw,
		"defender_raw_score": defender_raw,
		"attacker_modified_score": attacker_modified,
		"defender_modified_score": defender_modified,
		"action": action,
		"survivor": {
			"role": winner_role,
			"color": winner_color,
			"piece": winner_piece,
			"square": int(state.square),
		},
		"remove_role": "defender" if attacker_wins else "attacker",
	}


func _cancel_in_place(state: Dictionary, reason: String) -> void:
	state.active = false
	state.current_color = ""
	# Cancellation intentionally contains no survivor, removal, or placement
	# instructions: both authoritative pieces remain where they began.
	state.result = {
		"status": "cancelled",
		"reason": reason,
	}


func _active_state(state: Dictionary) -> bool:
	if not bool(state.get("active", false)):
		return false
	if not _valid_color(str(state.get("attacker_color", ""))) or not _valid_color(str(state.get("defender_color", ""))):
		return false
	if state.attacker_color == state.defender_color:
		return false
	if not _valid_piece(str(state.get("attacker_piece", ""))) or not _valid_piece(str(state.get("defender_piece", ""))):
		return false
	if not _valid_color(str(state.get("current_color", ""))):
		return false
	if not state.has("attempts") or not state.has("remaining_ms") or not state.has("attempt_elapsed_ms"):
		return false
	return state.attempts.has("w") and state.attempts.has("b") and state.remaining_ms.has("w") and state.remaining_ms.has("b")


func _marker_phase(state: Dictionary) -> float:
	var position := _positive_mod(int(state.attempt_elapsed_ms) + _marker_offset(state), MARKER_PERIOD_MS)
	return float(position) / float(MARKER_PERIOD_MS)


func _marker_value(state: Dictionary) -> float:
	var phase := _marker_phase(state)
	return phase * 200.0 if phase <= 0.5 else (1.0 - phase) * 200.0


func _marker_offset(state: Dictionary) -> int:
	return _positive_mod(int(state.seed) * 53 + int(state.square) * 97 + int(state.attempt_index) * 311, MARKER_PERIOD_MS)


func _target_center(state: Dictionary) -> float:
	var mixed := int(state.seed) * 37 + int(state.square) * 17 + int(state.attempt_index) * 29 + 11
	return float(20 + _positive_mod(mixed, 61))


func _accuracy(marker: float, target: float) -> int:
	# Two points are lost per unit of marker distance; fifty units away is a
	# complete miss. Rounding makes the authoritative score an integer.
	return int(round(clampf(100.0 - absf(marker - target) * 2.0, 0.0, 100.0)))


func _score_total(scores: Array) -> int:
	var total := 0
	for score in scores:
		total += int(score)
	return total


func _queen_pawn_matchup(first: String, second: String) -> bool:
	return (first == "Q" and second == "P") or (first == "P" and second == "Q")


func _valid_color(color: String) -> bool:
	return color == "w" or color == "b"


func _valid_piece(piece: String) -> bool:
	return piece.length() == 2 and _valid_color(piece[0]) and PIECE_MODIFIERS.has(piece[1])


func _opposite(color: String) -> String:
	return "b" if color == "w" else "w"


func _piece_label(piece: String) -> String:
	return str(PIECE_LABELS.get(piece[1], "")) if piece.length() == 2 else ""


func _positive_mod(value: int, modulo: int) -> int:
	return ((value % modulo) + modulo) % modulo


func _project_result(result: Dictionary) -> Dictionary:
	var status := str(result.get("status", "idle"))
	var safe := {"status": status}
	if status == "cancelled":
		safe.reason = str(result.get("reason", ""))
	elif status == "resolved":
		safe.reason = str(result.get("reason", ""))
		safe.winner_color = str(result.get("winner_color", ""))
		safe.winner_role = str(result.get("winner_role", ""))
		safe.action = str(result.get("action", ""))
	return safe.duplicate(true)
