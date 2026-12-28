extends Node
## Autoload "RemoteContent": App-Store-free incremental episode & asset sync.
## Set DEFAULT_MANIFEST_URL to the deployed manifest.json (see remote_content_template/README.md).
## Settings.remote_manifest_url is a different format: a full replacement for data/channels.json.

signal sync_started
signal sync_finished(ok: bool, message: String, added_count: int)
signal asset_ready(path: String)

const DEFAULT_MANIFEST_URL := "https://parallel-tv-content.pages.dev/manifest.json"

var manifest_url := DEFAULT_MANIFEST_URL
var content_dir := "user://content"
var remote_version := ""
var syncing := false
var _downloading := {}  # url -> true


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(_assets_dir())
	# Apply any previously cached remote episode pack immediately (offline-first).
	if FileAccess.file_exists(_episodes_cache()):
		_merge_episodes_file(_episodes_cache())
	if manifest_url != "":
		sync_now.call_deferred()


func _assets_dir() -> String:
	return content_dir + "/assets"


func _manifest_cache() -> String:
	return content_dir + "/manifest.json"


func _episodes_cache() -> String:
	return content_dir + "/episodes_pack.json"


func sync_now(url_override: String = "") -> void:
	if syncing:
		return
	var url := url_override if url_override != "" else manifest_url
	if url == "":
		sync_finished.emit(false, "원격 CDN URL이 설정되지 않았습니다.", 0)
		return
	syncing = true
	sync_started.emit()
	var req := HTTPRequest.new()
	add_child(req)
	req.request_completed.connect(func(_res: int, code: int, _hdrs: PackedStringArray, body: PackedByteArray):
		req.queue_free()
		if code != 200:
			syncing = false
			sync_finished.emit(false, "manifest 요청 실패 (%d)" % code, 0)
			return
		var parsed = JSON.parse_string(body.get_string_from_utf8())
		if typeof(parsed) != TYPE_DICTIONARY:
			syncing = false
			sync_finished.emit(false, "manifest JSON 형식 오류", 0)
			return
		_handle_manifest(url, parsed)
	)
	var err := req.request(url)
	if err != OK:
		req.queue_free()
		syncing = false
		sync_finished.emit(false, "네트워크 요청 오류 (%d)" % err, 0)


func _handle_manifest(base_url: String, data: Dictionary) -> void:
	var new_ver := str(data.get("version", ""))
	var cached_ver := _read_cached_version()
	var pack_rel := str(data.get("episodes_pack", "episodes_pack.json"))
	var pack_url := _resolve_relative_url(base_url, pack_rel)

	remote_version = new_ver

	if new_ver != "" and new_ver == cached_ver and FileAccess.file_exists(_episodes_cache()):
		# Retry assets that failed or were cut off on an earlier launch.
		_prefetch_pack_assets(base_url, _episodes_cache())
		syncing = false
		sync_finished.emit(true, "최신 상태 (%s)" % new_ver, 0)
		return

	var req := HTTPRequest.new()
	add_child(req)
	req.download_file = _episodes_cache() + ".tmp"
	req.request_completed.connect(func(_res: int, code: int, _hdrs: PackedStringArray, _body: PackedByteArray):
		req.queue_free()
		syncing = false
		if code != 200 or not _is_episodes_pack(_episodes_cache() + ".tmp"):
			DirAccess.remove_absolute(_episodes_cache() + ".tmp")
			sync_finished.emit(false, "에피소드 팩 다운로드 실패 (%d)" % code, 0)
			return
		DirAccess.rename_absolute(_episodes_cache() + ".tmp", _episodes_cache())
		# Record the version only now, so a failed pack download is retried next launch.
		var f := FileAccess.open(_manifest_cache(), FileAccess.WRITE)
		if f != null:
			f.store_string(JSON.stringify(data, "\t"))
			f.close()
		var added := _merge_episodes_file(_episodes_cache())
		_prefetch_pack_assets(base_url, _episodes_cache())
		sync_finished.emit(true, "원격 업데이트 완료 (%s)" % new_ver, added)
	)
	var err := req.request(pack_url)
	if err != OK:
		req.queue_free()
		syncing = false
		sync_finished.emit(false, "네트워크 요청 오류 (%d)" % err, 0)


func _is_episodes_pack(path: String) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	return typeof(parsed) == TYPE_DICTIONARY and typeof(parsed.get("channels")) == TYPE_DICTIONARY


func _read_cached_version() -> String:
	if not FileAccess.file_exists(_manifest_cache()):
		return ""
	var f := FileAccess.open(_manifest_cache(), FileAccess.READ)
	if f == null:
		return ""
	var parsed = JSON.parse_string(f.get_as_text())
	if typeof(parsed) == TYPE_DICTIONARY:
		return str(parsed.get("version", ""))
	return ""


func _merge_episodes_file(path: String) -> int:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return 0
	var parsed = JSON.parse_string(f.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return 0
	var packs: Dictionary = parsed.get("channels", {})
	var added := 0
	for ch_id in packs.keys():
		var ch := ChannelManager.get_channel(str(ch_id))
		if ch.is_empty():
			continue
		var sched: Array = ch.get("schedule", [])
		var existing_idx := {}
		for i in sched.size():
			existing_idx[str(sched[i].get("id", ""))] = i
		var incoming: Array = packs[ch_id]
		for ep in incoming:
			var eid := str(ep.get("id", ""))
			if eid == "":
				continue
			if existing_idx.has(eid):
				sched[int(existing_idx[eid])] = ep
			else:
				sched.append(ep)
				added += 1
		ch["schedule"] = sched
	if added > 0:
		ChannelManager.manifest_loaded.emit()
	return added


func _prefetch_pack_assets(base_url: String, pack_path: String) -> void:
	var f := FileAccess.open(pack_path, FileAccess.READ)
	if f == null:
		return
	var parsed = JSON.parse_string(f.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var packs: Dictionary = parsed.get("channels", {})
	for ch_id in packs.keys():
		for ep in packs[ch_id]:
			_ensure_remote_asset(base_url, str(ep.get("still", "")))
			_ensure_remote_asset(base_url, str(ep.get("audio", "")))
			for s in ep.get("stills", []):
				_ensure_remote_asset(base_url, str(s.get("path", "")))
			var choice: Dictionary = ep.get("choice", {})
			for opt in choice.get("options", []):
				_ensure_remote_asset(base_url, str(opt.get("focus_still", "")))


func _ensure_remote_asset(base_url: String, raw_path: String) -> void:
	if raw_path == "" or raw_path.begins_with("res://") or raw_path.begins_with("user://"):
		return
	var local_path := local_path_for(raw_path)
	if FileAccess.file_exists(local_path):
		return
	var url := _resolve_relative_url(base_url, raw_path)
	if _downloading.has(url):
		return
	_downloading[url] = true
	var parent_dir := local_path.get_base_dir()
	DirAccess.make_dir_recursive_absolute(parent_dir)
	var req := HTTPRequest.new()
	add_child(req)
	req.download_file = local_path + ".tmp"
	req.request_completed.connect(func(_res: int, code: int, _hdrs: PackedStringArray, _body: PackedByteArray):
		_downloading.erase(url)
		req.queue_free()
		if code == 200 and FileAccess.file_exists(local_path + ".tmp"):
			DirAccess.rename_absolute(local_path + ".tmp", local_path)
			asset_ready.emit(raw_path)
		else:
			DirAccess.remove_absolute(local_path + ".tmp")
	)
	if req.request(url) != OK:
		_downloading.erase(url)
		req.queue_free()


func local_path_for(raw_path: String) -> String:
	if raw_path.begins_with("res://") or raw_path.begins_with("user://"):
		return raw_path
	if raw_path.begins_with("http://") or raw_path.begins_with("https://"):
		var parts := raw_path.split("/")
		var fname := parts[parts.size() - 1]
		return "%s/%s" % [_assets_dir(), fname]
	return "%s/%s" % [_assets_dir(), raw_path.trim_prefix("/")]


func resolve_local_or_res(raw_path: String) -> String:
	if raw_path == "":
		return ""
	if raw_path.begins_with("res://"):
		return raw_path if ResourceLoader.exists(raw_path) else ""
	var local := local_path_for(raw_path)
	return local if FileAccess.file_exists(local) else ""


func load_texture(raw_path: String) -> Texture2D:
	var p := resolve_local_or_res(raw_path)
	if p == "":
		return null
	if p.begins_with("res://"):
		return load(p) as Texture2D
	var img := Image.load_from_file(p)
	if img == null or img.is_empty():
		return null
	return ImageTexture.create_from_image(img)


func load_audio(raw_path: String) -> AudioStream:
	var p := resolve_local_or_res(raw_path)
	if p == "":
		return null
	if p.begins_with("res://"):
		return load(p) as AudioStream
	var ext := p.get_extension().to_lower()
	match ext:
		"ogg":
			return AudioStreamOggVorbis.load_from_file(p)
		"wav":
			return AudioStreamWAV.load_from_file(p)
		"mp3":
			return AudioStreamMP3.load_from_file(p)
	return null


static func _resolve_relative_url(base_manifest_url: String, target: String) -> String:
	if target.begins_with("http://") or target.begins_with("https://"):
		return target
	var idx := base_manifest_url.rfind("/")
	if idx == -1:
		return target
	return base_manifest_url.substr(0, idx + 1) + target.trim_prefix("/")
