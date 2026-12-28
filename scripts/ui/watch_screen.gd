class_name WatchScreen
extends ScreenBase
## Primary LIVE viewing screen:
## Edge-to-edge 16:9 LivePlayer + channel/cam pill strips + Chat / Timeline / Cast sub-tabs.

var _player: LivePlayer
var _channel_bar: HBoxContainer
var _cam_bar: HBoxContainer
var _subtab_bar: HBoxContainer
var _lower_section: VBoxContainer
var _tab_content: VBoxContainer
var _active_tab := "chat"

var _is_archive_mode := false
var _active_clip: Dictionary = {}
var _shown_chat_indices := {}
var _chat_list: VBoxContainer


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
	_lower_section.add_theme_constant_override("separation", 10)
	root.add_child(_lower_section)

	var ch_pad := MarginContainer.new()
	ch_pad.add_theme_constant_override("margin_top", 10)
	_lower_section.add_child(ch_pad)

	var ch_scroll := ScrollContainer.new()
	ch_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	ch_scroll.custom_minimum_size = Vector2(0, 48)
	ch_pad.add_child(ch_scroll)

	_channel_bar = HBoxContainer.new()
	_channel_bar.add_theme_constant_override("separation", 8)
	var ch_inner := MarginContainer.new()
	ch_inner.add_theme_constant_override("margin_left", 16)
	ch_inner.add_theme_constant_override("margin_right", 16)
	ch_inner.add_child(_channel_bar)
	ch_scroll.add_child(ch_inner)

	var cam_pad := MarginContainer.new()
	cam_pad.add_theme_constant_override("margin_left", 16)
	cam_pad.add_theme_constant_override("margin_right", 16)
	_lower_section.add_child(cam_pad)

	_cam_bar = HBoxContainer.new()
	_cam_bar.add_theme_constant_override("separation", 8)
	cam_pad.add_child(_cam_bar)

	var tab_pad := MarginContainer.new()
	tab_pad.add_theme_constant_override("margin_left", 16)
	tab_pad.add_theme_constant_override("margin_right", 16)
	_lower_section.add_child(tab_pad)

	_subtab_bar = HBoxContainer.new()
	_subtab_bar.add_theme_constant_override("separation", 8)
	tab_pad.add_child(_subtab_bar)

	var body_scroll := ScrollContainer.new()
	body_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_lower_section.add_child(body_scroll)

	var body_margin := MarginContainer.new()
	body_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_margin.add_theme_constant_override("margin_left", 16)
	body_margin.add_theme_constant_override("margin_right", 16)
	body_margin.add_theme_constant_override("margin_bottom", 18)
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
		var b := UiKit.pill_button(text, is_cur, accent, 44, 17)
		b.pressed.connect(func(): _on_select_channel(ch))
		_channel_bar.add_child(b)
	_rebuild_cam_bar()


func _rebuild_cam_bar() -> void:
	for c in _cam_bar.get_children():
		c.queue_free()
	var ch := ChannelManager.current_channel()
	var accent := Color(str(ch.get("theme_color", "#4fd1e8")))
	for cam in ch.get("cameras", []):
		var cam_id := str(cam.get("id", ""))
		var is_cur := cam_id == ChannelManager.current_cam_id
		var b := UiKit.pill_button("%s · %s" % [cam.get("label", ""), cam.get("name", "")], is_cur, accent, 36, 15)
		b.pressed.connect(func():
			Sfx.play("switch")
			ChannelManager.select_camera(cam_id)
			_rebuild_cam_bar()
			_tune_current_live(true)
		)
		_cam_bar.add_child(b)


func _rebuild_subtabs() -> void:
	for c in _subtab_bar.get_children():
		c.queue_free()
	var ch := ChannelManager.current_channel()
	var accent := Color(str(ch.get("theme_color", "#4fd1e8")))
	for t in [["chat", "실시간 채팅"], ["timeline", "오늘의 사건"], ["cast", "출연진"]]:
		var tid: String = t[0]
		var b := UiKit.pill_button(t[1], _active_tab == tid, accent, 44, 17)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func():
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
		})
		return
	Sfx.play("switch")
	ChannelManager.select_channel(str(ch.get("id", "")))
	_rebuild_channel_bar()
	_rebuild_subtabs()
	_tune_current_live(true)


func _tune_current_live(trigger_static: bool) -> void:
	_is_archive_mode = false
	var ch := ChannelManager.current_channel()
	var cam := ChannelManager.current_camera()
	var state := ChannelManager.resolve_live_state(ChannelManager.current_channel_id, ChannelManager.current_cam_id)
	_active_clip = state.get("clip", {})
	var next_ep: Dictionary = state.get("next_episode", {})
	_shown_chat_indices.clear()
	_player.play_clip(ch, cam, _active_clip, float(state.get("offset", 0.0)), false, trigger_static, next_ep)
	_rebuild_tab()


func _play_archive_episode(ep: Dictionary) -> void:
	_is_archive_mode = true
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
	if _is_archive_mode:
		show_toast("다시보기 종료 · LIVE 방송으로 복귀합니다.", UiKit.CYAN)
	_tune_current_live(true)


func _on_player_tick(pos: float) -> void:
	if _active_tab != "chat" or _chat_list == null:
		return
	var chats: Array = _active_clip.get("chat", [])
	for i in chats.size():
		if _shown_chat_indices.has(i):
			continue
		if pos >= float(chats[i].get("at", 0.0)):
			_shown_chat_indices[i] = true
			_append_chat_line(str(chats[i].get("user", "시청자")), str(chats[i].get("text", "")))


func _rebuild_tab() -> void:
	for c in _tab_content.get_children():
		c.queue_free()
	_chat_list = null
	var ch := ChannelManager.current_channel()
	var accent := Color(str(ch.get("theme_color", "#4fd1e8")))

	if _active_tab == "chat":
		var hint := UiKit.label("AI 가상 시청자 채팅 · 에피소드 재생 시 타임코드에 맞춰 자동 표시됩니다.", 16, UiKit.TEXT_MUTE)
		_tab_content.add_child(hint)
		_chat_list = VBoxContainer.new()
		_chat_list.add_theme_constant_override("separation", 6)
		_tab_content.add_child(_chat_list)
		if _active_clip.get("chat", []).is_empty():
			_append_chat_line("편성 안내", "지금은 조용한 대기 루프 송출 중입니다. 영상을 좌우로 밀어 채널을 바꾸거나 [오늘의 사건]에서 주요 장면을 다시 볼 수 있습니다.")
		else:
			_shown_chat_indices.clear()
	elif _active_tab == "timeline":
		for ep in ch.get("schedule", []):
			var status := ChannelManager.episode_status(ep)
			var card := PanelContainer.new()
			card.add_theme_stylebox_override("panel", UiKit.style_box(UiKit.CARD, accent if status == "on_air" else UiKit.BORDER, 14, 14, 12, 1))
			var box := VBoxContainer.new()
			box.add_theme_constant_override("separation", 6)
			card.add_child(box)

			var top := HBoxContainer.new()
			top.add_theme_constant_override("separation", 8)
			box.add_child(top)
			top.add_child(UiKit.mono_label(str(ep.get("start_time", "")), 18, accent))
			var badge_bg := UiKit.LIVE if status == "on_air" else (UiKit.CARD_HI if status == "past" else Color("1c2638"))
			var badge_txt := "● ON AIR" if status == "on_air" else ("다시보기" if status == "past" else "방송 예정")
			top.add_child(UiKit.pill_badge(badge_txt, badge_bg, Color.WHITE, 13))

			box.add_child(UiKit.label(str(ep.get("title", "")), 21, UiKit.TEXT))
			box.add_child(UiKit.label(str(ep.get("desc", "")), 17, UiKit.TEXT_DIM))
			var play_btn := UiKit.button("이 장면 시청", 44, accent if status == "on_air" else Color.TRANSPARENT)
			var ep_copy: Dictionary = ep
			play_btn.pressed.connect(func(): _play_archive_episode(ep_copy))
			box.add_child(play_btn)
			_tab_content.add_child(card)
	elif _active_tab == "cast":
		for member in ch.get("cast", []):
			var card := PanelContainer.new()
			card.add_theme_stylebox_override("panel", UiKit.style_box(UiKit.CARD, UiKit.BORDER, 14, 14, 12, 1))
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 14)
			card.add_child(row)

			var mname := str(member.get("name", "?"))
			row.add_child(UiKit.avatar_circle(mname.left(1), accent, 52))

			var info := VBoxContainer.new()
			info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			info.add_theme_constant_override("separation", 3)
			info.add_child(UiKit.label("%s  ·  %s" % [mname, member.get("role", "")], 19, UiKit.TEXT))
			info.add_child(UiKit.label(str(member.get("note", "")), 16, UiKit.TEXT_DIM))
			row.add_child(info)
			_tab_content.add_child(card)


func _append_chat_line(user: String, text: String) -> void:
	if _chat_list == null:
		return
	var row := PanelContainer.new()
	row.add_theme_stylebox_override("panel", UiKit.style_box(UiKit.CARD, Color.TRANSPARENT, 10, 12, 8, 0))
	var l := UiKit.label("%s   %s" % [user, text], 18, UiKit.TEXT)
	row.add_child(l)
	_chat_list.add_child(row)
