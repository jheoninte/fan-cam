class_name PaywallSheet
extends Control
## Modal bottom-sheet paywall shown when tapping a locked channel or archive pack.

signal dismissed
signal ad_requested(channel_id: String)

var _context: Dictionary = {}


func setup(context: Dictionary) -> void:
	_context = context


func _ready() -> void:
	z_index = 110
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.68)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed:
			_close()
	)
	add_child(dim)

	var sheet := PanelContainer.new()
	sheet.anchor_left = 0.0
	sheet.anchor_right = 1.0
	sheet.anchor_top = 1.0
	sheet.anchor_bottom = 1.0
	sheet.grow_vertical = Control.GROW_DIRECTION_BEGIN
	sheet.add_theme_stylebox_override("panel", UiKit.style_box(UiKit.SURFACE, UiKit.BORDER_HI, 24, 22, 22, 1))
	add_child(sheet)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	sheet.add_child(box)

	var handle := ColorRect.new()
	handle.color = UiKit.BORDER_HI
	handle.custom_minimum_size = Vector2(56, 5)
	handle.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(handle)

	box.add_child(UiKit.label(str(_context.get("title", "구독으로 채널 열기")), 25, UiKit.TEXT))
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


func _close() -> void:
	dismissed.emit()
	queue_free()
