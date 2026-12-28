extends Control
## Root shell: clean top brand bar + active screen + 4-tab bottom navigation bar.

const SCREENS := {
	"watch": preload("res://scripts/ui/watch_screen.gd"),
	"channels": preload("res://scripts/ui/channels_screen.gd"),
	"archive": preload("res://scripts/ui/archive_screen.gd"),
	"account": preload("res://scripts/ui/account_screen.gd"),
}

const NAV_ITEMS := [
	["watch", "LIVE"],
	["channels", "채널·편성"],
	["archive", "아카이브"],
	["account", "구독·설정"],
]

var _content_slot: Control
var _nav_bar: HBoxContainer
var _current: ScreenBase
var _current_name := ""
var _veil: ColorRect


func _ready() -> void:
	theme = UiKit.make_theme()
	var bg := ColorRect.new()
	bg.color = UiKit.BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var shell := VBoxContainer.new()
	shell.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shell.add_theme_constant_override("separation", 0)
	add_child(shell)

	var top_pad := Control.new()
	top_pad.custom_minimum_size = Vector2(0, UiKit.safe_top())
	shell.add_child(top_pad)

	var hdr := PanelContainer.new()
	hdr.add_theme_stylebox_override("panel", UiKit.style_box(UiKit.BG, Color.TRANSPARENT, 0, 16, 8, 0))
	shell.add_child(hdr)

	var hdr_row := HBoxContainer.new()
	hdr_row.add_theme_constant_override("separation", 8)
	hdr.add_child(hdr_row)

	var brand := UiKit.mono_label("PARALLEL TV", 23, UiKit.CYAN)
	brand.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr_row.add_child(brand)

	hdr_row.add_child(UiKit.pill_badge("AI 가상 관찰 채널", UiKit.CARD_HI, UiKit.TEXT_DIM, 13))

	_content_slot = Control.new()
	_content_slot.size_flags_vertical = Control.SIZE_EXPAND_FILL
	shell.add_child(_content_slot)

	var nav_wrap := PanelContainer.new()
	nav_wrap.add_theme_stylebox_override("panel",
		UiKit.style_box(UiKit.SURFACE, UiKit.BORDER, 0, 10, 8, 1))
	shell.add_child(nav_wrap)

	var nav_col := VBoxContainer.new()
	nav_col.add_theme_constant_override("separation", 0)
	nav_wrap.add_child(nav_col)

	_nav_bar = HBoxContainer.new()
	_nav_bar.add_theme_constant_override("separation", 6)
	nav_col.add_child(_nav_bar)

	var bot_pad := Control.new()
	bot_pad.custom_minimum_size = Vector2(0, UiKit.safe_bottom())
	nav_col.add_child(bot_pad)

	Store.entitlements_changed.connect(_on_entitlements_changed)
	Store.purchase_finished.connect(func(_pid: String, ok: bool, message: String): _toast_result(ok, message))
	Store.restore_finished.connect(_toast_result)

	go("watch")
	if not Settings.disclaimer_seen:
		_show_ai_fiction_disclaimer()


func go(screen_name: String) -> void:
	if not SCREENS.has(screen_name):
		return
	if _current:
		_current.queue_free()
	_current_name = screen_name
	_current = SCREENS[screen_name].new()
	_current.navigate.connect(go)
	_current.request_paywall.connect(_open_paywall)
	_current.request_play_archive.connect(_play_archive_from_list)
	_content_slot.add_child(_current)
	_rebuild_nav()
	_channel_veil()


func _rebuild_nav() -> void:
	for c in _nav_bar.get_children():
		c.queue_free()
	for item in NAV_ITEMS:
		var sid: String = item[0]
		var label_txt: String = item[1]
		var active := sid == _current_name
		var b := Button.new()
		b.text = label_txt
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 50)
		b.add_theme_font_size_override("font_size", 17)
		if active:
			b.add_theme_stylebox_override("normal", UiKit.style_box(Color(UiKit.CYAN, 0.18), UiKit.CYAN, 12, 6, 8, 1))
			b.add_theme_color_override("font_color", Color.WHITE)
		else:
			b.add_theme_stylebox_override("normal", UiKit.style_box(Color.TRANSPARENT, Color.TRANSPARENT, 12, 6, 8, 0))
			b.add_theme_color_override("font_color", UiKit.TEXT_DIM)
		b.pressed.connect(func():
			Sfx.play("click")
			go(sid)
		)
		_nav_bar.add_child(b)


func _open_paywall(context: Dictionary) -> void:
	var sheet := PaywallSheet.new()
	sheet.setup(context)
	add_child(sheet)


## The watch screen updates itself; rebuilding it would restart the video.
func _on_entitlements_changed() -> void:
	if _current_name != "watch":
		go(_current_name)


func _toast_result(ok: bool, message: String) -> void:
	_current.show_toast(message, UiKit.CYAN if ok else UiKit.GOLD)


func _play_archive_from_list(channel_id: String, ep: Dictionary) -> void:
	go("watch")
	await get_tree().process_frame
	if _current is WatchScreen:
		(_current as WatchScreen).play_external_archive(channel_id, ep)


func _channel_veil() -> void:
	if _veil == null:
		_veil = Crt.static_noise()
		_veil.z_index = 100
		add_child(_veil)
	var mat := _veil.material as ShaderMaterial
	var tw := create_tween()
	tw.tween_method(func(a: float): mat.set_shader_parameter("amount", a), 0.18, 0.0, 0.18)


func _show_ai_fiction_disclaimer() -> void:
	var overlay := ColorRect.new()
	overlay.color = Color(0, 0, 0, 0.82)
	overlay.z_index = 120
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(overlay)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(600, 0)
	panel.add_theme_stylebox_override("panel", UiKit.style_box(UiKit.SURFACE, UiKit.CYAN, 20, 26, 26, 1))
	center.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	panel.add_child(box)

	box.add_child(UiKit.mono_label("PARALLEL TV · AI 픽션 안내", 22, UiKit.CYAN))
	box.add_child(UiKit.label(str(ChannelManager.manifest.get("disclaimer", "")), 20, UiKit.TEXT))
	var ok_btn := UiKit.button("확인하고 시청 시작", 56, UiKit.CYAN)
	ok_btn.pressed.connect(func():
		Settings.mark_disclaimer_seen()
		overlay.queue_free()
	)
	box.add_child(ok_btn)
