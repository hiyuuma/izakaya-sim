extends Node

var music := AudioStreamPlayer.new()
var voices: Array[AudioStreamPlayer] = []
var tracks := {}
var effects := {}
var last_played := {}
var next_voice := 0

func _ready() -> void:
	add_child(music)
	music.volume_db = -13
	for name in ["management", "service"]:
		var path := "res://audio/%s.ogg" % name
		if ResourceLoader.exists(path):
			var stream := load(path) as AudioStreamOggVorbis
			stream.loop = true
			tracks[name] = stream
	for name in ["entry", "greet", "order", "toast", "cash", "cook"]:
		var path := "res://audio/%s.wav" % name
		if ResourceLoader.exists(path):
			effects[name] = load(path)
	for index in 6:
		var voice := AudioStreamPlayer.new()
		voice.volume_db = -8
		add_child(voice)
		voices.append(voice)

func set_service(active: bool) -> void:
	var track: AudioStream = tracks.get("service" if active else "management")
	if music.stream != track:
		music.stream = track
		if track != null:
			music.play()

func play_effect(effect: String) -> void:
	if not effects.has(effect):
		return
	var now := Time.get_ticks_msec()
	if now - int(last_played.get(effect, -400)) < 150:
		return
	last_played[effect] = now
	var voice := voices[next_voice]
	next_voice = (next_voice + 1) % voices.size()
	voice.stream = effects[effect]
	voice.play()
