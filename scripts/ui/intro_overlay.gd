class_name IntroOverlay
extends Control
## First-run cinematic prologue & 3-step How-To-Play onboarding overlay.

signal finished

const TOTAL_STEPS := 3
const TEASER_STILL := "res://assets/stills/ch01/ep03_yui_bouquet.jpg"

var _step := 0
var _body_slot: Control
var _dots_box: HBoxContainer
var _next_btn: Button
var _back_btn: Button
var _skip_btn: Button
var _live_dot: ColorRect
var _bg_tex: TextureRect


func _ready() -> void:
	z_index = 140
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	# Base dark backdrop + atmospheric noir still
	var base_bg := ColorRect.new()
	base_bg.color = Color("05070b")
	base_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	base_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(base_bg)

	_bg_tex = TextureRect.new()
	_bg_tex.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_bg_tex.modulate = Color(1, 1, 1, 0.24)
	_bg_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(TEASER_STILL):
		_bg_tex.texture = load(TEASER_STILL)
	add_child(_bg_tex)

	var scrim := UiKit.make_scrim(0.96)
	add_child(scrim)

	var top_tint := ColorRect.new()
	top_tint.color = Color(0.02, 0.03, 0.05, 0.52)
	top_tint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	top_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top_tint)

	var shell := MarginContainer.new()
	shell.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shell.add_theme_constant_override("margin_left", 24)
	shell.add_theme_constant_override("margin_right", 24)
	shell.add_theme_constant_override("margin_top", UiKit.safe_top() + 18)
	shell.add_theme_constant_override("margin_bottom", maxi(UiKit.safe_bottom(), 18) + 12)
	add_child(shell)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 18)
	shell.add_child(col)

	# Top bar: live signal + skip
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	col.add_child(top)

	_live_dot = ColorRect.new()
	_live_dot.color = UiKit.LIVE
	_live_dot.custom_minimum_size = Vector2(10, 10)
	_live_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(_live_dot)

	var sig_lbl := UiKit.mono_label("PARALLEL TV · SIGNAL CONNECTED", 15, UiKit.TEXT_DIM)
	sig_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(sig_lbl)

	_skip_btn = Button.new()
	_skip_btn.text = "건너뛰기"
	_skip_btn.custom_minimum_size = Vector2(88, 38)
	_skip_btn.add_theme_font_size_override("font_size", 15)
	_skip_btn.add_theme_stylebox_override("normal", UiKit.style_box(Color(1, 1, 1, 0.08), Color(1, 1, 1, 0.14), 999, 14, 5, 1))
	_skip_btn.add_theme_stylebox_override("hover", UiKit.style_box(Color(1, 1, 1, 0.14), Color(1, 1, 1, 0.24), 999, 14, 5, 1))
	_skip_btn.add_theme_stylebox_override("pressed", UiKit.style_box(Color(1, 1, 1, 0.20), UiKit.CYAN, 999, 14, 5, 1))
	_skip_btn.add_theme_color_override("font_color", UiKit.TEXT)
	UiKit.attach_press_fx(_skip_btn, 0.94)
	_skip_btn.pressed.connect(func():
		Sfx.play("click")
		Haptics.play("tap")
		_finish_intro()
	)
	top.add_child(_skip_btn)

	# Middle animated step slot
	_body_slot = Control.new()
	_body_slot.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(_body_slot)

	# Dots indicator
	_dots_box = HBoxContainer.new()
	_dots_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_dots_box.add_theme_constant_override("separation", 8)
	col.add_child(_dots_box)

	# Bottom navigation buttons
	var nav := HBoxContainer.new()
	nav.add_theme_constant_override("separation", 12)
	col.add_child(nav)

	_back_btn = UiKit.button("이전", 58, Color.TRANSPARENT)
	_back_btn.custom_minimum_size.x = 120
	_back_btn.pressed.connect(func():
		if _step > 0:
			_go_step(_step - 1)
	)
	nav.add_child(_back_btn)

	_next_btn = UiKit.button("다음", 58, UiKit.CYAN)
	_next_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_next_btn.pressed.connect(func():
		if _step < TOTAL_STEPS - 1:
			_go_step(_step + 1)
		else:
			_finish_intro()
	)
	nav.add_child(_next_btn)

	# Subtle fade-in on open
	modulate.a = 0.0
	var tw := create_tween()
	tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "modulate:a", 1.0, 0.28)

	_render_step(false)


func _process(_delta: float) -> void:
	if _live_dot != null:
		_live_dot.modulate.a = 0.4 + 0.6 * (0.5 + 0.5 * sin(Time.get_ticks_msec() / 320.0))


func _go_step(next_step: int) -> void:
	_step = clampi(next_step, 0, TOTAL_STEPS - 1)
	_render_step(true)


func _render_step(animate: bool) -> void:
	for c in _body_slot.get_children():
		c.queue_free()

	var page := VBoxContainer.new()
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page.alignment = BoxContainer.ALIGNMENT_CENTER
	page.add_theme_constant_override("separation", 18)
	_body_slot.add_child(page)
	# Wrapped labels report a huge height until they get a width, and a plain
	# Control never shrinks the page back, which pushed the text off screen.
	page.minimum_size_changed.connect(func(): page.set_deferred("size", _body_slot.size))

	match _step:
		0:
			_build_prologue_step(page)
		1:
			_build_howto_step(page)
		2:
			_build_ready_step(page)

	# Update background opacity subtly per step
	if _bg_tex != null:
		var target_a := 0.30 if _step == 0 else (0.14 if _step == 1 else 0.20)
		var btw := _bg_tex.create_tween()
		btw.tween_property(_bg_tex, "modulate:a", target_a, 0.28)

	# Update dots
	for c in _dots_box.get_children():
		c.queue_free()
	for i in TOTAL_STEPS:
		var dot := Panel.new()
		var active := (i == _step)
		dot.custom_minimum_size = Vector2(28 if active else 9, 9)
		var sb := StyleBoxFlat.new()
		sb.bg_color = UiKit.CYAN if active else Color(UiKit.TEXT_MUTE, 0.48)
		sb.set_corner_radius_all(999)
		dot.add_theme_stylebox_override("panel", sb)
		_dots_box.add_child(dot)

	_back_btn.visible = (_step > 0)
	_skip_btn.visible = (_step < TOTAL_STEPS - 1)
	_next_btn.text = "LIVE 접속 시작" if _step == TOTAL_STEPS - 1 else "다음"

	if animate:
		page.modulate.a = 0.0
		page.position.y = 18.0
		var tw := page.create_tween()
		tw.set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(page, "modulate:a", 1.0, 0.22)
		tw.tween_property(page, "position:y", 0.0, 0.24)


func _build_prologue_step(page: VBoxContainer) -> void:
	page.add_child(UiKit.pill_badge("PROLOGUE · LIVE OBSERVATION", Color(UiKit.LIVE, 0.22), UiKit.LIVE.lightened(0.25), 14))

	var title := UiKit.label("카메라가 켜진 순간,\n아무도 완벽하지 않았다.", 34, Color.WHITE)
	page.add_child(title)

	var body := UiKit.label(
		"도쿄 하우스, 비밀 호텔 402호, 프라이빗 아일랜드,\n아파트 302호, 그리고 회원제 VIP 라운지.\n\n같은 밤, 서로 다른 5개의 공간에서 벌어지는 이중생활과 거짓말이\n지금 당신의 화면으로 실시간 송출됩니다.",
		19, Color(0.88, 0.91, 0.96, 0.90)
	)
	page.add_child(body)

	var tag_card := PanelContainer.new()
	tag_card.add_theme_stylebox_override("panel", UiKit.elevated_box(Color(UiKit.SURFACE, 0.88), Color(UiKit.CYAN, 0.4), 16, 18, 14, 1, 10))
	var tag_row := HBoxContainer.new()
	tag_row.add_theme_constant_override("separation", 12)
	tag_card.add_child(tag_row)
	tag_row.add_child(UiKit.pill_badge("5개 채널", UiKit.CYAN, Color("07090d"), 14))
	var tag_txt := UiKit.label("24시간 실시간 편성 · 한국어 음성 드라마", 17, UiKit.TEXT)
	tag_txt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tag_row.add_child(tag_txt)
	page.add_child(tag_card)


func _build_howto_step(page: VBoxContainer) -> void:
	page.add_child(UiKit.pill_badge("HOW TO PLAY", Color(UiKit.CYAN, 0.20), UiKit.CYAN, 14))
	page.add_child(UiKit.label("이 앱을 즐기는\n3가지 방법", 32, Color.WHITE))

	var steps := [
		["01", "채널 & 카메라 전환", "상단 채널 칩을 누르거나 화면을 좌우로 밀어 5개 공간과 각 카메라 시점을 자유롭게 넘나드세요.", UiKit.CYAN],
		["02", "원탭 관찰 선택 · 단서 해금", "사건이 터지는 순간 '다음 관찰 선택' 카드가 열립니다. 확대할 대상을 고르면 비밀 단서가 영구 기록됩니다.", UiKit.GOLD],
		["03", "단서 연결 보드 & 히든 피날레", "단서 6개 이상을 모으면 [아카이브] 탭에서 채널을 가로지르는 연결 보드와 히든 엔딩이 개방됩니다.", UiKit.LIVE],
	]

	for item in steps:
		var card := PanelContainer.new()
		var accent: Color = item[3]
		card.add_theme_stylebox_override("panel", UiKit.elevated_box(Color(UiKit.CARD, 0.94), Color(accent, 0.45), 18, 18, 16, 1, 10))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		card.add_child(row)

		var num := UiKit.mono_label(str(item[0]), 22, accent)
		num.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		row.add_child(num)

		var txt := VBoxContainer.new()
		txt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		txt.add_theme_constant_override("separation", 5)
		txt.add_child(UiKit.label(str(item[1]), 20, Color.WHITE))
		txt.add_child(UiKit.label(str(item[2]), 16, UiKit.TEXT_DIM))
		row.add_child(txt)
		page.add_child(card)


func _build_ready_step(page: VBoxContainer) -> void:
	page.add_child(UiKit.pill_badge("READY TO WATCH", Color(UiKit.GOLD, 0.22), UiKit.GOLD, 14))
	page.add_child(UiKit.label("접속 준비가\n완료되었습니다", 32, Color.WHITE))

	var notice := PanelContainer.new()
	notice.add_theme_stylebox_override("panel", UiKit.elevated_box(Color(UiKit.SURFACE, 0.92), UiKit.BORDER_HI, 18, 20, 18, 1, 12))
	var nb := VBoxContainer.new()
	nb.add_theme_constant_override("separation", 10)
	notice.add_child(nb)
	nb.add_child(UiKit.mono_label("AI FICTION NOTICE", 13, UiKit.CYAN))
	nb.add_child(UiKit.label(str(ChannelManager.manifest.get("disclaimer", "본 앱의 모든 채널·인물·대화·이미지는 AI로 제작된 가상의 픽션 드라마입니다.")), 17, UiKit.TEXT_DIM))
	page.add_child(notice)

	var tip := UiKit.label("• 하단 [설정] 탭에서 음성·햅틱·자막·언어 설정과 이 가이드 다시 보기를 언제든 이용할 수 있습니다.", 16, UiKit.TEXT_DIM)
	page.add_child(tip)


func _finish_intro() -> void:
	Settings.mark_intro_seen()
	Sfx.play("switch")
	Haptics.play("tap")
	var tw := create_tween()
	tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.tween_property(self, "modulate:a", 0.0, 0.22)
	tw.tween_callback(func():
		finished.emit()
		queue_free()
	)
