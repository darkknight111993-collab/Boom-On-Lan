class_name CBulaComponent
extends "res://scripts/modes/c_component.gd"

## Bula Mode (MODE_BULA = 2): 3x2 sub-tile Bula collectible grid, 4s/6s player respawn,
## Mummy/Bat patrol hazards, and mathematical uncatchable-lead elimination.
## Ported from CA.exe CBulaComponent (0x742F22, vtable 0xc57c54).

signal bula_eaten(sub_cell: Vector2i, team_id: int, team_score: int, remaining: int)
signal player_respawned(player_id: int)
signal ghost_warning_triggered(speed_tier: int)
signal team_eliminated_uncatchable(team_id: int)
signal bula_match_finished(win_team: int)

const BULA_EMPTY := 0
const BULA_EDIBLE := 1
const BULA_EATEN := 2

const RESPAWN_DELAY_DEFAULT_MS := 4000 # 0x742FA5
const RESPAWN_DELAY_LONG_MS := 6000    # 0x742F9E (when sub_8DADA3() is true)
const OUTER_SOUL_BAT_SPEED := 70       # 0x747AA8
const INNER_SOUL_WARN_TIER := 4        # 0x743D62 (SFX 27 Ntc_BulaGhostWarning)

var respawn_delay_ms: int = RESPAWN_DELAY_DEFAULT_MS
var sub_cols: int = 45 # 15 * 3
var sub_rows: int = 26 # 13 * 2
var bula_grid: Dictionary = {} # Vector2i(sub_col, sub_row) -> BULA_EMPTY|BULA_EDIBLE|BULA_EATEN
var total_bula: int = 0
var remaining_bula: int = 0
var team_scores: Dictionary = {}      # team_id -> int
var uncatchable_teams: Dictionary = {} # team_id -> bool
var respawn_timers: Dictionary = {}   # player_id -> remaining_ms (float)
var hurry_up: bool = false
var ghost_warned: bool = false
var match_finished: bool = false

func _init(p_stage: Node = null, use_long_respawn: bool = false) -> void:
	super._init(MODE_BULA, p_stage)
	respawn_delay_ms = RESPAWN_DELAY_LONG_MS if use_long_respawn else RESPAWN_DELAY_DEFAULT_MS

static func pixel_to_sub_cell(px: int, py: int) -> Vector2i:
	# Exact integer formula from sub_743362 (0x7433bd..0x7433e8)
	var tile_x := px / 40
	var sub_x := (px % 40) / 13
	var sub_col := tile_x * 3 + sub_x + 1
	var sub_row := ((py - 34) / 20) + 1
	return Vector2i(sub_col, sub_row)

static func compute_inner_soul_tier(eaten_count: int, p_total_bula: int, is_hurry_up: bool) -> int:
	# From sub_743AF8 (0x743d31..0x743d50)
	var tier := 0
	if p_total_bula > 0 and eaten_count >= 0:
		tier = (eaten_count * 4) / p_total_bula
	if is_hurry_up:
		tier += 1
	return tier

func init_bula_grid(edible_sub_cells: Array[Vector2i], p_sub_cols: int = 45, p_sub_rows: int = 26) -> void:
	sub_cols = p_sub_cols
	sub_rows = p_sub_rows
	bula_grid.clear()
	team_scores.clear()
	uncatchable_teams.clear()
	respawn_timers.clear()
	hurry_up = false
	ghost_warned = false
	match_finished = false
	for sc in edible_sub_cells:
		bula_grid[sc] = BULA_EDIBLE
	total_bula = bula_grid.size()
	remaining_bula = total_bula

func try_eat_at_pixel(px: int, py: int, team_id: int) -> bool:
	var sc := pixel_to_sub_cell(px, py)
	if int(bula_grid.get(sc, BULA_EMPTY)) != BULA_EDIBLE:
		return false
	bula_grid[sc] = BULA_EATEN
	remaining_bula = maxi(0, remaining_bula - 1)
	team_scores[team_id] = int(team_scores.get(team_id, 0)) + 1
	bula_eaten.emit(sc, team_id, int(team_scores[team_id]), remaining_bula)

	var tier := compute_inner_soul_tier(total_bula - remaining_bula, total_bula, hurry_up)
	if tier >= INNER_SOUL_WARN_TIER and not ghost_warned:
		ghost_warned = true
		ghost_warning_triggered.emit(tier)

	if remaining_bula == 0 and not match_finished:
		match_finished = true
		bula_match_finished.emit(get_leading_team())
	return true

func queue_player_respawn(player_id: int) -> void:
	# From sub_74368C (0x7436b7)
	respawn_timers[player_id] = float(respawn_delay_ms)

func step_respawns(delta_ms: float) -> Array[int]:
	# From sub_744174 (0x7441e7..0x74424d)
	var ready: Array[int] = []
	for pid in respawn_timers.keys():
		var rem: float = float(respawn_timers[pid]) - delta_ms
		if rem <= 0.0:
			ready.append(int(pid))
		else:
			respawn_timers[pid] = rem
	for pid in ready:
		respawn_timers.erase(pid)
		player_respawned.emit(pid)
	return ready

func evaluate_uncatchable_teams(active_teams: Array[int]) -> Dictionary:
	# Exact mathematical elimination rule from sub_745804 (0x74587b..0x74592a)
	var max_score := 0
	for t in active_teams:
		max_score = maxi(max_score, int(team_scores.get(t, 0)))
	for t in active_teams:
		var score := int(team_scores.get(t, 0))
		var is_out := (remaining_bula + score) < max_score
		var was_out := bool(uncatchable_teams.get(t, false))
		uncatchable_teams[t] = is_out
		if is_out and not was_out:
			team_eliminated_uncatchable.emit(t)
	return uncatchable_teams

func get_leading_team() -> int:
	var best_team := -1
	var best_score := -1
	for t in team_scores.keys():
		var s := int(team_scores[t])
		if s > best_score:
			best_score = s
			best_team = int(t)
	return best_team
