extends Node
## Short UI sound effects (compatible with cctv301 assets/audio/sfx/*.wav).

const DIR := "res://assets/audio/sfx/%s.wav"
const NAMES := ["click", "switch", "static", "shutter", "card", "stinger", "stamp"]
const VOICES := 4

var _streams := {}
var _players: Array[AudioStreamPlayer] = []
var _next := 0


func _ready() -> void:
	for n in NAMES:
		var path: String = DIR % n
		if ResourceLoader.exists(path):
			_streams[n] = load(path)
	Settings.ensure_buses()
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		p.bus = "SE"
		p.volume_db = -6.0
		add_child(p)
		_players.append(p)


func play(sound: String) -> void:
	if Settings.muted or not _streams.has(sound):
		return
	var p := _players[_next]
	_next = (_next + 1) % VOICES
	p.stream = _streams[sound]
	p.play()
