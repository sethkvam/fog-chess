extends SceneTree

const TEST_CONFIG_PATH := "/private/tmp/fog-chess-settings-runner.cfg"

var SettingsScript = preload("res://src/ui/user_settings.gd")
var failures: Array[String] = []
var assertions := 0


func _init() -> void:
	_remove_test_config()
	_test_defaults_when_file_is_absent()
	_test_round_trip()
	_test_corrupt_values()
	_remove_test_config()
	_finish()


func _test_defaults_when_file_is_absent() -> void:
	var settings = SettingsScript.new(TEST_CONFIG_PATH)
	_check(settings.load() != OK, "missing config reports a load error")
	_equal(settings.values(), SettingsScript.DEFAULTS, "missing config uses defaults")


func _test_round_trip() -> void:
	var settings = SettingsScript.new(TEST_CONFIG_PATH)
	settings.set_reduced_motion(true)
	settings.set_audio_db(-13.5)
	settings.set_audio_muted(true)
	settings.set_graphics_preference("quality")
	settings.set_handoff_cues_enabled(false)
	settings.set_first_match_explanation_dismissed(true)
	_equal(settings.save(), OK, "settings save succeeds")

	var restored = SettingsScript.new(TEST_CONFIG_PATH)
	_equal(restored.load(), OK, "saved settings load succeeds")
	_equal(restored.values(), {
		"reduced_motion": true,
		"audio_db": -13.5,
		"audio_muted": true,
		"graphics_preference": "quality",
		"handoff_cues_enabled": false,
		"first_match_explanation_dismissed": true,
	}, "all settings survive a round trip")


func _test_corrupt_values() -> void:
	var config := ConfigFile.new()
	config.set_value("accessibility", "reduced_motion", "not-a-bool")
	config.set_value("audio", "db", 99.0)
	config.set_value("audio", "muted", "yes")
	config.set_value("display", "graphics_preference", "ultra")
	config.set_value("gameplay", "handoff_cues_enabled", 0)
	config.set_value("onboarding", "first_match_explanation_dismissed", "false")
	config.set_value("future", "unknown_setting", "ignored")
	_equal(config.save(TEST_CONFIG_PATH), OK, "corrupt fixture save succeeds")

	var settings = SettingsScript.new(TEST_CONFIG_PATH)
	_equal(settings.load(), OK, "corrupt but readable config loads")
	_equal(settings.reduced_motion(), false, "invalid boolean falls back to its default")
	_equal(settings.audio_db(), SettingsScript.AUDIO_DB_MAX, "audio is clamped to safe maximum")
	settings.set_audio_db(-99.0)
	_equal(settings.audio_db(), SettingsScript.AUDIO_DB_MIN, "audio is clamped to safe minimum")
	_equal(settings.audio_muted(), true, "recognized boolean string is coerced")
	_equal(settings.graphics_preference(), "auto", "unknown graphics preference falls back")
	_equal(settings.handoff_cues_enabled(), false, "integer boolean is coerced")
	_equal(settings.first_match_explanation_dismissed(), false, "false string is coerced")
	_check(not settings.values().has("unknown_setting"), "unknown keys are not exposed")


func _remove_test_config() -> void:
	if FileAccess.file_exists(TEST_CONFIG_PATH):
		var result := DirAccess.remove_absolute(TEST_CONFIG_PATH)
		_check(result == OK, "explicit test config cleanup succeeds")


func _finish() -> void:
	if failures.is_empty():
		print("SETTINGS_PASS: %d assertions" % assertions)
		quit(0)
	else:
		for failure in failures:
			push_error("SETTINGS_FAIL: " + failure)
		quit(1)


func _check(condition: bool, message: String) -> void:
	assertions += 1
	if not condition:
		failures.append(message)


func _equal(actual: Variant, expected: Variant, message: String) -> void:
	_check(actual == expected, "%s (expected %s, got %s)" % [message, str(expected), str(actual)])
