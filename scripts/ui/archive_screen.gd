class_name ArchiveScreen
extends ScreenBase
## Season archive, cross-channel secret clue connection board, and hidden finale revelation.

var _list: VBoxContainer
var _finale_expanded := false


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

	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 12)
	margin.add_child(_list)

	if not ChannelManager.clues_changed.is_connected(_rebuild):
		ChannelManager.clues_changed.connect(_rebuild)
	_rebuild()


func _rebuild() -> void:
	for c in _list.get_children():
		c.queue_free()

	_list.add_child(UiKit.label("시즌 아카이브 & 비밀 단서", 28, UiKit.TEXT))
	_list.add_child(UiKit.label("관찰 선택으로 해금한 단서가 모여 다섯 채널의 연결고리가 드러납니다.", 17, UiKit.TEXT_DIM))

	_build_clue_board()

	var has_archive := Store.has_archive_access()
	if not has_archive:
		var banner := PanelContainer.new()
		banner.add_theme_stylebox_override("panel", UiKit.style_box(Color("1f1a10"), UiKit.GOLD, 16, 16, 14, 1))
		var bb := VBoxContainer.new()
		bb.add_theme_constant_override("separation", 8)
		banner.add_child(bb)
		bb.add_child(UiKit.label("특별 시즌 및 아카이브 패스 · ¥2,980", 21, UiKit.GOLD))
		bb.add_child(UiKit.label("CH.01 무료 에피소드는 바로 체험 가능하며, 전체 시즌 아카이브는 패스로 열 수 있습니다.", 16, UiKit.TEXT_DIM))
		var buy_btn := UiKit.button("아카이브 이용권 보기", 52, UiKit.GOLD)
		buy_btn.pressed.connect(func():
			request_paywall.emit({
				"title": "특별 시즌 및 아카이브",
				"desc": "지나간 모든 에피소드와 시즌 1 전체 아카이브를 소장하세요.",
				"product_id": "archive_s1",
			})
		)
		bb.add_child(buy_btn)
		_list.add_child(banner)

	_list.add_child(UiKit.label("전체 에피소드 다시보기", 20, UiKit.TEXT))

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

			var top := HFlowContainer.new()
			top.add_theme_constant_override("h_separation", 8)
			top.add_theme_constant_override("v_separation", 6)
			box.add_child(top)
			top.add_child(UiKit.mono_label("%s %s · %s" % [ch.get("number", ""), ch.get("name", ""), ep.get("start_time", "")], 16, accent))
			top.add_child(UiKit.pill_badge("시청 가능" if ch_unlocked else "🔒 아카이브", UiKit.CARD_HI, UiKit.TEXT_DIM, 13))
			if ep.has("choice"):
				var found := not ChannelManager.clue_for_episode(str(ep.get("id", ""))).is_empty()
				top.add_child(UiKit.pill_badge(
					"✓ 단서 해금" if found else "관찰 선택",
					Color(0.24, 0.19, 0.08, 0.95) if found else UiKit.CARD_HI,
					UiKit.GOLD if found else UiKit.CYAN,
					13
				))

			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 14)
			box.add_child(row)
			var thumb_path := str(ep.get("still", ""))
			if thumb_path == "" and not ep.get("stills", []).is_empty():
				thumb_path = str(ep["stills"][0].get("path", ""))
			row.add_child(UiKit.thumb_frame(thumb_path, 152, 88, 12))
			var tcol := VBoxContainer.new()
			tcol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			tcol.add_theme_constant_override("separation", 5)
			row.add_child(tcol)
			tcol.add_child(UiKit.label(str(ep.get("title", "")), 19, UiKit.TEXT))
			tcol.add_child(UiKit.label(str(ep.get("desc", "")), 15, UiKit.TEXT_DIM))
			var btn := UiKit.button("다시보기 재생" if ch_unlocked else "아카이브 열기", 50)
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
			_list.add_child(card)


func _build_clue_board() -> void:
	var unlocked := ChannelManager.unlocked_clue_count()
	var total := maxi(ChannelManager.total_clue_count(), 1)
	var board_card := PanelContainer.new()
	board_card.add_theme_stylebox_override("panel", UiKit.style_box(Color("141923"), UiKit.BORDER_HI, 16, 16, 14, 1))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	board_card.add_child(box)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	box.add_child(hdr)
	hdr.add_child(UiKit.label("비밀 단서 연결 보드", 20, UiKit.TEXT, false))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(sp)
	hdr.add_child(UiKit.mono_label("%d / %d" % [unlocked, total], 17, UiKit.GOLD))

	var bar := ProgressBar.new()
	bar.min_value = 0
	bar.max_value = total
	bar.value = unlocked
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 8)
	var bg_sb := StyleBoxFlat.new()
	bg_sb.bg_color = Color("0a0e14")
	bg_sb.set_corner_radius_all(99)
	var fg_sb := StyleBoxFlat.new()
	fg_sb.bg_color = UiKit.GOLD
	fg_sb.set_corner_radius_all(99)
	bar.add_theme_stylebox_override("background", bg_sb)
	bar.add_theme_stylebox_override("fill", fg_sb)
	box.add_child(bar)

	var conns := ChannelManager.connection_board()
	for conn in conns:
		var is_open := bool(conn.get("unlocked", false))
		var item := PanelContainer.new()
		item.add_theme_stylebox_override("panel", UiKit.style_box(
			Color(0.20, 0.16, 0.08, 0.85) if is_open else Color(0.08, 0.10, 0.14, 0.85),
			UiKit.GOLD if is_open else UiKit.BORDER,
			12, 12, 10, 1
		))
		var ib := VBoxContainer.new()
		ib.add_theme_constant_override("separation", 4)
		item.add_child(ib)
		var itop := HFlowContainer.new()
		itop.add_theme_constant_override("h_separation", 8)
		itop.add_theme_constant_override("v_separation", 4)
		ib.add_child(itop)
		itop.add_child(UiKit.mono_label(str(conn.get("pair", "")), 16, UiKit.GOLD if is_open else UiKit.TEXT_DIM))
		itop.add_child(UiKit.pill_badge(
			"연결 확인 %d/%d" % [int(conn.get("matched", 0)), int(conn.get("total", 0))] if is_open else "미해금",
			Color(0.28, 0.22, 0.08, 0.95) if is_open else UiKit.CARD_HI,
			UiKit.GOLD if is_open else UiKit.TEXT_DIM,
			13
		))
		ib.add_child(UiKit.label(
			str(conn.get("summary", "")) if is_open else "관련 채널 에피소드의 관찰 선택지를 열어 비밀 연결을 확인하세요.",
			15,
			UiKit.TEXT if is_open else UiKit.TEXT_DIM
		))
		box.add_child(item)

	var finale_req := 6
	var finale_open := unlocked >= finale_req
	var fin := PanelContainer.new()
	fin.add_theme_stylebox_override("panel", UiKit.style_box(
		Color(0.24, 0.10, 0.12, 0.92) if finale_open else Color(0.09, 0.09, 0.12, 0.9),
		UiKit.LIVE if finale_open else UiKit.BORDER,
		14, 14, 12, 1
	))
	var fb := VBoxContainer.new()
	fb.add_theme_constant_override("separation", 8)
	fin.add_child(fb)
	fb.add_child(UiKit.label(
		"히든 파일: 다섯 개의 카메라가 가리키는 진실" if finale_open else "히든 파일 잠김 (단서 %d / %d)" % [unlocked, finale_req],
		18,
		UiKit.LIVE if finale_open else UiKit.TEXT_DIM
	))
	if finale_open:
		var toggle := UiKit.button("기록 접기" if _finale_expanded else "최종 폭로 기록 열기", 48, UiKit.LIVE)
		toggle.pressed.connect(func():
			_finale_expanded = not _finale_expanded
			Sfx.play("stamp" if _finale_expanded else "click")
			_rebuild()
		)
		fb.add_child(toggle)
		if _finale_expanded:
			fb.add_child(UiKit.label(
				"낮에는 번듯한 대학생, 인플루엔서, 팀장, 컨시어지, 모델, 신혼부부로 살던 인물들은 사실 모두 같은 도쿄의 밤 거래망에 묶여 있었다. 그리고 당신이 훔쳐보던 이 관찰 스트림 자체를 설계한 사람은 CH.05 VIP 룸의 렌과 켄지였다. 다음 시즌의 카메라는 이제, 그들의 거짓말이 무너지는 아침을 비춘다.",
				16,
				UiKit.TEXT
			))
	else:
		fb.add_child(UiKit.label("전 채널의 관찰 선택지에서 단서를 6개 이상 해금하면 최종 폭로 기록이 열립니다.", 15, UiKit.TEXT_DIM))
	box.add_child(fin)
	_list.add_child(board_card)
