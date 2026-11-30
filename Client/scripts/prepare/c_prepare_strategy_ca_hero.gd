class_name CPrepareStrategyCAHero
extends "res://scripts/prepare/c_prepare_strategy.gd"
## AI Battle Season 2 / CAHero waiting room strategy (CA.exe RTTI .?AVCPrepareStrategyCAHero@@ @ 0xe22760, ctor 0x4220F1).

const TAUNT_TIMER_COUNT := 20
const TAUNT_MIN_MS := 10000
const TAUNT_RANGE_MS := 20000 # rand() % 20000 + 10000 (0x422732)

var taunt_timers_ms: Array[int] = []

func _init(p_component_id: int = MODE_AI_BATTLE2) -> void:
	super._init(p_component_id, "ca_hero", false)
	taunt_timers_ms = roll_taunt_timers()

func requires_multiple_teams() -> bool:
	return false

func get_lev_flag_sprite() -> String:
	# Exact CPrepareStrategyCAHero::LoadLevFlag (0x421A73)
	return "Prepare/AIBattle_Lev_Flag"

func get_slot_toggle_sprite(is_closed: bool, slot_idx: int = -1) -> String:
	# Max 4 human players (top row 0..3), bottom row 4..7 are AI slots
	if is_closed and slot_idx >= 4 and slot_idx <= 7:
		return "Prepare/PRE_Bt_Slot-AlBattle_Open"
	return super.get_slot_toggle_sprite(is_closed, slot_idx)

static func roll_taunt_timers(count: int = TAUNT_TIMER_COUNT, rng: RandomNumberGenerator = null) -> Array[int]:
	# Exact CPrepareStrategyCAHero::InitUI (0x42272E..0x422746): 20 timers in [10000, 30000) ms
	var out: Array[int] = []
	for _i in range(count):
		var v: int = rng.randi_range(TAUNT_MIN_MS, TAUNT_MIN_MS + TAUNT_RANGE_MS - 1) if rng != null else (randi() % TAUNT_RANGE_MS + TAUNT_MIN_MS)
		out.append(v)
	return out

static func get_season2_popup_layout(slot_idx: int) -> Dictionary:
	var ai_cls := load("res://scripts/prepare/c_prepare_strategy_ai_battle.gd")
	return ai_cls.get_popup_layout(slot_idx, 2)
