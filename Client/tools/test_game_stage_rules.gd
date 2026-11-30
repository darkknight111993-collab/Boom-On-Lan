extends SceneTree

const CGameStageControllerClass = preload("res://scripts/modes/c_game_stage_controller.gd")
const CDefaultComponentClass = preload("res://scripts/modes/c_default_component.gd")
const CComponentClass = preload("res://scripts/modes/c_component.gd")
const CGOBomberClass = preload("res://scripts/objects/cgo_bomber.gd")

class CustomOverrideComponent extends CComponentClass:
	var force_win_team: int = -1
	func check_match_end(_players: Array, _remaining_ms: int) -> Dictionary:
		if force_win_team >= 0:
			return {"ended": true, "win_team": force_win_team, "reason": "custom_goal"}
		return {"ended": false, "win_team": -1, "reason": ""}

func _make_bomber(pid: int, tid: int) -> Node:
	var b := CGOBomberClass.new()
	b.setup(pid, "P%d" % pid, "Character/C00", pid + 1, 1, Color.RED)
	b.team_id = tid
	b.start_ticks = 0
	return b

func _init() -> void:
	print("[TEST] Running CGameStageController & CDefaultComponent tests (TV-GS1..TV-GS5)...")
	var ctrl := CGameStageControllerClass.new()
	var comp := CDefaultComponentClass.new()

	# TV-GS1: Classic 2v2 team elimination (0x70B57D)
	ctrl.start_match(180, 60)
	var p0: Node = _make_bomber(0, 0)
	var p1: Node = _make_bomber(1, 0)
	var p2: Node = _make_bomber(2, 1)
	var p3: Node = _make_bomber(3, 1)
	var all_p: Array = [p0, p1, p2, p3]
	p2.pop_kill()
	var r1: Dictionary = ctrl.evaluate_match_end(comp, all_p, 0)
	assert(not bool(r1.ended), "TV-GS1: 2 teams still alive -> match must continue")
	p3.pop_kill()
	var r2: Dictionary = ctrl.evaluate_match_end(comp, all_p, 0)
	assert(bool(r2.ended) and r2.win_team == 0 and r2.result == "win" and ctrl.input_locked, "TV-GS1: Team 0 wins when Team 1 eliminated")
	print("  [PASS] TV-GS1: Classic 2v2 team elimination verified (0x70B57D)")

	# TV-GS2: 0 alive teams & Time Over -> Draw (0x70B7C2)
	ctrl.start_match(10, 5)
	var d0: Node = _make_bomber(0, 0)
	var d1: Node = _make_bomber(1, 1)
	ctrl.step_timer(10000)
	var r_time: Dictionary = ctrl.evaluate_match_end(comp, [d0, d1], 0)
	assert(bool(r_time.ended) and r_time.result == "draw" and r_time.win_team == -1 and r_time.reason == "time_over", "TV-GS2: Time over -> draw")
	ctrl.start_match(180, 60)
	d0.pop_kill()
	d1.pop_kill()
	var r_both: Dictionary = ctrl.evaluate_match_end(comp, [d0, d1], 0)
	assert(bool(r_both.ended) and r_both.result == "draw" and r_both.win_team == -1, "TV-GS2: 0 alive teams -> draw")
	print("  [PASS] TV-GS2: Time over & mutual elimination draw verified (0x70B7C2)")

	# TV-GS3: Winner auto-rescue from bubble & mount dismount (0x709969 / 0x7190C6)
	ctrl.start_match(180, 60)
	var w0: Node = _make_bomber(0, 0)
	var w1: Node = _make_bomber(1, 0)
	var l0: Node = _make_bomber(2, 1)
	w0.trap_in_bubble()
	w1.equip_mount("Airship")
	l0.pop_kill()
	var r3: Dictionary = ctrl.evaluate_match_end(comp, [w0, w1, l0], 0)
	assert(bool(r3.ended) and r3.result == "win", "TV-GS3: Team 0 wins")
	assert(not bool(w0.in_bubble) and w0.action == "hurrah", "TV-GS3: Trapped winner auto-rescued & cheered (0x709969)")
	assert(w1.mount == null and w1.action == "hurrah", "TV-GS3: Mounted winner dismounted & cheered (0x7190C6)")
	print("  [PASS] TV-GS3: Winner bubble auto-rescue, mount dismount & cheer verified (0x709969/0x7190C6)")

	# TV-GS4: Hurry-Up, 4s flash & 10..4s countdown SFX (0x71E5B5)
	ctrl.start_match(180, 60)
	var ev_pre: Dictionary = ctrl.step_timer(119000) # 61s left
	assert(not bool(ev_pre.hurry_up_now), "TV-GS4: No hurry-up at 61s")
	var ev_hu: Dictionary = ctrl.step_timer(1500) # 59.5s left
	assert(bool(ev_hu.hurry_up_now) == true, "TV-GS4: Hurry-up triggers once below 60s")
	var ev_hu2: Dictionary = ctrl.step_timer(500) # 59s left
	assert(not bool(ev_hu2.hurry_up_now), "TV-GS4: Hurry-up does not re-trigger")
	var ev_10: Dictionary = ctrl.step_timer(49000) # 10s left
	assert(int(ev_10.countdown_sfx) == CGameStageControllerClass.COUNTDOWN_TICK_SFX, "TV-GS4: 10s emits tick SFX 165")
	var ev_4: Dictionary = ctrl.step_timer(6000) # 4s left
	assert(bool(ev_4.flash_digits) and int(ev_4.countdown_sfx) == CGameStageControllerClass.COUNTDOWN_TICK_SFX, "TV-GS4: 4s flashes digits & emits tick SFX 165 (0x71e6d7)")
	var ev_3: Dictionary = ctrl.step_timer(1000) # 3s left (4 -> 3 transition)
	assert(bool(ev_3.flash_digits) and int(ev_3.countdown_sfx) == CGameStageControllerClass.COUNTDOWN_FINAL_SFX, "TV-GS4: 4->3s transition emits final 3-2-1 SFX 256 (0x71e6b1)")
	var ev_2: Dictionary = ctrl.step_timer(1000) # 2s left
	assert(bool(ev_2.flash_digits) and int(ev_2.countdown_sfx) == 0, "TV-GS4: 2s does not re-emit SFX 256")
	print("  [PASS] TV-GS4: Hurry-Up, 4s flash & 10..4s (165) / 3s (256) countdown SFX verified (0x71E5B5)")

	# TV-GS5: Custom CComponent override (0x709969)
	ctrl.start_match(180, 60)
	var custom := CustomOverrideComponent.new(99, null)
	var c0: Node = _make_bomber(0, 0)
	var c1: Node = _make_bomber(1, 1)
	assert(not bool(ctrl.evaluate_match_end(custom, [c0, c1], 0).ended), "TV-GS5: Custom component keeps match alive")
	custom.force_win_team = 1
	var r5: Dictionary = ctrl.evaluate_match_end(custom, [c0, c1], 0)
	assert(bool(r5.ended) and r5.win_team == 1 and r5.result == "loss", "TV-GS5: Custom component override ends match")
	print("  [PASS] TV-GS5: Mode component override verified (0x709969)")

	for n in [p0, p1, p2, p3, d0, d1, w0, w1, l0, c0, c1]:
		n.free()
	print("[TEST] ALL GAME STAGE & MATCH RULE TESTS PASSED!")
	quit(0)
