class_name CGOBomberCosmetics
extends RefCounted

## 13-slot character cosmetic manager and 90-state -> 44-frame AvatarDeco resolver.
## Ported from CA.exe (0x58E281, 0x58E2DA, 0x58E4E0, 0x58EE0D, 0x8BE9E1, 0x970BBC,
## CGOTAvatar::ComposeFrames 0x5C9741 -> sub_8D9F9C 0x8D9F9C -> sub_8D5463 0x8D5463).

const MAX_SLOTS: int = 13
const CHAR_DECO_SLOTS: int = 9
const MOTION_BLUR_SLOTS: int = 9

const ITEM_TYPE_ID_DECO: int = 6
const ITEM_TYPE_MOTION_BLUR: int = 10
const ITEM_TYPE_CHAR_DECO: int = 12
const ITEM_TYPE_FLAG: int = 14
const ITEM_TYPE_AVATAR_DECO: int = 19
const ITEM_TYPE_BOMB_DECO: int = 28
const ITEM_TYPE_KILL_EFFECT: int = 29
const ITEM_TYPE_PET: int = 59

# .rdata 0xC37AE0..0xC37AF7: Lobby/Shop Display & HUD Portrait frame mappings
const DISPLAY_LAYER: int = 2
const DISPLAY_START_FRAME: int = 0
const PORTRAIT_LAYER: int = 2
const PORTRAIT_START_FRAMES: Array[int] = [41, 43]

# .rdata 0xC37AF8[90]: layer index per CGOBomberBase state (0 = _0, 2 = _1, -1 = hidden)
const STATE_LAYER: Array[int] = [
	2, -1, -1, 2, 0, 0, 0, 0, 0, 0,
	0, 0, 0, 0, 0, 0, 2, 2, 2, 2,
	0, 0, 0, 0, 2, -1, 2, 0, 0, 0,
	0, 0, 0, 0, 0, 2, 2, 2, 2, 0,
	0, 0, 0, -1, -1, -1, -1, -1, -1, -1,
	-1, -1, -1, -1, -1, -1, -1, -1, -1, -1,
	-1, -1, -1, -1, -1, -1, -1, -1, -1, -1,
	-1, -1, -1, -1, -1, -1, 0, 0, 0, 0,
	-1, -1, -1, -1, -1, -1, -1, -1, -1, -1,
]

# .rdata 0xC37C60[90]: start frame index (0..43) in the 44-frame AvatarDeco sheet (-1 = hidden)
const STATE_START_FRAME: Array[int] = [
	0, -1, -1, 3, 40, 36, 32, 28, 40, 36,
	32, 28, 15, 10, 5, 0, 25, 25, 25, 25,
	15, 10, 5, 0, 15, -1, 3, 20, 20, 20,
	20, 20, 20, 20, 20, 7, 7, 7, 7, 24,
	24, 24, 24, -1, -1, -1, -1, -1, -1, -1,
	-1, -1, -1, -1, -1, -1, -1, -1, -1, -1,
	-1, -1, -1, -1, -1, -1, -1, -1, -1, -1,
	-1, -1, -1, -1, -1, -1, 15, 10, 5, 0,
	-1, -1, -1, -1, -1, -1, -1, -1, -1, -1,
]

var slots: Array[String] = []
var char_deco_slots: Array[String] = []
var motion_blur_slots: Array[String] = []
var char_deco: String = ""
var id_deco: String = ""
var flag: String = ""
var bomb_deco: String = ""
var kill_effect: String = ""
var pet: String = ""

func _init() -> void:
	slots.resize(MAX_SLOTS)
	char_deco_slots.resize(CHAR_DECO_SLOTS)
	motion_blur_slots.resize(MOTION_BLUR_SLOTS)
	clear_all()

static func slot_to_part_code(slot_idx: int) -> int:
	# Exact CA.exe sub_58E281 (0x58E281)
	if slot_idx >= 0 and slot_idx <= 9:
		return 10 * slot_idx
	match slot_idx:
		10:
			return 21
		11:
			return 41
		12:
			return 22
	return 0

static func part_code_to_slot(part_code: int) -> int:
	match part_code:
		21:
			return 10
		41:
			return 11
		22:
			return 12
	if part_code >= 0 and part_code <= 90 and (part_code % 10) == 0:
		return part_code / 10
	return -1

static func parse_avatar_deco_part_code(sprite_path: String) -> int:
	var base: String = sprite_path.get_file()
	var parts: PackedStringArray = base.split("_")
	if parts.size() >= 3 and parts[0].begins_with("A") and parts[1].is_valid_int():
		return int(parts[1])
	return -1

static func parse_avatar_deco_char_id(sprite_path: String) -> int:
	var base: String = sprite_path.get_file()
	var parts: PackedStringArray = base.split("_")
	if parts.size() >= 3 and parts[0].begins_with("A"):
		var num_s: String = parts[0].substr(1)
		if num_s.is_valid_int():
			return int(num_s)
	return -1

static func parse_char_deco_slot(sprite_path: String) -> int:
	# Exact CA.exe 0x5AA4B6: "CharDeco_%c%04d" / "C%02d_CharDeco_%c%04d" where %c = 'A' + slot_idx (0..8)
	var base: String = sprite_path.get_file()
	var idx: int = base.find("CharDeco_")
	if idx >= 0:
		var rest: String = base.substr(idx + 9)
		if rest.length() >= 1:
			var code: int = rest.unicode_at(0)
			if code >= 65 and code <= 73: # 'A'..'I'
				return code - 65
	return 0

static func slot_key_to_avatar_slot(slot_key: String, sprite_path: String = "") -> int:
	var pc: int = parse_avatar_deco_part_code(sprite_path)
	if pc >= 0:
		var mapped: int = part_code_to_slot(pc)
		if mapped >= 0:
			return mapped
	match slot_key:
		"hat":
			return 1
		"face":
			return 2
		"upper", "shirt":
			return 3
		"pants":
			return 4
		"back", "wings":
			return 5
		"shoes":
			return 6
		"set_21":
			return 10
		"cloth", "outfit":
			return 11
		"full_set":
			return 12
	return -1

static func format_avatar_deco_path(char_id: int, slot_idx: int, deco_id: int) -> String:
	# Exact CA.exe sub_58E2DA -> sub_58E4E0 ("AvatarDeco/A%02d_%2d_%04d")
	return "AvatarDeco/A%02d_%2d_%04d" % [char_id, slot_to_part_code(slot_idx), deco_id]

static func is_char_compatible(equip_char_id: int, char_id: int) -> bool:
	# Exact CA.exe sub_970BBC (0x970BBC)
	if equip_char_id == char_id:
		return true
	if char_id == 12 and equip_char_id == 6:
		return true
	if char_id == 14 and equip_char_id == 5:
		return true
	if char_id == 15 and equip_char_id == 8:
		return true
	return false

static func get_conflicting_slots(slot_idx: int) -> Array[int]:
	# Exact CA.exe sub_8BE9E1 (0x8BE9E1), called by sub_58EE0D @ 0x58ef08
	match slot_idx:
		2, 3:
			return [10, 12]
		4, 6:
			return [11, 12]
		10:
			return [2, 3, 12]
		11:
			return [4, 6, 12]
		12:
			return [2, 3, 4, 6, 10, 11]
	return []

static func get_conflicting_char_deco_for_avatar(slot_idx: int) -> Array[int]:
	# Exact CA.exe sub_8BE9E1 (0x8BE9E1) cross-conflicts: AvatarDeco(19) -> CharDeco(12)
	match slot_idx:
		3, 10:
			return [3]
		4:
			return [0]
		6, 11:
			return [0, 1]
		12:
			return [0, 1, 3, 4]
	return []

static func get_char_deco_conflicts(cd_slot: int) -> Dictionary:
	# Exact CA.exe sub_8BE9E1 (0x8BE9E1) conflicts for CharDeco(12)
	match cd_slot:
		0:
			return {"avatar": [4, 6, 11, 12], "char_deco": [1]}
		1:
			return {"avatar": [6, 11, 12], "char_deco": [0]}
		3:
			return {"avatar": [3, 10, 12], "char_deco": [4]}
		4:
			return {"avatar": [12], "char_deco": [3]}
	return {"avatar": [], "char_deco": []}

static func resolve_avatar_deco_frame(state_idx: int, base_frame_idx: int) -> Dictionary:
	# Exact CA.exe CGOTAvatar::ComposeFrames (0x5C9741) -> sub_8D5463 (0x8D5463)
	if state_idx < 0 or state_idx >= STATE_LAYER.size():
		return {}
	var layer: int = STATE_LAYER[state_idx]
	var start: int = STATE_START_FRAME[state_idx]
	if layer < 0 or start < 0:
		return {}
	return {
		"sheet_idx": 0 if layer == 0 else 1,
		"frame_idx": start + maxi(base_frame_idx, 0),
	}

func equip_slot(slot_idx: int, sprite_base: String) -> Array[int]:
	if slot_idx < 0 or slot_idx >= MAX_SLOTS:
		return []
	var cleared: Array[int] = []
	for conflict_idx: int in get_conflicting_slots(slot_idx):
		if slots[conflict_idx] != "":
			slots[conflict_idx] = ""
			cleared.append(conflict_idx)
	for cd_idx: int in get_conflicting_char_deco_for_avatar(slot_idx):
		if cd_idx >= 0 and cd_idx < CHAR_DECO_SLOTS and char_deco_slots[cd_idx] != "":
			char_deco_slots[cd_idx] = ""
	_sync_primary_char_deco()
	slots[slot_idx] = sprite_base
	return cleared

func equip_char_deco_slot(cd_slot: int, sprite_base: String) -> Dictionary:
	var cleared_avatar: Array[int] = []
	var cleared_cd: Array[int] = []
	if cd_slot < 0 or cd_slot >= CHAR_DECO_SLOTS:
		return {"avatar": cleared_avatar, "char_deco": cleared_cd}
	var conf: Dictionary = get_char_deco_conflicts(cd_slot)
	for av_idx: int in (conf.get("avatar", []) as Array):
		if av_idx >= 0 and av_idx < MAX_SLOTS and slots[av_idx] != "":
			slots[av_idx] = ""
			cleared_avatar.append(av_idx)
	for other_cd: int in (conf.get("char_deco", []) as Array):
		if other_cd >= 0 and other_cd < CHAR_DECO_SLOTS and char_deco_slots[other_cd] != "":
			char_deco_slots[other_cd] = ""
			cleared_cd.append(other_cd)
	char_deco_slots[cd_slot] = sprite_base
	if sprite_base != "":
		char_deco = sprite_base
	else:
		_sync_primary_char_deco()
	return {"avatar": cleared_avatar, "char_deco": cleared_cd}

func _sync_primary_char_deco() -> void:
	for s: String in char_deco_slots:
		if s != "":
			char_deco = s
			return
	char_deco = ""

func clear_slot(slot_idx: int) -> void:
	if slot_idx >= 0 and slot_idx < MAX_SLOTS:
		slots[slot_idx] = ""

func clear_all() -> void:
	for i in range(MAX_SLOTS):
		slots[i] = ""
	for i in range(CHAR_DECO_SLOTS):
		char_deco_slots[i] = ""
	for i in range(MOTION_BLUR_SLOTS):
		motion_blur_slots[i] = ""
	char_deco = ""
	id_deco = ""
	flag = ""
	bomb_deco = ""
	kill_effect = ""
	pet = ""

func has_any_avatar_deco() -> bool:
	for s: String in slots:
		if s != "":
			return true
	return false

func get_active_slots() -> Array[String]:
	var active: Array[String] = []
	for s: String in slots:
		if s != "":
			active.append(s)
	return active
