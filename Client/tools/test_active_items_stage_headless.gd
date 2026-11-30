extends SceneTree

const CItemAttrClass = preload("res://scripts/objects/citem_attr.gd")
const CGOBomberClass = preload("res://scripts/objects/cgo_bomber.gd")
const SpriteDBScript = preload("res://scripts/sprite_db.gd")

const FIXTURE_PATH := "res://data/test_active_items_session.json"

func _init() -> void:
	print("[TEST] Verifying Task 15: Real Arena Session Fixture & 33 Active Item Types...")
	var sdb := SpriteDBScript.new()
	assert(FileAccess.file_exists(FIXTURE_PATH), "Missing %s" % FIXTURE_PATH)
	var cfg: Variant = JSON.parse_string(FileAccess.get_file_as_string(FIXTURE_PATH))
	assert(cfg is Dictionary, "Fixture JSON must be a Dictionary")
	assert(int(cfg.get("selected_component_id", -1)) == 0, "Expected Arena/Classic MODE_DEFAULT (0)")
	assert(str(cfg.get("game_mode", "")) == "normal", "Expected normal Arena mode")
	assert(bool(cfg.get("spawn_p2_enabled", true)) == false, "Expected NPC/bot P2 disabled")
	assert(bool(cfg.get("spawn_monsters_enabled", true)) == false, "Expected monsters disabled")

	CItemAttrClass.load_data()
	assert(CItemAttrClass.get_item_count() == 269, "Expected 269 items from Assets ItemAttr")

	var spawn_items: Array = cfg.get("map_spawn_items", [])
	assert(spawn_items.size() >= 33, "Expected >= 33 map_spawn_items")

	var covered_types: Dictionary = {}
	var bomber := CGOBomberClass.new()
	bomber.setup(0, "ArenaTester", "Character/C00", 1, 1, Color.RED)
	bomber.start_ticks = 0

	for code_v in spawn_items:
		var code: String = str(code_v)
		var info: Dictionary = CItemAttrClass.get_item_info(code)
		assert(not info.is_empty(), "Missing CItemAttr info for %s" % code)
		var vals: Array = info.get("values", info.get("fields", []))
		var chg: int = int(vals[1]) if vals.size() > 1 else 0
		var itype: int = int(vals[2]) if vals.size() > 2 else 0
		assert(chg > 0, "Expected active item charges > 0 for %s" % code)
		var sp_path: String = str(info.get("name2", ""))
		var f: Dictionary = sdb.get_frame(sp_path, 0)
		assert(not f.is_empty(), "Missing SpriteDB frame for %s (%s)" % [code, sp_path])
		covered_types[itype] = code

		bomber.item_box.clear()
		bomber.apply_item(code)
		assert(bomber.item_box.get_count_by_type(itype) >= 1, "apply_item(%s) did not store type %d in CGOItemBox" % [code, itype])

	assert(covered_types.size() == 33, "Expected all 33 active item_types covered, got %d" % covered_types.size())
	bomber.free()
	sdb.free()
	print("  [PASS] Fixture JSON valid (Arena MODE_DEFAULT=0, %s, no NPC) & all 33/33 active item_types verified!" % str(cfg.get("selected_map", "")))
	print("[TEST] TASK 15 REAL ARENA ACTIVE ITEMS LAUNCHER VERIFIED!")
	quit(0)
