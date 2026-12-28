class_name WatchScreen
extends ScreenBase
## Primary LIVE viewing screen:
## Edge-to-edge 16:9 LivePlayer + Channel pills + Live Character Status chips + Cam pills + segmented Chat / Timeline / Cast sub-tabs.

var _player: LivePlayer
var _channel_bar: HBoxContainer
var _cast_strip: HBoxContainer
var _cam_bar: HBoxContainer
var _subtab_bar: HBoxContainer
var _lower_section: VBoxContainer
var _tab_content: VBoxContainer
var _active_tab := "chat"

var _is_archive_mode := false
var _active_clip: Dictionary = {}
var _shown_chat_indices := {}
var _chat_list: VBoxContainer
var _clip_channel := ""
var _watched := 0.0  # seconds of the current clip actually on screen


func _ready() -> void:
	var root := VBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 0)
	add_child(root)

	_player = LivePlayer.new()
	_player.clip_finished.connect(_on_clip_finished)
	_player.time_tick.connect(_on_player_tick)
	_player.swipe_channel.connect(_on_swipe_channel)
	_player.fullscreen_toggled.connect(_on_fullscreen_toggled)
	_player.live_return_requested.connect(_return_to_live)
	root.add_child(_player)

	_lower_section = VBoxContainer.new()
	_lower_section.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_lower_section.add_theme_constant_override("separation", 0)
	root.add_child(_lower_section)

	# Anchored streaming control dock directly below the player
	var dock := PanelContainer.new()
	var dock_sb := StyleBoxFlat.new()
	dock_sb.bg_color = UiKit.SURFACE
	dock_sb.border_color = UiKit.BORDER
	dock_sb.border_width_bottom = 1
	dock_sb.content_margin_left = 0
	dock_sb.content_margin_right = 0
	dock_sb.content_margin_top = 10
	dock_sb.content_margin_bottom = 10
	dock.add_theme_stylebox_override("panel", dock_sb)
	_lower_section.add_child(dock)

	var dock_box := VBoxContainer.new()
	dock_box.add_theme_constant_override("separation", 8)
	dock.add_child(dock_box)

	var ch_scroll := TouchScroll.new()
	ch_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	ch_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	ch_scroll.custom_minimum_size = Vector2(0, 42)
	dock_box.add_child(ch_scroll)

	_channel_bar = HBoxContainer.new()
	_channel_bar.add_theme_constant_override("separation", 8)
	var ch_inner := MarginContainer.new()
	ch_inner.add_theme_constant_override("margin_left", 16)
	ch_inner.add_theme_constant_override("margin_right", 16)
	ch_inner.add_child(_channel_bar)
	ch_scroll.add_child(ch_inner)

	var cast_scroll := TouchScroll.new()
	cast_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	cast_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	cast_scroll.custom_minimum_size = Vector2(0, 38)
	dock_box.add_child(cast_scroll)

	_cast_strip = HBoxContainer.new()
	_cast_strip.add_theme_constant_override("separation", 8)
	var cast_inner := MarginContainer.new()
	cast_inner.add_theme_constant_override("margin_left", 16)
	cast_inner.add_theme_constant_override("margin_right", 16)
	cast_inner.add_child(_cast_strip)
	cast_scroll.add_child(cast_inner)

	var cam_pad := MarginContainer.new()
	cam_pad.add_theme_constant_override("margin_left", 16)
	cam_pad.add_theme_constant_override("margin_right", 16)
	dock_box.add_child(cam_pad)

	_cam_bar = HBoxContainer.new()
	_cam_bar.add_theme_constant_override("separation", 8)
	cam_pad.add_child(_cam_bar)

	# iOS-style segmented sub-tab control
	var tab_pad := MarginContainer.new()
	tab_pad.add_theme_constant_override("margin_left", 16)
	tab_pad.add_theme_constant_override("margin_right", 16)
	tab_pad.add_theme_constant_override("margin_top", 2)
	dock_box.add_child(tab_pad)

	var seg_track := PanelContainer.new()
	seg_track.add_theme_stylebox_override("panel", UiKit.style_box(UiKit.BG, UiKit.BORDER, 14, 4, 4, 1))
	tab_pad.add_child(seg_track)

	_subtab_bar = HBoxContainer.new()
	_subtab_bar.add_theme_constant_override("separation", 4)
	seg_track.add_child(_subtab_bar)

	var body_scroll := TouchScroll.new()
	body_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_lower_section.add_child(body_scroll)

	var body_margin := MarginContainer.new()
	body_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_margin.add_theme_constant_override("margin_left", 16)
	body_margin.add_theme_constant_override("margin_right", 16)
	body_margin.add_theme_constant_override("margin_top", 12)
	body_margin.add_theme_constant_override("margin_bottom", 22)
	body_scroll.add_child(body_margin)

	_tab_content = VBoxContainer.new()
	_tab_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_content.add_theme_constant_override("separation", 10)
	body_margin.add_child(_tab_content)

	Store.entitlements_changed.connect(_rebuild_channel_bar)
	_rebuild_channel_bar()
	_rebuild_subtabs()
	_tune_current_live(true)


func play_external_archive(channel_id: String, ep: Dictionary) -> void:
	ChannelManager.select_channel(channel_id, str(ep.get("cam_id", "")))
	_rebuild_channel_bar()
	_play_archive_episode(ep)


func _open_cast_detail(member: Dictionary) -> void:
	var ch := ChannelManager.current_channel()
	var accent := Color(str(ch.get("theme_color", "#4fd1e8")))
	var sheet := CastDetailSheet.new()
	sheet.setup(member, accent)
	Analytics.log_event("cast_open", {"channel": ch.get("id", ""), "member": str(member.get("portrait", "")).get_file().get_basename()})
	sheet.watch_camera.connect(func(target_cam: String):
		Sfx.play("switch")
		ChannelManager.select_camera(target_cam)
		_rebuild_cast_strip()
		_rebuild_cam_bar()
		_tune_current_live(true)
	)
	get_tree().root.add_child(sheet)


func _on_fullscreen_toggled(is_full: bool) -> void:
	_lower_section.visible = not is_full
	_player.size_flags_vertical = Control.SIZE_EXPAND_FILL if is_full else Control.SIZE_FILL


func _on_swipe_channel(direction: int) -> void:
	var list := ChannelManager.channels
	if list.is_empty():
		return
	var cur_idx := 0
	for i in list.size():
		if str(list[i].get("id", "")) == ChannelManager.current_channel_id:
			cur_idx = i
			break
	var next_idx := (cur_idx + direction + list.size()) % list.size()
	_on_select_channel(list[next_idx])


func _rebuild_channel_bar() -> void:
	for c in _channel_bar.get_children():
		c.queue_free()
	for ch in ChannelManager.channels:
		var cid := str(ch.get("id", ""))
		var unlocked := Store.has_channel_access(ch)
		var is_cur := cid == ChannelManager.current_channel_id
		var accent := Color(str(ch.get("theme_color", "#4fd1e8")))
		var text := "%s%s %s" % ["" if unlocked else "🔒 ", ch.get("number", ""), ch.get("name", "")]
		var b := UiKit.pill_button(text, is_cur, accent, 38, 15)
		b.pressed.connect(func(): _on_select_channel(ch))
		_channel_bar.add_child(b)
	_rebuild_cast_strip()
	_rebuild_cam_bar()


func _rebuild_cast_strip() -> void:
	for c in _cast_strip.get_children():
		c.queue_free()
	var ch := ChannelManager.current_channel()
	var accent := Color(str(ch.get("theme_color", "#4fd1e8")))
	for member in ch.get("cast", []):
		var mname := str(member.get("name", "?")).split(" ")[0]
		var cam_id := str(member.get("cam_id", ""))
		var status := str(member.get("status", ""))
		var active := (cam_id != "" and cam_id == ChannelManager.current_cam_id)
		var label_txt := "● %s" % mname if cam_id != "" else mname
		if status != "":
			label_txt += " · " + status
		var b := UiKit.pill_button(label_txt, active, accent if cam_id != "" else UiKit.TEXT_MUTE, 34, 14)
		var m_copy: Dictionary = member
		b.pressed.connect(func():
			var target_cam := str(m_copy.get("cam_id", ""))
			if target_cam != "":
				Sfx.play("switch")
				ChannelManager.select_camera(target_cam)
				_rebuild_cast_strip()
				_rebuild_cam_bar()
				_tune_current_live(true)
			else:
				_open_cast_detail(m_copy)
		)
		_cast_strip.add_child(b)


func _rebuild_cam_bar() -> void:
	for c in _cam_bar.get_children():
		c.queue_free()
	var ch := ChannelManager.current_channel()
	var accent := Color(str(ch.get("theme_color", "#4fd1e8")))
	for cam in ch.get("cameras", []):
		var cam_id := str(cam.get("id", ""))
		var is_cur := cam_id == ChannelManager.current_cam_id
		var b := UiKit.pill_button("%s · %s" % [cam.get("label", ""), cam.get("name", "")], is_cur, accent, 32, 14)
		b.pressed.connect(func():
			Sfx.play("switch")
			ChannelManager.select_camera(cam_id)
			_rebuild_cast_strip()
			_rebuild_cam_bar()
			_tune_current_live(true)
		)
		_cam_bar.add_child(b)


func _rebuild_subtabs() -> void:
	for c in _subtab_bar.get_children():
		c.queue_free()
	var ch := ChannelManager.current_channel()
	var accent := Color(str(ch.get("theme_color", "#4fd1e8")))
	for t in [["chat", "실시간 채팅"], ["timeline", "오늘의 사건"], ["cast", "출연진 도감"]]:
		var tid: String = t[0]
		var active := _active_tab == tid
		var b := Button.new()
		b.text = t[1]
		b.custom_minimum_size = Vector2(0, 38)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 15)
		if active:
			var sb := UiKit.elevated_box(Color(accent, 0.22), accent, 10, 10, 6, 1, 6)
			sb.shadow_color = Color(accent, 0.20)
			b.add_theme_stylebox_override("normal", sb)
			b.add_theme_stylebox_override("hover", sb)
			b.add_theme_stylebox_override("pressed", sb)
			b.add_theme_color_override("font_color", Color.WHITE)
		else:
			var empty_sb := UiKit.style_box(Color.TRANSPARENT, Color.TRANSPARENT, 10, 10, 6, 0)
			b.add_theme_stylebox_override("normal", empty_sb)
			b.add_theme_stylebox_override("hover", UiKit.style_box(Color(UiKit.CARD_HI, 0.55), Color.TRANSPARENT, 10, 10, 6, 0))
			b.add_theme_stylebox_override("pressed", UiKit.style_box(Color(UiKit.CARD_HI, 0.8), Color.TRANSPARENT, 10, 10, 6, 0))
			b.add_theme_color_override("font_color", UiKit.TEXT_DIM)
		UiKit.attach_press_fx(b, 0.96)
		b.pressed.connect(func():
			Sfx.play("click")
			Haptics.play("tap")
			_active_tab = tid
			_rebuild_subtabs()
			_rebuild_tab()
		)
		_subtab_bar.add_child(b)


func _on_select_channel(ch: Dictionary) -> void:
	if not Store.has_channel_access(ch):
		request_paywall.emit({
			"title": "%s %s 구독 필요" % [ch.get("number", ""), ch.get("name", "")],
			"desc": str(ch.get("tagline", "")),
			"product_id": str(ch.get("product_id", "sub_all")),
			"channel_id": str(ch.get("id", "")),
		})
		return
	Sfx.play("switch")
	ChannelManager.select_channel(str(ch.get("id", "")))
	_rebuild_channel_bar()
	_rebuild_subtabs()
	_tune_current_live(true)


func _process(delta: float) -> void:
	_watched += delta


func _exit_tree() -> void:
	_log_watch(false)


## One event per clip, with how long it was on screen.
func _log_watch(completed: bool) -> void:
	if not _active_clip.is_empty() and _watched >= 1.0:
		Analytics.log_event("clip_watch", {
			"channel": _clip_channel,
			"clip": _active_clip.get("id", ""),
			"mode": "replay" if _is_archive_mode else "live",
			"seconds": int(_watched),
			"completed": completed,
		})
	_watched = 0.0


func _tune_current_live(trigger_static: bool) -> void:
	_log_watch(false)
	_is_archive_mode = false
	_leave_locked_channel()
	var ch := ChannelManager.current_channel()
	_clip_channel = ChannelManager.current_channel_id
	var cam := ChannelManager.current_camera()
	var state := ChannelManager.resolve_live_state(ChannelManager.current_channel_id, ChannelManager.current_cam_id)
	_active_clip = state.get("clip", {})
	var next_ep: Dictionary = state.get("next_episode", {})
	_shown_chat_indices.clear()
	_player.play_clip(ch, cam, _active_clip, float(state.get("offset", 0.0)), false, trigger_static, next_ep)
	_rebuild_tab()


## Free viewing or a subscription may have ended while the channel was open.
func _leave_locked_channel() -> void:
	if Store.has_channel_access(ChannelManager.current_channel()):
		return
	for ch in ChannelManager.channels:
		if Store.has_channel_access(ch):
			ChannelManager.select_channel(str(ch.get("id", "")))
			_rebuild_channel_bar()
			_rebuild_subtabs()
			show_toast("구독이 필요한 채널이라 무료 채널로 이동했습니다.", UiKit.GOLD)
			return


func _play_archive_episode(ep: Dictionary) -> void:
	_log_watch(false)
	_is_archive_mode = true
	_clip_channel = ChannelManager.current_channel_id
	var ch := ChannelManager.current_channel()
	var cam := ChannelManager.current_camera()
	var ep_cam_id := str(ep.get("cam_id", ""))
	for c in ch.get("cameras", []):
		if str(c.get("id", "")) == ep_cam_id:
			cam = c
			break
	_active_clip = ep
	_shown_chat_indices.clear()
	_player.play_clip(ch, cam, ep, 0.0, true, true, {})
	_active_tab = "chat"
	_rebuild_subtabs()
	_rebuild_tab()


func _return_to_live() -> void:
	_tune_current_live(true)


func _on_clip_finished() -> void:
	_log_watch(true)
	if not _is_archive_mode:
		_tune_current_live(true)
		return
	_active_clip = {}  # Already logged; the ad must not count as watching.
	_player.set_process(false)  # Hold the last frame while an ad may be up.
	Ads.show_interstitial(func() -> void:
		if not is_inside_tree():
			return
		_player.set_process(true)
		show_toast("다시보기 종료 · LIVE 방송으로 복귀합니다.", UiKit.CYAN)
		_tune_current_live(true)
	)


func _on_player_tick(pos: float) -> void:
	if _active_tab != "chat" or _chat_list == null:
		return
	var chats: Array = _active_clip.get("chat", [])
	for i in chats.size():
		if _shown_chat_indices.has(i):
			continue
		if pos >= float(chats[i].get("at", 0.0)):
			_shown_chat_indices[i] = true
			_append_chat_line(str(chats[i].get("user", "시청자")), str(chats[i].get("text", "")), true)


func _episode_thumb_path(ep: Dictionary) -> String:
	var still_path := str(ep.get("still", ""))
	if still_path != "":
		return still_path
	var stills: Array = ep.get("stills", [])
	if not stills.is_empty():
		return str(stills[0].get("path", ""))
	return ""


func _rebuild_tab() -> void:
	for c in _tab_content.get_children():
		c.queue_free()
	_chat_list = null
	var ch := ChannelManager.current_channel()
	var accent := Color(str(ch.get("theme_color", "#4fd1e8")))

	if _active_tab == "chat":
		var hint := UiKit.label("AI 가상 시청자 채팅 · 출연진 도감에서 인물 사진과 비밀을 먼저 확인해 보세요.", 14, UiKit.TEXT_MUTE)
		_tab_content.add_child(hint)
		var choice: Dictionary = _active_clip.get("choice", {})
		if not choice.is_empty():
			_build_choice_card(_tab_content, _active_clip, choice, accent)
		_chat_list = VBoxContainer.new()
		_chat_list.add_theme_constant_override("separation", 8)
		_tab_content.add_child(_chat_list)
		if _active_clip.get("chat", []).is_empty():
			_append_chat_line("현장 로그", str(_active_clip.get("desc", "조용히 일상이 흐르고 있습니다.")), false)
		else:
			_shown_chat_indices.clear()
	elif _active_tab == "timeline":
		for ep in ch.get("schedule", []):
			var status := ChannelManager.episode_status(ep)
			var card := PanelContainer.new()
			var card_border := accent if status == "on_air" else UiKit.BORDER
			card.add_theme_stylebox_override("panel", UiKit.elevated_box(UiKit.CARD, card_border, 16, 12, 12, 1, 8))
			var box := VBoxContainer.new()
			box.add_theme_constant_override("separation", 10)
			card.add_child(box)

			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 12)
			box.add_child(row)

			var thumb := UiKit.thumb_frame(_episode_thumb_path(ep), 112, 66, 10)
			thumb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(thumb)

			var info := VBoxContainer.new()
			info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			info.add_theme_constant_override("separation", 5)
			row.add_child(info)

			var top := HBoxContainer.new()
			top.add_theme_constant_override("separation", 6)
			info.add_child(top)
			top.add_child(UiKit.mono_label(str(ep.get("start_time", "")), 16, accent))
			var badge_bg := UiKit.LIVE if status == "on_air" else (UiKit.CARD_HI if status == "past" else Color("1c2638"))
			var badge_txt := "● ON AIR" if status == "on_air" else ("다시보기" if status == "past" else "방송 예정")
			top.add_child(UiKit.pill_badge(badge_txt, badge_bg, Color.WHITE, 12))
			if not ChannelManager.clue_for_episode(str(ep.get("id", ""))).is_empty():
				top.add_child(UiKit.pill_badge("단서 해금", UiKit.GOLD, Color("07090d"), 11))
			elif not ep.get("choice", {}).is_empty():
				top.add_child(UiKit.pill_badge("관찰 선택", Color(accent, 0.22), accent.lightened(0.2), 11))

			info.add_child(UiKit.label(str(ep.get("title", "")), 19, UiKit.TEXT))
			box.add_child(UiKit.label(str(ep.get("desc", "")), 15, UiKit.TEXT_DIM))

			var play_btn := UiKit.button("이 장면 시청", 42, accent if status == "on_air" else Color.TRANSPARENT)
			var ep_copy: Dictionary = ep
			play_btn.pressed.connect(func(): _play_archive_episode(ep_copy))
			box.add_child(play_btn)
			_tab_content.add_child(card)
	elif _active_tab == "cast":
		var guide := UiKit.label("카드를 눌러 상세 설정 · 관계도 · 사진 갤러리를 확인하세요.", 14, UiKit.TEXT_MUTE)
		_tab_content.add_child(guide)
		for member in ch.get("cast", []):
			var m_copy: Dictionary = member
			var cam_id := str(member.get("cam_id", ""))
			var card := PanelContainer.new()
			card.add_theme_stylebox_override("panel", UiKit.elevated_box(UiKit.CARD, accent if cam_id != "" else UiKit.BORDER, 16, 12, 12, 1, 8))
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 12)
			card.add_child(row)

			# Rounded portrait thumbnail (or fallback avatar circle)
			var portrait_path := str(member.get("portrait", ""))
			if portrait_path != "" and ResourceLoader.exists(portrait_path):
				var frame := PanelContainer.new()
				frame.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
				frame.custom_minimum_size = Vector2(82, 108)
				frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				frame.add_theme_stylebox_override("panel", UiKit.style_box(UiKit.BG, accent if cam_id != "" else UiKit.BORDER, 12, 0, 0, 1))
				var tex := TextureRect.new()
				tex.texture = load(portrait_path)
				tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
				tex.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
				frame.add_child(tex)
				row.add_child(frame)
			else:
				row.add_child(UiKit.avatar_circle(str(member.get("name", "?")).left(1), accent if cam_id != "" else UiKit.TEXT_MUTE, 60))

			var info := VBoxContainer.new()
			info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			info.add_theme_constant_override("separation", 5)
			var mname := str(member.get("name", "?"))
			var clue_cnt := ChannelManager.clues_for_cast(mname).size()

			var header := HBoxContainer.new()
			header.add_theme_constant_override("separation", 6)
			header.add_child(UiKit.label(mname, 20, UiKit.TEXT, false))
			var role_lbl := UiKit.label(str(member.get("role", "")), 14, UiKit.TEXT_DIM, false)
			role_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			header.add_child(role_lbl)
			if clue_cnt > 0:
				header.add_child(UiKit.pill_badge("단서 %d" % clue_cnt, UiKit.GOLD, Color("07090d"), 11))
			info.add_child(header)

			var status_pill := UiKit.pill_badge(
				"현재: %s · %s" % [member.get("location", "외출"), member.get("status", "")],
				Color(accent, 0.16) if cam_id != "" else Color(UiKit.GOLD, 0.14),
				accent.lightened(0.2) if cam_id != "" else UiKit.GOLD,
				12
			)
			status_pill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			info.add_child(status_pill)

			info.add_child(UiKit.label(str(member.get("note", "")), 15, UiKit.TEXT_DIM))
			var open_btn := UiKit.button("프로필 · 갤러리 보기", 38, Color.TRANSPARENT)
			open_btn.pressed.connect(func(): _open_cast_detail(m_copy))
			info.add_child(open_btn)
			row.add_child(info)
			_tab_content.add_child(card)


func _append_chat_line(user: String, text: String, animate: bool = false) -> void:
	if _chat_list == null:
		return
	var ch := ChannelManager.current_channel()
	var accent := Color(str(ch.get("theme_color", "#4fd1e8")))
	var is_system := (user == "현장 로그")
	var row := PanelContainer.new()
	var bg := Color(UiKit.SURFACE, 0.95) if is_system else Color(UiKit.CARD, 0.92)
	var border := Color(accent, 0.25) if is_system else Color(1, 1, 1, 0.05)
	row.add_theme_stylebox_override("panel", UiKit.style_box(bg, border, 12, 12, 8, 1))
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	row.add_child(box)

	var u_lbl := UiKit.mono_label(user, 14, UiKit.GOLD if is_system else accent.lightened(0.18))
	u_lbl.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	box.add_child(u_lbl)

	var m_lbl := UiKit.label(text, 16, UiKit.TEXT if not is_system else UiKit.TEXT_DIM)
	m_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(m_lbl)

	_chat_list.add_child(row)
	if animate:
		row.modulate.a = 0.0
		var tw := row.create_tween()
		tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(row, "modulate:a", 1.0, 0.18)


func _build_choice_card(parent: Control, ep: Dictionary, choice: Dictionary, accent: Color) -> void:
	var ep_id := str(ep.get("id", ""))
	var existing := ChannelManager.clue_for_episode(ep_id)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiKit.elevated_box(Color("1c1610"), UiKit.GOLD, 16, 16, 14, 1, 10))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 9)
	card.add_child(box)

	if not existing.is_empty():
		var head := HBoxContainer.new()
		head.add_theme_constant_override("separation", 8)
		var done_badge := UiKit.pill_badge("✓ 단서 해금됨", UiKit.GOLD, Color("07090d"), 12)
		done_badge.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		head.add_child(done_badge)
		var clue_title := UiKit.label(str(existing.get("title", "")), 16, UiKit.GOLD)
		clue_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(clue_title)
		box.add_child(head)
		box.add_child(UiKit.label(str(existing.get("text", "")), 15, UiKit.TEXT))
		var reopen_btn := UiKit.button("다른 시점도 확인하기", 40, Color.TRANSPARENT)
		reopen_btn.pressed.connect(func():
			for opt in choice.get("options", []):
				if str(opt.get("clue_id", "")) != str(existing.get("clue_id", "")):
					_apply_observation_choice(ep, opt)
					break
		)
		box.add_child(reopen_btn)
	else:
		var badge := UiKit.pill_badge("다음 관찰 선택", UiKit.GOLD, Color("07090d"), 12)
		badge.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		box.add_child(badge)
		box.add_child(UiKit.label(str(choice.get("prompt", "어느 쪽을 더 가까이 관찰할까요?")), 17, UiKit.TEXT))
		for opt in choice.get("options", []):
			var opt_copy: Dictionary = opt
			var b := UiKit.button("▸ " + str(opt.get("label", "")), 44, accent)
			b.pressed.connect(func(): _apply_observation_choice(ep, opt_copy))
			box.add_child(b)
	parent.add_child(card)


func _apply_observation_choice(ep: Dictionary, opt: Dictionary) -> void:
	var clue_id := str(opt.get("clue_id", ""))
	var is_new_clue := not ChannelManager.has_clue(clue_id)
	Sfx.play("shutter")
	if is_new_clue:
		Sfx.play("stinger")
	Haptics.play("static")
	if _player != null and _player.has_method("trigger_shutter_flash"):
		_player.trigger_shutter_flash()
	var clue_info := {
		"clue_id": clue_id,
		"ep_id": str(ep.get("id", "")),
		"choice_id": str(opt.get("id", "")),
		"target_cast": str(opt.get("target_cast", "")),
		"title": str(opt.get("clue_title", "")),
		"text": str(opt.get("clue_text", "")),
		"image": str(opt.get("focus_still", "")),
	}
	ChannelManager.unlock_clue(clue_id, clue_info)
	Analytics.log_event("observation_choice", {
		"channel": ChannelManager.current_channel_id,
		"clip": str(ep.get("id", "")),
		"choice": str(opt.get("id", "")),
	})

	var focus_still := str(opt.get("focus_still", ""))
	if focus_still != "" and RemoteContent.resolve_local_or_res(focus_still) != "":
		var focus_clip := ep.duplicate(true)
		focus_clip["still"] = focus_still
		focus_clip["stills"] = [{"path": focus_still, "at": 0.0, "zoom": 1.12}]
		focus_clip["audio"] = ""
		focus_clip["duration"] = 14.0
		focus_clip["subtitles"] = [{"at": 0.2, "end": 12.0, "text": str(opt.get("clue_text", ""))}]
		_active_clip = focus_clip
		var ch := ChannelManager.current_channel()
		var cam := ChannelManager.current_camera()
		_player.play_clip(ch, cam, focus_clip, 0.0, true, true, {})

	_rebuild_tab()
	for r in opt.get("chat_reactions", []):
		_append_chat_line(str(r.get("user", "시청자")), str(r.get("text", "")), true)
	show_toast("비밀 단서 해금: %s" % str(opt.get("clue_title", "")), UiKit.GOLD)
