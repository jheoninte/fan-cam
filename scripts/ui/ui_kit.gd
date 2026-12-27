class_name UiKit
extends RefCounted
## Consistent broadcast/CCTV dark UI helpers (uses copied cctv301 fonts if present).

const BG := Color("0a0e12")
const PANEL := Color("121920")
const PANEL_HI := Color("1a242e")
const EDGE := Color("283a47")
const TEXT := Color("edf3f5")
const TEXT_DIM := Color("8aa0ac")
const CYAN := Color("5fd8e6")
const ALERT := Color("e5484d")
const GOLD := Color("eac35a")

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
	th.default_font_size = 24
	if ui_font():
		th.default_font = ui_font()
	th.set_color("font_color", "Label", TEXT)
	th.set_color("font_color", "Button", TEXT)
	th.set_stylebox("normal", "Button", panel_box(EDGE, PANEL_HI, 8, 12))
	th.set_stylebox("hover", "Button", panel_box(CYAN, PANEL_HI.lightened(0.06), 8, 12))
	th.set_stylebox("pressed", "Button", panel_box(CYAN, Color("163540"), 8, 12))
	th.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	th.set_stylebox("panel", "PanelContainer", panel_box(EDGE, PANEL, 10, 14))
	return th


static func panel_box(edge: Color = EDGE, bg: Color = PANEL, radius: int = 8, pad: int = 12) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = edge
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(pad)
	sb.anti_aliasing = true
	return sb


static func label(text: String, size: int = 24, color: Color = TEXT, wrap: bool = true) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


static func mono_label(text: String, size: int = 20, color: Color = TEXT) -> Label:
	var l := label(text, size, color, false)
	if mono_font():
		l.add_theme_font_override("font", mono_font())
	return l


static func button(text: String, min_h: int = 64, accent: Color = Color.TRANSPARENT) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, min_h)
	if accent != Color.TRANSPARENT:
		b.add_theme_stylebox_override("normal", panel_box(accent, accent.darkened(0.75), 8, 10))
		b.add_theme_stylebox_override("hover", panel_box(accent, accent.darkened(0.65), 8, 10))
	b.pressed.connect(func():
		Sfx.play("click")
		Haptics.play("tap")
	)
	return b


static func safe_top() -> int:
	if not OS.has_feature("mobile"):
		return 16
	var safe := DisplayServer.get_display_safe_area()
	var win := Vector2(DisplayServer.window_get_size())
	if win.y <= 0.0:
		return 16
	return int(maxf(safe.position.y, 0.0) * (1280.0 / win.y)) + 12
