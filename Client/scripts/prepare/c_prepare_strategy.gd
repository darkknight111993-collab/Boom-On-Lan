class_name CPrepareStrategy
extends RefCounted
## Base strategy for CPrepareStage (CA.exe RTTI .?AVCPrepareStrategy@@ @ 0xe22788).
## Factory dispatches ComponentID + BonusMap flag per sub_6C0E47.

const MODE_CLOVER := 8
const MODE_STAGE_CLEAR := 14
const MODE_TUTORIAL := 15
const MODE_AI_BATTLE := 16
const MODE_RPG := 17
const MODE_SUPER_FIGHTER := 18
const MODE_ZZOLMAN := 19
const MODE_SUPER_FIGHTER2 := 21
const MODE_SUPER_FIGHTER_EX := 25
const MODE_HIDDEN_CATCH_SINGLE := 28
const MODE_HIDDEN_CATCH_TEAM := 29
const MODE_AI_BATTLE2 := 32

var component_id: int = 0
var strategy_id: String = "default"
var is_bonus_map: bool = false

func _init(p_component_id: int = 0, p_strategy_id: String = "default", p_is_bonus: bool = false) -> void:
	component_id = p_component_id
	strategy_id = p_strategy_id
	is_bonus_map = p_is_bonus

static func create_for_mode(p_component_id: int, p_is_bonus_map: bool = false) -> RefCounted:
	# Exact dispatch from CPrepareStage::CreateStrategy (sub_6C0E47)
	var self_cls := load("res://scripts/prepare/c_prepare_strategy.gd")
	if p_is_bonus_map:
		return self_cls.new(p_component_id, "bonus_map", true)
	match p_component_id:
		MODE_STAGE_CLEAR, MODE_ZZOLMAN:
			var cls := load("res://scripts/prepare/c_prepare_strategy_stage_clear.gd")
			return cls.new(p_component_id)
		MODE_TUTORIAL:
			return self_cls.new(p_component_id, "tutorial")
		MODE_AI_BATTLE:
			var ai_cls := load("res://scripts/prepare/c_prepare_strategy_ai_battle.gd")
			return ai_cls.new(p_component_id)
		MODE_AI_BATTLE2:
			var hero_cls := load("res://scripts/prepare/c_prepare_strategy_ca_hero.gd")
			return hero_cls.new(p_component_id)
		MODE_RPG:
			return self_cls.new(p_component_id, "rpg")
		MODE_SUPER_FIGHTER, MODE_SUPER_FIGHTER2, MODE_SUPER_FIGHTER_EX:
			return self_cls.new(p_component_id, "super_fighter")
		MODE_HIDDEN_CATCH_SINGLE, MODE_HIDDEN_CATCH_TEAM:
			return self_cls.new(p_component_id, "hidden_catch")
		_:
			var def_cls := load("res://scripts/prepare/c_prepare_strategy_default.gd")
			return def_cls.new(p_component_id)

static func resolve_background(p_component_id: int, channel_strategy: String = "normal") -> String:
	# Exact background selection from CPrepareStage::ResolveBackground (sub_6C3C22)
	if channel_strategy == "ladder":
		return "Prepare/CAStageLadder_1"
	if channel_strategy == "guild":
		return "Prepare/CAStageGuild_1"
	if channel_strategy == "square" or channel_strategy == "special":
		return "Prepare/CAStageSquare_1"
	if p_component_id == MODE_STAGE_CLEAR or p_component_id == MODE_ZZOLMAN:
		return "Prepare/CAStageMonster_1"
	if p_component_id == MODE_RPG:
		return "RPG/CAStagePrepare"
	return "Prepare/CAStage_1"

func get_background_sprite(channel_strategy: String = "normal") -> String:
	return resolve_background(component_id, channel_strategy)

func get_primary_button_sprite(is_host: bool) -> String:
	# Exact Host/Guest switch from sub_6C36C7 (0x6c38ec..0x6c3947)
	return "Prepare/PRE_Bt_Start" if is_host else "Prepare/PRE_Bt_Ready"

func get_slot_toggle_sprite(is_closed: bool, _slot_idx: int = -1) -> String:
	# Exact open/close switch from sub_6C36C7 (0x6c376f..0x6c3776)
	return "Prepare/PRE_Bt_Slot-Open" if is_closed else "Prepare/PRE_Bt_Slot-Close"

func get_team_picker_mode(_team_arrange: int = 0) -> String:
	if component_id == MODE_CLOVER:
		return "clover2"
	if strategy_id in ["tutorial", "bonus_map", "rpg"]:
		return "none"
	return "basic8"

func requires_multiple_teams() -> bool:
	return strategy_id not in ["stage_clear", "tutorial", "bonus_map", "rpg"]

func allows_map_select() -> bool:
	# Tutorial disables map select (sub_6C36C7 @ 0x6c384d)
	return component_id != MODE_TUTORIAL

func get_max_slots() -> int:
	return 8

const PVE_SOLO_MODES: Array[int] = [14, 16, 17, 19, 22, 32, 33]
const PVE_SOLO_GROUPS: Array[int] = [96, 107, 116, 118, 121, 124, 127, 129, 131, 132, 134, 136]
const TWO_PLAYER_ONE_TEAM_GROUPS: Array[int] = [137, 243]

const NEW_MAP_TOOLTIPS: Dictionary = {
	1: "Prepare/PRE_NewMapTooltip",
	2: "Prepare/PRE_NewMapTooltipZombie",
	3: "Prepare/PRE_NewMapTooltipGoldWriggle",
	4: "Prepare/PRE_NewMapTooltipClover",
	5: "Prepare/PRE_NewMapTooltipMonGolem",
	7: "Prepare/PRE_NewMapTooltipMonGolemRun",
}

static func get_new_map_tooltip_sprite(tooltip_idx: int) -> String:
	# Exact table from sub_C0193F (dword_E3DAE0)
	return str(NEW_MAP_TOOLTIPS.get(tooltip_idx, ""))

# Exact CPrepareStage::RenderRoomHeader (0x6C1B9E -> 0x6C1E34): Prepare/PRE_Img mode icon at (300, 61)
const HEADER_MODE_ICON_FRAMES: Dictionary = {
	0: 18,
	10: 20,
	11: 21,
	12: 19,
	13: 22,
	16: 23,
	18: 24,
	21: 24,
	25: 24,
}

# Exact CPrepareStage::RenderRoomHeader (0x6C1B9E -> 0x6C1E88): Prepare/PRE_Img team-arrange icon at (323, 61)
const HEADER_ARRANGE_ICON_FRAMES: Dictionary = {
	0: 14,
	1: 13,
	2: 25,
}

static func get_header_mode_icon_frame(comp_id: int) -> int:
	return int(HEADER_MODE_ICON_FRAMES.get(comp_id, -1))

static func get_header_arrange_icon_frame(team_arrange: int) -> int:
	return int(HEADER_ARRANGE_ICON_FRAMES.get(team_arrange, 14))

static func get_basic8_team_pos(idx: int) -> Vector2:
	# Exact dword_E3D5A0: x = 486 + 36*i, y = 280
	return Vector2(486 + clampi(idx, 0, 7) * 36, 280)

static func get_team4_pos(idx: int) -> Vector2:
	# Exact dword_E3D620: x = 486 + 72*i, y = 280
	return Vector2(486 + clampi(idx, 0, 3) * 72, 280)

static func get_min_players_and_teams(group_id: int, p_mode_id: int, team_arrange: int = 0) -> Vector2i:
	# Exact GetMinStartPlayersAndTeams from sub_988F2D + sub_988AA8 (89..98)
	var min_players := 2
	var min_teams := 2
	var is_solo_group := (group_id >= 89 and group_id <= 98) or PVE_SOLO_GROUPS.has(group_id)
	if is_solo_group or PVE_SOLO_MODES.has(p_mode_id):
		min_players = 1
		min_teams = 1
	elif TWO_PLAYER_ONE_TEAM_GROUPS.has(group_id):
		min_players = 2
		min_teams = 1
	if team_arrange == 2:
		# Auto-team balances teams at match start (0x988fe5)
		min_teams = 1
		min_players = maxi(min_players, 2)
	return Vector2i(min_players, min_teams)

func validate_start(active_team_ids: Array[int], is_host: bool, all_guests_ready: bool, group_id: int = 0, team_arrange: int = 0) -> Dictionary:
	if not is_host:
		return {"ok": false, "error": "Chỉ chủ phòng mới có thể bắt đầu trận đấu!"}
	if not all_guests_ready:
		return {"ok": false, "error": "Chưa phải tất cả người chơi đều đã sẵn sàng!"}
	var req: Vector2i = get_min_players_and_teams(group_id, component_id, team_arrange)
	if active_team_ids.size() < req.x:
		return {"ok": false, "error": "Cần ít nhất %d người chơi để bắt đầu trận đấu!" % req.x}
	if req.y >= 2:
		var uniq := {}
		for t in active_team_ids:
			uniq[t] = true
		if uniq.size() < req.y:
			return {"ok": false, "error": "Phải có ít nhất 2 đội mới có thể bắt đầu trận đấu!"}
	return {"ok": true, "error": ""}
