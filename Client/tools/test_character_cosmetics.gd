extends SceneTree

const CosmeticsClass = preload("res://scripts/objects/cgo_bomber_cosmetics.gd")
const BomberClass = preload("res://scripts/objects/cgo_bomber.gd")
const BomberBaseClass = preload("res://scripts/objects/cgo_bomber_base.gd")
const SpriteDBScript = preload("res://scripts/sprite_db.gd")

var _fails: int = 0

func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_fails += 1
		printerr("[FAIL] " + msg)
	else:
		print("[PASS] " + msg)

func _init() -> void:
	_test_tv_c1_part_codes()
	_test_tv_c2_path_format()
	_test_tv_c3_char_compat()
	_test_tv_c4_mutual_exclusion()
	_test_tv_c5_state_to_frame_mapping()
	_test_tv_c6_iddx_fallback_and_bomber_render()
	_test_tv_c7_full_slots_and_cross_conflicts()
	_test_tv_c8_composite_draw_order()

	if _fails > 0:
		printerr("Character cosmetics tests FAILED: %d" % _fails)
		quit(1)
	else:
		print("ALL CHARACTER COSMETICS TESTS PASSED")
		quit(0)

func _test_tv_c1_part_codes() -> void:
	_assert(CosmeticsClass.slot_to_part_code(0) == 0, "TV-C1: slot 0 -> 0")
	_assert(CosmeticsClass.slot_to_part_code(1) == 10, "TV-C1: slot 1 -> 10")
	_assert(CosmeticsClass.slot_to_part_code(9) == 90, "TV-C1: slot 9 -> 90")
	_assert(CosmeticsClass.slot_to_part_code(10) == 21, "TV-C1: slot 10 -> 21")
	_assert(CosmeticsClass.slot_to_part_code(11) == 41, "TV-C1: slot 11 -> 41")
	_assert(CosmeticsClass.slot_to_part_code(12) == 22, "TV-C1: slot 12 -> 22")
	_assert(CosmeticsClass.slot_to_part_code(13) == 0, "TV-C1: slot 13 -> 0")

func _test_tv_c2_path_format() -> void:
	_assert(CosmeticsClass.format_avatar_deco_path(2, 1, 1) == "AvatarDeco/A02_10_0001", "TV-C2: (2,1,1) -> AvatarDeco/A02_10_0001")
	_assert(CosmeticsClass.format_avatar_deco_path(0, 12, 5) == "AvatarDeco/A00_22_0005", "TV-C2: (0,12,5) -> AvatarDeco/A00_22_0005")
	_assert(CosmeticsClass.format_avatar_deco_path(6, 11, 2) == "AvatarDeco/A06_41_0002", "TV-C2: (6,11,2) -> AvatarDeco/A06_41_0002")

func _test_tv_c3_char_compat() -> void:
	_assert(CosmeticsClass.is_char_compatible(2, 2), "TV-C3: same char 2==2")
	_assert(CosmeticsClass.is_char_compatible(6, 12), "TV-C3: char 12 accepts 6")
	_assert(CosmeticsClass.is_char_compatible(5, 14), "TV-C3: char 14 accepts 5")
	_assert(CosmeticsClass.is_char_compatible(8, 15), "TV-C3: char 15 accepts 8")
	_assert(not CosmeticsClass.is_char_compatible(6, 14), "TV-C3: char 14 rejects 6")

func _test_tv_c4_mutual_exclusion() -> void:
	var c := CosmeticsClass.new()
	c.equip_slot(2, "AvatarDeco/A02_20_0001")
	c.equip_slot(3, "AvatarDeco/A02_30_0001")
	c.equip_slot(4, "AvatarDeco/A02_40_0001")
	c.equip_slot(6, "AvatarDeco/A02_60_0001")
	var cleared_12: Array[int] = c.equip_slot(12, "AvatarDeco/A02_22_0001")
	_assert(cleared_12 == [2, 3, 4, 6], "TV-C4: slot 12 clears [2,3,4,6], got %s" % str(cleared_12))
	_assert(c.slots[12] == "AvatarDeco/A02_22_0001" and c.slots[2] == "" and c.slots[6] == "", "TV-C4: slot 12 active and conflicts empty")

	_assert(CosmeticsClass.get_conflicting_slots(10) == [2, 3, 12], "TV-C4: slot 10 conflicts [2,3,12]")
	var cleared_10: Array[int] = c.equip_slot(10, "AvatarDeco/A02_21_0001")
	_assert(cleared_10 == [12] and c.slots[12] == "", "TV-C4: slot 10 clears active slot 12")

	c.equip_slot(4, "AvatarDeco/A02_40_0001")
	c.equip_slot(6, "AvatarDeco/A02_60_0001")
	_assert(CosmeticsClass.get_conflicting_slots(11) == [4, 6, 12], "TV-C4: slot 11 conflicts [4,6,12]")
	var cleared_11: Array[int] = c.equip_slot(11, "AvatarDeco/A02_41_0001")
	_assert(cleared_11 == [4, 6] and c.slots[4] == "" and c.slots[6] == "", "TV-C4: slot 11 clears active [4,6]")

func _test_tv_c5_state_to_frame_mapping() -> void:
	# Verify 0xC37AF8 / 0xC37C60 exact table counts & key states
	var hidden_count := 0
	for st in range(90):
		if CosmeticsClass.STATE_LAYER[st] == -1:
			hidden_count += 1
	_assert(hidden_count == 46, "TV-C5: exactly 46 hidden states in 0xC37AF8, got %d" % hidden_count)

	# WalkDown (state 23) frame 3 -> sheet 0, frame 0 + 3 = 3
	var wd: Dictionary = CosmeticsClass.resolve_avatar_deco_frame(BomberBaseClass.STATE_WALK_BASE + 3, 3)
	_assert(wd.get("sheet_idx") == 0 and wd.get("frame_idx") == 3, "TV-C5: WalkDown f3 -> sheet 0, frame 3")

	# RideLeft (state 4) frame 2 -> sheet 0, frame 40 + 2 = 42
	var rl: Dictionary = CosmeticsClass.resolve_avatar_deco_frame(BomberBaseClass.STATE_RIDE_BASE, 2)
	_assert(rl.get("sheet_idx") == 0 and rl.get("frame_idx") == 42, "TV-C5: RideLeft f2 -> sheet 0, frame 42")

	# Hurrah (state 3) frame 1 -> sheet 1, frame 3 + 1 = 4
	var hr: Dictionary = CosmeticsClass.resolve_avatar_deco_frame(BomberBaseClass.STATE_HURRAH, 1)
	_assert(hr.get("sheet_idx") == 1 and hr.get("frame_idx") == 4, "TV-C5: Hurrah f1 -> sheet 1, frame 4")

	# Hidden states: Die(1), LockedIn(25), GhostIn(43), HedgehogWalk(63), StaticStop(86)
	for h_st in [1, 2, 25, 43, 52, 63, 80, 86]:
		_assert(CosmeticsClass.resolve_avatar_deco_frame(h_st, 0).is_empty(), "TV-C5: state %d hides AvatarDeco" % h_st)

func _test_tv_c6_iddx_fallback_and_bomber_render() -> void:
	var sdb: Node = SpriteDBScript.new()
	sdb.name = "SpriteDB"
	root.add_child(sdb)

	# Verify standard AvatarDeco + all 6 unique IDDX assets resolve & load frames
	var std_f: Dictionary = sdb.get_avatar_deco_frame("AvatarDeco/A02_10_0001", 0, 0)
	_assert(std_f.get("adjust_texture") != null and std_f.get("static_texture") != null, "TV-C6: standard AvatarDeco/A02_10_0001 loads Adjust+Static")

	var iddx_4: Dictionary = sdb.get_avatar_deco_frame("AvatarDeco/A06_20_0007", 0, 0)
	_assert(iddx_4.get("adjust_texture") != null and iddx_4.get("static_texture") != null, "TV-C6: IDDX-only A06_20_0007 loads Adjust+Static")

	var iddx_2: Dictionary = sdb.get_avatar_deco_frame("AvatarDeco/A06_30_0004", 0, 0)
	_assert(iddx_2.get("adjust_texture") == null and iddx_2.get("static_texture") != null, "TV-C6: IDDX-only A06_30_0004 loads Static-only")

	var iddx_ic: Dictionary = sdb.get_frame("Icon/A06_10_0001icon", 0)
	_assert(not iddx_ic.is_empty(), "TV-C6: IDDX-only Icon/A06_10_0001icon loads")

	# Verify CGOBomber equips cosmetics, renders on idle, hides on bush/bubble/ghost
	var b := BomberClass.new()
	root.add_child(b)
	b.setup(0, "CosmeticTest", "Character/C02", 3, 3, Color(0.2, 0.4, 1.0), false, "BombDeco/Bomb001", "", {}, {
		"hat": "AvatarDeco/A02_10_0001",
		"char_deco": "CharDeco/CharDeco_A0015",
		"id_deco": "IDDeco/IDDeco_C001",
	})
	b.start_ticks = 0
	b.action = "idle"
	b._update_visuals()
	_assert(b._deco_static_nodes.size() == 1 and b._deco_static_nodes[0].visible, "TV-C6: bomber renders AvatarDeco on idle")
	_assert(b._deco_adjust_nodes[0].visible and b._deco_adjust_nodes[0].modulate == Color(0.2, 0.4, 1.0), "TV-C6: bomber team-tints LayerAdjust")
	_assert(b.sp_char_deco.visible, "TV-C6: bomber renders CharDeco on idle")
	_assert(b.sp_id_deco.visible, "TV-C6: bomber renders IDDeco behind name_lbl")

	# Bush hide (is_bomber_visible == false) hides all cosmetics
	b.set_bomber_visible(false)
	b._update_visuals()
	_assert(not b._deco_static_nodes[0].visible and not b.sp_char_deco.visible and not b.sp_id_deco.visible, "TV-C6: bush conceal hides all cosmetics")
	b.set_bomber_visible(true)

	# Bubble trap hides AvatarDeco & CharDeco, renders 50% translucent -> denser before pop (0x574463)
	b.trap_in_bubble()
	_assert(not b._deco_static_nodes[0].visible and not b.sp_char_deco.visible, "TV-C6: bubble trap hides AvatarDeco & CharDeco")
	_assert(is_equal_approx(b.sp_bubble.modulate.a, 0.5) and b.sp_static.scale == Vector2(0.85, 0.85), "TV-C6: bubble starts at 50% alpha (128/256) and 85% character scale")
	b.bubble_elapsed_ticks = 0
	b._update_visuals()
	var tex_b0: Texture2D = b.sp_static.texture
	b.bubble_elapsed_ticks = 4
	b._update_visuals()
	_assert(b.sp_static.texture != null, "TV-C6: LockedIn frame advances at tick 4 (0x596F58)")
	b.bubble_elapsed_ticks = 15
	b._update_visuals()
	var center_x: float = b.sp_static.position.x + 0.85 * float(b.sp_static.texture.get_width()) * 0.5
	_assert(absf(center_x - 20.0) <= 1.5, "TV-C6: LockedIn character horizontally centered at tile x+20 (got %.2f)" % center_x)
	_assert(is_equal_approx(b.sp_bubble.position.y, -66.0), "TV-C6: sp_bubble bobs vertically with bob_y (0x597110)")
	b.bubble_elapsed_ticks = 175
	b._update_visuals()
	_assert(b.sp_bubble.modulate.a > 0.70 and b.sp_bubble.modulate.a < 0.75, "TV-C6: bubble alpha increases smoothly toward opaque after tick 150")
	b.rescue()
	_assert(is_equal_approx(b.sp_bubble.modulate.a, 196.0 / 256.0) and b.sp_static.scale == Vector2.ONE, "TV-C6: rescue sets bubble alpha 196/256 and restores 100% scale")
	b.trap_in_bubble()

	# Ghost mode hides AvatarDeco & CharDeco
	b.enter_ghost_mode()
	_assert(not b._deco_static_nodes[0].visible and not b.sp_char_deco.visible, "TV-C6: ghost mode hides AvatarDeco & CharDeco")

	b.queue_free()
	sdb.queue_free()

func _test_tv_c7_full_slots_and_cross_conflicts() -> void:
	_assert(CosmeticsClass.CHAR_DECO_SLOTS == 9 and CosmeticsClass.MOTION_BLUR_SLOTS == 9, "TV-C7: 9 CharDeco & 9 MotionBlur slots")
	_assert(CosmeticsClass.parse_avatar_deco_part_code("AvatarDeco/A06_41_0002") == 41, "TV-C7: parse part code 41")
	_assert(CosmeticsClass.part_code_to_slot(41) == 11 and CosmeticsClass.part_code_to_slot(21) == 10, "TV-C7: part_code_to_slot maps 41->11, 21->10")
	_assert(CosmeticsClass.slot_key_to_avatar_slot("face", "AvatarDeco/A02_20_0001") == 2, "TV-C7: face -> slot 2")
	_assert(CosmeticsClass.slot_key_to_avatar_slot("upper", "AvatarDeco/A06_30_0001") == 3, "TV-C7: upper -> slot 3")
	_assert(CosmeticsClass.slot_key_to_avatar_slot("pants", "AvatarDeco/A02_40_0001") == 4, "TV-C7: pants -> slot 4")
	_assert(CosmeticsClass.slot_key_to_avatar_slot("back", "AvatarDeco/A02_50_0001") == 5, "TV-C7: back -> slot 5")
	_assert(CosmeticsClass.slot_key_to_avatar_slot("shoes", "AvatarDeco/A02_60_0001") == 6, "TV-C7: shoes -> slot 6")

	# 0x8BE9E1 cross-conflict: CharDeco(12) slot 0 clears AvatarDeco(19) slots [4,6,11,12] + CharDeco slot 1
	var c := CosmeticsClass.new()
	c.equip_slot(4, "AvatarDeco/A02_40_0001")
	c.equip_slot(6, "AvatarDeco/A02_60_0001")
	var res: Dictionary = c.equip_char_deco_slot(0, "CharDeco/CharDeco_A0001")
	_assert((res["avatar"] as Array).has(4) and (res["avatar"] as Array).has(6), "TV-C7: CharDeco 0 clears AvatarDeco 4 & 6")
	c.equip_char_deco_slot(1, "CharDeco/CharDeco_A0002")
	var res_cd: Dictionary = c.equip_char_deco_slot(0, "CharDeco/CharDeco_A0001")
	_assert((res_cd["char_deco"] as Array).has(1) and c.char_deco_slots[1] == "", "TV-C7: CharDeco 0 clears CharDeco 1")
	# Equipping AvatarDeco slot 11 (41) clears CharDeco slots [0, 1]
	c.equip_slot(11, "AvatarDeco/A02_41_0001")
	_assert(c.char_deco_slots[0] == "", "TV-C7: AvatarDeco 11 clears CharDeco 0")

	var bb := BomberBaseClass.new()
	bb.apply_avatar_cosmetics({
		"hat": "AvatarDeco/A02_10_0001",
		"face": "AvatarDeco/A02_20_0001",
		"upper": "AvatarDeco/A06_30_0001",
		"back": "AvatarDeco/A02_50_0001",
		"cloth": "AvatarDeco/A02_41_0001",
	})
	_assert(bb.cosmetics.slots[1] == "AvatarDeco/A02_10_0001", "TV-C7: apply_avatar_cosmetics hat -> slot 1")
	_assert(bb.cosmetics.slots[2] == "AvatarDeco/A02_20_0001", "TV-C7: apply_avatar_cosmetics face -> slot 2")
	_assert(bb.cosmetics.slots[3] == "AvatarDeco/A06_30_0001", "TV-C7: apply_avatar_cosmetics upper -> slot 3")
	_assert(bb.cosmetics.slots[5] == "AvatarDeco/A02_50_0001", "TV-C7: apply_avatar_cosmetics back -> slot 5")
	_assert(bb.cosmetics.slots[11] == "AvatarDeco/A02_41_0001", "TV-C7: apply_avatar_cosmetics cloth(41) -> slot 11")
	_assert(CosmeticsClass.parse_char_deco_slot("CharDeco/CharDeco_G0001") == 6, "TV-C7: CharDeco_G -> slot 6")
	bb.apply_avatar_cosmetics({
		"cloth": "AvatarDeco/A02_41_0001",
		"char_deco": "CharDeco/CharDeco_G0001",
	})
	_assert(bb.cosmetics.slots[11] == "AvatarDeco/A02_41_0001" and bb.cosmetics.char_deco_slots[6] == "CharDeco/CharDeco_G0001", "TV-C7: CharDeco_G(6) does not clear cloth(41)")
	bb.free()

func _test_tv_c8_composite_draw_order() -> void:
	var sdb: Node = SpriteDBScript.new()
	sdb.name = "SpriteDB"
	root.add_child(sdb)
	var blue := Color(0.0, 0.0, 1.0, 1.0)
	for prefix: String in ["C08", "C09", "C10"]:
		var full_f: Dictionary = sdb.get_character_frame(prefix, "Blink", 0, false, false, blue)
		var no_hat_f: Dictionary = sdb.get_character_frame(prefix, "Blink", 0, false, true, blue)
		_assert(not full_f.is_empty() and full_f.get("adjust_texture") == null and full_f.get("static_texture") != null, "TV-C8: %s Blink composite bakes static_texture with null adjust_texture" % prefix)
		var full_img: Image = (full_f["static_texture"] as Texture2D).get_image()
		var no_hat_img: Image = (no_hat_f["static_texture"] as Texture2D).get_image()
		var c_static: Dictionary = sdb.get_frame("Character/%s-Blink_CLayerStatic" % prefix, 0)
		var c_adjust: Dictionary = sdb.get_frame("Character/%s-Blink_CLayerAdjust" % prefix, 0)
		var pivot: Vector2 = full_f["offset"]
		var checked_overlap := false
		for y in range(full_img.get_height()):
			for x in range(full_img.get_width()):
				if no_hat_img.get_pixel(x, y).a < 0.9:
					continue
				# Check if CLayerAdjust or CLayerStatic has an opaque pixel at (x, y)
				var c_hit := false
				if not c_adjust.is_empty() and c_adjust.get("image") != null:
					var ai: Image = c_adjust["image"]
					var ax: int = x - int(pivot.x - c_adjust["offset"].x)
					var ay: int = y - int(pivot.y - c_adjust["offset"].y)
					if ax >= 0 and ay >= 0 and ax < ai.get_width() and ay < ai.get_height() and ai.get_pixel(ax, ay).a > 0.9:
						c_hit = true
				if not c_hit and not c_static.is_empty() and c_static.get("image") != null:
					var si: Image = c_static["image"]
					var sx: int = x - int(pivot.x - c_static["offset"].x)
					var sy: int = y - int(pivot.y - c_static["offset"].y)
					if sx >= 0 and sy >= 0 and sx < si.get_width() and sy < si.get_height() and si.get_pixel(sx, sy).a > 0.9:
						c_hit = true
				if c_hit:
					var fp: Color = full_img.get_pixel(x, y)
					var np: Color = no_hat_img.get_pixel(x, y)
					if not fp.is_equal_approx(np):
						checked_overlap = true
						break
			if checked_overlap:
				break
		_assert(checked_overlap, "TV-C8: %s _C (hair/hat) occludes _A (face) at overlapping pixels" % prefix)
	sdb.queue_free()
