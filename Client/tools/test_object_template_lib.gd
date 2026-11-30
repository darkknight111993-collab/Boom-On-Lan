extends SceneTree

const CGameObjectTemplateLibClass = preload("res://scripts/object_table.gd")
const CGOBomberBaseClass = preload("res://scripts/objects/cgo_bomber_base.gd")
const CGOBossMonClass = preload("res://scripts/objects/cgo_boss_mon.gd")
const CGOExplosionClass = preload("res://scripts/objects/cgo_explosion.gd")

var _failed: int = 0


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		push_error("[FAIL] " + msg)
		_failed += 1


func _init() -> void:
	print("[TEST] Running CGameObjectTemplateLib tests (TV-OTL1..TV-OTL4)...")

	# TV-OTL1: Single-parse guarantee across all consumers (0x5C689C)
	var entry4: Dictionary = CGameObjectTemplateLibClass.get_by_id(4)
	var flame_st: Array = CGameObjectTemplateLibClass.get_states("Flame/Flame")
	var c00_by_id: Array = CGameObjectTemplateLibClass.get_bomber_states(0)
	var c01_by_str: Array = CGameObjectTemplateLibClass.get_bomber_states("C01")
	var mon_st: Array = CGOBossMonClass.get_monster_ot_states("Game/MonTurtle")
	_assert(CGameObjectTemplateLibClass.get_load_count() == 1, "TV-OTL1: objecttable.json parsed exactly once")
	_assert(not entry4.is_empty(), "TV-OTL1: entry id=4 loaded")
	print("  [PASS] TV-OTL1: Single-parse guarantee across all callers (0x5C689C)")

	# TV-OTL2: Bidirectional id <-> name lookup (0x5C5965 / 0x5C6D04)
	_assert(CGameObjectTemplateLibClass.get_obj_name(4) == "Bomb/BasicBomb", "TV-OTL2: id 4 -> Bomb/BasicBomb")
	_assert(CGameObjectTemplateLibClass.get_id_by_name("Bomb/BasicBomb") == 4, "TV-OTL2: Bomb/BasicBomb -> 4")
	_assert(CGameObjectTemplateLibClass.get_id_by_name("bomb/basicbomb") == 4, "TV-OTL2: case-insensitive lookup -> 4")
	_assert(CGameObjectTemplateLibClass.get_id_by_name("NonExistent/Template") == -1, "TV-OTL2: missing -> -1")
	print("  [PASS] TV-OTL2: Bidirectional id <-> name lookup (0x5C5965 / 0x5C6D04)")

	# TV-OTL3: Bomber lookup by int char_id and String code (0x5C8CCA)
	var c00_by_str: Array = CGOBomberBaseClass.get_char_states("C00")
	_assert(c00_by_id.size() == 90, "TV-OTL3: char_id 0 has 90 states")
	_assert(c00_by_id == c00_by_str, "TV-OTL3: int char_id 0 matches String C00")
	_assert(c01_by_str.size() == 90, "TV-OTL3: C01 has 90 states")
	var bomber: Node = CGOBomberBaseClass.new()
	bomber.load_bomber_states(0)
	_assert(bomber.ot_states.size() == 90, "TV-OTL3: CGOBomberBase.load_bomber_states(0) loads 90 states")
	bomber.free()
	print("  [PASS] TV-OTL3: Bomber lookup by int char_id & String code (0x5C8CCA)")

	# TV-OTL4: Flame, Monster & NameTable templates (0x5C8694 / 0x5C7010)
	_assert(not flame_st.is_empty(), "TV-OTL4: Flame/Flame states loaded")
	_assert(not mon_st.is_empty(), "TV-OTL4: Game/MonTurtle states loaded")
	var nt: Array[String] = CGOBossMonClass.get_nametable_names()
	_assert(not nt.is_empty(), "TV-OTL4: NameTable/data.xml loaded")
	var exp: Node = CGOExplosionClass.new()
	exp.setup(2, 2, 0, 0)
	_assert(not exp.current_frames.is_empty(), "TV-OTL4: CGOExplosion loads Flame/Flame from shared cache")
	exp.free()
	_assert(CGameObjectTemplateLibClass.get_load_count() == 1, "TV-OTL4: load_count still 1 after all consumers")
	print("  [PASS] TV-OTL4: Flame, Monster & NameTable templates (0x5C8694 / 0x5C7010)")

	if _failed > 0:
		print("[TEST] FAILED (%d failures)" % _failed)
		quit(1)
	else:
		print("[TEST] ALL OBJECT TEMPLATE LIB TESTS PASSED!")
		quit(0)
