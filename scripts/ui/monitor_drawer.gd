class_name MonitorDrawer
extends Control
## Stark obsidian-glass slide-up drawer for the v3 Minimal Monitor.
## Modes:
## - "channels": monochrome 16:9 CCTV preview strip selector (CH.01 ~ CH.05)
## - "menu": minimal underline tabs for independent Characters ("인물"), Episode Replays ("기록"), and Settings ("설정")

signal dismissed
signal play_episode(channel_id: String, ep: Dictionary)
signal open_cast(member: Dictionary, accent: Color)
signal request_paywall(context: Dictionary)
signal request_replay_intro
signal toast(msg: String, color: Color)

const DISMISS_DRAG_PX := 90.0

var _mode := "channels"
var _menu_tab := "cast"  # "cast" | "episodes" | "settings"
var _dim: ColorRect
var _sheet: PanelContainer
var _content: VBoxContainer
var _tab_row: HBoxContainer
var _closing := false
var _dragging := false
var _drag_start_y := 0.0
var _drag_offset := 0.0


func setup(mode: String = "channels") -> void:
	_mode = mode


func _ready() -> void:
	z_index = 105
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_dim = ColorRect.new()
	_dim.color = Color(0, 0, 0, 0.72)
	_dim.modulate.a = 0.0
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed:
			_close()
	)
	add_child(_dim)

	_sheet = PanelContainer.new()
	_sheet.anchor_left = 0.0
	_sheet.anchor_right = 1.0
	_sheet.anchor_top = 0.14 if _mode == "menu" else 0.18
	_sheet.anchor_bottom = 1.0
	_sheet.add_theme_stylebox_override("panel",
		UiKit.sheet_box(Color(0.03, 0.03, 0.035, 0.96), Color(1, 1, 1, 0.12), 24, 18, 10, UiKit.safe_bottom() + 18, 1))
	add_child(_sheet)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 12)
	_sheet.add_child(outer)

	var drag_zone := VBoxContainer.new()
	drag_zone.add_theme_constant_override("separation", 6)
	drag_zone.mouse_filter = Control.MOUSE_FILTER_STOP
	drag_zone.gui_input.connect(_on_drag_input)
	outer.add_child(drag_zone)
	drag_zone.add_child(UiKit.grab_handle(42.0, 4.0))

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	hdr.mouse_filter = Control.MOUSE_FILTER_PASS
	drag_zone.add_child(hdr)

	var title_txt := "CAMERA FEEDS" if _mode == "channels" else "%s %s" % [
		ChannelManager.current_channel().get("number", "CH.01"),
		ChannelManager.current_channel().get("name", ""),
	]
	var title_lbl := UiKit.mono_label(title_txt, 18, Color.WHITE)
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hdr.add_child(title_lbl)

	var close_btn := _flat_btn("닫기", 36, 15, Color(1, 1, 1, 0.72))
	close_btn.pressed.connect(_close)
	hdr.add_child(close_btn)

	if _mode == "menu":
		_tab_row = HBoxContainer.new()
		_tab_row.add_theme_constant_override("separation", 18)
		outer.add_child(_tab_row)

	var scroll := TouchScroll.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(scroll)

	_content = VBoxContainer.new()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 12)
	scroll.add_child(_content)

	_rebuild()
	_sheet.offset_top = 1100.0
	_sheet.offset_bottom = 1100.0
	call_deferred("_animate_open")


func _rebuild() -> void:
	for c in _content.get_children():
		c.queue_free()
	if _mode == "channels":
		_build_channels()
	else:
		_build_menu_tabs()
		match _menu_tab:
			"cast":
				_build_cast()
			"episodes":
				_build_episodes()
			"settings":
				_build_settings()


func _build_menu_tabs() -> void:
	for c in _tab_row.get_children():
		c.queue_free()
	for spec in [["cast", "인물"], ["episodes", "기록"], ["settings", "설정"]]:
		var tid: String = spec[0]
		var lbl: String = spec[1]
		var active := (tid == _menu_tab)
		var btn := Button.new()
		btn.text = lbl
		btn.custom_minimum_size = Vector2(0, 42)
		btn.add_theme_font_size_override("font_size", 18)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color.TRANSPARENT
		sb.border_width_bottom = 2 if active else 0
		sb.border_color = Color.WHITE
		sb.content_margin_left = 4
		sb.content_margin_right = 4
		sb.content_margin_bottom = 6
		btn.add_theme_stylebox_override("normal", sb)
		btn.add_theme_stylebox_override("hover", sb)
		btn.add_theme_stylebox_override("pressed", sb)
		btn.add_theme_color_override("font_color", Color.WHITE if active else Color(1, 1, 1, 0.45))
		btn.pressed.connect(func():
			if _menu_tab == tid:
				return
			_menu_tab = tid
			Sfx.play("click")
			_rebuild()
		)
		_tab_row.add_child(btn)


func _build_channels() -> void:
	var cur_id := ChannelManager.current_channel_id
	for ch in ChannelManager.channels:
		var cid := str(ch.get("id", ""))
		var unlocked := Store.has_channel_access(ch)
		var sched: Array = ch.get("schedule", [])
		var still_path := str(sched[sched.size() - 1].get("still", "")) if sched.size() > 0 else ""

		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", UiKit.style_box(
			Color(0.08, 0.08, 0.09, 1.0),
			Color.WHITE if cid == cur_id else Color(1, 1, 1, 0.12),
			14, 0, 0, 1
		))
		card.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW

		var hero := Control.new()
		hero.custom_minimum_size = Vector2(0, 154)
		hero.clip_contents = true
		hero.mouse_filter = Control.MOUSE_FILTER_STOP
		card.add_child(hero)

		var tex := RemoteContent.load_texture(still_path) if still_path != "" else null
		if tex != null:
			var tr := TextureRect.new()
			tr.texture = tex
			tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			tr.self_modulate = Color.WHITE if unlocked else Color(0.38, 0.40, 0.44, 1.0)
			tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			hero.add_child(tr)

		hero.add_child(UiKit.make_scrim(0.90))

		var status_txt := "● LIVE" if unlocked else "LOCKED"
		var status_col := Color("ff2d46") if unlocked else Color(1, 1, 1, 0.65)
		var st := UiKit.mono_label(status_txt, 12, status_col)
		st.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 12)
		st.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		st.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hero.add_child(st)

		var txt_col := VBoxContainer.new()
		txt_col.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE, Control.PRESET_MODE_MINSIZE, 14)
		txt_col.offset_bottom = -12
		txt_col.grow_vertical = Control.GROW_DIRECTION_BEGIN
		txt_col.add_theme_constant_override("separation", 2)
		txt_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hero.add_child(txt_col)
		txt_col.add_child(UiKit.mono_label("%s  %s" % [ch.get("number", ""), ch.get("name", "")], 19, Color.WHITE))
		txt_col.add_child(UiKit.label(str(ch.get("tagline", "")), 14, Color(1, 1, 1, 0.72), false))

		var cid_copy := cid
		hero.gui_input.connect(func(e: InputEvent):
			if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and e.pressed:
				Sfx.play("switch")
				Haptics.play("tap")
				ChannelManager.select_channel(cid_copy)
				_close()
		)
		_content.add_child(card)


func _build_cast() -> void:
	var ch := ChannelManager.current_channel()
	var accent := Color(str(ch.get("theme_color", "#ffffff")))
	var cast_list: Array = ch.get("cast", [])
	for m in cast_list:
		var member: Dictionary = m
		var row_card := PanelContainer.new()
		row_card.add_theme_stylebox_override("panel", UiKit.style_box(Color(0.08, 0.08, 0.095, 1.0), Color(1, 1, 1, 0.10), 14, 12, 10, 1))
		row_card.mouse_filter = Control.MOUSE_FILTER_STOP
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row_card.add_child(row)

		var p_path := str(member.get("portrait", ""))
		if p_path != "" and ResourceLoader.exists(p_path):
			row.add_child(UiKit.thumb_frame(p_path, 74, 74, 37))
		else:
			row.add_child(UiKit.avatar_circle(str(member.get("name", "?")).left(1), Color.WHITE, 74))

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.alignment = BoxContainer.ALIGNMENT_CENTER
		info.add_theme_constant_override("separation", 3)
		info.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(info)
		info.add_child(UiKit.label(str(member.get("name", "")), 19, Color.WHITE, false))
		info.add_child(UiKit.label("%s · %s" % [member.get("role", ""), member.get("location", "")], 14, Color(1, 1, 1, 0.60), false))
		info.add_child(UiKit.label(str(member.get("status", "")), 13, Color(1, 1, 1, 0.42), false))

		var arrow := UiKit.mono_label("›", 24, Color(1, 1, 1, 0.40))
		arrow.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(arrow)

		row_card.gui_input.connect(func(e: InputEvent):
			if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and e.pressed:
				Sfx.play("card")
				open_cast.emit(member, accent)
		)
		_content.add_child(row_card)


func _build_episodes() -> void:
	var ch := ChannelManager.current_channel()
	var cid := str(ch.get("id", ""))
	var sched: Array = ch.get("schedule", [])
	for ep_v in sched:
		var ep: Dictionary = ep_v
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", UiKit.style_box(Color(0.08, 0.08, 0.095, 1.0), Color(1, 1, 1, 0.10), 14, 12, 10, 1))
		card.mouse_filter = Control.MOUSE_FILTER_STOP
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(row)

		row.add_child(UiKit.thumb_frame(str(ep.get("still", "")), 144, 82, 10))
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.alignment = BoxContainer.ALIGNMENT_CENTER
		info.add_theme_constant_override("separation", 4)
		info.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(info)
		info.add_child(UiKit.mono_label("%s  ·  %s" % [ep.get("start_time", ""), str(ep.get("cam_id", "cam_a")).to_upper()], 13, Color(1, 1, 1, 0.55)))
		info.add_child(UiKit.label(str(ep.get("title", "")), 17, Color.WHITE, true))

		var ep_copy := ep
		card.gui_input.connect(func(e: InputEvent):
			if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and e.pressed:
				Sfx.play("switch")
				play_episode.emit(cid, ep_copy)
				_close()
		)
		_content.add_child(card)


func _build_settings() -> void:
	# Access / Subscription
	var plan_row := _setting_row("이용권 상태", "전체 구독 활성" if Store.has_paid_pass() else "무료 체험 (CH.01)")
	var manage_btn := _flat_btn("변경 / 열기", 38, 14, Color.WHITE)
	manage_btn.pressed.connect(func():
		request_paywall.emit({
			"title": "이용권 선택",
			"desc": "원하는 채널이나 전체 패스를 열 수 있습니다.",
			"product_id": "sub_all",
		})
	)
	plan_row.add_child(manage_btn)

	var restore_btn := _wide_btn("구매 복원")
	restore_btn.pressed.connect(func():
		Store.restore()
		toast.emit("구매 내역을 확인 중입니다...", Color.WHITE)
	)
	_content.add_child(restore_btn)

	_add_toggle_row("음성 · 현장음", not Settings.muted, func(on: bool):
		Settings.muted = not on
		Settings.save()
		toast.emit("소리 ON" if on else "음소거", Color.WHITE)
	)
	_add_toggle_row("진동 (햅틱)", Settings.haptics_on, func(on: bool):
		Settings.haptics_on = on
		Settings.save()
		if on:
			Haptics.play("tap")
	)
	_add_toggle_row("자막 표시", Settings.subtitles_on, func(on: bool):
		Settings.subtitles_on = on
		Settings.save()
	)

	# Language row
	var lang_card := PanelContainer.new()
	lang_card.add_theme_stylebox_override("panel", UiKit.style_box(Color(0.08, 0.08, 0.095, 1.0), Color(1, 1, 1, 0.10), 14, 14, 12, 1))
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 8)
	lang_card.add_child(lv)
	lv.add_child(UiKit.label("언어", 16, Color.WHITE, false))
	var lrow := HBoxContainer.new()
	lrow.add_theme_constant_override("separation", 8)
	lv.add_child(lrow)
	for spec in [["ko", "한국어"], ["ja", "日本語"], ["en", "English"]]:
		var code: String = spec[0]
		var name_txt: String = spec[1]
		var active := (Settings.language == code)
		var lb := Button.new()
		lb.text = name_txt
		lb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lb.custom_minimum_size = Vector2(0, 40)
		lb.add_theme_font_size_override("font_size", 15)
		lb.add_theme_stylebox_override("normal", UiKit.style_box(
			Color.WHITE if active else Color(1, 1, 1, 0.06),
			Color.TRANSPARENT, 10, 8, 6, 0
		))
		lb.add_theme_color_override("font_color", Color.BLACK if active else Color(1, 1, 1, 0.72))
		lb.pressed.connect(func():
			Settings.language = code
			Settings.save()
			Sfx.play("click")
			if code != "ko":
				toast.emit("다국어 리소스 준비 중 (한국어 우선 표시)", Color("ffcf6e"))
			_rebuild()
		)
		lrow.add_child(lb)
	_content.add_child(lang_card)

	var sync_btn := _wide_btn("원격 에피소드 업데이트 확인  ·  v%s" % RemoteContent.remote_version)
	sync_btn.pressed.connect(func():
		RemoteContent.sync_now()
		toast.emit("원격 콘텐츠 동기화 확인 중...", Color.WHITE)
	)
	_content.add_child(sync_btn)

	var intro_btn := _wide_btn("인트로 화면 다시 보기")
	intro_btn.pressed.connect(func():
		request_replay_intro.emit()
		_close()
	)
	_content.add_child(intro_btn)

	var note := UiKit.label("본 앱의 모든 인물과 사건은 AI로 생성된 가상의 픽션입니다. · v0.1.0", 13, Color(1, 1, 1, 0.42), true)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_content.add_child(note)


func _setting_row(title: String, sub: String) -> HBoxContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiKit.style_box(Color(0.08, 0.08, 0.095, 1.0), Color(1, 1, 1, 0.10), 14, 14, 12, 1))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	card.add_child(row)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 2)
	col.add_child(UiKit.label(title, 16, Color.WHITE, false))
	col.add_child(UiKit.label(sub, 13, Color(1, 1, 1, 0.55), false))
	row.add_child(col)
	_content.add_child(card)
	return row


func _add_toggle_row(title: String, value: bool, on_change: Callable) -> void:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiKit.style_box(Color(0.08, 0.08, 0.095, 1.0), Color(1, 1, 1, 0.10), 14, 14, 10, 1))
	var row := HBoxContainer.new()
	card.add_child(row)
	var lbl := UiKit.label(title, 17, Color.WHITE, false)
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(lbl)
	var toggle := CheckButton.new()
	toggle.button_pressed = value
	toggle.toggled.connect(func(v: bool):
		Sfx.play("click")
		on_change.call(v)
	)
	row.add_child(toggle)
	_content.add_child(card)


func _flat_btn(text: String, min_h: int, font_size: int, fg: Color) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, min_h)
	b.add_theme_font_size_override("font_size", font_size)
	b.add_theme_stylebox_override("normal", UiKit.style_box(Color(1, 1, 1, 0.10), Color.TRANSPARENT, 999, 14, 4, 0))
	b.add_theme_stylebox_override("hover", UiKit.style_box(Color(1, 1, 1, 0.18), Color.TRANSPARENT, 999, 14, 4, 0))
	b.add_theme_stylebox_override("pressed", UiKit.style_box(Color(1, 1, 1, 0.24), Color.TRANSPARENT, 999, 14, 4, 0))
	b.add_theme_color_override("font_color", fg)
	UiKit.attach_press_fx(b, 0.94)
	return b


func _wide_btn(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 48)
	b.add_theme_font_size_override("font_size", 16)
	b.add_theme_stylebox_override("normal", UiKit.style_box(Color(0.08, 0.08, 0.095, 1.0), Color(1, 1, 1, 0.14), 14, 14, 8, 1))
	b.add_theme_stylebox_override("hover", UiKit.style_box(Color(1, 1, 1, 0.12), Color.WHITE, 14, 14, 8, 1))
	b.add_theme_color_override("font_color", Color.WHITE)
	UiKit.attach_press_fx(b, 0.97)
	return b


func _animate_open() -> void:
	if _closing or not is_instance_valid(_sheet):
		return
	var tw := create_tween().set_parallel(true)
	tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(_dim, "modulate:a", 1.0, 0.20)
	tw.tween_property(_sheet, "offset_top", 0.0, 0.26)
	tw.tween_property(_sheet, "offset_bottom", 0.0, 0.26)


func _on_drag_input(e: InputEvent) -> void:
	if _closing:
		return
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_dragging = true
			_drag_start_y = e.global_position.y
			_drag_offset = _sheet.offset_top
		elif _dragging:
			_dragging = false
			if _sheet.offset_top >= DISMISS_DRAG_PX:
				_close()
			else:
				var tw := create_tween().set_parallel(true)
				tw.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
				tw.tween_property(_sheet, "offset_top", 0.0, 0.18)
				tw.tween_property(_sheet, "offset_bottom", 0.0, 0.18)
				tw.tween_property(_dim, "modulate:a", 1.0, 0.14)
	elif e is InputEventMouseMotion and _dragging:
		var dy := maxf(0.0, _drag_offset + (e.global_position.y - _drag_start_y))
		_sheet.offset_top = dy
		_sheet.offset_bottom = dy
		_dim.modulate.a = clampf(1.0 - (dy / 420.0), 0.25, 1.0)


func _close() -> void:
	if _closing:
		return
	_closing = true
	var target_off := maxf(_sheet.size.y, 1100.0)
	var tw := create_tween().set_parallel(true)
	tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.tween_property(_dim, "modulate:a", 0.0, 0.16)
	tw.tween_property(_sheet, "offset_top", target_off, 0.20)
	tw.tween_property(_sheet, "offset_bottom", target_off, 0.20)
	tw.finished.connect(func():
		dismissed.emit()
		queue_free()
	)
