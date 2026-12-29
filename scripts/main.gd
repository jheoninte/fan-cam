extends Control
## Root shell: broadcast top bar + animated screen transitions + YouTube/Instagram-grade bottom tab bar.

const SCREENS := {
	"watch": preload("res://scripts/ui/watch_screen.gd"),
	"channels": preload("res://scripts/ui/channels_screen.gd"),
	"archive": preload("res://scripts/ui/archive_screen.gd"),
	"account": preload("res://scripts/ui/account_screen.gd"),
}

const NAV_ITEMS := [
	["watch", "◉", "LIVE"],
	["channels", "▦", "채널"],
	["archive", "▤", "아카이브"],
	["account", "◎", "설정"],
]

var _content_slot: Control
var _nav_bar: HBoxContainer
var _current: ScreenBase
var _current_name := ""
var _current_idx := 0
var _veil: ColorRect
var _live_dot: ColorRect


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
	var hdr_sb := UiKit.style_box(Color(0.03, 0.04, 0.06, 0.96), Color(1, 1, 1, 0.07), 0, 16, 12, 0)
	hdr_sb.border_width_bottom = 1
	hdr.add_theme_stylebox_override("panel", hdr_sb)
	shell.add_child(hdr)

	var hdr_row := HBoxContainer.new()
	hdr_row.add_theme_constant_override("separation", 10)
	hdr_row.alignment = BoxContainer.ALIGNMENT_CENTER
	hdr.add_child(hdr_row)

	_live_dot = ColorRect.new()
	_live_dot.color = UiKit.LIVE
	_live_dot.custom_minimum_size = Vector2(10, 10)
	_live_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hdr_row.add_child(_live_dot)

	var brand := UiKit.mono_label("PARALLEL TV", 25, Color.WHITE)
	brand.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr_row.add_child(brand)

	hdr_row.add_child(UiKit.pill_badge("AI 픽션 채널", Color(UiKit.CARD_HI, 0.95), UiKit.TEXT_DIM, 14))

	_content_slot = Control.new()
	_content_slot.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_content_slot.clip_contents = true
	shell.add_child(_content_slot)

	var nav_wrap := PanelContainer.new()
	var nav_sb := UiKit.style_box(Color(0.045, 0.058, 0.085, 0.98), Color(1, 1, 1, 0.12), 0, 10, 8, 0)
	nav_sb.border_width_top = 1
	nav_sb.shadow_color = Color(0, 0, 0, 0.50)
	nav_sb.shadow_size = 18
	nav_sb.shadow_offset = Vector2(0, -4)
	nav_wrap.add_theme_stylebox_override("panel", nav_sb)
	shell.add_child(nav_wrap)

	var nav_col := VBoxContainer.new()
	nav_col.add_theme_constant_override("separation", 0)
	nav_wrap.add_child(nav_col)

	_nav_bar = HBoxContainer.new()
	_nav_bar.add_theme_constant_override("separation", 6)
	nav_col.add_child(_nav_bar)

	var bot_pad := Control.new()
	bot_pad.custom_minimum_size = Vector2(0, maxi(UiKit.safe_bottom(), 8))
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
	if not Settings.intro_seen:
		var intro := IntroOverlay.new()
		add_child(intro)


func _process(_delta: float) -> void:
	if _live_dot != null:
		_live_dot.modulate.a = 0.45 + 0.55 * (0.5 + 0.5 * sin(Time.get_ticks_msec() / 360.0))


func _nav_index_of(screen_name: String) -> int:
	for i in NAV_ITEMS.size():
		if str(NAV_ITEMS[i][0]) == screen_name:
			return i
	return 0


func go(screen_name: String) -> void:
	if not SCREENS.has(screen_name):
		return
	var next_idx := _nav_index_of(screen_name)
	var dir := 1.0 if next_idx >= _current_idx else -1.0
	var is_first := _current == null

	if _current:
		var old := _current
		old.queue_free()

	_current_name = screen_name
	_current_idx = next_idx
	Analytics.log_event("tab_open", {"tab": screen_name})
	_current = SCREENS[screen_name].new()
	_current.navigate.connect(go)
	_current.request_paywall.connect(_open_paywall)
	_current.request_play_archive.connect(_play_archive_from_list)
	_content_slot.add_child(_current)

	if not is_first:
		_current.modulate.a = 0.0
		_current.position.x = dir * 28.0
		var tw := _current.create_tween()
		tw.set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(_current, "modulate:a", 1.0, 0.20)
		tw.tween_property(_current, "position:x", 0.0, 0.22)
		_channel_veil()

	_rebuild_nav()


func _rebuild_nav() -> void:
	for c in _nav_bar.get_children():
		c.queue_free()
	for item in NAV_ITEMS:
		var sid: String = item[0]
		var icon_txt: String = item[1]
		var label_txt: String = item[2]
		var active := sid == _current_name

		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 82)
		btn.add_theme_stylebox_override("normal", UiKit.style_box(
			Color(UiKit.CYAN, 0.14) if active else Color.TRANSPARENT,
			Color(UiKit.CYAN, 0.28) if active else Color.TRANSPARENT, 16, 6, 6, 1 if active else 0
		))
		btn.add_theme_stylebox_override("hover", UiKit.style_box(Color(1, 1, 1, 0.06), Color.TRANSPARENT, 16, 6, 6, 0))
		btn.add_theme_stylebox_override("pressed", UiKit.style_box(Color(UiKit.CYAN, 0.22), Color.TRANSPARENT, 16, 6, 6, 0))

		var col := VBoxContainer.new()
		col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		col.add_theme_constant_override("separation", 4)
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(col)

		var ind := Panel.new()
		ind.custom_minimum_size = Vector2(36, 4)
		ind.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		ind.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var ind_sb := StyleBoxFlat.new()
		ind_sb.bg_color = UiKit.CYAN if active else Color.TRANSPARENT
		ind_sb.set_corner_radius_all(999)
		ind.add_theme_stylebox_override("panel", ind_sb)
		col.add_child(ind)

		var ic := UiKit.label(icon_txt, 26, UiKit.CYAN if active else UiKit.TEXT_MUTE, false)
		ic.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(ic)

		var lb := UiKit.label(label_txt, 16, Color.WHITE if active else UiKit.TEXT_DIM, false)
		lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(lb)

		UiKit.attach_press_fx(btn, 0.93)
		btn.pressed.connect(func():
			if sid == _current_name:
				return
			Sfx.play("click")
			Haptics.play("tap")
			go(sid)
		)
		_nav_bar.add_child(btn)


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


func _update_plan_property() -> void:
	Analytics.set_user_property("plan", "paid" if Store.has_paid_pass() else "free")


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
	tw.tween_method(func(a: float): mat.set_shader_parameter("amount", a), 0.14, 0.0, 0.16)


func _show_ai_fiction_disclaimer() -> void:
	var overlay := ColorRect.new()
	overlay.color = Color(0, 0, 0, 0.84)
	overlay.z_index = 120
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(overlay)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(600, 0)
	panel.add_theme_stylebox_override("panel", UiKit.elevated_box(UiKit.SURFACE, UiKit.CYAN, 22, 26, 26, 1, 20))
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
