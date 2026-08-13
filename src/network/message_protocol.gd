class_name MessageProtocol
extends RefCounted

const VERSION := 3
const ACTION_TYPES := ["hello", "ready", "move", "descend", "dungeon_move", "ascend", "deathmatch_strike", "offer_draw", "accept_draw", "decline_draw", "resign", "rematch"]
const HELLO_ROLES := ["auto", "player", "spectator"]
const MAX_PACKET_BYTES := 4096
const MAX_IDENTIFIER_BYTES := 128
const MAX_SEQUENCE := 2147483647

const _MESSAGE_FIELDS := ["v", "match_id", "sequence", "action_id", "type", "payload"]


static func action(type: String, match_id: String, sequence: int, payload: Dictionary = {}, action_id: String = "") -> Dictionary:
	return {
		"v": VERSION,
		"match_id": match_id,
		"sequence": sequence,
		"action_id": action_id if not action_id.is_empty() else "%s:%d:%d" % [type, sequence, Time.get_ticks_usec()],
		"type": type,
		"payload": payload.duplicate(true)
	}


static func encode(message: Dictionary) -> String:
	return JSON.stringify(message)


static func decode(packet: String) -> Dictionary:
	var parsed = JSON.parse_string(packet)
	return parsed if parsed is Dictionary else {}


## Checks the wire-size limit before asking the JSON parser to inspect attacker
## controlled input, then applies the same bounded shape validation used by the
## host. `stage` is intended for deterministic seam tests and is never returned
## to a remote player.
static func decode_checked(packet: String) -> Dictionary:
	var packet_bytes := packet.to_utf8_buffer().size()
	if packet_bytes == 0 or packet_bytes > MAX_PACKET_BYTES:
		return {"ok": false, "code": "size", "stage": "size", "message": {}}
	var parser := JSON.new()
	if parser.parse(packet) != OK:
		return {"ok": false, "code": "json", "stage": "json", "message": {}}
	var parsed = parser.data
	if not parsed is Dictionary:
		return {"ok": false, "code": "json", "stage": "json", "message": {}}
	var validation := validate(parsed)
	if not validation.ok:
		return {"ok": false, "code": validation.code, "stage": "shape", "message": {}}
	return {"ok": true, "code": "ok", "stage": "accepted", "message": parsed}


static func validate(message: Dictionary) -> Dictionary:
	if message.size() != _MESSAGE_FIELDS.size():
		return {"ok": false, "code": "shape"}
	for field in message:
		if not field is String or field not in _MESSAGE_FIELDS:
			return {"ok": false, "code": "shape"}
	if not _is_integer_number(message.get("v")) or int(message.v) != VERSION:
		return {"ok": false, "code": "version"}
	if not message.get("type") is String:
		return {"ok": false, "code": "type"}
	var type: String = message.type
	if type not in ACTION_TYPES:
		return {"ok": false, "code": "type"}
	if not message.get("match_id") is String:
		return {"ok": false, "code": "match_id"}
	var match_id: String = message.match_id
	if match_id.to_utf8_buffer().size() > MAX_IDENTIFIER_BYTES:
		return {"ok": false, "code": "match_id"}
	if type != "hello" and match_id.is_empty():
		return {"ok": false, "code": "match_id"}
	if not _is_integer_number(message.get("sequence")):
		return {"ok": false, "code": "sequence"}
	var sequence: int = message.sequence
	if sequence < 0 or sequence > MAX_SEQUENCE:
		return {"ok": false, "code": "sequence"}
	if not message.get("payload") is Dictionary:
		return {"ok": false, "code": "payload"}
	if not message.get("action_id") is String:
		return {"ok": false, "code": "action_id"}
	var action_id: String = message.action_id
	if action_id.is_empty() or action_id.to_utf8_buffer().size() > MAX_IDENTIFIER_BYTES:
		return {"ok": false, "code": "action_id"}
	if not _validate_payload(type, message.payload):
		return {"ok": false, "code": "payload"}
	return {"ok": true, "code": "ok"}


static func _validate_payload(type: String, payload: Dictionary) -> bool:
	match type:
		"hello":
			if payload.is_empty():
				return true
			if payload.size() != 1:
				return false
			if payload.has("token") and payload.token is String:
				var token: String = payload.token
				return not token.is_empty() and token.to_utf8_buffer().size() <= MAX_IDENTIFIER_BYTES
			if payload.has("role") and payload.role is String:
				return payload.role in HELLO_ROLES
			return false
		"move":
			if payload.size() < 2 or payload.size() > 3:
				return false
			for key in payload:
				if not key is String or key not in ["from", "to", "promotion"]:
					return false
			if not payload.has("from") or not payload.has("to"):
				return false
			if not _is_integer_number(payload.from) or not _is_integer_number(payload.to):
				return false
			if int(payload.from) < 0 or int(payload.from) > 63 or int(payload.to) < 0 or int(payload.to) > 63:
				return false
			if payload.has("promotion"):
				return payload.promotion is String and payload.promotion in ["Q", "R", "B", "N"]
			return true
		"descend":
			return payload.size() == 1 and payload.has("from") and _is_square(payload.from)
		"dungeon_move":
			if payload.size() < 2 or payload.size() > 3 or not payload.has("from") or not payload.has("to"):
				return false
			for key in payload:
				if not key is String or key not in ["from", "to", "promotion"]:
					return false
			if not _is_square(payload.from) or not _is_square(payload.to):
				return false
			return not payload.has("promotion") or (payload.promotion is String and payload.promotion in ["Q", "R", "B", "N"])
		"ascend":
			return payload.size() == 1 and payload.has("to") and _is_square(payload.to)
		_:
			return payload.is_empty()


static func _is_square(value: Variant) -> bool:
	return _is_integer_number(value) and int(value) >= 0 and int(value) <= 63


static func _is_integer_number(value: Variant) -> bool:
	if value is int:
		return true
	# Godot's JSON parser represents JSON numbers as floats. Accept only finite,
	# exactly integral values so the wire format cannot smuggle truncation.
	return value is float and is_finite(float(value)) and float(value) == floor(float(value))
