extends Control
## Root screen router + first-launch AI Fiction disclaimer modal.

const SCREENS := {
	"watch": preload("res://scripts/ui/watch_screen.gd"),
	"guide": preload("res://scripts/ui/guide_screen.gd"),
}

var current: ScreenBase
var _veil: ColorRect


func _ready() -> void:
	theme = UiKit.make_theme()
	var bg := ColorRect.new()
	bg.color = UiKit.BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	go("watch")
	if not Settings.disclaimer_seen:
		_show_ai_fiction_disclaimer()


func go(screen_name: String) -> void:
	if not SCREENS.has(screen_name):
		return
	if current:
		current.queue_free()
	current = SCREENS[screen_name].new()
	current.navigate.connect(go)
	add_child(current)
	_channel_veil()


func _channel_veil() -> void:
	if _veil == null:
		_veil = Crt.static_noise()
		_veil.z_index = 100
		add_child(_veil)
	var mat := _veil.material as ShaderMaterial
	var tw := create_tween()
	tw.tween_method(func(a: float): mat.set_shader_parameter("amount", a), 0.25, 0.0, 0.22)


func _show_ai_fiction_disclaimer() -> void:
	var overlay := ColorRect.new()
	overlay.color = Color(0, 0, 0, 0.78)
	overlay.z_index = 120
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(overlay)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(610, 0)
	panel.add_theme_stylebox_override("panel", UiKit.panel_box(UiKit.CYAN, Color("0d171f"), 12, 26))
	center.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	panel.add_child(box)

	box.add_child(UiKit.mono_label("PARALLEL TV · AI FICTION NOTICE", 22, UiKit.CYAN))
	box.add_child(UiKit.label(str(ChannelManager.manifest.get("disclaimer", "")), 22, UiKit.TEXT))
	var ok_btn := UiKit.button("확인하고 CH.01 시청 시작", 64, UiKit.CYAN)
	ok_btn.pressed.connect(func():
		Settings.mark_disclaimer_seen()
		overlay.queue_free()
	)
	box.add_child(ok_btn)
