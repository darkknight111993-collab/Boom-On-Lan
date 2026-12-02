extends SceneTree

const CGridManClass = preload("res://scripts/ai/c_grid_man.gd")
const CAIGoalClass = preload("res://scripts/ai/c_ai_goal.gd")
const CAIPlayerClass = preload("res://scripts/ai/c_ai_player.gd")
const CComponentClass = preload("res://scripts/modes/c_component.gd")
const CAIBattleComponentClass = preload("res://scripts/modes/c_ai_battle_component.gd")
const CComponentAddOnAIClass = preload("res://scripts/modes/c_component_addon_ai.gd")

var _pass_count: int = 0
var _fail_count: int = 0

func _check(cond: bool, msg: String) -> void:
	if cond:
		_pass_count += 1
	else:
		_fail_count += 1
		push_error("[FAIL] " + msg)

func _init() -> void:
	print("[TEST] Running AI Player Goal-Tree tests (TV-AI1..TV-AI6)...")
	_test_tv_ai1_grid_danger()
	_test_tv_ai2_evaluators()
	_test_tv_ai3_player_and_events()
	_test_tv_ai4_auto_items()
	_test_tv_ai5_monster_adapter()
	_test_tv_ai6_battle_component_and_balancer()
	print("[TEST] Result: %d PASS, %d FAIL" % [_pass_count, _fail_count])
	if _fail_count > 0:
		quit(1)
		return
	print("[TEST] ALL AI PLAYER GOAL-TREE TESTS PASSED!")
	quit(0)

func _test_tv_ai1_grid_danger() -> void:
	var grid := CGridManClass.new(9, 9)
	_check(grid.bomb_gen == 0, "TV-AI1: initial bomb_gen == 0")
	grid.set_tile(Vector2i(4, 2), CGridManClass.TILE_STATIC)
	grid.set_tile(Vector2i(2, 4), CGridManClass.TILE_BOX)
	grid.add_bomb(Vector2i(4, 4), 3, 10, 100)
	_check(grid.bomb_gen == 1, "TV-AI1: add_bomb increments bomb_gen (0x79A33C)")
	_check(not grid.is_cell_safe(Vector2i(4, 4), 10), "TV-AI1: bomb cell unsafe")
	_check(not grid.is_cell_safe(Vector2i(4, 3), 10), "TV-AI1: cell before static wall unsafe")
	_check(grid.is_cell_safe(Vector2i(4, 1), 10), "TV-AI1: cell behind static wall safe")
	_check(not grid.is_cell_safe(Vector2i(2, 4), 10), "TV-AI1: destructible box marked unsafe")
	_check(grid.is_cell_safe(Vector2i(1, 4), 10), "TV-AI1: cell behind box safe")

	# Exact 2/3 hitbox overlap boundary (sub_798E02 @ 0x798fb5):
	# Cell (4,4) spans x=[160..200], y=[160..200]. Cell (3,4) is also unsafe, so test against safe cell (5,3) -> (4,3) unsafe / (5,3) safe!
	# (4,3) unsafe: x=[160..200], y=[120..160]; (5,3) safe: x=[200..240], y=[120..160].
	# Hitbox 30x30 (area 900, threshold 2/3 = 600):
	# At x=180..210, y=125..155 -> overlap with (4,3) is 20x30 = 600 >= 600 -> DANGER
	_check(grid.is_hitbox_in_danger(Rect2(180.0, 125.0, 30.0, 30.0), 10) == true, "TV-AI1: overlap 600/900 == 2/3 -> danger")
	# At x=180.1..210.1, y=125..155 -> overlap with (4,3) is 19.9x30 = 597 < 600 -> SAFE
	_check(grid.is_hitbox_in_danger(Rect2(180.1, 125.0, 30.0, 30.0), 10) == false, "TV-AI1: overlap 597/900 < 2/3 -> safe")
	# Escape path (allow_danger=true) must route AROUND other solid bomb cells
	grid.add_bomb(Vector2i(5, 4), 1, 10, 100)
	var esc_p: Array[Vector2i] = grid.find_path(Vector2i(4, 4), func(c: Vector2i) -> bool: return grid.is_cell_safe(c, 10), true, 10)
	_check(not esc_p.is_empty() and not (Vector2i(5, 4) in esc_p), "TV-AI1: find_path routes around solid bomb cells")

	# Space-time safety (0x793E62): 40t fresh-bomb traversal, 26t flame block, & chain propagation (0x799C96)
	var tg := CGridManClass.new(9, 9)
	tg.add_bomb(Vector2i(2, 2), 2, 100, 90) # place_tick=100 -> ray covers (4,2)
	tg.add_bomb(Vector2i(4, 2), 2, 130, 90) # inside first bomb's ray -> chain-propagates to place_tick=100!
	_check(tg.is_cell_safe_interval(Vector2i(6, 2), 110, 140) == true, "TV-AI1: fresh bomb ray traversable while exit_tick <= place_tick + 40 (0x793E62)")
	_check(tg.is_cell_safe_interval(Vector2i(6, 2), 110, 141) == false, "TV-AI1: chained bomb ray unsafe when exit_tick > 100 + 40 (0x799C96 + 0x793E62)")
	tg.set_flame(Vector2i(1, 1), 200)
	_check(tg.is_cell_safe_interval(Vector2i(1, 1), 225, 226) == false, "TV-AI1: active flame blocks enter_tick < start + 26 (0x793E62)")
	_check(tg.is_cell_safe_interval(Vector2i(1, 1), 226, 227) == true, "TV-AI1: flame cleared at enter_tick >= start + 26 (0x793E62)")

	# CAIGoalMove exact pixel steering (0x788924 3-tick hysteresis + 0x78e2dc 66-tick timeout)
	var mv_h := CAIGoalClass.CAIGoalMove.new([Vector2i(2, 1)], false, true)
	var mv_ctx := {"cell": Vector2i(1, 1), "local_pos": Vector2(60.0, 60.0)}
	var r0: Dictionary = mv_h.process(mv_ctx, 10) # target (100, 60) -> RIGHT (3)
	_check(int(r0.action) == 3, "TV-AI1: pixel steering moves RIGHT (3) toward (2,1)")
	var r_timeout: Dictionary = mv_h.process(mv_ctx, 77) # 77 - 10 = 67 > 66 -> stuck timeout!
	_check(int(r_timeout.status) == CAIGoalClass.STATUS_FAILED, "TV-AI1: CAIGoalMove aborts after >66 ticks stuck (0x78e2dc)")
	# Turn arrival keeps 14x14 (+/-7px) even after bot cell enters turn waypoint
	var mv_turn := CAIGoalClass.CAIGoalMove.new([Vector2i(2, 1), Vector2i(2, 2)], false, true)
	mv_turn.activate({"cell": Vector2i(1, 1)}, 10)
	var turn_res: Dictionary = mv_turn.process({"cell": Vector2i(2, 1), "local_pos": Vector2(88.0, 60.0)}, 11) # 12px from (100,60) center -> must NOT pop yet!
	_check(mv_turn.path.size() == 2 and int(turn_res.action) == 3, "TV-AI1: turn waypoint holds 14x14 box (12px off center still moves RIGHT)")
	# Escape tie-breaking (sub_79B760): when 2 safe cells are equidistant, prefer the one with more open exits
	var eb := CGridManClass.new(5, 5)
	eb.set_tile(Vector2i(1, 1), CGridManClass.TILE_STATIC)
	eb.set_tile(Vector2i(1, 3), CGridManClass.TILE_STATIC)
	eb.set_tile(Vector2i(0, 2), CGridManClass.TILE_STATIC) # (1,2) is a dead-end (1 exit); (3,2) is open (4 exits)
	eb.add_bomb(Vector2i(2, 2), 1, 10, 90)
	eb.clear_danger()
	eb.set_cell_danger(Vector2i(2, 2), 100) # only center (2,2) unsafe -> (1,2) vs (3,2) equidistant
	var tie_p: Array[Vector2i] = eb.find_path(Vector2i(2, 2), func(c: Vector2i) -> bool: return eb.is_cell_safe(c, 10), true, 10)
	_check(tie_p.size() == 1 and tie_p[0] != Vector2i(1, 2), "TV-AI1: escape tie-breaker avoids dead-end (1,2) for higher-exit safe cell")
	# Search tick jitter (0x7900A8): Lv4/5 == 0, Lv3 == +/-3 ticks when enemy nearby
	var j_rng := RandomNumberGenerator.new()
	j_rng.seed = 7
	_check(CGridManClass.calc_search_tick_jitter(4, true, j_rng) == 0, "TV-AI1: Lv4 search tick jitter == 0 (0x7900A8)")
	_check(absi(CGridManClass.calc_search_tick_jitter(3, true, j_rng)) == 3, "TV-AI1: Lv3 search tick jitter == +/-3 ticks (100ms/30)")
	# Threat Surrounded (0x78FE89): Lv0 with <30% safe (2 safe, 10 unsafe) & enemy dist 5 -> adds +66t (2000ms/30)
	_check(absi(CGridManClass.calc_search_tick_jitter(0, false, j_rng, 2, 10, 5)) == 66, "TV-AI1: Lv0 Threat Surrounded adds +/-66 ticks (0x78FE89)")
	_check(CGridManClass.calc_search_tick_jitter(0, false, j_rng, 5, 5, 5) == 0, "TV-AI1: Lv0 >=30% safe does not trigger Threat Surrounded (0x78FE89)")
	var topk_p: Array[Vector2i] = eb.find_path(Vector2i(2, 2), func(c: Vector2i) -> bool: return eb.is_cell_safe(c, 10), true, 10, 64, 8, 3, j_rng)
	_check(topk_p.size() == 1, "TV-AI1: top-K candidate sampling returns valid shortest path (0x790697)")
	print("  [PASS] TV-AI1: CGridMan 2/3 overlap, 0x793E62 timeline, 0x799C96 chain, 0x788924 steering, 0x7900A8 jitter & top-K")

func _test_tv_ai2_evaluators() -> void:
	var grid := CGridManClass.new(9, 9)
	grid.enemies.append(Vector2i(3, 1))
	grid.set_tile(Vector2i(1, 3), CGridManClass.TILE_BOX)
	grid.set_tile(Vector2i(2, 1), CGridManClass.TILE_MOVABLE_BOX)
	grid.items.append({"cell": Vector2i(1, 2), "item_type": 7, "priority": true}) # excluded type 7
	grid.items.append({"cell": Vector2i(1, 2), "item_type": 8, "priority": true}) # excluded type 8
	grid.items.append({"cell": Vector2i(1, 2), "item_type": 11, "priority": true}) # excluded type 11

	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var ctx := {
		"grid": grid,
		"cell": Vector2i(1, 1),
		"bombs_placed": 1,
		"bombs_cap": 1,
		"ability_flags": [0, 1],
		"rng": rng,
	}

	var ev_fight := CAIGoalClass.CAIGoalFightEvaluator.new()
	var ev_item := CAIGoalClass.CAIGoalGetItemEvaluator.new()
	var ev_block := CAIGoalClass.CAIGoalBlockBreakEvaluator.new()
	var ev_aside := CAIGoalClass.CAIGoalMoveAsideEvaluator.new()
	var ev_push := CAIGoalClass.CAIGoalPushBlockEvaluator.new()

	# At bomb cap -> Fight and BlockBreak must return 0.0
	_check(ev_fight.calculate_desirability(ctx, 10) == 0.0, "TV-AI2: Fight == 0 at bomb cap")
	_check(ev_block.calculate_desirability(ctx, 10) == 0.0, "TV-AI2: BlockBreak == 0 at bomb cap")
	# Excluded item types {7, 8, 11} -> GetItem must return 0.0
	_check(ev_item.calculate_desirability(ctx, 10) == 0.0, "TV-AI2: GetItem skips types 7, 8, 11")

	# Free bomb slot + valid priority item
	ctx["bombs_placed"] = 0
	grid.items.append({"cell": Vector2i(1, 2), "item_type": 1, "priority": true})
	var d_fight: float = ev_fight.calculate_desirability(ctx, 10)
	var d_item: float = ev_item.calculate_desirability(ctx, 10)
	var d_block: float = ev_block.calculate_desirability(ctx, 10)
	var d_aside: float = ev_aside.calculate_desirability(ctx, 10)
	var d_push: float = ev_push.calculate_desirability(ctx, 10)
	_check(d_fight >= 25.0 and d_fight <= 45.0, "TV-AI2: Fight with flag 0 in [25..45]")
	_check(d_item >= 30.0 and d_item <= 50.0, "TV-AI2: GetItem priority in [30..50]")
	_check(d_block >= 20.0 and d_block <= 40.0, "TV-AI2: BlockBreak near path in [20..40]")
	_check(d_aside >= 5.0 and d_aside <= 30.0, "TV-AI2: MoveAside with flag 1 in [5..30]")
	_check(d_push >= 1.0 and d_push <= 10.0, "TV-AI2: PushBlock in [1..10]")

	# PushBlock spawns CAIGoalMove (mode 7, 0x78ECF3) with path ending ON movable box cell
	var push_path: Array[Vector2i] = [Vector2i(2, 1)]
	var push_goal := CAIGoalClass.CAIGoalPushBlock.new(push_path)
	push_goal.activate(ctx, 10)
	var push_sub := push_goal.get_active_subgoal()
	_check(push_sub is CAIGoalClass.CAIGoalMove and push_sub.goal_id == CAIGoalClass.GOAL_MOVE and (push_sub as CAIGoalClass.CAIGoalMove).allow_push_box, "TV-AI2: PushBlock spawns CAIGoalMove mode 7 (0x78ECF3)")
	var push_res: Dictionary = push_goal.process(ctx, 10) # cur=(1,1), movable box at (2,1), open at (3,1) -> RIGHT (3)
	_check(int(push_res.status) == CAIGoalClass.STATUS_ACTIVE and int(push_res.action) == 3, "TV-AI2: PushBlock steers RIGHT (3) straight into movable box (0x78DEFE)")
	# Bomb or player on far side (3,1) must reject horizontal push path (0x798899 / 0x798821)
	var push_block_grid := CGridManClass.new(5, 3)
	push_block_grid.set_tile(Vector2i(2, 0), CGridManClass.TILE_STATIC)
	push_block_grid.set_tile(Vector2i(2, 2), CGridManClass.TILE_STATIC)
	push_block_grid.set_tile(Vector2i(2, 1), CGridManClass.TILE_MOVABLE_BOX)
	push_block_grid.player_cells[Vector2i(3, 1)] = true
	_check(push_block_grid.find_push_block_path(Vector2i(1, 1), 10).is_empty(), "TV-AI2: PushBlock rejects box with player on far side (0x798821)")

	# Directional bush/tent passability (0x793999 / 0x793D20): bot inside bush at (2,2) with ONLY Down(3) open must exit Down
	var bush_grid := CGridManClass.new(5, 5)
	bush_grid.set_passable_mask(Vector2i(2, 2), 1 << 3) # only Down (bit 3) open to exit
	var bush_exit_path: Array[Vector2i] = bush_grid.find_path(Vector2i(2, 2), func(c: Vector2i) -> bool: return c == Vector2i(2, 1), false, 10)
	_check(not bush_exit_path.is_empty() and bush_exit_path[0] == Vector2i(2, 3), "TV-AI2: Bot inside one-way bush exits via open dir (0x793999)")

	# MoveAside streak -> CAIGoalWait (ID 13, 0x78E45B)
	var grid_aside := CGridManClass.new(5, 5) # empty safe grid -> only MoveAside evaluator scores > 0
	var think := CAIGoalClass.CAIGoalThink.new(false, true)
	var ctx_aside := {"grid": grid_aside, "cell": Vector2i(2, 2), "bombs_placed": 0, "bombs_cap": 1, "ability_flags": [], "rng": rng}
	for step_i in range(4):
		think.remove_all_subgoals()
		think.arbitrate(ctx_aside, 10 + step_i, rng)
	_check(think.get_active_subgoal() != null and think.get_active_subgoal().goal_id == CAIGoalClass.GOAL_WAIT, "TV-AI2: 3 consecutive MoveAside -> CAIGoalWait (ID 13)")
	var wait_res: Dictionary = think.process(ctx_aside, 14)
	_check(int(wait_res.status) == CAIGoalClass.STATUS_ACTIVE and int(wait_res.action) == 0, "TV-AI2: CAIGoalWait leaves action == 0 while waiting (0x79176A)")
	# GetItem aborts early (status=3) when target item disappears (0x78DC20)
	var gi := CAIGoalClass.CAIGoalGetItem.new([Vector2i(3, 2)])
	var gi_res: Dictionary = gi.process(ctx_aside, 15) # grid_aside has no item at (3, 2)
	_check(int(gi_res.status) == CAIGoalClass.STATUS_FAILED, "TV-AI2: GetItem aborts (status=3) if target item gone (0x78DC20)")
	print("  [PASS] TV-AI2: 5 Evaluators, bomb-cap zeroing, item filter, MoveAside->Wait, PushBlock->Move, GetItem abort")

func _test_tv_ai3_player_and_events() -> void:
	var grid := CGridManClass.new(9, 9)
	var ap := CAIPlayerClass.new(1, 3, grid)
	var ctx := {
		"cell": Vector2i(4, 4),
		"hitbox": Rect2(165.0, 165.0, 30.0, 30.0),
		"alive": true,
		"bombs_placed": 0,
		"bombs_cap": 2,
	}

	# Event 1: Escape interrupt on bomb danger (Lv3 moves immediately; Lv0 hesitates via Ability 6 @ 0x78B6AD)
	grid.add_bomb(Vector2i(4, 4), 2, 10, 100)
	var act_esc: int = ap.update(ctx, 10)
	_check(ap.get_active_goal_id() == CAIGoalClass.GOAL_ESCAPE, "TV-AI3: danger triggers Event 1 -> CAIGoalEscape")
	_check((act_esc & CComponentAddOnAIClass.ACTION_MOVE_MASK) in [1, 2, 3, 4], "TV-AI3: Lv3 Escape outputs valid move bits 1..4")
	var ap_hes := CAIPlayerClass.new(11, 0, grid)
	var act_hes0: int = ap_hes.update(ctx, 10)
	var act_hes5: int = ap_hes.update(ctx, 16)
	_check((act_hes0 & CComponentAddOnAIClass.ACTION_MOVE_MASK) == 0, "TV-AI3: Lv0 Ability 6 hesitates on Escape start (0x78B6AD)")
	_check((act_hes5 & CComponentAddOnAIClass.ACTION_MOVE_MASK) in [1, 2, 3, 4], "TV-AI3: Lv0 moves after Ability 6 hesitation ticks")

	# Event 7 -> AvoidStalker (ID 10 @ 0x78B0B9) retreats to corner opposite Stalker even if exact corner is blocked (0x78FB5B), Event 8 -> MoveAside (ID 7)
	grid.clear_danger()
	grid.set_tile(Vector2i(0, 0), CGridManClass.TILE_STATIC)
	ctx["stalker_cell"] = Vector2i(6, 6)
	ap.send_event(7, ctx, 20)
	_check(ap.get_active_goal_id() == CAIGoalClass.GOAL_AVOID_STALKER and ap.get_active_goal_id() == 10, "TV-AI3: Event 7 -> AvoidStalker (ID 10)")
	var avoid_goal := ap.think.get_active_subgoal() as CAIGoalClass.CAIGoalAvoidStalker
	_check(avoid_goal != null and not avoid_goal.corner_path.is_empty() and avoid_goal.corner_path[-1].x <= 1 and avoid_goal.corner_path[-1].y <= 1, "TV-AI3: AvoidStalker retreats toward opposite corner (0,0) even when (0,0) is blocked (0x78FB5B)")
	grid.set_tile(Vector2i(0, 0), CGridManClass.TILE_OPEN)
	ap.send_event(8, ctx, 21)
	_check(ap.get_active_goal_id() == CAIGoalClass.GOAL_MOVE_ASIDE, "TV-AI3: Event 8 -> MoveAside (ID 7)")

	# Event 4 -> EventManyBombs -> Stupid (ID 9)
	ap.send_event(4, ctx, 25)
	_check(ap.get_active_goal_id() == CAIGoalClass.GOAL_STUPID, "TV-AI3: Event 4 -> Stupid (ID 9)")

	# Event 5 -> Provocation (ID 12) holds ACTION_STOP (0x1000) for duration
	ctx["provocation_ticks"] = 5
	ap.send_event(5, ctx, 30)
	_check(ap.get_active_goal_id() == CAIGoalClass.GOAL_PROVOCATION, "TV-AI3: Event 5 -> Provocation (ID 12)")
	var act_prov: int = ap.update(ctx, 32)
	_check((act_prov & CComponentAddOnAIClass.ACTION_STOP) != 0, "TV-AI3: Provocation outputs ACTION_STOP (0x1000)")

	# Event 6 -> Stupid (ID 9) + ability nerf (0x790829: drops flag 4 & slows bomb cooldown to Lv0)
	ap.send_event(6, ctx, 40)
	_check(ap.get_active_goal_id() == CAIGoalClass.GOAL_STUPID, "TV-AI3: Event 6 -> Stupid (ID 9)")
	_check(ap.think.abilities_nerfed == true, "TV-AI3: Event 6 nerfs abilities")
	var ap_nerf := CAIPlayerClass.new(9, 4, grid)
	ap_nerf.send_event(6, ctx, 50)
	var ctx_nerf := {"cell": Vector2i(4, 4), "hitbox": Rect2(165.0, 165.0, 30.0, 30.0), "alive": true, "has_shield": true, "is_shielded": false}
	grid.add_bomb(Vector2i(4, 4), 2, 50, 100)
	var act_nerf: int = ap_nerf.update(ctx_nerf, 50)
	_check((act_nerf & CComponentAddOnAIClass.ACTION_ITEM) == 0, "TV-AI3: nerfed Lv4 drops flag 4 (no Auto-Shield)")
	grid.clear_danger()
	# Event 2 -> CAIGoalSave (0x78EE20/0x78F322, ID 6)
	var ap_save := CAIPlayerClass.new(10, 3, grid)
	grid.trapped_allies.append(Vector2i(6, 4))
	ap_save.send_event(2, {"grid": grid, "cell": Vector2i(4, 4)}, 55)
	_check(ap_save.get_active_goal_id() == CAIGoalClass.GOAL_SAVE and ap_save.get_active_goal_id() == 6, "TV-AI3: Event 2 -> CAIGoalSave (ID 6)")
	grid.trapped_allies.clear()
	print("  [PASS] TV-AI3: CAIPlayer bitmask & Events 1/2/4/5/6/7/8 (0x7929E9 / 0x7927C6 / 0x78EBD9)")

func _test_tv_ai4_auto_items() -> void:
	var grid := CGridManClass.new(9, 9)
	grid.add_bomb(Vector2i(4, 4), 2, 10, 100)
	grid.enemies.append(Vector2i(5, 4))

	# Lv 4 (has Ability flag 4) -> Auto-Shield in danger & Auto-Needle in bubble
	var ap_hi := CAIPlayerClass.new(2, 4, grid)
	var ctx_sh := {
		"cell": Vector2i(4, 4),
		"hitbox": Rect2(165.0, 165.0, 30.0, 30.0),
		"alive": true,
		"has_shield": true,
		"is_shielded": false,
		"in_bubble": false,
	}
	var act_sh: int = ap_hi.update(ctx_sh, 10)
	_check((act_sh & CComponentAddOnAIClass.ACTION_ITEM) != 0 and ap_hi.last_requested_item == "Item/Shield", "TV-AI4: Lv4 Auto-Shield requests Item/Shield (0x790CB5)")

	var ctx_nd := {
		"cell": Vector2i(4, 4),
		"hitbox": Rect2(165.0, 165.0, 30.0, 30.0),
		"alive": true,
		"has_shield": false,
		"in_bubble": true,
		"has_needle": true,
		"bubble_remaining_ticks": 100,
	}
	var act_nd: int = ap_hi.update(ctx_nd, 11)
	_check((act_nd & CComponentAddOnAIClass.ACTION_ITEM) != 0 and ap_hi.last_requested_item == "Item/ItemNiddle", "TV-AI4: Lv4 Auto-Needle requests Item/ItemNiddle (0x790D50)")

	# Lv 0 (no Ability flag 4) -> must NOT auto-use Shield or Needle
	var ap_lo := CAIPlayerClass.new(3, 0, grid)
	var act_lo: int = ap_lo.update(ctx_sh, 10)
	_check((act_lo & CComponentAddOnAIClass.ACTION_ITEM) == 0 and ap_lo.last_requested_item == "", "TV-AI4: Lv0 (no flag 4) does not auto-use Shield")

	# Spring escape fallback (CAIGoalEscape::TryUseSpringEscape 0x78B82C + CGridMan::CanSpringEscape 0x794D06)
	var sp_grid := CGridManClass.new(7, 7)
	sp_grid.set_tile(Vector2i(1, 4), CGridManClass.TILE_STATIC) # Left dist=2 wall
	sp_grid.set_tile(Vector2i(0, 4), CGridManClass.TILE_STATIC) # Left dist=3 wall
	sp_grid.set_tile(Vector2i(2, 4), CGridManClass.TILE_BOX)    # Left dist=1 blocked
	sp_grid.set_tile(Vector2i(4, 4), CGridManClass.TILE_BOX)    # Right blocked
	sp_grid.set_tile(Vector2i(3, 5), CGridManClass.TILE_BOX)    # Down blocked
	sp_grid.set_tile(Vector2i(3, 2), CGridManClass.TILE_BOX)    # Up dist=2 blocked
	sp_grid.add_bomb(Vector2i(3, 3), 2, 10, 100)                # Up dist=1 bomb (blocked)
	sp_grid.add_bomb(Vector2i(3, 4), 2, 10, 100)                # Current cell bomb
	# Up dist=3 is (3, 1) -> open & safe! Needs 2 jump charges to leap over (3,3) + (3,2)
	_check(not sp_grid.can_spring_escape(Vector2i(3, 4), 1, 1, 10), "TV-AI4: Spring 1 charge cannot clear 2 obstacles (0x794D06)")
	_check(sp_grid.can_spring_escape(Vector2i(3, 4), 1, 2, 10), "TV-AI4: Spring 2 charges clears (3,3)+(3,2) to safe (3,1) (0x794D06)")
	var ap_sp := CAIPlayerClass.new(4, 4, sp_grid)
	var ctx_sp := {
		"cell": Vector2i(3, 4),
		"hitbox": Rect2(125.0, 165.0, 30.0, 30.0),
		"alive": true,
		"in_bubble": false,
		"is_springing": false,
		"spring_charges": 2,
		"has_shield": false,
	}
	var act_sp: int = ap_sp.update(ctx_sp, 10)
	_check((act_sp & CComponentAddOnAIClass.ACTION_ITEM) != 0 and ap_sp.last_requested_item == "Item/Spring" and ap_sp.last_requested_spring_dir == 1 and (act_sp & CComponentAddOnAIClass.ACTION_MOVE_MASK) == 0, "TV-AI4: Lv4 trapped in dead-end uses Item/Spring UP (0x78B82C)")
	var ap_sp_lo := CAIPlayerClass.new(5, 0, sp_grid)
	var act_sp_lo: int = ap_sp_lo.update(ctx_sp, 10)
	_check((act_sp_lo & CComponentAddOnAIClass.ACTION_ITEM) == 0 and ap_sp_lo.last_requested_item == "", "TV-AI4: Lv0 (no flag 4) does not auto-use Spring")
	print("  [PASS] TV-AI4: Auto-Shield (0x790CB5), Auto-Needle (0x790D50) & Spring Escape (0x78B82C) gated by Ability flag 4")

func _test_tv_ai5_monster_adapter() -> void:
	_check(CAIPlayerClass.CAIMonsterAdapter.supports_npc_type(29) == true, "TV-AI5: NpcType 29 supported")
	_check(CAIPlayerClass.CAIMonsterAdapter.supports_npc_type(30) == true, "TV-AI5: NpcType 30 supported")
	_check(CAIPlayerClass.CAIMonsterAdapter.supports_npc_type(1) == false, "TV-AI5: NpcType 1 uses CPatternHandler")
	_check(CAIPlayerClass.CAIMonsterAdapter.supports_npc_type(28) == false, "TV-AI5: NpcType 28 rejected")
	_check(CAIPlayerClass.CAIMonsterAdapter.supports_npc_type(31) == false, "TV-AI5: NpcType 31 rejected")
	var grid := CGridManClass.new(9, 9)
	var adapter := CAIPlayerClass.CAIMonsterAdapter.new()
	_check(adapter.attach_monster(1, 100, 3, grid) == false and adapter.ai_player == null, "TV-AI5: attach rejects NpcType 1")
	_check(adapter.attach_monster(29, 101, 3, grid) == true and adapter.ai_player != null, "TV-AI5: attach accepts NpcType 29")
	print("  [PASS] TV-AI5: CAIMonsterAdapter NpcType 29..30 filter (0x7BD3D0 / 0x7BE8B4)")

func _test_tv_ai6_battle_component_and_balancer() -> void:
	var c16 := CComponentClass.create_for_mode(CComponentClass.MODE_AI_BATTLE)
	var c32 := CComponentClass.create_for_mode(CComponentClass.MODE_AI_BATTLE2)
	_check(c16 is CAIBattleComponentClass and c16.get_type() == 16, "TV-AI6: mode 16 -> CAIBattleComponent")
	_check(c32 is CAIBattleComponentClass and c32.get_type() == 32, "TV-AI6: mode 32 -> CAIBattleComponent")

	var comp := c16 as CAIBattleComponentClass
	comp.reset_match(9, 9)
	var bot := comp.register_ai_player(1, 10, 3)
	var ctxs := {
		10: {"cell": Vector2i(2, 2), "pos": Vector2(80.0, 80.0), "hitbox": Rect2(65.0, 65.0, 30.0, 30.0), "alive": true, "in_bubble": false}
	}

	# First 75 ticks must stay frozen (startup_ticks < 76 @ 0x78499e)
	for t in range(1, 76):
		var out: Dictionary = comp.step_component_tick(1, ctxs, t, t * 30)
		_check(out.is_empty() and comp.is_ai_frozen(), "TV-AI6: frozen at tick %d" % t)
	# Tick 76 unfreezes
	var out76: Dictionary = comp.step_component_tick(1, ctxs, 76, 76 * 30)
	_check(not comp.is_ai_frozen() and out76.has(10), "TV-AI6: unfrozen at tick 76")

	# All humans dead -> Event 6 (CAIGoalStupid) sent once
	_check(comp.all_humans_dead_sent == false, "TV-AI6: all_humans_dead_sent starts false")
	comp.step_component_tick(0, ctxs, 77, 77 * 30)
	_check(comp.all_humans_dead_sent == true and bot.get_active_goal_id() == CAIGoalClass.GOAL_STUPID, "TV-AI6: alive_humans==0 -> Event 6 (Stupid)")

	# CAIBattleBalancer 10s stuck watchdog (0x791959)
	var bal := CAIPlayerClass.CAIBattleBalancer.new()
	_check(bal.update_player(10, Vector2(80, 80), CAIGoalClass.GOAL_FIGHT, false, 1000) == false, "TV-AI6: initial record not stuck")
	_check(bal.update_player(10, Vector2(80, 80), CAIGoalClass.GOAL_FIGHT, false, 11000) == false, "TV-AI6: exactly 10000ms not stuck")
	_check(bal.update_player(10, Vector2(80, 80), CAIGoalClass.GOAL_FIGHT, false, 11001) == true, "TV-AI6: >10000ms stuck detected")
	_check(bal.update_player(10, Vector2(80, 80), CAIGoalClass.GOAL_WAIT, false, 25000) == false, "TV-AI6: Wait goal resets stuck timer")
	print("  [PASS] TV-AI6: CAIBattleComponent (76t freeze + Event 6) & CAIBattleBalancer 10s watchdog")
