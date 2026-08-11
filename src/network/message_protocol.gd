class_name MessageProtocol
extends RefCounted

const VERSION := 1
const ACTION_TYPES := ["hello", "ready", "move", "offer_draw", "accept_draw", "decline_draw", "resign", "rematch"]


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


static func validate(message: Dictionary) -> Dictionary:
	if int(message.get("v", 0)) != VERSION:
		return {"ok": false, "code": "version"}
	var type := str(message.get("type", ""))
	if type not in ACTION_TYPES:
		return {"ok": false, "code": "type"}
	if type != "hello" and str(message.get("match_id", "")).is_empty():
		return {"ok": false, "code": "match_id"}
	if int(message.get("sequence", -1)) < 0:
		return {"ok": false, "code": "sequence"}
	if not message.get("payload", {}) is Dictionary:
		return {"ok": false, "code": "payload"}
	if str(message.get("action_id", "")).is_empty():
		return {"ok": false, "code": "action_id"}
	return {"ok": true, "code": "ok"}
