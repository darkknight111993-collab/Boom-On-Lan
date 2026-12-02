class_name CMapScriptSprinkler
extends RefCounted

## CMapScriptSprinkler - Pure, headless-testable <mapscript> timeline engine.
## Ported from CA.exe CMapScriptSprinkler (0x7522C6 LoadXML, 0x75058A Update, 0x74FEE2 Reset)
## and host bomb target selection (0x752B44 -> 0x71751A -> 0x6ED146 -> 0x6E3C50).

const SPRINKLER_OWNER_SLOT := 17 # Virtual CGOBombSprinkler slot (0x6E5AC2 / 0x866A7C)
const MS_PER_TICK := 30 # 0x7523fb: v13 /= 30

# Timeline entries sorted by (tick, insertion_order): { "tick": int, "action": Dictionary }
var _timeline: Array[Dictionary] = []
var cur_tick: int = 0

static func is_sprinkler_script(xml_text: String) -> bool:
	return xml_text.contains("<mapscript>") and not xml_text.contains("<ScriptObject")

func reset() -> void:
	# From 0x74FEE2: resets tick counter to 0
	cur_tick = 0

func get_pending_count() -> int:
	return _timeline.size()

func load_xml(xml_text: String) -> bool:
	_timeline.clear()
	cur_tick = 0
	if xml_text.is_empty():
		return false

	# Strip trailing NUL bytes present in some VN map script.xml files (e.g. PangLand15)
	var clean := xml_text.replace("\u0000", "").strip_edges()
	if clean.is_empty():
		return false

	var parser := XMLParser.new()
	if parser.open_buffer(clean.to_utf8_buffer()) != OK:
		return false

	var in_time := false
	var time_tick := 0
	var parsed_any := false

	while parser.read() == OK:
		var ntype := parser.get_node_type()
		if ntype == XMLParser.NODE_ELEMENT:
			var tag := parser.get_node_name().to_lower()
			if tag == "time":
				var ms_str := _get_attr(parser, "ms")
				if not ms_str.is_empty():
					time_tick = int(int(ms_str) / MS_PER_TICK)
					in_time = not parser.is_empty()
					parsed_any = true
			elif in_time:
				var act := _parse_action(tag, parser)
				if not act.is_empty():
					_timeline.append({"tick": time_tick, "action": act})
		elif ntype == XMLParser.NODE_ELEMENT_END:
			if parser.get_node_name().to_lower() == "time":
				in_time = false

	# Stable sort by tick matching std::multimap<int, CMapAction*> (0x75099E)
	_timeline.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["tick"]) < int(b["tick"])
	)
	return parsed_any

func step_tick(is_host: bool = true) -> Array[Dictionary]:
	# From 0x75058A: pop all head nodes with trigger_tick <= cur_tick, then cur_tick += 1
	var fired: Array[Dictionary] = []
	while not _timeline.is_empty():
		var head: Dictionary = _timeline[0]
		if int(head["tick"]) > cur_tick:
			break
		_timeline.remove_at(0)
		var act: Dictionary = head["action"]
		# Host-only guard for CMapActionBomb::Execute (0x752b4d: sub_8EA9B0)
		if str(act.get("type", "")) == "bomb" and not is_host:
			continue
		fired.append(act)
	cur_tick += 1
	return fired

## Collects and shuffles valid bomb target cells matching 0x71751A -> 0x6ED146 -> 0x6E3C50.
static func collect_bomb_targets(
	cols: int,
	rows: int,
	count: int,
	target_col: int,
	target_row: int,
	extend_scope: int,
	is_cell_valid: Callable,
	rng: RandomNumberGenerator = null
) -> Array[Vector2i]:
	var candidates: Array[Vector2i] = []
	if cols <= 0 or rows <= 0 or count <= 0:
		return candidates

	var min_c := 0
	var max_c := cols - 1
	var min_r := 0
	var max_r := rows - 1
	if target_col >= 0 or target_row >= 0 or extend_scope >= 0:
		# 0x6ed1d0..0x6ed254: clamped bounding box around (target_col, target_row)
		min_c = maxi(0, target_col - extend_scope)
		max_c = mini(cols - 1, target_col + extend_scope)
		min_r = maxi(0, target_row - extend_scope)
		max_r = mini(rows - 1, target_row + extend_scope)

	for c in range(min_c, max_c + 1):
		for r in range(min_r, max_r + 1):
			if not is_cell_valid.is_valid() or bool(is_cell_valid.call(c, r)):
				candidates.append(Vector2i(c, r))

	# 0x6ed2a0: std::random_shuffle
	if candidates.size() > 1:
		if rng != null:
			for i in range(candidates.size() - 1, 0, -1):
				var j := rng.randi_range(0, i)
				var tmp := candidates[i]
				candidates[i] = candidates[j]
				candidates[j] = tmp
		else:
			candidates.shuffle()

	if candidates.size() > count:
		candidates.resize(count)
	return candidates

static func _get_attr(parser: XMLParser, attr_name: String) -> String:
	for i in parser.get_attribute_count():
		if parser.get_attribute_name(i).to_lower() == attr_name:
			return parser.get_attribute_value(i)
	return ""

static func _has_all(parser: XMLParser, names: Array[String]) -> bool:
	for n in names:
		if _get_attr(parser, n).is_empty():
			return false
	return true

static func _parse_action(tag: String, parser: XMLParser) -> Dictionary:
	match tag:
		"bomb":
			# 0x750B77: x, y, power, count, state required; targetcol/targetrow/extendscope default -1, damage default 1
			if not _has_all(parser, ["x", "y", "power", "count", "state"]):
				return {}
			var tc_s := _get_attr(parser, "targetcol")
			var tr_s := _get_attr(parser, "targetrow")
			var es_s := _get_attr(parser, "extendscope")
			var dmg_s := _get_attr(parser, "damage")
			return {
				"type": "bomb",
				"x": int(_get_attr(parser, "x")),
				"y": int(_get_attr(parser, "y")),
				"power": int(_get_attr(parser, "power")),
				"count": int(_get_attr(parser, "count")),
				"state": int(_get_attr(parser, "state")),
				"targetcol": int(tc_s) if not tc_s.is_empty() else -1,
				"targetrow": int(tr_s) if not tr_s.is_empty() else -1,
				"extendscope": int(es_s) if not es_s.is_empty() else -1,
				"damage": int(dmg_s) if not dmg_s.is_empty() else 1,
			}
		"item":
			# 0x7513B0: name, count, x, y, targetrow, targetcol, targetcy, targetcx all required
			if not _has_all(parser, ["name", "count", "x", "y", "targetrow", "targetcol", "targetcy", "targetcx"]):
				return {}
			return {
				"type": "item",
				"name": _get_attr(parser, "name"),
				"count": int(_get_attr(parser, "count")),
				"x": int(_get_attr(parser, "x")),
				"y": int(_get_attr(parser, "y")),
				"targetrow": int(_get_attr(parser, "targetrow")),
				"targetcol": int(_get_attr(parser, "targetcol")),
				"targetcy": int(_get_attr(parser, "targetcy")),
				"targetcx": int(_get_attr(parser, "targetcx")),
			}
		"state":
			# 0x751AAD: row, col, repeat, state required; randomidx optional
			if not _has_all(parser, ["row", "col", "repeat", "state"]):
				return {}
			var ridx_s := _get_attr(parser, "randomidx")
			return {
				"type": "state",
				"row": int(_get_attr(parser, "row")),
				"col": int(_get_attr(parser, "col")),
				"state": int(_get_attr(parser, "state")),
				"repeat": int(_get_attr(parser, "repeat")) != 0,
				"randomidx": (int(ridx_s) != 0) if not ridx_s.is_empty() else false,
			}
		"ground":
			# 0x751E82: name, state required
			if not _has_all(parser, ["name", "state"]):
				return {}
			return {
				"type": "ground",
				"name": _get_attr(parser, "name"),
				"state": int(_get_attr(parser, "state")),
			}
		"wave":
			# 0x752084: name required
			var wname := _get_attr(parser, "name")
			if wname.is_empty():
				return {}
			return {"type": "wave", "name": wname}
		"mp3":
			# 0x75218F: name required
			var mname := _get_attr(parser, "name")
			if mname.is_empty():
				return {}
			return {"type": "mp3", "name": mname}
		"airplane":
			# 0x750A6A: count required
			var cnt_s := _get_attr(parser, "count")
			if cnt_s.is_empty():
				return {}
			return {"type": "airplane", "count": int(cnt_s)}
	return {}
