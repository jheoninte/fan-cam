extends Node
## Autoload "Settings": user preferences, audio buses, AI Fiction notice ack.

const PATH := "user://settings.cfg"

var disclaimer_seen := false
var haptics_on := true
var muted := false
var remote_manifest_url := ""  # Set to Cloudflare R2 JSON URL in production

var _cfg := ConfigFile.new()


func _ready() -> void:
	ensure_buses()
	if _cfg.load(PATH) == OK:
		disclaimer_seen = bool(_cfg.get_value("app", "disclaimer_seen", false))
		haptics_on = bool(_cfg.get_value("app", "haptics_on", true))
		muted = bool(_cfg.get_value("app", "muted", false))


func ensure_buses() -> void:
	if AudioServer.get_bus_index("SE") == -1:
		var idx := AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, "SE")


func mark_disclaimer_seen() -> void:
	disclaimer_seen = true
	save()


func save() -> void:
	_cfg.set_value("app", "disclaimer_seen", disclaimer_seen)
	_cfg.set_value("app", "haptics_on", haptics_on)
	_cfg.set_value("app", "muted", muted)
	_cfg.save(PATH)
