class_name CGameStageController
extends RefCounted

## Pure, headless-testable match lifecycle & match-end controller (CA.exe CGameStage @ 0xe2534c).
## Covers timer/Hurry-Up/countdown (0x70A647, 0x71E5B5, 0x703F52),
## team-based match-end detection (0x70B57D), CComponent override (0x709969),
## and post-match survivor auto-rescue / mount dismount / cheer (0x709969, 0x7190C6).

const CComponentClass = preload("res://scripts/modes/c_component.gd")

const TICK_MS := 30
const HURRY_UP_FLASH_MS := 4000 # 0xFA0 @ 0x71e640
const HURRY_UP_SFX := 64 # 0x71e61a
const COUNTDOWN_TICK_SFX := 165 # 0x71e6e6 (10..5s)
const COUNTDOWN_FINAL_SFX := 256 # 0x71e6c3 (4s)
const SUDDEN_DEATH_BGM := 40 # 0x704002
const RESULT_SLIDE_DELAY_TICKS := 33 # 0x21 @ 0x6fcc93

var total_ms: int = 180000
var hurry_up_ms: int = 60000
var elapsed_ms: int = 0
var hurry_up_triggered: bool = false
var last_countdown_sec: int = 0
var match_over: bool = false
var input_locked: bool = false
var win_team: int = -1
var match_result: String = ""

func start_match(total_sec: int = 180, hurry_up_sec: int = 60) -> void:
	# From CGameStage::OnGameStart (0x70A647)
	total_ms = maxi(total_sec, 1) * 1000
	hurry_up_ms = clampi(hurry_up_sec, 0, total_sec) * 1000
	elapsed_ms = 0
	hurry_up_triggered = false
	last_countdown_sec = 0
	match_over = false
	input_locked = false
	win_team = -1
	match_result = ""

func get_remaining_ms() -> int:
	return maxi(total_ms - elapsed_ms, 0)

func get_remaining_seconds() -> float:
	return float(get_remaining_ms()) / 1000.0

func step_timer(dt_ms: int) -> Dictionary:
	# From CGameTimer::Update (0x71E5B5)
	if match_over:
		return {"hurry_up_now": false, "flash_digits": false, "countdown_sfx": 0, "remaining_ms": get_remaining_ms()}
	elapsed_ms = mini(elapsed_ms + maxi(dt_ms, 0), total_ms)
	var rem_ms: int = get_remaining_ms()
	var hurry_up_now: bool = false
	var flash_digits: bool = false
	var countdown_sfx: int = 0
	if rem_ms < hurry_up_ms:
		if not hurry_up_triggered:
			hurry_up_triggered = true
			hurry_up_now = true
		if rem_ms <= HURRY_UP_FLASH_MS:
			flash_digits = true
		var sec: int = rem_ms / 1000
		if sec >= 1 and sec <= 10:
			if last_countdown_sec == 0 or sec < last_countdown_sec:
				if last_countdown_sec == 4:
					# Transition 4s -> 3s plays 3-2-1 clip (SFX 256, 0x71e6b1)
					countdown_sfx = COUNTDOWN_FINAL_SFX
					last_countdown_sec = 1
				elif last_countdown_sec == 0 or last_countdown_sec > 4:
					# 10..4s plays tick SFX 165 (0x71e6d7)
					countdown_sfx = COUNTDOWN_TICK_SFX
					last_countdown_sec = sec
	return {
		"hurry_up_now": hurry_up_now,
		"flash_digits": flash_digits,
		"countdown_sfx": countdown_sfx,
		"remaining_ms": rem_ms,
	}

func evaluate_match_end(component: CComponentClass, players: Array, local_team_id: int, is_sandbox: bool = false) -> Dictionary:
	# From CGameStage::CheckMatchEndAndFinish (0x70B57D) & NotifySurvivorMatchEnd (0x709969)
	if match_over or is_sandbox or players.is_empty():
		return {"ended": false, "result": "", "win_team": -1, "reason": ""}
	var check: Dictionary = component.check_match_end(players, get_remaining_ms()) if component != null else {"ended": false}
	if not bool(check.get("ended", false)):
		return {"ended": false, "result": "", "win_team": -1, "reason": ""}
	match_over = true
	input_locked = true
	win_team = int(check.get("win_team", -1))
	if win_team < 0:
		match_result = "draw"
	elif win_team == local_team_id:
		match_result = "win"
	else:
		match_result = "loss"
	apply_post_match_bomber_states(players, win_team, component)
	if component != null:
		component.on_match_end(players, win_team)
	return {
		"ended": true,
		"result": match_result,
		"win_team": win_team,
		"reason": str(check.get("reason", "elimination")),
	}

func apply_post_match_bomber_states(players: Array, p_win_team: int, component: CComponentClass = null) -> void:
	# From 0x709969 (auto-rescue trapped winning survivor) & 0x7190C6 (dismount mounts & cheer)
	for pl in players:
		if pl == null:
			continue
		if bool(pl.alive):
			if component != null and component.on_pre_match_end_survivor(pl):
				continue
			if bool(pl.in_bubble) and (p_win_team < 0 or int(pl.team_id) == p_win_team):
				pl.rescue()
			if pl.mount != null:
				pl.destroy_mount()
			pl.cheer()
		else:
			if str(pl.action) != "die":
				pl.action = "die"
				pl._update_visuals()
