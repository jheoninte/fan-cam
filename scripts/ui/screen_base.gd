class_name ScreenBase
extends Control
## Base for full-screen pages inside Main's 4-tab shell.

signal navigate(screen_name: String)
signal request_paywall(context: Dictionary)
signal request_play_archive(channel_id: String, episode: Dictionary)

var _toast: PanelContainer
var _toast_label: Label
var _toast_tween: Tween


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func show_toast(msg: String, color: Color = UiKit.CYAN) -> void:
	if not is_inside_tree():
		return
	if _toast == null:
		_toast = PanelContainer.new()
		_toast.z_index = 95
		_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_toast_label = UiKit.label("", 20, UiKit.TEXT, true)
		_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_toast.add_child(_toast_label)
		add_child(_toast)
		_toast.anchor_left = 0.07
		_toast.anchor_right = 0.93
		_toast.anchor_top = 0.80
		_toast.anchor_bottom = 0.80
	_toast.add_theme_stylebox_override("panel", UiKit.style_box(Color("111824"), color, 14, 16, 12, 1))
	_toast_label.text = msg
	_toast.show()
	_toast.modulate.a = 1.0
	if _toast_tween and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_interval(2.2)
	_toast_tween.tween_property(_toast, "modulate:a", 0.0, 0.25)
	_toast_tween.tween_callback(_toast.hide)
