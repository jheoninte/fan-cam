class_name GuideScreen
extends ScreenBase
## EPG Channel Guide (CH.01~CH.05) + Subscription & Archive Paywall.


func _ready() -> void:
	var root := VBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 12)
	add_child(root)

	var top_pad := Control.new()
	top_pad.custom_minimum_size = Vector2(0, UiKit.safe_top())
	root.add_child(top_pad)

	var hdr := HBoxContainer.new()
	var hdr_m := MarginContainer.new()
	hdr_m.add_theme_constant_override("margin_left", 18)
	hdr_m.add_theme_constant_override("margin_right", 18)
	hdr_m.add_child(hdr)
	root.add_child(hdr_m)

	var back := UiKit.button("← 시청 화면", 52)
	back.custom_minimum_size.x = 160
	back.pressed.connect(func(): navigate.emit("watch"))
	hdr.add_child(back)

	var title := UiKit.mono_label("EPG & PASS", 24, UiKit.CYAN)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hdr.add_child(title)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)

	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_bottom", 30)
	scroll.add_child(margin)

	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 12)
	margin.add_child(list)

	list.add_child(UiKit.mono_label("CHANNELS (CH.01 ~ CH.05)", 20, UiKit.TEXT_DIM))
	for ch in ChannelManager.channels:
		var card := PanelContainer.new()
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 6)
		card.add_child(box)
		var unlocked := Store.has_channel_access(ch)
		var color := Color(str(ch.get("theme_color", "#5fd8e6")))
		box.add_child(UiKit.mono_label("%s — %s  [%s]" % [ch.get("number", ""), ch.get("name", ""), "시청 가능" if unlocked else "구독 필요"], 22, color))
		box.add_child(UiKit.label(str(ch.get("tagline", "")), 20, UiKit.TEXT_DIM))
		var watch_btn := UiKit.button("채널 열기" if unlocked else "잠금됨 (아래 이용권 선택)", 48, color if unlocked else Color.TRANSPARENT)
		watch_btn.disabled = not unlocked
		var cid := str(ch.get("id", ""))
		watch_btn.pressed.connect(func():
			ChannelManager.select_channel(cid)
			navigate.emit("watch")
		)
		box.add_child(watch_btn)
		list.add_child(card)

	list.add_child(UiKit.mono_label("SUBSCRIPTION & ARCHIVE PASS", 20, UiKit.TEXT_DIM))
	for p in ChannelManager.products:
		var pid := str(p.get("id", ""))
		var card := PanelContainer.new()
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 6)
		card.add_child(box)
		box.add_child(UiKit.label("%s  ·  %s" % [p.get("name", ""), p.get("price_label", "")], 23, UiKit.GOLD))
		box.add_child(UiKit.label(str(p.get("desc", "")), 19, UiKit.TEXT_DIM))
		if pid != "free":
			var owned := Store.is_owned(pid)
			var btn := UiKit.button("이용 중 ✓" if owned else "구독 / 구매 (%s)" % p.get("price_label", ""), 50, UiKit.GOLD if not owned else Color.TRANSPARENT)
			btn.disabled = owned
			btn.pressed.connect(func():
				Store.buy(pid)
				navigate.emit("guide")
			)
			box.add_child(btn)
		list.add_child(card)

	var restore_btn := UiKit.button("구매 복원 (Restore Purchases)", 50)
	restore_btn.pressed.connect(func():
		Store.restore()
		show_toast("구매 복원을 요청했습니다.", UiKit.CYAN)
	)
	list.add_child(restore_btn)

	if OS.is_debug_build():
		var reset_btn := UiKit.button("[DEBUG] 구독 상태 초기화", 46)
		reset_btn.pressed.connect(func():
			Store.debug_reset()
			navigate.emit("guide")
		)
		list.add_child(reset_btn)
