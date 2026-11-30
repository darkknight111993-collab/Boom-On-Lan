extends SceneTree

## Headless unit tests for Task 32: Bomber Speed Unit, Speed Items & Afterimage ("Bóng mờ")
## Test vectors TV-SP1..TV-SP7 from docs/migration/specs/bomber_speed_and_afterimage.md

const CBomberAttrClass = preload("res://scripts/objects/cbomber_attr.gd")
const CGOBomberClass = preload("res://scripts/objects/cgo_bomber.gd")
const CGameItemManClass = preload("res://scripts/objects/c_game_item_man.gd")
const CItemAttrClass = preload("res://scripts/objects/citem_attr.gd")

func _init() -> void:
	print("[TEST] Running Bomber Speed & Afterimage tests (TV-SP1..TV-SP7)...")
	CBomberAttrClass.load_data()
	CItemAttrClass.load_data()

	# TV-SP1: Exact CA.exe speed unit (1 speed = 1 px / 30ms tick = 33.3333 px/s)
	assert(absf(CBomberAttrClass.speed_to_pixels_per_sec(4) - 4.0 / 0.03) < 0.01, "TV-SP1: speed 4 -> 133.33 px/s")
	assert(absf(CBomberAttrClass.speed_to_pixels_per_sec(5) - 5.0 / 0.03) < 0.01, "TV-SP1: speed 5 -> 166.67 px/s")
	assert(absf(CBomberAttrClass.speed_to_pixels_per_sec(7) - 7.0 / 0.03) < 0.01, "TV-SP1: speed 7 -> 233.33 px/s")
	assert(absf(CBomberAttrClass.speed_to_pixels_per_sec(8) - 8.0 / 0.03) < 0.01, "TV-SP1: speed 8 -> 266.67 px/s")
	assert(absf(CBomberAttrClass.speed_to_pixels_per_sec(10) - 10.0 / 0.03) < 0.01, "TV-SP1: speed 10 -> 333.33 px/s")
	assert(absf(CBomberAttrClass.speed_to_pixels_per_sec(10) - CGOBomberClass.ship_speed_to_pixels_per_sec(10)) < 0.001, "TV-SP1: on-foot and mount units must match")
	print("  [PASS] TV-SP1: Exact CA.exe speed unit (speed / 0.03)")

	# TV-SP2: ItemRoller (+1), ItemShoe (kick only), Skate (=speed_max), RedDevil (kick + speed_max)
	var b := CGOBomberClass.new()
	b.apply_character_attr("Character/C00") # Bazzi: speed_init=5, speed_max=7
	assert(b.speed == 5 and b.speed_max == 7, "TV-SP2: Bazzi base speed 5/7")
	b.apply_item("Item/ItemRoller")
	assert(b.speed == 6, "TV-SP2: ItemRoller +1 -> 6")
	b.apply_item("Item/ItemShoe")
	assert(b.speed == 6 and b.can_kick == true, "TV-SP2: ItemShoe grants kick without changing speed")
	b.speed = 5
	b.can_kick = false
	b.apply_item("RedDevil")
	assert(b.speed == 7 and b.can_kick == true, "TV-SP2: RedDevil sets speed=speed_max & can_kick")
	b.speed = 4
	b.can_kick = false
	b.apply_item_legacy("RedDevil")
	assert(b.speed == 7 and b.can_kick == true, "TV-SP2: RedDevil legacy fallback sets speed=speed_max")
	b.speed = 4
	b.apply_item("Skate")
	assert(b.speed == 7, "TV-SP2: Skate sets speed=speed_max")
	print("  [PASS] TV-SP2: ItemRoller, ItemShoe, Skate & RedDevil")

	# TV-SP3: Ginseng +1 overcap (min(stat_max + 1, 10)) & map 239 guard
	b.speed = 7
	b.speed_max = 7
	b.power_cur = 7
	b.power_max = 7
	b.bombs_cur = 10
	b.bombs_max = 10
	b.current_map_id = 0
	b.ginseng_ticks = 333
	assert(b.get_effective_speed() == 8, "TV-SP3: Bazzi speed=7 + Ginseng -> 8 (min(7+1, 10))")
	assert(b.get_effective_bomb_power() == 8, "TV-SP3: Bazzi power=7 + Ginseng -> 8 (min(7+1, 10))")
	assert(b.get_effective_bomb_capacity() == 10, "TV-SP3: Bazzi bombs=10 + Ginseng capped at 10")
	b.bombs_cur = 5
	b.bombs_max = 7
	assert(b.get_effective_bomb_capacity() == 8, "TV-SP3: bombs=5/7 + Ginseng -> 8 (min(7+1, 10))")
	b.current_map_id = 239
	assert(b.get_effective_speed() == 8, "TV-SP3: Map 239 keeps Ginseng speed bonus (0x4AD0AA)")
	assert(b.get_effective_bomb_capacity() == 5 and b.get_effective_bomb_power() == 7, "TV-SP3: Map 239 skips Ginseng bomb/power (0x4AD113/0x4AD0D1)")
	b.current_map_id = 0
	b.ginseng_ticks = 0
	print("  [PASS] TV-SP3: Ginseng +1 overcap (cap 10) & map 239 guard")

	# TV-SP4: Precedence (SuperMan/CookieRoller > Bond > Mount > Ginseng > cur_speed) & Hollow
	b.speed = 5
	b.speed_max = 7
	b.bombs_cur = 1
	b.bombs_max = 10
	b.power_cur = 1
	b.power_max = 7
	b.bond_ticks = 100
	assert(b.get_effective_speed() == 2, "TV-SP4: Bond forces speed=2")
	b.superman_ticks = 144
	assert(b.get_effective_speed() == 7, "TV-SP4: SuperMan overrides Bond -> speed_max (0x59EC93)")
	assert(b.get_effective_bomb_capacity() == 10 and b.get_effective_bomb_power() == 7, "TV-SP4: SuperMan maxes bomb & power (0x5A021B/0x5A0274)")
	b.superman_ticks = 0
	b.cookie_roller_ticks = 77
	assert(b.get_effective_speed() == 7, "TV-SP4: CookieRoller overrides Bond -> speed_max (0x59EC93)")
	b.cookie_roller_ticks = 0
	b.bond_ticks = 0
	b.hollow_ticks = 244
	assert(b.get_effective_speed() == 5, "TV-SP4: ItemHollow does not change speed (0x597134)")
	b.hollow_ticks = 0
	print("  [PASS] TV-SP4: SuperMan / CookieRoller / Bond / Hollow precedence")

	# TV-SP5: Afterimage ("Bóng mờ") speed bonus (0x595CB6)
	b.speed = 7
	b.afterimage_style = CGOBomberClass.AFTERIMAGE_STYLE_NONE
	b.afterimage_speed_boost = true
	b.move_tick_counter = 1
	assert(b.get_move_pixels_per_tick() == 7, "TV-SP5: style=255 gives 0 bonus")
	b.equip_afterimage_slot(4) # visual style 4
	b.afterimage_speed_boost = false
	assert(b.get_move_pixels_per_tick() == 7, "TV-SP5: normal afterimage gives 0 bonus")
	b.equip_afterimage_slot(1) # variant 1 enables speed boost (0x5A9322 -> 0x594D68)
	assert(b.afterimage_speed_boost == true, "TV-SP5: slot 8 variant 1 enables afterimage_speed_boost")
	b.speed = 5
	assert(b.get_move_pixels_per_tick() == 5, "TV-SP5: speed < 6 gets 0 afterimage bonus")
	b.speed = 7
	b.move_tick_counter = 0
	var t0: int = b.get_move_pixels_per_tick()
	b.move_tick_counter = 1
	var t1: int = b.get_move_pixels_per_tick()
	b.move_tick_counter = 2
	var t2: int = b.get_move_pixels_per_tick()
	assert(t0 == 7 and t1 == 8 and t2 == 8, "TV-SP5: boosted afterimage yields [7, 8, 8] over 3 ticks (0x595CB6)")
	assert(absf(b.get_move_pixels_per_sec() - (7.0 + 2.0 / 3.0) / 0.03) < 0.01, "TV-SP5: continuous px/s matches +2/3 px/tick")
	print("  [PASS] TV-SP5: Afterimage (Bóng mờ) conditional +2/3 px/tick bonus")

	# TV-SP6: Afterimage trail lengths (0x5A2960 / 0x5A2788 / 0x5A2839)
	b.speed = 5
	assert(b.get_afterimage_trail_length() == 0, "TV-SP6: no trail when speed < 6")
	b.afterimage_speed_boost = false
	b.speed = 6
	assert(b.get_afterimage_trail_length() == 3, "TV-SP6: normal trail=3 at speed 6..7")
	b.speed = 8
	assert(b.get_afterimage_trail_length() == 4, "TV-SP6: normal trail=4 at speed >= 8")
	b.afterimage_speed_boost = true
	b.speed = 7
	assert(b.get_afterimage_trail_length() == 10, "TV-SP6: boosted trail=10 at speed 6..7")
	b.speed = 8
	assert(b.get_afterimage_trail_length() == 12, "TV-SP6: boosted trail=12 at speed >= 8")
	# Visual ghost nodes: hidden while stationary, 6 visible odd-index ghosts when moving in boosted mode
	var dummy_img := Image.create(4, 4, false, Image.FORMAT_RGBA8)
	b.sp_static.texture = ImageTexture.create_from_image(dummy_img)
	b.afterimage_trail.resize(CGOBomberClass.AFTERIMAGE_TRAIL_SIZE)
	b.afterimage_trail.fill(Vector2(100.0, 100.0))
	b.position = Vector2(100.0, 100.0)
	b._update_afterimage_trail_visual()
	var vis_static: int = 0
	for sp: Sprite2D in b._afterimage_nodes:
		if sp.visible:
			vis_static += 1
	assert(vis_static == 0, "TV-SP6: stationary bomber hides afterimage ghosts")
	for step_i in range(12):
		b.position = Vector2(100.0 + float(step_i * 8), 100.0)
		b.afterimage_trail_idx = (b.afterimage_trail_idx + 1) % CGOBomberClass.AFTERIMAGE_TRAIL_SIZE
		b.afterimage_trail[b.afterimage_trail_idx] = b.position
	b._update_afterimage_trail_visual()
	var vis_moving: int = 0
	for sp: Sprite2D in b._afterimage_nodes:
		if sp.visible:
			vis_moving += 1
	assert(vis_moving == 6, "TV-SP6: boosted speed>=8 renders 6 odd-index ghosts (0x5A2839), got %d" % vis_moving)
	print("  [PASS] TV-SP6: Afterimage trail length thresholds & ghost sprite rendering")

	# TV-SP7: Match-start default afterimage style (0x6E1EA3) & setup() wiring from account JSON equipped dict
	assert(CGOBomberClass.resolve_match_afterimage_style(18, 255) == 15, "TV-SP7: char 18 forces style 15")
	assert(CGOBomberClass.resolve_match_afterimage_style(37, 4) == 15, "TV-SP7: char 37 forces style 15")
	assert(CGOBomberClass.resolve_match_afterimage_style(20, 255) == 0, "TV-SP7: char > 18 defaults 255 -> 0")
	assert(CGOBomberClass.resolve_match_afterimage_style(0, 255) == 255, "TV-SP7: char 0 keeps 255")
	b.setup(0, "BazziPro", "Character/C00", 1, 1, Color.RED, false, "", "", {}, {"afterimage_style": 4, "afterimage_speed_boost": true})
	assert(b.afterimage_style == 4 and b.afterimage_speed_boost == true, "TV-SP7: setup() applies equipped afterimage fields")
	print("  [PASS] TV-SP7: Match-start default afterimage style & setup() JSON equip wiring")

	# TV-SP8: MotionBlur 4..22 3-tier ObjectTable resolution & Rainbow/Stripe palette (0x5A7C19 / 0x5A2136)
	var otl_cls := preload("res://scripts/object_table.gd")
	assert(CGOBomberClass.resolve_afterimage_fx_template(4, 0, 5, false) == "", "TV-SP8: speed < 6 has no MotionBlur FX")
	assert(CGOBomberClass.resolve_afterimage_fx_template(4, 0, 6, false) == "MotionBlur/ShinyBlur00", "TV-SP8: T1 Left -> ShinyBlur00")
	assert(CGOBomberClass.resolve_afterimage_fx_template(4, 0, 8, false) == "MotionBlur/ShinyBlur04", "TV-SP8: T2 speed>=8 -> ShinyBlur04")
	assert(CGOBomberClass.resolve_afterimage_fx_template(4, 0, 6, true) == "MotionBlur/ShinyBlur04", "TV-SP8: T2 AdvMotionBlur -> ShinyBlur04")
	assert(CGOBomberClass.resolve_afterimage_fx_template(4, 0, 8, true) == "MotionBlur/ShinyBlur08", "TV-SP8: T3 speed>=8+AdvMotionBlur -> ShinyBlur08")
	assert(CGOBomberClass.resolve_afterimage_fx_template(15, 3, 8, true) == "MotionBlur/LegendaryBlur11", "TV-SP8: style 15 Down T3 -> LegendaryBlur11")
	var st_shiny: Array = otl_cls.get_states("MotionBlur/ShinyBlur08")
	assert(not st_shiny.is_empty() and str(st_shiny[0].get("sprite", "")) == "MotionBlur/Speed_Twinkle03_Left", "TV-SP8: ObjectTable resolves MotionBlur/ShinyBlur08")
	assert(CGOBomberClass.AFTERIMAGE_STYLE_TEMPLATES.size() == 19, "TV-SP8: all 19 MotionBlur styles (4..22) registered")
	print("  [PASS] TV-SP8: MotionBlur 4..22 3-tier ObjectTable templates & palettes")

	# TV-SP9: FloorEffect style > 100 (0x5A04A4 / 0x4C6AD1) & 3-layer RainbowBlur/StripeBlur pools
	assert(CGOBomberClass.resolve_floor_effect_template(100, 0) == "", "TV-SP9: style <= 100 has no FloorEffect")
	assert(CGOBomberClass.resolve_floor_effect_template(101, 0) == "MotionBlur/FloorEffect101_0", "TV-SP9: style 101 Left -> FloorEffect101_0")
	assert(CGOBomberClass.resolve_floor_effect_template(102, 3) == "MotionBlur/FloorEffect102_3", "TV-SP9: style 102 Down -> FloorEffect102_3")
	var st_fe101: Array = otl_cls.get_states("MotionBlur/FloorEffect101_0")
	assert(st_fe101.size() == 2 and str(st_fe101[0].get("sprite", "")) == "MotionBlur/Blur_FootPrint1_Left", "TV-SP9: ObjectTable resolves 2-state FloorEffect101_0")
	b.afterimage_style = 101
	b.position = Vector2(200.0, 200.0)
	b._step_floor_effect_pool(null)
	b.position = Vector2(220.0, 200.0)
	b._step_floor_effect_pool(null)
	var active_fe: int = 0
	for slot: Dictionary in b._floor_fx_slots:
		if bool(slot["active"]):
			active_fe += 1
	assert(active_fe == 2 and b._floor_fx_state_idx == 0, "TV-SP9: 2 footprints spawned & alternating state wrapped 0->1->0")
	assert(b._afterimage_adjust_nodes.size() == 6 and b._afterimage_static_nodes.size() == 6, "TV-SP9: 3-layer RainbowBlur/StripeBlur node pools initialized")
	print("  [PASS] TV-SP9: FloorEffect (>100) 10-slot pool & 3-layer RainbowBlur/StripeBlur pools")

	b.free()
	print("[PASS] All Task 32 Bomber Speed & Afterimage tests passed (TV-SP1..TV-SP7).")
	quit(0)
