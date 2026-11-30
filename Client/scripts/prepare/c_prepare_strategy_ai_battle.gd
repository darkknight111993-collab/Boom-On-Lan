class_name CPrepareStrategyAIBattle
extends "res://scripts/prepare/c_prepare_strategy.gd"
## AI Battle waiting room strategy (CA.exe RTTI .?AVCPrepareStrategyAIBattle@@ @ 0xe3dd28, ctor 0x6D2C1D).
## Handles Season 1 (ai_season=0) and Season 2 (ai_season=1) per prepare_strategy_ai_battle.md.

const AI_SLOT_MIN := 4
const AI_SLOT_MAX := 7
const AI_CHAR_ID_MIN := 20
const AI_CHAR_ID_MAX := 39
const MAP_SELECT_MODE_FILTER := 5 # CMapSelectAIBattleStrategy::OnOpen (0x64B646)
const ERR_CANNOT_OPEN_NEXT_LEVEL := "AIBattle_CannotOpenNextLevel" # 0x6D380E / 0xc53c30
const ERR_CANNOT_CLOSE_SLOT := "AIBattleCannotCloseSlot" # 0x6D3571 / 0xc53bf4
const ERR_CANNOT_OPEN_SLOT := "AIBattleCannotOpenSlot" # 0x6D3571 / 0xc53bdc

# Exact CAIBattleInfoMan level progression (0x96F2AC / 0x96F334):
# Note level 6 sits between 1 and 2 in standard client.
const LEVEL_ORDER_STANDARD: Array[int] = [0, 1, 6, 2, 3, 4, 5]
const LEVEL_ORDER_ALT: Array[int] = [0, 1, 2, 3, 4, 5]

const SEASON1_CHAR_SPRITES: Array[String] = [
	"Prepare/AIBattle_SelChara00",
	"Prepare/AIBattle_SelChara01",
	"Prepare/AIBattle_SelChara02",
	"Prepare/AIBattle_SelChara03",
]
const SEASON1_HID_SPRITES: Array[String] = [
	"",
	"",
	"Prepare/AIBattle_HidChara02",
	"Prepare/AIBattle_HidChara03",
]
const SEASON2_CHAR_SPRITES: Array[String] = [
	"Prepare/AIBattle_SelChara00",
	"Prepare/AIBattle_SelChara01",
	"Prepare/AIBattle_SelChara02",
	"Prepare/AIBattle_SelChara03",
	"Prepare/AIBattleSeason2_SelChara_Girl01",
	"Prepare/AIBattleSeason2_SelChara_Girl02",
	"Prepare/AIBattleSeason2_SelChara_Girl03",
	"Prepare/AIBattleSeason2_SelChara_Girl04",
	"Prepare/AIBattleSeason2_SelChara_Boy01",
	"Prepare/AIBattleSeason2_SelChara_Boy02",
	"Prepare/AIBattleSeason2_SelChara_Boy03",
	"Prepare/AIBattleSeason2_SelChara_Boy04",
]
const SEASON2_HID_SPRITES: Array[String] = [
	"",
	"",
	"Prepare/AIBattle_HidChara02_Season2",
	"Prepare/AIBattle_HidChara03_Season2",
	"Prepare/AIBattleSeason2_HidChara_Girl01",
	"Prepare/AIBattleSeason2_HidChara_Girl02",
	"Prepare/AIBattleSeason2_HidChara_Girl03",
	"Prepare/AIBattleSeason2_HidChara_Girl04",
	"Prepare/AIBattleSeason2_HidChara_Boy01",
	"Prepare/AIBattleSeason2_HidChara_Boy02",
	"Prepare/AIBattleSeason2_HidChara_Boy03",
	"Prepare/AIBattleSeason2_HidChara_Boy04",
]
const SEASON1_CHAR_IDS: Array[int] = [20, 21, 22, 23]
const SEASON2_CHAR_IDS: Array[int] = [20, 21, 22, 23, 28, 29, 30, 31, 32, 33, 34, 35]
# Exact button rects from CAIBattleNpcSelector::InitGroup (0x6BADD4)
const SEASON1_CHAR_POSITIONS: Array[Vector2] = [
	Vector2(6, 9), Vector2(74, 9),
	Vector2(6, 55), Vector2(74, 55),
]
const SEASON2_CHAR_POSITIONS: Array[Vector2] = [
	Vector2(20, 55), Vector2(88, 55), Vector2(156, 55), Vector2(224, 55),
	Vector2(20, 111), Vector2(88, 111), Vector2(156, 111), Vector2(224, 111),
	Vector2(20, 167), Vector2(88, 167), Vector2(156, 167), Vector2(224, 167),
]
const SEASON2_SELECT_OVER_OFFSETS: Array[Vector2] = [
	Vector2(4, 51), Vector2(4, 107), Vector2(4, 163),
]

var ai_season: int = 0 # 0 = Season 1, 1 = Season 2 (this[12596])
var open_popup_slot: int = -1 # -1 if closed (this[4299])

func _init(p_component_id: int = MODE_AI_BATTLE, p_ai_season: int = 0) -> void:
	super._init(p_component_id, "ai_battle", false)
	ai_season = p_ai_season

func requires_multiple_teams() -> bool:
	return false

func get_lev_flag_sprite() -> String:
	return "Prepare/AIBattle_Lev_Flag"

func get_slot_toggle_sprite(is_closed: bool, slot_idx: int = -1) -> String:
	# Exact CPrepareStrategyAIBattle::GetSlotButtonSprite (0x6D37D7)
	if is_closed and slot_idx >= AI_SLOT_MIN and slot_idx <= AI_SLOT_MAX:
		return "Prepare/PRE_Bt_Slot-AlBattle_Open"
	return super.get_slot_toggle_sprite(is_closed, slot_idx)

static func validate_ai_slot_toggle(
	slot_idx: int,
	slot_has_ai: bool,
	paired_human_occupied: bool,
	human_count: int,
	ai_count: int,
	team_arrange: int = 0
) -> Dictionary:
	# Exact CPrepareStrategyAIBattle::OnSlotToggleClick (0x6D3571)
	if slot_idx < AI_SLOT_MIN or slot_idx > AI_SLOT_MAX:
		return {"ok": true, "action": "normal", "error": ""}
	if slot_has_ai:
		if paired_human_occupied and human_count == ai_count:
			return {"ok": false, "action": "blocked", "error": ERR_CANNOT_CLOSE_SLOT}
		return {"ok": true, "action": "close_ai", "error": ""}
	if team_arrange == 1:
		return {"ok": false, "action": "blocked", "error": ERR_CANNOT_OPEN_SLOT}
	return {"ok": true, "action": "open_ai", "error": ""}

static func get_ai_slot_base(slot_idx: int) -> Vector2:
	# Exact dword_E3DD68: slots 4..7 -> (27 + 106*col, 239)
	var col := clampi(slot_idx - AI_SLOT_MIN, 0, 3)
	return Vector2(27 + 106 * col, 239)

static func get_ai_slot_controls_layout(slot_idx: int) -> Dictionary:
	# Exact CPrepareStrategyAIBattle::InitControls (0x6D3C11, dword_E3DD68, dword_E3DDA8)
	if slot_idx < AI_SLOT_MIN or slot_idx > AI_SLOT_MAX:
		return {}
	var col := slot_idx - AI_SLOT_MIN
	return {
		"slot_base": Vector2(27 + 106 * col, 239),
		"lev_up": Vector2(89 + 106 * col, 261),
		"lev_down": Vector2(89 + 106 * col, 317),
		"char_sel": Vector2(29 + 106 * col, 361),
		"lev_up_id": 4000 + slot_idx,
		"lev_down_id": 4100 + slot_idx,
		"char_sel_id": 3900 + slot_idx,
		"lev_up_sprite": "Prepare/AlBattle_Lev_Bt-Up",
		"lev_down_sprite": "Prepare/AlBattle_Lev_Bt-Down",
		"char_sel_sprite": "Prepare/AlBattle_BtSelecCharDown",
		"lev_flag_sprite": "Prepare/AIBattle_Lev_Flag",
	}

static func get_popup_layout(slot_idx: int, season: int = 1) -> Dictionary:
	# Exact CPrepareStrategyAIBattle::OpenCharSelectPopup (0x6D33C9) + CAIBattleNpcSelector::Open (0x6BBD02) + 0x6BADD4
	var base: Vector2 = get_ai_slot_base(slot_idx)
	var align_left := slot_idx < 7
	var suffix := "L" if align_left else "R"
	var is_s2 := season >= 2
	# Right-aligned slot 7 shifts left by dword_C52E9C (50px S1, 213px S2)
	var x_shift := 0.0 if align_left else (213.0 if is_s2 else 50.0)
	var anchor := Vector2(base.x - 1.0 - x_shift, base.y + (99.0 if is_s2 else 120.0))
	# Close button offset from dword_E3D394 (L) / dword_E3D3B4 (R)
	var close_offset := Vector2(21, 109)
	if is_s2:
		close_offset = Vector2(3, 22) if align_left else Vector2(215, 22)
	return {
		"align": suffix,
		"anchor": anchor,
		"dlg_sprite": ("Prepare/AIBattleSeason2_DlgSelecChar_%s" % suffix) if is_s2 else ("Prepare/AlBattle_DlgSelecChar_%s" % suffix),
		"close_btn_sprite": "Prepare/AlBattle_BtSelecCharUp_Season2" if is_s2 else "Prepare/AlBattle_BtSelecCharUp",
		"close_btn_offset": close_offset,
		"char_ids": SEASON2_CHAR_IDS.duplicate() if is_s2 else SEASON1_CHAR_IDS.duplicate(),
		"char_positions": SEASON2_CHAR_POSITIONS.duplicate() if is_s2 else SEASON1_CHAR_POSITIONS.duplicate(),
		"char_sprites": SEASON2_CHAR_SPRITES.duplicate() if is_s2 else SEASON1_CHAR_SPRITES.duplicate(),
		"hid_sprites": SEASON2_HID_SPRITES.duplicate() if is_s2 else SEASON1_HID_SPRITES.duplicate(),
		"select_over_offsets": SEASON2_SELECT_OVER_OFFSETS.duplicate() if is_s2 else [],
		"gage_sprite": "Prepare/AIBattleSeason2_Gage" if is_s2 else "",
		"count_sprite": "Prepare/AIBattleSeason2_Count" if is_s2 else "",
		"select_over_sprite": "Prepare/AIBattleSeason2_SelectOver" if is_s2 else "",
		"lock_sprite": "Etc/Lock_Small_Blue" if is_s2 else "",
	}

static func level_to_rank_index(level: int, alt_order: bool = false) -> int:
	# Exact sub_96F2AC
	var order: Array[int] = LEVEL_ORDER_ALT if alt_order else LEVEL_ORDER_STANDARD
	return order.find(level)

static func rank_index_to_level(rank_idx: int, alt_order: bool = false) -> int:
	# Exact sub_96F334 (selectable indices 0..5 standard, 0..4 alt)
	var order: Array[int] = LEVEL_ORDER_ALT if alt_order else LEVEL_ORDER_STANDARD
	var max_sel := 4 if alt_order else 5
	if rank_idx < 0 or rank_idx > max_sel:
		return -1
	return order[rank_idx]

static func step_ai_level(
	cur_level: int,
	delta: int,
	max_unlocked_level: int = 4,
	min_level: int = 0,
	alt_order: bool = false,
	enabled_levels: Dictionary = {}
) -> Dictionary:
	# Exact CPrepareStrategyAIBattle::ChangeAILevel (0x6D380E) + GetNextLevel (0x96FB24) / GetPrevLevel (0x96FB9D)
	var order: Array[int] = LEVEL_ORDER_ALT if alt_order else LEVEL_ORDER_STANDARD
	var cur_idx := order.find(cur_level)
	var min_idx := maxi(0, order.find(min_level))
	var max_idx := order.find(max_unlocked_level)
	if max_idx < 0:
		max_idx = order.size() - 1
	if cur_idx < 0:
		cur_idx = clampi(min_idx, 0, max_idx)
		cur_level = order[cur_idx]

	if delta == 0:
		return {"ok": true, "level": cur_level, "error": ""}

	var step := 1 if delta > 0 else -1
	var idx := cur_idx + step
	while idx >= min_idx and idx <= max_idx:
		var cand: int = order[idx]
		if enabled_levels.is_empty() or bool(enabled_levels.get(cand, true)):
			return {"ok": true, "level": cand, "error": ""}
		idx += step

	# Cannot advance upward -> exact error token from 0x6D380E (v7 == v6 && a4 == 1)
	if delta > 0:
		return {"ok": false, "level": cur_level, "error": ERR_CANNOT_OPEN_NEXT_LEVEL}
	return {"ok": false, "level": cur_level, "error": ""}

static func is_valid_ai_char_id(char_id: int) -> bool:
	return char_id >= AI_CHAR_ID_MIN and char_id <= AI_CHAR_ID_MAX

static func ai_char_id_to_code(char_id: int) -> String:
	var n_idx := clampi(char_id - AI_CHAR_ID_MIN + 1, 1, 19)
	return "Character/N%02d" % n_idx

static func get_unlocked_ai_chars(player_wins: int, unlock_table: Dictionary = {}) -> Array[int]:
	# Exact sub_97031B: loops char_id = 20..39, unlocks when enabled && required_wins <= player_wins
	var out: Array[int] = []
	for cid in range(AI_CHAR_ID_MIN, AI_CHAR_ID_MAX + 1):
		if unlock_table.is_empty():
			out.append(cid)
		elif unlock_table.has(cid):
			var row: Dictionary = unlock_table[cid]
			if bool(row.get("enabled", true)) and int(row.get("required_wins", 0)) <= player_wins:
				out.append(cid)
	return out

static func format_ai_record(record_sec: int) -> String:
	# Exact CMapSelectAIBattleStrategy::GetRecordText (0x64C3A3)
	if record_sec < 0:
		return "-"
	return "%02d:%02d" % [record_sec / 60, record_sec % 60]
