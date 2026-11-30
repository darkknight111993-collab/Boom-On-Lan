class_name CAIBattleComponent
extends "res://scripts/modes/c_component.gd"

## AI Battle / CAHero Game Mode Component (CA.exe RTTI .?AVCAIBattleComponent@@ @ 0xe25ab8,
## ctor 0x785845, Update 0x784954). Owns CGridMan, CAIBattleBalancer, and CAIBattlePlayer list.

const CGridManClass = preload("res://scripts/ai/c_grid_man.gd")
const CAIPlayerClass = preload("res://scripts/ai/c_ai_player.gd")
const CComponentAddOnAIClass = preload("res://scripts/modes/c_component_addon_ai.gd")

const STARTUP_DELAY_TICKS := CComponentAddOnAIClass.AI_STARTUP_DELAY_TICKS # 76 (0x4C @ 0x78499e)

var grid_man: CGridManClass = CGridManClass.new()
var balancer: CAIPlayerClass.CAIBattleBalancer = CAIPlayerClass.CAIBattleBalancer.new()
var ai_players: Dictionary = {} # player_id -> CAIBattlePlayer
var startup_ticks: int = 0      # this[16]
var all_humans_dead_sent: bool = false # this[18]

func _init(p_mode_id: int = MODE_AI_BATTLE, p_stage: Node = null) -> void:
	super._init(p_mode_id, p_stage)

func reset_match(cols: int, rows: int) -> void:
	grid_man.resize(cols, rows)
	balancer.clear()
	ai_players.clear()
	startup_ticks = 0
	all_humans_dead_sent = false

func register_ai_player(slot_index: int, player_id: int, ai_level: int) -> CAIPlayerClass.CAIBattlePlayer:
	var ap := CAIPlayerClass.CAIBattlePlayer.new(slot_index, player_id, ai_level, grid_man)
	ai_players[player_id] = ap
	return ap

func is_ai_frozen() -> bool:
	return startup_ticks < STARTUP_DELAY_TICKS

func step_component_tick(alive_humans: int, player_contexts: Dictionary, now_tick: int, now_ms: int) -> Dictionary:
	# Exact sub_784954: 76-tick startup freeze -> all-humans-dead Event 6 -> update AI players & balancer
	startup_ticks += 1
	var actions: Dictionary = {}
	if startup_ticks < STARTUP_DELAY_TICKS:
		return actions
	if alive_humans <= 0 and not all_humans_dead_sent:
		all_humans_dead_sent = true
		for pid in ai_players.keys():
			var ap: CAIPlayerClass.CAIBattlePlayer = ai_players[pid]
			ap.send_event(6, player_contexts.get(pid, {}), now_tick)
	for pid in ai_players.keys():
		var ap: CAIPlayerClass.CAIBattlePlayer = ai_players[pid]
		var ctx: Dictionary = player_contexts.get(pid, {})
		if ctx.is_empty():
			continue
		var act: int = ap.update(ctx, now_tick)
		actions[pid] = {"action": act, "item": ap.last_requested_item, "goal_id": ap.get_active_goal_id()}
		balancer.update_player(pid, ctx.get("pos", Vector2.ZERO), ap.get_active_goal_id(), bool(ctx.get("in_bubble", false)), now_ms)
	return actions
