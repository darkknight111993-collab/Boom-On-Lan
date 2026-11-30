class_name CItemAttr
extends RefCounted

## CItemAttr - Nạp và tra cứu dữ liệu thuộc tính vật phẩm từ item_attr.json
## Phản ánh cấu trúc CItemAttr trong CA.exe

const CShipAttrClass = preload("res://scripts/objects/cship_attr.gd")

const DEFAULT_ITEM_ATTR_PATH := "res://Assets/fx/Attr/ItemAttr/item_attr.json"

static var _data: Dictionary = {}
static var _items: Array = []
static var _items_by_key: Dictionary = {}
static var _items_by_lower: Dictionary = {}
static var _ships_by_id: Dictionary = {}
static var _ships_by_name: Dictionary = {}
static var _ship_res_by_id: Dictionary = {}
static var _ship_res_by_name: Dictionary = {}
static var _drop_pool: Array = []
static var _total_drop_weight: int = 0
static var _loaded: bool = false
static var _loaded_path: String = ""

static func load_data(file_path: String = DEFAULT_ITEM_ATTR_PATH) -> void:
	var target_path: String = file_path
	if _loaded and not _data.is_empty() and _loaded_path == target_path:
		return
	if not FileAccess.file_exists(target_path):
		push_warning("CItemAttr: File not found: %s" % target_path)
		return
	var f := FileAccess.open(target_path, FileAccess.READ)
	if not f:
		push_warning("CItemAttr: Failed to open %s" % target_path)
		return
	var text := f.get_as_text()
	var json := JSON.new()
	if json.parse(text) == OK and json.data is Dictionary:
		_data = json.data
		_normalize_items(_data.get("items", []))
		_build_ship_table(_data.get("ships", _data.get("categories", [])))
		_build_drop_pool()
		_loaded = true
		_loaded_path = target_path
	else:
		push_error("CItemAttr: Invalid JSON in %s" % target_path)

static func _strip_item_prefix(raw_name: String) -> String:
	# From CItemAttr::FindByName (0x89EE86): strip "Item/Item" (9) or "Item/" (5)
	var low: String = raw_name.to_lower()
	if low.begins_with("item/item"):
		return raw_name.substr(9)
	if low.begins_with("item/"):
		return raw_name.substr(5)
	return raw_name

static func _normalize_items(raw_items: Array) -> void:
	# Normalize both native Assets/fx/Attr/ItemAttr ({code, name, values}, 0x89F3DE) and legacy data/ ({name, name2, fields})
	_items.clear()
	_items_by_key.clear()
	_items_by_lower.clear()
	for idx in range(raw_items.size()):
		var raw: Variant = raw_items[idx]
		if not raw is Dictionary:
			continue
		var d: Dictionary = raw
		var is_native: bool = d.has("code")
		var code: String = str(d.get("code", d.get("name", "")))
		var sprite: String = str(d.get("name", "")) if is_native else str(d.get("name2", d.get("name", "")))
		var vals: Array = d.get("values", d.get("fields", []))
		var norm: Dictionary = {
			"id": int(d.get("id", idx)),
			"code": code,
			"name": code,
			"name2": sprite,
			"sprite": sprite,
			"values": vals,
			"fields": vals,
		}
		_items.append(norm)
		if code != "":
			if not _items_by_key.has(code):
				_items_by_key[code] = norm
			var code_l: String = code.to_lower()
			if not _items_by_lower.has(code_l):
				_items_by_lower[code_l] = norm
			var stripped_l: String = _strip_item_prefix(code).to_lower()
			if stripped_l != "" and not _items_by_lower.has(stripped_l):
				_items_by_lower[stripped_l] = norm
		if sprite != "":
			if not _items_by_key.has(sprite):
				_items_by_key[sprite] = norm
			var sp_l: String = sprite.to_lower()
			if not _items_by_lower.has(sp_l):
				_items_by_lower[sp_l] = norm
			var sp_stripped_l: String = _strip_item_prefix(sprite).to_lower()
			if sp_stripped_l != "" and not _items_by_lower.has(sp_stripped_l):
				_items_by_lower[sp_stripped_l] = norm

static func get_item_count() -> int:
	if not _loaded:
		load_data()
	return _items.size()

static func get_ship_count() -> int:
	if not _loaded:
		load_data()
	return _ship_res_by_id.size()

static func get_all_items() -> Array:
	if not _loaded:
		load_data()
	return _items

static func _build_ship_table(cats: Array) -> void:
	_ships_by_id.clear()
	_ships_by_name.clear()
	_ship_res_by_id.clear()
	_ship_res_by_name.clear()
	for entry in cats:
		if not entry is Dictionary:
			continue
		var res: CShipAttrClass = CShipAttrClass.from_dict(entry)
		var ship_info: Dictionary = res.to_dict()
		_ship_res_by_id[res.id] = res
		_ship_res_by_name[res.ship_name] = res
		_ship_res_by_name[res.short_name] = res
		_ships_by_id[res.id] = ship_info
		_ships_by_name[res.ship_name] = ship_info
		_ships_by_name[res.short_name] = ship_info

static func get_ship_resource(ship_key: Variant) -> CShipAttrClass:
	if not _loaded:
		load_data()
	if ship_key is int or (ship_key is float and int(ship_key) == ship_key):
		return _ship_res_by_id.get(int(ship_key), null)
	var k := str(ship_key)
	if _ship_res_by_name.has(k):
		return _ship_res_by_name[k]
	if k.begins_with("Ship/") and _ship_res_by_name.has(k.substr(5)):
		return _ship_res_by_name[k.substr(5)]
	if not k.begins_with("Ship/") and _ship_res_by_name.has("Ship/" + k):
		return _ship_res_by_name["Ship/" + k]
	if k == "MonS2Tank":
		return get_ship_resource("Tank")
	if k == "Kart0":
		return get_ship_resource("Kart")
	return null

static func get_ship_attr(ship_key: Variant) -> Dictionary:
	var res: CShipAttrClass = get_ship_resource(ship_key)
	return res.to_dict() if res != null else {}

static func _build_drop_pool() -> void:
	_drop_pool.clear()
	_total_drop_weight = 0
	for it in _items:
		if not it is Dictionary:
			continue
		var fields: Array = it.get("fields", [])
		if fields.size() > 0:
			var weight: int = int(fields[0])
			if weight > 0:
				var item_name: String = it.get("name2", it.get("name", ""))
				_drop_pool.append({
					"name": item_name,
					"weight": weight,
					"item": it
				})
				_total_drop_weight += weight

static func get_total_weight() -> int:
	if not _loaded:
		load_data()
	return _total_drop_weight

static func get_random_drop_item(rng: RandomNumberGenerator = null) -> String:
	if not _loaded:
		load_data()
	if _drop_pool.is_empty() or _total_drop_weight <= 0:
		return "Item/Bomb"
	
	var roll: int = rng.randi_range(0, _total_drop_weight - 1) if rng else randi() % _total_drop_weight
	var acc: int = 0
	for entry in _drop_pool:
		acc += entry.weight
		if roll < acc:
			return entry.name
	return _drop_pool[0].name

static func is_ship_or_item_name(obj_name: String) -> bool:
	# From sub_8D8DA0 (IsShipOrItemName)
	return obj_name.begins_with("Ship/") or obj_name.begins_with("Item/")

static func get_item_info(item_name: String) -> Dictionary:
	if not _loaded:
		load_data()
	if _items_by_key.has(item_name):
		return _items_by_key[item_name]
	var low: String = item_name.to_lower()
	if _items_by_lower.has(low):
		return _items_by_lower[low]
	var stripped: String = _strip_item_prefix(item_name).to_lower()
	if _items_by_lower.has(stripped):
		return _items_by_lower[stripped]
	return {}

static func get_item_default_weight(attr_id: int) -> int:
	# From CItemAttr::Load (0x89F3DE: v12 + 148 = values[0])
	var info: Dictionary = get_item_by_id(attr_id)
	if info.is_empty():
		return 0
	var vals: Array = info.get("values", info.get("fields", []))
	return int(vals[0]) if vals.size() > 0 else 0

static func get_item_by_id(attr_id: int) -> Dictionary:
	if not _loaded:
		load_data()
	if attr_id >= 0 and attr_id < _items.size():
		return _items[attr_id]
	return {}

static func get_item_attr_id(item_name: String) -> int:
	var info: Dictionary = get_item_info(item_name)
	return int(info.get("id", -1)) if not info.is_empty() else -1

static func is_item_undroppable(attr_id: int) -> bool:
	# From sub_89F3DE (+260 = record+232 = fields[7]) & sub_89C7B1 / sub_89C8C2
	var info: Dictionary = get_item_by_id(attr_id)
	if info.is_empty():
		return false
	var vals: Array = info.get("values", info.get("fields", []))
	return vals.size() > 7 and int(vals[7]) != 0

static func get_loaded_path() -> String:
	if not _loaded:
		load_data()
	return _loaded_path

static func is_animated_sprite_name(sprite_name: String) -> bool:
	# From CItemAttr::IsAnimated (0x89F9E0 @ 0x89fa01..0x89fa25): len > 6 && strncmp(name, "SItem/", 6) == 0
	return sprite_name.length() > 6 and sprite_name.begins_with("SItem/")

static func is_item_animated(attr_id_or_name: Variant) -> bool:
	var info: Dictionary = get_item_by_id(int(attr_id_or_name)) if attr_id_or_name is int else get_item_info(str(attr_id_or_name))
	if info.is_empty():
		return false
	return is_animated_sprite_name(str(info.get("sprite", info.get("name2", ""))))

static func get_item_group(attr_id_or_name: Variant) -> String:
	# Derived directly from CItemMan::OnEatItem (0x89D093) & EatItem (0x89CAC8)
	var info: Dictionary = get_item_by_id(int(attr_id_or_name)) if attr_id_or_name is int else get_item_info(str(attr_id_or_name))
	if info.is_empty():
		return ""
	var vals: Array = info.get("values", info.get("fields", []))
	var charges: int = int(vals[1]) if vals.size() > 1 else 0
	var item_type: int = int(vals[2]) if vals.size() > 2 else 0
	if charges > 0:
		return "active"
	match item_type:
		1:
			return "passive"
		2:
			return "mount"
		3:
			return "map_effect"
		_:
			return "reward_event"
