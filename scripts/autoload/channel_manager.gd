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


func total_clue_count() -> int:
	var seen := {}
	for ch in channels:
		for ep in ch.get("schedule", []):
			var ch_obj: Dictionary = ep.get("choice", {})
			for opt in ch_obj.get("options", []):
				var cid := str(opt.get("clue_id", ""))
				if cid != "":
					seen[cid] = true
	return seen.size()


func unlocked_clue_count() -> int:
	return unlocked_clues.size()


func connection_board() -> Array:
	var defs := [
		{
			"id": "conn_mina_402",
			"pair": "CH.01 미나 ↔ CH.02 402호",
			"summary": "미나가 숨긴 자정 15분 결제 영수증은 CH.02 스위트 402호 '성인 2명' 기록과 정확히 겹친다. 그녀의 밤은 단순한 회사 상사와의 외도가 아니었다.",
			"clue_ids": ["ch01_ep07_mina_key", "ch02_h_ep01_aoi_ledger"],
		},
		{
			"id": "conn_yui_vip",
			"pair": "CH.01 유이 ↔ CH.05 VIP-03",
			"summary": "크림색 봉투 속 CH.05 초대장과 검은 키 'VIP-03' 출입 로그의 '22세 · 여대생' 메모가 일치한다. 레오나의 계약서에는 이미 유이 이름이 적혀 있다.",
			"clue_ids": ["ch01_ep03_yui_env", "ch05_n_ep01_blackkey", "ch05_n_ep02_black_env"],
		},
		{
			"id": "conn_haru_402",
			"pair": "CH.01 하루 ↔ CH.02 402호",
			"summary": "하루의 암실 미공개 필름과 402호 은색 가방 속 흑백 밀착인화지가 같은 출처다. 누군가 셰어하우스의 밤을 비싼 값에 사들이고 있다.",
			"clue_ids": ["ch01_ep03_haru_cam", "ch02_h_ep01_guest_case", "ch05_n_ep01_ren_note"],
		},
		{
			"id": "conn_kenji_ren",
			"pair": "CH.01 켄지 ↔ CH.05 렌",
			"summary": "우리가 지켜보던 셰어하우스 실시간 스트림이 CH.05 VIP 룸 소파 뒤 노트북에도 그대로 열려 있었다. 렌과 켄지는 같은 편이었다.",
			"clue_ids": ["ch05_n_ep02_second_silhouette"],
		},
		{
			"id": "conn_island_hotel",
			"pair": "CH.03 카이·리나 ↔ CH.02 호텔",
			"summary": "리나의 약혼 반지와 카이의 심야 요트 허가증, 그리고 CH.02 호텔 키 알림. 섬 로맨스 쇼의 무카메라 시간대는 외부 VIP 거래 통로였다.",
			"clue_ids": ["ch03_i_ep01_kai_phone", "ch03_i_ep02_ring", "ch03_i_ep02_boat_pass"],
		},
		{
			"id": "conn_apt_mina",
			"pair": "CH.04 302호 ↔ CH.01 미나",
			"summary": "남편이 출장 간 밤 302호에 드나든 낯선 남자의 코트 속 명함은 미나의 직장 팀장 이름이었다. 301호 외시경은 이미 그 장면을 찍어 두었다.",
			"clue_ids": ["ch04_a_ep02_visitor", "ch04_a_ep02_peephole"],
		},
	]
	var out: Array = []
	for d in defs:
		var matched := 0
		var req: Array = d["clue_ids"]
		for cid in req:
			if has_clue(str(cid)):
				matched += 1
		var entry: Dictionary = d.duplicate(true)
		entry["unlocked"] = (matched > 0)
		entry["matched"] = matched
		entry["total"] = req.size()
		out.append(entry)
	return out
