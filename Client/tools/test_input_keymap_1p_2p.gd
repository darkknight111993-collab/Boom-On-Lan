extends SceneTree

## Headless unit tests for Task 28: 1P / 2P Keyboard Mapping, Double-Tap,
## Local Player Indicators (SelfIndicator / StartIndicator), and Login 1P/2P Coordinates.
## Covers TV-KM1..TV-KM6 from docs/migration/specs/input_keymap_1p_2p.md.

const CKeyMapperClass = preload("res://scripts/input/c_key_mapper.gd")
const CGOBomberClass = preload("res://scripts/objects/cgo_bomber.gd")

var _passed := 0
var _failed := 0

func _check(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		printerr("[FAIL] ", msg)

func _init() -> void:
	_test_tv_km1_1p_mode()
	_test_tv_km2_2p_p1_mode()
	_test_tv_km3_2p_p2_mode_and_isolation()
	_test_tv_km4_double_tap_and_selector_hold()
	_test_tv_km5_local_player_indicators()
	_test_tv_km6_login_layout_json()

	print("test_input_keymap_1p_2p: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)

func _test_tv_km1_1p_mode() -> void:
	# Movement: Arrows only; WASD & Numpad 2/4/6/8 rejected
	var m_l: Dictionary = CKeyMapperClass.map_key(KEY_LEFT, KEY_LEFT, KEY_LOCATION_UNSPECIFIED, false)
	var m_u: Dictionary = CKeyMapperClass.map_key(KEY_UP, KEY_UP, KEY_LOCATION_UNSPECIFIED, false)
	var m_r: Dictionary = CKeyMapperClass.map_key(KEY_RIGHT, KEY_RIGHT, KEY_LOCATION_UNSPECIFIED, false)
	var m_d: Dictionary = CKeyMapperClass.map_key(KEY_DOWN, KEY_DOWN, KEY_LOCATION_UNSPECIFIED, false)
	_check(m_l.get("player_idx") == 0 and m_l.get("action") == CKeyMapperClass.ACTION_LEFT, "TV-KM1: 1P Left")
	_check(m_u.get("player_idx") == 0 and m_u.get("action") == CKeyMapperClass.ACTION_UP, "TV-KM1: 1P Up")
	_check(m_r.get("player_idx") == 0 and m_r.get("action") == CKeyMapperClass.ACTION_RIGHT, "TV-KM1: 1P Right")
	_check(m_d.get("player_idx") == 0 and m_d.get("action") == CKeyMapperClass.ACTION_DOWN, "TV-KM1: 1P Down")

	for rejected in [KEY_W, KEY_A, KEY_S, KEY_D, KEY_KP_2, KEY_KP_4, KEY_KP_6, KEY_KP_8]:
		_check(CKeyMapperClass.map_key(rejected, rejected, KEY_LOCATION_UNSPECIFIED, false).is_empty(),
			"TV-KM1: 1P rejects key %d" % rejected)

	# Bomb = Space, Quick Item = L/R Ctrl, Selector = L/R Alt, Slots = 1..6
	var m_sp: Dictionary = CKeyMapperClass.map_key(KEY_SPACE, KEY_SPACE, KEY_LOCATION_UNSPECIFIED, false)
	_check(m_sp.get("player_idx") == 0 and m_sp.get("action") == CKeyMapperClass.ACTION_PLACE_BOMB, "TV-KM1: 1P Space bomb")
	var m_lc: Dictionary = CKeyMapperClass.map_key(KEY_CTRL, KEY_CTRL, KEY_LOCATION_LEFT, false)
	var m_rc: Dictionary = CKeyMapperClass.map_key(KEY_CTRL, KEY_CTRL, KEY_LOCATION_RIGHT, false)
	_check(m_lc.get("player_idx") == 0 and m_lc.get("action") == CKeyMapperClass.ACTION_USE_ITEM, "TV-KM1: 1P L-Ctrl item")
	_check(m_rc.get("player_idx") == 0 and m_rc.get("action") == CKeyMapperClass.ACTION_USE_ITEM, "TV-KM1: 1P R-Ctrl item")
	var m_la: Dictionary = CKeyMapperClass.map_key(KEY_ALT, KEY_ALT, KEY_LOCATION_LEFT, false)
	var m_ra: Dictionary = CKeyMapperClass.map_key(KEY_ALT, KEY_ALT, KEY_LOCATION_RIGHT, false)
	_check(m_la.get("player_idx") == 0 and m_la.get("action") == CKeyMapperClass.ACTION_ITEM_SELECTOR, "TV-KM1: 1P L-Alt selector")
	_check(m_ra.get("player_idx") == 0 and m_ra.get("action") == CKeyMapperClass.ACTION_ITEM_SELECTOR, "TV-KM1: 1P R-Alt selector")
	for i in range(6):
		var ms: Dictionary = CKeyMapperClass.map_key(KEY_1 + i, KEY_1 + i, KEY_LOCATION_UNSPECIFIED, false)
		_check(ms.get("player_idx") == 0 and ms.get("action") == CKeyMapperClass.ACTION_SLOT_1 + i, "TV-KM1: 1P Slot %d" % (i + 1))

func _test_tv_km2_2p_p1_mode() -> void:
	# 2P P1 movement: R/D/F(or V)/G; W/A/S and Space unmapped
	_check(CKeyMapperClass.map_key(KEY_D, KEY_D, KEY_LOCATION_UNSPECIFIED, true) == {"player_idx": 0, "action": 0}, "TV-KM2: 2P P1 D=Left")
	_check(CKeyMapperClass.map_key(KEY_R, KEY_R, KEY_LOCATION_UNSPECIFIED, true) == {"player_idx": 0, "action": 1}, "TV-KM2: 2P P1 R=Up")
	_check(CKeyMapperClass.map_key(KEY_G, KEY_G, KEY_LOCATION_UNSPECIFIED, true) == {"player_idx": 0, "action": 2}, "TV-KM2: 2P P1 G=Right")
	_check(CKeyMapperClass.map_key(KEY_F, KEY_F, KEY_LOCATION_UNSPECIFIED, true) == {"player_idx": 0, "action": 3}, "TV-KM2: 2P P1 F=Down")
	_check(CKeyMapperClass.map_key(KEY_V, KEY_V, KEY_LOCATION_UNSPECIFIED, true) == {"player_idx": 0, "action": 3}, "TV-KM2: 2P P1 V=Down")
	for unmapped in [KEY_W, KEY_A, KEY_S, KEY_SPACE, KEY_E]:
		_check(CKeyMapperClass.map_key(unmapped, unmapped, KEY_LOCATION_UNSPECIFIED, true).is_empty(),
			"TV-KM2: 2P P1 unmapped key %d" % unmapped)

	# 2P P1 actions: L-Shift, L-Ctrl, L-Alt, Z, 1..6
	_check(CKeyMapperClass.map_key(KEY_SHIFT, KEY_SHIFT, KEY_LOCATION_LEFT, true) == {"player_idx": 0, "action": 4}, "TV-KM2: 2P P1 L-Shift bomb")
	_check(CKeyMapperClass.map_key(KEY_CTRL, KEY_CTRL, KEY_LOCATION_LEFT, true) == {"player_idx": 0, "action": 5}, "TV-KM2: 2P P1 L-Ctrl item")
	_check(CKeyMapperClass.map_key(KEY_ALT, KEY_ALT, KEY_LOCATION_LEFT, true) == {"player_idx": 0, "action": 6}, "TV-KM2: 2P P1 L-Alt selector")
	_check(CKeyMapperClass.map_key(KEY_Z, KEY_Z, KEY_LOCATION_UNSPECIFIED, true, true) == {"player_idx": 0, "action": 6}, "TV-KM2: 2P P1 Z selector")
	_check(CKeyMapperClass.get_move_vector_from_keys(0, true, {KEY_D: true}) == Vector2(-1, 0), "TV-KM2: 2P P1 move vec D")
	_check(CKeyMapperClass.get_move_vector_from_keys(0, true, {KEY_W: true}) == Vector2.ZERO, "TV-KM2: 2P P1 W does not move")

func _test_tv_km3_2p_p2_mode_and_isolation() -> void:
	# 2P P2 movement: Arrows; actions: R-Shift, R-Ctrl, R-Alt, /, Ins..PgDn
	_check(CKeyMapperClass.map_key(KEY_LEFT, KEY_LEFT, KEY_LOCATION_UNSPECIFIED, true) == {"player_idx": 1, "action": 0}, "TV-KM3: 2P P2 Left")
	_check(CKeyMapperClass.map_key(KEY_UP, KEY_UP, KEY_LOCATION_UNSPECIFIED, true) == {"player_idx": 1, "action": 1}, "TV-KM3: 2P P2 Up")
	_check(CKeyMapperClass.map_key(KEY_RIGHT, KEY_RIGHT, KEY_LOCATION_UNSPECIFIED, true) == {"player_idx": 1, "action": 2}, "TV-KM3: 2P P2 Right")
	_check(CKeyMapperClass.map_key(KEY_DOWN, KEY_DOWN, KEY_LOCATION_UNSPECIFIED, true) == {"player_idx": 1, "action": 3}, "TV-KM3: 2P P2 Down")
	_check(CKeyMapperClass.map_key(KEY_SHIFT, KEY_SHIFT, KEY_LOCATION_RIGHT, true) == {"player_idx": 1, "action": 4}, "TV-KM3: 2P P2 R-Shift bomb")
	_check(CKeyMapperClass.map_key(KEY_CTRL, KEY_CTRL, KEY_LOCATION_RIGHT, true) == {"player_idx": 1, "action": 5}, "TV-KM3: 2P P2 R-Ctrl item")
	_check(CKeyMapperClass.map_key(KEY_ALT, KEY_ALT, KEY_LOCATION_RIGHT, true) == {"player_idx": 1, "action": 6}, "TV-KM3: 2P P2 R-Alt selector")
	_check(CKeyMapperClass.map_key(KEY_SLASH, KEY_SLASH, KEY_LOCATION_UNSPECIFIED, true, true) == {"player_idx": 1, "action": 6}, "TV-KM3: 2P P2 / selector")

	var p2_slots := [KEY_INSERT, KEY_HOME, KEY_PAGEUP, KEY_DELETE, KEY_END, KEY_PAGEDOWN]
	for i in range(p2_slots.size()):
		var r: Dictionary = CKeyMapperClass.map_key(p2_slots[i], p2_slots[i], KEY_LOCATION_UNSPECIFIED, true)
		_check(r == {"player_idx": 1, "action": CKeyMapperClass.ACTION_SLOT_1 + i}, "TV-KM3: 2P P2 slot %d" % (i + 1))

	# Zero bleed: Enter, Q, C, Numpad 2/4/6/8 are NOT mapped
	for bad in [KEY_ENTER, KEY_Q, KEY_C, KEY_KP_2, KEY_KP_4, KEY_KP_6, KEY_KP_8]:
		_check(CKeyMapperClass.map_key(bad, bad, KEY_LOCATION_UNSPECIFIED, true).is_empty(),
			"TV-KM3: 2P rejects %d" % bad)

func _test_tv_km4_double_tap_and_selector_hold() -> void:
	var km := CKeyMapperClass.new()
	var r1: Dictionary = km.map_key_down(KEY_RIGHT, KEY_RIGHT, KEY_LOCATION_UNSPECIFIED, false, 10, false)
	var r2: Dictionary = km.map_key_down(KEY_RIGHT, KEY_RIGHT, KEY_LOCATION_UNSPECIFIED, false, 15, false) # delta 5 < 6
	var r3: Dictionary = km.map_key_down(KEY_RIGHT, KEY_RIGHT, KEY_LOCATION_UNSPECIFIED, false, 22, false) # delta 7 >= 6
	_check(r1.get("action") == 2, "TV-KM4: first tap Right -> 2")
	_check(r2.get("action") == 19, "TV-KM4: double-tap Right within 6 ticks -> 19 (2+17)")
	_check(r3.get("action") == 2, "TV-KM4: slow tap Right >= 6 ticks -> 2")

	# Selector hold check (0x8DDF4B)
	_check(CKeyMapperClass.is_item_selector_held(0, false, true, false, false, false), "TV-KM4: 1P L-Alt held")
	_check(CKeyMapperClass.is_item_selector_held(0, true, false, false, true, false, true), "TV-KM4: 2P P1 Z held in-game")
	_check(not CKeyMapperClass.is_item_selector_held(0, true, false, true, false, true, true), "TV-KM4: 2P P2 keys do not hold P1")
	_check(CKeyMapperClass.is_item_selector_held(1, true, false, false, false, true, true), "TV-KM4: 2P P2 / held in-game")

func _test_tv_km5_local_player_indicators() -> void:
	var b1 := CGOBomberClass.new()
	b1.set_local_player(0, false)
	_check(b1.local_player_index == 0, "TV-KM5: 1P local_player_index == 0")
	_check(b1.self_indicator_sprite == "Game/SelfIndicator", "TV-KM5: 1P SelfIndicator sprite")
	_check(b1.start_indicator_adjust_sprite == "Game/StartIndicator", "TV-KM5: 1P StartIndicator sprite")
	_check(b1.start_indicator_static_sprite == "", "TV-KM5: 1P StartIndicator has no static layer")

	b1.set_local_player(0, true)
	_check(b1.self_indicator_sprite == "Game/SelfIndicator00", "TV-KM5: 2P P1 SelfIndicator00")
	_check(b1.start_indicator_adjust_sprite == "Game/StartIndicator1P_LayerAdjust", "TV-KM5: 2P P1 StartIndicator1P_LayerAdjust")
	_check(b1.start_indicator_static_sprite == "Game/StartIndicator1P_LayerStatic", "TV-KM5: 2P P1 StartIndicator1P_LayerStatic")

	var b2 := CGOBomberClass.new()
	b2.set_local_player(1, true)
	_check(b2.local_player_index == 1, "TV-KM5: 2P P2 local_player_index == 1")
	_check(b2.self_indicator_sprite == "Game/SelfIndicator01", "TV-KM5: 2P P2 SelfIndicator01")
	_check(b2.start_indicator_adjust_sprite == "Game/StartIndicator2P_LayerAdjust", "TV-KM5: 2P P2 StartIndicator2P_LayerAdjust")
	_check(b2.start_indicator_static_sprite == "Game/StartIndicator2P_LayerStatic", "TV-KM5: 2P P2 StartIndicator2P_LayerStatic")

	# Offsets from 0x59EA9D and 0x595E9D
	_check(CGOBomberClass.get_self_indicator_offset(false) == Vector2(20.0, -62.0), "TV-KM5: SelfIndicator standing offset (20, -62)")
	_check(CGOBomberClass.get_self_indicator_offset(true) == Vector2(20.0, -87.0), "TV-KM5: SelfIndicator mounted offset (20, -87)")
	_check(CGOBomberClass.get_start_indicator_y(100.0) == 50.0, "TV-KM5: StartIndicator y=100 -> 50")
	_check(CGOBomberClass.get_start_indicator_y(40.0) == 19.0, "TV-KM5: StartIndicator y=40 clamped to 19")

	# Verify top-left drawing (centered=false) & frame.offset subtraction (sub_A26F80 / 0x595E9D)
	b1._ready()
	_check(not b1.sp_indicator.centered and not b1.sp_indicator_static.centered, "TV-KM5: indicator sprites use centered=false")
	b1.map_origin = Vector2(20, 41)
	b1.position = Vector2(20, 80) # row 0 -> local_y = 39 -> clamped to 19 -> sy = -20
	b1.alive = true
	b1.start_ticks = 78
	b1.anim_frame = 0
	var sdb: Object = preload("res://scripts/sprite_db.gd").new()
	b1._update_local_indicator_visual(sdb)
	_check(b1.sp_indicator.position == Vector2(-8.0, -92.0), "TV-KM5: StartIndicator row 0 top-left = (0,-20) - (8,72) = (-8,-92)")
	_check(b1.sp_indicator_static.position == Vector2(10.0, -69.0), "TV-KM5: StartIndicator1P_LayerStatic row 0 top-left = (0,-20) - (-10,49) = (10,-69)")
	b1.start_ticks = 0
	b1._update_local_indicator_visual(sdb)
	_check(b1.sp_indicator.position == Vector2(13.0, -107.0), "TV-KM5: SelfIndicator00 standing top-left = (20,-62) - (7,45) = (13,-107)")
	sdb.free()

	b1.free()
	b2.free()

func _test_tv_km6_login_layout_json() -> void:
	var f := FileAccess.open("res://data/screens/login.json", FileAccess.READ)
	_check(f != null, "TV-KM6: login.json opens")
	if f == null:
		return
	var data: Dictionary = JSON.parse_string(f.get_as_text())
	f.close()
	var by_id: Dictionary = {}
	for el in data.get("elements", []):
		if el is Dictionary and el.has("id"):
			by_id[str(el["id"])] = el
	_check(int(by_id["log_table"]["x"]) == 188 and int(by_id["log_table"]["y"]) == 411, "TV-KM6: LO_LogTable00 (188,411)")
	_check(int(by_id["btn_1p"]["x"]) == 194 and int(by_id["btn_1p"]["y"]) == 435, "TV-KM6: LO_Bt1P (194,435)")
	_check(int(by_id["btn_2p"]["x"]) == 529 and int(by_id["btn_2p"]["y"]) == 435, "TV-KM6: LO_Bt2P (529,435)")
	_check(int(by_id["user_id"]["x"]) == 408 and int(by_id["user_id"]["y"]) == 466, "TV-KM6: user_id (408,466)")
	_check(int(by_id["password"]["x"]) == 408 and int(by_id["password"]["y"]) == 491, "TV-KM6: password (408,491)")
	_check(int(by_id["btn_login"]["x"]) == 405 and int(by_id["btn_login"]["y"]) == 558, "TV-KM6: BtOk (405,558)")
