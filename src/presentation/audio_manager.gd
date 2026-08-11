class_name FogAudio
extends Node

var player: AudioStreamPlayer
var ui_tone: AudioStreamWAV
var move_tone: AudioStreamWAV
var handoff_tone: AudioStreamWAV


func _ready() -> void:
	player = AudioStreamPlayer.new()
	add_child(player)
	ui_tone = _make_tone(520.0, 0.055, 0.12)
	move_tone = _make_tone(260.0, 0.11, 0.16)
	handoff_tone = _make_tone(390.0, 0.14, 0.12)


func play_ui() -> void:
	player.stream = ui_tone
	player.play()


func play_move() -> void:
	player.stream = move_tone
	player.play()


func play_handoff() -> void:
	player.stream = handoff_tone
	player.play()


func _exit_tree() -> void:
	# Release an in-flight generated tone before the audio node is torn down.
	# This keeps short-lived harnesses and scene transitions from retaining the
	# playback resource until engine shutdown.
	if is_instance_valid(player):
		player.stop()
		player.stream = null
	ui_tone = null
	move_tone = null
	handoff_tone = null


func _make_tone(frequency: float, duration: float, volume: float) -> AudioStreamWAV:
	var rate := 22050
	var sample_count := int(rate * duration)
	var data := PackedByteArray()
	data.resize(sample_count * 2)
	for index in range(sample_count):
		var envelope := 1.0 - float(index) / sample_count
		var sample := int(sin(TAU * frequency * index / rate) * 32767.0 * volume * envelope)
		data[index * 2] = sample & 0xff
		data[index * 2 + 1] = (sample >> 8) & 0xff
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.stereo = false
	stream.data = data
	return stream
