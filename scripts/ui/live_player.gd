class_name LivePlayer
extends Control
## 16:9 Pseudo-Live CCTV & AI Fiction Broadcast Player.
## Plays local res:// or cached user:// .ogv clips via VideoStreamTheora,
## or renders an atmospheric procedural placeholder when video assets aren't ready yet.

signal clip_finished
signal time_tick(position: float)

var _clip: Dictionary = {}
var _length := 20.0
var _position := 0.0
var _use_video := false
var _is_archive := false
var _noise_t := 0.0
var _accent := UiKit.CYAN

var _bg: ColorRect
var _video: VideoStreamPlayer
var _scanlines: ColorRect
var _static_fx: ColorRect
var _cam_label: Label
var _clock_label: Label
var _status_label: Label
var _ai_badge: Label
var _title_label: Label
var _desc_label: Label
var _progress_bar: ColorRect


func _init() -> void:
	clip_contents = true
	custom_minimum_size = Vector2(720, 405)  # 16:9

	_bg = ColorRect.new()
	_bg.color = Color("0c1317")
	_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_bg)

	_video = VideoStreamPlayer.new()
	_video.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_video.expand = true
	_video.finished.connect(_on_video_finished)
	add_child(_video)

	# Placeholder center narrative panel (hidden when real .ogv plays)
	var center := VBoxContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.offset_left = 36
	center.offset_right = -36
	center.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_theme_constant_override("separation", 10)
	add_child(center)

	_title_label = UiKit.label("", 26, UiKit.TEXT, true)
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	center.add_child(_title_label)

	_desc_label = UiKit.label("", 20, UiKit.TEXT_DIM, true)
	_desc_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	center.add_child(_desc_label)

	_scanlines = Crt.scanlines()
	add_child(_scanlines)

	_static_fx = Crt.static_noise()
	add_child(_static_fx)

	# HUD Overlays (never burned into AI video)
	_cam_label = _hud_label(Control.PRESET_TOP_LEFT, 14)
	_clock_label = _hud_label(Control.PRESET_TOP_RIGHT, 14)
	_clock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	_ai_badge = _hud_label(Control.PRESET_BOTTOM_LEFT, 14)
	_ai_badge.text = "AI FICTION · VIRTUAL CAST"
	_ai_badge.add_theme_font_size_override("font_size", 16)
	_ai_badge.add_theme_color_override("font_color", Color(0.85, 0.92, 0.95, 0.78))

	_status_label = _hud_label(Control.PRESET_BOTTOM_RIGHT, 14)
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	_progress_bar = ColorRect.new()
	_progress_bar.color = UiKit.CYAN
	_progress_bar.anchor_left = 0.0
	_progress_bar.anchor_right = 0.0
	_progress_bar.anchor_top = 1.0
	_progress_bar.anchor_bottom = 1.0
	_progress_bar.offset_top = -4
	_progress_bar.offset_bottom = 0
	add_child(_progress_bar)


func _hud_label(preset: int, margin: int) -> Label:
	var l := UiKit.mono_label("", 18, Color(0.94, 0.98, 0.98, 0.95))
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 5)
	l.set_anchors_and_offsets_preset(preset, Control.PRESET_MODE_MINSIZE, margin)
	if preset in [Control.PRESET_TOP_RIGHT, Control.PRESET_BOTTOM_RIGHT]:
		l.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	if preset in [Control.PRESET_BOTTOM_LEFT, Control.PRESET_BOTTOM_RIGHT]:
		l.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(l)
	return l


func play_clip(channel: Dictionary, camera: Dictionary, clip: Dictionary, offset: float = 0.0, is_archive: bool = false, trigger_static: bool = true) -> void:
	_clip = clip
	_is_archive = is_archive
	_length = maxf(float(clip.get("duration", 20.0)), 1.0)
	_position = clampf(offset, 0.0, _length)
	_accent = Color(str(channel.get("theme_color", "#5fd8e6")))
	_progress_bar.color = _accent

	_cam_label.text = "%s %s · %s %s" % [
		channel.get("number", "CH.01"),
		channel.get("name", ""),
		camera.get("label", "CAM-A"),
		camera.get("name", ""),
	]

	_use_video = false
	_video.stop()
	_video.stream = null
	var video_path := ChannelManager.resolve_video_path(clip)
	if video_path != "":
		var stream := VideoStreamTheora.new()
		stream.file = video_path
		_video.stream = stream
		_video.play()
		if _position > 0.0:
			_video.stream_position = _position
		_use_video = true

	_video.visible = _use_video
	_title_label.visible = not _use_video
	_desc_label.visible = not _use_video
	_title_label.text = "[%s] %s" % ["ARCHIVE" if is_archive else "ON AIR", str(clip.get("title", ""))]
	_desc_label.text = str(clip.get("desc", ""))

	if trigger_static:
		Crt.burst(_static_fx, 0.85, 0.35)


func _process(delta: float) -> void:
	if _use_video:
		_position = minf(_video.stream_position, _length)
	else:
		_position += delta
		_noise_t += delta
		var v := 0.055 + 0.012 * sin(_noise_t * 24.0) + randf() * 0.008
		_bg.color = Color(_accent.r * v * 2.2, _accent.g * v * 2.2, _accent.b * v * 2.2, 1.0)
		if _position >= _length:
			_on_video_finished()

	var ratio := clampf(_position / _length, 0.0, 1.0)
	_progress_bar.anchor_right = ratio

	var dt := Time.get_datetime_dict_from_system()
	_clock_label.text = "%04d/%02d/%02d %02d:%02d:%02d" % [dt.year, dt.month, dt.day, dt.hour, dt.minute, dt.second]

	var blink := fmod(Time.get_ticks_msec() / 500.0, 2.0) < 1.0
	if _is_archive:
		_status_label.text = "▶ ARCHIVE %02d:%02d" % [int(_position) / 60, int(_position) % 60]
		_status_label.add_theme_color_override("font_color", UiKit.GOLD)
	else:
		_status_label.text = "● LIVE" if blink else "  LIVE"
		_status_label.add_theme_color_override("font_color", UiKit.ALERT)

	time_tick.emit(_position)


func _on_video_finished() -> void:
	clip_finished.emit()
