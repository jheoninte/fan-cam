class_name TouchScroll
extends ScrollContainer
## Native mobile-style drag-anywhere scroll container with inertia and hidden scrollbars.
## Works with both mouse dragging (macOS testing) and touch (iOS/Android).

const DRAG_THRESHOLD := 10.0
const FRICTION := 5.5
const MAX_VELOCITY := 3600.0

var _pressing := false
var _dragging := false
var _start_pos := Vector2.ZERO
var _last_pos := Vector2.ZERO
var _last_time := 0.0
var _vel := Vector2.ZERO
var _active_button: BaseButton = null


func _init() -> void:
	follow_focus = false
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	mouse_filter = Control.MOUSE_FILTER_PASS


func _ready() -> void:
	# Always hide clunky desktop scrollbars on enabled axes.
	if horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_AUTO or horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_SHOW_ALWAYS:
		horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	if vertical_scroll_mode == ScrollContainer.SCROLL_MODE_AUTO or vertical_scroll_mode == ScrollContainer.SCROLL_MODE_SHOW_ALWAYS:
		vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	var vbar := get_v_scroll_bar()
	if vbar != null:
		vbar.visible = false
		vbar.modulate.a = 0.0
		vbar.custom_minimum_size = Vector2.ZERO
	var hbar := get_h_scroll_bar()
	if hbar != null:
		hbar.visible = false
		hbar.modulate.a = 0.0
		hbar.custom_minimum_size = Vector2.ZERO


func _can_scroll_h() -> bool:
	return horizontal_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED


func _can_scroll_v() -> bool:
	return vertical_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED


func _is_point_on_me(pos: Vector2) -> bool:
	if not is_visible_in_tree():
		return false
	if not get_global_rect().has_point(pos):
		return false
	var vp := get_viewport()
	if vp == null:
		return false
	var hovered := vp.gui_get_hovered_control()
	if hovered != null and hovered != self and not is_ancestor_of(hovered):
		return false
	return true


func _find_button_under() -> BaseButton:
	var vp := get_viewport()
	if vp == null:
		return null
	var hovered := vp.gui_get_hovered_control()
	var n: Node = hovered
	while n != null and n != self:
		if n is BaseButton:
			return n as BaseButton
		n = n.get_parent()
	return null


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return

	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var pos: Vector2 = event.position
		if event.pressed:
			if _is_point_on_me(pos):
				_pressing = true
				_dragging = false
				_start_pos = pos
				_last_pos = pos
				_last_time = Time.get_ticks_msec() / 1000.0
				_vel = Vector2.ZERO
				_active_button = _find_button_under()
		else:
			if _pressing or _dragging:
				var was_dragging := _dragging
				_pressing = false
				_dragging = false
				_active_button = null
				if was_dragging:
					get_viewport().set_input_as_handled()

	elif event is InputEventMouseMotion and _pressing:
		var pos: Vector2 = event.position
		var now := Time.get_ticks_msec() / 1000.0
		var dt := maxf(now - _last_time, 0.001)
		var total := pos - _start_pos
		var delta := pos - _last_pos

		if not _dragging:
			var move_axis := 0.0
			var cross_axis := 0.0
			if _can_scroll_v() and not _can_scroll_h():
				move_axis = absf(total.y)
				cross_axis = absf(total.x)
			elif _can_scroll_h() and not _can_scroll_v():
				move_axis = absf(total.x)
				cross_axis = absf(total.y)
			else:
				move_axis = total.length()
			if move_axis >= DRAG_THRESHOLD and move_axis >= cross_axis:
				_dragging = true
				# Cancel visual pressed state on any button underneath so it doesn't fire on release.
				if _active_button != null and is_instance_valid(_active_button):
					_active_button.set_pressed_no_signal(false)
					_active_button.release_focus()
				get_viewport().gui_release_focus()

		if _dragging:
			if _can_scroll_v():
				scroll_vertical -= int(round(delta.y))
			if _can_scroll_h():
				scroll_horizontal -= int(round(delta.x))
			var inst_vel := -delta / dt
			_vel = _vel.lerp(inst_vel, 0.45)
			_vel.x = clampf(_vel.x, -MAX_VELOCITY, MAX_VELOCITY)
			_vel.y = clampf(_vel.y, -MAX_VELOCITY, MAX_VELOCITY)
			get_viewport().set_input_as_handled()

		_last_pos = pos
		_last_time = now

	elif event is InputEventScreenTouch:
		var pos: Vector2 = event.position
		if event.pressed:
			if _is_point_on_me(pos):
				_pressing = true
				_dragging = false
				_start_pos = pos
				_last_pos = pos
				_last_time = Time.get_ticks_msec() / 1000.0
				_vel = Vector2.ZERO
		else:
			if _pressing or _dragging:
				var was_dragging := _dragging
				_pressing = false
				_dragging = false
				if was_dragging:
					get_viewport().set_input_as_handled()

	elif event is InputEventScreenDrag and _pressing:
		var pos: Vector2 = event.position
		var now := Time.get_ticks_msec() / 1000.0
		var dt := maxf(now - _last_time, 0.001)
		var total := pos - _start_pos
		var delta := pos - _last_pos
		if not _dragging and total.length() >= DRAG_THRESHOLD:
			_dragging = true
		if _dragging:
			if _can_scroll_v():
				scroll_vertical -= int(round(delta.y))
			if _can_scroll_h():
				scroll_horizontal -= int(round(delta.x))
			_vel = _vel.lerp(-delta / dt, 0.45)
			get_viewport().set_input_as_handled()
		_last_pos = pos
		_last_time = now


func _process(delta: float) -> void:
	if _dragging or _pressing:
		return
	if _vel.length_squared() < 16.0:
		_vel = Vector2.ZERO
		return
	var decay := exp(-FRICTION * delta)
	if _can_scroll_v():
		var prev_v := scroll_vertical
		scroll_vertical += int(round(_vel.y * delta))
		if scroll_vertical == prev_v:
			_vel.y = 0.0
	if _can_scroll_h():
		var prev_h := scroll_horizontal
		scroll_horizontal += int(round(_vel.x * delta))
		if scroll_horizontal == prev_h:
			_vel.x = 0.0
	_vel *= decay
