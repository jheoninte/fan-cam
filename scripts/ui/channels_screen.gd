class_name ChannelsScreen
extends ScreenBase
## OTT-style channel directory & daily EPG overview (CH.01 ~ CH.05).


func _ready() -> void:
	var scroll := TouchScroll.new()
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
	list.add_theme_constant_override("separation", 16)
	margin.add_child(list)

	list.add_child(UiKit.label("채널 · 편성표", 28, UiKit.TEXT))
	list.add_child(UiKit.label("실시간으로 이어지는 5개의 심야 관찰 채널", 17, UiKit.TEXT_DIM))

	for ch in ChannelManager.channels:
		var cid := str(ch.get("id", ""))
		var accent := Color(str(ch.get("theme_color", "#4fd1e8")))
		var unlocked := Store.has_channel_access(ch)
		var state := ChannelManager.resolve_live_state(cid, str(ch.get("cameras", [{}])[0].get("id", "cam_a")))
		var next_ep: Dictionary = state.get("next_episode", {})
		var sched: Array = ch.get("schedule", [])
		var hero_still := ""
		if sched.size() > 0:
			hero_still = str(sched[sched.size() - 1].get("still", ""))

		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", UiKit.elevated_box(
			UiKit.CARD,
			Color(accent, 0.55) if unlocked else UiKit.BORDER,
			20, 0, 0, 1, 14
		))
		card.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW

		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 0)
		card.add_child(col)

		# Hero 16:9 banner with scrim + floating badges
		var hero := Control.new()
		hero.custom_minimum_size = Vector2(0, 212)
		hero.clip_contents = true
		col.add_child(hero)

		var tex := RemoteContent.load_texture(hero_still) if hero_still != "" else null
		if tex != null:
			var tr := TextureRect.new()
			tr.texture = tex
			tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			hero.add_child(tr)
		else:
			var bg := ColorRect.new()
			bg.color = Color(accent, 0.16)
			bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			hero.add_child(bg)

		hero.add_child(UiKit.make_scrim(0.92))

		var badge_row := HBoxContainer.new()
		badge_row.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 12)
		badge_row.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		hero.add_child(badge_row)
		badge_row.add_child(UiKit.pill_badge(
			"● 무료 LIVE" if str(ch.get("access", "")) == "free" else ("● 시청 가능" if unlocked else "🔒 구독 전용"),
			UiKit.LIVE if unlocked else Color(0.05, 0.07, 0.11, 0.88),
			Color.WHITE, 14
		))

		var hero_txt := VBoxContainer.new()
		hero_txt.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE, Control.PRESET_MODE_MINSIZE, 14)
		hero_txt.offset_bottom = -12
		hero_txt.grow_vertical = Control.GROW_DIRECTION_BEGIN
		hero_txt.add_theme_constant_override("separation", 2)
		hero.add_child(hero_txt)
		hero_txt.add_child(UiKit.mono_label("%s  %s" % [ch.get("number", ""), ch.get("name", "")], 23, Color.WHITE))
		var meta_txt := "카메라 %d대 · 출연진 %d명 · 에피소드 %d편" % [ch.get("cameras", []).size(), ch.get("cast", []).size(), sched.size()]
		if not next_ep.is_empty():
			meta_txt += " · 다음 %s" % str(next_ep.get("start_time", ""))
		hero_txt.add_child(UiKit.label(meta_txt, 15, Color(0.88, 0.92, 0.97, 0.90), false))

		var body_pad := MarginContainer.new()
		body_pad.add_theme_constant_override("margin_left", 14)
		body_pad.add_theme_constant_override("margin_right", 14)
		body_pad.add_theme_constant_override("margin_top", 12)
		body_pad.add_theme_constant_override("margin_bottom", 14)
		col.add_child(body_pad)

		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 10)
		body_pad.add_child(box)
		box.add_child(UiKit.label(str(ch.get("tagline", "")), 17, UiKit.TEXT_DIM))

		var btn := UiKit.button("지금 시청하기" if unlocked else "구독으로 채널 열기", 52, accent if unlocked else Color.TRANSPARENT)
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
