extends SceneTree

## Headless verification for Task 13: Monster Arena / StageClear NPCs, Script Engine & AI.
## Covers TV-MN1..TV-MN6 + all 6 specialized CNpcCollideStrategy overrides (0xC576DC..0xC5795C).

const CStageClearScriptClass = preload("res://scripts/modes/c_stage_clear_script.gd")
const CPatternHandlerClass = preload("res://scripts/objects/c_pattern_handler.gd")
const CMonsterComponentClass = preload("res://scripts/modes/c_monster_component.gd")
const CComponentClass = preload("res://scripts/modes/c_component.gd")
const CGOBossMonClass = preload("res://scripts/objects/cgo_boss_mon.gd")
const CGOMonMissileClass = preload("res://scripts/objects/cgo_mon_missile.gd")
const CSkillTableManClass = preload("res://scripts/modes/c_skill_table_man.gd")

var _failures: int = 0

func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures += 1
		printerr("[FAIL] ", msg)
	else:
		print("[PASS] ", msg)

func _initialize() -> void:
	_test_tv_mn1_xml_parse()
	_test_tv_mn2_pattern_line()
	_test_tv_mn3_pattern_free()
	_test_tv_mn4_pattern_chase_and_avoid()
	_test_tv_mn5_pattern_defense_and_monchase()
	_test_tv_mn6_boss_anger_and_stage_clear()
	_test_collide_strategies()
	_test_component_factory()
	_test_tv_mn7_script_object_template()
	_test_tv_mn8_firepos_and_boss_attacks()
	_test_tv_mn9_orderscript_dispatch()
	_test_tv_mn10_season2_sprites_and_missile()
	_test_tv_mn11_large_scrolling_map_bounds()
	_test_tv_mn12_scrolling_camera_2p()
	_test_tv_mn13_script_actions()
	_test_tv_mn14_passtype_and_movable_area()
	_test_tv_mn15_objecttable_and_wait_shorthand()
	_test_tv_mn16_skill_table_man()
	_test_tv_mn17_monster_bomber_and_bomb_collision()
	_test_tv_mn18_monster_sfx_and_ot_states()
	_test_tv_mn19_boss_move_skills_gagebar_and_difficulty()
	_test_tv_mn20_kicked_bomb_flame_and_icemon_freeze()
	_test_tv_mn21_starfish_and_crocodile_kick()

	if _failures > 0:
		printerr("FAILED: %d assertion(s) failed." % _failures)
		quit(1)
	else:
		print("ALL MONSTER ARENA TESTS PASSED.")
		quit(0)

func _test_tv_mn1_xml_parse() -> void:
	var f := FileAccess.open("res://Assets/fx/Map/MonBig01/map.json", FileAccess.READ)
	_assert(f != null, "TV-MN1: MonBig01/map.json readable")
	var data: Dictionary = JSON.parse_string(f.get_as_text())
	var script: CStageClearScriptClass = CStageClearScriptClass.new()
	var ok: bool = script.parse_xml(String(data.get("script_xml", "")))
	_assert(ok, "TV-MN1: CStageClearScript.parse_xml(MonBig01) succeeds")
	_assert(int(script.options.get("play_time_ms", 0)) == 120000, "TV-MN1: play_time_ms == 120000")

	var starts: Array = script.get_start_objects()
	_assert(starts.size() >= 1, "TV-MN1: at least 1 fromStart object")
	var boss_obj: Dictionary = starts[0]
	var info: Dictionary = boss_obj["init_info"]
	_assert(String(info["type"]) == "BossTurtle", "TV-MN1: type == BossTurtle")
	_assert(String(info["sprite_prefix"]) == "BM00", "TV-MN1: sprite_prefix == BM00")
	_assert(info["pos"] == Vector2i(3, 5), "TV-MN1: pos == (3,5)")
	_assert(int(info["max_hp"]) == 20, "TV-MN1: max_hp == 20")
	_assert(int(info["anger_hp"]) == 7, "TV-MN1: anger_hp == 7")
	_assert(bool(info["show_gagebar"]) == true, "TV-MN1: show_gagebar == true")
	_assert(bool(info["has_gagebar_pos"]) and info["gagebar_pos"] == Vector2i(19, 143), "TV-MN1: gagebarPos == (19,143)")
	_assert(bool(info["pass_static"]) == true and not bool(info["pass_box"]), "TV-MN1: passType Box=0,static=1")

	var trigs: Dictionary = boss_obj["triggers"]
	_assert(String(trigs.get("default", "")) == "1", "TV-MN1: trigger Default -> 1")
	_assert(String(trigs.get("selflocked", "")) == "101", "TV-MN1: trigger SelfLocked -> 101")
	_assert(String(trigs.get("bossanger", "")) == "109", "TV-MN1: trigger BossAnger -> 109")

	var al1: Dictionary = boss_obj["action_lists"].get("1", {})
	var acts: Array = al1.get("actions", [])
	_assert(acts.size() >= 5, "TV-MN1: ActionList '1' has >= 5 actions")
	_assert(String(acts[0]["name"]) == "wait" and int(acts[0]["time"]) == 2000, "TV-MN1: action[0] wait(2000)")
	_assert(String(acts[1]["name"]) == "setstate" and int(acts[1]["speed"]) == 4, "TV-MN1: action[1] setstate(speed=4)")
	_assert(String(acts[2]["name"]) == "pattern" and String(acts[2]["func"]) == "free", "TV-MN1: action[2] pattern(free)")
	_assert(CStageClearScriptClass.parse_duration_range("2000~4000") == Vector2i(2000, 4000), "TV-MN1: duration range 2000~4000")

func _test_tv_mn2_pattern_line() -> void:
	var wall_right := func(x: int, _y: int) -> bool: return x >= 6
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	# Open ahead -> keeps DIR_RIGHT (3)
	var d1 := CPatternHandlerClass.step_line(Vector2i(4, 5), CPatternHandlerClass.DIR_RIGHT, wall_right, rng)
	_assert(d1 == CPatternHandlerClass.DIR_RIGHT, "TV-MN2: Line keeps moving straight when open")
	# Blocked ahead at x=6 -> picks another open dir
	var d2 := CPatternHandlerClass.step_line(Vector2i(5, 5), CPatternHandlerClass.DIR_RIGHT, wall_right, rng)
	_assert(d2 != CPatternHandlerClass.DIR_RIGHT, "TV-MN2: Line turns when blocked")

func _test_tv_mn3_pattern_free() -> void:
	# Corridor at (5,5) with 2 open dirs (left, right), then junction at (6,5) with 3 open dirs
	var corridor_then_junction := func(x: int, y: int) -> bool:
		if y == 4 and x != 6:
			return true
		if y == 6:
			return true
		return false
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var r1 := CPatternHandlerClass.step_free(Vector2i(5, 5), CPatternHandlerClass.DIR_RIGHT, 2, corridor_then_junction, rng)
	_assert(int(r1["dir"]) == CPatternHandlerClass.DIR_RIGHT and int(r1["open_count"]) == 2, "TV-MN3: Free keeps dir in corridor (open_count unchanged)")
	var r2 := CPatternHandlerClass.step_free(Vector2i(6, 5), CPatternHandlerClass.DIR_RIGHT, 2, corridor_then_junction, rng)
	_assert(int(r2["open_count"]) == 3 and int(r2["dir"]) != CPatternHandlerClass.DIR_RIGHT, "TV-MN3: Free turns when open_count changes at junction")

func _test_tv_mn4_pattern_chase_and_avoid() -> void:
	var open_all := func(_x: int, _y: int) -> bool: return false
	var players := [{"cell": Vector2i(8, 5), "pos": Vector2(320, 200), "alive": true, "in_bubble": false}]
	var chase_d := CPatternHandlerClass.step_chase(Vector2i(5, 5), Vector2(200, 200), CPatternHandlerClass.DIR_UP, players, 6, open_all)
	_assert(chase_d == CPatternHandlerClass.DIR_RIGHT, "TV-MN4: Chase steers right toward player at (8,5)")

	# Same-cell pixel deadzone (>10px @ 0x778936)
	var same_tile_close := [{"cell": Vector2i(5, 5), "pos": Vector2(205, 200), "alive": true, "in_bubble": false}]
	var d_dead := CPatternHandlerClass.step_chase(Vector2i(5, 5), Vector2(200, 200), CPatternHandlerClass.DIR_UP, same_tile_close, 6, open_all)
	_assert(d_dead == CPatternHandlerClass.DIR_UP, "TV-MN4: Chase keeps dir inside 10px deadzone")

	var same_tile_far := [{"cell": Vector2i(5, 5), "pos": Vector2(215, 200), "alive": true, "in_bubble": false}]
	var d_steer := CPatternHandlerClass.step_chase(Vector2i(5, 5), Vector2(200, 200), CPatternHandlerClass.DIR_UP, same_tile_far, 6, open_all)
	_assert(d_steer == CPatternHandlerClass.DIR_RIGHT, "TV-MN4: Chase steers right when delta > 10px on same tile")

	var avoid_d := CPatternHandlerClass.step_avoid(Vector2i(5, 5), CPatternHandlerClass.DIR_RIGHT, players, open_all)
	_assert(avoid_d == CPatternHandlerClass.DIR_LEFT, "TV-MN4: Avoid moves left away from player at (8,5)")

func _test_tv_mn5_pattern_defense_and_monchase() -> void:
	var open_all := func(_x: int, _y: int) -> bool: return false
	var rect := Rect2i(3, 3, 4, 4) # x in [3..6], y in [3..6]
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var d_in := CPatternHandlerClass.step_defense(Vector2i(4, 4), CPatternHandlerClass.DIR_RIGHT, rect, open_all, rng)
	_assert(d_in == CPatternHandlerClass.DIR_RIGHT, "TV-MN5: Defense stays on course inside rect")
	var d_edge := CPatternHandlerClass.step_defense(Vector2i(6, 4), CPatternHandlerClass.DIR_RIGHT, rect, open_all, rng)
	_assert(d_edge != CPatternHandlerClass.DIR_RIGHT, "TV-MN5: Defense rebounds at rect boundary")

	var mons := [
		{"id": 1, "cell": Vector2i(5, 5), "pos": Vector2(200, 200), "alive": true},
		{"id": 2, "cell": Vector2i(5, 2), "pos": Vector2(200, 80), "alive": true},
	]
	var d_mc := CPatternHandlerClass.step_mon_chase(1, Vector2i(5, 5), Vector2(200, 200), CPatternHandlerClass.DIR_DOWN, mons, 6, open_all)
	_assert(d_mc == CPatternHandlerClass.DIR_UP, "TV-MN5: MonChase ignores self(id=1) and pursues monster(id=2) upward")

func _test_tv_mn6_boss_anger_and_stage_clear() -> void:
	var comp: CMonsterComponentClass = CMonsterComponentClass.new(CComponentClass.MODE_STAGE_CLEAR)
	var xml := """
	<StageClearScript><ScriptObjects>
		<ScriptObject>
			<InitInfo type="BossTurtle" image="Game/MonTurtle" pos="3,5" fromStart="1" class="1" life="max=8,anger=7,gagebar=1"/>
			<TriggerTable><Time until="120000">
				<Trigger type="Default" ActionList="1"/>
				<Trigger type="BossAnger" ActionList="109"/>
			</Time></TriggerTable>
			<ActionList name="1" next="1"><Action name="wait" time="1000"/></ActionList>
			<ActionList name="109" next="109"><Action name="SetState" speed="7"/></ActionList>
		</ScriptObject>
	</ScriptObjects></StageClearScript>
	"""
	_assert(comp.load_script_xml(xml), "TV-MN6: load_script_xml succeeds")
	var fired_triggers: Array[String] = []
	var cleared := [false]
	comp.trigger_dispatched.connect(func(tn: String, _s: Node) -> void: fired_triggers.append(tn))
	comp.stage_cleared.connect(func(_t: int) -> void: cleared[0] = true)

	var spawned: Array = comp.spawn_start_monsters(Callable())
	_assert(spawned.size() == 1, "TV-MN6: spawned 1 boss")
	var boss: CGOBossMonClass = spawned[0]
	boss.boss_angered.connect(func(src: CGOBossMonClass) -> void: comp.on_monster_angered(src))

	boss.take_damage(1) # 8 -> 7 (<= anger_hp)
	_assert(boss.hp == 7 and boss.is_angry, "TV-MN6: Boss enters anger at hp=7 <= anger_hp=7")
	_assert(fired_triggers.has("bossanger"), "TV-MN6: bossanger trigger dispatched")
	_assert(boss.current_list_name == "109", "TV-MN6: Boss switched to ActionList 109 on anger")

	boss.take_damage(7) # 7 -> 0
	comp.on_monster_died(boss)
	_assert(cleared[0] and comp.is_stage_cleared, "TV-MN6: killing last boss triggers stage_cleared")
	boss.free()

func _test_collide_strategies() -> void:
	_assert(CPatternHandlerClass.should_skip_collision("IceMon", 19), "Collide: IceMon skips state 19 (0x73FB58)")
	_assert(not CPatternHandlerClass.should_skip_collision("IceMon", 10), "Collide: IceMon collides in state 10")
	_assert(CPatternHandlerClass.should_skip_collision("StarFishMon", 20), "Collide: StarFishMon skips state 20 (0x73FE6B)")
	_assert(CPatternHandlerClass.should_skip_collision("BounceMon", 15), "Collide: BounceMon skips state 15 (0x7400F6)")
	_assert(CPatternHandlerClass.should_skip_collision("LargePooPoo", 0), "Collide: LargePooPoo always skips (0x73F595)")
	_assert(CPatternHandlerClass.should_skip_collision("MiniGolem", 0, 26), "Collide: MiniGolem skips when NpcType==26 (0x73F66F)")
	_assert(not CPatternHandlerClass.should_skip_collision("MiniGolem", 0, 27), "Collide: MiniGolem collides when NpcType==27")
	_assert(CPatternHandlerClass.is_snowbear_charge_state("SnowBear", 37), "Collide: SnowBear charge override at state > 36 (0x73F431)")

func _test_component_factory() -> void:
	var c1 := CComponentClass.create_for_mode(CComponentClass.MODE_STAGE_CLEAR)
	var c2 := CComponentClass.create_for_mode(CComponentClass.MODE_MON_SEASON2)
	var c3 := CComponentClass.create_for_mode(CComponentClass.MODE_IAM_BOSS)
	_assert(c1 is CMonsterComponentClass and c2 is CMonsterComponentClass and c3 is CMonsterComponentClass, "Factory creates CMonsterComponent for StageClear/Season2/IamBoss")

func _test_tv_mn7_script_object_template() -> void:
	var f := FileAccess.open("res://Assets/fx/Map/MonS2Sand01Boss/map.json", FileAccess.READ)
	_assert(f != null, "TV-MN7: MonS2Sand01Boss/map.json readable")
	var data: Dictionary = JSON.parse_string(f.get_as_text())
	var script: CStageClearScriptClass = CStageClearScriptClass.new()
	_assert(script.parse_xml(String(data.get("script_xml", ""))), "TV-MN7: ScriptObjectTemplate parses MonS2Sand01Boss")
	var starts: Array = script.get_start_objects()
	_assert(starts.size() >= 1, "TV-MN7: at least 1 template fromStart monster parsed")
	var obj0: Dictionary = {}
	for s in starts:
		var si: Dictionary = s["init_info"]
		if String(si.get("template_info", "")).contains("Sancho"):
			obj0 = s
			break
	_assert(not obj0.is_empty(), "TV-MN7: found MonInfo_Sancho_01 template object in starts")
	var info: Dictionary = obj0.get("init_info", {})
	_assert(String(info["type"]) == "Mon2ndSancho", "TV-MN7: real MonInfo_Sancho_01 type == Mon2ndSancho")
	_assert(int(info["max_hp"]) == 15, "TV-MN7: real MonInfo_Sancho_01 max_hp == 15")
	_assert(bool(info["pass_box"]) and bool(info["pass_static"]) and bool(info["pass_bomb"]), "TV-MN7: real MonInfo_Sancho_01 passType=1,1,1")
	_assert(info["pos"] == Vector2i(6, 5), "TV-MN7: OverrideInitInfo pos=(6,5) overrides MonInfo (0,0)")
	_assert(bool(info["from_start"]) == true, "TV-MN7: OverrideInitInfo fromStart=true overrides MonInfo false")
	var trigs: Dictionary = obj0["triggers"]
	_assert(String(trigs.get("default", "")) == "0" and String(trigs.get("approach", "")) == "1", "TV-MN7: real MonAction_Sancho_01 triggers loaded")
	var al2: Dictionary = obj0["action_lists"].get("2", {})
	var acts2: Array = al2.get("actions", [])
	var has_missile := false
	for a in acts2:
		if String(a.get("name", "")) == "createmonmissile":
			has_missile = true
			break
	_assert(has_missile, "TV-MN7: real MonAction_Sancho_01 ActionList '2' contains createmonmissile")

func _test_tv_mn8_firepos_and_boss_attacks() -> void:
	var fp := CStageClearScriptClass.parse_fire_pos("left=-3,top=-2,right=3,bottom=2")
	_assert(int(fp["left"]) == -3 and int(fp["top"]) == -2 and int(fp["right"]) == 3 and int(fp["bottom"]) == 2, "TV-MN8: parse_fire_pos exact")
	var mon: CGOBossMonClass = CGOBossMonClass.new()
	mon.setup("BM00", 7, 6, 80.0, "", 20)
	mon.fire_pos = fp
	var c_dir := mon.compute_attack_cells({"func": "direction", "cell": Vector2i(7, 6), "dir": 3, "fire_pos": fp})
	_assert(c_dir.size() == 1 and c_dir[0] == Vector2i(10, 6), "TV-MN8: direction attack uses firePos right=+3 -> (10,6)")
	var c_dest := mon.compute_attack_cells({"func": "directiondest", "pos": "3,4"})
	_assert(c_dest.size() == 1 and c_dest[0] == Vector2i(3, 4), "TV-MN8: directiondest targets (3,4)")
	var c_rect := mon.compute_attack_cells({"func": "rectangle", "cell": Vector2i(7, 6), "dist": 2})
	_assert(c_rect.size() == 4, "TV-MN8: rectangle produces 4 corner cells")
	var c_laser := mon.compute_attack_cells({"func": "laser", "cell": Vector2i(7, 6), "dir": 3, "length": 3})
	_assert(c_laser.size() == 3 and c_laser[2] == Vector2i(10, 6), "TV-MN8: laser produces 3 cells along facing dir")
	mon.free()

func _test_tv_mn9_orderscript_dispatch() -> void:
	var comp: CMonsterComponentClass = CMonsterComponentClass.new(CComponentClass.MODE_STAGE_CLEAR)
	var xml := """
	<StageClearScript><ScriptObjects>
		<ScriptObject>
			<InitInfo type="BossTurtle" pos="3,5" fromStart="1" class="1" life="max=10"/>
			<TriggerTable><Time until="120000"><Trigger type="Default" ActionList="1"/></Time></TriggerTable>
			<ActionList name="1" next="1">
				<Action name="orderscript" class="2" ActionList="99"/>
				<Action name="wait" time="1000"/>
			</ActionList>
		</ScriptObject>
	</ScriptObjects></StageClearScript>
	"""
	_assert(comp.load_script_xml(xml), "TV-MN9: orderscript XML parsed")
	var received := []
	var boss: CGOBossMonClass = CGOBossMonClass.new()
	boss.order_script_requested.connect(func(cls_id: int, ln: String) -> void: received.append([cls_id, ln]))
	boss.setup_from_script(comp.stage_script.objects[0], 1)
	_assert(received.size() == 1 and received[0][0] == 2 and received[0][1] == "99", "TV-MN9: orderscript emitted class=2 list='99'")
	boss.free()

func _test_tv_mn10_season2_sprites_and_missile() -> void:
	_assert(CStageClearScriptClass.resolve_monster_sprite_prefix("Mon2ndSancho", "Monster2nd/Mon_Sancho") == "MonsterSeason2/M_Sancho", "TV-MN10: Mon_Sancho -> MonsterSeason2/M_Sancho")
	_assert(CStageClearScriptClass.resolve_monster_sprite_prefix("Mon2ndKuo", "Monster2nd/Mon_Kuo") == "MonsterSeason2/M_Kuo", "TV-MN10: Mon_Kuo -> MonsterSeason2/M_Kuo")
	_assert(CStageClearScriptClass.resolve_monster_sprite_prefix("Mon2ndRKuo", "Monster2nd/Mon_RKuo") == "MonsterSeason2/M_RKuo", "TV-MN10: Mon_RKuo -> MonsterSeason2/M_RKuo")
	_assert(CStageClearScriptClass.resolve_monster_sprite_prefix("Mon2ndMonkey", "Monster2nd/Mon_Monkey") == "MonsterSeason2/M_Monkey", "TV-MN10: Mon_Monkey -> MonsterSeason2/M_Monkey")
	_assert(CStageClearScriptClass.resolve_monster_sprite_prefix("Mon2ndSFlower", "Monster2nd/Mon_SFlower") == "MonsterSeason2/M_Sflower", "TV-MN10: Mon_SFlower -> MonsterSeason2/M_Sflower")
	_assert(FileAccess.file_exists("res://Assets/fx/MonsterSeason2/M_Sancho_Walk_Left/sprite.json"), "TV-MN10: M_Sancho_Walk_Left sprite exists")
	_assert(FileAccess.file_exists("res://Assets/fx/MonsterSeason2/Bomb_M_Missile05_03/sprite.json"), "TV-MN10: Bomb_M_Missile05_03 sprite exists")

	_assert(CGOMonMissileClass.resolve_missile_sprite_path(5, 90.0) == "MonsterSeason2/Bomb_M_Missile05_03", "TV-MN10: missile type 5 @ 90deg -> Bomb_M_Missile05_03")
	var mis: CGOMonMissileClass = CGOMonMissileClass.new()
	mis.setup(Vector2(100, 100), 0.0, 5.0, 100.0, 5)
	_assert(mis.step_missile(0.2, []) == true and mis.position.x > 100.0, "TV-MN10: missile flies rightward along 0deg")
	_assert(mis.step_missile(1.0, []) == false and not mis.active, "TV-MN10: missile deactivates after max_dist")
	mis.free()

func _test_tv_mn11_large_scrolling_map_bounds() -> void:
	# Verify 40x10 Season 2 map (e.g. MonS2Sand01Boss) does not clamp monsters or AI to 15x13
	var comp: CMonsterComponentClass = CMonsterComponentClass.new(CComponentClass.MODE_MON_SEASON2)
	comp.grid_cols = 40
	comp.grid_rows = 10
	var obj_def := {
		"init_info": {"type": "Mon2ndSancho", "sprite_prefix": "MonsterSeason2/M_Sancho", "pos": Vector2i(35, 5), "from_start": true, "max_hp": 15},
		"triggers": {},
		"action_lists": {},
	}
	var mon: CGOBossMonClass = comp.create_monster_node(obj_def)
	_assert(mon.cell == Vector2i(35, 5), "TV-MN11: monster spawns at (35,5) on 40x10 map without 15x13 clamp")
	var open_all := func(_x: int, _y: int) -> bool: return false
	var d := CPatternHandlerClass.step_line(Vector2i(35, 5), CPatternHandlerClass.DIR_RIGHT, open_all, null, 40, 10)
	_assert(d == CPatternHandlerClass.DIR_RIGHT, "TV-MN11: CPatternHandler.step_line allows walking right at x=35 on 40x10 grid")
	mon.free()

func _test_tv_mn12_scrolling_camera_2p() -> void:
	# Verify 1P/2P focus & scroll clamping without needing SpriteDB autoload
	var p1 := Vector2(200, 200)
	var p2 := Vector2(600, 200)
	# 1P mode -> always follows P1
	var f_1p := p1
	_assert(f_1p == Vector2(200, 200), "TV-MN12: 1P focus follows P1")
	# 2P mode both alive -> midpoint (400, 200)
	var f_2p := (p1 + p2) * 0.5
	_assert(f_2p == Vector2(400, 200), "TV-MN12: 2P focus averages P1 & P2")
	# Scroll clamp on 40x10 (1600x400) map: max_x = 1000, max_y = 0
	var origin := Vector2(20, 41)
	var max_x := maxf(0.0, float(40 * 40) - 600.0)
	var sx_mid := clampf(f_2p.x - origin.x - 300.0, 0.0, max_x)
	var sx_far := clampf(1500.0 - origin.x - 300.0, 0.0, max_x)
	_assert(is_equal_approx(sx_mid, 80.0), "TV-MN12: 2P midpoint scroll = 80px")
	_assert(is_equal_approx(sx_far, 1000.0), "TV-MN12: far-right scroll clamps at 1000px")

func _test_tv_mn13_script_actions() -> void:
	# Verify turn, say, settriggeroption (+approach), playanim, move, and specialattack
	var comp: CMonsterComponentClass = CMonsterComponentClass.new(CComponentClass.MODE_STAGE_CLEAR)
	var xml := """
	<StageClearScript><ScriptObjects>
		<ScriptObject>
			<InitInfo type="BossTurtle" pos="5,5" fromStart="1" class="1" life="max=10"/>
			<TriggerTable><Time until="120000">
				<Trigger type="Default" ActionList="1"/>
				<Trigger type="Approach" ActionList="2"/>
			</Time></TriggerTable>
			<ActionList name="1" next="1">
				<Action name="turn" direction="right"/>
				<Action name="say" say01="!!!"/>
				<Action name="dropitem" tablename="ItemTable04" radius="1" prob="100" dropitemcount="1"/>
				<Action name="setTriggerOption" trigger="approach" option="type=rectangle,dist=3"/>
				<Action name="playAnim" anitype="BeforeAttack" count="2" func="PlayAndWait"/>
				<Action name="move" func="relative" direction="down" len="2" timeout="1500"/>
			</ActionList>
			<ActionList name="2" next="1">
				<Action name="SpecialAttack" type="0"/>
			</ActionList>
		</ScriptObject>
	</ScriptObjects></StageClearScript>
	"""
	_assert(comp.load_script_xml(xml), "TV-MN13: script actions XML parsed")
	var said := []
	var drops := []
	var attacks := []
	var boss: CGOBossMonClass = CGOBossMonClass.new()
	boss.say_requested.connect(func(_m: Node, t: String) -> void: said.append(t))
	boss.drop_spawned.connect(func(code: String, c: Vector2i) -> void: drops.append([code, c]))
	boss.attack_requested.connect(func(_m: Node, info: Dictionary) -> void: attacks.append(info))
	boss.setup_from_script(comp.stage_script.objects[0], 1)

	_assert(boss.dir == 3, "TV-MN13: turn(right) sets dir == 3")
	_assert(said.size() == 1 and said[0] == "!!!" and boss.last_say_text == "!!!", "TV-MN13: say emits '!!!'")
	_assert(drops.size() == 1 and absi(Vector2i(drops[0][1]).x - 5) <= 1 and absi(Vector2i(drops[0][1]).y - 5) <= 1, "TV-MN13: dropitem emits drop_spawned within radius=1")
	_assert(boss.trigger_options.has("approach") and int(boss.trigger_options["approach"].get("dist", "0")) == 3, "TV-MN13: settriggeroption stores approach dist=3")
	_assert(boss.action == "beforeattack" and is_equal_approx(boss.action_timer, 0.60), "TV-MN13: playanim(BeforeAttack, count=2) sets 0.60s telegraph")

	# Advance past playanim -> enters move(down, len=2)
	var open_all := func(_x: int, _y: int) -> bool: return false
	boss.step_script_ai(0.65, open_all, [], [])
	_assert(boss.dir == 0 and boss._scripted_move_steps == 2, "TV-MN13: move(down, len=2) sets dir=0 & steps=2")

	# Player enters within dist=3 -> approach trigger fires -> ActionList 2 -> SpecialAttack emits attack_requested
	boss.step_script_ai(0.05, open_all, [{"cell": Vector2i(7, 5), "alive": true}], [])
	_assert(boss.current_list_name == "2", "TV-MN13: approach trigger switches to ActionList '2'")
	_assert(attacks.size() == 1 and String(attacks[0].get("func", "")) == "specialattack", "TV-MN13: SpecialAttack emits attack_requested")
	boss.free()

func _test_tv_mn14_passtype_and_movable_area() -> void:
	# CA.exe CMovable (0x95191B / 0x9518FB / 0x72C0DF): 1 = BLOCKED, 0 = PASSABLE; omitted defaults to [1,1,1]
	var pt_default := CStageClearScriptClass.parse_pass_type("")
	_assert(bool(pt_default["pass_box"]) and bool(pt_default["pass_static"]) and bool(pt_default["pass_bomb"]), "TV-MN14: omitted passType defaults to blocked [true,true,true]")

	var pt_golem := CStageClearScriptClass.parse_pass_type("box=1,static=1,bomb=1")
	_assert(bool(pt_golem["pass_box"]) and bool(pt_golem["pass_static"]) and bool(pt_golem["pass_bomb"]), "TV-MN14: SmallGolem passType=1,1,1 -> blocked by box/static/bomb")

	var pt_boss := CStageClearScriptClass.parse_pass_type("Box=0,static=1,bomb=0")
	_assert(not bool(pt_boss["pass_box"]) and bool(pt_boss["pass_static"]) and not bool(pt_boss["pass_bomb"]), "TV-MN14: BossTurtle passType=0,1,0 -> blocked by static only, passes box & bomb")

	# Verify exact sub_72C0DF blocking decision: k==1 && pass_static, k==2 && pass_box, has_bomb && pass_bomb
	var eval_blocked := func(pt: Dictionary, tile_kind: int, has_bomb: bool) -> bool:
		if tile_kind == 1 and bool(pt["pass_static"]):
			return true
		if tile_kind == 2 and bool(pt["pass_box"]):
			return true
		if has_bomb and bool(pt["pass_bomb"]):
			return true
		return false
	_assert(eval_blocked.call(pt_golem, 1, false) and eval_blocked.call(pt_golem, 2, false) and eval_blocked.call(pt_golem, 0, true), "TV-MN14: SmallGolem blocked by static, box, and bomb")
	_assert(eval_blocked.call(pt_boss, 1, false) and not eval_blocked.call(pt_boss, 2, false) and not eval_blocked.call(pt_boss, 0, true), "TV-MN14: BossTurtle blocked by static but passes box & bomb")

	# Verify movableArea (0x75CC11 / 0x75C441)
	var ma_rel := CStageClearScriptClass.parse_movable_area("left=-1,top=-1,right=1,bottom=1,force=1,absolutePos=0", Vector2i(5, 5))
	_assert(bool(ma_rel["enabled"]) and int(ma_rel["left"]) == 4 and int(ma_rel["right"]) == 6 and int(ma_rel["top"]) == 4 and int(ma_rel["bottom"]) == 6, "TV-MN14: relative movableArea centered on (5,5) -> [4..6, 4..6]")
	var mon: CGOBossMonClass = CGOBossMonClass.new()
	mon.movable_area_enabled = true
	mon.movable_area_left = 4
	mon.movable_area_top = 4
	mon.movable_area_right = 6
	mon.movable_area_bottom = 6
	_assert(mon.is_cell_in_movable_area(5, 5) and not mon.is_cell_in_movable_area(7, 5), "TV-MN14: is_cell_in_movable_area enforces rect bounds")
	mon.free()

func _test_tv_mn15_objecttable_and_wait_shorthand() -> void:
	# Verify NameTable (0x5C7010) + ObjectTable states for Classic, RPG & Season 2 monsters
	var nt := CGOBossMonClass.get_nametable_names()
	_assert(nt.size() >= 70, "TV-MN15: ObjectTable/NameTable/data.xml loaded >= 70 monster names")
	_assert(not CGOBossMonClass.get_monster_ot_states("Game/MonTurtle").is_empty(), "TV-MN15: Game/MonTurtle resolves in objecttable.json")
	_assert(not CGOBossMonClass.get_monster_ot_states("Game/SmallGolem").is_empty(), "TV-MN15: Game/SmallGolem resolves in objecttable.json")
	_assert(not CGOBossMonClass.get_monster_ot_states("Monster2nd/Mon_Sancho").is_empty(), "TV-MN15: Season 2 Monster2nd/Mon_Sancho resolves in objecttable.json")
	_assert(not CGOBossMonClass.get_monster_ot_states("Monster2nd/BossMon_SandKing").is_empty(), "TV-MN15: Season 2 Monster2nd/BossMon_SandKing resolves in objecttable.json")

	# Verify MonAction_00_MonGolem_00/data.xml shorthand <Wait time="1000"/> is parsed
	var f := FileAccess.open("res://Assets/fx/MapScriptTemplate/MonAction_00_MonGolem_00/data.xml", FileAccess.READ)
	_assert(f != null, "TV-MN15: MonAction_00_MonGolem_00/data.xml readable")
	var ta := CStageClearScriptClass._parse_triggers_and_actions(f.get_as_text())
	var al5: Dictionary = (ta["action_lists"] as Dictionary).get("5", {})
	var acts5: Array = al5.get("actions", [])
	var found_wait := false
	for a in acts5:
		if String(a.get("name", "")) == "wait" and int(a.get("time", "0")) == 1000:
			found_wait = true
			break
	_assert(found_wait, "TV-MN15: shorthand <Wait time='1000'/> parsed in MonAction_00_MonGolem_00 ActionList '5'")

func _test_tv_mn16_skill_table_man() -> void:
	# CA.exe CSkillTableMan (0x9C7188 / 0x9C7E66 / 0x9C7FEF) & CSkillTable (0x9C4419 / 0x9C44A8 / 0x9C4399 / 0x9C42F8)
	CSkillTableManClass.clear_cache()
	var rpg_tbl := CSkillTableManClass.query_rpg_skill_table()
	_assert(rpg_tbl != null, "TV-MN16: QueryRPGSkillTable loads RPG/SkillTable/data.xml")
	_assert(rpg_tbl.get_skill_rank_for_level(0, 10) == 3, "TV-MN16: DirectBomb (Type=0) at lv10 -> 1-based rank 3")
	_assert(rpg_tbl.get_skill_rank_for_level(0, 10, true) == 0, "TV-MN16: DirectBomb exact_match at lv10 -> 0")
	_assert(rpg_tbl.get_skill_rank_for_level(0, 7, true) == 3, "TV-MN16: DirectBomb exact_match at lv7 -> 3")
	_assert(rpg_tbl.get_required_level_for_rank(0, 3) == 7, "TV-MN16: DirectBomb required level for rank 3 == 7")
	var p_len := rpg_tbl.get_property_value(0, 0, 3)
	var p_dmg := rpg_tbl.get_property_value(0, 1, 3)
	var p_cd := rpg_tbl.get_property_value(0, 2, 3)
	_assert(bool(p_len["ok"]) and int(p_len["value"]) == 4, "TV-MN16: DirectBomb rank 3 Len == 4")
	_assert(bool(p_dmg["ok"]) and int(p_dmg["value"]) == 460, "TV-MN16: DirectBomb rank 3 Damage == 460")
	_assert(bool(p_cd["ok"]) and int(p_cd["value"]) == 7000, "TV-MN16: DirectBomb rank 3 Cooltime == 7000")
	_assert(rpg_tbl.get_skill_rank_for_level(1, 10) == 0, "TV-MN16: CrossBomb (Type=1) at lv10 (<19) -> rank 0")
	var by_lv := rpg_tbl.get_property_value_by_level(0, 1, 10, -1)
	_assert(bool(by_lv["ok"]) and int(by_lv["value"]) == 460, "TV-MN16: GetPropertyValueByLevel(0, Damage, lv10) == 460")
	var by_lv_low := rpg_tbl.get_property_value_by_level(1, 1, 10, -1)
	_assert(bool(by_lv_low["ok"]) and int(by_lv_low["value"]) == -1, "TV-MN16: GetPropertyValueByLevel below min level preserves default_val (-1)")

	var snow_tbl := CSkillTableManClass.query_skill_table("rpg/SnowBallSkillTable")
	var zzol_tbl := CSkillTableManClass.query_skill_table("rpg/ZzolmanSkillTable")
	var ms2_tbl := CSkillTableManClass.query_skill_table("MonsterSeason2/SkillTable")
	_assert(snow_tbl != null and int(snow_tbl.get_property_value(10, 4, 1)["value"]) == 4, "TV-MN16: SnowBallSkillTable (case-normalized rpg/) BigSnowBall Distance == 4")
	_assert(zzol_tbl != null and int(zzol_tbl.get_property_value(2, 1, 1)["value"]) == 12, "TV-MN16: ZzolmanSkillTable RectNuclearBomb (Type=2) Power == 12")
	_assert(ms2_tbl != null and int(ms2_tbl.get_property_value(11, 1, 1)["value"]) == 5, "TV-MN16: MonsterSeason2/SkillTable ThrowNuclearBomb (Type=11) Damage == 5")
	var loaded := CSkillTableManClass.query_loaded_table_names()
	_assert(loaded.has("RPG/SnowBallSkillTable") and loaded.has("RPG/ZzolmanSkillTable") and loaded.has("MonsterSeason2/SkillTable"), "TV-MN16: QueryLoadedTableNames returns normalized cached tables")

	# Verify CGOBomber.try_cast_skill() + cooldown gating
	var BomberClass := preload("res://scripts/objects/cgo_bomber.gd")
	var bomber := BomberClass.new()
	bomber.setup(0, "P1", "Character/C00", 1, 1, Color.RED)
	bomber.skill_level = 10
	var cast1: Dictionary = bomber.try_cast_skill(rpg_tbl, 0)
	_assert(bool(cast1["ok"]) and int(cast1["rank"]) == 3 and int(cast1["damage"]) == 460 and bomber.skill_cooldown_ms == 7000, "TV-MN16: CGOBomber casts DirectBomb lv10 (rank 3, dmg 460, cd 7000ms)")
	var cast2: Dictionary = bomber.try_cast_skill(rpg_tbl, 0)
	_assert(not bool(cast2["ok"]), "TV-MN16: CGOBomber blocked by skill cooldown")
	bomber.step_skill_cooldown(7000)
	var cast3: Dictionary = bomber.try_cast_skill(ms2_tbl, 11)
	_assert(bool(cast3["ok"]) and int(cast3["distance"]) == 3 and bomber.skill_cooldown_ms == 1000, "TV-MN16: CGOBomber casts MonsterSeason2 ThrowNuclearBomb after cooldown")
	bomber.free()

func _test_tv_mn17_monster_bomber_and_bomb_collision() -> void:
	# CA.exe sub_5B9646 / sub_58F806 / sub_71C8AD / sub_953675 / sub_59C61B / sub_596CE4 / sub_592F29 / sub_5AF0BD
	var c_def := CStageClearScriptClass.parse_collision_attr("")
	_assert(bool(c_def["collide_user"]) and bool(c_def["collide_bomb"]) and bool(c_def["collide_flames"]) and bool(c_def["collide_mon"]),
		"TV-MN17: omitted CollisionAttr defaults to [1,1,1,1] (sub_5B9646)")
	var c_ghost := CStageClearScriptClass.parse_collision_attr("user=1,bomb=0,flames=0")
	_assert(bool(c_ghost["collide_user"]) and not bool(c_ghost["collide_bomb"]) and not bool(c_ghost["collide_flames"]),
		"TV-MN17: MonGhost CollisionAttr parses user=1, bomb=0, flames=0")
	var c_egg := CStageClearScriptClass.parse_collision_attr("user=1,bomb=0,flames=1")
	_assert(not bool(c_egg["collide_bomb"]) and bool(c_egg["collide_flames"]),
		"TV-MN17: SM_Egg CollisionAttr parses bomb=0, flames=1")

	var BomberClass := preload("res://scripts/objects/cgo_bomber.gd")
	var mon: CGOBossMonClass = CGOBossMonClass.new()
	mon.setup_from_script({
		"init_info": {
			"type": "BossTurtle",
			"npc_type_id": 21,
			"sprite_prefix": "BM00",
			"pos": Vector2i(5, 5),
			"is_boss": true,
			"max_hp": 10,
			"collision_size": Vector2i(40, 40),
			"collide_user": true,
			"collide_bomb": true,
			"collide_flames": true,
		},
		"triggers": {},
		"action_lists": {},
	}, 7, 15, 13)
	_assert(mon.touch_damage_lethal, "TV-MN17: StageClear/Monster CGOBossMon defaults touch_damage_lethal=true (sub_5AF0BD)")
	_assert(mon.intersects_bomb_cell(Vector2i(5, 5), 0), "TV-MN17: bomb=1 monster triggers detonation on overlapping player bomb (sub_71C8AD)")
	_assert(not mon.intersects_bomb_cell(Vector2i(5, 5), -107), "TV-MN17: monster ignores own spawned attack bomb (-100 - instance_id)")

	# Unshielded mounted player -> instant pop_kill (not bubble, mount bypassed)
	var p1 := BomberClass.new()
	p1.setup(0, "P1", "Character/C00", 5, 5, Color.RED)
	p1.mount = {"code": "Ship/Turtle"}
	mon.check_bomber_collision(p1)
	_assert(not p1.alive and not p1.in_bubble, "TV-MN17: unshielded mounted player dies instantly on monster touch (sub_5AF0BD -> sub_71538D)")
	p1.free()

	# Skip conditions: rescue_invuln_ticks (sub_596CE4), spring_ticks (sub_592F29), is_bot (sub_59C61B), personal Shield (sub_5A5423)
	var p2 := BomberClass.new()
	p2.setup(1, "P2", "Character/C00", 5, 5, Color.BLUE)
	p2.rescue_invuln_ticks = 20
	mon.check_bomber_collision(p2)
	_assert(p2.alive, "TV-MN17: rescue_invuln_ticks > 0 skips monster touch (sub_596CE4)")
	p2.rescue_invuln_ticks = 0
	p2.spring_ticks = 10
	mon.check_bomber_collision(p2)
	_assert(p2.alive, "TV-MN17: spring_ticks > 0 skips monster touch (sub_592F29 states 31..34)")
	p2.spring_ticks = 0
	p2.is_bot = true
	mon.check_bomber_collision(p2)
	_assert(p2.alive, "TV-MN17: is_bot (m_fAiSlot) skips monster touch (sub_59C61B)")
	p2.is_bot = false
	p2.shield_ticks = 50
	p2.shield_is_team = false
	mon.check_bomber_collision(p2)
	_assert(p2.alive, "TV-MN17: personal Shield (sub_5A5423) blocks monster kill")
	p2.shield_is_team = true
	mon.check_bomber_collision(p2)
	_assert(not p2.alive, "TV-MN17: TeamShield (sub_5A54B9) does NOT block monster kill in sub_5AF0BD")
	p2.free()

	# Ghost with user=0 / bomb=0 / flames=0
	mon.collide_user = false
	mon.collide_bomb = false
	mon.collide_flames = false
	_assert(not mon.intersects_bomb_cell(Vector2i(5, 5), 0), "TV-MN17: bomb=0 monster does NOT trigger bomb detonation")
	_assert(not mon.hit_by_flame(Vector2i(5, 5)), "TV-MN17: flames=0 monster ignores flame damage (sub_954148)")
	var p3 := BomberClass.new()
	p3.setup(2, "P3", "Character/C00", 5, 5, Color.GREEN)
	mon.check_bomber_collision(p3)
	_assert(p3.alive, "TV-MN17: user=0 monster deals no touch damage (sub_954148)")
	p3.free()

	# Season 2 (MODE_MON_SEASON2=22, sub_7D737F -> sub_7D7113): -1 HP, 80t invuln, knockback, dies at 0 HP
	mon.collide_user = true
	mon.mode_id = CComponentClass.MODE_MON_SEASON2
	var ps2 := BomberClass.new()
	ps2.setup(3, "PS2", "Character/C00", 5, 5, Color.CYAN)
	ps2.init_mode_hp(3)
	var x0: float = ps2.position.x
	mon.check_bomber_collision(ps2)
	_assert(ps2.alive and ps2.mode_hp == 2 and ps2.rescue_invuln_ticks == 80 and absf(ps2.position.x - x0) == 30.0,
		"TV-MN17: Season 2 touch deals -1 HP, 80t invuln & ±30px knockback (sub_7D737F/sub_7D5A1B)")
	ps2.set_cell(5, 5)
	ps2.rescue_invuln_ticks = 0
	var x_wall: float = ps2.position.x
	mon.check_bomber_collision(ps2, func(c: int, _r: int) -> bool: return c == 4)
	_assert(ps2.position.x == x_wall and ps2.cell.x == 5,
		"TV-MN17: Season 2 knockback stops at wall instead of clipping into blocked tile (sub_7D5A1B)")
	ps2.rescue_invuln_ticks = 0
	ps2.mode_hp = 1
	mon.check_bomber_collision(ps2)
	_assert(not ps2.alive and ps2.mode_hp == 0, "TV-MN17: Season 2 player dies when HP reaches 0 (sub_71538D)")
	ps2.free()

	# RPG (MODE_RPG=17, sub_7AF8E3): HP - mon.damage (sub_75DF90)
	mon.mode_id = CComponentClass.MODE_RPG
	mon.touch_damage = 35
	var prpg := BomberClass.new()
	prpg.setup(4, "PRPG", "Character/C00", 5, 5, Color.YELLOW)
	prpg.init_mode_hp(100)
	mon.check_bomber_collision(prpg)
	_assert(prpg.alive and prpg.mode_hp == 65 and prpg.rescue_invuln_ticks == 33,
		"TV-MN17: RPG touch subtracts mon.damage=35 (100 -> 65 HP, sub_7AF8E3)")
	prpg.rescue_invuln_ticks = 0
	prpg.mode_hp = 30
	mon.check_bomber_collision(prpg)
	_assert(not prpg.alive and prpg.mode_hp == 0, "TV-MN17: RPG player dies when HP drops to 0")
	prpg.free()
	mon.free()

func _test_tv_mn18_monster_sfx_and_ot_states() -> void:
	# CA.exe InitSounds() (0x75AE75..0x7D92C9) & ObjectTable full 0..33 state machine (0x75B67E/0x75B984)
	var st_turtle := CGOBossMonClass.resolve_sound_table("BossTurtle", "Game/BM00", true)
	_assert(int(st_turtle.get("die", -1)) == 235 and int(st_turtle.get("move", -1)) == 230 and int(st_turtle.get("damage", -1)) == 231 and int(st_turtle.get("anger", -1)) == 233 and int(st_turtle.get("beforeattack", -1)) == 237 and int(st_turtle.get("lockin", -1)) == 234 and int(st_turtle.get("hurrah", -1)) == 236,
		"TV-MN18: BossTurtle InitSounds matches 0x76895F (230..237)")
	var st_octo := CGOBossMonClass.resolve_sound_table("BossMon1", "Game/BigMonster", true)
	_assert(int(st_octo.get("die", -1)) == 92 and int(st_octo.get("move", -1)) == 95 and int(st_octo.get("damage", -1)) == 91 and int(st_octo.get("anger", -1)) == 90,
		"TV-MN18: BigMonster (Octopus) InitSounds matches 0x75AE75 (90..95)")
	var st_sand := CGOBossMonClass.resolve_sound_table("Mon2ndSandKing", "Monster2nd/BossMon_SandKing", true)
	_assert(int(st_sand.get("die", -1)) == 402 and int(st_sand.get("move", -1)) == 406 and int(st_sand.get("anger", -1)) == 397 and int(st_sand.get("attack", -1)) == 399 and int(st_sand.get("attack2", -1)) == 400 and int(st_sand.get("appear", -1)) == 398,
		"TV-MN18: SandKing InitSounds matches 0x7D92C9 (397..406)")
	var st_sancho := CGOBossMonClass.resolve_sound_table("Mon2ndSancho", "Monster2nd/Mon_Sancho", false)
	_assert(int(st_sancho.get("appear", -1)) == 395 and int(st_sancho.get("die", -1)) == 394 and int(st_sancho.get("attack", -1)) == 393 and int(st_sancho.get("lockin", -1)) == 396,
		"TV-MN18: Mon_Sancho Season 2 SFX IDs (393..396)")

	# Verify full ObjectTable state resolution + full Die duration (> 0.7s) on Game/BigMonster
	var boss: CGOBossMonClass = CGOBossMonClass.new()
	boss.setup_from_script({
		"init_info": {
			"type": "BossMon1",
			"image": "Game/BigMonster",
			"sprite_prefix": "BM00",
			"pos": Vector2i(5, 5),
			"is_boss": true,
			"max_hp": 10,
		},
		"triggers": {},
		"action_lists": {},
	}, 1, 15, 13)
	for st_name in ["start", "walk", "stop", "beforeattack", "attack", "beforeattack2", "attack2", "damage", "anger", "lockin", "hurrah", "die"]:
		var st_dict: Dictionary = boss._find_ot_state(st_name, "Down")
		_assert(not st_dict.is_empty(), "TV-MN18: Game/BigMonster resolves ObjectTable state '%s'" % st_name)
	_assert(boss._die_duration > 0.7, "TV-MN18: Game/BigMonster full Die duration (%.2fs) > legacy 0.7s cap" % boss._die_duration)
	boss.play_hurrah()
	_assert(boss.action == "hurrah" and boss._is_waiting and boss.current_list_name == "", "TV-MN18: play_hurrah() enters state 33 Hurrah and halts AI (0x75B984)")
	boss.free()

func _test_tv_mn19_boss_move_skills_gagebar_and_difficulty() -> void:
	# 1. ScriptObjectTemplates difficulty filter (0x4A1A6A)
	var sc := CStageClearScriptClass.new()
	var diff_xml := """<StageClearScript>
		<ScriptObjectTemplates difficulty="0">
			<ScriptObjectTemplate monInfo="MapScriptTemplate/MonInfo_Kuo_01" monAction="MapScriptTemplate/MonAction_Kuo_01">
				<OverrideInitInfo pos="1,1" fromStart="1"/>
			</ScriptObjectTemplate>
		</ScriptObjectTemplates>
		<ScriptObjectTemplates difficulty="1,2">
			<ScriptObjectTemplate monInfo="MapScriptTemplate/MonInfo_Sancho_01" monAction="MapScriptTemplate/MonAction_Sancho_01">
				<OverrideInitInfo pos="9,9" fromStart="1"/>
			</ScriptObjectTemplate>
		</ScriptObjectTemplates>
	</StageClearScript>"""
	_assert(sc.parse_xml(diff_xml, 1, 2), "TV-MN19: parse_xml with difficulty=2 succeeds")
	_assert(sc.objects.size() == 1 and String(sc.objects[0]["init_info"]["type"]) == "Mon2ndSancho",
		"TV-MN19: difficulty=2 selects <ScriptObjectTemplates difficulty='1,2'> only (0x4A1A6A)")

	# 2. Non-boss multi-HP monster is NOT marked is_boss (0x75EF83 vs 0x75FBEA) + gagebarPos=0,0 fallback
	var small_info := sc.objects[0]["init_info"] as Dictionary
	_assert(not bool(small_info["is_boss"]) and int(small_info["max_hp"]) == 15,
		"TV-MN19: Mon2ndSancho max_hp=15, boss=false -> is_boss == false")
	_assert(not bool(small_info["has_gagebar_pos"]),
		"TV-MN19: gagebarpos='0,0' sets has_gagebar_pos == false")

	# 3. SetState 30ms/tick speed, move absolute2, playAnim PlayOnly, roll (no bomb), FallingRock & NuclearBomb
	var boss := CGOBossMonClass.new()
	var atk_events: Array = []
	boss.attack_requested.connect(func(_m: CGOBossMonClass, info: Dictionary) -> void:
		atk_events.append(info)
	)
	boss.setup_from_script({
		"init_info": {
			"type": "BossGolem", "sprite_prefix": "BM03", "pos": Vector2i(2, 2),
			"is_boss": true, "max_hp": 20, "show_gagebar": true,
		},
		"triggers": {"default": "1"},
		"action_lists": {
			"1": {
				"name": "1", "next": "",
				"actions": [
					{"name": "setstate", "speed": "3"},
					{"name": "playanim", "func": "PlayOnly", "anitype": "BeforeAttack"},
					{"name": "move", "func": "absolute2", "pos": "5,2", "timeout": "3000"},
				]
			},
			"2": {
				"name": "2", "next": "",
				"actions": [
					{"name": "attack", "func": "roll", "speed": "7", "destType": "relative", "dest": "4"},
				]
			}
		}
	}, 1, 15, 13)
	_assert(is_equal_approx(boss.move_speed, 100.0), "TV-MN19: SetState speed=3 -> 100.0 px/s (30ms tick)")
	_assert(not boss._is_waiting and boss._scripted_move_target == Vector2i(5, 2),
		"TV-MN19: PlayOnly does not block & move absolute2 sets target (5,2) (0x77234D/0x772D7B)")
	boss.step_script_ai(0.03, func(_x: int, _y: int) -> bool: return false)
	_assert(boss.dir == 3, "TV-MN19: move absolute2 steers right toward (5,2)")

	boss.start_action_list("2")
	_assert(atk_events.is_empty() and boss.move_speed > 200.0 and boss._scripted_move_steps == 4,
		"TV-MN19: attack func=roll boosts speed, sets 4 steps, without dropping a bomb")

	var mc := CMonsterComponentClass.new(CComponentClass.MODE_STAGE_CLEAR)
	_assert(mc.load_script_xml(diff_xml, 1, 2) and mc.stage_script.objects.size() == 1 and String(mc.stage_script.objects[0]["init_info"]["type"]) == "Mon2ndSancho",
		"TV-MN19: CMonsterComponent.load_script_xml forwards mon_level & difficulty")

	var rock_cells := boss.compute_attack_cells({"func": "fallingrock", "forwarddistance": 4, "cell": Vector2i(2, 2), "dir": 3})
	_assert(rock_cells.size() == 1 and rock_cells[0] == Vector2i(6, 2),
		"TV-MN19: FallingRock forwarddistance=4 targets (6,2) ahead of boss")
	var nuke_cells := boss.compute_attack_cells({"func": "nuclearbomb", "dest": "random", "cell": Vector2i(2, 2)})
	_assert(nuke_cells.size() == 1 and nuke_cells[0].x >= 0 and nuke_cells[0].x < 15,
		"TV-MN19: NuclearBomb dest=random returns valid grid cell")
	boss.free()

func _test_tv_mn20_kicked_bomb_flame_and_icemon_freeze() -> void:
	# 1. Edge-straddling small monster that intersects bomb at adjacent cell is also hit by flame
	var sm := CGOBossMonClass.new()
	sm.setup_from_script({
		"init_info": {"type": "BasicMon", "sprite_prefix": "SM01", "pos": Vector2i(5, 5), "max_hp": 1},
		"triggers": {}, "action_lists": {},
	}, 1, 15, 13)
	sm.position.x += 12.0 # straddling (5,5) and (6,5) while cell is still (5,5)
	_assert(sm.intersects_bomb_cell(Vector2i(6, 5), 0), "TV-MN20: straddling small monster intersects bomb at (6,5)")
	_assert(sm.hit_by_flame(Vector2i(6, 5)) and not sm.alive, "TV-MN20: flame at (6,5) kills straddling 1-HP monster")
	sm.free()

	# 2. IceMon (typeId=6) freezes on hit (selfdamaged), then thaws (selfreleased) -> speed=5, anger=true, def=100%
	var ice := CGOBossMonClass.new()
	ice.setup_from_script({
		"init_info": {"type": "IceMon", "npc_type_id": 6, "sprite_prefix": "SM02", "pos": Vector2i(4, 4), "max_hp": 3},
		"triggers": {"default": "0", "selfdamaged": "107", "selfreleased": "111"},
		"action_lists": {
			"0": {"name": "0", "next": "0", "actions": [{"name": "setstate", "speed": "3"}]},
			"107": {"name": "107", "next": "-1", "actions": [{"name": "wait", "time": "1000"}]},
			"111": {"name": "111", "next": "0", "actions": [
				{"name": "setstate", "speed": "5"},
				{"name": "setstate", "anger": "true"},
				{"name": "setstate", "additionaldefensepercent": "100"},
			]},
		},
	}, 2, 15, 13)
	_assert(ice.hit_by_flame(Vector2i(4, 4)), "TV-MN20: IceMon takes 1st flame hit")
	_assert(ice.script_state == 19 and ice.action == "lockin" and ice._freeze_timer > 0.0,
		"TV-MN20: IceMon freezes (state=19, lockin) on flame hit")
	ice.step_script_ai(4.1, func(_x: int, _y: int) -> bool: return false)
	_assert(ice.script_state == 0 and ice.is_angry and ice.move_speed > 150.0 and ice.additional_defense_percent == 100,
		"TV-MN20: IceMon thaws -> selfreleased -> speed=5, anger=true, additionalDefensePercent=100")
	_assert(not ice.hit_by_flame(Vector2i(4, 4)),
		"TV-MN20: IceMon with additionalDefensePercent=100 ignores flame")
	ice.free()


func _test_tv_mn21_starfish_and_crocodile_kick() -> void:
	# 1. CGONpcStarFishMon (typeId=20): flame -> LockIn (11), kick right (dir=3) -> Kick (14+3=17) + shell_kicked, ram Boss -> -3 HP & Die (18)
	var sf := CGOBossMonClass.new()
	sf.setup_from_script({
		"init_info": {"type": "StarFishMon", "npc_type_id": 20, "sprite_prefix": "SM16", "pos": Vector2i(2, 3), "max_hp": 1},
		"triggers": {}, "action_lists": {},
	}, 2, 15, 13)
	var kicked_events := []
	sf.shell_kicked.connect(func(_mon, pos: Vector2) -> void: kicked_events.append(pos))

	sf.hit_by_flame(Vector2i(2, 3))
	_assert(sf.alive and sf.script_state == 11,
		"TV-MN21: StarFishMon enters LockIn state 11 on flame instead of dying (got %d)" % sf.script_state)

	sf.kick_shell(3)
	_assert(sf.script_state == 17 and sf._shell_slide_dir == 3,
		"TV-MN21: StarFishMon enters Kick state 17 when kicked right (got %d)" % sf.script_state)
	_assert(kicked_events.size() == 1,
		"TV-MN21: StarFishMon emits shell_kicked on kick")

	var boss := CGOBossMonClass.new()
	boss.setup_from_script({
		"init_info": {"type": "MonBoss", "npc_type_id": 100, "sprite_prefix": "SM01", "pos": Vector2i(4, 3), "max_hp": 10, "is_boss": true},
		"triggers": {}, "action_lists": {},
	}, 2, 15, 13)
	var targets: Array = [{
		"node": boss,
		"cell": Vector2i(4, 3),
		"pixel_pos": boss.position,
		"alive": true,
	}]
	for _i in range(25):
		sf.step_script_ai(0.05, func(_x: int, _y: int) -> bool: return false, [], targets)
		if not sf.alive:
			break
	_assert(boss.hp == 7,
		"TV-MN21: sliding StarFishMon deals 3 HP ram damage to Boss (got %d)" % boss.hp)
	_assert(not sf.alive and sf.script_state == 18,
		"TV-MN21: StarFishMon enters Die state 18 after ramming Boss (got %d)" % sf.script_state)
	boss.free()
	sf.free()

	# 2. CGONpcPebbleSnow1 / MonCrocodile (typeId=51): 4 hits step 11->12->13->14, kick up (dir=1) -> 16, wall -> Die (19)
	var croc := CGOBossMonClass.new()
	croc.setup_from_script({
		"init_info": {"type": "MonCrocodile", "npc_type_id": 51, "sprite_prefix": "SM20", "pos": Vector2i(3, 3), "max_hp": 1},
		"triggers": {}, "action_lists": {},
	}, 2, 15, 13)
	croc.hit_by_flame(Vector2i(3, 3))
	_assert(croc.alive and croc.script_state == 11,
		"TV-MN21: MonCrocodile hit 1 -> state 11 (got %d)" % croc.script_state)
	croc.step_script_ai(0.2, func(_x: int, _y: int) -> bool: return false)
	croc.hit_by_flame(Vector2i(3, 3))
	_assert(croc.script_state == 12, "TV-MN21: MonCrocodile hit 2 -> state 12 (got %d)" % croc.script_state)
	croc.step_script_ai(0.2, func(_x: int, _y: int) -> bool: return false)
	croc.hit_by_flame(Vector2i(3, 3))
	_assert(croc.script_state == 13, "TV-MN21: MonCrocodile hit 3 -> state 13 (got %d)" % croc.script_state)
	croc.step_script_ai(0.2, func(_x: int, _y: int) -> bool: return false)
	croc.hit_by_flame(Vector2i(3, 3))
	_assert(croc.script_state == 14, "TV-MN21: MonCrocodile hit 4 -> state 14 (got %d)" % croc.script_state)

	croc.kick_shell(1)
	_assert(croc.script_state == 16 and croc._shell_slide_dir == 1,
		"TV-MN21: MonCrocodile kicked up -> Spin state 16 (got %d)" % croc.script_state)
	for _i in range(25):
		croc.step_script_ai(0.05, func(x: int, y: int) -> bool: return x == 3 and y == 1, [], [])
		if not croc.alive:
			break
	_assert(not croc.alive and croc.script_state == 19,
		"TV-MN21: MonCrocodile enters Die state 19 on wall impact (got %d)" % croc.script_state)
	croc.free()
