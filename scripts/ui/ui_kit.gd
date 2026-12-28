class_name UiKit
extends RefCounted
## Modern dark streaming/broadcast UI design system for PARALLEL TV.

const BG := Color("07090d")
const SURFACE := Color("10141c")
const CARD := Color("151b26")
const CARD_HI := Color("1d2534")
const BORDER := Color("232c3d")
const BORDER_HI := Color("34425c")
const TEXT := Color("f3f6fa")
const TEXT_DIM := Color("8b95a7")
const TEXT_MUTE := Color("596375")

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
	th.set_stylebox("normal", "Button", style_box(CARD_HI, BORDER, 12, 12, 10, 1))
	th.set_stylebox("hover", "Button", style_box(CARD_HI.lightened(0.08), BORDER_HI, 12, 12, 10, 1))
	th.set_stylebox("pressed", "Button", style_box(Color("1c2e3d"), CYAN, 12, 12, 10, 1))
	th.set_stylebox("disabled", "Button", style_box(Color(CARD, 0.55), Color(BORDER, 0.4), 12, 12, 10, 1))
	th.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	th.set_stylebox("panel", "PanelContainer", style_box(CARD, BORDER, 16, 16, 14, 1))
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


static func panel_box(edge: Color = BORDER, bg: Color = CARD, radius: int = 14, pad: int = 14) -> StyleBoxFlat:
	return style_box(bg, edge, radius, pad, pad, 1)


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
	p.add_theme_stylebox_override("panel", style_box(bg, Color.TRANSPARENT, 999, 10, 4, 0))
	var l := label(text, font_size, fg, false)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.add_child(l)
	return p


static func pill_button(text: String, active: bool, accent: Color = CYAN, min_h: int = 44, font_size: int = 19) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, min_h)
	b.add_theme_font_size_override("font_size", font_size)
	if active:
		b.add_theme_stylebox_override("normal", style_box(Color(accent, 0.22), accent, 999, 16, 6, 2))
		b.add_theme_stylebox_override("hover", style_box(Color(accent, 0.30), accent, 999, 16, 6, 2))
		b.add_theme_stylebox_override("pressed", style_box(Color(accent, 0.38), accent, 999, 16, 6, 2))
		b.add_theme_color_override("font_color", Color.WHITE)
	else:
		b.add_theme_stylebox_override("normal", style_box(CARD, BORDER, 999, 16, 6, 1))
		b.add_theme_stylebox_override("hover", style_box(CARD_HI, BORDER_HI, 999, 16, 6, 1))
		b.add_theme_stylebox_override("pressed", style_box(CARD_HI, accent, 999, 16, 6, 1))
		b.add_theme_color_override("font_color", TEXT_DIM)
	b.pressed.connect(func():
		Sfx.play("click")
		Haptics.play("tap")
	)
	return b


static func button(text: String, min_h: int = 56, accent: Color = Color.TRANSPARENT) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, min_h)
	b.add_theme_font_size_override("font_size", 21)
	if accent != Color.TRANSPARENT:
		b.add_theme_stylebox_override("normal", style_box(accent, accent.lightened(0.15), 14, 16, 10, 0))
		b.add_theme_stylebox_override("hover", style_box(accent.lightened(0.08), Color.WHITE, 14, 16, 10, 0))
		b.add_theme_stylebox_override("pressed", style_box(accent.darkened(0.1), accent, 14, 16, 10, 0))
		var lum := accent.r * 0.299 + accent.g * 0.587 + accent.b * 0.114
		var fg := Color("07090d") if lum > 0.55 else Color.WHITE
		b.add_theme_color_override("font_color", fg)
		b.add_theme_color_override("font_hover_color", fg)
		b.add_theme_color_override("font_pressed_color", fg)
	b.pressed.connect(func():
		Sfx.play("click")
		Haptics.play("tap")
	)
	return b


static func avatar_circle(initial: String, accent: Color, size: int = 56) -> Control:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(size, size)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.add_theme_stylebox_override("panel", style_box(Color(accent, 0.20), accent, size / 2, 0, 0, 2))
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
		return 8
	var safe := DisplayServer.get_display_safe_area()
	var win := Vector2(DisplayServer.window_get_size())
	if win.y <= 0.0:
		return 8
	return int(maxf(win.y - safe.end.y, 0.0) * (1280.0 / win.y)) + 6


static func format_countdown(sec: float) -> String:
	var s := maxi(int(ceil(sec)), 0)
	var h := s / 3600
	var m := (s % 3600) / 60
	var rem := s % 60
	if h > 0:
		return "%02d:%02d:%02d" % [h, m, rem]
	return "%02d:%02d" % [m, rem]
