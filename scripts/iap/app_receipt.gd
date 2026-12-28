class_name AppReceipt
extends RefCounted
## Reads the in-app purchases out of an App Store receipt (PKCS#7 / ASN.1).
## StoreKit 1 events don't say when a subscription ends; the receipt does.
## The signature is not checked here: that needs a server.

const _SEQUENCE := 0x30
const _OID := 0x06
const _INTEGER := 0x02
const _OCTET_STRING := 0x04

const _ATTR_IN_APP := 17
const _ATTR_PRODUCT_ID := 1702
const _ATTR_EXPIRES := 1708
const _ATTR_CANCELLED := 1712

const _MAX_DEPTH := 32


## Returns [{store_id: String, expires: int, cancelled: bool}], one per transaction.
## expires is a Unix time, or 0 when the purchase does not expire.
static func parse_purchases(receipt_base64: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if receipt_base64 == "":
		return out
	for attr in _attributes(_payload(Marshalls.base64_to_raw(receipt_base64))):
		if attr.type != _ATTR_IN_APP:
			continue
		var purchase := {"store_id": "", "expires": 0, "cancelled": false}
		for field in _attributes(attr.value):
			match field.type:
				_ATTR_PRODUCT_ID:
					purchase.store_id = _text(field.value)
				_ATTR_EXPIRES:
					purchase.expires = _unix_time(_text(field.value))
				_ATTR_CANCELLED:
					purchase.cancelled = _text(field.value) != ""
		if purchase.store_id != "":
			out.append(purchase)
	return out


## ContentInfo > [0] > SignedData > contentInfo > [0] > OCTET STRING.
static func _payload(der: PackedByteArray) -> PackedByteArray:
	var root := _nodes(der)
	if root.is_empty():
		return PackedByteArray()
	var info := _nodes(root[0].body)
	if info.size() < 2:
		return PackedByteArray()
	var signed := _nodes(info[1].body)
	if signed.is_empty():
		return PackedByteArray()
	for node in _nodes(signed[0].body):
		if node.tag != _SEQUENCE:
			continue
		var content := _nodes(node.body)
		if content.size() < 2 or content[0].tag != _OID:
			return PackedByteArray()
		var octets := _nodes(content[1].body)
		return _octets(octets[0]) if not octets.is_empty() else PackedByteArray()
	return PackedByteArray()


## SET OF SEQUENCE { type INTEGER, version INTEGER, value OCTET STRING }.
static func _attributes(der: PackedByteArray) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var root := _nodes(der)
	if root.is_empty():
		return out
	for item in _nodes(root[0].body):
		var parts := _nodes(item.body)
		if parts.size() < 3 or parts[0].tag != _INTEGER:
			continue
		var type := 0
		for b in parts[0].body:
			type = (type << 8) | b
		out.append({"type": type, "value": _octets(parts[2])})
	return out


## An octet string can be one block or several nested ones.
static func _octets(node: Dictionary, depth := 0) -> PackedByteArray:
	if node.tag == _OCTET_STRING:
		return node.body
	var out := PackedByteArray()
	if node.tag == (_OCTET_STRING | 0x20) and depth < _MAX_DEPTH:
		for part in _nodes(node.body):
			out.append_array(_octets(part, depth + 1))
	return out


static func _text(der: PackedByteArray) -> String:
	var root := _nodes(der)
	return root[0].body.get_string_from_utf8() if not root.is_empty() else ""


static func _unix_time(rfc3339: String) -> int:
	if rfc3339 == "":
		return 0
	return int(Time.get_unix_time_from_datetime_string(rfc3339.trim_suffix("Z")))


## Splits a buffer into its top-level {tag, body} elements. Stops at bad data.
static func _nodes(data: PackedByteArray) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var pos := 0
	while pos < data.size():
		var el := _element(data, pos)
		if el.is_empty() or (el.tag == 0 and el.start == el.stop):
			break
		out.append({"tag": el.tag, "body": data.slice(el.start, el.stop)})
		pos = el.next
	return out


## Element at pos as {tag, start, stop, next}, or {} when the data is malformed.
static func _element(data: PackedByteArray, pos: int, depth := 0) -> Dictionary:
	if pos + 2 > data.size() or depth > _MAX_DEPTH:
		return {}
	var tag := data[pos]
	var length := data[pos + 1]
	var start := pos + 2
	if length == 0x80:  # Indefinite length: runs to an end-of-contents marker.
		var at := start
		while true:
			var child := _element(data, at, depth + 1)
			if child.is_empty():
				return {}
			if child.tag == 0 and child.start == child.stop:
				return {"tag": tag, "start": start, "stop": at, "next": child.next}
			at = child.next
	if length > 0x80:
		var count := length & 0x7f
		if count > 4 or start + count > data.size():
			return {}
		length = 0
		for i in count:
			length = (length << 8) | data[start + i]
		start += count
	if start + length > data.size():
		return {}
	return {"tag": tag, "start": start, "stop": start + length, "next": start + length}
