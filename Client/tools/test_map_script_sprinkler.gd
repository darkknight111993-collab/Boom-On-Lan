extends SceneTree

const CMapScriptSprinklerClass = preload("res://scripts/modes/c_map_script_sprinkler.gd")
const CGOBombClass = preload("res://scripts/objects/cgo_bomb.gd")

func _init() -> void:
	print("[TEST] Running Map Script Sprinkler tests (TV-SPK1..TV-SPK4)...")

	# TV-SPK1: PangLand15 real script.xml + map.json opening volley
	var script_bytes := FileAccess.get_file_as_bytes("res://Assets/fx/Map/PangLand15/script.xml")
	assert(not script_bytes.is_empty(), "TV-SPK1: PangLand15/script.xml must exist")
	var script_xml := script_bytes.get_string_from_utf8()
	assert(CMapScriptSprinklerClass.is_sprinkler_script(script_xml), "TV-SPK1: PangLand15 is sprinkler script")

	var spk := CMapScriptSprinklerClass.new()
	assert(spk.load_xml(script_xml), "TV-SPK1: load_xml must succeed")

	# Tick 0 (ms=0): mp3/ChangeTime + state(6,6,1)
	var t0 := spk.step_tick(true)
	assert(t0.size() == 2, "TV-SPK1: tick 0 fires 2 actions (got %d)" % t0.size())
	assert(t0[0]["type"] == "mp3" and t0[0]["name"] == "mp3/ChangeTime", "TV-SPK1: tick 0 mp3")
	assert(t0[1]["type"] == "state" and int(t0[1]["state"]) == 1, "TV-SPK1: tick 0 state=1")

	# Advance to tick 66 (2000 / 30 = 66): 1 state + 53 wave + 53 bomb = 107 actions
	var t66: Array[Dictionary] = []
	for _i in range(65):
		var step_acts := spk.step_tick(true)
		t66.append_array(step_acts)
	var fire66 := spk.step_tick(true)
	assert(fire66.size() == 107, "TV-SPK1: tick 66 (ms=2000) fires 107 actions (got %d)" % fire66.size())

	var bomb_acts: Array[Dictionary] = []
	for a in fire66:
		if a["type"] == "bomb":
			bomb_acts.append(a)
	assert(bomb_acts.size() == 53, "TV-SPK1: 53 bomb actions at ms=2000")

	# Load PangLand15 map.json and verify 52/53 valid targets and 104/104 breakable blocks hit
	var map_txt := FileAccess.get_file_as_string("res://Assets/fx/Map/PangLand15/map.json")
	var map_json: Dictionary = JSON.parse_string(map_txt)
	var grid: Array = map_json["grid"]
	var valid_targets: Array[Vector2i] = []
	for ba in bomb_acts:
		var res := CMapScriptSprinklerClass.collect_bomb_targets(
			15, 13, int(ba["count"]),
			int(ba["targetcol"]), int(ba["targetrow"]), int(ba["extendscope"]),
			func(c: int, r: int) -> bool:
				var oid := int(grid[r][c].get("object", -1))
				return oid < 0
		)
		valid_targets.append_array(res)
	assert(valid_targets.size() == 52, "TV-SPK1: 52/53 valid empty targets (11,9 has Movable01), got %d" % valid_targets.size())

	var breakable_ids := [1859, 1860, 1863, 1864]
	var total_breakable := 0
	var hit_set := {}
	for r in range(13):
		for c in range(15):
			if int(grid[r][c].get("object", -1)) in breakable_ids:
				total_breakable += 1
	for tc in valid_targets:
		for d in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nc: Vector2i = tc + d
			if nc.x >= 0 and nc.x < 15 and nc.y >= 0 and nc.y < 13:
				if int(grid[nc.y][nc.x].get("object", -1)) in breakable_ids:
					hit_set[nc] = true
	assert(total_breakable == 104 and hit_set.size() == 104, "TV-SPK1: 104/104 breakable blocks hit (got %d/%d)" % [hit_set.size(), total_breakable])
	print("  [PASS] TV-SPK1: PangLand15 opening volley (53 bombs -> 52 valid -> 104/104 blocks)")

	# TV-SPK2: PangLand00 starts with BreakTime at tick 0, first bomb at ms=28000 (tick 933)
	var p00_xml := FileAccess.get_file_as_bytes("res://Assets/fx/Map/PangLand00/script.xml").get_string_from_utf8()
	var spk00 := CMapScriptSprinklerClass.new()
	assert(spk00.load_xml(p00_xml), "TV-SPK2: PangLand00 load_xml")
	var p00_t0 := spk00.step_tick(true)
	assert(p00_t0[0]["type"] == "mp3" and p00_t0[0]["name"] == "mp3/BreakTime", "TV-SPK2: PangLand00 starts with BreakTime")
	print("  [PASS] TV-SPK2: PangLand00 starts with BreakTime at tick 0")

	# TV-SPK3: Host-only guard (non-host skips bomb actions, keeps visual/audio actions)
	var spk_client := CMapScriptSprinklerClass.new()
	spk_client.load_xml("<mapscript><time ms=\"0\"><wave name=\"wave/SprinklerBomb\"/><bomb x=\"10\" y=\"20\" count=\"2\" power=\"1\" state=\"3\"/></time></mapscript>")
	var client_acts := spk_client.step_tick(false)
	assert(client_acts.size() == 1 and client_acts[0]["type"] == "wave", "TV-SPK3: non-host skips bomb execution (0x752b4d)")
	print("  [PASS] TV-SPK3: Host-only guard on <bomb> execution (0x752B44)")

	# TV-SPK4: CGOBomb state=2 arc lookup tables (0x590A6C / 0xE2E5F0..0xE2E6E8)
	assert(CGOBombClass.get_sprinkler_arc_z(1, 0) == -33 and CGOBombClass.get_sprinkler_arc_z(1, 9) == -18, "TV-SPK4: phase 1 arc Z")
	assert(CGOBombClass.get_sprinkler_arc_z(2, 4) == -85 and CGOBombClass.get_sprinkler_arc_z(2, 11) == -18, "TV-SPK4: phase 2 arc Z")
	assert(CGOBombClass.get_sprinkler_arc_z(3, 2) == -20 and CGOBombClass.get_sprinkler_arc_z(4, 3) == -17, "TV-SPK4: phase 3/4 arc Z")
	print("  [PASS] TV-SPK4: CGOBomb state=2 arc lookup tables (0x590A6C)")

	print("[TEST] All Map Script Sprinkler tests passed!")
	quit(0)
