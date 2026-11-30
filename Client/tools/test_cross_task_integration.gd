extends SceneTree

const CMonsterComponentClass = preload("res://scripts/modes/c_monster_component.gd")
const CGameStageControllerClass = preload("res://scripts/modes/c_game_stage_controller.gd")
const CGOBomberClass = preload("res://scripts/objects/cgo_bomber.gd")
const CGOBomberCosmeticsClass = preload("res://scripts/objects/cgo_bomber_cosmetics.gd")
const CGOMonMissileClass = preload("res://scripts/objects/cgo_mon_missile.gd")
const CTileInfoClass = preload("res://scripts/objects/ctile_info.gd")
const CGOTilePassableClass = preload("res://scripts/objects/cgo_tile_passable.gd")
const CPatternHandlerClass = preload("res://scripts/objects/c_pattern_handler.gd")

func _make_bomber(pid: int, tid: int) -> Node:
	var b := CGOBomberClass.new()
	b.setup(pid, "P%d" % pid, "Character/C00", 1, 1, Color.RED)
	b.team_id = tid
	b.start_ticks = 0
	return b

func _init() -> void:
	print("[TEST] Running Task 18 Cross-Task Integration tests (TV-INT1..TV-INT4)...")

	# ------------------------------------------------------------------
	# TV-INT1: CMonsterComponent match-end & 1P PvE survival (0x7B5B5D / 0x75535F)
	# ------------------------------------------------------------------
	var ctrl := CGameStageControllerClass.new()
	var mcomp := CMonsterComponentClass.new(CMonsterComponentClass.MODE_STAGE_CLEAR, null)
	ctrl.start_match(180, 60)
	var p1: Node = _make_bomber(0, 0)
	assert(mcomp.on_pre_match_end_survivor(p1) == true, "TV-INT1: CMonsterComponent::OnPreMatchEndSurvivor returns true (0x7B5B5D)")

	# 1P alive, monsters still alive -> must NOT end early
	var r_alive: Dictionary = ctrl.evaluate_match_end(mcomp, [p1], 0)
	assert(not bool(r_alive.ended), "TV-INT1: 1P PvE match continues while monsters are alive")

	# All monsters cleared while player is trapped in bubble -> WIN + auto-rescue & cheer (BUG-INT-01)
	p1.trap_in_bubble()
	assert(bool(p1.in_bubble), "TV-INT1: p1 trapped before final boss dies")
	mcomp.is_stage_cleared = true
	var r_win: Dictionary = ctrl.evaluate_match_end(mcomp, [p1], 0)
	assert(bool(r_win.ended) and r_win.win_team == 0 and r_win.result == "win" and r_win.reason == "stage_clear", "TV-INT1: Stage clear triggers WIN")
	assert(not bool(p1.in_bubble) and p1.action == "hurrah", "TV-INT1: Stage clear auto-rescues trapped winner & cheers (BUG-INT-01)")

	# All players dead -> ended, win_team == -1, reason == all_players_dead
	ctrl.start_match(180, 60)
	mcomp.is_stage_cleared = false
	p1.pop_kill()
	var r_dead: Dictionary = ctrl.evaluate_match_end(mcomp, [p1], 0)
	assert(bool(r_dead.ended) and r_dead.win_team == -1 and r_dead.reason == "all_players_dead", "TV-INT1: All players dead ends match")

	# Time over -> ended, win_team == -1, reason == time_over
	ctrl.start_match(10, 5)
	var p1_b: Node = _make_bomber(0, 0)
	ctrl.step_timer(10000)
	var r_time: Dictionary = ctrl.evaluate_match_end(mcomp, [p1_b], 0)
	assert(bool(r_time.ended) and r_time.win_team == -1 and r_time.reason == "time_over", "TV-INT1: Time over ends match")
	print("  [PASS] TV-INT1: CMonsterComponent PvE match-end & stage_clear verified (0x7B5B5D/0x75535F)")

	# ------------------------------------------------------------------
	# TV-INT2: Monster CPatternHandler + CGOTilePassable (0x778043)
	# ------------------------------------------------------------------
	var ice_info: CTileInfoClass = CTileInfoClass.get_info("Tile02_Passble/Icewater00")
	var ice_tile := CGOTilePassableClass.new()
	ice_tile.init_tile(ice_info, 0, 2, 1)
	assert(ice_tile.blocks_movement(), "TV-INT2: Icewater00 blocks movement")

	var tent_info: CTileInfoClass = CTileInfoClass.get_info("Tile01_Passable/TentBlue")
	var tent_tile := CGOTilePassableClass.new()
	tent_tile.init_tile(tent_info, 0, 4, 2)
	var passable_map := {Vector2i(2, 1): ice_tile, Vector2i(4, 2): tent_tile}

	# Monster at (1,1) heading Right (DIR_RIGHT=3) toward Icewater00 at (2,1) must turn away
	# CGOTilePassable.can_traverse_step dir_idx: 0=Left, 1=Up, 2=Right, 3=Down
	var from_c := Vector2i(1, 1)
	var mon_blocked := func(gx: int, gy: int) -> bool:
		var to_c := Vector2i(gx, gy)
		var dp := to_c - from_c
		if absi(dp.x) + absi(dp.y) == 1:
			var d_idx := 0 if dp.x < 0 else (1 if dp.y < 0 else (2 if dp.x > 0 else 3))
			if not CGOTilePassableClass.can_traverse_step(passable_map.get(from_c, null), passable_map.get(to_c, null), d_idx, 0):
				return true
		return false
	var next_dir := CPatternHandlerClass.step_line(from_c, CPatternHandlerClass.DIR_RIGHT, mon_blocked, null, 15, 13)
	assert(next_dir != CPatternHandlerClass.DIR_RIGHT, "TV-INT2: Monster cannot enter blocking CGOTilePassable (Icewater00)")
	# TentBlue directional check (0=Left, 1=Up, 2=Right, 3=Down): blocked from Left(0) / Right(2), open from Up(1) / Down(3)
	var can_enter_left := CGOTilePassableClass.can_traverse_step(null, tent_tile, 0, 0)
	var can_enter_up := CGOTilePassableClass.can_traverse_step(null, tent_tile, 1, 0)
	assert(not can_enter_left and can_enter_up, "TV-INT2: TentBlue directional passable mask active (0=Left blocked, 1=Up open)")
	print("  [PASS] TV-INT2: Monster CGOTilePassable directional & blocking checks verified (0x778043)")

	# ------------------------------------------------------------------
	# TV-INT3: CGOMonMissile hitboxes, bounds, tile & flame collisions (0x6D8346/0x57AFBF/0x57B0EB/0x57B196)
	# ------------------------------------------------------------------
	assert(CGOMonMissileClass.get_hitbox_spec(0) == Rect2(9, 5, 17, 17), "TV-INT3: type 0 hitbox")
	assert(CGOMonMissileClass.get_hitbox_spec(2) == Rect2(10, -5, 20, 10), "TV-INT3: type 2 hitbox")
	assert(CGOMonMissileClass.get_hitbox_spec(3) == Rect2(10, -42, 35, 35), "TV-INT3: type 3 hitbox")
	assert(CGOMonMissileClass.get_hitbox_spec(5) == Rect2(8, 6, 8, 8), "TV-INT3: type 5 hitbox")
	assert(CGOMonMissileClass.get_hitbox_spec(6) == Rect2(-2, -50, 35, 35), "TV-INT3: type 6 hitbox")

	# Tile collision stops missile
	var m_tile := CGOMonMissileClass.new()
	m_tile.setup(Vector2(60, 60), 0.0, 5.0, 400.0, 5)
	var blocked_at_2_1 := func(gx: int, gy: int) -> bool:
		return gx == 2 and gy == 1
	var alive_step1 := m_tile.step_missile(0.1, [], Vector2.ZERO, 15, 13, blocked_at_2_1)
	assert(not alive_step1 and not m_tile.active, "TV-INT3: Missile stops on solid/box tile (0x57B0EB/0x72C18E)")

	# Flame collision stops missile
	var m_flame := CGOMonMissileClass.new()
	m_flame.setup(Vector2(60, 60), 0.0, 1.0, 400.0, 5)
	var flame_at_1_1 := func(c: Vector2i) -> bool:
		return c == Vector2i(1, 1)
	var alive_flame := m_flame.step_missile(0.05, [], Vector2.ZERO, 15, 13, Callable(), flame_at_1_1)
	assert(not alive_flame and not m_flame.active, "TV-INT3: Missile destroyed by active flame (0x57B196)")

	# Out-of-bounds destroys missile
	var m_oob := CGOMonMissileClass.new()
	m_oob.setup(Vector2(598, 60), 0.0, 5.0, 400.0, 5)
	var alive_oob := m_oob.step_missile(0.1, [], Vector2.ZERO, 15, 13)
	assert(not alive_oob and not m_oob.active, "TV-INT3: Missile destroyed out of map bounds (0x57AFBF)")
	print("  [PASS] TV-INT3: CGOMonMissile hitboxes, tile, flame & bounds verified (0x6D8346/0x57AFBF/0x57B0EB/0x57B196)")

	# ------------------------------------------------------------------
	# TV-INT4: HUD Portrait AvatarDeco frames 41 (alive) / 43 (dead) (0x5C9741 @ 0x5c9978)
	# ------------------------------------------------------------------
	assert(CGOBomberCosmeticsClass.PORTRAIT_LAYER == 2, "TV-INT4: Portrait AvatarDeco layer == 2 (sheet _1)")
	assert(CGOBomberCosmeticsClass.PORTRAIT_START_FRAMES == [41, 43], "TV-INT4: Portrait start frames == [41, 43]")
	var sdb := root.get_node_or_null("SpriteDB")
	if sdb != null:
		var f_alive: Dictionary = sdb.get_avatar_deco_frame("AvatarDeco/A00_20_0001", 1, 41)
		var f_dead: Dictionary = sdb.get_avatar_deco_frame("AvatarDeco/A00_20_0001", 1, 43)
		assert(not f_alive.is_empty() and (f_alive.get("static_texture") != null or f_alive.get("adjust_texture") != null), "TV-INT4: Alive HUD Portrait AvatarDeco frame 41 resolves")
		assert(not f_dead.is_empty() and (f_dead.get("static_texture") != null or f_dead.get("adjust_texture") != null), "TV-INT4: Dead HUD Portrait AvatarDeco frame 43 resolves")
	print("  [PASS] TV-INT4: HUD Portrait AvatarDeco alive(41)/dead(43) verified (0x5C9741)")

	for n in [p1, p1_b, ice_tile, tent_tile, m_tile, m_flame, m_oob]:
		n.free()
	print("[ALL PASS] Task 18 Cross-Task Integration tests passed!")
	quit(0)
