extends SceneTree
## Headless parity test for Task 21: CPrepareStrategyAIBattle (Mode 16) & CPrepareStrategyCAHero (Mode 32).
## Covers TV-PAI1..TV-PAI5 + CAIBattleInfoMan rank order + CMapSelectAIBattleStrategy + CAHero taunt timers.

const CPrepareStrategyClass = preload("res://scripts/prepare/c_prepare_strategy.gd")
const CPrepareStrategyAIBattleClass = preload("res://scripts/prepare/c_prepare_strategy_ai_battle.gd")
const CPrepareStrategyCAHeroClass = preload("res://scripts/prepare/c_prepare_strategy_ca_hero.gd")

var _pass := 0
var _fail := 0

func _check(cond: bool, msg: String) -> void:
	if cond:
		_pass += 1
		print("[PASS] %s" % msg)
	else:
		_fail += 1
		push_error("[FAIL] %s" % msg)

func _initialize() -> void:
	print("=== Task 21 Headless Test: CPrepareStrategyAIBattle & CPrepareStrategyCAHero ===")

	# TV-PAI1: Factory dispatch for Mode 16 (AIBattle) and Mode 32 (CAHero) + 1P solo start (1, 1)
	var strat_ai: RefCounted = CPrepareStrategyClass.create_for_mode(16, false)
	var strat_hero: RefCounted = CPrepareStrategyClass.create_for_mode(32, false)
	_check(strat_ai.strategy_id == "ai_battle" and strat_ai.component_id == 16, "TV-PAI1: create_for_mode(16) -> CPrepareStrategyAIBattle")
	_check(strat_hero.strategy_id == "ca_hero" and strat_hero.component_id == 32, "TV-PAI1: create_for_mode(32) -> CPrepareStrategyCAHero")
	_check(not strat_ai.requires_multiple_teams(), "TV-PAI1: AIBattle does not require multiple teams")
	_check(not strat_hero.requires_multiple_teams(), "TV-PAI1: CAHero does not require multiple teams")
	var req16: Vector2i = CPrepareStrategyClass.get_min_players_and_teams(0, 16, 0)
	var req32: Vector2i = CPrepareStrategyClass.get_min_players_and_teams(0, 32, 0)
	_check(req16 == Vector2i(1, 1) and req32 == Vector2i(1, 1), "TV-PAI1: Mode 16 & 32 allow 1P solo start (1, 1)")
	var solo_teams: Array[int] = [0]
	var v16: Dictionary = strat_ai.validate_start(solo_teams, true, true, 0, 0)
	var v32: Dictionary = strat_hero.validate_start(solo_teams, true, true, 0, 0)
	_check(bool(v16["ok"]) and bool(v32["ok"]), "TV-PAI1: 1P host passes validate_start in Mode 16 & 32")

	# TV-PAI2: Closed AI slot button sprite override (0x6D37D7)
	for slot_i in range(4, 8):
		var sp_closed: String = strat_ai.get_slot_toggle_sprite(true, slot_i)
		_check(sp_closed == "Prepare/PRE_Bt_Slot-AlBattle_Open", "TV-PAI2: slot %d closed -> PRE_Bt_Slot-AlBattle_Open" % slot_i)
		var sp_open: String = strat_ai.get_slot_toggle_sprite(false, slot_i)
		_check(sp_open == "Prepare/PRE_Bt_Slot-Close", "TV-PAI2: slot %d open -> PRE_Bt_Slot-Close" % slot_i)
	for slot_i in range(2, 4):
		var sp_human: String = strat_ai.get_slot_toggle_sprite(true, slot_i)
		_check(sp_human == "Prepare/PRE_Bt_Slot-Open", "TV-PAI2: human slot %d closed -> PRE_Bt_Slot-Open" % slot_i)

	# TV-PAI3: Per-AI-slot controls layout (0x6D3C11, dword_E3DD68, dword_E3DDA8)
	_check(CPrepareStrategyAIBattleClass.get_ai_slot_controls_layout(3).is_empty(), "TV-PAI3: non-AI slot 3 returns empty layout")
	for slot_i in range(4, 8):
		var col := slot_i - 4
		var lay: Dictionary = CPrepareStrategyAIBattleClass.get_ai_slot_controls_layout(slot_i)
		_check(Vector2(lay["slot_base"]) == Vector2(27 + 106 * col, 239), "TV-PAI3: slot %d base=(%d,239)" % [slot_i, 27 + 106 * col])
		_check(Vector2(lay["lev_up"]) == Vector2(89 + 106 * col, 261), "TV-PAI3: slot %d lev_up=(%d,261)" % [slot_i, 89 + 106 * col])
		_check(Vector2(lay["lev_down"]) == Vector2(89 + 106 * col, 317), "TV-PAI3: slot %d lev_down=(%d,317)" % [slot_i, 89 + 106 * col])
		_check(Vector2(lay["char_sel"]) == Vector2(29 + 106 * col, 361), "TV-PAI3: slot %d char_sel=(%d,361)" % [slot_i, 29 + 106 * col])
		_check(int(lay["lev_up_id"]) == 4000 + slot_i and int(lay["lev_down_id"]) == 4100 + slot_i and int(lay["char_sel_id"]) == 3900 + slot_i, "TV-PAI3: slot %d control IDs exact" % slot_i)

	# TV-PAI4: AI Char Select Popup layout (0x6D33C9 -> 0x6BB9D1)
	var p4_s1: Dictionary = CPrepareStrategyAIBattleClass.get_popup_layout(4, 1)
	var p7_s1: Dictionary = CPrepareStrategyAIBattleClass.get_popup_layout(7, 1)
	var p4_s2: Dictionary = CPrepareStrategyAIBattleClass.get_popup_layout(4, 2)
	var p7_s2: Dictionary = CPrepareStrategyCAHeroClass.get_season2_popup_layout(7)
	_check(str(p4_s1["align"]) == "L" and str(p4_s1["dlg_sprite"]) == "Prepare/AlBattle_DlgSelecChar_L" and Vector2(p4_s1["anchor"]) == Vector2(26, 359), "TV-PAI4: slot 4 Season 1 -> L @ (26, 359)")
	_check(str(p7_s1["align"]) == "R" and str(p7_s1["dlg_sprite"]) == "Prepare/AlBattle_DlgSelecChar_R" and Vector2(p7_s1["anchor"]) == Vector2(294, 359), "TV-PAI4: slot 7 Season 1 -> R @ (294, 359) (-50 shift 0x6BBD02)")
	_check(str(p4_s2["align"]) == "L" and str(p4_s2["dlg_sprite"]) == "Prepare/AIBattleSeason2_DlgSelecChar_L" and Vector2(p4_s2["anchor"]) == Vector2(26, 338), "TV-PAI4: slot 4 Season 2 -> L @ (26, 338)")
	_check(str(p7_s2["align"]) == "R" and str(p7_s2["dlg_sprite"]) == "Prepare/AIBattleSeason2_DlgSelecChar_R" and Vector2(p7_s2["anchor"]) == Vector2(131, 338), "TV-PAI4: slot 7 Season 2 -> R @ (131, 338) (-213 shift 0x6BBD02)")
	_check(str(p4_s2["gage_sprite"]) == "Prepare/AIBattleSeason2_Gage" and str(p4_s2["count_sprite"]) == "Prepare/AIBattleSeason2_Count" and str(p4_s2["lock_sprite"]) == "Etc/Lock_Small_Blue", "TV-PAI4: Season 2 extra widgets match spec")
	_check(Array(p4_s1["char_sprites"]).size() == 4 and Array(p4_s2["char_sprites"]).size() == 12, "TV-PAI4: Season 1 has 4 char sprites, Season 2 has 12 (S1 + Girl01..04 + Boy01..04)")
	_check(Vector2(p4_s1["close_btn_offset"]) == Vector2(21, 109) and Array(p4_s1["char_positions"])[1] == Vector2(74, 9), "TV-PAI4: Season 1 close=(21,109) & Khi Dot (SelChara01)=(74,9) (0x6BADD4)")
	_check(Vector2(p4_s2["close_btn_offset"]) == Vector2(3, 22) and Vector2(p7_s2["close_btn_offset"]) == Vector2(215, 22) and Array(p4_s2["char_positions"])[1] == Vector2(88, 55), "TV-PAI4: Season 2 close=(3,22)/(215,22) & Khi Dot=(88,55) (0x6BADD4)")

	# TV-PAI5: Exact CAIBattleInfoMan level progression [0, 1, 6, 2, 3, 4, 5] & AIBattle_CannotOpenNextLevel
	_check(CPrepareStrategyAIBattleClass.level_to_rank_index(6, false) == 2, "TV-PAI5: standard level 6 maps to rank_index 2")
	_check(CPrepareStrategyAIBattleClass.rank_index_to_level(2, false) == 6, "TV-PAI5: standard rank_index 2 maps to level 6")
	var st1: Dictionary = CPrepareStrategyAIBattleClass.step_ai_level(1, 1, 3, 0, false)
	_check(bool(st1["ok"]) and int(st1["level"]) == 6, "TV-PAI5: step +1 from level 1 -> level 6 (standard order)")
	var st2: Dictionary = CPrepareStrategyAIBattleClass.step_ai_level(6, 1, 3, 0, false)
	_check(bool(st2["ok"]) and int(st2["level"]) == 2, "TV-PAI5: step +1 from level 6 -> level 2 (standard order)")
	var st_cap: Dictionary = CPrepareStrategyAIBattleClass.step_ai_level(3, 1, 3, 0, false)
	_check((not bool(st_cap["ok"])) and int(st_cap["level"]) == 3 and str(st_cap["error"]) == "AIBattle_CannotOpenNextLevel", "TV-PAI5: step +1 at max_unlocked -> AIBattle_CannotOpenNextLevel")
	var st_min: Dictionary = CPrepareStrategyAIBattleClass.step_ai_level(0, -1, 3, 0, false)
	_check((not bool(st_min["ok"])) and int(st_min["level"]) == 0 and str(st_min["error"]) == "", "TV-PAI5: step -1 at min_level clamps cleanly without error")

	# Unlocked AI chars (20..39) + CMapSelectAIBattleStrategy + CAHero taunt timers
	var unlocked: Array[int] = CPrepareStrategyAIBattleClass.get_unlocked_ai_chars(5, {
		20: {"enabled": true, "required_wins": 0},
		21: {"enabled": true, "required_wins": 5},
		22: {"enabled": true, "required_wins": 10},
		23: {"enabled": false, "required_wins": 0},
	})
	_check(unlocked == [20, 21], "sub_97031B: get_unlocked_ai_chars filters by enabled && required_wins <= player_wins")
	_check(CPrepareStrategyAIBattleClass.ai_char_id_to_code(20) == "Character/N01" and CPrepareStrategyAIBattleClass.ai_char_id_to_code(38) == "Character/N19", "AI char_id 20..38 -> Character/N01..N19")
	_check(CPrepareStrategyAIBattleClass.MAP_SELECT_MODE_FILTER == 5, "CMapSelectAIBattleStrategy: mode_filter == 5")
	_check(CPrepareStrategyAIBattleClass.format_ai_record(-1) == "-" and CPrepareStrategyAIBattleClass.format_ai_record(75) == "01:15", "CMapSelectAIBattleStrategy: uncleared='-' and cleared='01:15'")

	# CAHero (0x4226D3 / 0x421A73)
	_check(strat_hero.get_lev_flag_sprite() == "Prepare/AIBattle_Lev_Flag", "CAHero: lev flag sprite == Prepare/AIBattle_Lev_Flag")
	_check(strat_hero.get_slot_toggle_sprite(true, 4) == "Prepare/PRE_Bt_Slot-AlBattle_Open", "CAHero: closed AI slot 4 -> PRE_Bt_Slot-AlBattle_Open")
	_check(strat_hero.get_slot_toggle_sprite(true, 2) == "Prepare/PRE_Bt_Slot-Open", "CAHero: closed human slot 2 -> PRE_Bt_Slot-Open")
	var timers: Array[int] = strat_hero.taunt_timers_ms
	var timers_ok := timers.size() == 20
	for t in timers:
		if t < 10000 or t >= 30000:
			timers_ok = false
			break
	_check(timers_ok, "CAHero: 20 taunt timers all in [10000, 30000) ms")

	# TV-PAI6: 0x6D3571 AI slot open/close lock rules
	var r_close_blk: Dictionary = CPrepareStrategyAIBattleClass.validate_ai_slot_toggle(4, true, true, 1, 1, 0)
	_check(not bool(r_close_blk.get("ok", true)) and str(r_close_blk.get("error", "")) == "AIBattleCannotCloseSlot", "TV-PAI6: closing paired AI slot when human==ai blocked with AIBattleCannotCloseSlot")
	var r_close_ok: Dictionary = CPrepareStrategyAIBattleClass.validate_ai_slot_toggle(4, true, true, 1, 2, 0)
	_check(bool(r_close_ok.get("ok", false)) and str(r_close_ok.get("action", "")) == "close_ai", "TV-PAI6: closing AI slot allowed when ai > human")
	var r_open_blk: Dictionary = CPrepareStrategyAIBattleClass.validate_ai_slot_toggle(5, false, false, 1, 1, 1)
	_check(not bool(r_open_blk.get("ok", true)) and str(r_open_blk.get("error", "")) == "AIBattleCannotOpenSlot", "TV-PAI6: opening AI slot when team_arrange==1 blocked with AIBattleCannotOpenSlot")
	var r_open_ok: Dictionary = CPrepareStrategyAIBattleClass.validate_ai_slot_toggle(5, false, false, 1, 1, 0)
	_check(bool(r_open_ok.get("ok", false)) and str(r_open_ok.get("action", "")) == "open_ai", "TV-PAI6: opening closed AI slot allowed when team_arrange==0")

	print("=== Result: %d PASS, %d FAIL ===" % [_pass, _fail])
	quit(0 if _fail == 0 else 1)
