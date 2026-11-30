extends SceneTree

const CItemAttrClass = preload("res://scripts/objects/citem_attr.gd")
const CGOItemBoxClass = preload("res://scripts/objects/cgo_item_box.gd")
const CGameItemManClass = preload("res://scripts/objects/c_game_item_man.gd")
const CGOBomberClass = preload("res://scripts/objects/cgo_bomber.gd")
const CGOTileGroundClass = preload("res://scripts/objects/cgo_tile_ground.gd")
const CTileInfoClass = preload("res://scripts/objects/ctile_info.gd")

func _init() -> void:
	print("[TEST] Running Active Item Box (CGOItemBox) & CGameItemMan tests (TV-I1..TV-I8)...")

	# TV-I1: CGOItemBox 24-slot capacity, merge & bounds (0x5B70E6 / 0x5B75BD / 0x5B8396)
	var box := CGOItemBoxClass.new()
	assert(box.slots.size() == 24, "TV-I1: CGOItemBox has 24 slots")
	assert(box.get_slot(-1).is_empty() and box.get_slot(24).is_empty(), "TV-I1: Out-of-range get_slot")
	assert(box.get_slot_count(-1) == 0 and box.get_slot_count(24) == 0, "TV-I1: Out-of-range get_slot_count")
	var s_ban: int = box.add_item("Banana3")
	assert(s_ban == 0 and box.get_slot_count(s_ban) == 3, "TV-I1: Banana3 allocates slot 0 with 3 charges")
	var s_ban2: int = box.add_item("Banana2")
	assert(s_ban2 == 0 and box.get_slot_count(s_ban) == 5, "TV-I1: Banana2 merges into Banana slot (count=5)")
	print("  [PASS] TV-I1: CGOItemBox 24-slot capacity, merge & bounds (0x5B70E6/0x5B75BD/0x5B8396)")

	# TV-I2: Two-tier context_slot vs manual_slot fallback (0x5B836B / 0x5B7F91 / 0x5B877C)
	var s_ndl: int = box.add_item("Item/ItemNiddle")
	assert(box.select_manual_slot(s_ban) and box.manual_slot == s_ban, "TV-I2: Manual slot set to Banana")
	assert(box.select_slot(s_ndl) and box.context_slot == s_ndl, "TV-I2: Context slot set to Needle")
	assert(box.get_active_slot() == s_ndl, "TV-I2: Active slot prefers context_slot (0x5B836B)")
	var used: Dictionary = box.consume_selected()
	assert(str(used.get("name", "")) == "Item/ItemNiddle" and box.context_slot == -1, "TV-I2: Consuming clears context_slot (0x5B87B1)")
	assert(box.get_active_slot() == s_ban, "TV-I2: Falls back to manual_slot (Banana)")
	print("  [PASS] TV-I2: Two-tier context_slot -> manual_slot fallback (0x5B836B/0x5B7F91/0x5B877C)")

	# TV-I3: Excluded cycle types (12/24) & 24-entry history ring (0x5B7582 / 0x5B84CB)
	var s_span: int = box.add_item("Item/ItemSpanner")
	var s_scan: int = box.add_item("Item/ItemScanner")
	assert(box.is_excluded_from_cycle(s_span) == true, "TV-I3: item_type 12 excluded (0x5B7582)")
	assert(box.is_excluded_from_cycle(s_scan) == true, "TV-I3: item_type 24 excluded (0x5B7582)")
	assert(box.is_excluded_from_cycle(s_ban) == false, "TV-I3: Banana not excluded")
	assert(box.manual_slot == s_ban, "TV-I3: Excluded items did not overwrite manual_slot")
	assert(box.history_ring.size() >= 1 and box.history_ring[box.history_ring.size() - 1] == s_ban, "TV-I3: history_ring tracks manual selections (0x5B84CB)")
	print("  [PASS] TV-I3: Excluded cycle types (12/24) & history_ring (0x5B7582/0x5B84CB)")

	# TV-I4: Bubble trap auto-select priority: Needle family -> Oxygen (0x59B51B / 0x59E53F)
	box.clear()
	var s_oxy: int = box.add_item("Item/ItemOxygen")
	var s_sj: int = box.add_item("Item/ItemSJNeedle1")
	assert(box.on_trapped_in_bubble() == true and box.get_active_slot() == s_sj, "TV-I4: Prefers Needle variant over Oxygen (0x59B51B)")
	box.consume_selected()
	assert(box.on_trapped_in_bubble() == true and box.get_active_slot() == s_oxy, "TV-I4: Falls back to Oxygen after Needle used (0x59E53F)")
	print("  [PASS] TV-I4: Bubble trap auto-select priority Needle -> Oxygen (0x59B51B/0x59E53F)")

	# TV-I5: Match start auto-select: Scanner -> Dart (0x5A517F)
	box.clear()
	var s_dart: int = box.add_item("Item/ItemDart")
	assert(box.on_match_start() == true and box.get_active_slot() == s_dart, "TV-I5: Selects Dart when no Scanner")
	var s_sc2: int = box.add_item("Item/ItemScanner")
	assert(box.on_match_start() == true and box.get_active_slot() == s_sc2, "TV-I5: Prefers Scanner over Dart (0x5A517F)")
	print("  [PASS] TV-I5: Match start auto-select Scanner -> Dart (0x5A517F)")

	# TV-I6: CGameItemMan ground trap placement, self-cell immunity & trigger (0x5BFE98 / 0x89B145 / 0x89B623)
	var man := CGameItemManClass.new()
	var bomber := CGOBomberClass.new()
	bomber.setup(0, "P1", "Character/C00", 2, 2, Color.RED)
	bomber.start_ticks = 0
	bomber.apply_item("Banana3")
	# Blocked wall cell fails without consuming charge
	assert(man.try_place_bomber_trap(bomber, CGOTileGroundClass.TRAP_BANANA, 15, 13, 1) == false, "TV-I6: Wall blocks trap placement")
	assert(bomber.banana_count == 3, "TV-I6: Failed placement preserves charge")
	# Open ground cell places trap, consumes 1 charge, grants self-immunity
	assert(man.try_place_bomber_trap(bomber, CGOTileGroundClass.TRAP_BANANA, 15, 13, 0) == true, "TV-I6: Ground trap placed")
	assert(bomber.banana_count == 2 and bomber._placed_trap_cell == Vector2i(2, 2), "TV-I6: Charge consumed & self-immunity set")
	assert(man.check_bomber_ground_trap(bomber, Vector2(1, 0), null, Callable(), bomber.position) == 0, "TV-I6: Self-immunity skips trigger (0x59C2B2)")
	# Leave and re-enter triggers Banana slide until wall
	bomber._placed_trap_cell = Vector2i(-1, -1)
	var stop_x: float = bomber.position.x + 45.0
	var triggered: int = man.check_bomber_ground_trap(
		bomber, Vector2(1, 0), null,
		func(pos: Vector2, _pid: int) -> bool: return pos.x <= stop_x,
		bomber.position
	)
	assert(triggered == CGOTileGroundClass.TRAP_BANANA and bomber.action == "slide_jump" and bomber.slide_ticks == 999, "TV-I6: Re-entry triggers Banana slide")
	for _t in range(8):
		bomber._on_tick()
	assert(bomber.slide_ticks == 0 and bomber.action == "idle", "TV-I6: Slide stops at obstacle (0x59E23F)")
	man.clear()
	print("  [PASS] TV-I6: CGameItemMan placement, self-immunity & Banana slide trigger (0x5BFE98/0x89B145/0x89B623)")

	# TV-I7: CGameItemMan.resolve_banana_slide_dir (0x593737)
	var conv_r: CTileInfoClass = CTileInfoClass.get_info("TileConv/ConvRR00") # visual dir Right(2) -> bomber dir Right(3)
	assert(CGameItemManClass.resolve_banana_slide_dir(0, Vector2(-1, 0), conv_r) == 2, "TV-I7: Active move_dir Left(2) wins")
	assert(CGameItemManClass.resolve_banana_slide_dir(0, Vector2.ZERO, conv_r) == 3, "TV-I7: Conveyor visual dir Right(3) when idle")
	assert(CGameItemManClass.resolve_banana_slide_dir(1, Vector2.ZERO, null) == 1, "TV-I7: Facing dir Up(1) on normal ground")
	print("  [PASS] TV-I7: CGameItemMan.resolve_banana_slide_dir priority verified (0x593737)")

	# TV-I8: CGOBomber backwards-compatible counts & HUD synced with item_box
	bomber.item_box.clear()
	bomber.apply_item("Item/ItemNiddle")
	bomber.apply_item("Item/ItemOxygen")
	bomber.apply_item("Item/ItemDart")
	bomber.apply_item("Banana2")
	bomber.apply_item("Item/ItemBond")
	bomber.apply_item("Item/ItemTrap")
	assert(bomber.needle_count == 1 and bomber.oxygen_count == 1 and bomber.dart_count == 3, "TV-I8: Consumable counts synced")
	assert(bomber.banana_count == 2 and bomber.bond_count == 3 and bomber.mine_count == 2, "TV-I8: Ground trap counts synced")
	var inv: Array[Dictionary] = bomber.get_inventory_slots()
	assert(inv.size() == 6 and int(inv[0].count) == 1 and int(inv[2].count) == 3 and int(inv[3].count) == 2, "TV-I8: 6-slot personal bar synced")
	bomber.trap_in_bubble()
	var qhud: Dictionary = bomber.get_quick_item_hud()
	assert(str(qhud.get("sprite", "")) == "Item/Niddle" and int(qhud.get("count", 0)) == 1, "TV-I8: Trapped HUD auto-selects Needle")
	bomber.free()
	CTileInfoClass._by_name.clear()
	print("  [PASS] TV-I8: CGOBomber properties, trap auto-select & HUD synced with CGOItemBox")

	# TV-I9: CItemAttr loads full 269 items & 16 ships directly from Assets/fx/Attr/ItemAttr/item_attr.json (0x89F3DE)
	CItemAttrClass.load_data()
	assert(CItemAttrClass.get_item_count() == 269, "TV-I9: Expected 269 items from Assets ItemAttr, got %d" % CItemAttrClass.get_item_count())
	assert(CItemAttrClass.get_ship_count() == 16, "TV-I9: Expected 16 ships from Assets ItemAttr, got %d" % CItemAttrClass.get_ship_count())
	assert(not CItemAttrClass.get_item_info("Spring").is_empty(), "TV-I9: Spring lookup works")
	assert(not CItemAttrClass.get_ship_attr("Shark").is_empty(), "TV-I9: Ship 16 Shark lookup works")
	print("  [PASS] TV-I9: CItemAttr loads all 269 items & 16 ships from Assets (0x89F3DE)")

	# TV-I10: Shield (29), Potion (25), Nitro (31) are active items in CGOItemBox, not instant on pickup (0x89BDEA)
	var b2 := CGOBomberClass.new()
	b2.setup(1, "P2", "Character/C00", 3, 3, Color.BLUE)
	b2.start_ticks = 0
	b2.apply_item("Item/ItemShield")
	assert(b2.shield_ticks == 0 and b2.item_box.get_count_by_type(29) == 2, "TV-I10: Shield stored with 2 charges, not instant")
	assert(b2.try_use_shield() == true and b2.shield_ticks == 67 and b2.item_box.get_count_by_type(29) == 1, "TV-I10: Shield activates 2000ms (67 ticks) & consumes 1")
	b2.apply_item("Item/ItemPotion")
	assert(b2.item_box.get_count_by_type(25) == 3, "TV-I10: Potion stored with 3 charges")
	assert(b2.try_use_potion() == false and b2.item_box.get_count_by_type(25) == 3, "TV-I10: Potion rejected when no debuff (0x59A383)")
	b2.bond_ticks = 200
	b2.reverse_dir_ticks = 100
	assert(b2.try_use_potion() == true and b2.bond_ticks == 0 and b2.reverse_dir_ticks == 0 and b2.item_box.get_count_by_type(25) == 2, "TV-I10: Potion clears debuffs & consumes 1")
	b2.apply_item("Nitro")
	assert(b2.kart_nitro_ticks == 0 and b2.item_box.get_count_by_type(31) == 3, "TV-I10: Nitro stored with 3 charges")
	assert(b2.try_use_nitro() == false, "TV-I10: Nitro requires Kart mount (0x59BAF6)")
	b2.equip_mount("Kart")
	assert(b2.try_use_nitro() == true and b2.kart_nitro_ticks == 300 and b2.item_box.get_count_by_type(31) == 2, "TV-I10: Nitro activates on Kart")
	b2.apply_item("Item/ItemFuel")
	assert(b2.try_use_fuel() == true and b2.kart_fuel_ticks == 168, "TV-I10: Fuel sets 168 ticks energy on Kart (0x59BA8A)")
	print("  [PASS] TV-I10: Active Shield (67t), Potion (debuff-guarded), Nitro & Fuel verified (0x89BDEA)")

	# TV-I11: Spring (26, 0x59A458) jumps 1..3 blocked cells & consumes jump_dist charges; blocked while mounted
	b2.destroy_mount()
	b2.set_cell(2, 2)
	b2.dir = 3 # Right
	b2.apply_item("Spring") # 3 charges
	var walls: Array[Vector2i] = [Vector2i(3, 2), Vector2i(4, 2)]
	var jumped: int = b2.try_use_spring(func(gp: Vector2i) -> bool: return gp in walls, 15, 13)
	assert(jumped == 2 and b2.spring_ticks > 0 and b2.cell == Vector2i(2, 2) and b2.item_box.get_count_by_type(26) == 1, "TV-I11: Spring jumped 2 walls & consumed 2 charges (no tick-0 cell snap)")
	for _sp_t in range(b2.spring_total_ticks + 2):
		b2._on_tick()
	assert(b2.spring_ticks == 0 and b2.cell == Vector2i(5, 2), "TV-I11: Spring landed at (5,2) after stepping ticks")
	# Only 1 charge left -> cannot jump 2 walls
	b2.set_cell(2, 2)
	assert(b2.try_use_spring(func(gp: Vector2i) -> bool: return gp in walls, 15, 13) == 0 and b2.cell == Vector2i(2, 2), "TV-I11: Spring rejects when charges < jump_dist")
	print("  [PASS] TV-I11: Spring 1..3-cell jump & variable charge consumption verified (0x59A458)")

	# TV-I12: Drill (27, 0x59A700), Scanner (24), Sensor (30), CookieRoller (34), TeamShield (51) & CpNiddle (45)
	b2.set_cell(2, 2)
	b2.dir = 3 # Right -> target (3, 2)
	b2.apply_item("Drill")
	var broken_cells: Array[Vector2i] = []
	assert(b2.try_use_drill(func(gp: Vector2i) -> bool: return gp == Vector2i(3, 2), func(gp: Vector2i) -> void: broken_cells.append(gp), 15, 13) == true, "TV-I12: Drill breaks adjacent block")
	assert(broken_cells.size() == 1 and broken_cells[0] == Vector2i(3, 2) and b2.item_box.get_count_by_type(27) == 2, "TV-I12: Drill broke (3,2) & consumed 1")
	b2.apply_item("Item/ItemScanner")
	assert(b2.try_use_scanner() == true and b2.scanner_ticks == 244 and b2.scanner_solid_ticks == 144 and b2.scanner_active == true, "TV-I12: Scanner sets 144 solid / 244 total ticks (0x5971BE)")
	for _st in range(244):
		b2._on_tick()
	assert(b2.scanner_ticks == 0 and b2.scanner_active == false, "TV-I12: Scanner expires after 244 ticks (0x5A6C9F)")
	b2.apply_item("Item/ItemSensor")
	assert(b2.try_use_sensor() == true and b2.sensor_ticks == 1000, "TV-I12: Sensor sets 30000ms = 1000 ticks (0x59C5F7)")
	b2.apply_item("Item/ItemCookieRoller")
	assert(b2.try_use_cookie_roller() == true and b2.cookie_roller_ticks == 77, "TV-I12: CookieRoller sets 77 ticks (0x5972E3)")
	var mate := CGOBomberClass.new()
	mate.setup(2, "P3", "Character/C01", 6, 6, Color.GREEN)
	mate.team_id = 0
	b2.team_id = 0
	b2.apply_item("Item/ItemTeamShield")
	assert(b2.try_use_team_shield([b2, mate]) == true and b2.shield_ticks == 166 and mate.shield_ticks == 166, "TV-I12: TeamShield shields self & teammate 166 ticks (0x5A585E)")
	mate.shield_ticks = 0
	mate.trap_in_bubble()
	b2.apply_item("Item/ItemCpNiddle")
	assert(b2.try_use_couple_needle([b2, mate]) == true and not mate.in_bubble, "TV-I12: CpNiddle rescues trapped teammate (0x59BEB9)")
	mate.free()
	b2.free()
	print("  [PASS] TV-I12: Drill, Scanner, Sensor, CookieRoller, TeamShield & CpNiddle verified")

	# TV-I13: sub_97569E mode/map allowlist
	assert(CGOItemBoxClass.is_item_allowed(0, 12, 15, 0, false) == false, "TV-I13: MonS2Spanner requires Monster S2")
	assert(CGOItemBoxClass.is_item_allowed(0, 12, 15, 0, true) == true, "TV-I13: MonS2Spanner allowed in Monster S2")
	assert(CGOItemBoxClass.is_item_allowed(0, 21, 0, 146, false) == false, "TV-I13: Dart disabled on Snow map 146")
	assert(CGOItemBoxClass.is_item_allowed(0, 26, 0, 247, false) == false, "TV-I13: Spring disabled on map 247")
	assert(CGOItemBoxClass.is_item_allowed(11, 41, 0, 0, false) == true and CGOItemBoxClass.is_item_allowed(0, 41, 0, 0, false) == false, "TV-I13: Hedgehog items require mode 11")
	assert(CGOItemBoxClass.is_item_allowed(17, 50, 0, 0, false) == true and CGOItemBoxClass.is_item_allowed(0, 50, 0, 0, false) == false, "TV-I13: RPG potion requires mode 17")
	assert(CGOItemBoxClass.is_item_allowed(0, 111, 0, 0, false) == false, "TV-I13: type 111 never usable")
	assert(CGOItemBoxClass.is_item_allowed(0, 1000, 0, 0, false, true) == true and CGOItemBoxClass.is_item_allowed(0, 23, 0, 0, false, true) == false, "TV-I13: HiddenCatch allows only 1000")
	print("  [PASS] TV-I13: Mode/map item allowlist (sub_97569E) verified")

	# TV-I14: RemoteBomb (type 28) stays armed indefinitely until detonate_owner_remote_bomb()
	var MapActionBombClass = preload("res://scripts/objects/c_map_action_bomb.gd")
	var bomb_mgr = MapActionBombClass.new()
	var rb = bomb_mgr.place_bomb(3, 3, 2, 0, "Bomb/RemoteBomb", true)
	assert(rb != null and rb.is_remote == true, "TV-I14: RemoteBomb placed with is_remote=true")
	for _t in range(120):
		rb._on_update(0.033)
	assert(not rb.is_exploded and rb.bomb_state == rb.State.IDLE, "TV-I14: RemoteBomb does not auto-explode after 4s")
	assert(bomb_mgr.detonate_owner_remote_bomb(0) == true and rb.is_exploded, "TV-I14: RemoteBomb detonates on manual trigger")
	assert(bomb_mgr.detonate_owner_remote_bomb(0) == false, "TV-I14: No second remote bomb to detonate")
	rb.free()
	bomb_mgr.free()
	print("  [PASS] TV-I14: RemoteBomb manual detonation verified")

	# TV-I15: Excluded-from-cycle items (type 12 Spanner / type 24 Scanner) select via context_slot without clobbering manual_slot
	var box_ctx := CGOItemBoxClass.new()
	var dart_idx: int = box_ctx.add_item("Item/ItemDart")
	var scan_idx: int = box_ctx.add_item("Item/ItemScanner")
	assert(box_ctx.manual_slot == dart_idx and box_ctx.context_slot == scan_idx and box_ctx.get_active_slot() == scan_idx, "TV-I15: Scanner selected via context_slot")
	box_ctx.consume_slot(scan_idx)
	assert(box_ctx.get_active_slot() == dart_idx, "TV-I15: Consuming Scanner falls back to manual_slot (Dart)")
	print("  [PASS] TV-I15: Scanner/MountUpgrade context_slot selection & fallback verified")

	# TV-V1..TV-V5: Task 17 Active Items VFX, Animations, Projectiles & SFX
	var bv := CGOBomberClass.new()
	bv.setup(0, "VFXTester", "Character/C00", 2, 2, Color.RED)
	bv.start_ticks = 0
	# TV-V1: Shield & TeamShield sprite rings + ping-pong (+1 on *On, +3 on *Flash)
	bv.apply_item("Item/ItemShield")
	assert(bv.try_use_shield() == true and bv.get_shield_sprite_name() == "Item/ShieldOn", "TV-V1: Shield starts with Item/ShieldOn")
	bv._on_tick()
	assert(bv.shield_anim_tick == 1, "TV-V1: ShieldOn advances +1/tick (0x5a79ba)")
	bv.shield_ticks = 20
	assert(bv.get_shield_sprite_name() == "Item/ShieldFlash", "TV-V1: Shield switches to Item/ShieldFlash <= param1 (33t)")
	bv._on_tick()
	assert(bv.shield_anim_tick == 4, "TV-V1: ShieldFlash advances +3/tick (0x5a7989)")
	bv.apply_item("Item/ItemTeamShield")
	assert(bv.try_use_team_shield([bv]) == true and bv.get_shield_sprite_name() == "Item/TeamShieldOn", "TV-V1: TeamShield uses Item/TeamShieldOn")
	# TV-V2: CGODart DIR_FRAMES [3,1,0,2], throw anim, wall stop & large-map raycast (0x599ECE / 0x57EC6C)
	var DartClass = preload("res://scripts/objects/cgo_dart.gd")
	assert(DartClass.DIR_FRAMES == [3, 1, 0, 2], "TV-V2: ThrownDart DIR_FRAMES matches ObjectTable [3,1,0,2]")
	bv.dir = 3 # Right
	bv.apply_item("Item/ItemDart")
	var rc_wall: Dictionary = DartClass.raycast(bv.cell, bv.dir, 15, 13, Callable(), func(c: Vector2i) -> bool: return c == Vector2i(3, 2))
	assert(int(rc_wall.distance_px) == 40, "TV-V2: Dart raycast stops at adjacent wall (0x599ECE)")
	var rc_wide: Dictionary = DartClass.raycast(Vector2i(2, 2), 3, 40, 10, Callable(), func(_c: Vector2i) -> bool: return false)
	assert(int(rc_wide.distance_px) == 38 * 40, "TV-V2: Dart raycast uses full map width (40x10), not hardcoded 15x13")
	var dart = bv.try_fire_dart(int(rc_wall.distance_px))
	assert(dart != null and bv.cur_state_idx == bv.STATE_THROW_BASE + 2 and dart.z_index >= 40, "TV-V2: Dart triggers throw anim & renders above tiles")
	dart.step_tick() # traveled=30, 30+30=60 > 40 -> expires (0x57EC6C)
	assert(not dart.active, "TV-V2: Dart expires when traveled+30 > max_distance (0x57EC6C)")
	dart.free()
	# TV-V3a: Spring 7px/tick integer parabolic leap (0x598B26 -> 0x598840: state 31..34, T-=2, dy<=0, no tick-0 cell snap)
	bv.set_cell(2, 2)
	bv.dir = 3
	bv.apply_item("Spring")
	var sp_walls: Array[Vector2i] = [Vector2i(3, 2), Vector2i(4, 2)]
	assert(bv.try_use_spring(func(gp: Vector2i) -> bool: return gp in sp_walls, 15, 13) == 2, "TV-V3a: Spring jumps 2 walls")
	assert(bv.spring_ticks > 0 and bv.cell == Vector2i(2, 2) and bv.cur_state_idx == bv.STATE_SLIDE_JUMP_HOLD_BASE + 2, "TV-V3a: Spring enters state 31..34 without snapping cell on tick 0 (0x598b6a)")
	assert(bv.try_use_spring(func(gp: Vector2i) -> bool: return gp in sp_walls, 15, 13) == 0, "TV-V3a: cannot re-trigger Spring mid-air (0x59D510)")
	var min_dy: int = 0
	for _st2 in range(bv.spring_total_ticks + 2):
		bv._on_tick()
		min_dy = mini(min_dy, bv.spring_dy)
	assert(min_dy < -25, "TV-V3a: integer parabola reaches apex < -25px (got %d)" % min_dy)
	assert(bv.spring_ticks == 0 and bv.spring_dy == 0 and bv.cell == Vector2i(5, 2) and bv.cur_state_idx == bv.STATE_STOP_BASE + 2, "TV-V3a: Spring lands cleanly at (5,2) & returns to stop state")
	# TV-V3b: CTileInfo.no_spring flag (0x5CA183 -> 0x72985E) blocks jump over/onto unjumpable tiles
	CTileInfoClass.load_data()
	var rock10: CTileInfoClass = CTileInfoClass.get_info("Tile07_Static/Rock10")
	var house_b: CTileInfoClass = CTileInfoClass.get_info("Tile00_Static/HouseBlue")
	var pass00: CTileInfoClass = CTileInfoClass.get_info("Tile10_Passable/BasicBlock_pass00")
	assert(rock10 != null and rock10.no_spring, "TV-V3b: Tile07_Static/Rock10 has no_spring == true (0x5CA183)")
	assert(house_b != null and not house_b.no_spring, "TV-V3b: Tile00_Static/HouseBlue has no_spring == false")
	assert(pass00 != null and pass00.no_spring, "TV-V3b: Tile10_Passable/BasicBlock_pass00 has no_spring == true (0x5CA183)")
	bv.set_cell(2, 2)
	bv.dir = 3
	bv.apply_item("Spring")
	var charges_before: int = bv.item_box.get_count_by_type(26)
	assert(bv.try_use_spring(func(gp: Vector2i) -> bool: return gp == Vector2i(3, 2), 15, 13, func(gp: Vector2i) -> bool: return gp == Vector2i(3, 2)) == 0, "TV-V3b: no_spring tile rejects jump")
	assert(bv.item_box.get_count_by_type(26) == charges_before, "TV-V3b: rejected no_spring jump consumes 0 charges")
	# TV-V3c: Passable exit guard (0x5C1027), 2P leash guard (0x72906D) & airborne trap immunity
	assert(bv.try_use_spring(func(gp: Vector2i) -> bool: return gp == Vector2i(3, 2), 15, 13, Callable(), func(_gp: Vector2i, _ot_d: int) -> bool: return false) == 0, "TV-V3c: blocked Passable exit rejects jump (0x5C1027)")
	assert(bv.try_use_spring(func(gp: Vector2i) -> bool: return gp == Vector2i(3, 2), 15, 13, Callable(), Callable(), func(_gp: Vector2i) -> bool: return false) == 0, "TV-V3c: 2P camera leash rejects jump (0x72906D)")
	var trap_man := CGameItemManClass.new()
	assert(trap_man.place_ground_trap(Vector2i(2, 2), CGOTileGroundClass.TRAP_BANANA, 9, 15, 13, 0), "TV-V3c: place trap at (2,2)")
	bv.spring_ticks = 5
	assert(trap_man.check_bomber_ground_trap(bv, Vector2.RIGHT, null, func(_p: Vector2, _i: int) -> bool: return true, Vector2.ZERO) == CGOTileGroundClass.TRAP_NONE, "TV-V3c: airborne spring_ticks > 0 skips ground trap")
	bv.spring_ticks = 0
	trap_man.clear()
	# TV-V4: Drill animation state 35..38 & lock
	bv.set_cell(2, 2)
	bv.dir = 3
	bv.apply_item("Drill")
	assert(bv.try_use_drill(func(gp: Vector2i) -> bool: return gp == Vector2i(3, 2), func(_gp: Vector2i) -> void: pass, 15, 13) == true, "TV-V4: Drill succeeds")
	assert(bv.drill_ticks == 12 and bv.cur_state_idx == bv.STATE_DRILL_BASE + 2, "TV-V4: Drill enters state 35..38 (0x59A700)")
	# TV-V5: CookieRoller speed boost & Needle STATE_RELEASE (26)
	bv.apply_item("Item/ItemCookieRoller")
	assert(bv.try_use_cookie_roller() == true and bv.get_effective_speed() == bv.speed_max, "TV-V5: CookieRoller boosts speed to speed_max (0x5972E3)")
	bv.shield_ticks = 0
	bv.trap_in_bubble()
	bv.apply_item("Item/ItemNiddle")
	assert(bv.use_needle() == true and bv.cur_state_idx == bv.STATE_RELEASE, "TV-V5: Needle rescue plays STATE_RELEASE (26)")
	# TV-V6: WildGinseng (10s=333t) & MyriadGinseng (15s=500t) +4 speed, +5 bombs, +5 power & 3-phase VFX (0x59A1B8 / 0x4AD0AA / 0x4AD113 / 0x4AD0D1)
	bv.cookie_roller_ticks = 0
	bv.speed = 3
	bv.speed_max = 7
	bv.bombs_cur = 1
	bv.bombs_max = 10
	bv.power_cur = 1
	bv.power_max = 7
	bv.apply_item("Item/ItemWildGinseng")
	assert(bv.try_use_ginseng() == true and bv.ginseng_ticks == 333 and bv.get_effective_speed() == 7, "TV-V6: WildGinseng sets 333t (10s) & +4 speed")
	assert(bv.get_effective_bomb_capacity() == 6 and bv.get_effective_bomb_power() == 6, "TV-V6: WildGinseng adds +5 bombs (0x4AD113) & +5 power (0x4AD0D1)")
	bv.current_map_id = 239
	assert(bv.get_effective_bomb_capacity() == 1 and bv.get_effective_bomb_power() == 1 and bv.get_effective_speed() == 7, "TV-V6: Map 239 skips Ginseng bomb/power bonus (0x4AD113/0x4AD0D1)")
	bv.current_map_id = 0
	assert(bv.get_ginseng_sprite_info().get("sprite", "") == "Item/GinsengEffectStart", "TV-V6: Ginseng starts with Item/GinsengEffectStart")
	assert(bv.try_use_ginseng() == false, "TV-V6: Cannot stack Ginseng while active (0x59a1d7)")
	for _gt in range(10):
		bv._on_tick()
	assert(bv.get_ginseng_sprite_info().get("sprite", "") == "Item/GinsengEffectOn", "TV-V6: Ginseng enters Item/GinsengEffectOn after 8t")
	bv.ginseng_ticks = 1
	bv._on_tick()
	assert(bv.ginseng_ticks == 0 and bv.ginseng_off_ticks == 8 and bv.get_effective_speed() == 3 and bv.get_effective_bomb_capacity() == 1 and bv.get_effective_bomb_power() == 1, "TV-V6: Ginseng reverts all 3 stats on expiry")
	assert(bv.get_ginseng_sprite_info().get("sprite", "") == "Item/GinsengEffectOff", "TV-V6: Ginseng plays Item/GinsengEffectOff on expiry")
	bv.apply_item("Item/ItemMyriadGinseng")
	assert(bv.try_use_ginseng() == true and bv.ginseng_ticks == 500, "TV-V6: MyriadGinseng sets 500t (15s)")
	bv.free()
	print("  [PASS] TV-V1..TV-V5: Shield rings, Dart frames/wall-stop, Spring arc, Drill anim & CookieRoller verified")

	print("[TEST] ALL ITEM BOX & GAME ITEM MANAGER TESTS PASSED!")
	quit(0)
