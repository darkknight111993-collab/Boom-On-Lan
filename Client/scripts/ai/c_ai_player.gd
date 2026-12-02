class_name CAIPlayer
extends RefCounted

## Core AI Player brain (CA.exe RTTI .?AVCAIPlayer@@ @ 0xe422a4, Update 0x7929E9,
## UpdateEvent 0x7927C6) + CAIBattlePlayer (0xe41ebc), CAIBattleBalancer (0xe41cf8),
## and CAIMonsterAdapter (0xe41304, NpcType 29..30 @ 0x7BD3D0).

const CGridManClass = preload("res://scripts/ai/c_grid_man.gd")
const CAIGoalClass = preload("res://scripts/ai/c_ai_goal.gd")
const CComponentAddOnAIClass = preload("res://scripts/modes/c_component_addon_ai.gd")

const PATH_RECHECK_TICKS := 33 # 0x21 @ 0x792834

var player_id: int = -1
var ai_level: int = 0
var grid_man: CGridManClass = null
var think: CAIGoalClass.CAIGoalThink = null
var last_danger_gen: int = -1
var last_path_check_tick: int = 0
var bomb_ready_tick: int = 0
var last_requested_item: String = ""
var last_requested_spring_dir: int = -1

func _init(p_player_id: int = -1, p_ai_level: int = 0, p_grid: CGridManClass = null, is_tutorial: bool = false, disable_fight: bool = false) -> void:
	player_id = p_player_id
	ai_level = p_ai_level
	grid_man = p_grid
	think = CAIGoalClass.CAIGoalThink.new(is_tutorial, disable_fight)

func get_active_goal_id() -> int:
	var g: CAIGoalClass = think.get_active_subgoal() if think != null else null
	return g.goal_id if g != null else 0

func send_event(msg_id: int, ctx: Dictionary, now_tick: int) -> bool:
	if think == null:
		return false
	var enriched: Dictionary = ctx
	if grid_man != null and not enriched.has("grid"):
		enriched = ctx.duplicate()
		enriched["grid"] = grid_man
	return think.handle_message(msg_id, enriched, now_tick)

func update_event(ctx: Dictionary, now_tick: int) -> void:
	# Exact sub_7927C6 (CAIPlayer::UpdateEvent)
	if grid_man == null or think == null:
		return
	if get_active_goal_id() == CAIGoalClass.GOAL_AVOID_STALKER:
		return
	var hb: Rect2 = ctx.get("hitbox", Rect2())
	var in_danger: bool = grid_man.is_hitbox_in_danger(hb, now_tick)
	if in_danger:
		if last_danger_gen != grid_man.bomb_gen:
			last_danger_gen = grid_man.bomb_gen
			think.handle_message(1, ctx, now_tick)
	elif (now_tick - last_path_check_tick) > PATH_RECHECK_TICKS:
		last_path_check_tick = now_tick
		var active: CAIGoalClass = think.get_active_subgoal()
		if active is CAIGoalClass.CAIGoalComposite:
			var sub: CAIGoalClass = (active as CAIGoalClass.CAIGoalComposite).get_active_subgoal()
			if sub is CAIGoalClass.CAIGoalMove:
				var mv := sub as CAIGoalClass.CAIGoalMove
				if not mv.path.is_empty() and not grid_man.is_path_valid(ctx.get("cell", Vector2i.ZERO), mv.path, now_tick, mv.allow_danger, mv.allow_push_box):
					think.handle_message(3, ctx, now_tick)

func update(ctx: Dictionary, now_tick: int) -> int:
	# Exact sub_7929E9 (CAIPlayer::Update): returns action bitmask
	# 0x0F move (1..4 -> L/U/R/D), 0x10 bomb, 0x20 item, 0x1000 stop, 0x2000 wait
	last_requested_item = ""
	last_requested_spring_dir = -1
	if not bool(ctx.get("alive", true)) or think == null:
		return 0
	var enriched: Dictionary = ctx
	if not enriched.has("grid"):
		enriched = ctx.duplicate()
		enriched["grid"] = grid_man
	var eff_level: int = 0 if think.abilities_nerfed else ai_level
	var want_flags: Array = CComponentAddOnAIClass.get_level_abilities(eff_level).get("flags", [])
	if not enriched.has("ability_flags") or (think.abilities_nerfed and enriched["ability_flags"] != want_flags):
		if enriched == ctx:
			enriched = ctx.duplicate()
		enriched["ability_flags"] = want_flags
	if not enriched.has("ai_level") or int(enriched["ai_level"]) != eff_level:
		if enriched == ctx:
			enriched = ctx.duplicate()
		enriched["ai_level"] = eff_level

	update_event(enriched, now_tick)
	var res: Dictionary = think.process(enriched, now_tick)
	var action: int = int(res.get("action", 0))
	last_requested_item = think.requested_item
	last_requested_spring_dir = think.requested_spring_dir
	if not last_requested_item.is_empty():
		action |= CComponentAddOnAIClass.ACTION_ITEM
	# Gate bomb placement by cooldown timer (0x792a9a..0x792b39)
	if (action & CComponentAddOnAIClass.ACTION_BOMB) != 0:
		if now_tick < bomb_ready_tick:
			action &= ~CComponentAddOnAIClass.ACTION_BOMB
		else:
			var delay_t: int = CComponentAddOnAIClass.get_think_delay_ticks(eff_level, now_tick)
			bomb_ready_tick = now_tick + maxi(1, delay_t)
	return action


## AI Battle bomber player wrapper (CAIBattlePlayer 0xe41ebc).
class CAIBattlePlayer extends CAIPlayer:
	var slot_index: int = -1

	func _init(p_slot: int = -1, p_player_id: int = -1, p_ai_level: int = 0, p_grid: CGridManClass = null) -> void:
		slot_index = p_slot
		super._init(p_player_id, p_ai_level, p_grid, false, false)


## 10-second stuck-bot watchdog (CAIBattleBalancer 0xe41cf8, 0x791E40 -> 0x791CBC -> 0x791959).
class CAIBattleBalancer extends RefCounted:
	const STUCK_THRESHOLD_MS := 10000 # 0x2710 @ 0x7919b9

	var _records: Dictionary = {} # player_id -> {pos: Vector2, last_move_ms: int, stuck: bool}

	func update_player(player_id: int, pos: Vector2, goal_id: int, in_bubble: bool, now_ms: int) -> bool:
		# Returns true if player exceeded 10s without moving outside Wait(13)/AvoidStalker(11)/Bubble
		if not _records.has(player_id):
			_records[player_id] = {"pos": pos, "last_move_ms": now_ms, "stuck": false}
			return false
		var rec: Dictionary = _records[player_id]
		var moved: bool = (rec.pos as Vector2) != pos
		if moved or goal_id == CAIGoalClass.GOAL_WAIT or goal_id == CAIGoalClass.GOAL_AVOID_STALKER or in_bubble:
			rec.pos = pos
			rec.last_move_ms = now_ms
			rec.stuck = false
			return false
		if (now_ms - int(rec.last_move_ms)) > STUCK_THRESHOLD_MS:
			rec.stuck = true
			return true
		return false

	func clear() -> void:
		_records.clear()


## Monster Arena NPC -> CAIPlayer adapter (CAIMonsterAdapter 0xe41304, ctor 0x757552,
## attach 0x7BE8B4, filter sub_7BD3D0: NpcType in 29..30).
class CAIMonsterAdapter extends RefCounted:
	var npc_type: int = -1
	var ai_player: RefCounted = null

	static func supports_npc_type(p_npc_type: int) -> bool:
		# Exact sub_7BD3D0: a1 >= 29 && a1 <= 30
		return p_npc_type >= 29 and p_npc_type <= 30

	func attach_monster(p_npc_type: int, p_uid: int, p_ai_level: int, p_grid: CGridManClass) -> bool:
		if not supports_npc_type(p_npc_type):
			return false
		npc_type = p_npc_type
		var ap_script: GDScript = load("res://scripts/ai/c_ai_player.gd") as GDScript
		ai_player = ap_script.new(p_uid, p_ai_level, p_grid)
		return true

	func update(ctx: Dictionary, now_tick: int) -> int:
		return int(ai_player.call("update", ctx, now_tick)) if ai_player != null else 0
