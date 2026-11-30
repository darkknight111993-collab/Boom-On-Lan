extends SceneTree

## Headless verification for Task 30:
## StageClear Multi-Stage Progression, Offline fxdynmapinfo.json & MapScriptTemplate MonLevel/Difficulty.
## Covers TV-SCP1..TV-SCP5 from docs/migration/specs/stage_clear_progression.md.

const CDynamicMapManClass = preload("res://scripts/modes/c_dynamic_map_man.gd")
const CMonsterComponentClass = preload("res://scripts/modes/c_monster_component.gd")
const CStageClearScriptClass = preload("res://scripts/modes/c_stage_clear_script.gd")
const CGameStageControllerClass = preload("res://scripts/modes/c_game_stage_controller.gd")
const CGOGlyphClass = preload("res://scripts/objects/cgo_glyph.gd")

var _failures: int = 0

func _assert(cond: bool, msg: String) -> void:
	if cond:
		print("  [PASS] " + msg)
	else:
		_failures += 1
		printerr("  [FAIL] " + msg)

class MockBomber:
	extends Node
	var alive: bool = true
	var in_bubble: bool = false
	var team_id: int = 0
	var mount = null
	var action: String = "idle"
	func rescue() -> void:
		in_bubble = false
	func destroy_mount() -> void:
		mount = null
	func cheer() -> void:
		action = "cheer"
	func _update_visuals() -> void:
		pass

func _init() -> void:
	print("[TEST] Running Task 30 StageClear Progression tests (TV-SCP1..TV-SCP5)...")
	_test_tv_scp1_dynmap_catalog()
	_test_tv_scp2_multistage_progression()
	_test_tv_scp3_stage_change_effects()
	_test_tv_scp4_template_monlevel_difficulty()
	_test_tv_scp5_no_influence_game_end()
	_test_tv_scp6_stage_clear_glyph_layout()
	if _failures > 0:
		printerr("[TEST] FAILED with %d failure(s)." % _failures)
		quit(1)
	else:
		print("[TEST] ALL TASK 30 STAGECLEAR PROGRESSION TESTS PASSED!")
		quit(0)

func _test_tv_scp1_dynmap_catalog() -> void:
	var dm := CDynamicMapManClass.new()
	_assert(dm.get_map_group_id("MonGolem01") == 108, "TV-SCP1: MonGolem01 group_id == 108")
	_assert(int(dm.get_map_meta("MonGolem01").get("category_type", -1)) == 6, "TV-SCP1: MonGolem01 category_type == 6")
	_assert(dm.get_stage_index("MonGolem01") == 0, "TV-SCP1: MonGolem01 stage_index == 0")
	_assert(dm.get_next_stage("MonGolem01") == "MonGolem02", "TV-SCP1: MonGolem01 -> MonGolem02")
	_assert(dm.get_next_stage("MonGolem02") == "MonGolem03", "TV-SCP1: MonGolem02 -> MonGolem03")
	_assert(dm.get_next_stage("MonGolem03") == "", "TV-SCP1: MonGolem03 is final stage")
	_assert(dm.get_stage_sequence("MonGolem02") == ["MonGolem01", "MonGolem02", "MonGolem03"], "TV-SCP1: MonGolem02 resolves full 3-stage sequence")
	_assert(dm.get_next_stage("Monster01") == "Monster02", "TV-SCP1: Monster01 -> Monster02")
	_assert(dm.get_next_stage("MonS2Sand01") == "MonS2Sand01Boss", "TV-SCP1: MonS2Sand01 -> MonS2Sand01Boss")
	_assert(bool(dm.get_map_meta("MonBeginnerRandom").get("is_random", false)), "TV-SCP1: MonBeginnerRandom is_random == true")
	_assert(bool(dm.get_map_meta("MonEasyRandom").get("is_random", false)), "TV-SCP1: MonEasyRandom is_random == true")

func _test_tv_scp2_multistage_progression() -> void:
	var comp := CMonsterComponentClass.new(14)
	comp.configure_stage_progression(0, "MonGolem02")
	_assert(comp.has_next_stage() and not comp.is_final_stage, "TV-SCP2: Stage 0 has_next_stage == true")
	var p1 := MockBomber.new()
	comp.is_stage_cleared = true
	var ctrl := CGameStageControllerClass.new()
	ctrl.start_match(120, 40)
	var out1 := ctrl.evaluate_match_end(comp, [p1], 0, false)
	_assert(bool(out1.get("ended", false)) and str(out1.get("reason", "")) == "next_stage", "TV-SCP2: Intermediate stage clear emits reason == 'next_stage'")

	var comp_final := CMonsterComponentClass.new(14)
	comp_final.configure_stage_progression(2, "")
	_assert(not comp_final.has_next_stage() and comp_final.is_final_stage, "TV-SCP2: Final stage has_next_stage == false")
	comp_final.is_stage_cleared = true
	var ctrl2 := CGameStageControllerClass.new()
	ctrl2.start_match(120, 40)
	var out2 := ctrl2.evaluate_match_end(comp_final, [p1], 0, false)
	_assert(bool(out2.get("ended", false)) and str(out2.get("reason", "")) == "stage_clear", "TV-SCP2: Final stage clear emits reason == 'stage_clear'")

	# Loss on intermediate stage still ends match as loss (not next_stage)
	var comp_loss := CMonsterComponentClass.new(14)
	comp_loss.configure_stage_progression(0, "MonGolem02")
	var p_dead := MockBomber.new()
	p_dead.alive = false
	var ctrl3 := CGameStageControllerClass.new()
	ctrl3.start_match(120, 40)
	var out3 := ctrl3.evaluate_match_end(comp_loss, [p_dead], 0, false)
	_assert(bool(out3.get("ended", false)) and str(out3.get("reason", "")) == "all_players_dead", "TV-SCP2: All players dead on intermediate stage returns 'all_players_dead'")
	p1.free()
	p_dead.free()

func _test_tv_scp3_stage_change_effects() -> void:
	var dm := CDynamicMapManClass.new()
	var expected := {
		108: "Effect/StageChangeMonGolem",
		118: "Effect/StageChangeMonster",
		124: "Effect/StageChangeSeaChamp",
		146: "Effect/StageChangeMonSnowBear",
		248: "Effect/StageChangeMonSeal",
		249: "Effect/StageChangeMonBig",
		251: "Effect/StageChangeMonTurtle",
		252: "Effect/StageChangeMonPen",
		253: "Effect/StageChangeMonRobot",
	}
	for gid: int in expected.keys():
		var got: String = dm.get_stage_change_effect(gid)
		_assert(got == expected[gid], "TV-SCP3: group_id %d -> %s" % [gid, expected[gid]])

func _test_tv_scp4_template_monlevel_difficulty() -> void:
	var xml := """<mapscript><StageClearScript><ScriptObjects>
		<ScriptObjectTemplate monInfo="MapScriptTemplate/MonInfo_00_MonGolem_00" monAction="MapScriptTemplate/MonAction_00_MonGolem_00">
			<OverrideInitInfo pos="7,3" />
		</ScriptObjectTemplate>
	</ScriptObjects></StageClearScript></mapscript>"""
	var sc := CStageClearScriptClass.new()
	_assert(sc.parse_xml(xml, 2, 1), "TV-SCP4: parse_xml(mon_level=2, difficulty=1) succeeds")
	_assert(sc.objects.size() == 1, "TV-SCP4: parsed 1 template object")
	var info: Dictionary = sc.objects[0].get("init_info", {})
	_assert(int(info.get("max_hp", 0)) == 7000, "TV-SCP4: MonLevel=2 Difficulty=1 max_hp == 7000 (got %d)" % int(info.get("max_hp", 0)))
	_assert(int(info.get("anger_hp", 0)) == 1750, "TV-SCP4: MonLevel=2 Difficulty=1 anger_hp == 1750 (got %d)" % int(info.get("anger_hp", 0)))
	_assert(int(info.get("damage", 0)) == 162, "TV-SCP4: MonLevel=2 Difficulty=1 damage == 162 (got %d)" % int(info.get("damage", 0)))
	_assert(info.get("pos", Vector2i.ZERO) == Vector2i(7, 3), "TV-SCP4: map OverrideInitInfo pos=(7,3) wins over template")

func _test_tv_scp5_no_influence_game_end() -> void:
	var xml := """<mapscript><StageClearScript><ScriptObjects>
		<ScriptObject><InitInfo type="minigolem" pos="1,1" fromStart="true" noinfluencegameend="true" life="Max=1" /></ScriptObject>
		<ScriptObject><InitInfo type="basicMon" pos="5,5" fromStart="true" life="Max=1" /></ScriptObject>
	</ScriptObjects></StageClearScript></mapscript>"""
	var comp := CMonsterComponentClass.new(14)
	_assert(comp.load_script_xml(xml), "TV-SCP5: load_script_xml succeeds")
	var spawned: Array = comp.spawn_start_monsters(Callable())
	_assert(spawned.size() == 2, "TV-SCP5: spawned 2 monsters")
	_assert(bool(spawned[0].no_influence_game_end) == true, "TV-SCP5: monster 0 has no_influence_game_end == true")
	_assert(bool(spawned[1].no_influence_game_end) == false, "TV-SCP5: monster 1 has no_influence_game_end == false")
	_assert(comp.get_alive_count() == 1, "TV-SCP5: get_alive_count ignores noinfluencegameend monster (== 1)")
	spawned[1].alive = false
	comp.on_monster_died(spawned[1])
	_assert(comp.is_stage_cleared == true, "TV-SCP5: killing required monster triggers is_stage_cleared even while noinfluencegameend monster is alive")
	for m in spawned:
		m.free()

func _test_tv_scp6_stage_clear_glyph_layout() -> void:
	# Exact 12-sprite CGOStageClearGlyph layout (0x5875BF / 0x58772A)
	var layout: Array[Dictionary] = CGOGlyphClass.get_stage_clear_layout(2)
	_assert(layout.size() == 12, "TV-SCP6: CGOStageClearGlyph has 12 sprites")
	_assert(str(layout[0]["sprite"]) == "StageClear/StageEnd" and layout[0]["pos"] == Vector2(241.0, 32.0), "TV-SCP6: StageEnd[0] @ (241, 32)")
	_assert(str(layout[3]["sprite"]) == "StageClear/StageNumberEnd" and int(layout[3]["frame"]) == 2 and layout[3]["pos"] == Vector2(388.0, 32.0), "TV-SCP6: StageNumberEnd[2] @ (388, 32)")
	_assert(str(layout[4]["sprite"]) == "StageClear/Clear" and layout[4]["pos"] == Vector2(125.0, 87.0), "TV-SCP6: Clear[0] @ (125, 87)")
	_assert(str(layout[11]["sprite"]) == "StageClear/Clear" and layout[11]["pos"] == Vector2(475.0, 87.0), "TV-SCP6: Clear[7] @ (475, 87)")
	var g := CGOGlyphClass.create_stage_clear_glyph(1)
	_assert(g.glyph_type == CGOGlyphClass.GlyphType.STAGE_CLEAR and g.stage_index == 1, "TV-SCP6: create_stage_clear_glyph(1) sets STAGE_CLEAR & stage_index=1")
	g.free()
