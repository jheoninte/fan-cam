class_name UiKit
extends RefCounted
## Native dark streaming/broadcast UI design system for PARALLEL TV.

const BG := Color("06080c")
const SURFACE := Color("0d1118")
const CARD := Color("131822")
const CARD_HI := Color("1b2332")
const BORDER := Color("202a3b")
const BORDER_HI := Color("33435e")
const TEXT := Color("f4f7fb")
const TEXT_DIM := Color("8d98ac")
const TEXT_MUTE := Color("596478")

const CYAN := Color("4fd1e8")
const LIVE := Color("ff3b5c")
const GOLD := Color("f2c14e")
const SUCCESS := Color("57d68d")

const KO_FONT := "res://assets/fonts/NotoSansKR-Subset.ttf"
const JP_FONT := "res://assets/fonts/NotoSansJP-Subset.ttf"
const MONO_PATH := "res://assets/fonts/JetBrainsMono-Medium.ttf"

static var _ui_font: Font
static var _mono_font: Font


static func ui_font() -> Font:
	if _ui_font == null:
		if ResourceLoader.exists(KO_FONT):
			_ui_font = load(KO_FONT)
		elif ResourceLoader.exists(JP_FONT):
			_ui_font = load(JP_FONT)
	return _ui_font


static func mono_font() -> Font:
	if _mono_font == null and ResourceLoader.exists(MONO_PATH):
		var f: FontFile = load(MONO_PATH).duplicate()
		if ui_font():
			f.fallbacks = [ui_font()]
		_mono_font = f
	return _mono_font


static func make_theme() -> Theme:
	var th := Theme.new()
	th.default_font_size = 22
	if ui_font():
		th.default_font = ui_font()
	th.set_color("font_color", "Label", TEXT)
	th.set_color("font_color", "Button", TEXT)
	th.set_color("font_hover_color", "Button", Color.WHITE)
	th.set_color("font_pressed_color", "Button", Color.WHITE)
	th.set_color("font_disabled_color", "Button", TEXT_MUTE)
	th.set_stylebox("normal", "Button", style_box(CARD_HI, BORDER, 14, 14, 10, 1))
	th.set_stylebox("hover", "Button", style_box(CARD_HI.lightened(0.08), BORDER_HI, 14, 14, 10, 1))
	th.set_stylebox("pressed", "Button", style_box(Color("192938"), CYAN, 14, 14, 10, 1))
	th.set_stylebox("disabled", "Button", style_box(Color(CARD, 0.55), Color(BORDER, 0.4), 14, 14, 10, 1))
	th.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	th.set_stylebox("panel", "PanelContainer", elevated_box(CARD, BORDER, 18, 16, 14, 1, 10))
	return th


static func style_box(bg: Color, border: Color = Color.TRANSPARENT, radius: int = 12, pad_x: int = 14, pad_y: int = 10, bw: int = 1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw if border.a > 0.0 else 0)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	sb.anti_aliasing = true
	return sb


static func elevated_box(bg: Color, border: Color = BORDER, radius: int = 18, pad_x: int = 16, pad_y: int = 14, bw: int = 1, shadow_sz: int = 12) -> StyleBoxFlat:
	var sb := style_box(bg, border, radius, pad_x, pad_y, bw)
	sb.shadow_color = Color(0, 0, 0, 0.38)
	sb.shadow_size = shadow_sz
	sb.shadow_offset = Vector2(0, 4)
	return sb


static func sheet_box(bg: Color, border: Color = BORDER_HI, top_radius: int = 26, pad_x: int = 20, pad_top: int = 12, pad_bottom: int = 20, bw: int = 1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.border_width_top = bw if border.a > 0.0 else 0
	sb.border_width_left = bw if border.a > 0.0 else 0
	sb.border_width_right = bw if border.a > 0.0 else 0
	sb.border_width_bottom = 0
	sb.corner_radius_top_left = top_radius
	sb.corner_radius_top_right = top_radius
	sb.corner_radius_bottom_left = 0
	sb.corner_radius_bottom_right = 0
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_top
	sb.content_margin_bottom = pad_bottom
	sb.shadow_color = Color(0, 0, 0, 0.55)
	sb.shadow_size = 24
	sb.shadow_offset = Vector2(0, -6)
	sb.anti_aliasing = true
	return sb


static func grab_handle(width: float = 46.0, height: float = 5.0) -> Control:
	var wrap := CenterContainer.new()
	wrap.custom_minimum_size = Vector2(0, 20)
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bar := Panel.new()
	bar.custom_minimum_size = Vector2(width, height)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(TEXT_DIM, 0.48)
	sb.set_corner_radius_all(999)
	sb.anti_aliasing = true
	bar.add_theme_stylebox_override("panel", sb)
	wrap.add_child(bar)
	return wrap


static func panel_box(edge: Color = BORDER, bg: Color = CARD, radius: int = 16, pad: int = 14) -> StyleBoxFlat:
	return elevated_box(bg, edge, radius, pad, pad, 1, 8)


static func label(text: String, size: int = 22, color: Color = TEXT, wrap: bool = true) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


static func mono_label(text: String, size: int = 18, color: Color = TEXT) -> Label:
	var l := label(text, size, color, false)
	if mono_font():
		l.add_theme_font_override("font", mono_font())
	return l


static func pill_badge(text: String, bg: Color, fg: Color = Color.WHITE, font_size: int = 15) -> PanelContainer:
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.add_theme_stylebox_override("panel", style_box(bg, Color(1, 1, 1, 0.10), 999, 12, 5, 1))
	var l := label(text, font_size, fg, false)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	p.add_child(l)
	return p


static func attach_press_fx(ctrl: Control, pressed_scale: float = 0.962) -> void:
	if ctrl == null:
		return
	ctrl.resized.connect(func(): ctrl.pivot_offset = ctrl.size * 0.5)
	if ctrl is BaseButton:
		var btn := ctrl as BaseButton
		btn.button_down.connect(func():
			btn.pivot_offset = btn.size * 0.5
			var tw := btn.create_tween()
			tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			tw.tween_property(btn, "scale", Vector2(pressed_scale, pressed_scale), 0.07)
		)
		btn.button_up.connect(func():
			btn.pivot_offset = btn.size * 0.5
			var tw := btn.create_tween()
			tw.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw.tween_property(btn, "scale", Vector2.ONE, 0.16)
		)


static func pill_button(text: String, active: bool, accent: Color = CYAN, min_h: int = 44, font_size: int = 18) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, min_h)
	b.add_theme_font_size_override("font_size", font_size)
	if active:
		var sb := elevated_box(Color(accent, 0.24), accent, 999, 16, 6, 1, 6)
		sb.shadow_color = Color(accent, 0.22)
		b.add_theme_stylebox_override("normal", sb)
		b.add_theme_stylebox_override("hover", style_box(Color(accent, 0.32), accent, 999, 16, 6, 1))
		b.add_theme_stylebox_override("pressed", style_box(Color(accent, 0.40), accent, 999, 16, 6, 1))
		b.add_theme_color_override("font_color", Color.WHITE)
	else:
		b.add_theme_stylebox_override("normal", style_box(Color(CARD, 0.92), BORDER, 999, 16, 6, 1))
		b.add_theme_stylebox_override("hover", style_box(CARD_HI, BORDER_HI, 999, 16, 6, 1))
		b.add_theme_stylebox_override("pressed", style_box(CARD_HI, accent, 999, 16, 6, 1))
		b.add_theme_color_override("font_color", TEXT_DIM)
	b.pressed.connect(func():
		Sfx.play("click")
		Haptics.play("tap")
	)
	attach_press_fx(b, 0.95)
	return b


static func button(text: String, min_h: int = 56, accent: Color = Color.TRANSPARENT) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, min_h)
	b.add_theme_font_size_override("font_size", 21)
	if accent != Color.TRANSPARENT:
		var sb := elevated_box(accent, accent.lightened(0.18), 16, 18, 10, 1, 10)
		sb.shadow_color = Color(accent, 0.28)
		b.add_theme_stylebox_override("normal", sb)
		b.add_theme_stylebox_override("hover", style_box(accent.lightened(0.08), Color(1, 1, 1, 0.6), 16, 18, 10, 1))
		b.add_theme_stylebox_override("pressed", style_box(accent.darkened(0.12), accent, 16, 18, 10, 1))
		var lum := accent.r * 0.299 + accent.g * 0.587 + accent.b * 0.114
		var fg := Color("06080c") if lum > 0.55 else Color.WHITE
		b.add_theme_color_override("font_color", fg)
		b.add_theme_color_override("font_hover_color", fg)
		b.add_theme_color_override("font_pressed_color", fg)
	else:
		b.add_theme_stylebox_override("normal", elevated_box(CARD_HI, BORDER_HI, 16, 18, 10, 1, 6))
	b.pressed.connect(func():
		Sfx.play("click")
		Haptics.play("tap")
	)
	attach_press_fx(b, 0.965)
	return b


static func make_scrim(bottom_alpha: float = 0.88) -> TextureRect:
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(0.03, 0.04, 0.07, 0.08), Color(0.03, 0.04, 0.07, bottom_alpha)])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill_from = Vector2(0, 0)
	tex.fill_to = Vector2(0, 1)
	var r := TextureRect.new()
	r.texture = tex
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


static func thumb_frame(still_path: String, w: float, h: float, radius: int = 12) -> Control:
	var frame := PanelContainer.new()
	frame.custom_minimum_size = Vector2(w, h)
	frame.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	frame.add_theme_stylebox_override("panel", style_box(Color("0a0e14"), Color(1, 1, 1, 0.08), radius, 0, 0, 1))
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tex := RemoteContent.load_texture(still_path) if still_path != "" else null
	if tex != null:
		var tr := TextureRect.new()
		tr.texture = tex
		tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.add_child(tr)
	return frame


static func avatar_circle(initial: String, accent: Color, size: int = 56) -> Control:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(size, size)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.add_theme_stylebox_override("panel", elevated_box(Color(accent, 0.22), accent, size / 2, 0, 0, 2, 6))
	var l := label(initial, int(size * 0.42), accent.lightened(0.25), false)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	p.add_child(l)
	return p


static func safe_top() -> int:
	if not OS.has_feature("mobile"):
		return 10
	var safe := DisplayServer.get_display_safe_area()
	var win := Vector2(DisplayServer.window_get_size())
	if win.y <= 0.0:
		return 10
	return int(maxf(safe.position.y, 0.0) * (1280.0 / win.y)) + 8


static func safe_bottom() -> int:
	if not OS.has_feature("mobile"):
		return 10
	var safe := DisplayServer.get_display_safe_area()
	var win := Vector2(DisplayServer.window_get_size())
	if win.y <= 0.0:
		return 10
	return int(maxf(win.y - safe.end.y, 0.0) * (1280.0 / win.y)) + 8


static func format_countdown(sec: float) -> String:
	var s := maxi(int(ceil(sec)), 0)
	var h := s / 3600
	var m := (s % 3600) / 60
	var rem := s % 60
	if h > 0:
		return "%02d:%02d:%02d" % [h, m, rem]
	return "%02d:%02d" % [m, rem]
