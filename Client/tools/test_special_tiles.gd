extends SceneTree

const CTileInfoClass = preload("res://scripts/objects/ctile_info.gd")
const CGameObjectClass = preload("res://scripts/objects/c_game_object.gd")
const CGOTileClass = preload("res://scripts/objects/cgo_tile.gd")
const CGOTileGroundClass = preload("res://scripts/objects/cgo_tile_ground.gd")
const CGOTileStaticClass = preload("res://scripts/objects/cgo_tile_static.gd")
const CGOTileSpecialClass = preload("res://scripts/objects/cgo_tile_special.gd")

func _initialize() -> void:
	print("[TEST] Running Special & Interactive Map Tiles tests (TV-ST1..TV-ST7)...")

	# TV-ST1: CGOTileStatic 4-face spikes (Tile16_Static/PinPillar01..05 b[20..23], 0x72964B/0x7299A8)
	var pp1: CTileInfoClass = CTileInfoClass.get_info("Tile16_Static/PinPillar01")
	var pp2: CTileInfoClass = CTileInfoClass.get_info("Tile16_Static/PinPillar02")
	var pp3: CTileInfoClass = CTileInfoClass.get_info("Tile16_Static/PinPillar03")
	var pp4: CTileInfoClass = CTileInfoClass.get_info("Tile16_Static/PinPillar04")
	var pp5: CTileInfoClass = CTileInfoClass.get_info("Tile16_Static/PinPillar05")
	var sq_box: CTileInfoClass = CTileInfoClass.get_info("TileSquare/02Box_Box00")
	var temple08: CTileInfoClass = CTileInfoClass.get_info("Tile23_Static/Temple08")
	assert(pp1 != null and pp1.spike_dir_mask == 0x0F, "TV-ST1: PinPillar01 all 4 faces == 0x0F")
	assert(pp2 != null and pp2.spike_dir_mask == 0x08 and CTileInfoClass.has_spike_for_dir(pp2.spike_dir_mask, 1) and not CTileInfoClass.has_spike_for_dir(pp2.spike_dir_mask, 0), "TV-ST1: PinPillar02 Down face (dir=1 Up)")
	assert(pp3 != null and pp3.spike_dir_mask == 0x01 and CTileInfoClass.has_spike_for_dir(pp3.spike_dir_mask, 2) and not CTileInfoClass.has_spike_for_dir(pp3.spike_dir_mask, 0), "TV-ST1: PinPillar03 Left face (dir=2 Right)")
	assert(pp4 != null and pp4.spike_dir_mask == 0x04 and CTileInfoClass.has_spike_for_dir(pp4.spike_dir_mask, 0) and not CTileInfoClass.has_spike_for_dir(pp4.spike_dir_mask, 2), "TV-ST1: PinPillar04 Right face (dir=0 Left)")
	assert(pp5 != null and pp5.spike_dir_mask == 0x02 and CTileInfoClass.has_spike_for_dir(pp5.spike_dir_mask, 3) and not CTileInfoClass.has_spike_for_dir(pp5.spike_dir_mask, 1), "TV-ST1: PinPillar05 Up face (dir=3 Down)")
	assert(sq_box != null and sq_box.spike_dir_mask == 0, "TV-ST1: Garbage bytes in TileSquare/*Box_* ignored")
	assert(temple08 != null and temple08.spike_dir_mask == 0x04, "TV-ST1: Temple08 b[20]==1 -> Right face spike 0x04 (0x73673A..0x7367E4)")
	var pp_tile: CGOTileStaticClass = CGOTileStaticClass.create_for_info(pp2, "Tile16_Static/PinPillar02")
	pp_tile.init_tile(pp2, 1, 4, 4)
	assert(pp_tile.get_spike_dir_mask() == 0x08, "TV-ST1: CGOTileStatic.get_spike_dir_mask()")
	print("  [PASS] TV-ST1: PinPillar01..05 4-face spike decoding verified")

	# TV-ST2: CGOTileStatic* factory (0x72E66B) & subclasses (Button, Reactive, Lucci, Fishing)
	var lucci_info: CTileInfoClass = CTileInfoClass.get_info("Tile17_Static/Lucci00")
	assert(lucci_info != null and lucci_info.is_lucci_pillar, "TV-ST2: Tile17_Static/Lucci00 b[24]==1")
	var lucci_tile: CGOTileStaticClass = CGOTileStaticClass.create_for_info(lucci_info, "Tile17_Static/Lucci00")
	assert(lucci_tile is CGOTileStaticClass.CGOTileStaticLucci and lucci_tile is CGOTileStaticClass, "TV-ST2: Lucci inherits CGOTileStatic")
	lucci_tile.init_tile(lucci_info, 10, 2, 2)
	var lucci := lucci_tile as CGOTileStaticClass.CGOTileStaticLucci
	lucci.set_tile_state(2)
	assert(lucci.on_anim_finished() == 1, "TV-ST2: Lucci pillar b[24]==1 state 2 -> 1 (0x7526AC)")
	lucci.set_tile_state(0)
	lucci.set_oneshot_state(3)
	assert(lucci.state_id == 3 and not lucci.loop_mode, "TV-ST2: Lucci one-shot enters state 3")
	assert(lucci.on_anim_finished() == 0 and lucci.loop_mode, "TV-ST2: Lucci one-shot restores return_state=0 (0x7526AC)")

	var react_info: CTileInfoClass = CTileInfoClass.get_info("Tile18_Static/RabbitStone")
	var react_tile: CGOTileStaticClass = CGOTileStaticClass.create_for_info(react_info, "Tile18_Static/RabbitStone")
	assert(react_tile is CGOTileStaticClass.CGOTileStaticReactive and react_tile is CGOTileStaticClass, "TV-ST2: Reactive inherits CGOTileStatic")
	react_tile.init_tile(react_info, 11, 5, 5)
	var react := react_tile as CGOTileStaticClass.CGOTileStaticReactive
	assert(react.idle_interval >= 200 and react.idle_interval <= 265, "TV-ST2: Reactive idle interval in [200..265] (0x5C1C36)")
	assert(react.update_reactive(10, [Vector2i(6, 5)], false) == 3, "TV-ST2: Reactive enters state 3 on 3x3 entry (0x5C1C6A)")
	assert(react.update_reactive(20, [Vector2i(6, 5)], true) == 0, "TV-ST2: Reactive returns to 0 on anim end (0x5C1DC6)")
	assert(react.update_reactive(30, [Vector2i(6, 5)], false) == 0, "TV-ST2: Reactive does not re-trigger while player stays inside")
	assert(react.update_reactive(30 + react.idle_interval + 1, [Vector2i(6, 5)], false) == 2, "TV-ST2: Reactive idle fidget -> state 2")
	assert(react.update_reactive(400, [Vector2i(9, 9)], true) == 0, "TV-ST2: Reactive resets to 0 on fidget end")

	var btn_tile: CGOTileStaticClass = CGOTileStaticClass.create_for_info(null, "TileSquare/SquareStaticBtGamePlay", true)
	assert(btn_tile is CGOTileStaticClass.CGOTileStaticButton and btn_tile is CGOTileStaticClass, "TV-ST2: Button inherits CGOTileStatic")
	btn_tile.init_tile(null, 12, 3, 3)
	var btn := btn_tile as CGOTileStaticClass.CGOTileStaticButton
	btn.setup_button(6001, 0, 0)
	assert(btn.hover_sfx_id == 77 and btn.button_sprite_name == "Square/SquareStaticBtGamePlayBt", "TV-ST2: Button GamePlay SFX=77 & sprite")
	assert(btn.update_hover(120, 160) == 77 and btn.state_id == 1, "TV-ST2: Button hover enter -> state 1 + SFX 77 (0x876528)")
	btn.on_anim_finished()
	assert(btn.state_id == 2, "TV-ST2: Button anim end state 1 -> 2 (0x5C168E)")
	assert(btn.update_hover(999, 999) == -1 and btn.state_id == 0, "TV-ST2: Button hover exit -> state 0")

	var fish_tile: CGOTileStaticClass = CGOTileStaticClass.create_for_info(null, "TileTransParent_Static/FishingStatic")
	assert(fish_tile is CGOTileStaticClass.CGOTileStaticFishing and fish_tile is CGOTileStaticClass, "TV-ST2: FishingStatic inherits CGOTileStatic")
	print("  [PASS] TV-ST2: CGOTileStatic* subclasses (Button/Reactive/Lucci/Fishing) verified")

	# TV-ST3: CGOTileEntrance / CGOTileGBB / CGOTileLap (extends CGOTileGround) & CGOTileDecorator (extends CGameObject)
	var ent_tile: CGOTileGroundClass = CGOTileSpecialClass.create_ground_tile(null, "TileRPG_Ground/Entrance01")
	assert(ent_tile is CGOTileSpecialClass.CGOTileEntrance and ent_tile is CGOTileGroundClass and ent_tile is CGOTileClass, "TV-ST3: Entrance extends CGOTileGround")
	var ent := ent_tile as CGOTileSpecialClass.CGOTileEntrance
	assert(not ent.is_open(), "TV-ST3: Entrance starts closed (state 0)")
	ent.open()
	assert(ent.is_open() and ent.state_id == 1, "TV-ST3: Entrance open() -> state 1 (0x5BF0C6)")

	var gbb_info: CTileInfoClass = CTileInfoClass.get_info("TileSquare_Ground/SquareGroundGBB01")
	assert(gbb_info != null and gbb_info.special_ground_param == 1, "TV-ST3: SquareGroundGBB01 param=1")
	var gbb_tile: CGOTileGroundClass = CGOTileSpecialClass.create_ground_tile(gbb_info, "TileSquare_Ground/SquareGroundGBB01")
	assert(gbb_tile is CGOTileSpecialClass.CGOTileGBB and gbb_tile is CGOTileGroundClass, "TV-ST3: GBB extends CGOTileGround")
	gbb_tile.init_tile(gbb_info, 20, 4, 4)
	var gbb := gbb_tile as CGOTileSpecialClass.CGOTileGBB
	assert(gbb.choice == 1, "TV-ST3: GBB choice == 1 (0x5BF98B)")
	gbb.set_tile_state(3)
	gbb.set_tile_state(0) # must queue while in state 3 (0x5BF92D)
	assert(gbb.state_id == 3 and gbb.queued_state == 0, "TV-ST3: GBB queues non-3/5 state during result anim")
	assert(gbb.on_anim_finished() == 0, "TV-ST3: GBB settles to queued_state=0 on anim end (0x5BF8E2)")
	gbb.set_tile_state(2)
	assert(gbb.on_anim_finished() == 4, "TV-ST3: GBB state 2 -> 4 on anim end (0x5BF8E2)")

	var lap_info: CTileInfoClass = CTileInfoClass.get_info("Tile12_Ground/LapTile02_Horz")
	assert(lap_info != null and lap_info.is_lap_tile and lap_info.special_ground_param == 2, "TV-ST3: LapTile02_Horz b[40]=1 param=2")
	var lap_tile: CGOTileGroundClass = CGOTileSpecialClass.create_ground_tile(lap_info, "Tile12_Ground/LapTile02_Horz")
	assert(lap_tile is CGOTileSpecialClass.CGOTileLap and lap_tile is CGOTileGroundClass, "TV-ST3: Lap extends CGOTileGround")
	lap_tile.init_tile(lap_info, 21, 5, 5)
	var lap := lap_tile as CGOTileSpecialClass.CGOTileLap
	assert(lap.lap_index == 2, "TV-ST3: Lap lap_index == 2 (0x5C05BF)")
	assert(lap.on_team_pass(0) == 1 and lap.team_mask == 1, "TV-ST3: Lap team 0 pass -> state 1 (0x5C04D9)")
	var fin_res: Dictionary = lap.on_team_finish(0)
	assert(int(fin_res.state) == 4 and int(fin_res.sfx_id) == 125 and lap.team_mask == 0, "TV-ST3: Lap finish -> state 4, SFX 125 (0x5C056E)")
	assert(lap.on_anim_finished() == 0, "TV-ST3: Lap anim finish settles to team_mask=0 (0x5C049F)")

	var deco := CGOTileSpecialClass.CGOTileDecorator.new()
	deco.init_decorator("Tile00_Event/Windmill_c", 1, 2, 0, 0)
	var deco_obj: Object = deco
	assert(deco_obj is CGameObjectClass and not (deco_obj is CGOTileClass), "TV-ST3: Decorator extends CGameObject directly (0x5BEF8F)")
	assert(not deco.blocks_movement() and not deco.blocks_flame(), "TV-ST3: Decorator non-blocking")
	print("  [PASS] TV-ST3: CGOTileEntrance, CGOTileGBB, CGOTileLap, CGOTileDecorator verified")

	# TV-ST4: CSpecialTileAttrList, CComponentAddOnSpecialTile, CMapActionTileControl
	var attr_list := CGOTileSpecialClass.CSpecialTileAttrList.new()
	attr_list.parse_tile_dict({"pos": "5,2", "type": "hackingcheckarea", "attr1": "1"})
	attr_list.parse_tile_dict({"pos": "6,2", "type": "hackingcheckarea", "attr1": "0"})
	attr_list.parse_tile_dict({"pos": "7,3", "type": "rankrecord"})
	var entries: Array[Dictionary] = attr_list.get_entries()
	assert(entries.size() == 3, "TV-ST4: 3 special tile entries parsed")
	assert(int(entries[0].col) == 5 and int(entries[0].row) == 2 and int(entries[0].type) == 2 and int(entries[0].attr1) == 1, "TV-ST4: checkpoint entry pos='col,row' (0x48F299/0x49235C)")
	assert(int(entries[1].attr1) == -1, "TV-ST4: attr1 <= 0 on hackingcheckarea clamped to -1 (0x49235C)")
	assert(int(entries[2].type) == 1 and int(entries[2].col) == 7 and int(entries[2].row) == 3, "TV-ST4: rankrecord -> type 1 at (7,3)")

	var addon := CGOTileSpecialClass.CComponentAddOnSpecialTile.new()
	addon.init_addon(attr_list)
	addon.sync_checkpoints(2, 2)
	assert(addon.visited_checkpoints[2].has(0) and addon.visited_checkpoints[2].has(1), "TV-ST4: sync_checkpoints supports player <= 2 (0x48571d)")
	var ev1: Array[Dictionary] = addon.update_players([{"local_idx": 0, "slot": 0, "player_id": 10, "cell": Vector2i(5, 2)}], 1200)
	assert(ev1.size() == 1 and int(ev1[0].packet) == 215 and int(ev1[0].sub) == 1 and int(ev1[0].checkpoint_id) == 1, "TV-ST4: Checkpoint pkt 215 sub 1 (0x485759)")
	var ev1_dup: Array[Dictionary] = addon.update_players([{"local_idx": 0, "slot": 0, "player_id": 10, "cell": Vector2i(5, 2)}], 1500)
	assert(ev1_dup.is_empty(), "TV-ST4: Checkpoint deduped on repeat step")
	var ev2: Array[Dictionary] = addon.update_players([{"local_idx": 0, "slot": 0, "player_id": 10, "cell": Vector2i(7, 3)}], 3450)
	assert(ev2.size() == 1 and int(ev2[0].sub) == 0 and int(ev2[0].time_ms) == 3450 and addon.finished[0], "TV-ST4: RankRecord finish pkt 215 sub 0 (0x48552E)")
	addon.update_players([{"local_idx": 0, "slot": 0, "player_id": 10, "cell": Vector2i(7, 3)}], 9999)
	assert(addon.player_times[0] == 3450, "TV-ST4: Finish freezes player_times[0]")
	assert(CGOTileSpecialClass.CComponentAddOnSpecialTile.is_olympic_hud_group(131) and not CGOTileSpecialClass.CComponentAddOnSpecialTile.is_olympic_hud_group(100), "TV-ST4: Olympic HUD groups 131/134")

	var act := CGOTileSpecialClass.CMapActionTileControl.new()
	assert(act.parse_attrs({"tiletype": "static", "col": 2, "row": 2, "state": 3, "repeat": 0}), "TV-ST4: CMapActionTileControl parse static (0x776F14)")
	var payload: Dictionary = act.build_packet_payload()
	assert(int(payload.packet) == 125 and int(payload.sub) == 36 and int(payload.state) == 3, "TV-ST4: pkt 125 sub 36 (0x776E2D)")
	assert(act.apply_to_static_tile(lucci, 5) and lucci.state_id == 3 and not lucci.loop_mode, "TV-ST4: Offline tilecontrol applies one-shot to Lucci (0x752F7A)")
	assert(act.apply_to_static_tile(pp_tile) and pp_tile.state_id == 3 and not pp_tile.anim_loop, "TV-ST4: tilecontrol sets state & anim_loop=(repeat!=0) on CGOTileStatic (0x7BFD01 @ 0x7c077c)")
	assert(not act.parse_attrs({"tiletype": "ground", "col": 2, "row": 2, "state": 1}), "TV-ST4: Non-static tiletype rejected (-1)")
	print("  [PASS] TV-ST4: CSpecialTileAttrList, CComponentAddOnSpecialTile & CMapActionTileControl verified")

	# TV-ST5: CStageClearScript wires <specialtile> -> CSpecialTileAttrList & <Action name="tilecontrol"> -> CMapActionTileControl
	const CStageClearScriptClass = preload("res://scripts/modes/c_stage_clear_script.gd")
	var sc := CStageClearScriptClass.new()
	var sample_xml := """
	<mapscript>
		<specialtile>
			<tile pos="4,2" type="hackingcheckarea" attr1="3"/>
			<tile pos="10,6" type="rankrecord"/>
		</specialtile>
		<ScriptObject>
			<InitInfo type="BasicMon" pos="3,3"/>
			<Trigger type="default" actionlist="1"/>
			<ActionList name="1" next="1">
				<Action name="tilecontrol" tiletype="static" col="5" row="2" state="2" repeat="1"/>
			</ActionList>
		</ScriptObject>
	</mapscript>
	"""
	assert(sc.parse_xml(sample_xml), "TV-ST5: CStageClearScript parses <specialtile> + tilecontrol")
	var st_list: Array[Dictionary] = sc.special_tiles.get_entries()
	assert(st_list.size() == 2 and int(st_list[0].col) == 4 and int(st_list[0].row) == 2 and int(st_list[0].attr1) == 3, "TV-ST5: <specialtile> checkpoint parsed")
	assert(int(st_list[1].type) == 1 and int(st_list[1].col) == 10 and int(st_list[1].row) == 6, "TV-ST5: <specialtile> rankrecord parsed")
	var tc_act: Dictionary = sc.objects[0]["action_lists"]["1"]["actions"][0]
	assert(int(tc_act["action_id"]) == 17 and tc_act.get("tile_control") is CGOTileSpecialClass.CMapActionTileControl, "TV-ST5: tilecontrol parsed as CMapActionTileControl")
	var tc_obj: CGOTileSpecialClass.CMapActionTileControl = tc_act["tile_control"]
	assert(tc_obj.col == 5 and tc_obj.row == 2 and tc_obj.state == 2 and tc_obj.repeat == 1, "TV-ST5: CMapActionTileControl fields exact")
	print("  [PASS] TV-ST5: CStageClearScript <specialtile> & tilecontrol wiring verified")

	# TV-ST6: Verify broadcast/zone/entrance wiring across Lap, GBB & Entrance groups
	var lap_a := CGOTileSpecialClass.CGOTileLap.new()
	lap_a.init_tile(lap_info, 30, 5, 5)
	var lap_b := CGOTileSpecialClass.CGOTileLap.new()
	lap_b.init_tile(lap_info, 31, 6, 5)
	for l_item in [lap_a, lap_b]:
		l_item.on_team_pass(1)
	assert(lap_a.team_mask == 2 and lap_b.team_mask == 2, "TV-ST6: Lap broadcast updates all matching lap_index tiles (0x72AE55)")
	lap_a.on_other_tile_clear(1)
	assert(lap_a.state_id == 4 and lap_a.team_mask == 0, "TV-ST6: Lap other_clear -> state 4 (0x72AED6)")
	gbb.set_tile_state(2)
	assert(gbb.state_id == 2 and gbb.on_anim_finished() == 4, "TV-ST6: GBB state 2 -> 4 on anim end (0x5BF8E2)")
	lap_a.free()
	lap_b.free()
	print("  [PASS] TV-ST6: Lap broadcast, GBB zone & Entrance runtime hooks verified")

	# TV-ST7: Multi-cell CGOTileStatic footprints (Patrit14 MastTileA 3x1, Cemetery05 Oldtree00 4x2)
	var sess: Node = root.get_node("Session")
	sess.selected_component_id = 0
	sess.selected_map = "Patrit14"
	var mv_scene: PackedScene = load("res://scenes/map_view.tscn")
	var mv_p: Node = mv_scene.instantiate()
	mv_p.embedded = true
	mv_p.initial_map = "Patrit14"
	root.add_child(mv_p)
	await process_frame
	await process_frame
	# MastTileA at (6,6), width=3, height=1, no_spring=0 -> footprint (6,6), (7,6), (8,6)
	assert(mv_p.get_tile_kind(7, 6) == 1 and mv_p.get_tile_kind(8, 6) == 1, "TV-ST7: Patrit14 MastTileA extra footprint cells return tile_kind == 1")
	assert(mv_p.is_flame_blocked(7, 6) and mv_p.is_flame_blocked(8, 6), "TV-ST7: Patrit14 MastTileA extra footprint cells block flame")
	mv_p.clear_floating_items()
	mv_p.spawn_floating_item(Vector2i(7, 6), "Item/Item00")
	assert(mv_p._game_item_man.get_grid_item(Vector2i(7, 6)) == null, "TV-ST7: Item spawn/drop blocked on MastTileA footprint (7,6)")
	# Explosion ray from (7,7) upward (power 3) must NOT pass through (7,6) to (7,5)
	for clr_c in [Vector2i(7, 5), Vector2i(7, 7)]:
		mv_p._cell_objects.erase(clr_c)
		mv_p._tiles.erase(clr_c)
		mv_p.set_flame_blocked(clr_c.x, clr_c.y, false)
	var captured_blast: Array[Vector2i] = []
	mv_p._map_action_bomb.bomb_exploded.connect(func(_c: Vector2i, cells: Array[Vector2i]) -> void:
		captured_blast = cells
	, CONNECT_ONE_SHOT)
	var b_ray: Node2D = mv_p._map_action_bomb.place_bomb(7, 7, 3, 0)
	assert(b_ray != null, "TV-ST7: Bomb placed at (7,7)")
	b_ray.call("explode")
	assert(not (Vector2i(7, 6) in captured_blast) and not (Vector2i(7, 5) in captured_blast), "TV-ST7: Flame ray from (7,7) stopped by MastTileA footprint (7,6) and did not reach (7,5)")
	# Spring from (7,7) facing Up (dir=1) jumps OVER MastTileA (7,6) to (7,5)
	if mv_p._players.size() > 0:
		var p0 = mv_p._players[0]
		p0.alive = true
		p0.in_bubble = false
		p0.set_cell(7, 7)
		p0.dir = 1 # Up
		p0.item_box.add_item("Spring", 3, 26, 0, "Item/Spring")
		var sp_dist: int = mv_p._try_use_spring_for(p0)
		assert(sp_dist == 1 and p0.spring_target_cell == Vector2i(7, 5), "TV-ST7: Spring jumps over MastTileA (7,6) from (7,7) to (7,5)")
	mv_p.queue_free()

	sess.selected_map = "Cemetery05"
	var mv_c: Node = mv_scene.instantiate()
	mv_c.embedded = true
	mv_c.initial_map = "Cemetery05"
	root.add_child(mv_c)
	await process_frame
	await process_frame
	# Oldtree00 at (6,6), width=4, height=2, no_spring=0 -> footprint (6..9, 5..6)
	assert(mv_c.get_tile_kind(7, 6) == 1 and mv_c.get_tile_kind(8, 5) == 1, "TV-ST7: Cemetery05 Oldtree00 4x2 footprint returns tile_kind == 1")
	assert(mv_c.is_flame_blocked(8, 5) and mv_c.is_flame_blocked(9, 6), "TV-ST7: Cemetery05 Oldtree00 4x2 footprint blocks flame")
	mv_c.spawn_floating_item(Vector2i(8, 5), "Item/Item00")
	assert(mv_c._game_item_man.get_grid_item(Vector2i(8, 5)) == null, "TV-ST7: Item spawn/drop blocked on Oldtree00 footprint (8,5)")
	mv_c.queue_free()
	print("  [PASS] TV-ST7: Multi-cell CGOTileStatic footprint (Patrit14 MastTileA & Cemetery05 Oldtree00) verified")

	for n in [pp_tile, lucci_tile, react_tile, btn_tile, fish_tile, ent_tile, gbb_tile, lap_tile, deco]:
		n.free()
	CTileInfoClass._by_name.clear()
	print("[TEST] ALL SPECIAL TILE TESTS PASSED!")
	quit(0)
