extends Node
## Store tests with a stand-in for the iOS InAppStore plugin.
## Run: godot --headless --path . res://tests/test_store.tscn

const PREMIUM := "app.comino.fancam.sub.premium.monthly"
const ALL := "app.comino.fancam.sub.all.monthly"
const ARCHIVE := "app.comino.fancam.archive.s1"
const DAY := 86400


class FakeStoreKit:
	extends RefCounted
	var events: Array = []
	var bought: Array = []
	var finished: Array = []
	var requested := PackedStringArray()
	var auto_finish := true

	func set_auto_finish_transaction(on: bool) -> void:
		auto_finish = on

	func request_product_info(params: Dictionary) -> int:
		requested = params.product_ids
		return OK

	func purchase(params: Dictionary) -> int:
		bought.append(params.product_id)
		return OK

	func restore_purchases() -> int:
		return OK

	func finish_transaction(id: String) -> void:
		finished.append(id)

	func get_pending_event_count() -> int:
		return events.size()

	func pop_pending_event() -> Variant:
		return events.pop_front()


var _failed := 0
var _store: Node
var _kit: FakeStoreKit
var _messages: Array = []


func _ready() -> void:
	for m in get_method_list():
		if str(m.name).begins_with("test_"):
			_fresh_store()
			call(m.name)
			_store.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://store.cfg"))
	print("FAILED: %d" % _failed if _failed else "ALL PASSED")
	get_tree().quit(1 if _failed else 0)


func _fresh_store(keep_file := false) -> void:
	if not keep_file:
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://store.cfg"))
	_messages = []
	_kit = FakeStoreKit.new()
	_store = preload("res://scripts/autoload/store.gd").new()
	add_child(_store)
	_store._connect_store(_kit)
	_store.purchase_finished.connect(func(pid, ok, _m): _messages.append([pid, ok]))
	_store.restore_finished.connect(func(ok, _m): _messages.append(["restore", ok]))


func test_ad_pass_opens_one_channel_for_a_while() -> void:
	var ch02 := {"id": "ch02", "access": "subscription", "product_id": "sub_single_ch02"}
	var ch03 := {"id": "ch03", "access": "subscription", "product_id": "sub_all"}
	_store.grant_ad_pass("ch02")
	_check("ch02 open", _store.has_channel_access(ch02), true)
	_check("ch03 still locked", _store.has_channel_access(ch03), false)
	_check("an ad pass is not a paid pass", _store.has_paid_pass(), false)
	_store._ad_passes["ch02"] = _store._now()
	_check("ch02 locked again", _store.has_channel_access(ch02), false)


func test_paid_pass_stops_interstitials() -> void:
	_store._owned["sub_all"] = _store.FOREVER
	_check("paid", _store.has_paid_pass(), true)
	_check("no ad for buyers", Ads.interstitial_due(true, 9999), false)
	_check("no ad too soon", Ads.interstitial_due(false, Ads.INTERSTITIAL_GAP - 1), false)
	_check("ad when due", Ads.interstitial_due(false, Ads.INTERSTITIAL_GAP), true)


func _check(what: String, got: Variant, want: Variant) -> void:
	if got != want:
		_failed += 1
		printerr("FAIL %s: got %s, want %s" % [what, got, want])


func _send(event: Dictionary) -> void:
	_kit.events.append(event)
	_store._poll_events()


func _products_ok() -> void:
	_send({"type": "product_info", "result": "ok", "ids": PackedStringArray([PREMIUM, ALL, ARCHIVE]),
		"localized_prices": PackedStringArray(["₩88,000", "₩44,000", "₩29,000"])})


func _bought(id: String, receipt := "", type := "purchase") -> void:
	_send({"type": type, "result": "ok", "product_id": id, "receipt": {"receipt": receipt, "sdk": 27}})


func _now() -> int:
	return int(Time.get_unix_time_from_system())


# --- receipt building -------------------------------------------------------

func _tlv(tag: int, body: PackedByteArray) -> PackedByteArray:
	var out := PackedByteArray([tag])
	if body.size() < 128:
		out.append(body.size())
	else:
		out.append_array([0x82, body.size() >> 8, body.size() & 0xff])
	return out + body


## Indefinite length, as some receipts use.
func _open(tag: int, body: PackedByteArray) -> PackedByteArray:
	return PackedByteArray([tag, 0x80]) + body + PackedByteArray([0, 0])


func _attr(type: int, value: PackedByteArray) -> PackedByteArray:
	return _tlv(0x30, _tlv(2, PackedByteArray([type >> 8, type & 0xff])) + _tlv(2, PackedByteArray([1])) + _tlv(4, value))


## items: [store_id, expires (0 = none), cancelled]
func _receipt(items: Array, indefinite := false) -> String:
	var attrs := _attr(2, _tlv(0x0c, "app.comino.fancam".to_utf8_buffer()))
	for it in items:
		var iap := _attr(1702, _tlv(0x0c, str(it[0]).to_utf8_buffer()))
		var date := "" if it[1] == 0 else Time.get_datetime_string_from_unix_time(it[1]) + "Z"
		iap += _attr(1708, _tlv(0x16, date.to_utf8_buffer()))
		if it[2]:
			iap += _attr(1712, _tlv(0x16, "2026-01-01T00:00:00Z".to_utf8_buffer()))
		attrs += _attr(17, _tlv(0x31, iap))
	var payload := _tlv(0x31, attrs)
	var octets := _tlv(4, payload)
	if indefinite:
		octets = _open(0x24, _tlv(4, payload.slice(0, 50)) + _tlv(4, payload.slice(50)))
	var wrap := _open if indefinite else _tlv
	var oid := _tlv(6, PackedByteArray([0x2a, 0x86, 0x48]))
	var content: PackedByteArray = wrap.call(0x30, oid + wrap.call(0xa0, octets))
	var signed: PackedByteArray = wrap.call(0x30, _tlv(2, PackedByteArray([1])) + _tlv(0x31, PackedByteArray()) + content)
	return Marshalls.raw_to_base64(wrap.call(0x30, oid + wrap.call(0xa0, signed)))


# --- tests ------------------------------------------------------------------

func test_asks_for_all_products_and_finishes_by_hand() -> void:
	_check("requested", _kit.requested.size(), 4)
	_check("auto finish", _kit.auto_finish, false)


func test_purchase_unlocks_then_finishes() -> void:
	_products_ok()
	_store.buy("sub_premium")
	_check("sent", _kit.bought, [PREMIUM])
	_check("locked until paid", _store.is_owned("sub_premium"), false)
	_bought(PREMIUM, _receipt([[PREMIUM, _now() + 30 * DAY, false]]))
	_check("owned", _store.is_owned("sub_premium"), true)
	_check("archive", _store.has_archive_access(), true)
	_check("channel", _store.has_channel_access(ChannelManager.get_channel("ch05")), true)
	_check("finished", _kit.finished, [PREMIUM])
	_check("message", _messages, [["sub_premium", true]])


func test_entitlement_survives_restart() -> void:
	_bought(ALL, _receipt([[ALL, _now() + DAY, false]]))
	_store.free()
	_fresh_store(true)
	_check("owned", _store.is_owned("sub_all"), true)


func test_tap_before_products_load_waits() -> void:
	_store.buy("sub_all")
	_check("not sent", _kit.bought, [])
	_products_ok()
	_check("sent", _kit.bought, [ALL])


func test_product_load_failure_is_reported() -> void:
	_store.buy("sub_all")
	_send({"type": "product_info", "result": "error", "error": "offline"})
	_check("message", _messages, [["sub_all", false]])


func test_failed_purchase_stays_locked() -> void:
	_products_ok()
	_store.buy("sub_all")
	_send({"type": "purchase", "result": "error", "product_id": ALL, "error": "cancelled"})
	_check("owned", _store.is_owned("sub_all"), false)
	_check("message", _messages, [["sub_all", false]])


func test_expired_subscription_is_locked() -> void:
	_bought(ALL, _receipt([[ALL, _now() - 10 * DAY, false]]), "restore")
	_check("owned", _store.is_owned("sub_all"), false)


func test_latest_renewal_wins() -> void:
	_bought(ALL, _receipt([[ALL, _now() + 20 * DAY, false], [ALL, _now() - 10 * DAY, false]]))
	_check("owned", _store.is_owned("sub_all"), true)
	_check("renewal is silent", _messages, [])


func test_refund_locks_again() -> void:
	_bought(ARCHIVE, _receipt([[ARCHIVE, 0, false]]))
	_check("owned", _store.is_owned("archive_s1"), true)
	_bought(ALL, _receipt([[ARCHIVE, 0, true], [ALL, _now() + DAY, false]]))
	_check("refunded", _store.is_owned("archive_s1"), false)


func test_missing_receipt_is_provisional() -> void:
	_bought(ALL)
	_check("owned", _store.is_owned("sub_all"), true)
	_check("comes back next launch", _kit.finished, [])
	_bought(ARCHIVE)
	_check("archive", _store.is_owned("archive_s1"), true)


func test_resubscribe_with_stale_receipt() -> void:
	_products_ok()
	_store.buy("sub_all")
	_bought(ALL, _receipt([[ALL, _now() - 40 * DAY, false]]))
	_check("owned", _store.is_owned("sub_all"), true)
	_check("comes back next launch", _kit.finished, [])


func test_restore_without_receipt_never_grants_subscription() -> void:
	_store.restore()
	_bought(ALL, "", "restore")
	_send({"type": "restore", "result": "completed"})
	_check("owned", _store.is_owned("sub_all"), false)
	_check("message", _messages, [["restore", false]])


func test_restore_archive() -> void:
	_store.restore()
	_bought(ARCHIVE, _receipt([[ARCHIVE, 0, false]]), "restore")
	_send({"type": "restore", "result": "completed"})
	_check("owned", _store.is_owned("archive_s1"), true)
	_check("message", _messages, [["restore", true]])


func test_store_price_is_shown() -> void:
	var product := ChannelManager.get_product("sub_premium")
	_check("before", _store.price_label(product), "월 ¥9,800")
	_products_ok()
	_check("after", _store.price_label(product), "월 ₩88,000")


func test_receipt_with_indefinite_lengths() -> void:
	var got := AppReceipt.parse_purchases(_receipt([[ALL, 1800000000, false]], true))
	_check("parsed", got, [{"store_id": ALL, "expires": 1800000000, "cancelled": false}] as Array[Dictionary])


func test_damaged_receipt_is_ignored() -> void:
	var raw := Marshalls.base64_to_raw(_receipt([[ALL, 1800000000, false]]))
	for cut in range(1, raw.size(), 7):
		_check("cut %d" % cut, AppReceipt.parse_purchases(Marshalls.raw_to_base64(raw.slice(0, cut))).size(), 0)
