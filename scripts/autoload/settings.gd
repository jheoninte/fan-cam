extends Node
## Autoload "Settings": user preferences, audio buses, onboarding & AI Fiction notice ack.

const PATH := "user://settings.cfg"

var disclaimer_seen := false
var intro_seen := false
var haptics_on := true
var muted := false
var subtitles_on := true
var language := "ko"  # "ko" | "ja" | "en"
var remote_manifest_url := ""  # Set to Cloudflare R2 JSON URL in production

var _cfg := ConfigFile.new()


func _ready() -> void:
	ensure_buses()
	if _cfg.load(PATH) == OK:
		disclaimer_seen = bool(_cfg.get_value("app", "disclaimer_seen", false))
		intro_seen = bool(_cfg.get_value("app", "intro_seen", false))
		haptics_on = bool(_cfg.get_value("app", "haptics_on", true))
		muted = bool(_cfg.get_value("app", "muted", false))
		subtitles_on = bool(_cfg.get_value("app", "subtitles_on", true))
		language = str(_cfg.get_value("app", "language", "ko"))


func ensure_buses() -> void:
	if AudioServer.get_bus_index("SE") == -1:
		var idx := AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, "SE")


func mark_disclaimer_seen() -> void:
	disclaimer_seen = true
	save()


func mark_intro_seen() -> void:
	intro_seen = true
	disclaimer_seen = true
	save()


func save() -> void:
	_cfg.set_value("app", "disclaimer_seen", disclaimer_seen)
	_cfg.set_value("app", "intro_seen", intro_seen)
	_cfg.set_value("app", "haptics_on", haptics_on)
	_cfg.set_value("app", "muted", muted)
	_cfg.set_value("app", "subtitles_on", subtitles_on)
	_cfg.set_value("app", "language", language)
	_cfg.save(PATH)
