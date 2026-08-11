class_name UserSettings
extends RefCounted

## Persistent local preferences owned by this device, never by a match or peer.
## Audio output is constrained to Godot's conservative -80 dB through 0 dB range.

const DEFAULT_CONFIG_PATH := "user://settings.cfg"
const AUDIO_DB_MIN := -80.0
const AUDIO_DB_MAX := 0.0
const GRAPHICS_PREFERENCES := ["auto", "performance", "quality"]
const DEFAULTS := {
	"reduced_motion": false,
	"audio_db": 0.0,
	"audio_muted": false,
	"graphics_preference": "auto",
	"handoff_cues_enabled": true,
	"first_match_explanation_dismissed": false,
}

var _config_path: String
var _values: Dictionary = DEFAULTS.duplicate(true)


func _init(config_path: String = DEFAULT_CONFIG_PATH) -> void:
	_config_path = config_path


func load() -> Error:
	_values = DEFAULTS.duplicate(true)
	var config := ConfigFile.new()
	var result := config.load(_config_path)
	if result != OK:
		return result
	_values = _sanitize({
		"reduced_motion": config.get_value("accessibility", "reduced_motion", DEFAULTS.reduced_motion),
		"audio_db": config.get_value("audio", "db", DEFAULTS.audio_db),
		"audio_muted": config.get_value("audio", "muted", DEFAULTS.audio_muted),
		"graphics_preference": config.get_value("display", "graphics_preference", DEFAULTS.graphics_preference),
		"handoff_cues_enabled": config.get_value("gameplay", "handoff_cues_enabled", DEFAULTS.handoff_cues_enabled),
		"first_match_explanation_dismissed": config.get_value("onboarding", "first_match_explanation_dismissed", DEFAULTS.first_match_explanation_dismissed),
	})
	return OK


func save() -> Error:
	var config := ConfigFile.new()
	config.set_value("accessibility", "reduced_motion", reduced_motion())
	config.set_value("audio", "db", audio_db())
	config.set_value("audio", "muted", audio_muted())
	config.set_value("display", "graphics_preference", graphics_preference())
	config.set_value("gameplay", "handoff_cues_enabled", handoff_cues_enabled())
	config.set_value("onboarding", "first_match_explanation_dismissed", first_match_explanation_dismissed())
	return config.save(_config_path)


func reset() -> void:
	_values = DEFAULTS.duplicate(true)


func values() -> Dictionary:
	return _values.duplicate(true)


func config_path() -> String:
	return _config_path


func reduced_motion() -> bool:
	return _values.reduced_motion


func set_reduced_motion(value: Variant) -> void:
	_values.reduced_motion = _coerce_bool(value, DEFAULTS.reduced_motion)


func audio_db() -> float:
	return _values.audio_db


func set_audio_db(value: Variant) -> void:
	_values.audio_db = _coerce_audio_db(value)


func audio_muted() -> bool:
	return _values.audio_muted


func set_audio_muted(value: Variant) -> void:
	_values.audio_muted = _coerce_bool(value, DEFAULTS.audio_muted)


func graphics_preference() -> String:
	return _values.graphics_preference


func set_graphics_preference(value: Variant) -> void:
	_values.graphics_preference = _coerce_graphics_preference(value)


func handoff_cues_enabled() -> bool:
	return _values.handoff_cues_enabled


func set_handoff_cues_enabled(value: Variant) -> void:
	_values.handoff_cues_enabled = _coerce_bool(value, DEFAULTS.handoff_cues_enabled)


func first_match_explanation_dismissed() -> bool:
	return _values.first_match_explanation_dismissed


func set_first_match_explanation_dismissed(value: Variant) -> void:
	_values.first_match_explanation_dismissed = _coerce_bool(value, DEFAULTS.first_match_explanation_dismissed)


func _sanitize(raw_values: Dictionary) -> Dictionary:
	return {
		"reduced_motion": _coerce_bool(raw_values.get("reduced_motion"), DEFAULTS.reduced_motion),
		"audio_db": _coerce_audio_db(raw_values.get("audio_db")),
		"audio_muted": _coerce_bool(raw_values.get("audio_muted"), DEFAULTS.audio_muted),
		"graphics_preference": _coerce_graphics_preference(raw_values.get("graphics_preference")),
		"handoff_cues_enabled": _coerce_bool(raw_values.get("handoff_cues_enabled"), DEFAULTS.handoff_cues_enabled),
		"first_match_explanation_dismissed": _coerce_bool(raw_values.get("first_match_explanation_dismissed"), DEFAULTS.first_match_explanation_dismissed),
	}


func _coerce_bool(value: Variant, fallback: bool) -> bool:
	if typeof(value) == TYPE_BOOL:
		return value
	if typeof(value) == TYPE_INT and (value == 0 or value == 1):
		return value == 1
	if typeof(value) == TYPE_STRING:
		match value.to_lower():
			"true", "yes", "1":
				return true
			"false", "no", "0":
				return false
	return fallback


func _coerce_audio_db(value: Variant) -> float:
	if typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT:
		return clampf(float(value), AUDIO_DB_MIN, AUDIO_DB_MAX)
	return DEFAULTS.audio_db


func _coerce_graphics_preference(value: Variant) -> String:
	if typeof(value) == TYPE_STRING and value in GRAPHICS_PREFERENCES:
		return value
	return DEFAULTS.graphics_preference
