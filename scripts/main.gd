extends Control
## v3 Root shell: pure full-screen CCTV observation monitor with slide-up glass drawers.
## Zero bottom tab bar, zero dashboard chrome — just the live camera feed.

var _monitor: MonitorScreen
var _drawer: MonitorDrawer


func _ready() -> void:
	theme = UiKit.make_theme()
	var bg := ColorRect.new()
	bg.color = Color.BLACK
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	_monitor = MonitorScreen.new()
	_monitor.request_paywall.connect(_open_paywall)
	_monitor.request_open_drawer.connect(_open_drawer)
	_monitor.request_open_cast.connect(_open_cast_detail)
	add_child(_monitor)

	Store.entitlements_changed.connect(_update_plan_property)
	Store.purchase_finished.connect(func(pid: String, ok: bool, message: String):
		Analytics.log_event("purchase_result", {"product": pid, "ok": ok})
		_monitor.show_toast(message, Color.WHITE if ok else Color("ffcf6e"))
	)
	Store.restore_finished.connect(func(ok: bool, message: String):
		Analytics.log_event("restore_result", {"ok": ok})
		_monitor.show_toast(message, Color.WHITE if ok else Color("ffcf6e"))
	)
	_update_plan_property()

	if not Settings.intro_seen:
		var intro := IntroOverlay.new()
		add_child(intro)


func _open_drawer(mode: String) -> void:
	if _drawer != null and is_instance_valid(_drawer):
		return
	var d := MonitorDrawer.new()
	d.setup(mode)
	d.play_episode.connect(func(cid: String, ep: Dictionary):
		_monitor.play_episode(cid, ep)
	)
	d.open_cast.connect(_open_cast_detail)
	d.request_paywall.connect(_open_paywall)
	d.request_replay_intro.connect(func():
		var intro := IntroOverlay.new()
		add_child(intro)
	)
	d.toast.connect(func(msg: String, col: Color):
		_monitor.show_toast(msg, col)
	)
	d.dismissed.connect(func():
		_drawer = null
	)
	_drawer = d
	add_child(d)


func _open_cast_detail(member: Dictionary, accent: Color) -> void:
	var sheet := CastDetailSheet.new()
	sheet.setup(member, accent)
	sheet.watch_camera.connect(func(cam_id: String):
		ChannelManager.select_camera(cam_id)
	)
	add_child(sheet)


func _open_paywall(context: Dictionary) -> void:
	var sheet := PaywallSheet.new()
	sheet.setup(context)
	sheet.ad_requested.connect(_watch_ad_for_channel)
	add_child(sheet)
	Analytics.log_event("paywall_open", {
		"product": context.get("product_id", ""),
		"channel": context.get("channel_id", ""),
	})


func _watch_ad_for_channel(channel_id: String) -> void:
	Ads.show_rewarded(func(result: String) -> void:
		Analytics.log_event("ad_pass_result", {"channel": channel_id, "result": result})
		match result:
			"rewarded":
				Store.grant_ad_pass(channel_id)
				_monitor.show_toast("%d분 동안 이 채널을 무료로 볼 수 있습니다." % (Store.AD_PASS_SECONDS / 60), Color.WHITE)
			"skipped":
				_monitor.show_toast("광고를 끝까지 봐야 채널이 열립니다.", Color("ffcf6e"))
			_:
				_monitor.show_toast("지금은 볼 수 있는 광고가 없습니다. 잠시 후 다시 시도해 주세요.", Color("ffcf6e"))
	)


func _update_plan_property() -> void:
	Analytics.set_user_property("plan", "paid" if Store.has_paid_pass() else "free")
