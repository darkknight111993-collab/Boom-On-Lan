extends SceneTree

## Headless verification for Full Character Roster (0x97124a CBomberAttr::Load + 0x5c9741).
## Covers TV-CR1..TV-CR4.

const CGOBomberBaseClass = preload("res://scripts/objects/cgo_bomber_base.gd")

var _failures: int = 0

func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures += 1
		printerr("[FAIL] ", msg)
	else:
		print("[PASS] ", msg)

func _initialize() -> void:
	_test_tv_cr1_bomber_attr_exact()
	_test_tv_cr2_static_only_rule()
	_test_tv_cr3_variant_loading()
	_test_tv_cr4_shop_catalog_19_playable()
	_test_tv_cr5_canonical_names_and_composite()
	_test_tv_cr6_sprite_db_special_states_and_portraits()

	if _failures > 0:
		printerr("FAILED: %d assertion(s) failed." % _failures)
		quit(1)
	else:
		print("ALL CHARACTER ROSTER TESTS PASSED.")
		quit(0)

func _test_tv_cr1_bomber_attr_exact() -> void:
	var f_src := FileAccess.open("res://Assets/fx/Attr/BomberAttr/bomber_attr.json", FileAccess.READ)
	_assert(f_src != null, "TV-CR1: Assets/fx/Attr/BomberAttr/bomber_attr.json readable")
	var src: Dictionary = JSON.parse_string(f_src.get_as_text())
	var src_chars: Array = src.get("characters", [])
	_assert(src_chars.size() == 41, "TV-CR1: bomber_attr.json has all 41 original characters")

	var by_name: Dictionary = {}
	for e in src_chars:
		var nm := String(e["name"])
		if by_name.has(nm):
			continue
		var ex: Array = e.get("extra", [0, 0, 0])
		by_name[nm] = [
			int(e.get("type", 0)),
			int(e.get("speed_init", 0)),
			int(e.get("speed_max", 0)),
			int(e.get("bombs_init", 0)),
			mini(int(e.get("bombs_max", 0)), 10),
			int(e.get("power_init", 0)),
			int(e.get("power_max", 0)),
			int(ex[0]),
			int(ex[1]),
			int(ex[2]),
		]

	# Verify exact original stats for C08, C09 (previously buggy), C11, C16, C18, N07, Z01, B01
	_assert(by_name.get("Character/C08", []) == [5, 6, 10, 2, 9, 1, 7, 10, 100, 7], "TV-CR1: C08 exact original stats (speed 6..10, bombs 2..9, power 1..7)")
	_assert(by_name.get("Character/C09", []) == [5, 5, 10, 3, 9, 1, 7, 9, 100, 7], "TV-CR1: C09 exact original stats (speed 5..10, bombs 3..9, power 1..7)")
	_assert(by_name.get("Character/C11", []) == [2, 5, 9, 2, 8, 1, 9, 10, 100, 7], "TV-CR1: C11 exact original stats")
	_assert(by_name.get("Character/C16", []) == [1, 5, 9, 2, 9, 2, 8, 10, 100, 9], "TV-CR1: C16 exact original stats")
	_assert(by_name.get("Character/C18", []) == [2, 6, 10, 2, 9, 2, 8, 10, 100, 7], "TV-CR1: C18 exact original stats")
	_assert(by_name.get("Character/N07", []) == [3, 7, 10, 3, 10, 3, 10, 10, 100, 9], "TV-CR1: N07 exact original stats (bombs_max <= 10)")
	_assert(by_name.get("Character/Z01", []) == [4, 4, 9, 1, 9, 3, 7, 10, 100, 9], "TV-CR1: Z01 exact original stats")
	_assert(by_name.get("Character/B01", []) == [6, 4, 9, 1, 9, 3, 7, 10, 100, 9], "TV-CR1: B01 exact original stats")

func _test_tv_cr2_static_only_rule() -> void:
	for sc in ["Z01", "N07", "N08", "N18", "B01", "N19", "Character/Z01", "Character/B01"]:
		_assert(CGOBomberBaseClass.is_static_only_character(sc), "TV-CR2: %s is static-only (0x5C9B5A)" % sc)
	for tc in ["C00", "C08", "C11", "C16", "C18", "N01", "N06", "Character/C18"]:
		_assert(not CGOBomberBaseClass.is_static_only_character(tc), "TV-CR2: %s uses LayerAdjust + LayerStatic" % tc)

func _test_tv_cr3_variant_loading() -> void:
	var s_c11_b: Array = CGOBomberBaseClass.get_char_states("C11", "B")
	var s_c18_c: Array = CGOBomberBaseClass.get_char_states("C18", "C")
	var s_c00_b: Array = CGOBomberBaseClass.get_char_states("C00", "B") # fallback to _A
	var s_n01: Array = CGOBomberBaseClass.get_char_states("N01", "A")
	var s_b01: Array = CGOBomberBaseClass.get_char_states("B01", "A")
	_assert(not s_c11_b.is_empty(), "TV-CR3: C11_B states loaded from objecttable.json")
	_assert(not s_c18_c.is_empty(), "TV-CR3: C18_C states loaded from objecttable.json")
	_assert(not s_c00_b.is_empty(), "TV-CR3: C00_B falls back cleanly to C00_A")
	_assert(not s_n01.is_empty() and not s_b01.is_empty(), "TV-CR3: N01_A & B01_A states loaded")

func _test_tv_cr4_shop_catalog_19_playable() -> void:
	var f := FileAccess.open("res://data/shop_catalog.json", FileAccess.READ)
	_assert(f != null, "TV-CR4: shop_catalog.json readable")
	var sc: Array = JSON.parse_string(f.get_as_text())
	var char_codes := {}
	for it in sc:
		if String(it.get("slot_type", "")) == "character":
			char_codes[String(it.get("item_code", ""))] = true
	_assert(char_codes.size() == 19, "TV-CR4: all 19 playable characters (C00..C18) in shop_catalog.json (got %d)" % char_codes.size())
	for i in 19:
		var code := "Character/C%02d" % i
		_assert(char_codes.has(code), "TV-CR4: %s present in shop_catalog.json" % code)

func _test_tv_cr5_canonical_names_and_composite() -> void:
	var f := FileAccess.open("res://data/shop_catalog.json", FileAccess.READ)
	var sc: Array = JSON.parse_string(f.get_as_text())
	var names_by_code := {}
	for it in sc:
		if String(it.get("slot_type", "")) == "character":
			names_by_code[String(it.get("item_code", ""))] = String(it.get("name_vn", ""))
	_assert(String(names_by_code.get("Character/C10", "")).contains("Luxury Marid"), "TV-CR5: C10 = Luxury Marid (0x652fb0)")
	_assert(String(names_by_code.get("Character/C11", "")).contains("Luxury Kephi"), "TV-CR5: C11 = Luxury Kephi (0x652fdc)")
	_assert(String(names_by_code.get("Character/C12", "")).contains("Super Uni"), "TV-CR5: C12 = Super Uni (0x653008)")
	_assert(String(names_by_code.get("Character/C13", "")).contains("Luxury Dao"), "TV-CR5: C13 = Luxury Dao (0x653034)")
	_assert(String(names_by_code.get("Character/C16", "")).contains("Fighter C16"), "TV-CR5: C16 = Võ Sĩ (Fighter C16)")
	_assert(String(names_by_code.get("Character/C17", "")).contains("Super Bazzi"), "TV-CR5: C17 = Super Bazzi (0x653060)")
	_assert(String(names_by_code.get("Character/C18", "")).contains("Super Sue"), "TV-CR5: C18 = Super Sue (0x65308b)")

func _test_tv_cr6_sprite_db_special_states_and_portraits() -> void:
	var sdb_script := load("res://scripts/sprite_db.gd")
	var sdb = sdb_script.new()
	sdb.root = "res://Assets/fx"

	var f_ghost: Dictionary = sdb.get_character_frame("C00", "Ghost", 0)
	var f_ghost_io: Dictionary = sdb.get_character_frame("C00", "GhostInOut", 1)
	var snow_act: String = CGOBomberBaseClass.extract_action_from_sprite("Character/SnowDying_A")
	_assert(snow_act == "SnowDying", "TV-CR6: extract_action_from_sprite('Character/SnowDying_A') == 'SnowDying'")
	var f_snow_die: Dictionary = sdb.get_character_frame("C00", snow_act, 0)
	var f_snow_spin: Dictionary = sdb.get_character_frame("C00", "SnowSpinDown", 0)
	var f_b01_walk: Dictionary = sdb.get_character_frame("B01", "WalkDown", 0)
	var f_b01_blink: Dictionary = sdb.get_character_frame("B01", "Blink", 0)
	var f_c16_atk: Dictionary = sdb.get_character_frame("C16", "Attack", 0)
	var f_z01_stone: Dictionary = sdb.get_character_frame("Z01", "Stone", 0)
	var p_alive = sdb.get_character_portrait("C00", false)
	var p_dead = sdb.get_character_portrait("C00", true)
	var p_b01 = sdb.get_character_portrait("B01", false)

	_assert(not f_ghost.is_empty() and f_ghost.get("static_texture") != null, "TV-CR6: C00 Ghost resolves directly")
	_assert(not f_ghost_io.is_empty() and f_ghost_io.get("static_texture") != null, "TV-CR6: C00 GhostInOut resolves directly")
	_assert(not f_snow_die.is_empty() and f_snow_die.get("static_texture") != null, "TV-CR6: shared SnowDying resolves without prefix")
	_assert(not f_snow_spin.is_empty() and f_snow_spin.get("static_texture") != null, "TV-CR6: shared SnowSpinDown resolves without prefix")
	_assert(not f_b01_walk.is_empty() and f_b01_walk.get("static_texture") != null, "TV-CR6: B01 WalkDown resolves WalkingDown")
	_assert(not f_b01_blink.is_empty() and f_b01_blink.get("static_texture") != null, "TV-CR6: B01 Blink resolves without _A")
	_assert(not f_c16_atk.is_empty() and f_c16_atk.get("static_texture") != null, "TV-CR6: C16 Attack resolves directly")
	_assert(not f_z01_stone.is_empty() and f_z01_stone.get("static_texture") != null, "TV-CR6: Z01 Stone resolves directly")
	_assert(p_alive != null and p_dead != null and p_b01 != null, "TV-CR6: Portrait & PortraitDie textures resolve for C00 & B01")
	sdb.free()
