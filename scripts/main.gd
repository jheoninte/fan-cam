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
	Store.purchase_finished.connect(func(pid: String, ok: bool, message: String):
		Analytics.log_event("purchase_result", {"product": pid, "ok": ok})
		_toast_result(ok, message)
	)
	Store.restore_finished.connect(func(ok: bool, message: String):
		Analytics.log_event("restore_result", {"ok": ok})
		_toast_result(ok, message)
	)
	_update_plan_property()

	go("watch")
	if not Settings.disclaimer_seen:
		_show_ai_fiction_disclaimer()


func go(screen_name: String) -> void:
	if not SCREENS.has(screen_name):
		return
	if _current:
		_current.queue_free()
	_current_name = screen_name
	Analytics.log_event("tab_open", {"tab": screen_name})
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
	sheet.ad_requested.connect(_watch_ad_for_channel)
	add_child(sheet)
	Analytics.log_event("paywall_open", {
		"product": context.get("product_id", ""),
		"channel": context.get("channel_id", ""),
	})


func _watch_ad_for_channel(channel_id: String) -> void:
	Ads.show_rewarded(func(result: String) -> void:
		Analytics.log_event("ad_pass_result", {"channel": channel_id, "result": result})
		match result:
			"rewarded":
				Store.grant_ad_pass(channel_id)
				_toast_result(true, "%d분 동안 이 채널을 무료로 볼 수 있습니다." % (Store.AD_PASS_SECONDS / 60))
			"skipped":
				_toast_result(false, "광고를 끝까지 봐야 채널이 열립니다.")
			_:
				_toast_result(false, "지금은 볼 수 있는 광고가 없습니다. 잠시 후 다시 시도해 주세요.")
	)


## Lets Analytics compare paying and free viewers.
func _update_plan_property() -> void:
	Analytics.set_user_property("plan", "paid" if Store.has_paid_pass() else "free")


## The watch screen updates itself; rebuilding it would restart the video.
func _on_entitlements_changed() -> void:
	_update_plan_property()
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
