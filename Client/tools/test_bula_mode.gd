extends SceneTree

## Headless verification for Bula Mode (CBulaComponent @ 0x742F22).
## Covers TV-BU1..TV-BU3 + factory & Mummy warning tier.

const CComponentClass = preload("res://scripts/modes/c_component.gd")
const CBulaComponentClass = preload("res://scripts/modes/c_bula_component.gd")

var _failures: int = 0

func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures += 1
		printerr("[FAIL] ", msg)
	else:
		print("[PASS] ", msg)

func _initialize() -> void:
	_test_tv_bu1_sub_grid_formula()
	_test_tv_bu2_eat_and_respawn()
	_test_tv_bu3_uncatchable_lead_and_warning()
	_test_factory()

	if _failures > 0:
		printerr("FAILED: %d assertion(s) failed." % _failures)
		quit(1)
	else:
		print("ALL BULA MODE TESTS PASSED.")
		quit(0)

func _test_tv_bu1_sub_grid_formula() -> void:
	# From sub_743362 (0x7433bd..0x7433e8): (px=53, py=54) -> (5, 2)
	var sc: Vector2i = CBulaComponentClass.pixel_to_sub_cell(53, 54)
	_assert(sc == Vector2i(5, 2), "TV-BU1: pixel_to_sub_cell(53, 54) == (5, 2)")

func _test_tv_bu2_eat_and_respawn() -> void:
	var comp = CBulaComponentClass.new()
	_assert(comp.respawn_delay_ms == 4000, "TV-BU2: default respawn_delay_ms == 4000 (0x742FA5)")
	var long_comp = CBulaComponentClass.new(null, true)
	_assert(long_comp.respawn_delay_ms == 6000, "TV-BU2: alternate respawn_delay_ms == 6000 (0x742F9E)")

	var cells: Array[Vector2i] = [Vector2i(5, 2), Vector2i(6, 2)]
	comp.init_bula_grid(cells)
	_assert(comp.remaining_bula == 2, "TV-BU2: init remaining_bula == 2")
	_assert(comp.try_eat_at_pixel(53, 54, 0) == true, "TV-BU2: eating edible Bula at (53,54) succeeds")
	_assert(comp.remaining_bula == 1 and int(comp.team_scores.get(0, 0)) == 1, "TV-BU2: team 0 score=1, remaining=1")
	_assert(comp.try_eat_at_pixel(53, 54, 0) == false, "TV-BU2: re-eating already eaten cell returns false")

	comp.queue_player_respawn(1)
	_assert(comp.step_respawns(3000.0).is_empty(), "TV-BU2: player 1 not respawned at 3000ms")
	var ready: Array[int] = comp.step_respawns(1000.0)
	_assert(ready == [1], "TV-BU2: player 1 respawns cleanly at 4000ms")

func _test_tv_bu3_uncatchable_lead_and_warning() -> void:
	var comp = CBulaComponentClass.new()
	comp.total_bula = 19
	comp.remaining_bula = 5
	comp.team_scores = {0: 10, 1: 4}
	var out: Dictionary = comp.evaluate_uncatchable_teams([0, 1])
	_assert(bool(out.get(1, false)) == true and bool(out.get(0, false)) == false, "TV-BU3: team 1 (5+4=9 < 10) flagged uncatchable (0x74591b)")

	# InnerSoul Mummy warning threshold >= 4 (0x743D62)
	_assert(CBulaComponentClass.compute_inner_soul_tier(15, 20, false) == 3, "TV-BU3: tier 3 before hurry_up")
	_assert(CBulaComponentClass.compute_inner_soul_tier(15, 20, true) == 4, "TV-BU3: tier 4 during hurry_up triggers warning")

func _test_factory() -> void:
	var c := CComponentClass.create_for_mode(CComponentClass.MODE_BULA)
	_assert(c is CBulaComponentClass, "Factory creates CBulaComponent for MODE_BULA (2)")
