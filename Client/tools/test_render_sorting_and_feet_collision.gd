extends SceneTree

## Headless verification for Task 31:
## Render Depth-Sorting (CPlayMap::Render 0x72C756) & 40x40 Feet-Rect Movement Collision (0x59DA6F / 0x95199B)
## Covers TV-RS1..TV-RS6 + TV-RS7 (half-tile bomb dodge parity).

const CGameObjectClass = preload("res://scripts/objects/c_game_object.gd")
const CGOBomberClass = preload("res://scripts/objects/cgo_bomber.gd")
const CGONpcBasicMonClass = preload("res://scripts/objects/cgo_npc_basic_mon.gd")
const CGOBossMonClass = preload("res://scripts/objects/cgo_boss_mon.gd")
const CGOBombClass = preload("res://scripts/objects/cgo_bomb.gd")
const CGOItemClass = preload("res://scripts/objects/cgo_item.gd")
const CGOExplosionClass = preload("res://scripts/objects/cgo_explosion.gd")

var _pass: int = 0
var _fail: int = 0

func _check(cond: bool, label: String) -> void:
	if cond:
		_pass += 1
	else:
		_fail += 1
		printerr("[FAIL] %s" % label)

func _init() -> void:
	_test_rs1_flush_tile_collision()
	_test_rs2_bomb_inset_forgiveness()
	_test_rs3_corner_assist_thresholds()
	_test_rs4_strict_row_sublayer_z_order()
	_test_rs5_bomber_render_row_vs_bomb_cell()
	_test_rs6_monster_z_sort_and_flush_clamp()
	_test_rs7_half_tile_bomb_dodge()
	_test_rs8_bomb_corner_assist()

	print("test_render_sorting_and_feet_collision: %d passed, %d failed" % [_pass, _fail])
	quit(0 if _fail == 0 else 1)

func _test_rs1_flush_tile_collision() -> void:
	# TV-RS1: 40x40 rectFeet [x, x+39] x [y-39, y] clamps strictly flush at 40*col / 40*row+39 (0 px penetration)
	var walls := {
		Vector2i(3, 2): true, # right of (2, 2)
		Vector2i(1, 2): true, # left of (2, 2)
		Vector2i(2, 1): true, # above (2, 2)
		Vector2i(2, 3): true, # below (2, 2)
	}
	var tile_cb := func(gx: int, gy: int, _d: int, _fx: int, _fy: int) -> bool:
		return walls.has(Vector2i(gx, gy))
	var no_bomb := func(_gx: int, _gy: int) -> bool:
		return false

	var anchor := Vector2(80.0, 119.0) # cell (2, 2)
	var res_r: Vector2 = CGOBomberClass.compute_move_simple(anchor, 2, 10.0, 15, 13, tile_cb, no_bomb, false)
	var res_l: Vector2 = CGOBomberClass.compute_move_simple(anchor, 0, 10.0, 15, 13, tile_cb, no_bomb, false)
	var res_u: Vector2 = CGOBomberClass.compute_move_simple(anchor, 1, 10.0, 15, 13, tile_cb, no_bomb, false)
	var res_d: Vector2 = CGOBomberClass.compute_move_simple(anchor, 3, 10.0, 15, 13, tile_cb, no_bomb, false)
	_check(is_equal_approx(res_r.x, 80.0), "TV-RS1 Right flush clamp at x=80 (got %s)" % str(res_r))
	_check(is_equal_approx(res_l.x, 80.0), "TV-RS1 Left flush clamp at x=80 (got %s)" % str(res_l))
	_check(is_equal_approx(res_u.y, 119.0), "TV-RS1 Up flush clamp at y=119 (got %s)" % str(res_u))
	_check(is_equal_approx(res_d.y, 119.0), "TV-RS1 Down flush clamp at y=119 (got %s)" % str(res_d))

	# Approaching wall from 5px away should move exactly 5px and stop flush at 80
	var approach_r: Vector2 = CGOBomberClass.compute_move_simple(Vector2(75.0, 119.0), 2, 12.0, 15, 13, tile_cb, no_bomb, false)
	_check(is_equal_approx(approach_r.x, 80.0), "TV-RS1 Approach Right stops flush at 80 (got %s)" % str(approach_r))

func _test_rs2_bomb_inset_forgiveness() -> void:
	# TV-RS2: Phase 2 +15px inset allows moving up to 40*2 + 15 = 95 next to bomb at (3, 2), and stepping off bomb
	var no_wall := func(_gx: int, _gy: int, _d: int, _fx: int, _fy: int) -> bool:
		return false
	var bomb_at_3_2 := func(gx: int, gy: int) -> bool:
		return gx == 3 and gy == 2

	var res_r: Vector2 = CGOBomberClass.compute_move_simple(Vector2(80.0, 119.0), 2, 25.0, 15, 13, no_wall, bomb_at_3_2, false)
	_check(is_equal_approx(res_r.x, 95.0), "TV-RS2 Right bomb +15px clamp at x=95 (got %s)" % str(res_r))

	# Flying mount (allow_pass_box = true) ignores bomb completely
	var res_fly: Vector2 = CGOBomberClass.compute_move_simple(Vector2(80.0, 119.0), 2, 25.0, 15, 13, no_wall, bomb_at_3_2, true)
	_check(is_equal_approx(res_fly.x, 105.0), "TV-RS2 Flying mount passes over bomb to x=105 (got %s)" % str(res_fly))

	# Stepping OFF a bomb at (2, 2) while currently standing on (2, 2) is unrestricted
	var bomb_at_2_2 := func(gx: int, gy: int) -> bool:
		return gx == 2 and gy == 2
	var res_off: Vector2 = CGOBomberClass.compute_move_simple(Vector2(80.0, 119.0), 2, 10.0, 15, 13, no_wall, bomb_at_2_2, false)
	_check(is_equal_approx(res_off.x, 90.0), "TV-RS2 Stepping off own bomb at (2,2) moves freely to x=90 (got %s)" % str(res_off))

func _test_rs3_corner_assist_thresholds() -> void:
	# TV-RS3: Exact 0x5931E3 vertical corner-assist (top+30 < 40*r1+14 -> Up) & 0x5933A6 horizontal
	var tile_cb := func(gx: int, gy: int, _d: int, _fx: int, _fy: int) -> bool:
		return gx == 3 and gy == 2 # (3,2) blocked, (3,1) open
	var no_bomb := func(_gx: int, _gy: int) -> bool:
		return false

	# y = 100 -> top = 61, r0 = 1, r1 = 2; top + 30 = 91 < 40*2 + 14 = 94 -> slides Up!
	var slid_up: Vector2 = CGOBomberClass.compute_corner_assist(Vector2(80.0, 100.0), 2, 6.0, 15, 13, tile_cb, no_bomb, false)
	_check(slid_up.y < 100.0, "TV-RS3 Vertical corner assist slides Up at y=100 (got %s)" % str(slid_up))

	# y = 105 -> top = 66, top + 30 = 96 >= 94 -> does NOT slide Up
	var no_slide: Vector2 = CGOBomberClass.compute_corner_assist(Vector2(80.0, 105.0), 2, 6.0, 15, 13, tile_cb, no_bomb, false)
	_check(is_equal_approx(no_slide.y, 105.0), "TV-RS3 Vertical corner assist does not slide Up at y=105 (got %s)" % str(no_slide))

	# Horizontal corner assist (0x5933A6): moving Down toward (2, 3) blocked & (1, 3) open
	var tile_cb_h := func(gx: int, gy: int, _d: int, _fx: int, _fy: int) -> bool:
		return gx == 2 and gy == 3
	# x = 70 -> c0 = 1, c1 = 2; x + 20 = 90 < 40*2 + 14 = 94 -> slides Left!
	var slid_l: Vector2 = CGOBomberClass.compute_corner_assist(Vector2(70.0, 119.0), 3, 6.0, 15, 13, tile_cb_h, no_bomb, false)
	_check(slid_l.x < 70.0, "TV-RS3 Horizontal corner assist slides Left at x=70 (got %s)" % str(slid_l))

func _test_rs4_strict_row_sublayer_z_order() -> void:
	# TV-RS4: Monotonic CPlayMap::Render z_index ordering on row r=5 vs r=6 + Airborne + HUD
	var z_ground: int = CGameObjectClass.Z_GROUND
	var z_under: int = CGameObjectClass.Z_PASSABLE_UNDER
	var z_shadow: int = CGameObjectClass.Z_SHADOW
	var z_wall_5: int = CGameObjectClass.calc_row_z(5, CGameObjectClass.Z_SUB_TILE)
	var z_item_5: int = CGameObjectClass.calc_row_z(5, CGameObjectClass.Z_SUB_ITEM)
	var z_flame_5: int = CGameObjectClass.calc_row_z(5, CGameObjectClass.Z_SUB_FLAME)
	var z_bomb_5: int = CGameObjectClass.calc_row_z(5, CGameObjectClass.Z_SUB_BOMB)
	var z_mon_5: int = CGameObjectClass.calc_dynamic_z(5.0 * 40.0 + 39.0, CGameObjectClass.Z_SUB_BUCKET0)
	var z_bomber_5: int = CGameObjectClass.calc_dynamic_z(5.0 * 40.0 + 39.0, CGameObjectClass.Z_SUB_BUCKET1)
	var z_wall_6: int = CGameObjectClass.calc_row_z(6, CGameObjectClass.Z_SUB_TILE)
	var z_air: int = CGameObjectClass.calc_airborne_z(200.0, 239.0)
	var z_hud: int = CGameObjectClass.Z_HUD_BASE

	_check(z_ground < z_under, "TV-RS4 ground < under_passable")
	_check(z_under < z_shadow, "TV-RS4 under_passable < shadow")
	_check(z_shadow < z_wall_5, "TV-RS4 shadow < row5 wall")
	_check(z_wall_5 < z_item_5, "TV-RS4 row5 wall < row5 item")
	_check(z_item_5 < z_flame_5, "TV-RS4 row5 item < row5 flame")
	_check(z_flame_5 < z_bomb_5, "TV-RS4 row5 flame < row5 bomb")
	_check(z_bomb_5 < z_mon_5, "TV-RS4 row5 bomb < row5 monster")
	_check(z_mon_5 < z_bomber_5, "TV-RS4 row5 monster < row5 bomber")
	_check(z_bomber_5 + 2 < z_wall_6, "TV-RS4 row5 bomber (+child VFX headroom) < row6 wall")
	_check(z_wall_6 < z_air, "TV-RS4 row6 wall < airborne")
	_check(z_air < z_hud, "TV-RS4 airborne < HUD")

func _test_rs5_bomber_render_row_vs_bomb_cell() -> void:
	# TV-RS5: Bomber at local_y=205 has bomb cell.y=4 ((205-15)/40) but render row r=5 (floor(205/40))
	var bomber: Node2D = CGOBomberClass.new()
	bomber.map_origin = Vector2(20.0, 41.0)
	bomber.position = bomber.map_origin + Vector2(80.0, 205.0)
	bomber._update_grid_cell()
	_check(bomber.cell.y == 4, "TV-RS5 bomb placement cell.y == 4 at local_y=205 (got %d)" % bomber.cell.y)
	var z_wall_5: int = CGameObjectClass.calc_row_z(5, CGameObjectClass.Z_SUB_TILE)
	var z_wall_6: int = CGameObjectClass.calc_row_z(6, CGameObjectClass.Z_SUB_TILE)
	_check(bomber.z_index > z_wall_5 and bomber.z_index < z_wall_6, "TV-RS5 bomber z_index=%d strictly between row5 wall (%d) and row6 wall (%d)" % [bomber.z_index, z_wall_5, z_wall_6])
	_check(bomber.shadow.z_as_relative == false and bomber.shadow.z_index == CGameObjectClass.Z_SHADOW, "TV-RS5 bomber shadow in Pass 2 (Z_SHADOW)")

	# Flying mount elevates bomber to Pass 4 (airborne) above all map rows
	bomber.set_ab_pass_box(true)
	bomber._update_visuals()
	_check(bomber.z_index >= CGameObjectClass.Z_AIRBORNE_BASE, "TV-RS5 flying bomber elevated to airborne z_index=%d" % bomber.z_index)
	bomber.free()

func _test_rs6_monster_z_sort_and_flush_clamp() -> void:
	# TV-RS6: Monster & Boss dynamically update z_index across rows 4->5->6 and clamp flush against walls
	var mon: Node2D = CGONpcBasicMonClass.new()
	mon.map_origin = Vector2(20.0, 41.0)
	mon.setup("SM01", 3, 4)
	var z_wall_5: int = CGameObjectClass.calc_row_z(5, CGameObjectClass.Z_SUB_TILE)
	_check(mon.z_index < z_wall_5, "TV-RS6 monster at row 4 (z=%d) draws behind row 5 wall (%d)" % [mon.z_index, z_wall_5])
	mon.set_cell(3, 6)
	mon._update_visuals()
	_check(mon.z_index > z_wall_5, "TV-RS6 monster at row 6 (z=%d) draws in front of row 5 wall (%d)" % [mon.z_index, z_wall_5])

	# Monster flush clamp (CMovable::MoveSimple 0x95199B)
	var blocked_cb := func(gx: int, gy: int) -> bool:
		return gx == 4 and gy == 6
	var mres: Dictionary = CGONpcBasicMonClass.clamp_move_simple(Vector2(120.0, 279.0), 3, 15.0, 15, 13, blocked_cb)
	_check(bool(mres["blocked"]) and is_equal_approx((mres["pos"] as Vector2).x, 120.0), "TV-RS6 monster flush clamp at x=120 (got %s)" % str(mres))
	mon.free()

	var boss: Node2D = CGOBossMonClass.new()
	boss.map_origin = Vector2(20.0, 41.0)
	boss.show_gagebar = true
	boss.setup("BM00", 5, 5)
	boss._build_hp_bar()
	boss._update_visuals()
	_check(boss.z_index > z_wall_5 and boss.z_index < CGameObjectClass.calc_row_z(6, CGameObjectClass.Z_SUB_TILE), "TV-RS6 boss at row 5 has Bucket 0 z_index=%d" % boss.z_index)
	if boss._hp_bar_sp_bg != null:
		_check(boss._hp_bar_sp_bg.z_as_relative == false and boss._hp_bar_sp_bg.z_index >= CGameObjectClass.Z_HUD_BASE, "TV-RS6 boss sprite HP bar in HUD layer")
	elif boss._hp_bar_bg != null:
		_check(boss._hp_bar_bg.z_as_relative == false and boss._hp_bar_bg.z_index >= CGameObjectClass.Z_HUD_BASE, "TV-RS6 boss fallback HP bar in HUD layer")
	boss.free()

func _test_rs7_half_tile_bomb_dodge() -> void:
	# TV-RS7: Classic half-tile bomb dodge preserved (0x449C1D + 0x4EDB76 + 0x59DA6F Phase 2)
	var bomber: Node2D = CGOBomberClass.new()
	bomber.map_origin = Vector2.ZERO
	# Standing at exact half-tile x=100 between col 2 and col 3: places bomb in col 3, flame overlap in col 3 = 16*15 = 240 < 320 px^2
	bomber.position = Vector2(100.0, 119.0)
	var place_c: Vector2i = bomber.get_bomb_placement_cell()
	var hb: Rect2 = bomber.get_flame_hitbox()
	var col3_rect := Rect2(120.0, 80.0, 40.0, 40.0)
	var inter := hb.intersection(col3_rect)
	var area: float = inter.size.x * inter.size.y
	_check(place_c == Vector2i(3, 2), "TV-RS7 half-tile x=100 places bomb in (3,2) (got %s)" % str(place_c))
	_check(area < 320.0, "TV-RS7 half-tile flame overlap %.1f px^2 < 320 px^2 (safe!)" % area)

	# Pressing against bomb at (3,2) stops at x=95 (Phase 2 +15px): overlap = 11*15 = 165 < 320 px^2
	bomber.position = Vector2(95.0, 119.0)
	var hb_b: Rect2 = bomber.get_flame_hitbox()
	var inter_b: Rect2 = hb_b.intersection(col3_rect)
	_check(inter_b.size.x * inter_b.size.y < 320.0, "TV-RS7 bomb-edge x=95 flame overlap %.1f px^2 < 320 px^2 (safe!)" % (inter_b.size.x * inter_b.size.y))
	bomber.free()

func _test_rs8_bomb_corner_assist() -> void:
	# TV-RS8: Corner assist around active bomb at (3, 2) from +15px bomb-edge x=95 (0x5931E3 -> 0x72C18E)
	var no_wall := func(_gx: int, _gy: int, _d: int, _fx: int, _fy: int) -> bool:
		return false
	var bomb_at_3_2 := func(gx: int, gy: int) -> bool:
		return gx == 3 and gy == 2
	var slid_up: Vector2 = CGOBomberClass.compute_corner_assist(Vector2(95.0, 100.0), 2, 6.0, 15, 13, no_wall, bomb_at_3_2, false)
	_check(slid_up.y < 100.0, "TV-RS8 Right bomb-edge x=95 slides Up around bomb at (3,2) (got %s)" % str(slid_up))

	# Vertical bomb-edge y=134 moving Down into bomb at (2, 3) with (1, 3) open -> slides Left
	var bomb_at_2_3 := func(gx: int, gy: int) -> bool:
		return gx == 2 and gy == 3
	var slid_l: Vector2 = CGOBomberClass.compute_corner_assist(Vector2(70.0, 134.0), 3, 6.0, 15, 13, no_wall, bomb_at_2_3, false)
	_check(slid_l.x < 70.0, "TV-RS8 Down bomb-edge y=134 slides Left around bomb at (2,3) (got %s)" % str(slid_l))
