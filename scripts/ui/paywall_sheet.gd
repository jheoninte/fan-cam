class_name PaywallSheet
extends Control
## Modal bottom-sheet paywall shown when tapping a locked channel or archive pack.

signal dismissed
signal ad_requested(channel_id: String)

const DISMISS_DRAG_PX := 90.0

var _context: Dictionary = {}
var _dim: ColorRect
var _sheet: PanelContainer
var _closing := false
var _dragging := false
var _drag_start_y := 0.0
var _drag_offset := 0.0


func setup(context: Dictionary) -> void:
	_context = context


func _ready() -> void:
	z_index = 110
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_dim = ColorRect.new()
	_dim.color = Color(0, 0, 0, 0.68)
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
	_sheet.anchor_top = 1.0
	_sheet.anchor_bottom = 1.0
	_sheet.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_sheet.add_theme_stylebox_override("panel",
		UiKit.sheet_box(UiKit.SURFACE, UiKit.BORDER_HI, 26, 22, 10, UiKit.safe_bottom() + 20, 1))
	add_child(_sheet)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	_sheet.add_child(box)

	var drag_zone := VBoxContainer.new()
	drag_zone.add_theme_constant_override("separation", 6)
	drag_zone.mouse_filter = Control.MOUSE_FILTER_STOP
	drag_zone.gui_input.connect(_on_drag_input)
	box.add_child(drag_zone)

	drag_zone.add_child(UiKit.grab_handle())

	var title_lbl := UiKit.label(str(_context.get("title", "구독으로 채널 열기")), 25, UiKit.TEXT)
	title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	drag_zone.add_child(title_lbl)

	box.add_child(UiKit.label(str(_context.get("desc", "원하는 이용권을 선택하면 바로 시청할 수 있습니다.")), 18, UiKit.TEXT_DIM))

	var ad_channel := str(_context.get("channel_id", ""))
	if ad_channel != "" and Ads.available():
		var ad_btn := UiKit.button("광고 보고 이 채널 %d분 무료 시청" % (Store.AD_PASS_SECONDS / 60), 54, UiKit.CYAN)
		ad_btn.pressed.connect(func():
			ad_requested.emit(ad_channel)
			_close()
		)
		box.add_child(ad_btn)

	var target_pid := str(_context.get("product_id", ""))
	for p in ChannelManager.products:
		var pid := str(p.get("id", ""))
		if pid == "free":
			continue
		var recommended := (pid == target_pid or (target_pid == "" and pid == "sub_all"))
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel",
			UiKit.style_box(UiKit.CARD_HI if recommended else UiKit.CARD, UiKit.GOLD if recommended else UiKit.BORDER, 14, 14, 12, 2 if recommended else 1))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		card.add_child(row)

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_constant_override("separation", 2)
		info.add_child(UiKit.label(str(p.get("name", "")) + ("  · 추천" if recommended else ""), 20, UiKit.GOLD if recommended else UiKit.TEXT))
		info.add_child(UiKit.label(str(p.get("desc", "")), 16, UiKit.TEXT_DIM))
		row.add_child(info)

		var owned := Store.is_owned(pid)
		var btn := UiKit.button("이용중" if owned else Store.price_label(p), 46, UiKit.GOLD if (recommended and not owned) else Color.TRANSPARENT)
		btn.custom_minimum_size.x = 132
		btn.disabled = owned
		btn.pressed.connect(func():
			Store.buy(pid)
			_close()
		)
		row.add_child(btn)
		box.add_child(card)

	var close_btn := UiKit.button("닫기", 48)
	close_btn.pressed.connect(_close)
	box.add_child(close_btn)

	_sheet.offset_top = 800.0
	_sheet.offset_bottom = 800.0
	call_deferred("_animate_open")


func _animate_open() -> void:
	if _closing or not is_instance_valid(_sheet):
		return
	var tw := create_tween().set_parallel(true)
	tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(_dim, "modulate:a", 1.0, 0.22)
	tw.tween_property(_sheet, "offset_top", 0.0, 0.28)
	tw.tween_property(_sheet, "offset_bottom", 0.0, 0.28)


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
				tw.tween_property(_sheet, "offset_top", 0.0, 0.20)
				tw.tween_property(_sheet, "offset_bottom", 0.0, 0.20)
				tw.tween_property(_dim, "modulate:a", 1.0, 0.16)
	elif e is InputEventMouseMotion and _dragging:
		var dy := maxf(0.0, _drag_offset + (e.global_position.y - _drag_start_y))
		_sheet.offset_top = dy
		_sheet.offset_bottom = dy
		_dim.modulate.a = clampf(1.0 - (dy / 380.0), 0.25, 1.0)


func _close() -> void:
	if _closing:
		return
	_closing = true
	var target_off := maxf(_sheet.size.y, 760.0)
	var tw := create_tween().set_parallel(true)
	tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.tween_property(_dim, "modulate:a", 0.0, 0.18)
	tw.tween_property(_sheet, "offset_top", target_off, 0.20)
	tw.tween_property(_sheet, "offset_bottom", target_off, 0.20)
	tw.finished.connect(func():
		dismissed.emit()
		queue_free()
	)
