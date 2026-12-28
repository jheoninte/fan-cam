class_name AccountScreen
extends ScreenBase
## Subscription management, audio/haptics preferences, and AI Fiction notice.


func _ready() -> void:
	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)

	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 24)
	scroll.add_child(margin)

	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 12)
	margin.add_child(list)

	list.add_child(UiKit.label("구독 · 설정", 26, UiKit.TEXT))
	list.add_child(UiKit.label("이용권 상태", 18, UiKit.TEXT_DIM))

	for p in ChannelManager.products:
		var pid := str(p.get("id", ""))
		var owned := Store.is_owned(pid)
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel",
			UiKit.style_box(UiKit.CARD, UiKit.GOLD if (owned and pid != "free") else UiKit.BORDER, 14, 14, 12, 1))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		card.add_child(row)

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_constant_override("separation", 3)
		info.add_child(UiKit.label("%s  ·  %s" % [p.get("name", ""), p.get("price_label", "")], 19, UiKit.GOLD if pid != "free" else UiKit.CYAN))
		info.add_child(UiKit.label(str(p.get("desc", "")), 15, UiKit.TEXT_DIM))
		row.add_child(info)

		if pid != "free":
			var btn := UiKit.button("이용중" if owned else "선택", 44, UiKit.GOLD if not owned else Color.TRANSPARENT)
			btn.custom_minimum_size.x = 96
			btn.disabled = owned
			btn.pressed.connect(func():
				Store.buy(pid)
				navigate.emit("account")
			)
			row.add_child(btn)
		list.add_child(card)

	var restore_btn := UiKit.button("구매 복원 (Restore Purchases)", 48)
	restore_btn.pressed.connect(func():
		Store.restore()
		show_toast("구매 복원을 요청했습니다.", UiKit.CYAN)
	)
	list.add_child(restore_btn)

	list.add_child(UiKit.label("앱 설정", 18, UiKit.TEXT_DIM))
	var mute_btn := UiKit.button("영상 소리: " + ("꺼짐" if Settings.muted else "켜짐"), 48)
	mute_btn.pressed.connect(func():
		Settings.muted = not Settings.muted
		Settings.save()
		mute_btn.text = "영상 소리: " + ("꺼짐" if Settings.muted else "켜짐")
	)
	list.add_child(mute_btn)

	var hapt_btn := UiKit.button("진동(햅틱): " + ("켜짐" if Settings.haptics_on else "꺼짐"), 48)
	hapt_btn.pressed.connect(func():
		Settings.haptics_on = not Settings.haptics_on
		Settings.save()
		hapt_btn.text = "진동(햅틱): " + ("켜짐" if Settings.haptics_on else "꺼짐")
	)
	list.add_child(hapt_btn)

	var notice := PanelContainer.new()
	notice.add_theme_stylebox_override("panel", UiKit.style_box(UiKit.SURFACE, UiKit.BORDER, 14, 14, 12, 1))
	notice.add_child(UiKit.label(str(ChannelManager.manifest.get("disclaimer", "")), 15, UiKit.TEXT_DIM))
	list.add_child(notice)

	if OS.is_debug_build():
		var reset_btn := UiKit.button("[DEBUG] 구독 상태 초기화", 44)
		reset_btn.pressed.connect(func():
			Store.debug_reset()
			show_toast("디버그 구독 상태를 초기화했습니다.", UiKit.GOLD)
			navigate.emit("account")
		)
		list.add_child(reset_btn)
