extends SceneTree

## Headless test suite for Task 26: Map Items Lifecycle (CGOItem, CPlayMap Grid, CItemMan / CGameItemMan)
## Spec: docs/migration/specs/map_items_lifecycle.md (TV-MI1..TV-MI7)

const CGOItemClass = preload("res://scripts/objects/cgo_item.gd")
const CGameItemManClass = preload("res://scripts/objects/c_game_item_man.gd")
const CItemAttrClass = preload("res://scripts/objects/citem_attr.gd")
const CGOBomberClass = preload("res://scripts/objects/cgo_bomber.gd")
const CGOTileGroundClass = preload("res://scripts/objects/cgo_tile_ground.gd")

func _init() -> void:
	print("[TEST] Running Map Items Lifecycle (Task 26: CGOItem & CGameItemMan) tests...")
	CItemAttrClass.load_data()

	_test_tv_mi1_popout_and_flight_guard()
	_test_tv_mi2_lifetime_alpha_and_expiry()
	_test_tv_mi3_runtime_slots_and_death_drop()
	_test_tv_mi4_hit_drop_priority()
	_test_tv_mi5_four_representative_items()
	_test_tv_mi6_can_replace_guard()
	_test_tv_mi7_assets_fx_and_is_animated()
	_test_tv_mi8_passive_ability_parity()
	_test_tv_mi10_random_item_array_and_overrides()
	_test_tv_mi11_find_by_name_normalization()
	_test_tv_mi12_match_start_preallocation()

	print("[TEST] ALL Task 26 (Map Items Lifecycle) TESTS PASSED!")
	quit(0)

func _test_tv_mi1_popout_and_flight_guard() -> void:
	# TV-MI1: Box break pop-out (5 ticks, delay=3 -> SFX 69) & bomber drop flight (15 ticks, -40px midpoint)
	var box_item := CGOItemClass.new()
	box_item.setup(3, 4, "Item/ItemBomb", 0, 0, 3, Vector2(-1.0, -1.0), -1, false, false)
	assert(box_item.arc_duration_ticks == 5, "TV-MI1: box break arc_duration == 5 (0x5B5C2A)")
	assert(not box_item.is_pickupable(), "TV-MI1: not pickupable during spawn delay")

	box_item.step_tick() # delay 3 -> 2
	assert(box_item.last_sfx_id == -1 and not box_item.is_pickupable(), "TV-MI1: tick 1 still delayed")
	box_item.step_tick() # delay 2 -> 1
	assert(box_item.last_sfx_id == -1 and not box_item.is_pickupable(), "TV-MI1: tick 2 still delayed")
	box_item.step_tick() # delay 1 -> 0 -> SFX 69 + arc tick 1
	assert(box_item.last_sfx_id == CGOItemClass.SFX_REVEAL_ID, "TV-MI1: emits SFX 69 when delay hits 0 (0x5B62E6)")
	assert(not box_item.is_pickupable(), "TV-MI1: not pickupable at arc tick 1/5")

	for _k in range(3):
		box_item.step_tick() # arc ticks 2, 3, 4
		assert(not box_item.is_pickupable(), "TV-MI1: not pickupable while popping out")
	box_item.step_tick() # arc tick 5 -> state = 0
	assert(box_item.item_state == 0 and box_item.is_pickupable(), "TV-MI1: pickupable after 5-tick pop-out (0x5B589E)")
	box_item.free()

	# Bomber drop flight (delay=10, start=(120,200) -> arc_duration=15, midpoint hop -40px)
	var drop_item := CGOItemClass.new()
	drop_item.setup(5, 5, "Item/ItemBomb", 1, 0, 10, Vector2(120.0, 200.0), -1, false, false)
	assert(drop_item.arc_duration_ticks == 15, "TV-MI1: bomber drop arc_duration == 15 (0x5B5C2A)")
	var arc_mid: Dictionary = CGOItemClass.compute_arc_render(7, 15, Vector2(120.0, 200.0), Vector2(200.0, 239.0))
	assert(int(arc_mid.hop_dy) == -40, "TV-MI1: parabolic midpoint hop_dy == -40px (0x5B5940), got %d" % int(arc_mid.hop_dy))
	drop_item.free()
	print("  [PASS] TV-MI1: Pop-out & flight pickup guard + SFX 69 + parabolic hop (-40px)")

func _test_tv_mi2_lifetime_alpha_and_expiry() -> void:
	# TV-MI2: Finite lifetime alpha thresholds (0x5B61F3 / 0x5B61D3)
	assert(CGOItemClass.compute_lifetime_alpha(167) == 255, "TV-MI2: >166 -> 255")
	assert(CGOItemClass.compute_lifetime_alpha(166) == 170, "TV-MI2: 166 -> 170")
	assert(CGOItemClass.compute_lifetime_alpha(67) == 170, "TV-MI2: 67 -> 170")
	assert(CGOItemClass.compute_lifetime_alpha(66) == 50, "TV-MI2: 66 (66&3==2) -> 50")
	assert(CGOItemClass.compute_lifetime_alpha(65) == 170, "TV-MI2: 65 (65&3==1) -> 170")
	assert(CGOItemClass.compute_lifetime_alpha(64) == 170, "TV-MI2: 64 (64&3==0) -> 170")
	assert(CGOItemClass.compute_lifetime_alpha(63) == 50, "TV-MI2: 63 (63&3==3) -> 50")

	var item := CGOItemClass.new()
	item.setup(1, 1, "Item/ItemBomb", 2, 0, 0, Vector2(-1.0, -1.0), 3, false, true)
	item.step_tick() # rem=2
	assert(item.is_active and not item.is_expired(), "TV-MI2: active at rem=2")
	item.step_tick() # rem=1
	assert(item.is_active and not item.is_expired(), "TV-MI2: active at rem=1")
	item.step_tick() # rem=0 -> expired
	assert(item.is_expired() and not item.is_active, "TV-MI2: expired & disabled at rem=0")
	item.free()
	print("  [PASS] TV-MI2: Lifetime alpha curve (255 -> 170 -> 170/50) & expiry")

func _test_tv_mi3_runtime_slots_and_death_drop() -> void:
	# TV-MI3: 1000-slot ownership & death drop filtering undroppable (fields[7] != 0)
	var man := CGameItemManClass.new()
	assert(man.runtime_slots.size() == 1000, "TV-MI3: 1000 runtime slots (0x89DB3A)")
	var bomb_id: int = CItemAttrClass.get_item_attr_id("Item/ItemBomb")
	var roller_id: int = CItemAttrClass.get_item_attr_id("Item/ItemRoller")
	var red_devil_id: int = CItemAttrClass.get_item_attr_id("RedDevil")
	assert(bomb_id >= 0 and roller_id >= 0 and red_devil_id >= 0, "TV-MI3: valid CItemAttr IDs")
	assert(not CItemAttrClass.is_item_undroppable(bomb_id), "TV-MI3: Item/ItemBomb is droppable (fields[7]==0)")
	assert(CItemAttrClass.is_item_undroppable(red_devil_id), "TV-MI3: RedDevil is undroppable (fields[7]==1)")

	man.register_map_item(5, bomb_id, 2, 2)
	man.register_map_item(6, roller_id, 3, 2)
	man.register_map_item(7, red_devil_id, 4, 2)
	assert(man.claim_item(5, 1), "TV-MI3: claim uid 5 for player 1")
	assert(man.claim_item(6, 1), "TV-MI3: claim uid 6 for player 1")
	assert(man.claim_item(7, 1), "TV-MI3: claim uid 7 for player 1")
	assert(not man.claim_item(5, 2), "TV-MI3: cannot double-claim uid 5")

	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var dropped: Array[int] = man.collect_death_drop_uids(1, 100, rng)
	assert(dropped.size() == 2, "TV-MI3: 2 droppable items returned (RedDevil excluded), got %d" % dropped.size())
	assert(dropped.has(5) and dropped.has(6) and not dropped.has(7), "TV-MI3: dropped contains 5 & 6, excludes 7")
	assert(int(man.runtime_slots[5].owner_id) == CGameItemManClass.OWNER_NONE, "TV-MI3: uid 5 owner reset to -1")
	assert(int(man.runtime_slots[7].owner_id) == 1, "TV-MI3: undroppable uid 7 keeps owner")
	man.clear()
	print("  [PASS] TV-MI3: 1000-slot CItemMan ownership, death-drop shuffle & undroppable filter")

func _test_tv_mi4_hit_drop_priority() -> void:
	# TV-MI4: Hit-drop priority (0x89C8C2: attr_id 3/4 prioritized over <= 2, SFX 60)
	var man := CGameItemManClass.new()
	man.register_map_item(10, 0, 1, 1)
	man.register_map_item(11, 3, 2, 1)
	man.claim_item(10, 2)
	man.claim_item(11, 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var first_uid: int = man.pop_hit_drop_uid(2, true, rng)
	assert(first_uid == 11, "TV-MI4: prioritizes attr_id 3 over 0 (got %d)" % first_uid)
	assert(man.last_sfx_id == CGameItemManClass.SFX_HIT_DROP_ID, "TV-MI4: emits SFX 60")
	var second_uid: int = man.pop_hit_drop_uid(2, true, rng)
	assert(second_uid == 10, "TV-MI4: falls back to attr_id <= 2 (got %d)" % second_uid)
	assert(man.pop_hit_drop_uid(2, true, rng) == -1, "TV-MI4: returns -1 when empty")
	man.clear()
	print("  [PASS] TV-MI4: Hit-drop priority (attr_id 3/4 before <=2) & SFX 60")

func _test_tv_mi5_four_representative_items() -> void:
	# TV-MI5: Item/ItemBomb, RedDevil, RemoteBomb, Item/ItemTrap end-to-end via CGameItemMan
	var man := CGameItemManClass.new()
	var bomber := CGOBomberClass.new()
	bomber.setup(1, "Tester", "C00", 2, 2, Color.RED, false)
	var start_bombs: int = bomber.bombs_cur
	var start_speed: int = bomber.speed

	# 1. Item/ItemBomb (bóng nước): type 1, p0=1 -> bombs_cur + 1
	var it_bomb := man.spawn_grid_item(Vector2i(2, 2), "Item/ItemBomb", 0, Vector2(-1, -1), -1, true)
	assert(it_bomb != null and it_bomb.is_pickupable(), "TV-MI5: Item/ItemBomb spawned")
	assert(man.on_eat_item(it_bomb.item_uid, it_bomb.attr_id, bomber, "Item/ItemBomb"), "TV-MI5: eat Item/ItemBomb")
	assert(bomber.bombs_cur == mini(start_bombs + 1, bomber.bombs_max), "TV-MI5: bombs_cur incremented")

	# 2. RedDevil (mặt quỷ đỏ): Assets/fx values=[80,0,1,4,15,0,0,1] -> can_kick + Skate/MaxSpeed (15)
	var it_rd := man.spawn_grid_item(Vector2i(3, 2), "RedDevil", 0, Vector2(-1, -1), -1, true)
	assert(man.on_eat_item(it_rd.item_uid, it_rd.attr_id, bomber, "RedDevil"), "TV-MI5: eat RedDevil")
	assert(bomber.can_kick and bomber.speed == bomber.speed_max, "TV-MI5: RedDevil applied kick + max speed (ability 15)")

	# 3. RemoteBomb (boom hẹn giờ/điều khiển): type 28, charges=3 -> CGOItemBox
	var it_rb := man.spawn_grid_item(Vector2i(4, 2), "RemoteBomb", 0, Vector2(-1, -1), -1, true)
	assert(man.on_eat_item(it_rb.item_uid, it_rb.attr_id, bomber, "RemoteBomb"), "TV-MI5: eat RemoteBomb")
	assert(bomber.item_box.get_count_by_type(28) == 3, "TV-MI5: RemoteBomb routed to CGOItemBox with 3 charges")

	# 4. Item/ItemTrap (bẫy chuột): type 11, p0=2 (TRAP_MINE), charges=2 -> CGOItemBox -> CGOTileGround
	var it_trap := man.spawn_grid_item(Vector2i(5, 2), "Item/ItemTrap", 0, Vector2(-1, -1), -1, true)
	assert(man.on_eat_item(it_trap.item_uid, it_trap.attr_id, bomber, "Item/ItemTrap"), "TV-MI5: eat Item/ItemTrap")
	assert(bomber.item_box.get_count_by_type(11, CGOTileGroundClass.TRAP_MINE) == 2, "TV-MI5: Item/ItemTrap routed to CGOItemBox with 2 charges")
	bomber.start_ticks = 0
	bomber.cell = Vector2i(6, 2)
	assert(man.try_place_bomber_trap(bomber, CGOTileGroundClass.TRAP_MINE, 15, 13, 0), "TV-MI5: places TRAP_MINE on CGOTileGround")
	assert(man.ground_traps.has(Vector2i(6, 2)), "TV-MI5: TRAP_MINE registered at (6,2)")
	assert(bomber.item_box.get_count_by_type(11, CGOTileGroundClass.TRAP_MINE) == 1, "TV-MI5: 1 charge consumed")

	bomber.free()
	man.clear()
	print("  [PASS] TV-MI5: Item/ItemBomb, RedDevil, RemoteBomb, Item/ItemTrap end-to-end")

func _test_tv_mi6_can_replace_guard() -> void:
	# TV-MI6: Active attr_id == 209 cannot be overwritten (0x5B617B)
	var man := CGameItemManClass.new()
	var protected_item := CGOItemClass.new()
	protected_item.setup(7, 7, "Protected209", 99, CGOItemClass.PROTECTED_ATTR_ID, 0, Vector2(-1, -1), -1, false, true)
	man.grid_items[Vector2i(7, 7)] = protected_item
	assert(not protected_item.can_replace(1), "TV-MI6: active attr_id == 209 rejects replacement")
	var blocked: Variant = man.spawn_grid_item(Vector2i(7, 7), "Item/ItemBomb", 0, Vector2(-1, -1), -1, true)
	assert(blocked == null, "TV-MI6: spawn_grid_item blocked by attr_id == 209")
	assert(man.get_grid_item(Vector2i(7, 7)) == protected_item, "TV-MI6: original item preserved")
	man.clear()
	print("  [PASS] TV-MI6: CanReplace guard protects active attr_id == 209")

func _test_tv_mi7_assets_fx_and_is_animated() -> void:
	# TV-MI7: Assets/fx ItemAttr & ObjectTable paths + CItemAttr::IsAnimated (0x89F9E0) + get_item_group
	assert(CItemAttrClass.get_loaded_path() == CItemAttrClass.DEFAULT_ITEM_ATTR_PATH, "TV-MI7: CItemAttr must load Assets/fx/Attr/ItemAttr/item_attr.json")
	assert(CItemAttrClass.get_item_count() == 269, "TV-MI7: 269 items in Assets/fx item_attr.json")
	assert(CItemAttrClass.get_ship_count() == 16, "TV-MI7: 16 ships in Assets/fx item_attr.json")
	var undrop_cnt: int = 0
	for i in range(CItemAttrClass.get_item_count()):
		if CItemAttrClass.is_item_undroppable(i):
			undrop_cnt += 1
	assert(undrop_cnt == 120, "TV-MI7: 120 undroppable items in Assets/fx item_attr.json, got %d" % undrop_cnt)
	assert(CItemAttrClass.get_item_by_id(209).get("code", "") == "ItemClover", "TV-MI7: attr_id 209 is ItemClover")

	var ot_path := "res://Assets/fx/ObjectTable/ObjectTable/objecttable.json"
	assert(FileAccess.file_exists(ot_path), "TV-MI7: Assets/fx objecttable.json must exist")
	var ot_data: Variant = JSON.parse_string(FileAccess.get_file_as_string(ot_path))
	assert(ot_data is Array and (ot_data as Array).size() == 4522, "TV-MI7: Assets/fx objecttable.json has 4522 entries")

	assert(not CItemAttrClass.is_animated_sprite_name("Item/Bomb"), "TV-MI7: Item/Bomb uses direct SpriteDB (0x5B63DE)")
	assert(not CItemAttrClass.is_animated_sprite_name("SItem/"), "TV-MI7: len <= 6 returns false (0x89F9E0)")
	assert(CItemAttrClass.is_animated_sprite_name("SItem/Test"), "TV-MI7: SItem/Test uses ObjectTable (0x5B6436)")
	assert(not CItemAttrClass.is_item_animated("Item/ItemBomb"), "TV-MI7: Item/ItemBomb is not SItem/")

	assert(CItemAttrClass.get_item_group("Item/ItemBomb") == "passive", "TV-MI7: passive group")
	assert(CItemAttrClass.get_item_group("Item/ItemAirship") == "mount", "TV-MI7: mount group")
	assert(CItemAttrClass.get_item_group("RemoteBomb") == "active", "TV-MI7: active group")
	assert(CItemAttrClass.get_item_group("Item/ItemMonsterStop") == "map_effect", "TV-MI7: map_effect group")
	assert(CItemAttrClass.get_item_group("LucciBronze") == "reward_event", "TV-MI7: reward_event group")
	print("  [PASS] TV-MI7: Assets/fx ItemAttr/ObjectTable + IsAnimated (0x89F9E0) + get_item_group")

func _test_tv_mi8_passive_ability_parity() -> void:
	# TV-MI8: Exact passive ability dispatch (0x89C202 + IAbilityObject 0xC347AC)
	var man := CGameItemManClass.new()
	var bomber := CGOBomberClass.new()
	bomber.setup(3, "ParityTester", "C00", 2, 2, Color.BLUE, false)

	# Item/ItemShoe (id=3, ab=4) -> can_kick
	var it_shoe := man.spawn_grid_item(Vector2i(1, 1), "Item/ItemShoe", 0, Vector2(-1, -1), -1, true)
	assert(man.on_eat_item(it_shoe.item_uid, it_shoe.attr_id, bomber, "Item/ItemShoe"), "TV-MI8: eat ItemShoe")
	assert(bomber.can_kick, "TV-MI8: ItemShoe sets can_kick")

	# Item/ItemPunch (id=4, ab=5) -> can_punch (NOT reverse_dir_ticks!)
	var it_punch := man.spawn_grid_item(Vector2i(2, 1), "Item/ItemPunch", 0, Vector2(-1, -1), -1, true)
	assert(man.on_eat_item(it_punch.item_uid, it_punch.attr_id, bomber, "Item/ItemPunch"), "TV-MI8: eat ItemPunch")
	assert(bomber.can_punch and bomber.reverse_dir_ticks == 0, "TV-MI8: ItemPunch sets can_punch, not reverse_dir")

	# Item/ItemHollow (id=6, ab=7) -> hollow_ticks=244 & clears goggle_ticks
	bomber.goggle_ticks = 100
	var it_hollow := man.spawn_grid_item(Vector2i(3, 1), "Item/ItemHollow", 0, Vector2(-1, -1), -1, true)
	assert(man.on_eat_item(it_hollow.item_uid, it_hollow.attr_id, bomber, "Item/ItemHollow"), "TV-MI8: eat ItemHollow")
	assert(bomber.hollow_ticks == 244 and bomber.goggle_ticks == 0, "TV-MI8: ItemHollow sets 244t & clears goggle")

	# Goggle (id=128, ab=17) -> goggle_ticks=244 & clears hollow_ticks
	var it_goggle := man.spawn_grid_item(Vector2i(4, 1), "Goggle", 0, Vector2(-1, -1), -1, true)
	assert(man.on_eat_item(it_goggle.item_uid, it_goggle.attr_id, bomber, "Goggle"), "TV-MI8: eat Goggle")
	assert(bomber.goggle_ticks == 244 and bomber.hollow_ticks == 0, "TV-MI8: Goggle sets 244t & clears hollow")

	# Item/ItemSkeleton0 (id=7, ab=8) -> auto_bomb_ticks=400 (12s) + SFX 40
	var it_sk0 := man.spawn_grid_item(Vector2i(5, 1), "Item/ItemSkeleton0", 0, Vector2(-1, -1), -1, true)
	assert(man.on_eat_item(it_sk0.item_uid, it_sk0.attr_id, bomber, "Item/ItemSkeleton0"), "TV-MI8: eat Skeleton0")
	assert(bomber.auto_bomb_ticks == 400 and man.last_sfx_id == CGameItemManClass.SFX_SKELETON_START_ID, "TV-MI8: Skeleton0 400t + SFX 40")

	# Item/ItemSkeleton1 (id=8, ab=9) -> reverse_dir_ticks=400 (12s) + SFX 40
	var it_sk1 := man.spawn_grid_item(Vector2i(6, 1), "Item/ItemSkeleton1", 0, Vector2(-1, -1), -1, true)
	assert(man.on_eat_item(it_sk1.item_uid, it_sk1.attr_id, bomber, "Item/ItemSkeleton1"), "TV-MI8: eat Skeleton1")
	assert(bomber.reverse_dir_ticks == 400 and man.last_sfx_id == CGameItemManClass.SFX_SKELETON_START_ID, "TV-MI8: Skeleton1 400t + SFX 40")

	# Item/ItemMoonWalk (id=9, ab=10) -> moonwalk_ticks=144
	var it_mw := man.spawn_grid_item(Vector2i(7, 1), "Item/ItemMoonWalk", 0, Vector2(-1, -1), -1, true)
	assert(man.on_eat_item(it_mw.item_uid, it_mw.attr_id, bomber, "Item/ItemMoonWalk"), "TV-MI8: eat MoonWalk")
	assert(bomber.moonwalk_ticks == 144, "TV-MI8: MoonWalk 144t")

	# Item/ItemSuperMan (id=10, ab=11) -> superman_ticks=144 + SFX 150
	var it_sm := man.spawn_grid_item(Vector2i(8, 1), "Item/ItemSuperMan", 0, Vector2(-1, -1), -1, true)
	assert(man.on_eat_item(it_sm.item_uid, it_sm.attr_id, bomber, "Item/ItemSuperMan"), "TV-MI8: eat SuperMan")
	assert(bomber.superman_ticks == 144 and man.last_sfx_id == CGameItemManClass.SFX_SUPERMAN_START_ID, "TV-MI8: SuperMan 144t + SFX 150")

	# Item/ItemLifeItem (id=13, ab=14) -> life_count + 1 (NOT speed + 1)
	var spd_before: int = bomber.speed
	var it_life := man.spawn_grid_item(Vector2i(9, 1), "Item/ItemLifeItem", 0, Vector2(-1, -1), -1, true)
	assert(man.on_eat_item(it_life.item_uid, it_life.attr_id, bomber, "Item/ItemLifeItem"), "TV-MI8: eat LifeItem")
	assert(bomber.life_count == 1 and bomber.speed == spd_before, "TV-MI8: LifeItem increments life_count, not speed")

	# Item/ItemSnow (id=14, ab=18) -> snow_bomb_count + 1
	var it_snow := man.spawn_grid_item(Vector2i(10, 1), "Item/ItemSnow", 0, Vector2(-1, -1), -1, true)
	assert(man.on_eat_item(it_snow.item_uid, it_snow.attr_id, bomber, "Item/ItemSnow"), "TV-MI8: eat ItemSnow")
	assert(bomber.snow_bomb_count == 1, "TV-MI8: ItemSnow increments snow_bomb_count")

	# Item/ItemGreenDevil (id=11, ab=12) -> pops 1 owned item prioritizing attr_id 3/4 (Shoe/Punch) + SFX 60
	var it_gd := man.spawn_grid_item(Vector2i(11, 1), "Item/ItemGreenDevil", 0, Vector2(-1, -1), -1, true)
	assert(man.on_eat_item(it_gd.item_uid, it_gd.attr_id, bomber, "Item/ItemGreenDevil"), "TV-MI8: eat GreenDevil")
	assert(man.last_green_devil_drop_uid in [it_shoe.item_uid, it_punch.item_uid], "TV-MI8: GreenDevil pops high-priority attr_id 3/4 item")
	assert(man.last_sfx_id == CGameItemManClass.SFX_HIT_DROP_ID, "TV-MI8: GreenDevil emits SFX 60")
	var dropped_attr: int = int(man.runtime_slots[man.last_green_devil_drop_uid].attr_id)
	CGameItemManClass.revert_dropped_stat(dropped_attr, bomber)
	if dropped_attr == 3:
		assert(not bomber.can_kick, "TV-MI8: revert_dropped_stat(3) clears can_kick (0x701B11)")
	elif dropped_attr == 4:
		assert(not bomber.can_punch, "TV-MI8: revert_dropped_stat(4) clears can_punch (0x701B11)")

	bomber.free()
	man.clear()
	print("  [PASS] TV-MI8: Exact passive ability parity (0x89C202: Shoe/Punch/Hollow/Goggle/Skeleton/MoonWalk/SuperMan/Life/Snow/GreenDevil)")

func _count_attr_slots(arr: PackedInt32Array, attr_id: int) -> int:
	var c: int = 0
	for v in arr:
		if v == attr_id:
			c += 1
	return c

func _test_tv_mi10_random_item_array_and_overrides() -> void:
	# TV-MI10: 0x8000 RandomItemArray override merge, item_drop_rate scaling, mode bans & Zombie scaling
	var man := CGameItemManClass.new()
	var bomb_id: int = CItemAttrClass.get_item_attr_id("Item/ItemBomb")
	var fire_id: int = CItemAttrClass.get_item_attr_id("Item/ItemFire")
	var roller_id: int = CItemAttrClass.get_item_attr_id("Item/ItemRoller")
	var airship_id: int = CItemAttrClass.get_item_attr_id("Item/ItemAirship")
	var coin_bronze_id: int = CItemAttrClass.get_item_attr_id("LucciBronze")

	# 1. Default map (item_drop_rate=100, no overrides) -> 12925 / 32768 (39.44%)
	var def_total: int = man.build_map_item_table({"item_drop_rate": 100, "items": []})
	assert(def_total == 12925, "TV-MI10: default ItemAttr sum == 12925, got %d" % def_total)
	assert(_count_attr_slots(man.random_item_array, bomb_id) == 3650, "TV-MI10: default Bomb == 3650")
	assert(_count_attr_slots(man.random_item_array, fire_id) == 2800, "TV-MI10: default Fire == 2800")
	assert(_count_attr_slots(man.random_item_array, roller_id) == 2000, "TV-MI10: default Roller == 2000")
	assert(man.get_random_item_at(12925) == -1 and man.get_random_item_at(32767) == -1, "TV-MI10: slots >= total return -1")

	# 2. Village10/map.json -> 12/12 overrides merged onto defaults (Airship=0 disabled, Fire=2800 kept, total=15760)
	var v10: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://Assets/fx/Map/Village10/map.json"))
	assert(v10 is Dictionary, "TV-MI10: Village10/map.json loaded")
	var v10_total: int = man.build_map_item_table(v10)
	assert(v10_total == 15760, "TV-MI10: Village10 total == 15760, got %d" % v10_total)
	assert(_count_attr_slots(man.random_item_array, bomb_id) == 5500, "TV-MI10: Village10 Bomb == 5500")
	assert(_count_attr_slots(man.random_item_array, fire_id) == 2800, "TV-MI10: Village10 Fire kept at 2800")
	assert(_count_attr_slots(man.random_item_array, airship_id) == 0, "TV-MI10: Village10 Airship disabled (0)")

	# 3. Patrit01/map.json -> 10/10 overrides merged onto defaults (LucciBronze 800->50, Bomb/Fire/Roller preserved!)
	var p01: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://Assets/fx/Map/Patrit01/map.json"))
	assert(p01 is Dictionary, "TV-MI10: Patrit01/map.json loaded")
	var p01_total: int = man.build_map_item_table(p01)
	assert(p01_total == 12430, "TV-MI10: Patrit01 total == 12430, got %d" % p01_total)
	assert(_count_attr_slots(man.random_item_array, bomb_id) == 3650, "TV-MI10: Patrit01 keeps Bomb 3650")
	assert(_count_attr_slots(man.random_item_array, coin_bronze_id) == 50, "TV-MI10: Patrit01 overrides LucciBronze 800->50")

	# 4. Antarctic01/map.json -> weight=0 overrides disable those items only, leaving 8545/32768 (26.08%)
	var a01: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://Assets/fx/Map/Antarctic01/map.json"))
	assert(a01 is Dictionary, "TV-MI10: Antarctic01/map.json loaded")
	var a01_total: int = man.build_map_item_table(a01)
	assert(a01_total == 8545, "TV-MI10: Antarctic01 total == 8545 (not 0!), got %d" % a01_total)

	# 5. item_drop_rate == 0 with no positive overrides -> total == 0, roll always returns -1
	assert(man.build_map_item_table({"item_drop_rate": 0, "items": []}) == 0, "TV-MI10: rate=0 yields 0 slots")
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	for _i in range(20):
		assert(man.roll_random_item(rng) == -1, "TV-MI10: rate=0 always rolls -1")

	# 6. Mode 1 ban (0x8C11D1) & Zombie Roller scaling (0x8C23C1)
	var m1_total: int = man.build_map_item_table({"item_drop_rate": 100, "items": []}, 1)
	assert(_count_attr_slots(man.random_item_array, 7) == 0 and _count_attr_slots(man.random_item_array, 34) == 0, "TV-MI10: mode 1 bans Skeleton0 & Airship")
	assert(m1_total == 12925 - (200 + 200 + 150 + 340 + 70), "TV-MI10: mode 1 total excludes banned items")
	man.build_map_item_table({"item_drop_rate": 100, "items": [{"name": "Item/ItemRoller", "weight": 1000}]}, 0, "Zombie01", 4)
	assert(_count_attr_slots(man.random_item_array, roller_id) == 500, "TV-MI10: Zombie 4p scales Roller override 50% (0x8C23C1)")
	man.clear()
	print("  [PASS] TV-MI10: 0x8000 RandomItemArray override merge (Village10/Patrit01/Antarctic01/rate=0/mode1/Zombie)")

func _test_tv_mi11_find_by_name_normalization() -> void:
	# TV-MI11: CItemAttr::FindByName (0x89EE86) prefix stripping & case-insensitive lookup
	var id_bomb: int = CItemAttrClass.get_item_attr_id("Item/ItemBomb")
	assert(id_bomb == 0, "TV-MI11: Item/ItemBomb -> 0")
	assert(CItemAttrClass.get_item_attr_id("Item/Bomb") == id_bomb, "TV-MI11: Item/Bomb -> 0")
	assert(CItemAttrClass.get_item_attr_id("bomb") == id_bomb, "TV-MI11: case-insensitive bomb -> 0")
	assert(CItemAttrClass.get_item_attr_id("ITEM/ITEMBOMB") == id_bomb, "TV-MI11: uppercase ITEM/ITEMBOMB -> 0")
	assert(CItemAttrClass.get_item_attr_id("Item/ItemNiddle") >= 0, "TV-MI11: Item/ItemNiddle resolves")
	assert(CItemAttrClass.get_item_attr_id("LucciBronze") == 50, "TV-MI11: LucciBronze -> 50")
	print("  [PASS] TV-MI11: CItemAttr::FindByName prefix stripping & case-insensitive lookup (0x89EE86)")

func _test_tv_mi12_match_start_preallocation() -> void:
	# TV-MI12: Pre-allocation at match start (0x729F44), cell_items chance on both boxed & open cells, MoveAbleBox move
	var man := CGameItemManClass.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	var map_data: Dictionary = {
		"item_drop_rate": 100,
		"items": [],
		"cell_items": [
			{"name": "Item/ItemBomb", "x": 1, "y": 1, "chance": 100},   # boxed cell -> guaranteed Bomb
			{"name": "Item/ItemFire", "x": 0, "y": 0, "chance": 0},     # open cell chance=0 -> must NOT spawn!
			{"name": "Item/ItemRoller", "x": 12, "y": 12, "chance": 100}, # open cell chance=100 -> spawns!
		],
	}
	var boxes: Array[Vector2i] = []
	for x in range(1, 11):
		for y in range(1, 6):
			boxes.append(Vector2i(x, y))
	var res: Dictionary = man.allocate_initial_map_items(map_data, boxes, 0, "Village10", 2, rng)
	var box_items: Dictionary = res.box_items
	var open_items: Array = res.open_items
	assert(box_items.has(Vector2i(1, 1)) and int(box_items[Vector2i(1, 1)].attr_id) == 0, "TV-MI12: cell_item priority on box (1,1)")
	assert(open_items.size() == 1 and open_items[0].cell == Vector2i(12, 12), "TV-MI12: open cell_items honors chance (0 skipped, 100 spawned)")
	assert(box_items.size() > 1, "TV-MI12: random breakable boxes pre-allocated at match start (enables ItemScanner)")
	var uid11: int = int(box_items[Vector2i(1, 1)].uid)
	man.move_slot_pos(uid11, 1, 2)
	assert(int(man.runtime_slots[uid11].col) == 1 and int(man.runtime_slots[uid11].row) == 2, "TV-MI12: move_slot_pos updates MoveAbleBox item cell (0x89B56A)")
	man.clear()
	print("  [PASS] TV-MI12: Match-start pre-allocation (0x729F44), cell_items chance & MoveAbleBox slot move")
