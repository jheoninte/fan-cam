class_name ChannelsScreen
extends ScreenBase
## Channel directory & daily EPG overview (CH.01 ~ CH.05).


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
	margin.add_theme_constant_override("margin_bottom", 20)
	scroll.add_child(margin)

	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 12)
	margin.add_child(list)

	list.add_child(UiKit.label("채널 · 편성표", 26, UiKit.TEXT))
	list.add_child(UiKit.label("5개의 가상 관찰 채널을 선택해 시청하세요.", 17, UiKit.TEXT_DIM))

	for ch in ChannelManager.channels:
		var cid := str(ch.get("id", ""))
		var accent := Color(str(ch.get("theme_color", "#4fd1e8")))
		var unlocked := Store.has_channel_access(ch)
		var state := ChannelManager.resolve_live_state(cid, str(ch.get("cameras", [{}])[0].get("id", "cam_a")))
		var next_ep: Dictionary = state.get("next_episode", {})

		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", UiKit.style_box(UiKit.CARD, accent if unlocked else UiKit.BORDER, 16, 16, 14, 1))
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 8)
		card.add_child(box)

		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 8)
		box.add_child(top)
		var title := UiKit.mono_label("%s  %s" % [ch.get("number", ""), ch.get("name", "")], 21, accent)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(title)
		top.add_child(UiKit.pill_badge(
			"무료 · LIVE" if str(ch.get("access", "")) == "free" else ("시청 가능" if unlocked else "🔒 구독"),
			UiKit.LIVE if unlocked else UiKit.CARD_HI, Color.WHITE, 13))

		box.add_child(UiKit.label(str(ch.get("tagline", "")), 18, UiKit.TEXT))
		var meta_txt := "카메라 %d대 · 출연진 %d명" % [ch.get("cameras", []).size(), ch.get("cast", []).size()]
		if not next_ep.is_empty():
			meta_txt += " · 다음 사건 %s" % str(next_ep.get("start_time", ""))
		box.add_child(UiKit.label(meta_txt, 15, UiKit.TEXT_DIM))

		var btn := UiKit.button("지금 시청하기" if unlocked else "구독으로 채널 열기", 46, accent if unlocked else Color.TRANSPARENT)
		btn.pressed.connect(func():
			if unlocked:
				ChannelManager.select_channel(cid)
				navigate.emit("watch")
			else:
				request_paywall.emit({
					"title": "%s %s 구독 필요" % [ch.get("number", ""), ch.get("name", "")],
					"desc": str(ch.get("tagline", "")),
					"product_id": str(ch.get("product_id", "sub_all")),
					"channel_id": cid,
				})
		)
		box.add_child(btn)
		list.add_child(card)
