class_name AccountScreen
extends ScreenBase
## Subscription management, audio/haptics/subtitle/language settings, intro replay, and AI Fiction notice.


func _ready() -> void:
	var scroll := TouchScroll.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)

	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 30)
	scroll.add_child(margin)

	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 14)
	margin.add_child(list)

	# Header
	var header := VBoxContainer.new()
	header.add_theme_constant_override("separation", 2)
	header.add_child(UiKit.mono_label("ACCOUNT · SETTINGS", 13, UiKit.CYAN))
	header.add_child(UiKit.label("구독 · 설정", 28, UiKit.TEXT))
	list.add_child(header)

	# Compact top status hero card
	list.add_child(_build_status_hero())

	# Subscription section
	list.add_child(UiKit.label("이용권 · 결제", 17, UiKit.TEXT_DIM))

	var plans_box := VBoxContainer.new()
	plans_box.add_theme_constant_override("separation", 10)
	list.add_child(plans_box)

	for p in ChannelManager.products:
		var pid := str(p.get("id", ""))
		var owned := Store.is_owned(pid)
		var is_paid := (pid != "free")
		var is_recommended := (pid == "sub_all")
		var border_col := UiKit.GOLD if (owned and is_paid) else (Color(UiKit.GOLD, 0.55) if is_recommended else UiKit.BORDER)
		var bg_col := Color("1a1813") if (owned and is_paid) else UiKit.CARD
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", UiKit.elevated_box(bg_col, border_col, 16, 16, 14, 1, 8))

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		card.add_child(row)

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_constant_override("separation", 5)

		var title_row := HBoxContainer.new()
		title_row.add_theme_constant_override("separation", 6)
		title_row.add_child(UiKit.label(str(p.get("name", "")), 20, UiKit.GOLD if is_paid else UiKit.CYAN, false))
		if owned and is_paid:
			title_row.add_child(UiKit.pill_badge("이용중", UiKit.GOLD, Color("07090d"), 13))
		elif is_recommended:
			title_row.add_child(UiKit.pill_badge("추천", Color(UiKit.GOLD, 0.22), UiKit.GOLD, 13))
		info.add_child(title_row)

		info.add_child(UiKit.mono_label(Store.price_label(p), 16, UiKit.TEXT if is_paid else UiKit.CYAN))
		info.add_child(UiKit.label(str(p.get("desc", "")), 15, UiKit.TEXT_DIM))
		row.add_child(info)

		if is_paid:
			var btn := UiKit.button("이용중" if owned else "선택", 46, UiKit.GOLD if not owned else Color.TRANSPARENT)
			btn.custom_minimum_size.x = 96
			btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			btn.disabled = owned
			btn.pressed.connect(func(): Store.buy(pid))
			row.add_child(btn)
		plans_box.add_child(card)

	var restore_btn := UiKit.button("구매 복원 (Restore Purchases)", 52)
	restore_btn.pressed.connect(func():
		show_toast("구매 복원을 요청했습니다.", UiKit.CYAN)
		Store.restore()
	)
	list.add_child(restore_btn)

	# Grouped iOS-style settings section
	list.add_child(UiKit.label("시청 · 앱 설정", 17, UiKit.TEXT_DIM))

	var settings_group := PanelContainer.new()
	settings_group.add_theme_stylebox_override("panel", UiKit.elevated_box(UiKit.CARD, UiKit.BORDER, 16, 16, 8, 1, 8))
	var settings_list := VBoxContainer.new()
	settings_list.add_theme_constant_override("separation", 0)
	settings_group.add_child(settings_list)

	settings_list.add_child(_build_toggle_row(
		"음성 · 효과음",
		"관찰 카메라 현장음 및 캐릭터 음성 재생",
		not Settings.muted,
		func(next_on: bool):
			Settings.muted = not next_on
			Settings.save()
	))
	settings_list.add_child(_divider())

	settings_list.add_child(_build_toggle_row(
		"진동 (햅틱)",
		"채널 전환 · 단서 해금 시 진동 피드백",
		Settings.haptics_on,
		func(next_on: bool):
			Settings.haptics_on = next_on
			Settings.save()
	))
	settings_list.add_child(_divider())

	settings_list.add_child(_build_toggle_row(
		"자막 표시",
		"재생 화면 하단에 대사·현장 자막 표시",
		Settings.subtitles_on,
		func(next_on: bool):
			Settings.subtitles_on = next_on
			Settings.save()
	))
	settings_list.add_child(_divider())

	settings_list.add_child(_build_language_row())
	list.add_child(settings_group)

	# Guide & System section
	list.add_child(UiKit.label("가이드 · 시스템", 17, UiKit.TEXT_DIM))

	var intro_btn := UiKit.button("프롤로그 · 이용 가이드 다시 보기", 52, Color.TRANSPARENT)
	intro_btn.pressed.connect(func():
		var overlay := IntroOverlay.new()
		get_tree().root.add_child(overlay)
	)
	list.add_child(intro_btn)

	var sync_btn := UiKit.button("원격 에피소드 업데이트 확인", 52, Color.TRANSPARENT)
	sync_btn.pressed.connect(func():
		show_toast("최신 에피소드를 확인 중입니다...", UiKit.CYAN)
		RemoteContent.sync_now()
	)
	list.add_child(sync_btn)

	# App version + AI Fiction notice card
	var notice := PanelContainer.new()
	notice.add_theme_stylebox_override("panel", UiKit.elevated_box(UiKit.SURFACE, UiKit.BORDER, 16, 16, 14, 1, 6))
	var notice_box := VBoxContainer.new()
	notice_box.add_theme_constant_override("separation", 6)
	var ver := str(ProjectSettings.get_setting("application/config/version", "0.1.0"))
	var ver_row := HBoxContainer.new()
	ver_row.add_child(UiKit.mono_label("AI FICTION NOTICE", 12, UiKit.TEXT_MUTE))
	var v_lbl := UiKit.mono_label("v" + ver, 12, UiKit.TEXT_MUTE)
	v_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ver_row.add_child(v_lbl)
	notice_box.add_child(ver_row)
	notice_box.add_child(UiKit.label(str(ChannelManager.manifest.get("disclaimer", "")), 15, UiKit.TEXT_DIM))
	notice.add_child(notice_box)
	list.add_child(notice)

	if OS.is_debug_build():
		var reset_btn := UiKit.button("[DEBUG] 구독 상태 초기화", 48)
		reset_btn.pressed.connect(func():
			Store.debug_reset()
			show_toast("디버그 구독 상태를 초기화했습니다.", UiKit.GOLD)
			navigate.emit("account")
		)
		list.add_child(reset_btn)


func _divider() -> Control:
	var d := ColorRect.new()
	d.custom_minimum_size = Vector2(0, 1)
	d.color = Color(UiKit.BORDER, 0.8)
	return d


func _build_status_hero() -> Control:
	var has_paid := false
	for p in ChannelManager.products:
		var pid := str(p.get("id", ""))
		if pid != "free" and Store.is_owned(pid):
			has_paid = true
			break

	var total_eps := 0
	for ch in ChannelManager.channels:
		total_eps += ch.get("schedule", []).size()

	var accent := UiKit.GOLD if has_paid else UiKit.CYAN
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiKit.elevated_box(Color("111724"), Color(accent, 0.45), 18, 16, 14, 1, 10))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	card.add_child(box)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	top.add_child(UiKit.pill_badge("구독 이용 중" if has_paid else "무료 시청 중", accent, Color("07090d"), 14))
	var ver_txt := ("CDN " + RemoteContent.remote_version) if RemoteContent.remote_version != "" else "기본 번들"
	var ver_lbl := UiKit.mono_label(ver_txt, 14, UiKit.TEXT_DIM)
	ver_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ver_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	top.add_child(ver_lbl)
	box.add_child(top)

	var stats := HBoxContainer.new()
	stats.add_theme_constant_override("separation", 10)
	stats.add_child(_build_stat_pill("채널", "%d개" % ChannelManager.channels.size(), UiKit.TEXT))
	stats.add_child(_build_stat_pill("에피소드", "%d편" % total_eps, accent))
	stats.add_child(_build_stat_pill("음향", "ON" if not Settings.muted else "OFF", UiKit.SUCCESS if not Settings.muted else UiKit.TEXT_MUTE))
	box.add_child(stats)
	return card


func _build_stat_pill(title: String, val: String, val_color: Color) -> Control:
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.add_theme_stylebox_override("panel", UiKit.style_box(UiKit.SURFACE, UiKit.BORDER, 12, 10, 8, 1))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	v.add_child(UiKit.label(title, 13, UiKit.TEXT_MUTE, false))
	v.add_child(UiKit.mono_label(val, 18, val_color))
	p.add_child(v)
	return p


func _build_toggle_row(title: String, subtitle: String, initial_on: bool, on_toggle: Callable) -> Control:
	var state := {"on": initial_on}
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(0, 68)
	var empty_sb := UiKit.style_box(Color.TRANSPARENT, Color.TRANSPARENT, 10, 4, 10, 0)
	btn.add_theme_stylebox_override("normal", empty_sb)
	btn.add_theme_stylebox_override("hover", UiKit.style_box(Color(UiKit.CARD_HI, 0.35), Color.TRANSPARENT, 10, 4, 10, 0))
	btn.add_theme_stylebox_override("pressed", UiKit.style_box(Color(UiKit.CARD_HI, 0.6), Color.TRANSPARENT, 10, 4, 10, 0))
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	UiKit.attach_press_fx(btn, 0.985)

	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.add_theme_constant_override("separation", 12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(row)

	var txt := VBoxContainer.new()
	txt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	txt.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	txt.add_theme_constant_override("separation", 2)
	txt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	txt.add_child(UiKit.label(title, 19, UiKit.TEXT, false))
	txt.add_child(UiKit.label(subtitle, 14, UiKit.TEXT_DIM, false))
	row.add_child(txt)

	var badge := PanelContainer.new()
	badge.custom_minimum_size = Vector2(68, 34)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var badge_lbl := UiKit.mono_label("", 14, Color.WHITE)
	badge_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge.add_child(badge_lbl)
	row.add_child(badge)

	var apply_visual := func(is_on: bool):
		badge.add_theme_stylebox_override(
			"panel",
			UiKit.style_box(UiKit.SUCCESS if is_on else UiKit.CARD_HI, Color.TRANSPARENT if is_on else UiKit.BORDER_HI, 999, 12, 4, 1)
		)
		badge_lbl.text = "ON" if is_on else "OFF"
		badge_lbl.add_theme_color_override("font_color", Color("07090d") if is_on else UiKit.TEXT_DIM)

	apply_visual.call(initial_on)
	btn.pressed.connect(func():
		Sfx.play("click")
		Haptics.play("tap")
		state["on"] = not bool(state["on"])
		apply_visual.call(bool(state["on"]))
		on_toggle.call(bool(state["on"]))
	)
	return btn


func _build_language_row() -> Control:
	var wrap := VBoxContainer.new()
	wrap.add_theme_constant_override("separation", 10)
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 4)
	pad.add_theme_constant_override("margin_right", 4)
	pad.add_theme_constant_override("margin_top", 12)
	pad.add_theme_constant_override("margin_bottom", 12)
	pad.add_child(wrap)

	var head := VBoxContainer.new()
	head.add_theme_constant_override("separation", 2)
	head.add_child(UiKit.label("언어 선택", 19, UiKit.TEXT, false))
	head.add_child(UiKit.label("한국어 기본 · 일본어/영어 번역 팩은 순차 업데이트", 14, UiKit.TEXT_DIM, false))
	wrap.add_child(head)

	var track := PanelContainer.new()
	track.add_theme_stylebox_override("panel", UiKit.style_box(UiKit.BG, UiKit.BORDER, 14, 4, 4, 1))
	wrap.add_child(track)

	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 4)
	track.add_child(bar)

	var btns := {}
	var refresh := func():
		for code in btns.keys():
			var b: Button = btns[code]
			var active := (Settings.language == str(code))
			if active:
				var sb := UiKit.elevated_box(Color(UiKit.CYAN, 0.24), UiKit.CYAN, 10, 10, 6, 1, 6)
				b.add_theme_stylebox_override("normal", sb)
				b.add_theme_stylebox_override("hover", sb)
				b.add_theme_stylebox_override("pressed", sb)
				b.add_theme_color_override("font_color", Color.WHITE)
			else:
				var empty_sb := UiKit.style_box(Color.TRANSPARENT, Color.TRANSPARENT, 10, 10, 6, 0)
				b.add_theme_stylebox_override("normal", empty_sb)
				b.add_theme_stylebox_override("hover", UiKit.style_box(Color(UiKit.CARD_HI, 0.5), Color.TRANSPARENT, 10, 10, 6, 0))
				b.add_theme_stylebox_override("pressed", UiKit.style_box(Color(UiKit.CARD_HI, 0.8), Color.TRANSPARENT, 10, 10, 6, 0))
				b.add_theme_color_override("font_color", UiKit.TEXT_DIM)

	for item in [["ko", "한국어"], ["ja", "日本語"], ["en", "English"]]:
		var code: String = item[0]
		var b := Button.new()
		b.text = item[1]
		b.custom_minimum_size = Vector2(0, 44)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 16)
		UiKit.attach_press_fx(b, 0.96)
		b.pressed.connect(func():
			Sfx.play("click")
			Haptics.play("tap")
			Settings.language = code
			Settings.save()
			refresh.call()
			if code == "ko":
				show_toast("언어가 한국어로 설정되었습니다.", UiKit.CYAN)
			else:
				show_toast("선택이 저장되었습니다. 일본어/영어 번역 팩은 추후 업데이트됩니다.", UiKit.GOLD)
		)
		btns[code] = b
		bar.add_child(b)

	refresh.call()
	return pad
