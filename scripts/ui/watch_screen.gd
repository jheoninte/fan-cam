class_name WatchScreen
extends ScreenBase
## Main passive-observation screen:
## Top bar + 16:9 LivePlayer + Channel/Cam switcher + Live Chat / Timeline / Cast tabs.

var _player: LivePlayer
var _channel_bar: HBoxContainer
var _cam_bar: HBoxContainer
var _tab_content: VBoxContainer
var _live_return_btn: Button
var _active_tab := "chat"  # "chat", "timeline", "cast"

var _is_archive_mode := false
var _active_clip: Dictionary = {}
var _shown_chat_indices := {}
var _chat_list: VBoxContainer


func _ready() -> void:
	var root := VBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 10)
	add_child(root)

	# Safe-area spacer
	var top_pad := Control.new()
	top_pad.custom_minimum_size = Vector2(0, UiKit.safe_top())
	root.add_child(top_pad)

	# Header bar
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 10)
	var hdr_margin := MarginContainer.new()
	hdr_margin.add_theme_constant_override("margin_left", 18)
	hdr_margin.add_theme_constant_override("margin_right", 18)
	hdr_margin.add_child(hdr)
	root.add_child(hdr_margin)

	var brand := UiKit.mono_label("PARALLEL TV", 26, UiKit.CYAN)
	brand.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(brand)

	_live_return_btn = UiKit.button("● LIVE 복귀", 48, UiKit.ALERT)
	_live_return_btn.custom_minimum_size.x = 150
	_live_return_btn.visible = false
	_live_return_btn.pressed.connect(_return_to_live)
	hdr.add_child(_live_return_btn)

	var guide_btn := UiKit.button("편성표 / 구독", 48)
	guide_btn.custom_minimum_size.x = 175
	guide_btn.pressed.connect(func(): navigate.emit("guide"))
	hdr.add_child(guide_btn)

	# 16:9 Broadcast Player
	_player = LivePlayer.new()
	_player.clip_finished.connect(_on_clip_finished)
	_player.time_tick.connect(_on_player_tick)
	root.add_child(_player)

	# Channel Switcher Strip (CH.01 ~ CH.05)
	var ch_scroll := ScrollContainer.new()
	ch_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	ch_scroll.custom_minimum_size = Vector2(0, 62)
	root.add_child(ch_scroll)

	_channel_bar = HBoxContainer.new()
	_channel_bar.add_theme_constant_override("separation", 8)
	var ch_pad := MarginContainer.new()
	ch_pad.add_theme_constant_override("margin_left", 16)
	ch_pad.add_theme_constant_override("margin_right", 16)
	ch_pad.add_child(_channel_bar)
	ch_scroll.add_child(ch_pad)

	# Camera Angle Strip
	_cam_bar = HBoxContainer.new()
	_cam_bar.add_theme_constant_override("separation", 8)
	var cam_pad := MarginContainer.new()
	cam_pad.add_theme_constant_override("margin_left", 16)
	cam_pad.add_theme_constant_override("margin_right", 16)
	cam_pad.add_child(_cam_bar)
	root.add_child(cam_pad)

	# Bottom Tabs (Chat / Timeline / Cast)
	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 8)
	var tab_pad := MarginContainer.new()
	tab_pad.add_theme_constant_override("margin_left", 16)
	tab_pad.add_theme_constant_override("margin_right", 16)
	tab_pad.add_child(tab_row)
	root.add_child(tab_pad)

	for t in [["chat", "가상 시청자 채팅"], ["timeline", "오늘의 사건"], ["cast", "출연진"]]:
		var b := UiKit.button(t[1], 52)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var tid: String = t[0]
		b.pressed.connect(func():
			_active_tab = tid
			_rebuild_tab()
		)
		tab_row.add_child(b)

	# Scrollable Tab Body
	var body_scroll := ScrollContainer.new()
	body_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(body_scroll)

	var body_margin := MarginContainer.new()
	body_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_margin.add_theme_constant_override("margin_left", 16)
	body_margin.add_theme_constant_override("margin_right", 16)
	body_margin.add_theme_constant_override("margin_bottom", 24)
	body_scroll.add_child(body_margin)

	_tab_content = VBoxContainer.new()
	_tab_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_content.add_theme_constant_override("separation", 10)
	body_margin.add_child(_tab_content)

	Store.entitlements_changed.connect(_rebuild_channel_bar)
	_rebuild_channel_bar()
	_tune_current_live(true)


func _rebuild_channel_bar() -> void:
	for c in _channel_bar.get_children():
		c.queue_free()
	for ch in ChannelManager.channels:
		var cid := str(ch.get("id", ""))
		var unlocked := Store.has_channel_access(ch)
		var is_cur := cid == ChannelManager.current_channel_id
		var prefix := "" if unlocked else "🔒 "
		var accent := Color(str(ch.get("theme_color", "#5fd8e6"))) if is_cur else Color.TRANSPARENT
		var b := UiKit.button("%s%s %s" % [prefix, ch.get("number", ""), ch.get("name", "")], 52, accent)
		b.pressed.connect(func(): _on_select_channel(ch))
		_channel_bar.add_child(b)
	_rebuild_cam_bar()


func _rebuild_cam_bar() -> void:
	for c in _cam_bar.get_children():
		c.queue_free()
	var ch := ChannelManager.current_channel()
	for cam in ch.get("cameras", []):
		var cam_id := str(cam.get("id", ""))
		var is_cur := cam_id == ChannelManager.current_cam_id
		var accent := Color(str(ch.get("theme_color", "#5fd8e6"))) if is_cur else Color.TRANSPARENT
		var b := UiKit.button("%s · %s" % [cam.get("label", ""), cam.get("name", "")], 44, accent)
		b.pressed.connect(func():
			Sfx.play("switch")
			ChannelManager.select_camera(cam_id)
			_rebuild_cam_bar()
			_tune_current_live(true)
		)
		_cam_bar.add_child(b)


func _on_select_channel(ch: Dictionary) -> void:
	if not Store.has_channel_access(ch):
		show_toast("%s %s 채널은 구독이 필요합니다. 편성표에서 이용권을 확인하세요." % [ch.get("number", ""), ch.get("name", "")], UiKit.GOLD)
		navigate.emit("guide")
		return
	Sfx.play("switch")
	ChannelManager.select_channel(str(ch.get("id", "")))
	_rebuild_channel_bar()
	_tune_current_live(true)


func _tune_current_live(trigger_static: bool) -> void:
	_is_archive_mode = false
	_live_return_btn.visible = false
	var ch := ChannelManager.current_channel()
	var cam := ChannelManager.current_camera()
	var state := ChannelManager.resolve_live_state(ChannelManager.current_channel_id, ChannelManager.current_cam_id)
	_active_clip = state.get("clip", {})
	_shown_chat_indices.clear()
	_player.play_clip(ch, cam, _active_clip, float(state.get("offset", 0.0)), false, trigger_static)
	_rebuild_tab()


func _play_archive_episode(ep: Dictionary) -> void:
	_is_archive_mode = true
	_live_return_btn.visible = true
	var ch := ChannelManager.current_channel()
	var cam := ChannelManager.current_camera()
	var ep_cam_id := str(ep.get("cam_id", ""))
	for c in ch.get("cameras", []):
		if str(c.get("id", "")) == ep_cam_id:
			cam = c
			break
	_active_clip = ep
	_shown_chat_indices.clear()
	_player.play_clip(ch, cam, ep, 0.0, true, true)
	_active_tab = "chat"
	_rebuild_tab()


func _return_to_live() -> void:
	_tune_current_live(true)


func _on_clip_finished() -> void:
	if _is_archive_mode:
		show_toast("아카이브 재생이 끝났습니다. LIVE 방송으로 복귀합니다.", UiKit.CYAN)
		_tune_current_live(true)
	else:
		_tune_current_live(false)


func _on_player_tick(pos: float) -> void:
	if _active_tab != "chat" or _chat_list == null:
		return
	var chats: Array = _active_clip.get("chat", [])
	for i in chats.size():
		if _shown_chat_indices.has(i):
			continue
		if pos >= float(chats[i].get("at", 0.0)):
			_shown_chat_indices[i] = true
			_append_chat_line(str(chats[i].get("user", "viewer")), str(chats[i].get("text", "")))


func _rebuild_tab() -> void:
	for c in _tab_content.get_children():
		c.queue_free()
	_chat_list = null
	var ch := ChannelManager.current_channel()

	if _active_tab == "chat":
		var info := UiKit.label("AI 시뮬레이션 시청자 채팅 · 에피소드 재생 시 자동 표시됩니다.", 18, UiKit.TEXT_DIM)
		_tab_content.add_child(info)
		_chat_list = VBoxContainer.new()
		_chat_list.add_theme_constant_override("separation", 6)
		_tab_content.add_child(_chat_list)
		if _active_clip.get("chat", []).is_empty():
			_append_chat_line("SYSTEM", "현재 대기 루프 송출 중입니다. [오늘의 사건] 탭에서 주요 에피소드를 바로 재생해 보세요.")
		else:
			_shown_chat_indices.clear()
	elif _active_tab == "timeline":
		for ep in ch.get("schedule", []):
			var status := ChannelManager.episode_status(ep)
			var badge := "● ON AIR" if status == "on_air" else ("▶ 다시보기" if status == "past" else "⏱ 예정")
			var card := PanelContainer.new()
			var box := VBoxContainer.new()
			box.add_theme_constant_override("separation", 6)
			card.add_child(box)
			box.add_child(UiKit.mono_label("%s  [%s]" % [ep.get("start_time", ""), badge], 19, UiKit.CYAN if status == "on_air" else UiKit.GOLD))
			box.add_child(UiKit.label(str(ep.get("title", "")), 23, UiKit.TEXT))
			box.add_child(UiKit.label(str(ep.get("desc", "")), 19, UiKit.TEXT_DIM))
			var play_btn := UiKit.button("이 장면 바로 시청 (프로토타입 리플레이)", 48)
			var ep_copy: Dictionary = ep
			play_btn.pressed.connect(func(): _play_archive_episode(ep_copy))
			box.add_child(play_btn)
			_tab_content.add_child(card)
	elif _active_tab == "cast":
		for member in ch.get("cast", []):
			var card := PanelContainer.new()
			var box := VBoxContainer.new()
			box.add_theme_constant_override("separation", 4)
			card.add_child(box)
			box.add_child(UiKit.label("%s · %s" % [member.get("name", ""), member.get("role", "")], 22, UiKit.CYAN))
			box.add_child(UiKit.label(str(member.get("note", "")), 19, UiKit.TEXT_DIM))
			_tab_content.add_child(card)


func _append_chat_line(user: String, text: String) -> void:
	if _chat_list == null:
		return
	var row := PanelContainer.new()
	row.add_theme_stylebox_override("panel", UiKit.panel_box(UiKit.EDGE, Color("101820"), 6, 10))
	var l := UiKit.label("[%s]  %s" % [user, text], 20, UiKit.TEXT)
	row.add_child(l)
	_chat_list.add_child(row)
