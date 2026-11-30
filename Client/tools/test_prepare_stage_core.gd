extends SceneTree
## Headless verification for Task 19 (CPrepareStage + CPrepareStrategyDefault)
## and Task 20 (CPrepareStrategyStageClear — Monster / StageClear & Zzolman).

const CPrepareStrategyClass = preload("res://scripts/prepare/c_prepare_strategy.gd")
const CPrepareStrategyDefaultClass = preload("res://scripts/prepare/c_prepare_strategy_default.gd")
const CPrepareStrategyStageClearClass = preload("res://scripts/prepare/c_prepare_strategy_stage_clear.gd")
const CursorManagerClass = preload("res://scripts/cursor_manager.gd")
const CGameSlotClass = preload("res://scripts/ui/c_game_slot.gd")

var _failed := 0

func _check(cond: bool, msg: String) -> void:
	if cond:
		print("[PASS] %s" % msg)
	else:
		printerr("[FAIL] %s" % msg)
		_failed += 1

func _init() -> void:
	# TV-PR1: Factory dispatch (sub_6C0E47)
	var s_def := CPrepareStrategyClass.create_for_mode(0)
	_check(s_def is CPrepareStrategyDefaultClass and s_def.strategy_id == "default", "TV-PR1: mode 0 -> CPrepareStrategyDefault")
	var s_sc := CPrepareStrategyClass.create_for_mode(14)
	_check(s_sc is CPrepareStrategyStageClearClass and s_sc.strategy_id == "stage_clear", "TV-PR1: mode 14 -> CPrepareStrategyStageClear")
	var s_zz := CPrepareStrategyClass.create_for_mode(19)
	_check(s_zz is CPrepareStrategyStageClearClass, "TV-PR1: mode 19 -> CPrepareStrategyStageClear")
	_check(CPrepareStrategyClass.create_for_mode(15).strategy_id == "tutorial", "TV-PR1: mode 15 -> tutorial")
	_check(CPrepareStrategyClass.create_for_mode(16).strategy_id == "ai_battle", "TV-PR1: mode 16 -> ai_battle")
	_check(CPrepareStrategyClass.create_for_mode(32).strategy_id == "ca_hero", "TV-PR1: mode 32 -> ca_hero")
	_check(CPrepareStrategyClass.create_for_mode(17).strategy_id == "rpg", "TV-PR1: mode 17 -> rpg")
	_check(CPrepareStrategyClass.create_for_mode(18).strategy_id == "super_fighter", "TV-PR1: mode 18 -> super_fighter")
	_check(CPrepareStrategyClass.create_for_mode(0, true).strategy_id == "bonus_map", "TV-PR1: bonus_map override")

	# TV-PR2: Background resolution (sub_6C3C22)
	_check(CPrepareStrategyClass.resolve_background(0, "normal") == "Prepare/CAStage_1", "TV-PR2: Default -> CAStage_1")
	_check(CPrepareStrategyClass.resolve_background(0, "ladder") == "Prepare/CAStageLadder_1", "TV-PR2: Ladder -> CAStageLadder_1")
	_check(CPrepareStrategyClass.resolve_background(0, "square") == "Prepare/CAStageSquare_1", "TV-PR2: Square -> CAStageSquare_1")
	_check(CPrepareStrategyClass.resolve_background(14, "normal") == "Prepare/CAStageMonster_1", "TV-PR2: Mode 14 -> CAStageMonster_1")
	_check(CPrepareStrategyClass.resolve_background(19, "normal") == "Prepare/CAStageMonster_1", "TV-PR2: Mode 19 -> CAStageMonster_1")
	_check(CPrepareStrategyClass.resolve_background(17, "normal") == "RPG/CAStagePrepare", "TV-PR2: Mode 17 -> RPG/CAStagePrepare")

	# TV-PR3: Host/Guest primary button & Slot Open/Close (sub_6C36C7)
	_check(s_def.get_primary_button_sprite(true) == "Prepare/PRE_Bt_Start", "TV-PR3: Host -> PRE_Bt_Start")
	_check(s_def.get_primary_button_sprite(false) == "Prepare/PRE_Bt_Ready", "TV-PR3: Guest -> PRE_Bt_Ready")
	_check(s_def.get_slot_toggle_sprite(true) == "Prepare/PRE_Bt_Slot-Open", "TV-PR3: Closed slot -> PRE_Bt_Slot-Open")
	_check(s_def.get_slot_toggle_sprite(false) == "Prepare/PRE_Bt_Slot-Close", "TV-PR3: Open slot -> PRE_Bt_Slot-Close")

	# TV-PR4: Team picker modes & exact dword_E3D5A0 / dword_E3D620 coordinates
	_check(s_def.get_team_picker_mode(0) == "basic8", "TV-PR4: Free arrange -> basic8")
	_check(s_def.get_team_picker_mode(1) == "team4", "TV-PR4: Team arrange -> team4")
	_check(CPrepareStrategyClass.get_basic8_team_pos(0) == Vector2(486, 280), "TV-PR4: Basic8[0] == (486,280)")
	_check(CPrepareStrategyClass.get_basic8_team_pos(7) == Vector2(738, 280), "TV-PR4: Basic8[7] == (738,280) (step +36)")
	_check(CPrepareStrategyClass.get_team4_pos(3) == Vector2(702, 280), "TV-PR4: Team4[3] == (702,280) (step +72)")
	var s_cl := CPrepareStrategyClass.create_for_mode(8)
	_check(s_cl.get_team_picker_mode(0) == "clover2", "TV-PR4: Clover (8) -> clover2")

	# TV-PR5 & TV-PSC1..3: Start validation (0x988F2D exact min_players/min_teams)
	_check(CPrepareStrategyClass.get_min_players_and_teams(0, 0, 0) == Vector2i(2, 2), "TV-PR5: Classic Free -> (2,2)")
	_check(CPrepareStrategyClass.get_min_players_and_teams(0, 0, 2) == Vector2i(2, 1), "TV-PR5: Classic Auto-Team -> (2,1)")
	_check(CPrepareStrategyClass.get_min_players_and_teams(0, 14, 0) == Vector2i(1, 1), "TV-PSC2: Mode 14 -> (1,1)")
	_check(CPrepareStrategyClass.get_min_players_and_teams(137, 0, 0) == Vector2i(2, 1), "TV-PR5: group_id 137 -> (2,1)")
	var pvp_same: Dictionary = s_def.validate_start([0, 0] as Array[int], true, true)
	_check(not bool(pvp_same.ok), "TV-PR5: PvP Free blocks start when all players on same team")
	var pvp_auto: Dictionary = s_def.validate_start([0, 0] as Array[int], true, true, 0, 2)
	_check(bool(pvp_auto.ok), "TV-PR5: PvP Auto-Team allows 2 players on same team")
	var pvp_diff: Dictionary = s_def.validate_start([0, 5] as Array[int], true, true)
	_check(bool(pvp_diff.ok), "TV-PR5: PvP allows start with >= 2 teams")
	var pve_solo: Dictionary = s_sc.validate_start([0] as Array[int], true, true)
	_check(bool(pve_solo.ok), "TV-PSC2: StageClear/Monster allows 1P solo start")
	var pve_coop: Dictionary = s_sc.validate_start([0, 0, 0] as Array[int], true, true)
	_check(bool(pve_coop.ok), "TV-PSC2: StageClear/Monster allows Co-op same-team start")
	_check(s_sc.get_team_picker_mode(0) == "none", "TV-PSC3: StageClear hides PvP team picker")
	_check(s_sc.get_max_slots() == 4, "TV-PSC3: StageClear caps max slots to 4")

	# TV-PR6: Tutorial map select + PRE_NewMapTooltip table (0xC0193F) + StageClear Event Widget (0x6D5B3A / 0x6C3557 / 0x64C1B9)
	_check(not CPrepareStrategyClass.create_for_mode(15).allows_map_select(), "TV-PR6: Tutorial disables map select")
	_check(CPrepareStrategyClass.get_new_map_tooltip_sprite(1) == "Prepare/PRE_NewMapTooltip", "TV-PR6: Tooltip 1")
	_check(CPrepareStrategyClass.get_new_map_tooltip_sprite(5) == "Prepare/PRE_NewMapTooltipMonGolem", "TV-PR6: Tooltip 5")
	_check(CPrepareStrategyClass.get_new_map_tooltip_sprite(7) == "Prepare/PRE_NewMapTooltipMonGolemRun", "TV-PR6: Tooltip 7")
	_check(CPrepareStrategyClass.get_min_players_and_teams(89, 0, 0) == Vector2i(1, 1), "TV-PSC2: sub_988AA8 group 89 -> (1,1)")
	_check(CPrepareStrategyClass.get_min_players_and_teams(98, 0, 0) == Vector2i(1, 1), "TV-PSC2: sub_988AA8 group 98 -> (1,1)")
	var ev_golem: Dictionary = CPrepareStrategyStageClearClass.resolve_event_widget(247)
	_check(str(ev_golem.get("kind", "")) == "event_golem" and int(ev_golem.get("button_id", 0)) == 3900, "TV-PSC4: group 247 -> EventGolem btn 3900")
	var ev_ant: Dictionary = CPrepareStrategyStageClearClass.resolve_event_widget(244)
	_check(str(ev_ant.get("kind", "")) == "antarctic" and int(ev_ant.get("button_id", 0)) == 3901, "TV-PSC4: group 244 -> Antarctic btn 3901")
	_check(CPrepareStrategyStageClearClass.resolve_event_widget(109).is_empty(), "TV-PSC4: group 109 -> no event widget")
	var g2p: Dictionary = CPrepareStrategyStageClearClass.can_select_event_map(247, 2)
	_check(not bool(g2p.ok) and str(g2p.error) == "2PCannotEnterGolemRun", "TV-PSC5: group 247 blocks 2P")
	_check(CPrepareStrategyStageClearClass.format_clear_time(-1) == "-", "TV-PSC6: uncleared map -> '-'")
	_check(CPrepareStrategyStageClearClass.format_clear_time(125) == "02:05", "TV-PSC6: 125s -> '02:05'")

	# TV-CUR1..TV-CUR4: CCursor (0xA81733 / 0xA816FF / 0xA81689 / 0xA8180A / 0xA707F2)
	_check(CursorManagerClass.resolve_sprite_path(0) == "Etc/Cursor" and CursorManagerClass.resolve_frame(0, 0) == 1, "TV-CUR1: Normal idle -> Etc/Cursor frame 1")
	_check(CursorManagerClass.resolve_frame(0, 1) == 0 and CursorManagerClass.resolve_frame(0, 0) == 1, "TV-CUR2: Normal pressed -> frame 0, release -> frame 1")
	_check(CursorManagerClass.resolve_sprite_path(1) == "Etc/Cursor_Img_Resize"
		and CursorManagerClass.resolve_frame(1, 0) == 0
		and CursorManagerClass.resolve_frame(2, 0) == 3
		and CursorManagerClass.resolve_frame(3, 0) == 1
		and CursorManagerClass.resolve_frame(4, 0) == 2, "TV-CUR3: Resize types 1..4 -> frames [0,3,1,2]")
	_check(CursorManagerClass.should_show_cursor(true, true, 999, false)
		and not CursorManagerClass.should_show_cursor(true, true, 1000, false)
		and CursorManagerClass.should_show_cursor(true, true, 5000, true)
		and not CursorManagerClass.should_show_cursor(false, false, 0, false), "TV-CUR4: 1000ms auto-hide + modal suspend")

	# TV-PR6 (Fonts): VN BMFont pairs load cleanly at native 12px size with 0px width drift
	var sample_vn := "Tiếng Việt - Phòng chờ 123"
	for stem in ["cxuni", "cxunibold", "cxunigulim", "cxunigulimbold"]:
		var fn: Font = load("res://fonts/%s.fnt" % stem)
		var fo: Font = load("res://fonts/%s_outline.fnt" % stem)
		var sz_n := fn.get_string_size(sample_vn, HORIZONTAL_ALIGNMENT_LEFT, -1, 12) if fn else Vector2.ZERO
		var sz_o := fo.get_string_size(sample_vn, HORIZONTAL_ALIGNMENT_LEFT, -1, 12) if fo else Vector2.ONE
		_check(fn != null and fo != null and sz_n == sz_o and sz_n.x > 0.0, "TV-PR6: Font %s + outline 0px drift (%s)" % [stem, sz_n])

	# TV-PR7: Room Header PRE_Img icons (0x6C1B9E -> 0x6C1E34 / 0x6C1E88)
	_check(CPrepareStrategyClass.get_header_mode_icon_frame(0) == 18
		and CPrepareStrategyClass.get_header_mode_icon_frame(10) == 20
		and CPrepareStrategyClass.get_header_mode_icon_frame(11) == 21
		and CPrepareStrategyClass.get_header_mode_icon_frame(12) == 19
		and CPrepareStrategyClass.get_header_mode_icon_frame(13) == 22
		and CPrepareStrategyClass.get_header_mode_icon_frame(16) == 23
		and CPrepareStrategyClass.get_header_mode_icon_frame(18) == 24, "TV-PR7: Header mode icon frames exact (0x6C1E34)")
	_check(CPrepareStrategyClass.get_header_arrange_icon_frame(0) == 14
		and CPrepareStrategyClass.get_header_arrange_icon_frame(1) == 13
		and CPrepareStrategyClass.get_header_arrange_icon_frame(2) == 25, "TV-PR7: Header arrange icon frames exact (0x6C1E88)")

	# TV-GS1..TV-GS4: Shared CGameSlot geometry (0x64FFFE / 0x64FC0B / 0x6CF82B)
	var g_pvp: Array[Vector2] = CGameSlotClass.get_prepare_slot_positions(0)
	_check(g_pvp.size() == 8 and g_pvp[0] == Vector2(27, 94) and g_pvp[3] == Vector2(345, 94)
		and g_pvp[4] == Vector2(27, 239) and g_pvp[7] == Vector2(345, 239), "TV-GS1: Default 8-slot grid exact (row0=94, row1=239)")
	var g_sc: Array[Vector2] = CGameSlotClass.get_prepare_slot_positions(14)
	_check(g_sc.size() == 4 and g_sc[0] == Vector2(27, 113) and g_sc[3] == Vector2(345, 113), "TV-GS2: StageClear 4-slot grid exact (y=113)")
	var g_3s: Array[Vector2] = CGameSlotClass.get_prepare_slot_positions(0, true)
	_check(g_3s.size() == 3 and g_3s[0] == Vector2(54, 113) and g_3s[2] == Vector2(318, 113), "TV-GS2: 3-slot Special grid exact (step +132)")
	_check(CGameSlotClass.get_character_foot_offset(false) == Vector2(29, 85)
		and CGameSlotClass.get_character_foot_offset(true) == Vector2(12, 94), "TV-GS3: Character foot anchor solo (+29,+85) vs 2P (+12,+94)")
	_check(CGameSlotClass.get_badge_offset(false) == Vector2(2, 122)
		and CGameSlotClass.get_badge_offset(true) == Vector2(2, 151)
		and CGameSlotClass.get_nick_rect_offset() == Rect2(6, 107, 86, 18), "TV-GS4: Badge (+2,+122/+151) & Nick (6,107,86x18) exact")

	if _failed > 0:
		printerr("TOTAL FAILED: %d" % _failed)
		quit(1)
	else:
		print("ALL PREPARE STAGE & STAGECLEAR STRATEGY TESTS PASSED")
		quit(0)
