extends Node
## Autoload "Store": subscription & archive entitlements.
## Uses the StoreKit singleton "InAppStore" on iOS; debug builds without it
## unlock directly. The plugin has no signals, so its events are polled.
## Subscriptions carry an end date, read from the App Store receipt that comes
## with each purchase, renewal and restore.

signal entitlements_changed
signal purchase_finished(product_id: String, ok: bool, message: String)
signal restore_finished(ok: bool, message: String)

const PATH := "user://store.cfg"
const POLL_SECONDS := 0.5
const FOREVER := 0
## Keeps a subscriber's access while a renewal has yet to reach the device.
const RENEWAL_GRACE := 24 * 3600
## Access for a paid subscription whose receipt has not been written yet.
const PROVISIONAL_SECONDS := 3 * 24 * 3600
## Free viewing of one channel after a rewarded ad.
const AD_PASS_SECONDS := 30 * 60

var _owned: Dictionary = {}  # product_id -> end of access (Unix time) or FOREVER
var _ad_passes: Dictionary = {}  # channel_id -> end of free viewing (Unix time)
var _prices: Dictionary = {}  # store_id -> price text in the buyer's currency
var _cfg := ConfigFile.new()
var _iap: Object = null
var _products_ready := false
var _waiting_purchase := ""  # product_id tapped before the App Store answered
var _buying: Dictionary = {}  # product_id -> true, bought by a tap in this session
var _restoring := false


func _ready() -> void:
	if _cfg.load(PATH) == OK:
		_owned = _cfg.get_value("store", "entitlements", {})
		_ad_passes = _cfg.get_value("store", "ad_passes", {})
	if Engine.has_singleton("InAppStore"):
		# Deferred: ChannelManager loads the product list after this autoload.
		_connect_store.call_deferred(Engine.get_singleton("InAppStore"))


func _connect_store(iap: Object) -> void:
	_iap = iap
	# Transactions are finished by hand, once the entitlement is saved.
	_iap.set_auto_finish_transaction(false)
	_request_products()
	var timer := Timer.new()
	timer.wait_time = POLL_SECONDS
	timer.timeout.connect(_poll_events)
	add_child(timer)
	timer.start()


func has_channel_access(channel: Dictionary) -> bool:
	if str(channel.get("access", "free")) == "free":
		return true
	if _is_active("sub_premium") or _is_active("sub_all"):
		return true
	if _now() < int(_ad_passes.get(str(channel.get("id", "")), 0)):
		return true
	var pid := str(channel.get("product_id", ""))
	return pid == "" or _is_active(pid)


## Opens a channel for AD_PASS_SECONDS after a rewarded ad.
func grant_ad_pass(channel_id: String) -> void:
	_ad_passes[channel_id] = _now() + AD_PASS_SECONDS
	_save()
	entitlements_changed.emit()


## True for buyers of any product; they see no automatic ads.
func has_paid_pass() -> bool:
	return _owned.keys().any(_is_active)


func has_archive_access() -> bool:
	return _is_active("sub_premium") or _is_active("archive_s1")


func is_owned(product_id: String) -> bool:
	return product_id == "" or product_id == "free" or _is_active(product_id)


## The App Store's own price when known, so it matches what the buyer pays.
func price_label(product: Dictionary) -> String:
	var price := str(_prices.get(str(product.get("store_id", "")), ""))
	if price == "":
		return str(product.get("price_label", ""))
	return "월 " + price if _is_subscription(product) else price


func buy(product_id: String) -> void:
	if product_id == "free":
		return
	Analytics.log_event("purchase_start", {"product": product_id})
	if _iap:
		if _products_ready:
			_purchase(product_id)
		else:
			_waiting_purchase = product_id
			_request_products()
	elif OS.is_debug_build():
		_owned[product_id] = FOREVER
		_save()
		entitlements_changed.emit()
		purchase_finished.emit(product_id, true, "디버그 모드에서 구독이 활성화되었습니다.")
	else:
		purchase_finished.emit(product_id, false, "App Store 결제를 사용할 수 없습니다.")


func restore() -> void:
	if _iap:
		_restoring = true
		_iap.restore_purchases()
	else:
		restore_finished.emit(false, "App Store 결제를 사용할 수 없습니다.")


func debug_reset() -> void:
	if OS.is_debug_build():
		_owned.clear()
		_ad_passes.clear()
		_save()
		entitlements_changed.emit()


func _is_active(product_id: String) -> bool:
	if not _owned.has(product_id):
		return false
	var until := int(_owned[product_id])
	return until == FOREVER or _now() < until


## StoreKit only sells products it has been asked about first.
func _request_products() -> void:
	var ids := PackedStringArray()
	for p in ChannelManager.products:
		var store_id := str(p.get("store_id", ""))
		if store_id != "":
			ids.append(store_id)
	_iap.request_product_info({"product_ids": ids})


func _purchase(product_id: String) -> void:
	var store_id := str(ChannelManager.get_product(product_id).get("store_id", ""))
	_buying[product_id] = true
	if store_id == "" or _iap.purchase({"product_id": store_id}) != OK:
		_buying.erase(product_id)
		purchase_finished.emit(product_id, false, "지금은 이 상품을 구매할 수 없습니다.")


func _poll_events() -> void:
	while _iap.get_pending_event_count() > 0:
		var event: Dictionary = _iap.pop_pending_event()
		match str(event.get("type", "")):
			"product_info":
				_on_product_info(event)
			"purchase":
				_on_purchase(event)
			"restore":
				_on_restore(event)


func _on_product_info(event: Dictionary) -> void:
	var waiting := _waiting_purchase
	_waiting_purchase = ""
	if str(event.get("result", "")) != "ok":
		if waiting != "":
			purchase_finished.emit(waiting, false, "App Store에 연결하지 못했습니다. 잠시 후 다시 시도해 주세요.")
		return
	var ids: Array = Array(event.get("ids", []))
	var prices: Array = Array(event.get("localized_prices", []))
	for i in mini(ids.size(), prices.size()):
		_prices[str(ids[i])] = str(prices[i])
	_products_ready = not ids.is_empty()
	if waiting != "":
		_purchase(waiting)


## Also called for renewals, which arrive on their own after launch.
func _on_purchase(event: Dictionary) -> void:
	var store_id := str(event.get("product_id", ""))
	var product := _product_by_store_id(store_id)
	var pid := str(product.get("id", ""))
	match str(event.get("result", "")):
		"ok":
			if product.is_empty():
				return  # Unknown product: stays unfinished for a version that knows it.
			var in_receipt := _apply_receipt(event).has(store_id)
			if _buying.has(pid) and _is_subscription(product) and int(_owned.get(pid, 0)) <= _now() + RENEWAL_GRACE:
				in_receipt = false  # The receipt still only lists an earlier period.
			if not in_receipt:
				_grant_without_receipt(product)
			_save()
			# Unfinished, a subscription comes back on next launch with its receipt.
			if in_receipt or not _is_subscription(product):
				_iap.finish_transaction(store_id)
			entitlements_changed.emit()
			if _buying.erase(pid):
				purchase_finished.emit(pid, true, "이용권이 활성화되었습니다.")
		"error":
			if _buying.erase(pid):
				purchase_finished.emit(pid, false, "구매가 완료되지 않았습니다.")


func _on_restore(event: Dictionary) -> void:
	match str(event.get("result", "")):
		"ok":
			var store_id := str(event.get("product_id", ""))
			var product := _product_by_store_id(store_id)
			# Old subscriptions are restored too, so only the receipt can grant one.
			if not _apply_receipt(event).has(store_id) and not product.is_empty() and not _is_subscription(product):
				_owned[str(product.id)] = FOREVER
			_save()
			entitlements_changed.emit()
		"completed":
			if _restoring:
				_restoring = false
				var any := has_paid_pass()
				restore_finished.emit(any, "구매 내역을 복원했습니다." if any else "복원할 구매 내역이 없습니다.")
		"error":
			if _restoring:
				_restoring = false
				restore_finished.emit(false, "구매 복원에 실패했습니다. 잠시 후 다시 시도해 주세요.")


## Sets every product listed in the event's receipt; returns their store ids.
func _apply_receipt(event: Dictionary) -> Dictionary:
	var receipt: Dictionary = event.get("receipt", {})
	var listed := {}  # store_id -> end of access, or -1 when refunded
	for purchase in AppReceipt.parse_purchases(str(receipt.get("receipt", ""))):
		var until := -1
		if not purchase.cancelled:
			until = int(purchase.expires)
			if until != FOREVER:
				until += RENEWAL_GRACE
		var known := int(listed.get(purchase.store_id, -1))
		listed[purchase.store_id] = FOREVER if FOREVER in [until, known] else maxi(until, known)
	for store_id in listed:
		var pid := str(_product_by_store_id(store_id).get("id", ""))
		if pid == "":
			continue
		if int(listed[store_id]) == -1:
			_owned.erase(pid)
		else:
			_owned[pid] = listed[store_id]
	return listed


func _grant_without_receipt(product: Dictionary) -> void:
	var pid := str(product.id)
	if not _is_subscription(product):
		_owned[pid] = FOREVER
	else:
		_owned[pid] = maxi(int(_owned.get(pid, 0)), _now() + PROVISIONAL_SECONDS)


func _now() -> int:
	return int(Time.get_unix_time_from_system())


func _is_subscription(product: Dictionary) -> bool:
	return str(product.get("type", "")) == "subscription"


func _product_by_store_id(store_id: String) -> Dictionary:
	if store_id != "":
		for p in ChannelManager.products:
			if str(p.get("store_id", "")) == store_id:
				return p
	return {}


func _save() -> void:
	_cfg.set_value("store", "entitlements", _owned)
	_cfg.set_value("store", "ad_passes", _ad_passes)
	_cfg.save(PATH)
