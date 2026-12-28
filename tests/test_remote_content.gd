extends Node
## RemoteContent tests against a small local HTTP server.
## Run: godot --headless --path . res://tests/test_remote_content.tscn

const RemoteScript := preload("res://scripts/autoload/remote_content.gd")
const DIR := "user://test_remote_content"
const STILL := "stills/ch01_new.jpg"
const VOICE := "audio/ch01_new.wav"

var _server := TCPServer.new()
var _peers: Array[StreamPeerTCP] = []
var _files := {}  # path -> PackedByteArray; anything else is a 404
var _requests: Array[String] = []
var _base := ""
var _failures := 0


func _ready() -> void:
	_server.listen(0, "127.0.0.1")
	_base = "http://127.0.0.1:%d/" % _server.get_local_port()
	for m in get_method_list():
		if str(m.name).begins_with("test_"):
			print(m.name)
			_wipe(DIR)
			_files.clear()
			_requests.clear()
			ChannelManager._load_local_manifest()
			await call(m.name)
	_wipe(DIR)
	print("FAILED: %d" % _failures if _failures > 0 else "ALL PASSED")
	get_tree().quit(1 if _failures > 0 else 0)


func _process(_delta: float) -> void:
	while _server.is_connection_available():
		_peers.append(_server.take_connection())
	for peer: StreamPeerTCP in _peers.duplicate():
		peer.poll()
		if peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			_peers.erase(peer)
		elif peer.get_available_bytes() > 0:
			var line := peer.get_utf8_string(peer.get_available_bytes()).get_slice("\r\n", 0)
			var path := line.get_slice(" ", 1).trim_prefix("/")
			_requests.append(path)
			var body: PackedByteArray = _files.get(path, PackedByteArray())
			peer.put_data(("HTTP/1.1 %s\r\nContent-Length: %d\r\nConnection: close\r\n\r\n" % [
				"200 OK" if _files.has(path) else "404 Not Found", body.size()]).to_utf8_buffer())
			peer.put_data(body)


func _wipe(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for sub in DirAccess.get_directories_at(dir):
		_wipe(dir.path_join(sub))
	for file in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(file))
	DirAccess.remove_absolute(dir)


func _check(what: String, got: Variant, want: Variant) -> void:
	if got != want:
		_failures += 1
		printerr("  %s: got %s, want %s" % [what, got, want])


func _publish(version: String, title := "새 에피소드") -> void:
	_files["manifest.json"] = JSON.stringify({"version": version, "episodes_pack": "episodes_pack.json"}).to_utf8_buffer()
	_files["episodes_pack.json"] = JSON.stringify({"channels": {"ch01": [{
		"id": "ch01_new", "cam_id": "cam_a", "start_time": "23:45", "title": title,
		"duration": 20.0, "still": STILL, "audio": VOICE,
	}]}}).to_utf8_buffer()


func _publish_assets() -> void:
	_files[STILL] = Image.create(8, 8, false, Image.FORMAT_RGB8).save_jpg_to_buffer()
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.data = PackedByteArray([0, 0, 1, 0, 2, 0, 3, 0])
	wav.save_to_wav(DIR + "_voice.wav")
	_files[VOICE] = FileAccess.get_file_as_bytes(DIR + "_voice.wav")
	DirAccess.remove_absolute(DIR + "_voice.wav")


## Starts the loader as an app launch would, and waits for the sync and its downloads.
func _launch(online := true) -> Node:
	var rc: Node = RemoteScript.new()
	rc.content_dir = DIR
	rc.manifest_url = _base + "manifest.json" if online else ""
	add_child(rc)
	if online:
		var result: Array = await rc.sync_finished
		rc.set_meta("ok", result[0])
		rc.set_meta("added", result[2])
		while not rc._downloading.is_empty():
			await get_tree().process_frame
	await get_tree().process_frame  # Leave the signal handlers, so callers can free the loader.
	return rc


func _titles() -> Array:
	return ChannelManager.get_channel("ch01").get("schedule", []).filter(
		func(ep): return ep.id == "ch01_new").map(func(ep): return ep.title)


func test_new_episode_arrives_and_works_offline() -> void:
	var bundled: int = ChannelManager.get_channel("ch01").schedule.size()
	_publish("1")
	_publish_assets()
	var rc := await _launch()
	_check("ok", rc.get_meta("ok"), true)
	_check("added", rc.get_meta("added"), 1)
	_check("bundled episodes kept", ChannelManager.get_channel("ch01").schedule.size(), bundled + 1)
	_check("still", rc.load_texture(STILL) != null, true)
	_check("voice", rc.load_audio(VOICE) != null, true)
	rc.free()

	ChannelManager._load_local_manifest()
	_check("reset", _titles(), [])
	rc = await _launch(false)
	_check("offline", _titles(), ["새 에피소드"])
	_check("offline still", rc.load_texture(STILL) != null, true)
	rc.free()


func test_same_version_skips_the_pack() -> void:
	_publish("1")
	_publish_assets()
	(await _launch()).free()
	_requests.clear()
	(await _launch()).free()
	_check("requests", _requests, ["manifest.json"] as Array[String])


func test_failed_pack_is_retried() -> void:
	_publish("1", "이전")
	_publish_assets()
	(await _launch()).free()
	_publish("2", "수정")
	_files.erase("episodes_pack.json")
	var rc := await _launch()
	_check("reported", rc.get_meta("ok"), false)
	_check("old kept", _titles(), ["이전"])
	rc.free()
	_publish("2", "수정")
	(await _launch()).free()
	_check("updated", _titles(), ["수정"])


func test_broken_pack_keeps_the_old_one() -> void:
	_publish("1", "이전")
	(await _launch()).free()
	_publish("2")
	_files["episodes_pack.json"] = "<html>".to_utf8_buffer()
	(await _launch()).free()
	ChannelManager._load_local_manifest()
	(await _launch(false)).free()
	_check("old kept", _titles(), ["이전"])


func test_missing_asset_is_retried() -> void:
	_publish("1")
	var rc := await _launch()
	_check("missing", rc.load_texture(STILL), null)
	rc.free()
	_publish_assets()
	rc = await _launch()
	_check("arrived", rc.load_texture(STILL) != null, true)
	rc.free()
