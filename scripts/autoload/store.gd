extends Node
## Autoload "Store": subscription & archive entitlements.
## Uses StoreKit singleton "InAppStore" on iOS; supports debug unlocks in editor.
## NOTE: For production auto-renewable subscriptions, add a StoreKit 2
## Transaction.currentEntitlements check in tools/ios_plugins/storekit2/.

signal entitlements_changed
signal purchase_finished(product_id: String, ok: bool, message: String)

const PATH := "user://store.cfg"

var owned: Dictionary = {}  # product_id -> true
var _cfg := ConfigFile.new()
var _iap: Object = null


func _ready() -> void:
	if _cfg.load(PATH) == OK:
		for p in _cfg.get_value("store", "owned", []):
			owned[str(p)] = true
	if Engine.has_singleton("InAppStore"):
		_iap = Engine.get_singleton("InAppStore")
		if _iap.has_method("set_auto_finish_transaction"):
			_iap.set_auto_finish_transaction(true)


func has_channel_access(channel: Dictionary) -> bool:
	if str(channel.get("access", "free")) == "free":
		return true
	if owned.has("sub_premium") or owned.has("sub_all"):
		return true
	var pid := str(channel.get("product_id", ""))
	return pid == "" or owned.has(pid)


func has_archive_access() -> bool:
	return owned.has("sub_premium") or owned.has("archive_s1")


func is_owned(product_id: String) -> bool:
	return product_id == "" or product_id == "free" or owned.has(product_id)


func buy(product_id: String) -> void:
	if product_id == "free":
		return
	if _iap:
		var prod := ChannelManager.get_product(product_id)
		var store_id := str(prod.get("store_id", ""))
		if store_id != "":
			_iap.purchase({"product_id": store_id})
			return
	if OS.is_debug_build():
		_grant(product_id)
		purchase_finished.emit(product_id, true, "디버그 모드에서 구독이 활성화되었습니다.")
	else:
		purchase_finished.emit(product_id, false, "App Store 결제를 사용할 수 없습니다.")


func restore() -> void:
	if _iap:
		_iap.restore_purchases()
	elif OS.is_debug_build():
		entitlements_changed.emit()


func debug_reset() -> void:
	if OS.is_debug_build():
		owned.clear()
		_save()
		entitlements_changed.emit()


func _grant(product_id: String) -> void:
	owned[product_id] = true
	_save()
	entitlements_changed.emit()


func _save() -> void:
	_cfg.set_value("store", "owned", owned.keys())
	_cfg.save(PATH)
