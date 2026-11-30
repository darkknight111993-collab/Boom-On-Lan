class_name CComponentAddOnAI
extends RefCounted
## AI Battle & Bot AddOn (CA.exe RTTI .?AVCComponentAddOnAI@@ @ 0xe43008, ctor 0x7CADEE ID=1).
## Holds exact CAIBattleAbility::InitForLevel(level) table (0x7883DA), ramp evaluator (0x789105),
## CAIBattleComponent startup delay (0x78499e), and CGameStage::SetupComponents group overrides (0x70C092).

const ADDON_ID_AI := 1
const AI_STARTUP_DELAY_TICKS := 76 # 0x4C * 30ms = 2.28s (0x78499e)
const AI_EVENTS_PATH := "res://data/ai_battle_events.json"

static var _cached_event_cfg: Dictionary = {}

# CAIPlayer::Update action bitmask (0x7929E9)
const ACTION_MOVE_MASK := 0x0F
const ACTION_BOMB := 0x10
const ACTION_ITEM := 0x20
const ACTION_STOP := 0x1000
const ACTION_WAIT := 0x2000

# Exact CAIBattleAbility::InitForLevel(level) table (0x7883DA..0x78880F)
# Triples: [start_val, end_val, ramp_sec] (-1 = constant start_val)
const LEVEL_ABILITIES: Dictionary = {
	0: {
		"flags": [0, 1, 2, 3],
		"abilities": {5: [4, 1, 200], 6: [5, 7, 30], 7: [5, 7, 2000], 8: [30, 10, 2000]},
	},
	1: {
		"flags": [0, 1, 2, 3, 4],
		"abilities": {5: [10, 3, 60], 6: [5, 3, 30], 7: [5, 4, 1000], 8: [30, 10, 1000]},
	},
	6: {
		"flags": [3, 4],
		"abilities": {5: [11, 5, 60], 6: [5, 2, 30], 7: [4, 3, 800], 8: [30, 10, 1000], 10: [20, -1, -1], 11: [0, 1, -1]},
	},
	2: {
		"flags": [4],
		"abilities": {5: [12, 8, 60], 6: [3, 0, 30], 7: [3, 2, 500], 10: [50, -1, -1], 11: [0, 1, -1]},
	},
	3: {
		"flags": [4],
		"abilities": {7: [2, 1, 100], 9: [50, -1, -1], 10: [85, -1, -1], 11: [1, -1, -1]},
	},
	4: {
		"flags": [4],
		"abilities": {9: [100, -1, -1], 10: [100, -1, -1], 11: [1, -1, -1]},
	},
	5: {
		"flags": [4],
		"abilities": {9: [100, -1, -1], 10: [100, -1, -1], 11: [1, -1, -1]},
	},
}

static func get_level_abilities(ai_level: int) -> Dictionary:
	return LEVEL_ABILITIES.get(ai_level, LEVEL_ABILITIES[0])

static func eval_ability_ramp(triple: Array, tick_count: int) -> float:
	# Exact 0x78916d..0x7891c1: elapsed_ms = 30 * tick_count, t = min(1.0, elapsed_ms / (1000 * ramp_sec))
	if triple.size() < 3:
		return 0.0
	var start_v := float(triple[0])
	var end_v := float(triple[1])
	var ramp_sec := int(triple[2])
	if ramp_sec <= 0 or int(triple[1]) < 0:
		return start_v
	var elapsed_ms := 30.0 * float(maxi(0, tick_count))
	var t := minf(1.0, elapsed_ms / (1000.0 * float(ramp_sec)))
	return start_v - (start_v - end_v) * t

static func get_think_delay_ticks(ai_level: int, tick_count: int = 0) -> int:
	# Ability ID 7 controls artificial think delay (absent on levels 4/5 -> 0 delay)
	var ab: Dictionary = get_level_abilities(ai_level).get("abilities", {})
	if not ab.has(7):
		return 0
	return maxi(0, int(round(eval_ability_ramp(ab[7], tick_count))))

static func get_aggression_pct(ai_level: int) -> int:
	# Ability ID 10: fight/aggression probability (20/50/85/100; default 10 for levels 0..1)
	var ab: Dictionary = get_level_abilities(ai_level).get("abilities", {})
	if not ab.has(10):
		return 10
	return int(ab[10][0])

static func get_item_use_pct(ai_level: int) -> int:
	# Ability ID 9: active item usage probability (0/50/100)
	var ab: Dictionary = get_level_abilities(ai_level).get("abilities", {})
	if not ab.has(9):
		return 0
	return int(ab[9][0])

static func get_evasion_mistake_pct(ai_level: int, tick_count: int = 0) -> int:
	# Ability ID 8: evasion hesitation/mistake pct (30->10 on Lv 0/1/6, 0 on Lv 2..5)
	var ab: Dictionary = get_level_abilities(ai_level).get("abilities", {})
	if not ab.has(8):
		return 0
	return maxi(0, int(round(eval_ability_ramp(ab[8], tick_count))))

static func resolve_effective_mode_id(room_mode_id: int, group_id: int, is_bonus_map: bool = false) -> int:
	# Exact CGameStage::SetupComponents (0x70C092) map group_id overrides
	match group_id:
		109: return 18 # SuperFighter
		112: return 21 # SuperFighter2
		123: return 26 # FighterOfLegend
		137: return 27 # IamBoss
		114: return 23 # ConfusedFight
		118, 95: return 14 # StageClear
		96: return 20 # SnowBall
	if is_bonus_map and group_id == 98:
		return 0
	return room_mode_id

static func infer_ai_char_id(eq_slot: Dictionary) -> int:
	var explicit_id: int = int(eq_slot.get("ai_char_id", -1))
	if explicit_id >= 0:
		return explicit_id
	var ch: String = str(eq_slot.get("char", ""))
	if ch.begins_with("Character/N"):
		var num_s: String = ch.substr(11)
		if num_s.is_valid_int():
			return 19 + int(num_s) # N01 -> 20 .. N19 -> 38
	return -1

static func is_ai_char_excluded_for_group(group_id: int, char_id: int) -> bool:
	# Exact CGameContext::SpawnBomberAtSlot (0x6eb81c): group 95 excludes AI chars 20..39
	return group_id == 95 and char_id >= 20 and char_id <= 39

static func load_event_config(path: String = AI_EVENTS_PATH, force_reload: bool = false) -> Dictionary:
	if not force_reload and path == AI_EVENTS_PATH and not _cached_event_cfg.is_empty():
		return _cached_event_cfg
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var cfg: Dictionary = parsed if parsed is Dictionary else {}
	if path == AI_EVENTS_PATH:
		_cached_event_cfg = cfg
	return cfg

static func char_id_to_asset(char_id: int) -> String:
	if char_id == 39:
		return "Character/C15"
	if char_id >= 20 and char_id <= 38:
		return "Character/N%02d" % (char_id - 19)
	return "Character/N01"

static func is_special_event_npc(char_id: int) -> bool:
	# Exact 0x970EBC (24..27, 37) + 0x792CF2 (Stalker 36, 39) -> Ability ID 12 (0x788816)
	return (char_id >= 24 and char_id <= 27) or char_id in [36, 37, 39]

static func get_npc_start_effect(char_id: int) -> String:
	# Exact CGOAIBattleBomber::OnAction (0x786860) -> unpacked Client/Assets/fx/AIBattle/Effect_Start_*
	if char_id >= 28 and char_id <= 31:
		return "AIBattle/Effect_Start_Girl"
	if char_id >= 32 and char_id <= 35:
		return "AIBattle/Effect_Start_Boy"
	if char_id == 36 or char_id == 39:
		return "AIBattle/Effect_Start_Stalker"
	return ""

static func get_npc_hurrah_effect(char_id: int) -> String:
	if char_id >= 28 and char_id <= 31:
		return "AIBattle/Effect_Hurrah_Girl"
	if char_id >= 32 and char_id <= 35:
		return "AIBattle/Effect_Hurrah_Boy"
	return ""

static func get_ai_say_line(event_key: String, cfg: Dictionary = {}) -> String:
	var c: Dictionary = cfg if not cfg.is_empty() else load_event_config()
	var lines_map: Dictionary = c.get("say_lines", {})
	var arr: Variant = lines_map.get(event_key, null)
	if arr is Array and not (arr as Array).is_empty():
		return str((arr as Array)[randi() % (arr as Array).size()])
	return ""

static func get_npc_display_name(char_id: int, cfg: Dictionary = {}) -> String:
	var c: Dictionary = cfg if not cfg.is_empty() else load_event_config()
	var npc_defs: Dictionary = c.get("npc_defaults", {})
	var rec: Variant = npc_defs.get(str(char_id), null)
	if rec is Dictionary and str(rec.get("name", "")) != "":
		return str(rec["name"])
	return "AI %d" % maxi(1, char_id - 19)

static func get_npc_default_bomb_skin(char_id: int, cfg: Dictionary = {}) -> String:
	var c: Dictionary = cfg if not cfg.is_empty() else load_event_config()
	var npc_defs: Dictionary = c.get("npc_defaults", {})
	var rec: Variant = npc_defs.get(str(char_id), null)
	if rec is Dictionary and str(rec.get("bomb_skin", "")) != "":
		return str(rec["bomb_skin"])
	# Fallback exact CAIBattleClientUtil (0x67AE85)
	if char_id == 26:
		return "Bomb/Bomb45"
	if char_id == 37:
		return "Bomb/Bomb79"
	if char_id >= 28 and char_id <= 35:
		return "Bomb/Bomb55"
	if char_id >= 20 and char_id <= 27:
		return "Bomb/Bomb40"
	return "Bomb/Bomb00"

static func get_npc_slot6_deco(char_id: int, cfg: Dictionary = {}) -> int:
	var c: Dictionary = cfg if not cfg.is_empty() else load_event_config()
	var npc_defs: Dictionary = c.get("npc_defaults", {})
	var rec: Variant = npc_defs.get(str(char_id), null)
	if rec is Dictionary and rec.has("slot6_deco"):
		return int(rec["slot6_deco"])
	# Fallback exact CAIBattleClientUtil (0x67AC59)
	if char_id >= 28 and char_id <= 31:
		return 101
	if char_id >= 32 and char_id <= 35:
		return 102
	return 0

static func get_level_loadout(ai_level: int, cfg: Dictionary = {}) -> Dictionary:
	var c: Dictionary = cfg if not cfg.is_empty() else load_event_config()
	var loadouts: Dictionary = c.get("level_loadouts", {})
	var rec: Variant = loadouts.get(str(ai_level), null)
	if rec is Dictionary:
		return {
			"needle": maxi(0, int(rec.get("needle", 0))),
			"shield": maxi(0, int(rec.get("shield", 0))),
			"spring": maxi(0, int(rec.get("spring", 0))),
		}
	return {"needle": 0, "shield": 0, "spring": 0}

static func apply_event_replacements(slot_map: Dictionary, cfg: Dictionary = {}, rng: RandomNumberGenerator = null, total_room_members: int = 0) -> Dictionary:
	# Pure roll of enabled Mode 16 events replacing room-selected AI slots (4..7) at match start.
	# slot_map: {slot_i (int): eq_slot (Dictionary)} -> returns {slots, triggered_event, event_type, replaced_slots}
	var out_slots: Dictionary = {}
	for k in slot_map.keys():
		out_slots[int(k)] = (slot_map[k] as Dictionary).duplicate(true)
	var c: Dictionary = cfg if not cfg.is_empty() else load_event_config()
	var events_list: Array = c.get("events", [])
	var r: RandomNumberGenerator = rng if rng != null else RandomNumberGenerator.new()
	if rng == null:
		r.randomize()
	var replaced_slots: Array[int] = []
	var triggered_event := ""
	var event_type := 0
	for ev_v in events_list:
		if not (ev_v is Dictionary):
			continue
		var ev: Dictionary = ev_v
		if not bool(ev.get("enabled", false)):
			continue
		var min_members: int = int(ev.get("min_room_members", 0))
		if total_room_members > 0 and min_members > 0 and total_room_members < min_members:
			continue
		var chance: float = clampf(float(ev.get("replace_chance_pct", 0.0)), 0.0, 100.0)
		var char_ids: Array = ev.get("char_ids", [])
		if chance <= 0.0 or char_ids.is_empty():
			continue
		var max_rep: int = maxi(1, int(ev.get("max_replaced_slots", 1)))
		var target_slots: Array = ev.get("target_slots", [4, 5, 6, 7])
		var elig_levels: Array = ev.get("eligible_levels", [])
		var candidates: Array[int] = []
		for s_v in target_slots:
			var si: int = int(s_v)
			if not out_slots.has(si) or replaced_slots.has(si):
				continue
			var lv: int = int((out_slots[si] as Dictionary).get("ai_level", 0))
			var lv_ok: bool = elig_levels.is_empty()
			if not lv_ok:
				for el in elig_levels:
					if int(el) == lv:
						lv_ok = true
						break
			if lv_ok:
				candidates.append(si)
		if candidates.is_empty():
			continue
		if r.randf() * 100.0 >= chance:
			continue
		# Shuffle candidates deterministically using r
		for idx in range(candidates.size() - 1, 0, -1):
			var j: int = r.randi_range(0, idx)
			var tmp: int = candidates[idx]
			candidates[idx] = candidates[j]
			candidates[j] = tmp
		var count: int = mini(max_rep, candidates.size())
		for k in range(count):
			var si: int = candidates[k]
			var eq: Dictionary = (out_slots[si] as Dictionary).duplicate(true)
			var cid: int = int(char_ids[r.randi_range(0, char_ids.size() - 1)])
			eq["ai_char_id"] = cid
			eq["char"] = char_id_to_asset(cid)
			var nick_p: String = str(ev.get("nick_prefix", ""))
			if nick_p != "":
				eq["nick"] = nick_p
			var ov_bomb: String = str(ev.get("override_bomb_skin", ""))
			if ov_bomb != "":
				eq["bomb_skin"] = ov_bomb
			var ov_cos: Variant = ev.get("override_cosmetics", {})
			if ov_cos is Dictionary and not (ov_cos as Dictionary).is_empty():
				for ck in (ov_cos as Dictionary).keys():
					eq[ck] = ov_cos[ck]
			eq["event_id"] = str(ev.get("id", ""))
			eq["event_type"] = int(ev.get("event_type", 0))
			eq["start_effect"] = str(ev.get("start_effect", ""))
			out_slots[si] = eq
			replaced_slots.append(si)
		if triggered_event == "":
			triggered_event = str(ev.get("id", ""))
			event_type = int(ev.get("event_type", 0))
	return {
		"slots": out_slots,
		"triggered_event": triggered_event,
		"event_type": event_type,
		"replaced_slots": replaced_slots,
	}

static func get_event_banner_info(char_id: int) -> Dictionary:
	# Exact sub_78337A (0x783466..0x783543): StokerImg@(437,386) / SantaImg@(429,382), SFX 443
	if char_id == 36:
		return {
			"event_type": 1,
			"banner_sprite": "Game/StokerImg",
			"banner_pos": Vector2(437, 386),
			"say_key": "stalker_in",
			"sfx": "Cha_AppearStalker",
		}
	if char_id == 39:
		return {
			"event_type": 2,
			"banner_sprite": "Game/SantaImg",
			"banner_pos": Vector2(429, 382),
			"say_key": "santa_in",
			"sfx": "Cha_AppearStalker",
		}
	return {}

static func schedule_mid_match_event(cfg: Dictionary = {}, rng: RandomNumberGenerator = null, total_room_members: int = 2) -> Dictionary:
	# Pure roll for mid-match Event NPC invasion (0x785BB2 / 0x78393D / 0x78337A, ~02:43 left = 163000ms)
	var c: Dictionary = cfg if not cfg.is_empty() else load_event_config()
	var events_list: Array = c.get("events", [])
	var r: RandomNumberGenerator = rng if rng != null else RandomNumberGenerator.new()
	if rng == null:
		r.randomize()
	for ev_v in events_list:
		if not (ev_v is Dictionary):
			continue
		var ev: Dictionary = ev_v
		if not bool(ev.get("enabled", false)):
			continue
		var trig_ms: int = int(ev.get("mid_match_trigger_remaining_ms", 0))
		if trig_ms <= 0:
			continue
		var min_members: int = int(ev.get("min_room_members", 0))
		if total_room_members > 0 and min_members > 0 and total_room_members < min_members:
			continue
		var chance: float = clampf(float(ev.get("replace_chance_pct", 0.0)), 0.0, 100.0)
		var char_ids: Array = ev.get("char_ids", [])
		if chance <= 0.0 or char_ids.is_empty():
			continue
		if r.randf() * 100.0 >= chance:
			continue
		var cid: int = int(char_ids[r.randi_range(0, char_ids.size() - 1)])
		var binfo: Dictionary = get_event_banner_info(cid)
		var bp_arr: Array = ev.get("banner_pos", [])
		var bpos: Vector2 = Vector2(float(bp_arr[0]), float(bp_arr[1])) if bp_arr.size() >= 2 else binfo.get("banner_pos", Vector2(437, 386))
		return {
			"scheduled": true,
			"triggered": false,
			"event_id": str(ev.get("id", "")),
			"event_type": int(ev.get("event_type", binfo.get("event_type", 0))),
			"char_id": cid,
			"nick": str(ev.get("nick_prefix", get_npc_display_name(cid, c))),
			"trigger_remaining_ms": trig_ms,
			"banner_sprite": str(ev.get("banner_sprite", binfo.get("banner_sprite", ""))),
			"banner_pos": bpos,
			"sfx": str(ev.get("sfx", binfo.get("sfx", "Cha_AppearStalker"))),
			"say_key": str(binfo.get("say_key", "stalker_in")),
			"start_effect": str(ev.get("start_effect", get_npc_start_effect(cid))),
			"instant_win_on_kill": bool(ev.get("instant_win_on_kill", true)),
		}
	return {"scheduled": false}

static func apply_event_npc_appear(event_char_id: int, bot_states: Array) -> Dictionary:
	# Pure mirror of sub_78337A (0x7833e1..0x783455): Idols become invincible (0x59C894) & enter CAIGoalAvoidStalker (msg 7)
	var binfo: Dictionary = get_event_banner_info(event_char_id)
	var ev_type: int = int(binfo.get("event_type", 0))
	for st in bot_states:
		if st is Dictionary and not bool(st.get("is_event_npc", false)):
			st["avoid_stalker_invincible"] = true
			st["avoid_event_type"] = ev_type
			st["ai_goal"] = "avoid_stalker"
	return binfo

static func apply_event_npc_end(bot_states: Array) -> void:
	# Pure mirror of sub_782EC3 (0x782ecd..0x782ef6): clears Idol invincibility (0x59C894(0)) & sends msg 8
	for st in bot_states:
		if st is Dictionary and not bool(st.get("is_event_npc", false)):
			st["avoid_stalker_invincible"] = false
			st["avoid_event_type"] = 0
			st["ai_goal"] = ""

static func get_event_result_tip(event_type: int, is_win: bool, cfg: Dictionary = {}) -> String:
	# Exact sub_64DCB7 (0x64dd2c..0x64de25): AIBattleSeason2_StalkerTip_Win/Lose & SantaTip_Win/Lose
	var key := ""
	if event_type == 1:
		key = "stalker_win" if is_win else "stalker_lose"
	elif event_type == 2:
		key = "santa_win" if is_win else "santa_lose"
	else:
		return ""
	var c: Dictionary = cfg if not cfg.is_empty() else load_event_config()
	var tips: Dictionary = c.get("result_tips", {})
	if tips.has(key) and str(tips[key]) != "":
		return str(tips[key])
	return key
