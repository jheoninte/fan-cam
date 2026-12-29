class_name IntroOverlay
extends Control
## v3 Stark Minimal CCTV Entry Screen — single moody frame that drops straight into the live monitor.

signal finished

const TEASER_STILL := "res://assets/stills/ch01/ep03_bouquet.jpg"

var _bg_tex: TextureRect
var _rec_dot: ColorRect
var _static_fx: ColorRect
var _t := 0.0
var _closing := false


func _ready() -> void:
	z_index = 140
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var base_bg := ColorRect.new()
	base_bg.color = Color.BLACK
	base_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	base_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(base_bg)

	_bg_tex = TextureRect.new()
	_bg_tex.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_bg_tex.modulate = Color(1, 1, 1, 0.34)
	_bg_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(TEASER_STILL):
		_bg_tex.texture = load(TEASER_STILL)
	add_child(_bg_tex)

	var scan := Crt.scanlines()
	scan.modulate.a = 0.28
	add_child(scan)

	var scrim := UiKit.make_scrim(0.96)
	add_child(scrim)

	_static_fx = Crt.static_noise()
	add_child(_static_fx)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_top", UiKit.safe_top() + 24)
	margin.add_theme_constant_override("margin_bottom", maxi(UiKit.safe_bottom(), 24) + 20)
	add_child(margin)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 18)
	margin.add_child(col)

	# Top telemetry line
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 9)
	col.add_child(top)

	_rec_dot = ColorRect.new()
	_rec_dot.color = Color("ff2d46")
	_rec_dot.custom_minimum_size = Vector2(9, 9)
	_rec_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(_rec_dot)

	top.add_child(UiKit.mono_label("PARALLEL TV  ·  5 FEEDS ACTIVE", 14, Color(1, 1, 1, 0.72)))

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(spacer)

	# Minimal stark hook copy
	var title := UiKit.label("아무도 보지 않는다고\n믿는 순간.", 36, Color.WHITE, true)
	col.add_child(title)

	var desc := UiKit.label(
		"각자의 일상과 비밀을 품은 인물들이\n지금 5개의 카메라 너머에 있습니다.",
		18, Color(1, 1, 1, 0.72), true
	)
	col.add_child(desc)

	var gestures := UiKit.mono_label("더블탭 확대  ·  길게 눌러 마이크 증폭  ·  좌우 스와이프 전환", 12, Color(1, 1, 1, 0.48))
	col.add_child(gestures)

	var enter_btn := Button.new()
	enter_btn.text = "모니터 접속"
	enter_btn.custom_minimum_size = Vector2(0, 58)
	enter_btn.add_theme_font_size_override("font_size", 20)
	enter_btn.add_theme_stylebox_override("normal", UiKit.style_box(Color.WHITE, Color.TRANSPARENT, 999, 24, 10, 0))
	enter_btn.add_theme_stylebox_override("hover", UiKit.style_box(Color(0.92, 0.92, 0.92, 1.0), Color.TRANSPARENT, 999, 24, 10, 0))
	enter_btn.add_theme_stylebox_override("pressed", UiKit.style_box(Color(0.82, 0.82, 0.82, 1.0), Color.TRANSPARENT, 999, 24, 10, 0))
	enter_btn.add_theme_color_override("font_color", Color.BLACK)
	enter_btn.add_theme_color_override("font_hover_color", Color.BLACK)
	enter_btn.add_theme_color_override("font_pressed_color", Color.BLACK)
	UiKit.attach_press_fx(enter_btn, 0.96)
	enter_btn.pressed.connect(_finish_intro)
	col.add_child(enter_btn)

	var note := UiKit.label("본 앱의 모든 인물과 장면은 AI로 생성된 가상의 픽션입니다.", 12, Color(1, 1, 1, 0.40), true)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(note)

	modulate.a = 0.0
	create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT).tween_property(self, "modulate:a", 1.0, 0.35)


func _process(delta: float) -> void:
	_t += delta
	if _rec_dot != null:
		_rec_dot.modulate.a = 0.28 + 0.72 * (0.5 + 0.5 * sin(Time.get_ticks_msec() / 400.0))
	if _bg_tex != null:
		_bg_tex.pivot_offset = _bg_tex.size * 0.5
		var z := 1.04 + 0.04 * sin(_t * 0.28)
		_bg_tex.scale = Vector2(z, z)


func _finish_intro() -> void:
	if _closing:
		return
	_closing = true
	Settings.mark_intro_seen()
	Crt.burst(_static_fx, 0.85, 0.26)
	var tw := create_tween()
	tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.tween_property(self, "modulate:a", 0.0, 0.28)
	tw.tween_callback(func():
		finished.emit()
		queue_free()
	)
