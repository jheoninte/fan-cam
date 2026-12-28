extends Node
## Autoload "ChannelManager": Pseudo-Live broadcast schedule engine & remote cache.

signal manifest_loaded
signal channel_changed(channel_id: String, cam_id: String)
signal clip_cached(clip_id: String, local_path: String)
signal clues_changed

const LOCAL_MANIFEST := "res://data/channels.json"
const CACHE_DIR := "user://cache"
const CLUES_PATH := "user://unlocked_clues.json"

var manifest: Dictionary = {}
var channels: Array = []
var products: Array = []
var current_channel_id := "ch01"
var current_cam_id := "cam_a"
var unlocked_clues: Dictionary = {}  # clue_id -> Dictionary

var _http: HTTPRequest
var _downloading := {}  # clip_id -> true


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(CACHE_DIR)
	_load_clues()
	_load_local_manifest()
	if Settings.remote_manifest_url != "":
		refresh_remote_manifest(Settings.remote_manifest_url)


func _load_local_manifest() -> void:
	var f := FileAccess.open(LOCAL_MANIFEST, FileAccess.READ)
	if f == null:
		push_error("Missing %s" % LOCAL_MANIFEST)
		return
	var parsed = JSON.parse_string(f.get_as_text())
	if typeof(parsed) == TYPE_DICTIONARY:
		_apply_manifest(parsed)


func _apply_manifest(data: Dictionary) -> void:
	manifest = data
	channels = data.get("channels", [])
	products = data.get("products", [])
	if channels.size() > 0 and get_channel(current_channel_id).is_empty():
		current_channel_id = str(channels[0].get("id", "ch01"))
		var cams: Array = channels[0].get("cameras", [])
		if cams.size() > 0:
			current_cam_id = str(cams[0].get("id", "cam_a"))
	manifest_loaded.emit()


func refresh_remote_manifest(url: String) -> void:
	if _http == null:
		_http = HTTPRequest.new()
		add_child(_http)
	var req := HTTPRequest.new()
	add_child(req)
	req.request_completed.connect(func(_res: int, code: int, _hdrs: PackedStringArray, body: PackedByteArray):
		req.queue_free()
		if code == 200:
			var parsed = JSON.parse_string(body.get_string_from_utf8())
			if typeof(parsed) == TYPE_DICTIONARY:
				_apply_manifest(parsed)
	)
	req.request(url)


func get_channel(id: String) -> Dictionary:
	for c in channels:
		if str(c.get("id", "")) == id:
			return c
	return {}


func get_product(id: String) -> Dictionary:
	for p in products:
		if str(p.get("id", "")) == id:
			return p
	return {}


func current_channel() -> Dictionary:
	return get_channel(current_channel_id)


func current_camera() -> Dictionary:
	var ch := current_channel()
	for cam in ch.get("cameras", []):
		if str(cam.get("id", "")) == current_cam_id:
			return cam
	var cams: Array = ch.get("cameras", [])
	return cams[0] if cams.size() > 0 else {}


func select_channel(channel_id: String, cam_id: String = "") -> void:
	var ch := get_channel(channel_id)
	if ch.is_empty():
		return
	current_channel_id = channel_id
	var cams: Array = ch.get("cameras", [])
	if cam_id != "":
		current_cam_id = cam_id
	elif cams.size() > 0:
		current_cam_id = str(cams[0].get("id", "cam_a"))
	channel_changed.emit(current_channel_id, current_cam_id)


func select_camera(cam_id: String) -> void:
	current_cam_id = cam_id
	channel_changed.emit(current_channel_id, current_cam_id)


## Pseudo-Live resolver: returns what is ON AIR right now on (channel_id, cam_id).
## Returns { "mode": "episode"|"ambient", "clip": Dictionary, "offset": float, "next_episode": Dictionary }
func resolve_live_state(channel_id: String, cam_id: String) -> Dictionary:
	var ch := get_channel(channel_id)
	var now := Time.get_datetime_dict_from_system()
	var now_sec: float = now.hour * 3600 + now.minute * 60 + now.second
	var next_ep: Dictionary = {}
	var min_wait := 999999.0

	for ep in ch.get("schedule", []):
		var ep_start := _hhmm_to_sec(str(ep.get("start_time", "00:00")))
		var dur := float(ep.get("duration", 30.0))
		if str(ep.get("cam_id", cam_id)) == cam_id and now_sec >= ep_start and now_sec < ep_start + dur:
			return {
				"mode": "episode",
				"clip": ep,
				"offset": now_sec - ep_start,
				"next_episode": {},
			}
		var wait := ep_start - now_sec
		if wait > 0.0 and wait < min_wait:
			min_wait = wait
			next_ep = ep

	var cam := {}
	for c in ch.get("cameras", []):
		if str(c.get("id", "")) == cam_id:
			cam = c
			break
	if cam.is_empty() and ch.get("cameras", []).size() > 0:
		cam = ch.get("cameras")[0]
	var amb: Dictionary = cam.get("ambient_clip", {
		"id": "amb_default",
		"title": "대기 화면",
		"desc": "현재 조용한 일상 화면이 송출 중입니다.",
		"duration": 20.0,
		"video": "",
	})
	var amb_dur := maxf(float(amb.get("duration", 20.0)), 1.0)
	return {
		"mode": "ambient",
		"clip": amb,
		"offset": fmod(now_sec, amb_dur),
		"next_episode": next_ep,
	}


## Returns "on_air", "past", or "upcoming" for an episode entry.
func episode_status(ep: Dictionary) -> String:
	var now := Time.get_datetime_dict_from_system()
	var now_sec: float = now.hour * 3600 + now.minute * 60 + now.second
	var start_sec := _hhmm_to_sec(str(ep.get("start_time", "00:00")))
	var dur := float(ep.get("duration", 30.0))
	if now_sec >= start_sec and now_sec < start_sec + dur:
		return "on_air"
	elif now_sec >= start_sec + dur:
		return "past"
	return "upcoming"


## Resolves local res:// or cached user:// video path; downloads remote .ogv if URL.
func resolve_video_path(clip: Dictionary) -> String:
	var src := str(clip.get("video", ""))
	if src == "":
		return ""
	if src.begins_with("res://"):
		return src if FileAccess.file_exists(src) else ""
	if src.begins_with("http://") or src.begins_with("https://"):
		var clip_id := str(clip.get("id", "clip"))
		var local := "%s/%s.ogv" % [CACHE_DIR, clip_id]
		if FileAccess.file_exists(local):
			return local
		_download_clip(clip_id, src, local)
		return ""
	return ""


func _download_clip(clip_id: String, url: String, dst: String) -> void:
	if _downloading.has(clip_id):
		return
	_downloading[clip_id] = true
	var req := HTTPRequest.new()
	add_child(req)
	req.download_file = dst + ".tmp"
	req.request_completed.connect(func(_res: int, code: int, _hdrs: PackedStringArray, _body: PackedByteArray):
		_downloading.erase(clip_id)
		req.queue_free()
		if code == 200 and FileAccess.file_exists(dst + ".tmp"):
			DirAccess.rename_absolute(dst + ".tmp", dst)
			clip_cached.emit(clip_id, dst)
	)
	req.request(url)


static func _hhmm_to_sec(hhmm: String) -> float:
	var parts := hhmm.split(":")
	if parts.size() < 2:
		return 0.0
	return float(int(parts[0]) * 3600 + int(parts[1]) * 60)


func _load_clues() -> void:
	if not FileAccess.file_exists(CLUES_PATH):
		unlocked_clues = {}
		return
	var f := FileAccess.open(CLUES_PATH, FileAccess.READ)
	if f == null:
		unlocked_clues = {}
		return
	var parsed = JSON.parse_string(f.get_as_text())
	if typeof(parsed) == TYPE_DICTIONARY:
		unlocked_clues = parsed
	else:
		unlocked_clues = {}


func _save_clues() -> void:
	var f := FileAccess.open(CLUES_PATH, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(unlocked_clues, "\t"))


func unlock_clue(clue_id: String, info: Dictionary) -> void:
	if clue_id == "":
		return
	unlocked_clues[clue_id] = info
	_save_clues()
	clues_changed.emit()


func has_clue(clue_id: String) -> bool:
	return unlocked_clues.has(clue_id)


func clues_for_cast(cast_name: String) -> Array:
	var res: Array = []
	for cid in unlocked_clues.keys():
		var item: Dictionary = unlocked_clues[cid]
		var target := str(item.get("target_cast", ""))
		if target != "" and cast_name.find(target) != -1:
			res.append(item)
	return res


func clue_for_episode(ep_id: String) -> Dictionary:
	for cid in unlocked_clues.keys():
		var item: Dictionary = unlocked_clues[cid]
		if str(item.get("ep_id", "")) == ep_id:
			return item
	return {}
