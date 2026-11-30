class_name CGameObjectTemplateLib
extends RefCounted

## Unified ObjectTable & NameTable static cache.
## Ported from CA.exe TSingleton<CGameObjectTemplateLib> (RTTI 0xe30524 / 0xe30604):
##   0x5C689C LoadODTHeader ("ObjectTable/ObjectTable")
##   0x5C7010 LoadNameTable ("ObjectTable/NameTable")
##   0x5C8694 GetTemplate
##   0x5C8CCA CreateTemplateBomber
##   0x5C6D04 GetObjectNoFromObjName
##   0x5C5965 GetObjName

const OBJECTTABLE_PATH := "res://Assets/fx/ObjectTable/ObjectTable/objecttable.json"
const NAMETABLE_PATH := "res://Assets/fx/ObjectTable/NameTable/data.xml"
const CBomberAttrClass = preload("res://scripts/objects/cbomber_attr.gd")

static var _loaded: bool = false
static var _load_count: int = 0
static var _by_id: Dictionary = {}
static var _by_name: Dictionary = {}
static var _by_name_lower: Dictionary = {}

static var _nametable_loaded: bool = false
static var _nametable_names: Array[String] = []


static func ensure_loaded() -> void:
	# From sub_5C689C (LoadODTHeader): parse ObjectTable once into shared tables
	if _loaded:
		return
	_loaded = true
	if not FileAccess.file_exists(OBJECTTABLE_PATH):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(OBJECTTABLE_PATH))
	if not (parsed is Array):
		return
	_load_count += 1
	for entry: Variant in parsed:
		if not (entry is Dictionary):
			continue
		var d: Dictionary = entry
		if d.has("id"):
			_by_id[int(d["id"])] = d
		var n: String = str(d.get("name", ""))
		if not n.is_empty():
			_by_name[n] = d
			_by_name_lower[n.to_lower()] = d


static func get_load_count() -> int:
	return _load_count


static func get_all_by_id() -> Dictionary:
	ensure_loaded()
	return _by_id


static func get_by_id(obj_id: int) -> Dictionary:
	ensure_loaded()
	return _by_id.get(obj_id, {})


static func get_obj_name(obj_id: int) -> String:
	# From sub_5C5965 (GetObjName)
	var d: Dictionary = get_by_id(obj_id)
	return str(d.get("name", ""))


static func get_id_by_name(obj_name: String) -> int:
	# From sub_5C6D04 (GetObjectNoFromObjName)
	var d: Dictionary = get_by_name(obj_name)
	if d.is_empty() or not d.has("id"):
		return -1
	return int(d["id"])


static func get_by_name(obj_name: String) -> Dictionary:
	# From sub_5C8694 (GetTemplate)
	ensure_loaded()
	if _by_name.has(obj_name):
		return _by_name[obj_name]
	var clean: String = obj_name.strip_edges().replace("\\", "/").to_lower()
	if clean.is_empty():
		return {}
	return _by_name_lower.get(clean, {})


static func get_states(obj_name: String) -> Array:
	var d: Dictionary = get_by_name(obj_name)
	var st: Variant = d.get("states", null)
	return st if (st is Array) else []


static func get_bomber_states(char_id_or_code: Variant, variant: String = "A") -> Array:
	# From sub_5C8CCA (CreateTemplateBomber): accepts int char_id (via CBomberAttr) or String ("C00" / "Character/C00")
	ensure_loaded()
	var clean: String = ""
	if char_id_or_code is int or (char_id_or_code is float and int(char_id_or_code) == char_id_or_code):
		var attr: Variant = CBomberAttrClass.get_attr(int(char_id_or_code))
		clean = attr.short_name if attr != null else "C00"
	else:
		var raw: String = str(char_id_or_code).strip_edges()
		clean = raw.substr(10) if raw.begins_with("Character/") else raw
	if clean.is_empty():
		clean = "C00"
	var v: String = variant.strip_edges().to_upper()
	if v.is_empty():
		v = "A"
	for key: String in [
		"Character/%s_%s" % [clean, v],
		"Character/%s_A" % clean,
		"Character/%s" % clean,
		"Character/C00_A",
	]:
		if _by_name.has(key):
			var st: Variant = (_by_name[key] as Dictionary).get("states", null)
			if st is Array and not (st as Array).is_empty():
				return st
	return []


static func get_nametable_names() -> Array[String]:
	# From sub_5C7010 (LoadNameTable): parse ObjectTable/NameTable XML once
	if _nametable_loaded:
		return _nametable_names
	_nametable_loaded = true
	if not FileAccess.file_exists(NAMETABLE_PATH):
		return _nametable_names
	var nt_txt: String = FileAccess.get_file_as_string(NAMETABLE_PATH)
	var re := RegEx.new()
	re.compile("(?i)<Desc\\b[^>]*name=\"([^\"]+)\"")
	for m in re.search_all(nt_txt):
		var n: String = m.get_string(1).strip_edges()
		if not n.is_empty():
			_nametable_names.append(n)
	return _nametable_names
