class_name MonitorScreen
extends Control
## v3 Minimal Full-Screen CCTV Observation Monitor.
## Pure edge-to-edge surveillance feed with tactile gestures:
## - Double-tap: zoom 1.0x <-> 2.15x at tap point
## - Drag (when zoomed): pan around the room
## - Long-press (hold): MIC +12dB eavesdrop boost
## - Swipe L/R (when not zoomed): switch camera/channel with CRT static cut

signal request_paywall(context: Dictionary)
signal request_open_drawer(mode: String)
signal request_open_cast(member: Dictionary, accent: Color)

const ZOOM_TARGET := 2.15
const LONG_PRESS_SEC := 0.24
const DOUBLE_TAP_MS := 300

var _clip: Dictionary = {}
var _channel: Dictionary = {}
var _camera: Dictionary = {}
var _next_ep: Dictionary = {}
var _length := 20.0
var _position := 0.0
var _use_video := false
var _use_still := false
var _use_audio := false
var _is_archive := false
var _is_locked := false
var _ambient_mode := "ch01"

var _cuts: Array = []
var _cut_textures: Array = []
var _current_cut_idx := -1
var _fade_tween: Tween

# Tactile camera state
var _zoom := 1.0
var _target_zoom := 1.0
var _pan := Vector2.ZERO
var _target_pan := Vector2.ZERO
var _mic_boost := false
var _mic_boost_level := 0.0

var _pointer_down := false
var _pointer_id_pos := Vector2.ZERO
var _press_start_pos := Vector2.ZERO
var _press_time := 0.0
var _last_tap_ms := 0
var _last_tap_pos := Vector2.ZERO
var _drag_moved := false

# Nodes
var _bg: ColorRect
var _viewport_clip: Control
var _cam_rig: Control
var _still_prev: TextureRect
var _still: TextureRect
var _video: VideoStreamPlayer
var _voice: AudioStreamPlayer
var _ambient: AudioStreamPlayer
var _ambient_pb: AudioStreamGeneratorPlayback
var _ambient_phase := 0.0
var _ambient_lp := 0.0

var _scanlines: ColorRect
var _vignette: TextureRect
var _top_grad: TextureRect
var _bot_grad: TextureRect
var _static_fx: ColorRect
var _reticle: Control

var _rec_dot: ColorRect
var _ch_btn: Button
var _cam_btn: Button
var _mute_btn: Button
var _menu_btn: Button
var _telemetry_lbl: Label
var _mic_badge: PanelContainer
var _mic_bar: ColorRect
var _live_return_btn: Button

var _subtitle_lbl: Label
var _progress_line: ColorRect
var _hint_lbl: Label
var _hint_timer := 5.5

var _lock_layer: Control
var _lock_title: Label
var _lock_desc: Label
var _lock_ad_btn: Button

var _toast_lbl: Label
var _toast_tween: Tween


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true

	_build_media_layers()
	_build_fx_layers()
	_build_hud()
	_build_lock_overlay()
	_build_toast()

	if _ambient != null:
		_ambient.volume_db = -80.0 if Settings.muted else -24.0
		_ambient.play()
		_ambient_pb = _ambient.get_stream_playback() as AudioStreamGeneratorPlayback

	ChannelManager.channel_changed.connect(_on_channel_changed)
	Store.entitlements_changed.connect(_refresh_current_live)
	RemoteContent.sync_finished.connect(func(ok: bool, _msg: String, added: int):
		if ok and added > 0:
			_refresh_current_live()
	)

	_load_live(ChannelManager.current_channel_id, ChannelManager.current_cam_id, false)


func _build_media_layers() -> void:
	_bg = ColorRect.new()
	_bg.color = Color.BLACK
	_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg)

	_viewport_clip = Control.new()
	_viewport_clip.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_viewport_clip.clip_contents = true
	_viewport_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_viewport_clip)

	_cam_rig = Control.new()
	_cam_rig.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_cam_rig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_viewport_clip.add_child(_cam_rig)

	_still_prev = _make_media_rect()
	_cam_rig.add_child(_still_prev)
	_still = _make_media_rect()
	_cam_rig.add_child(_still)

	_video = VideoStreamPlayer.new()
	_video.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_video.expand = true
	_video.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_video.finished.connect(_on_clip_finished)
	_cam_rig.add_child(_video)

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


func _make_media_rect() -> TextureRect:
	var tr := TextureRect.new()
	tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.visible = false
	return tr


func _build_fx_layers() -> void:
	_scanlines = Crt.scanlines()
	_scanlines.modulate.a = 0.22
	add_child(_scanlines)

	var vg := Gradient.new()
	vg.colors = PackedColorArray([Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.62)])
	vg.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	var vtex := GradientTexture2D.new()
	vtex.gradient = vg
	vtex.fill = GradientTexture2D.FILL_RADIAL
	vtex.fill_from = Vector2(0.5, 0.5)
	vtex.fill_to = Vector2(1.0, 0.5)
	_vignette = TextureRect.new()
	_vignette.texture = vtex
	_vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_vignette)

	_top_grad = _edge_grad(true, 0.72)
	add_child(_top_grad)
	_bot_grad = _edge_grad(false, 0.80)
	add_child(_bot_grad)

	# Subtle optical viewfinder corner ticks
	_reticle = Control.new()
	_reticle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_reticle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reticle.modulate.a = 0.0
	add_child(_reticle)
	_build_reticle_ticks(_reticle)

	_static_fx = Crt.static_noise()
	add_child(_static_fx)


func _build_reticle_ticks(parent: Control) -> void:
	var c := Color(1, 1, 1, 0.55)
	var thick := 2
	var tick_len := 22
	var pad_x := 46
	var pad_y := 180
	for sx in [0, 1]:
		for sy in [0, 1]:
			var h := ColorRect.new()
			h.color = c
			h.mouse_filter = Control.MOUSE_FILTER_IGNORE
			h.anchor_left = float(sx)
			h.anchor_right = float(sx)
			h.anchor_top = float(sy)
			h.anchor_bottom = float(sy)
			h.offset_left = pad_x if sx == 0 else -(pad_x + tick_len)
			h.offset_right = (pad_x + tick_len) if sx == 0 else -pad_x
			h.offset_top = pad_y if sy == 0 else -(pad_y + thick)
			h.offset_bottom = (pad_y + thick) if sy == 0 else -pad_y
			parent.add_child(h)

			var v := ColorRect.new()
			v.color = c
			v.mouse_filter = Control.MOUSE_FILTER_IGNORE
			v.anchor_left = float(sx)
			v.anchor_right = float(sx)
			v.anchor_top = float(sy)
			v.anchor_bottom = float(sy)
			v.offset_left = pad_x if sx == 0 else -(pad_x + thick)
			v.offset_right = (pad_x + thick) if sx == 0 else -pad_x
			v.offset_top = pad_y if sy == 0 else -(pad_y + tick_len)
			v.offset_bottom = (pad_y + tick_len) if sy == 0 else -pad_y
			parent.add_child(v)


func _edge_grad(top: bool, alpha: float) -> TextureRect:
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(0, 0, 0, alpha), Color(0, 0, 0, 0.0)]) if top else PackedColorArray([Color(0, 0, 0, 0.0), Color(0, 0, 0, alpha)])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill_from = Vector2(0, 0)
	tex.fill_to = Vector2(0, 1)
	var r := TextureRect.new()
	r.texture = tex
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.anchor_left = 0.0
	r.anchor_right = 1.0
	r.anchor_top = 0.0 if top else 0.72
	r.anchor_bottom = 0.22 if top else 1.0
	return r


func _build_hud() -> void:
	var top_pad := UiKit.safe_top() + 6
	var top_wrap := VBoxContainer.new()
	top_wrap.anchor_left = 0.0
	top_wrap.anchor_right = 1.0
	top_wrap.anchor_top = 0.0
	top_wrap.anchor_bottom = 0.0
	top_wrap.offset_left = 18
	top_wrap.offset_right = -18
	top_wrap.offset_top = top_pad
	top_wrap.add_theme_constant_override("separation", 4)
	top_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top_wrap)

	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 8)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_wrap.add_child(bar)

	# Left: REC dot + Channel Dropdown trigger
	var ch_row := HBoxContainer.new()
	ch_row.add_theme_constant_override("separation", 8)
	ch_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ch_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(ch_row)

	_rec_dot = ColorRect.new()
	_rec_dot.color = Color("ff2d46")
	_rec_dot.custom_minimum_size = Vector2(9, 9)
	_rec_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_rec_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ch_row.add_child(_rec_dot)

	_ch_btn = _ghost_btn("CH.01 ▾", 42, 18, true)
	_ch_btn.pressed.connect(func():
		Sfx.play("click")
		Haptics.play("tap")
		request_open_drawer.emit("channels")
	)
	ch_row.add_child(_ch_btn)

	# Right: Minimal circular icon controls
	_cam_btn = _icon_btn("C-A", 58, 13)
	_cam_btn.pressed.connect(_cycle_camera)
	bar.add_child(_cam_btn)

	_mute_btn = _icon_btn("✕" if Settings.muted else "♪", 44, 18)
	_mute_btn.pressed.connect(_toggle_mute)
	bar.add_child(_mute_btn)

	_menu_btn = _icon_btn("≡", 44, 22)
	_menu_btn.pressed.connect(func():
		Sfx.play("click")
		Haptics.play("tap")
		request_open_drawer.emit("menu")
	)
	bar.add_child(_menu_btn)

	# Secondary thin telemetry line
	_telemetry_lbl = UiKit.mono_label("", 13, Color(1, 1, 1, 0.72))
	_telemetry_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_telemetry_lbl.add_theme_constant_override("outline_size", 3)
	_telemetry_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_wrap.add_child(_telemetry_lbl)

	# Mic Boost indicator (shown only when long-pressing)
	_mic_badge = PanelContainer.new()
	_mic_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mic_badge.anchor_left = 0.5
	_mic_badge.anchor_right = 0.5
	_mic_badge.anchor_top = 0.0
	_mic_badge.anchor_bottom = 0.0
	_mic_badge.offset_top = top_pad + 88
	_mic_badge.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_mic_badge.add_theme_stylebox_override("panel", UiKit.style_box(Color(0, 0, 0, 0.62), Color(1, 1, 1, 0.35), 999, 14, 6, 1))
	_mic_badge.visible = false
	var mb_row := HBoxContainer.new()
	mb_row.add_theme_constant_override("separation", 8)
	_mic_badge.add_child(mb_row)
	mb_row.add_child(UiKit.mono_label("MIC +12dB", 13, Color("ffcf6e")))
	_mic_bar = ColorRect.new()
	_mic_bar.color = Color("ffcf6e")
	_mic_bar.custom_minimum_size = Vector2(36, 4)
	_mic_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mb_row.add_child(_mic_bar)
	add_child(_mic_badge)

	# Bottom edge controls & whisper-clean subtitle (NO opaque card!)
	var bot_pad := maxi(UiKit.safe_bottom(), 14)

	_live_return_btn = _ghost_btn("● LIVE 복귀", 38, 14, true)
	_live_return_btn.anchor_left = 1.0
	_live_return_btn.anchor_right = 1.0
	_live_return_btn.anchor_top = 1.0
	_live_return_btn.anchor_bottom = 1.0
	_live_return_btn.offset_right = -18
	_live_return_btn.offset_bottom = -(bot_pad + 18)
	_live_return_btn.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_live_return_btn.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_live_return_btn.add_theme_stylebox_override("normal", UiKit.style_box(Color(0.95, 0.16, 0.26, 0.86), Color.TRANSPARENT, 999, 14, 6, 0))
	_live_return_btn.visible = false
	_live_return_btn.pressed.connect(func():
		Sfx.play("switch")
		_load_live(ChannelManager.current_channel_id, ChannelManager.current_cam_id, true)
	)
	add_child(_live_return_btn)

	_subtitle_lbl = UiKit.label("", 20, Color(1, 1, 1, 0.94), true)
	_subtitle_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.92))
	_subtitle_lbl.add_theme_constant_override("outline_size", 5)
	_subtitle_lbl.anchor_left = 0.08
	_subtitle_lbl.anchor_right = 0.92
	_subtitle_lbl.anchor_top = 1.0
	_subtitle_lbl.anchor_bottom = 1.0
	_subtitle_lbl.offset_bottom = -(bot_pad + 64)
	_subtitle_lbl.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_subtitle_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_subtitle_lbl.visible = false
	add_child(_subtitle_lbl)

	_hint_lbl = UiKit.mono_label("더블탭 확대  ·  길게 눌러 마이크 증폭  ·  좌우 스와이프 전환", 12, Color(1, 1, 1, 0.62))
	_hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_lbl.anchor_left = 0.05
	_hint_lbl.anchor_right = 0.95
	_hint_lbl.anchor_top = 1.0
	_hint_lbl.anchor_bottom = 1.0
	_hint_lbl.offset_bottom = -(bot_pad + 18)
	_hint_lbl.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_hint_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hint_lbl)

	_progress_line = ColorRect.new()
	_progress_line.color = Color(1, 1, 1, 0.45)
	_progress_line.anchor_left = 0.0
	_progress_line.anchor_right = 0.0
	_progress_line.anchor_top = 1.0
	_progress_line.anchor_bottom = 1.0
	_progress_line.offset_top = -3
	_progress_line.offset_bottom = 0
	_progress_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_progress_line)


func _ghost_btn(text: String, min_h: int, font_size: int, is_mono: bool = false) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, min_h)
	b.add_theme_font_size_override("font_size", font_size)
	if is_mono and UiKit.mono_font():
		b.add_theme_font_override("font", UiKit.mono_font())
	b.add_theme_stylebox_override("normal", UiKit.style_box(Color(0, 0, 0, 0.36), Color(1, 1, 1, 0.16), 999, 14, 4, 1))
	b.add_theme_stylebox_override("hover", UiKit.style_box(Color(1, 1, 1, 0.16), Color(1, 1, 1, 0.40), 999, 14, 4, 1))
	b.add_theme_stylebox_override("pressed", UiKit.style_box(Color(1, 1, 1, 0.24), Color.WHITE, 999, 14, 4, 1))
	b.add_theme_color_override("font_color", Color.WHITE)
	UiKit.attach_press_fx(b, 0.94)
	return b


func _icon_btn(text: String, width: int, font_size: int) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(width, 42)
	b.add_theme_font_size_override("font_size", font_size)
	if width >= 54 and UiKit.mono_font():
		b.add_theme_font_override("font", UiKit.mono_font())
	b.add_theme_stylebox_override("normal", UiKit.style_box(Color(0, 0, 0, 0.42), Color(1, 1, 1, 0.20), 999, 8, 4, 1))
	b.add_theme_stylebox_override("hover", UiKit.style_box(Color(1, 1, 1, 0.18), Color.WHITE, 999, 8, 4, 1))
	b.add_theme_stylebox_override("pressed", UiKit.style_box(Color(1, 1, 1, 0.28), Color.WHITE, 999, 8, 4, 1))
	b.add_theme_color_override("font_color", Color.WHITE)
	UiKit.attach_press_fx(b, 0.92)
	return b


func _build_lock_overlay() -> void:
	_lock_layer = ColorRect.new()
	(_lock_layer as ColorRect).color = Color(0, 0, 0, 0.72)
	_lock_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_lock_layer.visible = false
	add_child(_lock_layer)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_lock_layer.add_child(center)

	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(460, 0)
	box.add_theme_constant_override("separation", 14)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_child(box)

	var tag := UiKit.mono_label("SIGNAL LOCKED", 14, Color("ff2d46"))
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(tag)

	_lock_title = UiKit.mono_label("", 28, Color.WHITE)
	_lock_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_lock_title)

	_lock_desc = UiKit.label("", 17, Color(1, 1, 1, 0.72), true)
	_lock_desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_lock_desc)

	var open_btn := Button.new()
	open_btn.text = "채널 열기"
	open_btn.custom_minimum_size = Vector2(0, 54)
	open_btn.add_theme_font_size_override("font_size", 19)
	open_btn.add_theme_stylebox_override("normal", UiKit.style_box(Color.WHITE, Color.TRANSPARENT, 999, 24, 10, 0))
	open_btn.add_theme_color_override("font_color", Color.BLACK)
	UiKit.attach_press_fx(open_btn, 0.96)
	open_btn.pressed.connect(func():
		request_paywall.emit({
			"title": "%s %s" % [_channel.get("number", ""), _channel.get("name", "")],
			"desc": str(_channel.get("tagline", "")),
			"product_id": str(_channel.get("product_id", "sub_all")),
			"channel_id": str(_channel.get("id", "")),
		})
	)
	box.add_child(open_btn)

	_lock_ad_btn = _ghost_btn("광고 보고 15분 무료 시청", 46, 15, false)
	_lock_ad_btn.pressed.connect(func():
		request_paywall.emit({
			"title": "%s %s" % [_channel.get("number", ""), _channel.get("name", "")],
			"desc": "광고 시청 후 이 채널을 잠시 무료로 열 수 있습니다.",
			"product_id": str(_channel.get("product_id", "sub_all")),
			"channel_id": str(_channel.get("id", "")),
		})
	)
	box.add_child(_lock_ad_btn)


func _build_toast() -> void:
	_toast_lbl = UiKit.mono_label("", 14, Color.WHITE)
	_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_lbl.anchor_left = 0.08
	_toast_lbl.anchor_right = 0.92
	_toast_lbl.anchor_top = 0.0
	_toast_lbl.anchor_bottom = 0.0
	_toast_lbl.offset_top = UiKit.safe_top() + 128
	_toast_lbl.modulate.a = 0.0
	_toast_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_toast_lbl)


func show_toast(msg: String, color: Color = Color.WHITE) -> void:
	_toast_lbl.text = msg
	_toast_lbl.add_theme_color_override("font_color", color)
	if _toast_tween and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast_lbl.modulate.a = 0.0
	_toast_tween = create_tween()
	_toast_tween.tween_property(_toast_lbl, "modulate:a", 1.0, 0.16)
	_toast_tween.tween_interval(2.4)
	_toast_tween.tween_property(_toast_lbl, "modulate:a", 0.0, 0.28)


# ---- Playback & Channel Switching ----

func _on_channel_changed(cid: String, cam_id: String) -> void:
	_load_live(cid, cam_id, true)


func _refresh_current_live() -> void:
	if not _is_archive:
		_load_live(ChannelManager.current_channel_id, ChannelManager.current_cam_id, false)


func _load_live(channel_id: String, cam_id: String, trigger_static: bool) -> void:
	_channel = ChannelManager.get_channel(channel_id)
	if _channel.is_empty():
		return
	var cams: Array = _channel.get("cameras", [])
	_camera = cams[0] if cams.size() > 0 else {}
	for c in cams:
		if str(c.get("id", "")) == cam_id:
			_camera = c
			break

	_is_locked = not Store.has_channel_access(_channel)
	_is_archive = false
	_live_return_btn.visible = false
	_reset_zoom(false)

	_ch_btn.text = "%s %s ▾" % [_channel.get("number", "CH.01"), _channel.get("name", "")]
	_cam_btn.text = str(_camera.get("id", "cam_a")).to_upper().replace("CAM_", "C-")

	var state := ChannelManager.resolve_live_state(channel_id, str(_camera.get("id", "cam_a")))
	var clip: Dictionary = state.get("clip", {})
	var offset: float = float(state.get("offset", 0.0))
	_next_ep = state.get("next_episode", {})

	if _is_locked:
		_lock_layer.visible = true
		_lock_title.text = "%s  %s" % [_channel.get("number", ""), _channel.get("name", "")]
		_lock_desc.text = str(_channel.get("tagline", ""))
		_lock_ad_btn.visible = Ads.available()
		_play_clip(clip, 0.0, true, trigger_static)
		_voice.stop()
		_subtitle_lbl.visible = false
	else:
		_lock_layer.visible = false
		_play_clip(clip, offset, false, trigger_static)


func play_episode(channel_id: String, ep: Dictionary) -> void:
	_channel = ChannelManager.get_channel(channel_id)
	if _channel.is_empty():
		return
	if not Store.has_channel_access(_channel) and not Store.has_archive_access():
		request_paywall.emit({
			"title": "%s %s" % [_channel.get("number", ""), _channel.get("name", "")],
			"desc": str(ep.get("title", "")),
			"product_id": "archive_s1",
			"channel_id": channel_id,
		})
		return

	var target_cam := str(ep.get("cam_id", "cam_a"))
	var cams: Array = _channel.get("cameras", [])
	_camera = cams[0] if cams.size() > 0 else {}
	for c in cams:
		if str(c.get("id", "")) == target_cam:
			_camera = c
			break

	ChannelManager.current_channel_id = channel_id
	ChannelManager.current_cam_id = str(_camera.get("id", "cam_a"))

	_is_locked = false
	_lock_layer.visible = false
	_is_archive = true
	_live_return_btn.visible = true
	_reset_zoom(false)
	_ch_btn.text = "%s %s ▾" % [_channel.get("number", "CH.01"), _channel.get("name", "")]
	_cam_btn.text = str(_camera.get("id", "cam_a")).to_upper().replace("CAM_", "C-")
	_play_clip(ep, 0.0, false, true)
	show_toast("REC PLAYBACK · %s" % str(ep.get("title", "")), Color("ffcf6e"))


func _play_clip(clip: Dictionary, offset: float, muted_preview: bool, trigger_static: bool) -> void:
	_clip = clip
	_length = maxf(float(clip.get("duration", 20.0)), 1.0)
	_position = clampf(offset, 0.0, _length)
	_ambient_mode = str(_channel.get("id", "ch01"))
	var st_hour := int(str(clip.get("start_time", "12:00")).split(":")[0]) if str(clip.get("start_time", "")).find(":") != -1 else 12
	var is_night := (st_hour >= 0 and st_hour <= 4)
	var tint := Color(0.84, 0.90, 1.0, 1.0) if is_night else Color.WHITE
	if muted_preview:
		tint = Color(0.32, 0.34, 0.38, 1.0)
	_still.self_modulate = tint
	_still_prev.self_modulate = tint
	_progress_line.color = Color("ffcf6e") if _is_archive else Color(1, 0.24, 0.34, 0.72)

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
	_voice.stop()
	_voice.stream = null
	_still.texture = null
	_still_prev.texture = null
	_still_prev.visible = false

	var db := -80.0 if (Settings.muted or muted_preview) else 0.0
	_video.volume_db = db
	_voice.volume_db = db
	_ambient.volume_db = -80.0 if (Settings.muted or muted_preview) else -24.0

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

	if not muted_preview:
		var audio_path := str(clip.get("audio", ""))
		if audio_path != "":
			var stream := RemoteContent.load_audio(audio_path)
			if stream != null:
				_voice.stream = stream
				_voice.play(_position)
				_use_audio = true

	_video.visible = _use_video
	_still.visible = _use_still

	if trigger_static:
		Crt.burst(_static_fx, 0.78, 0.28)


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


func _on_clip_finished() -> void:
	_voice.stop()
	_load_live(ChannelManager.current_channel_id, ChannelManager.current_cam_id, _is_archive)


func _cycle_camera() -> void:
	var cams: Array = _channel.get("cameras", [])
	if cams.size() <= 1:
		_swipe_channel(1)
		return
	var cur_id := str(_camera.get("id", ""))
	var idx := 0
	for i in cams.size():
		if str(cams[i].get("id", "")) == cur_id:
			idx = i
			break
	var next_cam := str(cams[(idx + 1) % cams.size()].get("id", "cam_a"))
	ChannelManager.select_camera(next_cam)


func _swipe_channel(dir: int) -> void:
	var cams: Array = _channel.get("cameras", [])
	var cur_cam_idx := 0
	for i in cams.size():
		if str(cams[i].get("id", "")) == str(_camera.get("id", "")):
			cur_cam_idx = i
			break
	var next_cam_idx := cur_cam_idx + dir
	if next_cam_idx >= 0 and next_cam_idx < cams.size():
		ChannelManager.select_camera(str(cams[next_cam_idx].get("id", "cam_a")))
		return

	var chs := ChannelManager.channels
	if chs.is_empty():
		return
	var ch_idx := 0
	for i in chs.size():
		if str(chs[i].get("id", "")) == str(_channel.get("id", "")):
			ch_idx = i
			break
	var next_ch_idx := (ch_idx + dir + chs.size()) % chs.size()
	var next_ch: Dictionary = chs[next_ch_idx]
	var next_cams: Array = next_ch.get("cameras", [])
	var nc_id := str(next_cams[0].get("id", "cam_a")) if next_cams.size() > 0 else "cam_a"
	ChannelManager.select_channel(str(next_ch.get("id", "")), nc_id)


func _toggle_mute() -> void:
	Settings.muted = not Settings.muted
	Settings.save()
	var db := -80.0 if (Settings.muted or _is_locked) else 0.0
	_video.volume_db = db
	_voice.volume_db = db
	_ambient.volume_db = -80.0 if (Settings.muted or _is_locked) else -24.0
	_mute_btn.text = "✕" if Settings.muted else "♪"
	Sfx.play("click")
	Haptics.play("tap")


# ---- Tactile Gestures: Double-Tap Zoom, Drag Pan, Long-Press Mic Boost, Swipe ----

func _gui_input(event: InputEvent) -> void:
	if _is_locked:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_pointer_down = true
			_press_start_pos = event.position
			_pointer_id_pos = event.position
			_press_time = 0.0
			_drag_moved = false
		else:
			var was_mic := _mic_boost
			_mic_boost = false
			_pointer_down = false
			if not was_mic:
				var delta: Vector2 = event.position - _press_start_pos
				if _target_zoom <= 1.05 and absf(delta.x) > 72.0 and absf(delta.y) < 110.0:
					_swipe_channel(-1 if delta.x > 0.0 else 1)
				elif not _drag_moved and delta.length() < 16.0:
					var now := Time.get_ticks_msec()
					if (now - _last_tap_ms) <= DOUBLE_TAP_MS and (event.position - _last_tap_pos).length() < 48.0:
						_toggle_zoom_at(event.position)
						_last_tap_ms = 0
					else:
						_last_tap_ms = now
						_last_tap_pos = event.position
	elif event is InputEventMouseMotion and _pointer_down:
		var move: Vector2 = event.position - _pointer_id_pos
		_pointer_id_pos = event.position
		if (event.position - _press_start_pos).length() > 14.0:
			_drag_moved = true
		if _target_zoom > 1.05:
			_target_pan += move
			_clamp_target_pan()


func _toggle_zoom_at(tap_pos: Vector2) -> void:
	if _target_zoom > 1.05:
		_reset_zoom(true)
	else:
		_target_zoom = ZOOM_TARGET
		var center := size * 0.5
		_target_pan = -(tap_pos - center) * (_target_zoom - 1.0)
		_clamp_target_pan()
		Sfx.play("shutter")
		Haptics.play("tap")
		Crt.burst(_static_fx, 0.22, 0.10)


func _reset_zoom(fx: bool) -> void:
	_target_zoom = 1.0
	_target_pan = Vector2.ZERO
	if fx:
		Sfx.play("click")
		Haptics.play("tap")


func _clamp_target_pan() -> void:
	var max_pan := size * (_target_zoom - 1.0) * 0.5
	_target_pan.x = clampf(_target_pan.x, -max_pan.x, max_pan.x)
	_target_pan.y = clampf(_target_pan.y, -max_pan.y, max_pan.y)


# ---- Frame Update ----

func _process(delta: float) -> void:
	# Long-press mic boost detection
	if _pointer_down and not _drag_moved and not _is_locked:
		_press_time += delta
		if _press_time >= LONG_PRESS_SEC and not _mic_boost:
			_mic_boost = true
			Haptics.play("tap")
	var target_mic := 1.0 if _mic_boost else 0.0
	_mic_boost_level = lerpf(_mic_boost_level, target_mic, minf(delta * 10.0, 1.0))
	_mic_badge.visible = (_mic_boost_level > 0.08)
	_mic_badge.modulate.a = _mic_boost_level
	if _mic_badge.visible:
		var pulse := 14.0 + 26.0 * (0.5 + 0.5 * sin(Time.get_ticks_msec() / 90.0))
		_mic_bar.custom_minimum_size.x = pulse

	# Smooth optical zoom & pan
	_zoom = lerpf(_zoom, _target_zoom, minf(delta * 9.0, 1.0))
	_pan = _pan.lerp(_target_pan, minf(delta * 9.0, 1.0))
	var breath := 0.03 + 0.045 * (0.5 - 0.5 * cos(_position / maxf(_length, 1.0) * PI * 2.0))
	var final_zoom := _zoom * (1.0 + breath)
	var drift := Vector2(sin(_position * 0.35) * 4.0, cos(_position * 0.27) * 2.5) if not _is_locked else Vector2.ZERO
	_cam_rig.pivot_offset = size * 0.5
	_cam_rig.scale = Vector2(final_zoom, final_zoom)
	_cam_rig.position = _pan + drift

	# Reticle fades in when zooming or mic-boosting
	var ret_target := clampf(maxf((_zoom - 1.0) / 0.8, _mic_boost_level * 0.9), 0.0, 0.85)
	_reticle.modulate.a = lerpf(_reticle.modulate.a, ret_target, minf(delta * 8.0, 1.0))

	# Playback clock
	if not _is_locked:
		if _use_video:
			_position = minf(_video.stream_position, _length)
		else:
			_position += delta
			if _use_still:
				_apply_still_cut(_cut_index_for(_position), true)
			if _position >= _length:
				_on_clip_finished()

	# Dynamic audio levels with mic boost
	if not Settings.muted and not _is_locked:
		var voice_target_db := 4.5 if _mic_boost else 0.0
		_voice.volume_db = lerpf(_voice.volume_db, voice_target_db, minf(delta * 8.0, 1.0))
		_video.volume_db = lerpf(_video.volume_db, voice_target_db, minf(delta * 8.0, 1.0))
		var amb_target_db := -18.0 if (_mic_boost and not _voice.playing) else (-31.0 if _voice.playing else -23.0)
		_ambient.volume_db = lerpf(_ambient.volume_db, amb_target_db, minf(delta * 8.0, 1.0))

	# Subtle live REC dot pulse
	_rec_dot.modulate.a = 0.25 + 0.75 * (0.5 + 0.5 * sin(Time.get_ticks_msec() / 420.0))

	# Telemetry readout
	var dt := Time.get_datetime_dict_from_system()
	var mode_tag := "PLAYBACK" if _is_archive else ("LOCKED" if _is_locked else "LIVE")
	_telemetry_lbl.text = "%04d.%02d.%02d %02d:%02d:%02d  ·  %s  ·  %.1f×  ·  %s" % [
		dt.year, dt.month, dt.day, dt.hour, dt.minute, dt.second,
		str(_camera.get("label", "CAM-A")),
		_zoom,
		mode_tag
	]

	_progress_line.anchor_right = clampf(_position / _length, 0.0, 1.0)
	_update_subtitle()

	# Auto-fade gesture hint after initial view
	if _hint_timer > 0.0:
		_hint_timer -= delta
		if _hint_timer <= 1.2:
			_hint_lbl.modulate.a = clampf(_hint_timer / 1.2, 0.0, 1.0)
	else:
		_hint_lbl.visible = false

	_fill_ambient()


func _update_subtitle() -> void:
	if not Settings.subtitles_on or _is_locked:
		_subtitle_lbl.visible = false
		return
	var subs: Array = _clip.get("subtitles", [])
	if subs.is_empty():
		_subtitle_lbl.visible = false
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
			current_text = ("%s  —  %s" % [spk, txt]) if (spk != "" and spk != "현장 자막") else txt
			break
	if current_text != "":
		_subtitle_lbl.text = current_text
		_subtitle_lbl.visible = true
	else:
		_subtitle_lbl.visible = false


func _fill_ambient() -> void:
	if _ambient_pb == null or Settings.muted or _is_locked:
		return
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
