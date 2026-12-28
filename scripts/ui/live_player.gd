class_name LivePlayer
extends Control
## Edge-to-edge 16:9 Pseudo-Live Broadcast Player.
## Playback priority:
## 1) Local/cached .ogv video (VideoStreamTheora)
## 2) Multi-cut observation stills array ("stills") or single still ("still") with Ken Burns + crossfade + voice WAV + subtitles
## 3) Atmospheric procedural placeholder

signal clip_finished
signal time_tick(position: float)
signal swipe_channel(direction: int)
signal fullscreen_toggled(is_full: bool)
signal live_return_requested

var _clip: Dictionary = {}
var _next_ep: Dictionary = {}
var _length := 20.0
var _position := 0.0
var _use_video := false
var _use_still := false
var _use_audio := false
var _is_archive := false
var _is_fullscreen := false
var _controls_visible := true
var _seeking := false
var _noise_t := 0.0
var _accent := UiKit.CYAN

var _cuts: Array = []          # [{"path": String, "at": float}]
var _current_cut_idx := -1
var _cut_textures: Array = []  # preloaded Texture2D per cut
var _fade_tween: Tween

var _drag_start := Vector2.INF

var _bg: ColorRect
var _still_prev: TextureRect
var _still: TextureRect
var _video: VideoStreamPlayer
var _voice: AudioStreamPlayer
var _ambient: AudioStreamPlayer
var _ambient_pb: AudioStreamGeneratorPlayback
var _ambient_phase := 0.0
var _ambient_lp := 0.0
var _ambient_mode := "ch01"
var _is_night_clip := false
var _flash_fx: ColorRect
var _scanlines: ColorRect
var _static_fx: ColorRect
var _top_grad: TextureRect
var _bot_grad: TextureRect

var _cam_label: Label
var _clock_label: Label
var _status_pill: PanelContainer
var _status_label: Label
var _ai_badge: PanelContainer
var _countdown_pill: PanelContainer
var _countdown_label: Label
var _subtitle_pill: PanelContainer
var _subtitle_label: Label

var _placeholder_box: VBoxContainer
var _title_label: Label
var _desc_label: Label

var _controls_layer: Control
var _mute_btn: Button
var _full_btn: Button
var _live_btn: Button
var _seek_box: HBoxContainer
var _seek_slider: HSlider
var _seek_time: Label
var _progress_bar: ColorRect


func _init() -> void:
	clip_contents = true
	custom_minimum_size = Vector2(720, 405)
	mouse_filter = Control.MOUSE_FILTER_STOP

	_bg = ColorRect.new()
	_bg.color = Color("0c1118")
	_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg)

	_still_prev = _make_still_layer()
	add_child(_still_prev)
	_still = _make_still_layer()
	add_child(_still)

	_video = VideoStreamPlayer.new()
	_video.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_video.expand = true
	_video.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_video.finished.connect(_on_video_finished)
	add_child(_video)

	_voice = AudioStreamPlayer.new()
	_voice.volume_db = 0.0
	add_child(_voice)

	_ambient = AudioStreamPlayer.new()
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = 22050.0
	gen.buffer_length = 0.25
	_ambient.stream = gen
	_ambient.volume_db = -24.0
	add_child(_ambient)

	_placeholder_box = VBoxContainer.new()
	_placeholder_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_placeholder_box.offset_left = 44
	_placeholder_box.offset_right = -44
	_placeholder_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_placeholder_box.add_theme_constant_override("separation", 10)
	_placeholder_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_placeholder_box)

	_title_label = UiKit.label("", 25, UiKit.TEXT, true)
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_placeholder_box.add_child(_title_label)

	_desc_label = UiKit.label("", 18, Color(0.84, 0.88, 0.94, 0.82), true)
	_desc_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_placeholder_box.add_child(_desc_label)

	_scanlines = Crt.scanlines()
	_scanlines.modulate.a = 0.28
	add_child(_scanlines)

	_top_grad = _make_gradient(true)
	add_child(_top_grad)
	_bot_grad = _make_gradient(false)
	add_child(_bot_grad)

	_static_fx = Crt.static_noise()
	add_child(_static_fx)

	_flash_fx = ColorRect.new()
	_flash_fx.color = Color(1, 1, 1, 0.0)
	_flash_fx.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_flash_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_flash_fx)

	var tl := VBoxContainer.new()
	tl.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE, 14)
	tl.add_theme_constant_override("separation", 2)
	tl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tl)

	_cam_label = UiKit.mono_label("", 19, Color.WHITE)
	_cam_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_cam_label.add_theme_constant_override("outline_size", 4)
	tl.add_child(_cam_label)

	_clock_label = UiKit.mono_label("", 15, Color(0.88, 0.92, 0.97, 0.88))
	_clock_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_clock_label.add_theme_constant_override("outline_size", 3)
	tl.add_child(_clock_label)

	_status_pill = PanelContainer.new()
	_status_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_pill.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 14)
	_status_pill.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_status_pill.add_theme_stylebox_override("panel", UiKit.style_box(UiKit.LIVE, Color.TRANSPARENT, 999, 12, 5, 0))
	_status_label = UiKit.mono_label("● LIVE", 17, Color.WHITE)
	_status_pill.add_child(_status_label)
	add_child(_status_pill)

	_subtitle_pill = PanelContainer.new()
	_subtitle_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_subtitle_pill.anchor_left = 0.05
	_subtitle_pill.anchor_right = 0.95
	_subtitle_pill.anchor_top = 1.0
	_subtitle_pill.anchor_bottom = 1.0
	_subtitle_pill.offset_bottom = -112
	_subtitle_pill.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_subtitle_pill.add_theme_stylebox_override("panel", UiKit.style_box(Color(0.03, 0.04, 0.07, 0.86), Color(1, 1, 1, 0.16), 12, 16, 8, 1))
	_subtitle_label = UiKit.label("", 19, Color.WHITE, true)
	_subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle_pill.add_child(_subtitle_label)
	_subtitle_pill.visible = false
	add_child(_subtitle_pill)

	_ai_badge = UiKit.pill_badge("AI 픽션 · 가상 출연진", Color(0.03, 0.05, 0.08, 0.78), Color(0.90, 0.93, 0.98, 0.92), 14)
	_ai_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ai_badge.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 12)
	_ai_badge.offset_bottom = -16
	_ai_badge.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(_ai_badge)

	_countdown_pill = PanelContainer.new()
	_countdown_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_countdown_pill.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 0)
	_countdown_pill.offset_bottom = -58
	_countdown_pill.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_countdown_pill.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_countdown_pill.add_theme_stylebox_override("panel", UiKit.style_box(Color(0.04, 0.06, 0.10, 0.84), UiKit.BORDER_HI, 999, 14, 5, 1))
	_countdown_label = UiKit.label("", 15, UiKit.TEXT, false)
	_countdown_pill.add_child(_countdown_label)
	_countdown_pill.visible = false
	add_child(_countdown_pill)

	_controls_layer = Control.new()
	_controls_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_controls_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_controls_layer)

	var br := HBoxContainer.new()
	br.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 12)
	br.offset_bottom = -14
	br.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	br.grow_vertical = Control.GROW_DIRECTION_BEGIN
	br.add_theme_constant_override("separation", 6)
	_controls_layer.add_child(br)

	_live_btn = _overlay_btn("LIVE 복귀", UiKit.LIVE)
	_live_btn.visible = false
	_live_btn.pressed.connect(func(): live_return_requested.emit())
	br.add_child(_live_btn)

	_mute_btn = _overlay_btn("음소거" if Settings.muted else "소리 ON", Color(0.04, 0.06, 0.10, 0.78))
	_mute_btn.pressed.connect(_toggle_mute)
	br.add_child(_mute_btn)

	_full_btn = _overlay_btn("전체", Color(0.04, 0.06, 0.10, 0.78))
	_full_btn.pressed.connect(_toggle_fullscreen)
	br.add_child(_full_btn)

	_seek_box = HBoxContainer.new()
	_seek_box.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE, Control.PRESET_MODE_MINSIZE, 12)
	_seek_box.offset_bottom = -64
	_seek_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_seek_box.add_theme_constant_override("separation", 10)
	_seek_box.visible = false
	_controls_layer.add_child(_seek_box)

	_seek_slider = HSlider.new()
	_seek_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_seek_slider.min_value = 0.0
	_seek_slider.max_value = 100.0
	_seek_slider.step = 0.1
	_seek_slider.drag_started.connect(func(): _seeking = true)
	_seek_slider.drag_ended.connect(func(changed: bool):
		_seeking = false
		if changed:
			seek(_seek_slider.value)
	)
	_seek_box.add_child(_seek_slider)

	_seek_time = UiKit.mono_label("00:00 / 00:00", 16, Color.WHITE)
	_seek_box.add_child(_seek_time)

	_progress_bar = ColorRect.new()
	_progress_bar.color = UiKit.CYAN
	_progress_bar.anchor_left = 0.0
	_progress_bar.anchor_right = 0.0
	_progress_bar.anchor_top = 1.0
	_progress_bar.anchor_bottom = 1.0
	_progress_bar.offset_top = -3
	_progress_bar.offset_bottom = 0
	_progress_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_progress_bar)


func _make_still_layer() -> TextureRect:
	var tr := TextureRect.new()
	tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	tr.pivot_offset = Vector2(360, 202.5)
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.visible = false
	return tr


func _make_gradient(top: bool) -> TextureRect:
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(0, 0, 0, 0.72), Color(0, 0, 0, 0.0)]) if top else PackedColorArray([Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.80)])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill_from = Vector2(0, 0)
	tex.fill_to = Vector2(0, 1)
	var r := TextureRect.new()
	r.texture = tex
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.anchor_left = 0.0
	r.anchor_right = 1.0
	if top:
		r.anchor_top = 0.0
		r.anchor_bottom = 0.28
	else:
		r.anchor_top = 0.62
		r.anchor_bottom = 1.0
	return r


func _overlay_btn(text: String, bg: Color) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 42)
	b.add_theme_font_size_override("font_size", 16)
	b.add_theme_stylebox_override("normal", UiKit.style_box(bg, Color(1, 1, 1, 0.24), 999, 14, 5, 1))
	b.add_theme_stylebox_override("hover", UiKit.style_box(bg.lightened(0.15), Color.WHITE, 999, 14, 5, 1))
	b.add_theme_stylebox_override("pressed", UiKit.style_box(bg.lightened(0.25), Color.WHITE, 999, 14, 5, 1))
	b.add_theme_color_override("font_color", Color.WHITE)
	UiKit.attach_press_fx(b, 0.94)
	return b


func _toggle_mute() -> void:
	Settings.muted = not Settings.muted
	Settings.save()
	var db := -80.0 if Settings.muted else 0.0
	_video.volume_db = db
	_voice.volume_db = db
	_ambient.volume_db = -80.0 if Settings.muted else -24.0
	_mute_btn.text = "음소거" if Settings.muted else "소리 ON"
	Sfx.play("click")


func _toggle_fullscreen() -> void:
	_is_fullscreen = not _is_fullscreen
	_full_btn.text = "축소" if _is_fullscreen else "전체"
	fullscreen_toggled.emit(_is_fullscreen)
	Sfx.play("switch")


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_drag_start = event.position
		else:
			if _drag_start != Vector2.INF:
				var dx: float = event.position.x - _drag_start.x
				var dy: float = absf(event.position.y - _drag_start.y)
				if absf(dx) > 65.0 and dy < 80.0:
					swipe_channel.emit(-1 if dx > 0.0 else 1)
				elif absf(dx) < 14.0 and dy < 14.0:
					_controls_visible = not _controls_visible
					_controls_layer.visible = _controls_visible
			_drag_start = Vector2.INF


func play_clip(channel: Dictionary, camera: Dictionary, clip: Dictionary, offset: float = 0.0,
		is_archive: bool = false, trigger_static: bool = true, next_ep: Dictionary = {}) -> void:
	_clip = clip
	_next_ep = next_ep
	_is_archive = is_archive
	_length = maxf(float(clip.get("duration", 20.0)), 1.0)
	_position = clampf(offset, 0.0, _length)
	_accent = Color(str(channel.get("theme_color", "#4fd1e8")))
	_ambient_mode = str(channel.get("id", "ch01"))
	var st_hour := int(str(clip.get("start_time", "12:00")).split(":")[0]) if str(clip.get("start_time", "")).find(":") != -1 else 12
	_is_night_clip = (st_hour >= 0 and st_hour <= 4)
	var night_tint := Color(0.84, 0.91, 1.0, 1.0) if _is_night_clip else Color.WHITE
	_still.self_modulate = night_tint
	_still_prev.self_modulate = night_tint
	_progress_bar.color = UiKit.GOLD if is_archive else _accent

	_cam_label.text = "%s %s · %s" % [
		channel.get("number", "CH.01"),
		channel.get("name", ""),
		camera.get("label", "CAM-A"),
	]

	_live_btn.visible = is_archive
	_seek_box.visible = is_archive
	_seek_slider.max_value = _length
	_seek_slider.value = _position
	_subtitle_pill.visible = false

	_status_pill.add_theme_stylebox_override("panel",
		UiKit.style_box(UiKit.GOLD if is_archive else UiKit.LIVE, Color.TRANSPARENT, 999, 10, 4, 0))
	_status_label.add_theme_color_override("font_color", Color("07090d") if is_archive else Color.WHITE)

	var db := -80.0 if Settings.muted else 0.0

	if _fade_tween and _fade_tween.is_valid():
		_fade_tween.kill()
	_use_video = false
	_use_still = false
	_use_audio = false
	_cuts.clear()
	_cut_textures.clear()
	_current_cut_idx = -1
	_video.stop()
	_video.stream = null
	_video.volume_db = db
	_voice.stop()
	_voice.stream = null
	_voice.volume_db = db
	_ambient.volume_db = -80.0 if Settings.muted else -24.0
	_still.texture = null
	_still_prev.texture = null
	_still.scale = Vector2.ONE
	_still_prev.visible = false

	var video_path := ChannelManager.resolve_video_path(clip)
	if video_path != "":
		var stream := VideoStreamTheora.new()
		stream.file = video_path
		_video.stream = stream
		_video.play()
		if _position > 0.0:
			_video.stream_position = _position
		_use_video = true

	if not _use_video:
		var raw_cuts: Array = clip.get("stills", [])
		if not raw_cuts.is_empty():
			for c in raw_cuts:
				var p := str(c.get("path", ""))
				if p != "":
					var tex := RemoteContent.load_texture(p)
					if tex != null:
						_cuts.append(c)
						_cut_textures.append(tex)
		else:
			var still_path := str(clip.get("still", ""))
			if still_path != "":
				var tex := RemoteContent.load_texture(still_path)
				if tex != null:
					_cuts.append({"path": still_path, "at": 0.0})
					_cut_textures.append(tex)
		if not _cuts.is_empty():
			_use_still = true
			_apply_still_cut(_cut_index_for(_position), false)

	var audio_path := str(clip.get("audio", ""))
	if audio_path != "":
		var stream := RemoteContent.load_audio(audio_path)
		if stream != null:
			_voice.stream = stream
			_voice.play(_position)
			_use_audio = true

	_video.visible = _use_video
	_still.visible = _use_still
	_placeholder_box.visible = (not _use_video and not _use_still)
	_title_label.text = str(clip.get("title", ""))
	_desc_label.text = str(clip.get("desc", ""))

	if trigger_static:
		Crt.burst(_static_fx, 0.72, 0.28)


func _cut_index_for(pos: float) -> int:
	var idx := 0
	for i in _cuts.size():
		if pos >= float(_cuts[i].get("at", 0.0)):
			idx = i
	return idx


func _apply_still_cut(idx: int, crossfade: bool) -> void:
	if idx < 0 or idx >= _cut_textures.size() or idx == _current_cut_idx:
		return
	var next_tex: Texture2D = _cut_textures[idx]
	if crossfade and _still.texture != null:
		_still_prev.texture = _still.texture
		_still_prev.scale = _still.scale
		_still_prev.pivot_offset = _still.size * 0.5
		_still_prev.visible = true
		_still.texture = next_tex
		_still.modulate.a = 0.0
		if _fade_tween and _fade_tween.is_valid():
			_fade_tween.kill()
		_fade_tween = create_tween()
		_fade_tween.tween_property(_still, "modulate:a", 1.0, 0.45)
		_fade_tween.tween_callback(func(): _still_prev.visible = false)
	else:
		_still.texture = next_tex
		_still.modulate.a = 1.0
		_still_prev.visible = false
	_current_cut_idx = idx


func seek(t: float) -> void:
	_position = clampf(t, 0.0, _length)
	if _use_video:
		if not _video.is_playing():
			_video.play()
		_video.stream_position = _position
	if _use_still:
		_apply_still_cut(_cut_index_for(_position), false)
	if _use_audio and _voice.stream != null:
		_voice.play(_position)


func _process(delta: float) -> void:
	if _use_video:
		if not _seeking:
			_position = minf(_video.stream_position, _length)
	else:
		if not _seeking:
			_position += delta
		if _use_still:
			_apply_still_cut(_cut_index_for(_position), true)
			_still.pivot_offset = _still.size * 0.5
			var z := 1.03 + 0.075 * (0.5 - 0.5 * cos(_position / maxf(_length, 1.0) * PI * 2.0))
			_still.scale = Vector2(z, z)
			var drift_x := sin(_position * 0.42) * 5.0
			var drift_y := cos(_position * 0.31) * 3.0
			_still.position = Vector2(drift_x, drift_y)
		else:
			_noise_t += delta
			var v := 0.06 + 0.015 * sin(_noise_t * 18.0) + randf() * 0.008
			_bg.color = Color(
				lerpf(0.04, _accent.r, 0.28) + v * 0.35,
				lerpf(0.05, _accent.g, 0.28) + v * 0.35,
				lerpf(0.08, _accent.b, 0.28) + v * 0.35,
				1.0
			)
		if _position >= _length:
			_on_video_finished()

	_update_subtitle()

	_progress_bar.anchor_right = clampf(_position / _length, 0.0, 1.0)
	if _is_archive and not _seeking:
		_seek_slider.value = _position
		_seek_time.text = "%s / %s" % [UiKit.format_countdown(_position), UiKit.format_countdown(_length)]

	var dt := Time.get_datetime_dict_from_system()
	_clock_label.text = "%04d.%02d.%02d %02d:%02d:%02d" % [dt.year, dt.month, dt.day, dt.hour, dt.minute, dt.second]

	var blink := fmod(Time.get_ticks_msec() / 550.0, 2.0) < 1.0
	if _is_archive:
		_status_label.text = "▶ 다시보기"
	else:
		_status_label.text = "● LIVE" if blink else "○ LIVE"

	if not _is_archive and not _next_ep.is_empty():
		var now_sec: float = dt.hour * 3600 + dt.minute * 60 + dt.second
		var target := ChannelManager._hhmm_to_sec(str(_next_ep.get("start_time", "00:00")))
		var wait := target - now_sec
		if wait > 0.0:
			_countdown_pill.visible = true
			_countdown_label.text = "다음 사건까지 %s  ·  %s" % [UiKit.format_countdown(wait), str(_next_ep.get("title", ""))]
		else:
			_countdown_pill.visible = false
	else:
		_countdown_pill.visible = false

	_fill_ambient()
	time_tick.emit(_position)


func _update_subtitle() -> void:
	if not Settings.subtitles_on:
		_subtitle_pill.visible = false
		return
	var subs: Array = _clip.get("subtitles", [])
	if subs.is_empty():
		_subtitle_pill.visible = false
		return
	var current_text := ""
	for i in subs.size():
		var s: Dictionary = subs[i]
		var start_t := float(s.get("at", 0.0))
		var default_end := float(subs[i + 1].get("at", start_t + 9.0)) - 0.15 if i + 1 < subs.size() else start_t + 10.5
		var end_t := float(s.get("end", default_end))
		if _position >= start_t and _position <= end_t:
			var spk := str(s.get("speaker", ""))
			var txt := str(s.get("text", ""))
			current_text = ("%s: %s" % [spk, txt]) if (spk != "" and spk != "현장 자막") else txt
			break
	if current_text != "":
		_subtitle_label.text = current_text
		_subtitle_pill.visible = true
	else:
		_subtitle_pill.visible = false


func _on_video_finished() -> void:
	_voice.stop()
	clip_finished.emit()


func trigger_shutter_flash() -> void:
	if _flash_fx == null:
		return
	_flash_fx.color.a = 0.72
	var tw := create_tween()
	tw.tween_property(_flash_fx, "color:a", 0.0, 0.22)
	Crt.burst(_static_fx, 0.45, 0.16)


func _fill_ambient() -> void:
	if _ambient_pb == null or Settings.muted:
		return
	var target_db := -31.0 if (_voice.playing or _use_video) else -23.0
	_ambient.volume_db = lerpf(_ambient.volume_db, target_db, 0.08)
	var frames := _ambient_pb.get_frames_available()
	if frames <= 0:
		return
	var sr := 22050.0
	var cap := mini(frames, 512)
	for _i in cap:
		_ambient_phase += 1.0 / sr
		var wn := randf() * 2.0 - 1.0
		var s := 0.0
		match _ambient_mode:
			"ch02":
				_ambient_lp = lerpf(_ambient_lp, wn, 0.06)
				s = _ambient_lp * 0.24 + sin(_ambient_phase * TAU * 72.0) * 0.06
			"ch03":
				_ambient_lp = lerpf(_ambient_lp, wn, 0.11)
				var surf := 0.45 + 0.55 * (0.5 + 0.5 * sin(_ambient_phase * TAU * 0.14))
				s = _ambient_lp * 0.34 * surf
			"ch04":
				_ambient_lp = lerpf(_ambient_lp, wn, 0.04)
				s = sin(_ambient_phase * TAU * 60.0) * 0.08 + sin(_ambient_phase * TAU * 120.0) * 0.03 + _ambient_lp * 0.12
			"ch05":
				var beat := pow(maxf(0.0, sin(_ambient_phase * TAU * 1.95)), 6.0)
				_ambient_lp = lerpf(_ambient_lp, wn, 0.05)
				s = sin(_ambient_phase * TAU * 52.0) * (0.14 + 0.16 * beat) + _ambient_lp * 0.1
			_:
				_ambient_lp = lerpf(_ambient_lp, wn, 0.05)
				s = _ambient_lp * 0.18 + sin(_ambient_phase * TAU * 55.0) * 0.05
		_ambient_pb.push_frame(Vector2(s, s))


func _ready() -> void:
	if _ambient != null:
		_ambient.volume_db = -80.0 if Settings.muted else -24.0
		_ambient.play()
		_ambient_pb = _ambient.get_stream_playback() as AudioStreamGeneratorPlayback
