class_name ArchiveScreen
extends ScreenBase
## Season archive & past episode replay library across all channels.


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

	list.add_child(UiKit.label("시즌 아카이브", 26, UiKit.TEXT))
	list.add_child(UiKit.label("지나간 주요 에피소드와 특별 편성 클립을 언제든 다시 볼 수 있습니다.", 17, UiKit.TEXT_DIM))

	var has_archive := Store.has_archive_access()
	if not has_archive:
		var banner := PanelContainer.new()
		banner.add_theme_stylebox_override("panel", UiKit.style_box(Color("1f1a10"), UiKit.GOLD, 16, 16, 14, 1))
		var bb := VBoxContainer.new()
		bb.add_theme_constant_override("separation", 8)
		banner.add_child(bb)
		bb.add_child(UiKit.label("특별 시즌 및 아카이브 패스 · ¥2,980", 20, UiKit.GOLD))
		bb.add_child(UiKit.label("CH.01 무료 에피소드는 바로 체험 가능하며, 전체 시즌 아카이브는 패스로 열 수 있습니다.", 16, UiKit.TEXT_DIM))
		var buy_btn := UiKit.button("아카이브 이용권 보기", 44, UiKit.GOLD)
		buy_btn.pressed.connect(func():
			request_paywall.emit({
				"title": "특별 시즌 및 아카이브",
				"desc": "지나간 모든 에피소드와 시즌 1 전체 아카이브를 소장하세요.",
				"product_id": "archive_s1",
			})
		)
		bb.add_child(buy_btn)
		list.add_child(banner)

	for ch in ChannelManager.channels:
		var cid := str(ch.get("id", ""))
		var accent := Color(str(ch.get("theme_color", "#4fd1e8")))
		var ch_unlocked := (str(ch.get("access", "")) == "free") or has_archive or Store.has_channel_access(ch)
		for ep in ch.get("schedule", []):
			var card := PanelContainer.new()
			card.add_theme_stylebox_override("panel", UiKit.style_box(UiKit.CARD, UiKit.BORDER, 14, 14, 12, 1))
			var box := VBoxContainer.new()
			box.add_theme_constant_override("separation", 6)
			card.add_child(box)

			var top := HBoxContainer.new()
			top.add_theme_constant_override("separation", 8)
			box.add_child(top)
			top.add_child(UiKit.mono_label("%s %s · %s" % [ch.get("number", ""), ch.get("name", ""), ep.get("start_time", "")], 16, accent))
			top.add_child(UiKit.pill_badge("시청 가능" if ch_unlocked else "🔒 아카이브", UiKit.CARD_HI, UiKit.TEXT_DIM, 12))

			box.add_child(UiKit.label(str(ep.get("title", "")), 20, UiKit.TEXT))
			box.add_child(UiKit.label(str(ep.get("desc", "")), 16, UiKit.TEXT_DIM))
			var btn := UiKit.button("다시보기 재생" if ch_unlocked else "아카이브 열기", 42)
			var ep_copy: Dictionary = ep
			btn.pressed.connect(func():
				if ch_unlocked:
					request_play_archive.emit(cid, ep_copy)
				else:
					request_paywall.emit({
						"title": "아카이브 시청 권한 필요",
						"desc": str(ep_copy.get("title", "")),
						"product_id": "archive_s1",
						"channel_id": cid,
					})
			)
			box.add_child(btn)
			list.add_child(card)
