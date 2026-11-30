class_name CSkillTableMan
extends RefCounted

## Skill Table Manager & Skill Table runtime (CA.exe CSkillTableMan 0xe584b0 / CSkillTable 0xe58464).
## Loads RPG/SkillTable, RPG/SnowBallSkillTable, RPG/ZzolmanSkillTable XML tables and provides
## exact 1-based rank/level/property lookup matching 0x9C4419 / 0x9C44A8 / 0x9C4399 / 0x9C42F8.

const RPG_SKILL_TABLE_PATH := "RPG/SkillTable"

class CSkillTable extends RefCounted:
	# skill_type (int) -> {"type": int, "name": String, "props": Array[Dictionary]}
	# each prop: {"idx": int, "name": String, "stats": Array[Dictionary]} (each stat: {"level": int, "value": int})
	var skills: Dictionary = {}

	static func normalize_rel_path(rel_path: String) -> String:
		var clean := rel_path.strip_edges().replace("\\", "/")
		if clean.to_lower().begins_with("rpg/"):
			clean = "RPG/" + clean.substr(4)
		elif clean.to_lower().begins_with("monsterseason2/"):
			clean = "MonsterSeason2/" + clean.substr(15)
		return clean

	func load_from_asset(rel_path: String) -> bool:
		var clean := normalize_rel_path(rel_path)
		if clean.is_empty():
			return false
		var full_path := "res://Assets/fx/%s/data.xml" % clean
		if not FileAccess.file_exists(full_path):
			return false
		var f := FileAccess.open(full_path, FileAccess.READ)
		if f == null:
			return false
		return load_from_xml(f.get_as_text())

	func load_from_xml(xml_text: String) -> bool:
		# CA.exe CSkillTable::Load (0x9C6071) -> CSkillInfo::Load (0x9C56BB) -> CSkillProperty::Load (0x9C4D83)
		skills.clear()
		if xml_text.strip_edges().is_empty():
			return false
		var re_comment := RegEx.new()
		re_comment.compile("<!--[\\s\\S]*?-->")
		var clean := re_comment.sub(xml_text, "", true)

		var re_skill := RegEx.new()
		re_skill.compile("(?is)<Skill\\b([^>]*)>([\\s\\S]*?)</Skill>")
		var re_prop := RegEx.new()
		re_prop.compile("(?is)<Property\\b([^>]*)>([\\s\\S]*?)</Property>")
		var re_stat := RegEx.new()
		re_stat.compile("(?is)<Stat\\b([^>]*)/?>")

		for m_s in re_skill.search_all(clean):
			var s_attrs := _parse_attrs(m_s.get_string(1))
			if not s_attrs.has("name") or not s_attrs.has("type"):
				continue
			var s_type := int(s_attrs["type"])
			var props: Array = []
			for m_p in re_prop.search_all(m_s.get_string(2)):
				var p_attrs := _parse_attrs(m_p.get_string(1))
				if not p_attrs.has("name") or not p_attrs.has("idx"):
					continue
				var stats: Array = []
				for m_st in re_stat.search_all(m_p.get_string(2)):
					var st_attrs := _parse_attrs(m_st.get_string(1))
					if st_attrs.has("level") and st_attrs.has("value"):
						stats.append({
							"level": int(st_attrs["level"]),
							"value": int(st_attrs["value"]),
						})
				props.append({
					"idx": int(p_attrs["idx"]),
					"name": String(p_attrs["name"]),
					"stats": stats,
				})
			skills[s_type] = {
				"type": s_type,
				"name": String(s_attrs["name"]),
				"props": props,
			}
		return not skills.is_empty()

	func get_skill_rank_for_level(skill_type: int, player_level: int, exact_match: bool = false) -> int:
		# CA.exe sub_9C4419: scans prop[0].stats ascending, returns 1-based rank (1..N) or 0 if below min level
		if not skills.has(skill_type):
			return 0
		var props: Array = skills[skill_type]["props"]
		if props.is_empty():
			return 0
		var stats: Array = props[0]["stats"]
		var rank := 0
		for i in range(stats.size()):
			var req_lvl: int = int(stats[i]["level"])
			if player_level < req_lvl:
				break
			if exact_match and player_level != req_lvl:
				continue
			rank = i + 1
		return rank

	func get_required_level_for_rank(skill_type: int, rank_1based: int) -> int:
		# CA.exe sub_9C44A8: returns prop[0].stats[rank - 1].level or 0 if out of range
		if not skills.has(skill_type):
			return 0
		var props: Array = skills[skill_type]["props"]
		if props.is_empty():
			return 0
		var stats: Array = props[0]["stats"]
		if rank_1based < 1 or rank_1based > stats.size():
			return 0
		return int(stats[rank_1based - 1]["level"])

	func get_property_value(skill_type: int, prop_idx: int, rank_1based: int) -> Dictionary:
		# CA.exe sub_9C4399: returns {"ok": true, "value": prop[prop_idx].stats[rank - 1].value} or {"ok": false, "value": 0}
		if not skills.has(skill_type):
			return {"ok": false, "value": 0}
		var props: Array = skills[skill_type]["props"]
		if prop_idx < 0 or prop_idx >= props.size():
			return {"ok": false, "value": 0}
		var stats: Array = props[prop_idx]["stats"]
		if rank_1based < 1 or rank_1based > stats.size():
			return {"ok": false, "value": 0}
		return {"ok": true, "value": int(stats[rank_1based - 1]["value"])}

	func get_property_value_by_level(skill_type: int, prop_idx: int, player_level: int, default_val: int = 0) -> Dictionary:
		# CA.exe sub_9C42F8: scans prop[prop_idx].stats ascending while player_level >= stat.level
		if not skills.has(skill_type):
			return {"ok": false, "value": default_val}
		var props: Array = skills[skill_type]["props"]
		if prop_idx < 0 or prop_idx >= props.size():
			return {"ok": false, "value": default_val}
		var stats: Array = props[prop_idx]["stats"]
		if stats.is_empty():
			return {"ok": false, "value": default_val}
		var out_val := default_val
		for st in stats:
			if player_level < int(st["level"]):
				break
			out_val = int(st["value"])
		return {"ok": true, "value": out_val}

	static func _parse_attrs(attr_str: String) -> Dictionary:
		var out: Dictionary = {}
		var re := RegEx.new()
		re.compile("([A-Za-z0-9_:-]+)\\s*=\\s*\"([^\"]*)\"")
		for m in re.search_all(attr_str):
			out[m.get_string(1).to_lower()] = m.get_string(2)
		return out

static var _rpg_table: CSkillTable = null
static var _table_cache: Dictionary = {} # String -> CSkillTable

static func query_rpg_skill_table() -> CSkillTable:
	# CA.exe CSkillTableMan::QueryRPGSkillTable (0x9C7188)
	if _rpg_table != null:
		return _rpg_table
	var tbl := CSkillTable.new()
	if tbl.load_from_asset(RPG_SKILL_TABLE_PATH):
		_rpg_table = tbl
		return _rpg_table
	return null

static func query_skill_table(table_name: String) -> CSkillTable:
	# CA.exe CSkillTableMan::QuerySkillTable (0x9C7E66)
	var key := CSkillTable.normalize_rel_path(table_name)
	if key.is_empty():
		return null
	if _table_cache.has(key):
		return _table_cache[key] as CSkillTable
	var tbl := CSkillTable.new()
	if tbl.load_from_asset(key):
		_table_cache[key] = tbl
		return tbl
	return null

static func query_loaded_table_names() -> Array[String]:
	# CA.exe CSkillTableMan::QueryLoadedTableName (0x9C7FEF)
	var names: Array[String] = []
	for k in _table_cache.keys():
		names.append(String(k))
	return names

static func clear_cache() -> void:
	_rpg_table = null
	_table_cache.clear()
