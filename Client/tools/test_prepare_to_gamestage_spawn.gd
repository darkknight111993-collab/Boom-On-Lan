extends SceneTree
## Headless verification for Task 25: Prepare -> GameStage Per-Mode Roster, Spawn & AI Handoff.
## Covers TV-SP1..TV-SP5, exact CAIBattleAbility table (0x7883DA), ramp formula (0x789105),
## CGameStage::SetupComponents group overrides (0x70C092), and StageClear AI exclusion (0x6eb81c).

const CComponentAddOnAIClass = preload("res://scripts/modes/c_component_addon_ai.gd")

var _pass := 0
var _fail := 0

func _check(cond: bool, msg: String) -> void:
	if cond:
		_pass += 1
		print("[PASS] %s" % msg)
	else:
		_fail += 1
		printerr("[FAIL] %s" % msg)

func _initialize() -> void:
	print("=== Task 25 Headless Test: Prepare -> GameStage Spawn & CComponentAddOnAI ===")

	# TV-SP4: CGameStage::SetupComponents group_id overrides (0x70C092)
	_check(CComponentAddOnAIClass.resolve_effective_mode_id(0, 109) == 18, "TV-SP4: group 109 -> SuperFighter (18)")
	_check(CComponentAddOnAIClass.resolve_effective_mode_id(0, 112) == 21, "TV-SP4: group 112 -> SuperFighter2 (21)")
	_check(CComponentAddOnAIClass.resolve_effective_mode_id(0, 123) == 26, "TV-SP4: group 123 -> FighterOfLegend (26)")
	_check(CComponentAddOnAIClass.resolve_effective_mode_id(0, 137) == 27, "TV-SP4: group 137 -> IamBoss (27)")
	_check(CComponentAddOnAIClass.resolve_effective_mode_id(0, 114) == 23, "TV-SP4: group 114 -> ConfusedFight (23)")
	_check(CComponentAddOnAIClass.resolve_effective_mode_id(0, 118) == 14, "TV-SP4: group 118 -> StageClear (14)")
	_check(CComponentAddOnAIClass.resolve_effective_mode_id(0, 95) == 14, "TV-SP4: group 95 -> StageClear (14)")
	_check(CComponentAddOnAIClass.resolve_effective_mode_id(0, 96) == 20, "TV-SP4: group 96 -> SnowBall (20)")
	_check(CComponentAddOnAIClass.is_ai_char_excluded_for_group(95, 20) and not CComponentAddOnAIClass.is_ai_char_excluded_for_group(95, 0), "TV-SP4: group 95 excludes AI char_id 20..39 (0x6eb81c)")

	# TV-SP5: Exact CAIBattleAbility table (0x7883DA) & ramp formula (0x789105)
	_check(CComponentAddOnAIClass.AI_STARTUP_DELAY_TICKS == 76, "TV-SP5: AI startup delay == 76 ticks (0x4C)")
	var d0 := CComponentAddOnAIClass.get_think_delay_ticks(0, 0)
	var d6 := CComponentAddOnAIClass.get_think_delay_ticks(6, 0)
	var d2 := CComponentAddOnAIClass.get_think_delay_ticks(2, 0)
	var d3 := CComponentAddOnAIClass.get_think_delay_ticks(3, 0)
	var d4 := CComponentAddOnAIClass.get_think_delay_ticks(4, 0)
	_check(d0 == 5 and d6 == 4 and d2 == 3 and d3 == 2 and d4 == 0, "TV-SP5: think delay decreases along [0,6,2,3,4] -> [5,4,3,2,0]")
	_check(CComponentAddOnAIClass.get_aggression_pct(6) == 20 and CComponentAddOnAIClass.get_aggression_pct(2) == 50 and CComponentAddOnAIClass.get_aggression_pct(3) == 85 and CComponentAddOnAIClass.get_aggression_pct(4) == 100, "TV-SP5: aggression pct matches 0x7883DA [20,50,85,100]")
	_check(CComponentAddOnAIClass.get_item_use_pct(2) == 0 and CComponentAddOnAIClass.get_item_use_pct(3) == 50 and CComponentAddOnAIClass.get_item_use_pct(4) == 100, "TV-SP5: item use pct matches 0x7883DA [0,50,100]")
	var ramp_mid := CComponentAddOnAIClass.eval_ability_ramp([12, 8, 60], 1000) # 30s of 60s -> t=0.5 -> 10.0
	_check(is_equal_approx(ramp_mid, 10.0), "TV-SP5: ability ramp at t=0.5 interpolates 12->8 == 10.0 (0x789105)")

	# Live map_view spawn tests (TV-SP1, TV-SP2, TV-SP3)
	var sess: Node = root.get_node("Session")
	var mv_scene: PackedScene = load("res://scenes/map_view.tscn")

	# TV-SP1: Classic (Mode 0) with P1 + 3 configured bots in slots 2, 3, 5 -> 4 players, 0 phantom Bot Bazzi
	sess.selected_component_id = 0
	sess.selected_map = "Camp08"
	sess.is_2p = false
	sess.team_color_idx = 0
	var slots1: Array[Dictionary] = [
		{}, {},
		{"char": "Character/N01", "nick": "BotA", "team_color_idx": 1, "is_bot": true},
		{"char": "Character/N02", "nick": "BotB", "team_color_idx": 2, "is_bot": true},
		{},
		{"char": "Character/N03", "nick": "BotC", "team_color_idx": 3, "is_bot": true},
		{}, {},
	]
	sess.room_slot_cosmetics = slots1
	var mv1: Node = mv_scene.instantiate()
	mv1.embedded = true
	mv1.initial_map = "Camp08"
	root.add_child(mv1)
	await process_frame
	await process_frame
	_check(mv1._players.size() == 4, "TV-SP1: Classic spawns 4 players (P1 + slots 2,3,5, no phantom Bot Bazzi)")
	_check(mv1._players[1].player_name == "BotA" and mv1._players[2].player_name == "BotB" and mv1._players[3].player_name == "BotC", "TV-SP1: Exact slot nicknames preserved")
	mv1.queue_free()

	# TV-SP2: Monster/StageClear (Mode 14, MonBig01) 1P solo -> ONLY P1 + BossTurtle, timer == 120s
	sess.selected_component_id = 14
	sess.selected_map = "MonBig01"
	sess.is_2p = false
	var slots2: Array[Dictionary] = [{}, {}, {}, {}, {}, {}, {}, {}]
	sess.room_slot_cosmetics = slots2
	var mv2: Node = mv_scene.instantiate()
	mv2.embedded = true
	mv2.initial_map = "MonBig01"
	root.add_child(mv2)
	await process_frame
	await process_frame
	_check(mv2._players.size() == 1, "TV-SP2: Monster 1P solo spawns ONLY Player 1 (no forced Bot Bazzi)")
	_check(mv2._monsters.size() >= 1, "TV-SP2: MonBig01 spawns script_xml BossTurtle")
	_check(mv2._match_seconds_left == 120, "TV-SP2: MonBig01 match timer == 120s from play_time_ms=120000")
	mv2.queue_free()

	# TV-SP3: AI Battle (Mode 16) with P1 + AI bots in slots 4, 5 (ai_level 0, 6)
	sess.selected_component_id = 16
	sess.selected_map = "Camp08"
	sess.is_2p = false
	sess.team_color_idx = 0
	var slots3: Array[Dictionary] = [
		{}, {}, {}, {},
		{"char": "Character/N01", "nick": "AI 1", "team_color_idx": 0, "is_bot": true, "ai_level": 0, "ai_char_id": 20},
		{"char": "Character/N02", "nick": "AI 2", "team_color_idx": 5, "is_bot": true, "ai_level": 6, "ai_char_id": 21},
		{}, {},
	]
	sess.room_slot_cosmetics = slots3
	var mv3: Node = mv_scene.instantiate()
	mv3.embedded = true
	mv3.initial_map = "Camp08"
	root.add_child(mv3)
	await process_frame
	await process_frame
	_check(mv3._players.size() == 3, "TV-SP3: AI Battle spawns P1 + 2 AI bots from slots 4..5")
	_check(mv3._players[1].team_id != sess.team_color_idx and mv3._players[2].team_id == 5, "TV-SP3: AI slots 4..5 placed on opposing team(s)")
	_check(int(mv3._players[1].get_meta("ai_level", -1)) == 0 and int(mv3._players[2].get_meta("ai_level", -1)) == 6, "TV-SP3: ai_level metadata persisted to spawned AI bombers")
	_check(int(mv3._players[1].get_meta("ai_startup_ticks", 0)) <= 76 and int(mv3._players[1].get_meta("ai_startup_ticks", 0)) >= 70, "TV-SP3: AI Battle bots start with 76-tick startup delay")

	# TV-SP6: _update_bot honors ai_level think_delay_ticks and item_use_pct (0% Lv0 vs 100% Lv4)
	var b_lv0: Node = mv3._players[1]
	var b_lv4: Node = mv3._players[2]
	b_lv4.set_meta("ai_level", 4)
	b_lv0.start_ticks = 0
	b_lv4.start_ticks = 0
	b_lv0.set_meta("ai_startup_ticks", 0)
	b_lv4.set_meta("ai_startup_ticks", 0)
	b_lv0.ai_timer = 0.0
	b_lv4.ai_timer = 0.0
	b_lv0.bot_target_cell = Vector2i(-1, -1)
	b_lv4.bot_target_cell = Vector2i(-1, -1)
	# Align both bots with P1 so dart check would trigger if item_use_pct allows
	var p1_c: Vector2i = mv3._players[0].cell
	b_lv0.cell = Vector2i(p1_c.x, p1_c.y + 2)
	b_lv0.position = mv3.get_cell_anchor(b_lv0.cell.x, b_lv0.cell.y)
	b_lv4.cell = Vector2i(p1_c.x, p1_c.y + 3)
	b_lv4.position = mv3.get_cell_anchor(b_lv4.cell.x, b_lv4.cell.y)
	b_lv0.dart_count = 1
	b_lv4.dart_count = 1
	b_lv0.active_bombs = 10
	b_lv4.active_bombs = 10
	mv3._update_bot(b_lv0, 0.03)
	mv3._update_bot(b_lv4, 0.03)
	_check(absf(b_lv0.ai_timer - 0.18) < 0.01, "TV-SP6: Lv0 think_delay=5 -> ai_timer ~= 0.18s (got %.3f)" % b_lv0.ai_timer)
	_check(absf(b_lv4.ai_timer - 0.03) < 0.01, "TV-SP6: Lv4 think_delay=0 -> ai_timer ~= 0.03s (got %.3f)" % b_lv4.ai_timer)
	_check(b_lv0.dart_count == 1, "TV-SP6: Lv0 item_use_pct=0% does not fire dart")
	_check(b_lv4.dart_count == 0, "TV-SP6: Lv4 item_use_pct=100% fires dart at enemy")
	_check(CComponentAddOnAIClass.get_evasion_mistake_pct(0, 0) == 30 and CComponentAddOnAIClass.get_evasion_mistake_pct(4, 0) == 0, "TV-SP6: evasion mistake pct 30% (Lv0) vs 0% (Lv4)")
	b_lv0.in_bubble = true
	b_lv0.needle_count = 1
	b_lv4.in_bubble = true
	b_lv4.needle_count = 1
	mv3._update_bot(b_lv0, 0.03)
	mv3._update_bot(b_lv4, 0.03)
	_check(b_lv0.in_bubble and b_lv0.needle_count == 1, "TV-SP6: Lv0 does not auto-use needle in bubble")
	_check(not b_lv4.in_bubble and b_lv4.needle_count == 0, "TV-SP6: Lv4 auto-uses needle to escape bubble")
	mv3.queue_free()

	# TV-SP7: QA-parity fixes (MAJOR-1 eff_mode_id -> game_mode_id, MAJOR-2 infer ai_char_id from N01..N19, MINOR-3 slot 1 when !is_2p)
	_check(CComponentAddOnAIClass.infer_ai_char_id({"char": "Character/N03"}) == 22, "TV-SP7: infer_ai_char_id(Character/N03) == 22")
	_check(CComponentAddOnAIClass.is_ai_char_excluded_for_group(95, CComponentAddOnAIClass.infer_ai_char_id({"char": "Character/N03"})), "TV-SP7: group 95 excludes N03 even without explicit ai_char_id")
	sess.room_slot_locked[2] = true
	sess.room_slot_cosmetics[2] = {}
	sess.toggle_room_slot_state(2)
	_check(int(sess.room_slot_cosmetics[2].get("ai_char_id", -1)) >= 20, "TV-SP7: toggle_room_slot_state populates ai_char_id >= 20")

	# MAJOR-1 + MAJOR-2 end-to-end: room mode 0 + MonBig01 (group 95) -> game_mode_id == 14 & N03 bot excluded
	sess.get_map_man().register_map_meta("MonBig01", {"group_id": 95})
	sess.selected_component_id = 0
	sess.selected_map = "MonBig01"
	sess.is_2p = false
	var slots4: Array[Dictionary] = [{}, {}, {"char": "Character/N03", "nick": "Bot 3", "is_bot": true}, {}, {}, {}, {}, {}]
	sess.room_slot_cosmetics = slots4
	var mv4: Node = mv_scene.instantiate()
	mv4.embedded = true
	mv4.initial_map = "MonBig01"
	root.add_child(mv4)
	await process_frame
	await process_frame
	_check(mv4.game_mode_id == 14, "TV-SP7: group 95 override updates map_view.game_mode_id to 14 (got %d)" % mv4.game_mode_id)
	_check(mv4._players.size() == 1, "TV-SP7: group 95 excludes N03 bot without explicit ai_char_id (got %d)" % mv4._players.size())
	# Boss/StageClear 5.0s post-kill loot window verification
	if is_instance_valid(mv4._start_banner):
		mv4._start_banner.queue_free()
		mv4._start_banner = null
	if mv4._players.size() > 0:
		mv4._players[0].start_ticks = 0
	for m_node in mv4._monsters:
		if is_instance_valid(m_node):
			m_node.alive = false
			mv4._monster_comp.on_monster_died(m_node)
	mv4._check_match_status()
	_check(not mv4._match_over and (mv4._loot_window_action == "win" or mv4._loot_window_action == "next_stage") and is_equal_approx(mv4._loot_window_timer, 5.0), "TV-SP7: Boss/StageClear defeat opens 5.0s loot window before win/next_stage (action=%s, timer=%.2f)" % [mv4._loot_window_action, mv4._loot_window_timer])
	mv4._process(2.5)
	_check(not mv4._match_over, "TV-SP7: Boss/StageClear stays playable at t=2.5s inside 5.0s loot window")
	mv4._process(2.6)
	_check(mv4._match_over, "TV-SP7: Boss/StageClear triggers win/next_stage after 5.0s loot window expires")
	mv4.queue_free()

	# MINOR-3: slot 1 occupied when is_2p == false spawns slot 1 bomber (no phantom Bot Bazzi)
	sess.selected_component_id = 0
	sess.selected_map = "Camp08"
	sess.is_2p = false
	var slots5: Array[Dictionary] = [
		{},
		{"char": "Character/C02", "nick": "Slot1Ally", "team_color_idx": 3, "is_bot": true},
		{}, {}, {}, {}, {}, {},
	]
	sess.room_slot_cosmetics = slots5
	var mv5: Node = mv_scene.instantiate()
	mv5.embedded = true
	mv5.initial_map = "Camp08"
	root.add_child(mv5)
	await process_frame
	await process_frame
	_check(mv5._players.size() == 2 and mv5._players[1].player_name == "Slot1Ally", "TV-SP7: slot 1 spawns when !is_2p (got %d, %s)" % [mv5._players.size(), mv5._players[1].player_name if mv5._players.size() > 1 else ""])
	mv5.queue_free()

	# TV-SP8: ai_battle_events.json config, CAIBattleClientUtil defaults (0x67AE85/0x67AC59), random Event NPC roll & per-level loadouts
	var ev_cfg: Dictionary = CComponentAddOnAIClass.load_event_config(CComponentAddOnAIClass.AI_EVENTS_PATH, true)
	_check(not ev_cfg.is_empty() and (ev_cfg.get("events", []) as Array).size() >= 3, "TV-SP8: ai_battle_events.json loaded with >= 3 event templates")
	_check(
		CComponentAddOnAIClass.get_npc_default_bomb_skin(20, ev_cfg) == "Bomb/Bomb40"
		and CComponentAddOnAIClass.get_npc_default_bomb_skin(26, ev_cfg) == "Bomb/Bomb45"
		and CComponentAddOnAIClass.get_npc_default_bomb_skin(28, ev_cfg) == "Bomb/Bomb55"
		and CComponentAddOnAIClass.get_npc_default_bomb_skin(37, ev_cfg) == "Bomb/Bomb79",
		"TV-SP8: default NPC bomb skins match CAIBattleClientUtil (0x67AE85)"
	)
	_check(
		CComponentAddOnAIClass.get_npc_slot6_deco(28, ev_cfg) == 101
		and CComponentAddOnAIClass.get_npc_slot6_deco(32, ev_cfg) == 102
		and CComponentAddOnAIClass.get_npc_slot6_deco(20, ev_cfg) == 0,
		"TV-SP8: Season 2 Girl/Boy slot-6 decos match 0x67AC59 (101/102/0)"
	)
	_check(
		CComponentAddOnAIClass.is_special_event_npc(36)
		and CComponentAddOnAIClass.is_special_event_npc(37)
		and CComponentAddOnAIClass.is_special_event_npc(39)
		and not CComponentAddOnAIClass.is_special_event_npc(20),
		"TV-SP8: is_special_event_npc matches 0x970EBC + 0x792CF2"
	)
	# Deterministic event roll: 100% Stalker replaces 1 of 2 AI slots; 0% replaces none
	var test_slots: Dictionary = {
		4: {"char": "Character/N01", "ai_char_id": 20, "nick": "AI 1", "ai_level": 0},
		5: {"char": "Character/N02", "ai_char_id": 21, "nick": "AI 2", "ai_level": 4},
	}
	var cfg_100: Dictionary = ev_cfg.duplicate(true)
	cfg_100["events"][0]["enabled"] = true
	cfg_100["events"][0]["replace_chance_pct"] = 100
	cfg_100["events"][0]["max_replaced_slots"] = 1
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var res_100: Dictionary = CComponentAddOnAIClass.apply_event_replacements(test_slots, cfg_100, rng)
	var rep_arr: Array = res_100.get("replaced_slots", [])
	_check(rep_arr.size() == 1 and str(res_100.get("triggered_event", "")) == "stalker", "TV-SP8: 100% Stalker event replaces exactly 1 AI slot")
	var rep_eq: Dictionary = res_100["slots"][rep_arr[0]]
	_check(int(rep_eq.get("ai_char_id", -1)) in [36, 39] and str(rep_eq.get("char", "")) in ["Character/N17", "Character/C15_NPC"], "TV-SP8: replaced slot receives Stalker N17 or C15_NPC")
	var cfg_0: Dictionary = ev_cfg.duplicate(true)
	cfg_0["events"][0]["replace_chance_pct"] = 0
	var res_0: Dictionary = CComponentAddOnAIClass.apply_event_replacements(test_slots, cfg_0, rng)
	_check((res_0.get("replaced_slots", []) as Array).is_empty(), "TV-SP8: 0% chance replaces 0 slots")

	# End-to-end Mode 16 spawn equips per-level Needle/Shield/Spring from ai_battle_events.json
	sess.selected_component_id = 16
	sess.selected_map = "Camp08"
	sess.is_2p = false
	var slots6: Array[Dictionary] = [
		{}, {}, {}, {},
		{"char": "Character/N01", "nick": "AI Lv0", "team_color_idx": 1, "is_bot": true, "ai_level": 0, "ai_char_id": 20},
		{"char": "Character/N09", "nick": "AI Lv4", "team_color_idx": 1, "is_bot": true, "ai_level": 4, "ai_char_id": 28},
		{}, {},
	]
	sess.room_slot_cosmetics = slots6
	var mv6: Node = mv_scene.instantiate()
	mv6.embedded = true
	mv6.initial_map = "Camp08"
	root.add_child(mv6)
	await process_frame
	await process_frame
	var bot0: Node = mv6._players[1]
	var bot4: Node = mv6._players[2]
	_check(bot0.needle_count == 0 and bot0.item_box.find_slot_by_type(29) < 0, "TV-SP8: Lv0 AI spawns with 0 starting Needle/Shield")
	_check(bot4.needle_count == 2 and bot4.item_box.find_slot_by_type(29) >= 0 and bot4.item_box.find_slot_by_type(26) >= 0, "TV-SP8: Lv4 AI spawns with starting Needle(2)/Shield/Spring from ai_battle_events.json")
	_check(
		CComponentAddOnAIClass.get_npc_start_effect(28) == "AIBattle/Effect_Start_Girl"
		and CComponentAddOnAIClass.get_npc_start_effect(32) == "AIBattle/Effect_Start_Boy"
		and CComponentAddOnAIClass.get_npc_start_effect(36) == "AIBattle/Effect_Start_Stalker"
		and CComponentAddOnAIClass.get_npc_start_effect(20) == "",
		"TV-SP8: get_npc_start_effect matches unpacked AIBattle/Effect_Start_* (0x786860)"
	)
	_check(str(bot4.get_meta("start_effect", "")) in ["AIBattle/Effect_Start_Girl", "AIBattle/Effect_Start_Stalker"], "TV-SP8: spawned Season 2 Girl/Stalker records start_effect metadata")
	_check(bot4.get_node_or_null("AIStartEffect") != null, "TV-SP8: AIStartEffect Sprite2D actually instantiated from Assets/fx/AIBattle")
	_check(CComponentAddOnAIClass.get_ai_say_line("stalker_in", ev_cfg) != "", "TV-SP8: get_ai_say_line returns non-empty line from ai_battle_events.json")
	_check(
		CComponentAddOnAIClass.get_npc_display_name(20, ev_cfg) == "Yêu Quái"
		and CComponentAddOnAIClass.get_npc_display_name(27, ev_cfg) == "Mèo Ú"
		and CComponentAddOnAIClass.get_npc_display_name(35, ev_cfg) == "Leo"
		and CComponentAddOnAIClass.get_npc_display_name(36, ev_cfg) == "Tò Mò",
		"TV-SP8: VNG VN NPC names loaded from ai_battle_events.json"
	)
	var lo_star4: Dictionary = CComponentAddOnAIClass.get_level_loadout(2, ev_cfg)
	var lo_star5: Dictionary = CComponentAddOnAIClass.get_level_loadout(3, ev_cfg)
	_check(int(lo_star4["needle"]) >= 1 and int(lo_star4["shield"]) == 0 and int(lo_star5["needle"]) >= 1 and int(lo_star5["shield"]) >= 1, "TV-SP8: star 4 (Kim) & star 5 (Kim+Khiên) loadouts exact")
	var cfg_meo: Dictionary = ev_cfg.duplicate(true)
	cfg_meo["events"][0]["enabled"] = false
	cfg_meo["events"][1]["enabled"] = true
	cfg_meo["events"][1]["replace_chance_pct"] = 100
	var res_meo_small: Dictionary = CComponentAddOnAIClass.apply_event_replacements(test_slots, cfg_meo, rng, 3)
	var res_meo_ok: Dictionary = CComponentAddOnAIClass.apply_event_replacements(test_slots, cfg_meo, rng, 4)
	_check((res_meo_small.get("replaced_slots", []) as Array).is_empty() and str(res_meo_ok.get("triggered_event", "")) == "meo_u", "TV-SP8: Mèo Ú event honors min_room_members >= 4")

	# TV-SP9: Mid-match Stalker (36) / Santa (39) invasion (0x78393D -> 0x78337A -> 0x78B0B9 -> 0x59C894 -> 0x70AF9C)
	_check(
		CComponentAddOnAIClass.get_npc_display_name(36, ev_cfg) == "Tò Mò"
		and CComponentAddOnAIClass.get_npc_display_name(39, ev_cfg) == "Ông Già Noel"
		and CComponentAddOnAIClass.char_id_to_asset(39) == "Character/C15",
		"TV-SP9: char_id 36=Tò Mò, 39=Ông Già Noel (Character/C15)"
	)
	var bi_stalker: Dictionary = CComponentAddOnAIClass.get_event_banner_info(36)
	var bi_santa: Dictionary = CComponentAddOnAIClass.get_event_banner_info(39)
	_check(
		str(bi_stalker.get("banner_sprite", "")) == "Game/StokerImg"
		and bi_stalker.get("banner_pos", Vector2.ZERO) == Vector2(437, 386)
		and str(bi_santa.get("banner_sprite", "")) == "Game/SantaImg"
		and bi_santa.get("banner_pos", Vector2.ZERO) == Vector2(429, 382),
		"TV-SP9: exact sub_78337A banner sprites & coordinates for Stalker/Santa"
	)
	var cfg_mid: Dictionary = ev_cfg.duplicate(true)
	cfg_mid["events"][0]["replace_chance_pct"] = 100
	var sched: Dictionary = CComponentAddOnAIClass.schedule_mid_match_event(cfg_mid, rng, 2)
	_check(bool(sched.get("scheduled", false)) and int(sched.get("char_id", 0)) == 36 and int(sched.get("trigger_remaining_ms", 0)) == 163000, "TV-SP9: schedule_mid_match_event schedules Stalker at 02:43 (163000ms)")
	var pure_bots: Array = [{"is_event_npc": false}, {"is_event_npc": true}]
	CComponentAddOnAIClass.apply_event_npc_appear(36, pure_bots)
	_check(bool(pure_bots[0].get("avoid_stalker_invincible", false)) and str(pure_bots[0].get("ai_goal", "")) == "avoid_stalker" and not bool(pure_bots[1].get("avoid_stalker_invincible", false)), "TV-SP9: apply_event_npc_appear sets Idol invincibility & CAIGoalAvoidStalker")
	CComponentAddOnAIClass.apply_event_npc_end(pure_bots)
	_check(not bool(pure_bots[0].get("avoid_stalker_invincible", false)) and str(pure_bots[0].get("ai_goal", "")) == "", "TV-SP9: apply_event_npc_end clears Idol invincibility (0x782EC3)")
	var stalker_bot: Node = mv6.trigger_ai_mid_match_event(sched)
	_check(stalker_bot != null and bool(stalker_bot.get_meta("is_event_npc", false)) and mv6.get_node_or_null("AIEventBanner") != null, "TV-SP9: live mid-match Stalker spawns with Game/StokerImg banner")
	_check(bool(bot0.get_meta("avoid_stalker_invincible", false)) and str(bot0.get_meta("ai_goal", "")) == "avoid_stalker", "TV-SP9: existing Idols become invincible and switch to avoid_stalker")
	bot0.start_ticks = 0
	mv6._check_player_hit_flame(bot0.cell)
	_check(not bot0.in_bubble, "TV-SP9: invincible Idol ignores flame hits during Stalker invasion (0x59C878)")
	var prev_items: int = mv6._floating_items.size()
	mv6._on_bomber_died(stalker_bot)
	_check(mv6._floating_items.size() > prev_items and not mv6._match_over and mv6._loot_window_action == "win" and is_equal_approx(mv6._loot_window_timer, 5.0), "TV-SP9: defeating Stalker drops Item/AIBattleEventReward & opens 5.0s loot window")
	_check(not bool(bot0.get_meta("avoid_stalker_invincible", false)), "TV-SP9: Stalker defeat clears Idol invincibility (0x782EC3)")
	mv6._process(5.05)
	_check(mv6._match_over, "TV-SP9: 5.0s loot window expires and triggers win")
	_check(
		"Tò Mò" in CComponentAddOnAIClass.get_event_result_tip(1, true, ev_cfg)
		and "Ông Già Noel" in CComponentAddOnAIClass.get_event_result_tip(2, true, ev_cfg)
		and mv6.get_node_or_null("AIResultStalkerTip") != null,
		"TV-SP9: AIBattle/Dlg_Result_StalkerTip overlay spawns on Stalker/Santa win (0x64DCB7)"
	)
	mv6.queue_free()

	# TV-SP10: Live match AI movement on Camp08 (bot_ai_enabled=true, _is_test_mode=false, moves after 76t freeze)
	var mv7: Node = mv_scene.instantiate()
	mv7.embedded = true
	mv7.initial_map = "Camp08"
	root.add_child(mv7)
	await process_frame
	await process_frame
	_check(mv7.bot_ai_enabled and not mv7._is_test_mode(), "TV-SP10: live Camp08 match enables bot AI (not _is_test_mode)")
	var live_bot: Node = mv7._players[1]
	var spawn_pos: Vector2 = live_bot.position
	for _f in range(130):
		for pl in mv7._players:
			pl._process(0.03)
		mv7._process(0.03)
	var ap_dbg = mv7._bot_ai_players.get(live_bot.player_id, null)
	var gid_dbg: int = ap_dbg.get_active_goal_id() if ap_dbg != null else -99
	_check(live_bot.position.distance_to(spawn_pos) > 20.0, "TV-SP10: AI bot actually moves after 76-tick startup freeze (dist=%.1f, cell=%s, goal=%d, bombs=%d, alive=%s, gt=%d)" % [live_bot.position.distance_to(spawn_pos), str(live_bot.cell), gid_dbg, mv7._bombs.size(), str(live_bot.alive), mv7._global_tick])

	# TV-SP11: Live self-bomb escape (bot sees _map_action_bomb._active_bombs & escapes without self-suicide)
	var bot_esc: Node = mv7._players[2] # Lv4 bot (no Ability 6 hesitation)
	bot_esc.start_ticks = 0
	bot_esc.set_meta("ai_startup_ticks", 0)
	var bomb_c: Vector2i = bot_esc.cell
	mv7._place_bomb(bot_esc)
	_check(mv7._map_action_bomb.has_bomb_at(bomb_c.x, bomb_c.y), "TV-SP11: bot placed live bomb in _map_action_bomb")
	var escaped_cell: Vector2i = bomb_c
	for _f in range(60):
		for pl in mv7._players:
			pl._process(0.03)
		mv7._process(0.03)
		if bot_esc.cell != bomb_c:
			escaped_cell = bot_esc.cell
	_check(escaped_cell != bomb_c and bot_esc.alive and not bot_esc.in_bubble, "TV-SP11: bot escaped its own bomb cell %s -> %s (alive=%s, bubble=%s)" % [str(bomb_c), str(escaped_cell), str(bot_esc.alive), str(bot_esc.in_bubble)])
	mv7.queue_free()

	# TV-SP12: Live AI on Patrit14 (Hải Tặc 14, 26 movable boxes): bots move, push movable boxes, and survive own bombs
	sess.selected_component_id = 16
	sess.selected_map = "Patrit14"
	sess.is_2p = false
	var slots_p14: Array[Dictionary] = [
		{}, {}, {}, {},
		{"char": "Character/N01", "nick": "P14Bot1", "team_color_idx": 1, "is_bot": true, "ai_level": 4, "ai_char_id": 20},
		{"char": "Character/N02", "nick": "P14Bot2", "team_color_idx": 1, "is_bot": true, "ai_level": 4, "ai_char_id": 21},
		{"char": "Character/N03", "nick": "P14Bot3", "team_color_idx": 1, "is_bot": true, "ai_level": 4, "ai_char_id": 22},
		{},
	]
	sess.room_slot_cosmetics = slots_p14
	var mv_p14: Node = mv_scene.instantiate()
	mv_p14.embedded = true
	mv_p14.initial_map = "Patrit14"
	root.add_child(mv_p14)
	await process_frame
	await process_frame
	var prev_mov: Dictionary = {}
	for c in mv_p14._tiles.keys():
		if mv_p14._tiles[c] is CGOTileMoveAbleBox:
			prev_mov[c] = true
	var p14_boxes_pushed: int = 0
	for _f in range(360):
		for pl in mv_p14._players:
			pl._process(0.03)
		mv_p14._process(0.03)
		var cur_mov: Dictionary = {}
		for c in mv_p14._tiles.keys():
			if mv_p14._tiles[c] is CGOTileMoveAbleBox:
				cur_mov[c] = true
		for c in cur_mov.keys():
			if not prev_mov.has(c):
				p14_boxes_pushed += 1
		prev_mov = cur_mov
	var p14_alive_bots: int = 0
	for pl in mv_p14._players:
		if pl.is_bot and pl.alive and not pl.in_bubble:
			p14_alive_bots += 1
	_check(p14_boxes_pushed >= 1, "TV-SP12: Patrit14 bots push movable boxes live (pushed=%d)" % p14_boxes_pushed)
	_check(p14_alive_bots >= 2, "TV-SP12: Patrit14 bots survive without self-bombing (alive=%d/3)" % p14_alive_bots)
	mv_p14.queue_free()

	print("=== Result: %d PASS, %d FAIL ===" % [_pass, _fail])
	quit(0 if _fail == 0 else 1)
