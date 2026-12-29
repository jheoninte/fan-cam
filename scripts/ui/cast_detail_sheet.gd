class_name CastDetailSheet
extends Control
## Rich Character Dossier & Photo Gallery modal bottom sheet (realistic-fantasy edition).

signal dismissed
signal watch_camera(cam_id: String)

const DISMISS_DRAG_PX := 96.0

var _member: Dictionary = {}
var _accent := UiKit.CYAN
var _gallery: Array = []
var _idx := 0

var _photo: TextureRect
var _caption: Label
var _counter: Label

var _dim: ColorRect
var _sheet: PanelContainer
var _rest_y := 0.0
var _closing := false
var _dragging := false
var _drag_start_y := 0.0
var _drag_offset := 0.0


func setup(member: Dictionary, accent: Color) -> void:
	_member = member
	_accent = accent
	_gallery = []
	for g in member.get("gallery", []):
		if typeof(g) == TYPE_DICTIONARY and ResourceLoader.exists(str(g.get("path", ""))):
			_gallery.append(g)
	if _gallery.is_empty():
		var p := str(member.get("portrait", ""))
		if p != "" and ResourceLoader.exists(p):
			_gallery.append({"path": p, "caption": "공식 프로필"})


func _ready() -> void:
	z_index = 115
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_dim = ColorRect.new()
	_dim.color = Color(0, 0, 0, 0.78)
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
	_sheet.anchor_top = 0.06
	_sheet.anchor_bottom = 1.0
	_sheet.add_theme_stylebox_override("panel",
		UiKit.sheet_box(UiKit.SURFACE, Color(_accent, 0.45), 26, 18, 10, UiKit.safe_bottom() + 16, 1))
	add_child(_sheet)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 10)
	_sheet.add_child(outer)

	# Drag-to-dismiss top area (grab handle + title bar)
	var drag_zone := VBoxContainer.new()
	drag_zone.add_theme_constant_override("separation", 4)
	drag_zone.mouse_filter = Control.MOUSE_FILTER_STOP
	drag_zone.gui_input.connect(_on_drag_input)
	outer.add_child(drag_zone)

	drag_zone.add_child(UiKit.grab_handle())

	# Top bar
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	hdr.mouse_filter = Control.MOUSE_FILTER_PASS
	drag_zone.add_child(hdr)
	var title := UiKit.label(str(_member.get("name", "")), 24, UiKit.TEXT, false)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hdr.add_child(title)
	var close_x := UiKit.pill_button("닫기", false, _accent, 42, 16)
	close_x.pressed.connect(_close)
	hdr.add_child(close_x)

	# Scrollable body
	var scroll := TouchScroll.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(scroll)

	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 11)
	scroll.add_child(body)

	# Gallery card
	if not _gallery.is_empty():
		var gal_panel := PanelContainer.new()
		gal_panel.add_theme_stylebox_override("panel", UiKit.style_box(UiKit.BG, UiKit.BORDER, 16, 0, 0, 1))
		gal_panel.custom_minimum_size = Vector2(0, 440)
		body.add_child(gal_panel)

		var gal_box := Control.new()
		gal_box.clip_contents = true
		gal_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		gal_panel.add_child(gal_box)

		_photo = TextureRect.new()
		_photo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_photo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		gal_box.add_child(_photo)

		var cap_bar := PanelContainer.new()
		cap_bar.anchor_left = 0.0
		cap_bar.anchor_right = 1.0
		cap_bar.anchor_top = 1.0
		cap_bar.anchor_bottom = 1.0
		cap_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
		cap_bar.add_theme_stylebox_override("panel", UiKit.style_box(Color(0, 0, 0, 0.72), Color.TRANSPARENT, 0, 12, 8, 0))
		gal_box.add_child(cap_bar)

		var cap_row := HBoxContainer.new()
		cap_row.add_theme_constant_override("separation", 8)
		cap_bar.add_child(cap_row)
		_caption = UiKit.label("", 15, Color.WHITE, false)
		_caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cap_row.add_child(_caption)
		_counter = UiKit.mono_label("", 15, _accent)
		cap_row.add_child(_counter)

		if _gallery.size() > 1:
			var nav_row := HBoxContainer.new()
			nav_row.add_theme_constant_override("separation", 8)
			body.add_child(nav_row)
			var prev_b := UiKit.button("← 이전 사진", 48)
			prev_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			prev_b.pressed.connect(func():
				_idx = (_idx - 1 + _gallery.size()) % _gallery.size()
				_render_gallery()
			)
			var next_b := UiKit.button("다음 사진 →", 48)
			next_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			next_b.pressed.connect(func():
				_idx = (_idx + 1) % _gallery.size()
				_render_gallery()
			)
			nav_row.add_child(prev_b)
			nav_row.add_child(next_b)

	# Status + Role badges
	var meta_row := HFlowContainer.new()
	meta_row.add_theme_constant_override("h_separation", 8)
	meta_row.add_theme_constant_override("v_separation", 6)
	body.add_child(meta_row)
	var cam_id := str(_member.get("cam_id", ""))
	meta_row.add_child(UiKit.pill_badge(
		"● %s · %s" % [_member.get("location", ""), _member.get("status", "")],
		_accent if cam_id != "" else UiKit.CARD_HI,
		Color("07090d") if cam_id != "" else UiKit.GOLD,
		15
	))
	meta_row.add_child(UiKit.pill_badge(str(_member.get("role", "")), UiKit.CARD_HI, UiKit.TEXT, 15))

	# Hashtags
	var tags: Array = _member.get("tags", [])
	if not tags.is_empty():
		var tag_row := HFlowContainer.new()
		tag_row.add_theme_constant_override("h_separation", 6)
		tag_row.add_theme_constant_override("v_separation", 6)
		body.add_child(tag_row)
		for t in tags:
			tag_row.add_child(UiKit.pill_badge("#" + str(t), Color(_accent, 0.14), _accent.lightened(0.25), 14))

	# Structured Dossier Sections
	var role_detail := str(_member.get("role_detail", ""))
	if role_detail != "":
		_add_card(body, "직업 · 이중생활", role_detail, _accent)

	var appearance := str(_member.get("appearance", ""))
	if appearance != "":
		_add_card(body, "외모 · 분위기", appearance, _accent)

	var personality := str(_member.get("personality", ""))
	if personality != "":
		_add_card(body, "성격", personality, _accent)

	var traits: Array = _member.get("traits", [])
	if not traits.is_empty():
		var lines := PackedStringArray()
		for tr in traits:
			lines.append("• " + str(tr))
		_add_card(body, "특성 · 버릇", "\n".join(lines), _accent)

	var bio := str(_member.get("bio", _member.get("note", "")))
	if bio != "":
		_add_card(body, "인물 설명", bio, _accent)

	# Observation hook (highlighted gold card)
	var hook := str(_member.get("watch_hook", ""))
	if hook != "":
		var hook_card := PanelContainer.new()
		hook_card.add_theme_stylebox_override("panel", UiKit.style_box(Color("1c1610"), UiKit.GOLD, 14, 14, 12, 1))
		var hb := VBoxContainer.new()
		hb.add_theme_constant_override("separation", 5)
		hook_card.add_child(hb)
		hb.add_child(UiKit.label("관찰 포인트 · 숨겨진 면", 15, UiKit.GOLD))
		hb.add_child(UiKit.label(hook, 17, UiKit.TEXT))
		body.add_child(hook_card)

	# Relationships
	var rels: Array = _member.get("relationships", [])
	if not rels.is_empty():
		var rel_card := PanelContainer.new()
		rel_card.add_theme_stylebox_override("panel", UiKit.style_box(UiKit.CARD, UiKit.BORDER, 14, 14, 12, 1))
		var rb := VBoxContainer.new()
		rb.add_theme_constant_override("separation", 6)
		rel_card.add_child(rb)
		rb.add_child(UiKit.label("다른 주민과의 관계", 15, _accent))
		for r in rels:
			rb.add_child(UiKit.label("• %s — %s" % [r.get("name", ""), r.get("desc", "")], 16, UiKit.TEXT_DIM))
		body.add_child(rel_card)

	# Unlocked secret clues from viewer observation choices
	var unlocked: Array = ChannelManager.clues_for_cast(str(_member.get("name", "")))
	if not unlocked.is_empty():
		var clue_card := PanelContainer.new()
		clue_card.add_theme_stylebox_override("panel", UiKit.style_box(Color("0e1b24"), _accent, 14, 14, 12, 1))
		var cb := VBoxContainer.new()
		cb.add_theme_constant_override("separation", 6)
		clue_card.add_child(cb)
		cb.add_child(UiKit.label("해금된 비밀 단서 (%d)" % unlocked.size(), 15, _accent))
		for c in unlocked:
			cb.add_child(UiKit.label("• %s" % str(c.get("title", "")), 16, UiKit.GOLD))
			cb.add_child(UiKit.label(str(c.get("text", "")), 15, UiKit.TEXT))
		body.add_child(clue_card)

	# Primary action button
	if cam_id != "":
		var watch_b := UiKit.button("%s에서 지금 관찰하기" % str(_member.get("location", "카메라")), 56, _accent)
		watch_b.pressed.connect(func():
			watch_camera.emit(cam_id)
			_close()
		)
		outer.add_child(watch_b)
	else:
		var away_b := UiKit.button("현재 외출 중 (%s)" % str(_member.get("location", "외부")), 54)
		away_b.disabled = true
		outer.add_child(away_b)

	_render_gallery()
	_sheet.offset_top = 1280.0
	_sheet.offset_bottom = 1280.0
	call_deferred("_animate_open")


func _animate_open() -> void:
	if _closing or not is_instance_valid(_sheet):
		return
	var tw := create_tween().set_parallel(true)
	tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(_dim, "modulate:a", 1.0, 0.22)
	tw.tween_property(_sheet, "offset_top", 0.0, 0.28)
	tw.tween_property(_sheet, "offset_bottom", 0.0, 0.28)
	_rest_y = 0.0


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
				tw.tween_property(_sheet, "offset_top", _rest_y, 0.20)
				tw.tween_property(_sheet, "offset_bottom", _rest_y, 0.20)
				tw.tween_property(_dim, "modulate:a", 1.0, 0.16)
	elif e is InputEventMouseMotion and _dragging:
		var dy := maxf(0.0, _drag_offset + (e.global_position.y - _drag_start_y))
		_sheet.offset_top = dy
		_sheet.offset_bottom = dy
		_dim.modulate.a = clampf(1.0 - (dy / 480.0), 0.25, 1.0)


func _add_card(parent: Control, heading: String, content: String, accent: Color) -> void:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiKit.style_box(UiKit.CARD, UiKit.BORDER, 14, 14, 12, 1))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 5)
	card.add_child(box)
	box.add_child(UiKit.label(heading, 15, accent))
	box.add_child(UiKit.label(content, 17, UiKit.TEXT))
	parent.add_child(card)


func _render_gallery() -> void:
	if _gallery.is_empty():
		return
	var item: Dictionary = _gallery[_idx]
	_photo.texture = load(str(item.get("path", "")))
	_caption.text = str(item.get("caption", ""))
	_counter.text = "%d / %d" % [_idx + 1, _gallery.size()]


func _close() -> void:
	if _closing:
		return
	_closing = true
	var target_off := maxf(_sheet.size.y, 1280.0)
	var tw := create_tween().set_parallel(true)
	tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.tween_property(_dim, "modulate:a", 0.0, 0.18)
	tw.tween_property(_sheet, "offset_top", target_off, 0.20)
	tw.tween_property(_sheet, "offset_bottom", target_off, 0.20)
	tw.finished.connect(func():
		dismissed.emit()
		queue_free()
	)
