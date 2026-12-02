extends SceneTree

const CTileInfoClass = preload("res://scripts/objects/ctile_info.gd")
const CGOTileClass = preload("res://scripts/objects/cgo_tile.gd")
const CGOTileGroundClass = preload("res://scripts/objects/cgo_tile_ground.gd")
const CGOTileFixedClass = preload("res://scripts/objects/cgo_tile_fixed.gd")
const CGOTileStaticClass = preload("res://scripts/objects/cgo_tile_static.gd")
const CGOTileFixedBoxClass = preload("res://scripts/objects/cgo_tile_fixed_box.gd")
const CGOTileMoveAbleBoxClass = preload("res://scripts/objects/cgo_tile_movable_box.gd")
const CGOTilePassableClass = preload("res://scripts/objects/cgo_tile_passable.gd")

func _init() -> void:
	print("[TEST] Running Map Tile Class Hierarchy tests (TV-T1..TV-T5)...")

	# TV-T1: CTileInfo parsing from TileInfoList/data.xml (0x97818D -> 0x977FFB)
	assert(CTileInfoClass.get_count() == 3369, "TV-T1: Must load all 3,369 tiles from TileInfoList/data.xml (got %d)" % CTileInfoClass.get_count())
	var box_orange: CTileInfoClass = CTileInfoClass.get_info("Tile00_Box/BoxOrange")
	assert(box_orange != null and box_orange.tile_type == 2 and box_orange.hp == 1 and not box_orange.is_movable and not box_orange.explode_on_break, "TV-T1: BoxOrange mismatch")
	var strong1: CTileInfoClass = CTileInfoClass.get_info("Tile16_Box/StrongBox01")
	assert(strong1 != null and strong1.hp == 5 and strong1.is_movable, "TV-T1: StrongBox01 hp=5 movable=true")
	var strong2: CTileInfoClass = CTileInfoClass.get_info("Tile16_Box/StrongBox02")
	assert(strong2 != null and strong2.hp == 2 and strong2.is_movable, "TV-T1: StrongBox02 hp=2 movable=true")
	var puzzle_unmov: CTileInfoClass = CTileInfoClass.get_info("Tile24_Box/PuzzleUnmovablebox")
	assert(puzzle_unmov != null and puzzle_unmov.hp == 255 and not puzzle_unmov.is_movable, "TV-T1: PuzzleUnmovablebox hp=255")
	var explode_blk: CTileInfoClass = CTileInfoClass.get_info("Tile30_Box/ExplodeBlock01")
	assert(explode_blk != null and explode_blk.hp == 1 and explode_blk.explode_on_break, "TV-T1: ExplodeBlock01 explode_on_break=true")
	var pin5: CTileInfoClass = CTileInfoClass.get_info("Tile30_Box/PinBlock05")
	assert(pin5 != null and pin5.hp == 255 and pin5.is_movable and pin5.spike_dir_mask == 16, "TV-T1: PinBlock05 spike_dir_mask=16")
	print("  [PASS] TV-T1: CTileInfo 52-byte tagged-union parsing (0x977FFB)")

	# TV-T2: CGOTilePassable (0x59F04D / 0x5C10E1 / 0x70F346)
	var herb_tile = CGOTilePassableClass.new()
	herb_tile.init_tile(CTileInfoClass.get_info("Tile00_Passable/Herb00"), 1, 2, 2)
	assert(herb_tile.is_concealing() == true and herb_tile.blocks_movement() == false and herb_tile.blocks_flame() == false, "TV-T2: Herb00 conceal")
	assert(herb_tile.on_flame_hit() == true and herb_tile.tile_active == false, "TV-T2: Herb00 must burn on flame")
	var tent_tile = CGOTilePassableClass.new()
	tent_tile.init_tile(CTileInfoClass.get_info("Tile01_Passable/TentBlue"), 2, 3, 2)
	assert(tent_tile.is_concealing() == true, "TV-T2: TentBlue conceals")
	assert(tent_tile.is_passable_from_dir(0) == false and tent_tile.is_passable_from_dir(1) == true, "TV-T2: TentBlue passable_dirs (0x5C10E1)")
	assert(tent_tile.on_flame_hit() == false and tent_tile.tile_active == true, "TV-T2: TentBlue permanent on flame (0x70F346)")
	var water_tile = CGOTilePassableClass.new()
	water_tile.init_tile(CTileInfoClass.get_info("Tile02_Passble/Icewater00"), 3, 4, 2)
	assert(water_tile.is_concealing() == false and water_tile.on_flame_hit() == false, "TV-T2: Icewater00 transparent & permanent")
	assert(water_tile.blocks_movement() == true and water_tile.is_bomb_passable_from_dir(0) == true and water_tile.blocks_flame() == true, "TV-T2: Icewater00 blocks player/flame, lets bombs pass")
	var pin_tile = CGOTilePassableClass.new()
	pin_tile.init_tile(CTileInfoClass.get_info("Tile16_Passble/PinTile01"), 4, 5, 2)
	assert(pin_tile.detonates_bomb_on_touch() == true and pin_tile.tile_info.draw_under_player == true, "TV-T2: PinTile01 detonates bombs & draws under player")
	var conv_info: CTileInfoClass = CTileInfoClass.get_info("TileConv/ConvRR00")
	assert(conv_info != null and conv_info.is_conveyor and conv_info.conveyor_in_mask == 4 and conv_info.conveyor_out_dir == 2, "TV-T2: ConvRR00 conveyor flags")
	pin_tile.free()
	print("  [PASS] TV-T2: CGOTilePassable (player/bomb/flame dirs, PinTile01, conceal, permanence) & Ground conveyor")

	# TV-T3: CGOTileFixedBox multi-hit, indestructible & explode_on_break (0x5BF6F9 / 0x5BF711 / 0x5BF5BD)
	var box2 = CGOTileFixedBoxClass.new()
	box2.init_tile(strong2, 10, 5, 5)
	assert(box2.on_hit() == false and box2.hp == 1 and box2.hit_flash_ticks == 14, "TV-T3: StrongBox02 hit #1 survives with flash")
	assert(box2.on_hit() == true and box2.hp == 0 and box2.is_broken == true, "TV-T3: StrongBox02 hit #2 breaks")
	var indest = CGOTileFixedBoxClass.new()
	indest.init_tile(puzzle_unmov, 11, 6, 5)
	assert(indest.is_indestructible() == true and indest.on_hit() == false and indest.hp == 255, "TV-T3: hp=255 indestructible (0x5BF6F9)")
	var exp_box = CGOTileFixedBoxClass.new()
	exp_box.init_tile(explode_blk, 12, 7, 5)
	var exploded_cells: Array[Vector2i] = []
	exp_box.explode_requested.connect(func(c: int, r: int) -> void: exploded_cells.append(Vector2i(c, r)))
	assert(exp_box.on_hit() == true, "TV-T3: ExplodeBlock01 breaks on 1 hit")
	exp_box.finish_break()
	assert(exploded_cells.size() == 1 and exploded_cells[0] == Vector2i(7, 5), "TV-T3: ExplodeBlock01 emits explode_requested (0x5BF5BD)")
	# Verify multi-hit box state index formulas (sub_5BF1B3 & sub_5BF5BD)
	assert(CGOTileFixedBoxClass.calc_shaken_state_index(1) == 2 and CGOTileFixedBoxClass.calc_shaken_state_index(3) == 4, "TV-T3: shaken state index (0x5BF1B3)")
	assert(CGOTileFixedBoxClass.calc_damaged_state_index(4, 10) == 3 and CGOTileFixedBoxClass.calc_damaged_state_index(1, 10) == 9, "TV-T3: StrongBox01 crack states (0x5BF5BD)")
	assert(CGOTileFixedBoxClass.calc_damaged_state_index(1, 4) == 3, "TV-T3: StrongBox02 crack state (0x5BF5BD)")
	print("  [PASS] TV-T3: CGOTileFixedBox multi-hit, shake/crack states, indestructible & explode_on_break")

	# TV-T4: CGOTileMoveAbleBox push (0x5C0798 / 0x730EF4)
	var mov_box = CGOTileMoveAbleBoxClass.new()
	mov_box.init_tile(strong1, 13, 3, 3)
	assert(mov_box is CGOTileClass and not (mov_box is CGOTileFixedClass), "TV-T4: CGOTileMoveAbleBox inherits CGOTile directly")
	assert(mov_box.can_push() == true, "TV-T4: MoveAbleBox pushable")
	mov_box.push_to(4, 3)
	assert(mov_box.cell == Vector2i(4, 3), "TV-T4: push_to updates cell")
	print("  [PASS] TV-T4: CGOTileMoveAbleBox inheritance & push_to")

	# TV-T5: Full inheritance hierarchy
	var g_tile = CGOTileGroundClass.new()
	var s_tile = CGOTileStaticClass.new()
	assert(g_tile is CGOTileClass, "TV-T5: Ground -> CGOTile")
	assert(s_tile is CGOTileFixedClass and s_tile is CGOTileClass, "TV-T5: Static -> CGOTileFixed -> CGOTile")
	assert(box2 is CGOTileFixedClass and box2 is CGOTileClass, "TV-T5: FixedBox -> CGOTileFixed -> CGOTile")
	assert(herb_tile is CGOTileFixedClass and herb_tile is CGOTileClass, "TV-T5: Passable -> CGOTileFixed -> CGOTile")
	print("  [PASS] TV-T5: Full CGOTile* inheritance hierarchy verified")

	# TV-T6: Conveyor 2-phase center-pull + push-out (0x5BFA43) & visual dir (0x5BFA0A)
	g_tile.init_tile(conv_info, 14, 1, 1)
	assert(conv_info.conveyor_speed_px_per_tick == 2, "TV-T6: ConvRR00 speed is 2 px/tick")
	assert(g_tile.get_visual_dir() == 2, "TV-T6: ConvRR00 visual dir is Right (2)")
	# Phase 1: player left of tile center (x=95 vs anchor 100), in_mask=4 (Right) pulls 2px right, does NOT push out yet
	var s1: Vector2 = CGOTileGroundClass.compute_conveyor_step(Vector2(95, 100), Vector2(100, 100), 2, 4, 2, 0.03)
	assert(is_equal_approx(s1.x, 2.0) and is_equal_approx(s1.y, 0.0), "TV-T6: Phase 1 center-pull 2px/tick")
	# Phase 2: player at tile center (x=100), out_dir=2 pushes 2px right
	var s2: Vector2 = CGOTileGroundClass.compute_conveyor_step(Vector2(100, 100), Vector2(100, 100), 2, 4, 2, 0.03)
	assert(is_equal_approx(s2.x, 2.0) and is_equal_approx(s2.y, 0.0), "TV-T6: Phase 2 push-out 2px/tick")
	# Corner conveyor: in_mask=4 (pull right to center), out_dir=3 (push down once centered)
	var s_corner_in: Vector2 = CGOTileGroundClass.compute_conveyor_step(Vector2(99, 100), Vector2(100, 100), 2, 4, 3, 0.03)
	assert(is_equal_approx(s_corner_in.x, 1.0) and is_equal_approx(s_corner_in.y, 0.0), "TV-T6: Corner pulls to center before turning")
	var s_corner_out: Vector2 = CGOTileGroundClass.compute_conveyor_step(Vector2(100, 100), Vector2(100, 100), 2, 4, 3, 0.03)
	assert(is_equal_approx(s_corner_out.x, 0.0) and is_equal_approx(s_corner_out.y, 2.0), "TV-T6: Corner pushes out_dir once centered")
	print("  [PASS] TV-T6: CGOTileGround conveyor 2-phase center-pull & push-out (0x5BFA43 / 0x5BFA0A)")

	# TV-T7: Directional spike face bitmask (0x7299A8)
	assert(CTileInfoClass.has_spike_for_dir(16, -1) == true and CTileInfoClass.has_spike_for_dir(16, 0) == false, "TV-T7: Omni spike (0x10)")
	assert(CTileInfoClass.has_spike_for_dir(4, 0) == true and CTileInfoClass.has_spike_for_dir(4, 2) == false, "TV-T7: Bomb Left hits Right face (0x04)")
	assert(CTileInfoClass.has_spike_for_dir(8, 1) == true and CTileInfoClass.has_spike_for_dir(8, 3) == false, "TV-T7: Bomb Up hits Down face (0x08)")
	assert(CTileInfoClass.has_spike_for_dir(1, 2) == true and CTileInfoClass.has_spike_for_dir(1, 0) == false, "TV-T7: Bomb Right hits Left face (0x01)")
	assert(CTileInfoClass.has_spike_for_dir(2, 3) == true and CTileInfoClass.has_spike_for_dir(2, 1) == false, "TV-T7: Bomb Down hits Up face (0x02)")
	print("  [PASS] TV-T7: Directional spike face bitmask verified (0x7299A8)")

	# TV-T8: 4-dir passable traversal for player/bomb/flame (0x5C0E98 / 0x5C1030 / 0x5C10E1)
	# TentBlue has [false, true, false, true] (Up/Down open, Left/Right closed)
	assert(CGOTilePassableClass.can_traverse_step(null, tent_tile, 3, 0) == true, "TV-T8: Player enters TentBlue from top (moving Down)")
	assert(CGOTilePassableClass.can_traverse_step(null, tent_tile, 2, 0) == false, "TV-T8: Player blocked entering TentBlue from left (moving Right)")
	assert(CGOTilePassableClass.can_traverse_step(tent_tile, null, 0, 2) == false, "TV-T8: Flame blocked exiting TentBlue Left")
	assert(CGOTilePassableClass.can_traverse_step(tent_tile, null, 1, 2) == true, "TV-T8: Flame passes exiting TentBlue Up")
	# Icewater00 blocks player (mode 0) & flame (mode 2) but lets bombs pass (mode 1)
	assert(CGOTilePassableClass.can_traverse_step(null, water_tile, 2, 0) == false, "TV-T8: Icewater00 blocks player")
	assert(CGOTilePassableClass.can_traverse_step(null, water_tile, 2, 1) == true, "TV-T8: Icewater00 lets bombs pass (0x5C1030)")
	assert(CGOTilePassableClass.can_traverse_step(null, water_tile, 2, 2) == false, "TV-T8: Icewater00 blocks flame")
	print("  [PASS] TV-T8: 4-dir passable traversal (player/bomb/flame) verified (0x5C0E98/0x5C1030/0x5C10E1)")

	# TV-T9: CGOTileStatic custom_static_id capture helpers (0x5C15DF / 0x743780 / 0x7453F6)
	var cap_info := CTileInfoClass.new()
	cap_info.tile_type = 1
	cap_info.custom_static_id = 10105
	s_tile.init_tile(cap_info, 15, 2, 2)
	assert(s_tile.get_custom_static_id() == 10105 and s_tile.is_capturable_static() == true, "TV-T9: 10105 is capturable")
	assert(s_tile.get_captured_sprite_name() == "Tile15_Static/Aft05", "TV-T9: 10105 -> Tile15_Static/Aft05 (0x7453F6)")
	cap_info.custom_static_id = 0
	assert(s_tile.is_capturable_static() == false and s_tile.get_captured_sprite_name() == "", "TV-T9: 0 is non-capturable")
	print("  [PASS] TV-T9: CGOTileStatic custom_static_id capture sprite mapping verified (0x5C15DF/0x7453F6)")

	# TV-T10: CGOTileGround ground traps (0x5BFE98 / 0x89B145 / 0x89B623 / 0x593737 / 0x59E23F)
	g_tile.set_ground_trap(CGOTileGroundClass.TRAP_BANANA, 0)
	assert(g_tile.trap_active and g_tile.trap_type == CGOTileGroundClass.TRAP_BANANA, "TV-T10: Banana trap active")
	assert(CGOTileGroundClass.get_trap_sprite_path(CGOTileGroundClass.TRAP_BANANA) == "Item/BananaGround", "TV-T10: Banana sprite path")
	assert(g_tile.can_trigger_trap(false, false) == true and g_tile.can_trigger_trap(true, false) == false, "TV-T10: Banana skips flying (0x89B145)")
	g_tile.set_ground_trap(CGOTileGroundClass.TRAP_BOND, 0)
	assert(CGOTileGroundClass.get_trap_sprite_path(CGOTileGroundClass.TRAP_BOND) == "Item/BondGround", "TV-T10: Bond sprite path")
	assert(g_tile.can_trigger_trap(false, true) == true and g_tile.can_trigger_trap(true, false) == false, "TV-T10: Bond skips flying")
	g_tile.set_ground_trap(CGOTileGroundClass.TRAP_MINE, 0)
	assert(g_tile.can_trigger_trap(true, false) == true and g_tile.can_trigger_trap(false, true) == false, "TV-T10: Mine skips shielded (0x89B145)")
	g_tile.set_ground_trap(CGOTileGroundClass.TRAP_PUSHPIN, 0)
	assert(g_tile.can_trigger_trap(false, false) == false, "TV-T10: Pushpin skips bombers (0x89B145)")
	g_tile.clear_ground_trap()
	assert(not g_tile.trap_active and g_tile.trap_type == CGOTileGroundClass.TRAP_NONE, "TV-T10: clear_ground_trap")
	# Slide-until-obstacle (0x593737 + 0x59E23F): duration_ticks=0 with can_fit_cb slides until wall/bomb
	const CGOBomberClass = preload("res://scripts/objects/cgo_bomber.gd")
	var bomber := CGOBomberClass.new()
	bomber.setup(0, "P1", "Character/C00", 1, 1, Color.RED)
	bomber.start_ticks = 0
	var start_x: float = bomber.position.x
	var bomb_wall_x: float = start_x + 55.0
	bomber.start_slide(3, 0, func(pos: Vector2, _pid: int) -> bool: return pos.x <= bomb_wall_x)
	assert(bomber.slide_ticks == 999 and bomber.action == "slide_jump", "TV-T10: Banana slide runs until blocked")
	for _i in range(10):
		bomber._on_tick()
	assert(bomber.slide_ticks == 0 and bomber.action == "idle" and is_equal_approx(bomber.position.x, start_x + 50.0), "TV-T10: Slide stops right before obstacle (0x59E23F)")
	bomber.bond_ticks = 400
	assert(bomber.get_effective_speed() == 2, "TV-T10: Bond slow forces speed=2 (0x59EC93 -> 0x599A12)")
	# Item pickup charges (item_attr.json) + deploy consume + HUD slot + self-cell immunity clear on leave (0x59AA2B / 0x5A6244)
	bomber.apply_item("Banana3")
	bomber.apply_item("Item/ItemBond")
	bomber.apply_item("Item/ItemTrap")
	bomber.apply_item("Pin")
	assert(bomber.banana_count == 3 and bomber.bond_count == 3 and bomber.mine_count == 2 and bomber.pushpin_count == 3, "TV-T10: Ground trap item charges")
	assert(bomber.peek_ground_trap() == 4 and bomber.consume_ground_trap(4) and bomber.pushpin_count == 2, "TV-T10: Last-picked trap deploys first")
	var hud: Dictionary = bomber.get_quick_item_hud()
	assert(hud.get("sprite", "") == "Item/Pushpin" and int(hud.get("count", 0)) == 2, "TV-T10: Quick-item HUD reflects active trap")
	var inv_slots: Array[Dictionary] = bomber.get_inventory_slots()
	assert(inv_slots.size() == 6 and int(inv_slots[3].count) == 3 and int(inv_slots[4].count) == 3 and int(inv_slots[5].count) == 2, "TV-T10: 6-slot personal inventory counts")
	bomber._placed_trap_cell = bomber.cell
	bomber.position.x += 40.0
	bomber._update_grid_cell()
	assert(bomber._placed_trap_cell == Vector2i(-1, -1), "TV-T10: Self-trap immunity clears on leaving cell (0x5A6244)")
	bomber.free()
	print("  [PASS] TV-T10: CGOTileGround ground traps (Banana/Bond/Mine/Pushpin) & slide-until-obstacle verified")

	# TV-ST1: Static 4-face spikes (Tile16_Static/PinPillar01..05 b[20..23]) & no garbage false-positives
	var pp1: CTileInfo = CTileInfoClass.get_info("Tile16_Static/PinPillar01")
	var pp2: CTileInfo = CTileInfoClass.get_info("Tile16_Static/PinPillar02")
	var pp3: CTileInfo = CTileInfoClass.get_info("Tile16_Static/PinPillar03")
	var pp4: CTileInfo = CTileInfoClass.get_info("Tile16_Static/PinPillar04")
	var pp5: CTileInfo = CTileInfoClass.get_info("Tile16_Static/PinPillar05")
	var sq_box: CTileInfo = CTileInfoClass.get_info("TileSquare/02Box_Box00")
	var temple08: CTileInfo = CTileInfoClass.get_info("Tile23_Static/Temple08")
	assert(pp1 != null and pp1.spike_dir_mask == 0x0F, "TV-ST1: PinPillar01 (4 faces) == 0x0F")
	assert(pp2 != null and pp2.spike_dir_mask == 0x08 and CTileInfoClass.has_spike_for_dir(pp2.spike_dir_mask, 1) and not CTileInfoClass.has_spike_for_dir(pp2.spike_dir_mask, 3), "TV-ST1: PinPillar02 (Pin pillar_down) triggers on Up kick (dir=1)")
	assert(pp3 != null and pp3.spike_dir_mask == 0x01 and CTileInfoClass.has_spike_for_dir(pp3.spike_dir_mask, 2), "TV-ST1: PinPillar03 (Pin pillar_left) triggers on Right kick (dir=2)")
	assert(pp4 != null and pp4.spike_dir_mask == 0x04 and CTileInfoClass.has_spike_for_dir(pp4.spike_dir_mask, 0), "TV-ST1: PinPillar04 (Pin pillar_right) triggers on Left kick (dir=0)")
	assert(pp5 != null and pp5.spike_dir_mask == 0x02 and CTileInfoClass.has_spike_for_dir(pp5.spike_dir_mask, 3), "TV-ST1: PinPillar05 (Pin pillar_up) triggers on Down kick (dir=3)")
	assert(sq_box != null and sq_box.spike_dir_mask == 0, "TV-ST1: TileSquare/02Box_Box00 ignores uninitialized padding")
	assert(temple08 != null and temple08.spike_dir_mask == 0x04, "TV-ST1: Tile23_Static/Temple08 (b[20]==1) has Right face spike 0x04 per 0x73673A..0x7367E4")
	var pp_tile := CGOTileStaticClass.new()
	pp_tile.tile_info = pp1
	assert(pp_tile.get_spike_dir_mask() == 0x0F, "TV-ST1: CGOTileStatic returns spike_dir_mask from CTileInfo")
	pp_tile.free()
	print("  [PASS] TV-ST1: CGOTileStatic PinPillar01..05 4-face spikes verified")

	# TV-T11: Tile33 SnowBallFight lookup (0x723F4A) & bounce/mirror/explode switch (0x44D47D)
	assert(CTileInfoClass.get_tile33_code("Tile33_Passble/Pass_Up") == CTileInfoClass.TILE33_PASS_UP, "TV-T11: Pass_Up=1")
	assert(CTileInfoClass.get_tile33_code("Tile33_Passble/Pass_Down") == CTileInfoClass.TILE33_PASS_DOWN, "TV-T11: Pass_Down=2")
	assert(CTileInfoClass.get_tile33_code("Tile33_Passble/Pass_Left") == CTileInfoClass.TILE33_PASS_LEFT, "TV-T11: Pass_Left=3")
	assert(CTileInfoClass.get_tile33_code("Tile33_Passble/Pass_Right") == CTileInfoClass.TILE33_PASS_RIGHT, "TV-T11: Pass_Right=4")
	assert(CTileInfoClass.get_tile33_code("Tile33_Static/TurnBlock_RT") == CTileInfoClass.TILE33_TURN_BLOCK_RT, "TV-T11: TurnBlock_RT=5")
	assert(CTileInfoClass.get_tile33_code("Tile33_Static/TurnBlock_LT") == CTileInfoClass.TILE33_TURN_BLOCK_LT, "TV-T11: TurnBlock_LT=6")
	assert(CTileInfoClass.get_tile33_code("Tile33_Static/TurnBlock_RB") == CTileInfoClass.TILE33_TURN_BLOCK_RB, "TV-T11: TurnBlock_RB=7")
	assert(CTileInfoClass.get_tile33_code("Tile33_Static/TurnBlock_LB") == CTileInfoClass.TILE33_TURN_BLOCK_LB, "TV-T11: TurnBlock_LB=8")
	assert(CTileInfoClass.get_tile33_code("Tile33_Passble/SnowBoom") == CTileInfoClass.TILE33_SNOW_BOOM, "TV-T11: SnowBoom=9")
	assert(CTileInfoClass.get_tile33_code("Tile33_Passble/SnowBoom2") == CTileInfoClass.TILE33_SNOW_BOOM, "TV-T11: SnowBoom2=9")
	assert(CTileInfoClass.get_tile33_code("Tile33_Box/TurnBox_RT") == CTileInfoClass.TILE33_TURN_BOX_RT and CTileInfoClass.is_tile33_turn_box(CTileInfoClass.TILE33_TURN_BOX_RT), "TV-T11: TurnBox_RT=10")
	assert(CTileInfoClass.get_tile33_code("Tile33_Box/TurnBox_LT") == CTileInfoClass.TILE33_TURN_BOX_LT, "TV-T11: TurnBox_LT=11")
	assert(CTileInfoClass.get_tile33_code("Tile33_Box/TurnBox_RB") == CTileInfoClass.TILE33_TURN_BOX_RB, "TV-T11: TurnBox_RB=12")
	assert(CTileInfoClass.get_tile33_code("Tile33_Box/TurnBox_LB") == CTileInfoClass.TILE33_TURN_BOX_LB, "TV-T11: TurnBox_LB=13")
	assert(CTileInfoClass.get_tile33_code("Tile00_Box/BoxOrange") == CTileInfoClass.TILE33_NONE, "TV-T11: non-Tile33=0")
	var r_up: Dictionary = CTileInfoClass.resolve_tile33_hit(CTileInfoClass.TILE33_PASS_UP, 0, 0)
	assert(r_up.action == "redirect" and int(r_up.new_dir) == 1, "TV-T11: Pass_Up redirects to Up(1)")
	var r_rt_r: Dictionary = CTileInfoClass.resolve_tile33_hit(CTileInfoClass.TILE33_TURN_BOX_RT, 2, 1)
	assert(r_rt_r.action == "redirect" and int(r_rt_r.new_dir) == 3, "TV-T11: TurnBox_RT Right(2)->Down(3)")
	var r_rt_u: Dictionary = CTileInfoClass.resolve_tile33_hit(CTileInfoClass.TILE33_TURN_BLOCK_RT, 1, 1)
	assert(r_rt_u.action == "redirect" and int(r_rt_u.new_dir) == 0, "TV-T11: TurnBlock_RT Up(1)->Left(0)")
	var r_rt_bad: Dictionary = CTileInfoClass.resolve_tile33_hit(CTileInfoClass.TILE33_TURN_BLOCK_RT, 0, 1)
	assert(r_rt_bad.action == "stop", "TV-T11: TurnBlock_RT invalid dir Left(0) stops")
	var r_lt_l: Dictionary = CTileInfoClass.resolve_tile33_hit(CTileInfoClass.TILE33_TURN_BOX_LT, 0, 1)
	assert(r_lt_l.action == "redirect" and int(r_lt_l.new_dir) == 3, "TV-T11: TurnBox_LT Left(0)->Down(3)")
	var r_rb_d: Dictionary = CTileInfoClass.resolve_tile33_hit(CTileInfoClass.TILE33_TURN_BOX_RB, 3, 1)
	assert(r_rb_d.action == "redirect" and int(r_rb_d.new_dir) == 0, "TV-T11: TurnBox_RB Down(3)->Left(0)")
	var r_lb_d: Dictionary = CTileInfoClass.resolve_tile33_hit(CTileInfoClass.TILE33_TURN_BOX_LB, 3, 1)
	assert(r_lb_d.action == "redirect" and int(r_lb_d.new_dir) == 2, "TV-T11: TurnBox_LB Down(3)->Right(2)")
	var r_boom: Dictionary = CTileInfoClass.resolve_tile33_hit(CTileInfoClass.TILE33_SNOW_BOOM, 2, 2)
	assert(r_boom.action == "explode" and int(r_boom.sfx_id) == 521, "TV-T11: SnowBoom explodes with SFX 521")
	var r_cap: Dictionary = CTileInfoClass.resolve_tile33_hit(CTileInfoClass.TILE33_PASS_RIGHT, 0, 7)
	assert(r_cap.action == "stop", "TV-T11: >6 bounces stops slide (0x44d788)")
	# End-to-end runtime slide on CGOBomber: Right(3) hits TurnBox_RT at (2,1) -> redirects Down(0) -> enters SnowBoom at (1,2) -> explodes SFX 521
	var sb_bomber := CGOBomberClass.new()
	sb_bomber.setup(0, "P1", "Character/C00", 1, 1, Color.RED)
	sb_bomber.start_ticks = 0
	var t33_events: Array[Dictionary] = []
	sb_bomber.tile33_bounce.connect(func(_p: Node, hc: Vector2i, act: String, sfx: int) -> void:
		t33_events.append({"cell": hc, "action": act, "sfx": sfx})
	)
	var t33_grid := {
		Vector2i(2, 1): CTileInfoClass.TILE33_TURN_BOX_RT,
		Vector2i(1, 2): CTileInfoClass.TILE33_SNOW_BOOM,
	}
	var turn_wall_x: float = sb_bomber.position.x + 15.0
	sb_bomber.start_slide(3, 0, func(pos: Vector2, _pid: int) -> bool: return pos.x <= turn_wall_x, func(c: Vector2i) -> int: return int(t33_grid.get(c, 0)))
	for _i in range(12):
		sb_bomber._on_tick()
	assert(t33_events.size() == 2, "TV-T11: Expected 2 Tile33 events (redirect + explode), got %s" % str(t33_events))
	assert(t33_events[0].action == "redirect" and t33_events[0].cell == Vector2i(2, 1) and int(t33_events[0].sfx) == 523, "TV-T11: TurnBox_RT redirect + SnowDust SFX 523")
	assert(t33_events[1].action == "explode" and t33_events[1].cell == Vector2i(1, 2) and int(t33_events[1].sfx) == 521, "TV-T11: SnowBoom explode + SFX 521")
	assert(sb_bomber.slide_ticks == 0 and sb_bomber.slide_bounces == 1, "TV-T11: Slide stopped after SnowBoom with 1 bounce")
	sb_bomber.free()
	print("  [PASS] TV-T11: Tile33 SnowBallFight lookup, runtime slide mirror & SnowBoom explode verified (0x723F4A / 0x44D47D / 0x585D54)")

	# TV-T12: End-to-end bomb kick/slide & throw into PinTile01 (b[18]==1) & PinPillar01 (0x5BE35F / 0x7299A8)
	const CMapActionBombClass = preload("res://scripts/objects/c_map_action_bomb.gd")
	const CGOBombClass = preload("res://scripts/objects/cgo_bomb.gd")
	var mab := CMapActionBombClass.new()
	mab.tile_check_callback = func(c: Vector2i) -> int:
		return 1 if c == Vector2i(7, 2) else 0 # PinPillar01 at (7, 2)
	mab.pin_tile_callback = func(c: Vector2i) -> bool:
		return c == Vector2i(4, 2) # PinTile01 at (4, 2)
	# 1. Kick Right from (2, 2) stops right ON PinTile01 at (4, 2) (never overshoots)
	var kick_pin_target: Vector2i = mab.trace_kick_target(2, 2, Vector2i(1, 0))
	assert(kick_pin_target == Vector2i(4, 2), "TV-T12: Kick must stop ON PinTile01 (4, 2), got %s" % str(kick_pin_target))
	var b_pin := CGOBombClass.new()
	b_pin.set_cell(2, 2)
	var pin_exploded_cells: Array[Vector2i] = []
	b_pin.cell_changed.connect(func(_old_c: Vector2i, new_c: Vector2i) -> void:
		if new_c == Vector2i(4, 2):
			b_pin.explode()
	)
	b_pin.exploded.connect(func(b: Node2D) -> void: pin_exploded_cells.append(b.cell))
	b_pin.start_slide(Vector2i(1, 0), kick_pin_target)
	for _i in range(20):
		if b_pin.is_exploded:
			break
		b_pin._update_sliding(0.03)
	assert(b_pin.is_exploded and pin_exploded_cells == [Vector2i(4, 2)], "TV-T12: Sliding bomb must explode ON PinTile01 (4, 2)")
	# 2. Throw onto PinTile01 (4, 2) lands & explodes at (4, 2)
	var b_throw := CGOBombClass.new()
	b_throw.set_cell(1, 2)
	var throw_exploded_cells: Array[Vector2i] = []
	b_throw.cell_changed.connect(func(_old_c: Vector2i, new_c: Vector2i) -> void:
		if new_c == Vector2i(4, 2):
			b_throw.explode()
	)
	b_throw.exploded.connect(func(b: Node2D) -> void: throw_exploded_cells.append(b.cell))
	b_throw.start_throw(4, 2, Vector2i(1, 0), 0.15)
	for _i in range(10):
		if b_throw.is_exploded:
			break
		b_throw._update_thrown(0.03)
	assert(b_throw.is_exploded and throw_exploded_cells == [Vector2i(4, 2)], "TV-T12: Thrown bomb landing on PinTile01 must explode at (4, 2)")
	# 3. Kick Right from (5, 2) stops at (6, 2) against PinPillar01 at (7, 2) & slide_stopped triggers spike explode
	var kick_pillar_target: Vector2i = mab.trace_kick_target(5, 2, Vector2i(1, 0))
	assert(kick_pillar_target == Vector2i(6, 2), "TV-T12: Kick stops at (6, 2) before PinPillar01 (7, 2)")
	var b_pil := CGOBombClass.new()
	b_pil.set_cell(5, 2)
	b_pil.slide_stopped.connect(func(b: Node2D, stop_c: Vector2i, s_dir: Vector2i) -> void:
		if stop_c + s_dir == Vector2i(7, 2) and CTileInfoClass.has_spike_for_dir(pp1.spike_dir_mask, 2):
			b.explode()
	)
	b_pil.start_slide(Vector2i(1, 0), kick_pillar_target)
	for _i in range(10):
		if b_pil.is_exploded:
			break
		b_pil._update_sliding(0.03)
	assert(b_pil.is_exploded and b_pil.cell == Vector2i(6, 2), "TV-T12: Sliding bomb hitting PinPillar01 explodes at (6, 2)")
	# 4. PinGround01 (Tile16_Ground/PinGround01, 47 maps incl. Camp08: 0x71F913 -> 0x72975F -> 0x729A24 -> 0x58F806) & TANK_SHOT side spike
	var pg1: CTileInfo = CTileInfoClass.get_info("Tile16_Ground/PinGround01")
	assert(pg1 != null and pg1.tile_type == 0 and pg1.special_ground_param == 10000 and pg1.is_pin_ground, "TV-T12: PinGround01 is_pin_ground=true (0x71F913)")
	var b_tank := CGOBombClass.new()
	b_tank.set_cell(5, 2)
	b_tank.slide_stopped.connect(func(b: Node2D, stop_c: Vector2i, s_dir: Vector2i) -> void:
		if stop_c + s_dir == Vector2i(7, 2) and CTileInfoClass.has_spike_for_dir(pp1.spike_dir_mask, 2):
			b.explode()
	)
	b_tank.start_tank_shot(6, 2)
	for _i in range(10):
		if b_tank.is_exploded:
			break
		b_tank._update_tank_shot(0.03)
	assert(b_tank.is_exploded and b_tank.cell == Vector2i(6, 2), "TV-T12: Tank-shot bomb hitting PinPillar01 explodes at (6, 2)")
	mab.free()
	print("  [PASS] TV-T12: End-to-end kick/slide, throw & tank-shot into PinGround01, PinTile01 & PinPillar01 verified (0x5BE35F / 0x71F913 / 0x7299A8)")

	# TV-T13: Barbed-wire pass-through-only CGOTilePassable (Tile16_Passble/Line01..04: 0x72C5BC, 0x58F9A6, 0x59A458)
	var line01_info: CTileInfo = CTileInfoClass.get_info("Tile16_Passble/Line01")
	var line03_info: CTileInfo = CTileInfoClass.get_info("Tile16_Passble/Line03")
	assert(line01_info != null and line01_info.player_passable_dirs == [false, false, false, false] and line01_info.bomb_passable_dirs == [true, false, true, false] and not line01_info.no_spring, "TV-T13: Line01 TileInfo")
	assert(line03_info != null and line03_info.player_passable_dirs == [false, false, false, false] and line03_info.bomb_passable_dirs == [false, true, false, true] and not line03_info.no_spring, "TV-T13: Line03 TileInfo")
	var line01_tile := CGOTilePassableClass.new()
	line01_tile.init_tile(line01_info, 1601, 4, 2)
	var pass_map: Dictionary = {Vector2i(4, 2): line01_tile}
	var mab_wire := CMapActionBombClass.new()
	var wire_state := {"wall_behind": false}
	mab_wire.tile_check_callback = func(c: Vector2i) -> int:
		if bool(wire_state.wall_behind) and c == Vector2i(5, 2):
			return 1
		return 1 if c == Vector2i(7, 2) else 0
	mab_wire.bomb_passable_callback = func(from_c: Vector2i, to_c: Vector2i, dir_idx: int) -> bool:
		return CGOTilePassableClass.can_traverse_step(pass_map.get(from_c, null), pass_map.get(to_c, null), dir_idx, 1)
	mab_wire.bomb_can_rest_callback = func(c: Vector2i, dir_idx: int) -> bool:
		var pt: Variant = pass_map.get(c, null)
		if pt is CGOTilePassableClass:
			var opp: int = (dir_idx + 2) % 4
			return (pt as CGOTilePassableClass).is_player_passable_from_dir(opp) and (pt as CGOTilePassableClass).is_bomb_passable_from_dir(opp)
		return true
	# 1. Kick Right through Line01 at (4,2) with open cell (5,2) -> passes through to (6,2) before wall at (7,2)
	assert(mab_wire.trace_kick_target(2, 2, Vector2i(1, 0)) == Vector2i(6, 2), "TV-T13: Kick passes through Line01 when behind is open (0x72C5BC)")
	# 2. Kick Right into Line01 at (4,2) with wall directly behind at (5,2) -> stops BEFORE Line01 at (3,2), NEVER inside (4,2)!
	wire_state.wall_behind = true
	assert(mab_wire.trace_kick_target(2, 2, Vector2i(1, 0)) == Vector2i(3, 2), "TV-T13: Kick stops BEFORE Line01 when behind is blocked (0x72C5BC)")
	# 3. Kick Down into vertical Line01 at (4,2) -> blocked immediately at (4,1)
	assert(mab_wire.trace_kick_target(4, 1, Vector2i(0, 1)) == Vector2i(4, 1), "TV-T13: Vertical kick blocked by Line01 bomb_passable_dirs")
	# 4. Throw Right from (1,2): 3rd cell is Line01 (4,2) -> skips over Line01 to open cell (5,2), NEVER lands inside (4,2)!
	wire_state.wall_behind = false
	assert(mab_wire.trace_throw_target(1, 2, Vector2i(1, 0)) == Vector2i(5, 2), "TV-T13: Throw skips over Line01 (0x58F9A6)")
	# 5. Spring Right from (3,2) toward Line01 at (4,2) -> treats Line01 as +1 obstacle via is_player_passable_from_dir, lands at (5,2)
	var sp_bomber := CGOBomberClass.new()
	sp_bomber.setup(1, "WireTest", "C00", 3, 2, Color.BLUE, false)
	sp_bomber.dir = 3 # Right (ot_dir = 2)
	sp_bomber.apply_item("Spring")
	var wire_jumped: int = sp_bomber.try_use_spring(
		func(gp: Vector2i) -> bool:
			var pt: Variant = pass_map.get(gp, null)
			return pt is CGOTilePassableClass and not (pt as CGOTilePassableClass).is_player_passable_from_dir(0),
		15, 13
	)
	assert(wire_jumped == 1 and sp_bomber.spring_target_cell == Vector2i(5, 2), "TV-T13: Spring jumps OVER Line01 to (5,2), never landing inside (0x59A458)")
	sp_bomber.free()
	line01_tile.free()
	mab_wire.free()
	print("  [PASS] TV-T13: Barbed-wire Tile16_Passble/Line01..04 kick look-ahead, throw no-land & Spring jump-over verified (0x72C5BC / 0x58F9A6 / 0x59A458)")

	# TV-GCE1 & TV-GCE2: Ground b[28] (Tile03_Ground/Tile07 chain explosion) vs b[24] (Cliff00) & b[32] (Rail00)
	var pit_info: CTileInfoClass = CTileInfoClass.get_info("Tile03_Ground/Tile07")
	assert(pit_info != null and pit_info.is_chain_explode_ground and not pit_info.is_special_ground and not pit_info.is_rail_or_race_ground, "TV-GCE1: Tile03_Ground/Tile07 must have b[28]=1 (is_chain_explode_ground)")
	var cliff_info: CTileInfoClass = CTileInfoClass.get_info("Tile08_Ground/Cliff00")
	assert(cliff_info != null and cliff_info.is_special_ground and not cliff_info.is_chain_explode_ground, "TV-GCE2: Tile08_Ground/Cliff00 must have b[24]=1 only (no chain)")
	var rail_info: CTileInfoClass = CTileInfoClass.get_info("Tile08_Ground/Rail00")
	assert(rail_info != null and rail_info.is_rail_or_race_ground and not rail_info.is_chain_explode_ground, "TV-GCE2: Tile08_Ground/Rail00 must have b[32]=1 (is_rail_or_race_ground)")
	var rail_bomber := CGOBomberClass.new()
	rail_bomber.setup(0, "RailTest", "C00", 2, 2, Color.RED, false)
	rail_bomber.on_rail_or_race_ground = true
	rail_bomber._update_visuals()
	assert(rail_bomber.shadow.visible == false, "TV-GCE2: on_rail_or_race_ground (b[32]) hides bomber shadow (0x5A6574)")
	rail_bomber.free()

	var mab_gce := CMapActionBombClass.new()
	var tile07_cells := [Vector2i(3, 3), Vector2i(11, 9)]
	var non_chain_cells := [Vector2i(2, 2), Vector2i(10, 8)]
	mab_gce.chain_ground_cells_callback = func(center: Vector2i) -> Array[Vector2i]:
		var out: Array[Vector2i] = []
		if tile07_cells.has(center):
			for c in tile07_cells:
				if c != center: out.append(c)
		return out
	var last_blast: Array[Vector2i] = []
	mab_gce.bomb_exploded.connect(func(_c: Vector2i, cells: Array[Vector2i]) -> void:
		last_blast.clear()
		last_blast.append_array(cells))
	var b_non := mab_gce.place_bomb(non_chain_cells[0].x, non_chain_cells[0].y, 1, 0)
	b_non.explode()
	assert(last_blast.has(non_chain_cells[0]) and not last_blast.has(non_chain_cells[1]), "TV-GCE2: Cliff/Rail (b[24]/b[32]) do NOT chain-explode")
	var b_t07 := mab_gce.place_bomb(tile07_cells[0].x, tile07_cells[0].y, 1, 0)
	b_t07.explode()
	for expect_c in [Vector2i(11, 9), Vector2i(10, 9), Vector2i(12, 9), Vector2i(11, 8), Vector2i(11, 10)]:
		assert(last_blast.has(expect_c), "TV-GCE1: Tile03_Ground/Tile07 (b[28]=1) chain-explodes linked cell + 1-cell cross: %s" % str(expect_c))
	mab_gce.free()
	var gm_gce := preload("res://scripts/ai/c_grid_man.gd").new()
	gm_gce.set_chain_ground_cell(Vector2i(3, 3), true)
	gm_gce.set_chain_ground_cell(Vector2i(11, 9), true)
	gm_gce.add_bomb(Vector2i(3, 3), 1, 10, 100)
	assert(not gm_gce.is_cell_safe(Vector2i(11, 9), 20) and not gm_gce.is_cell_safe(Vector2i(12, 9), 20), "TV-GCE1: CGridMan marks b[28] linked cell + 1-cell cross unsafe (0x72AFC1)")
	assert(gm_gce.is_cell_safe(Vector2i(10, 8), 20), "TV-GCE2: CGridMan keeps unrelated cells safe")
	print("  [PASS] TV-GCE1 & TV-GCE2: Tile03_Ground/Tile07 (b[28]) chain explosion vs Cliff/Rail (b[24]/b[32]) + CGridMan verified")

	for n in [herb_tile, tent_tile, water_tile, box2, indest, exp_box, mov_box, g_tile, s_tile]:
		n.free()
	CTileInfoClass._by_name.clear()
	print("[TEST] ALL MAP TILE TESTS PASSED!")
	quit(0)
