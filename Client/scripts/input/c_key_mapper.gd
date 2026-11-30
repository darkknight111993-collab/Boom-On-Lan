class_name CKeyMapper
extends RefCounted

## Fixed 1P / 2P Keyboard Mapper
## Ported from CA.exe CConfig::MapKey (0x8DCD96), CConfig::MapKeyDown (0x8DD392),
## and CConfig::IsItemSelectorKeyHeld (0x8DDF4B / 0x8DDE9D).

const ACTION_LEFT := 0
const ACTION_UP := 1
const ACTION_RIGHT := 2
const ACTION_DOWN := 3
const ACTION_PLACE_BOMB := 4
const ACTION_USE_ITEM := 5
const ACTION_ITEM_SELECTOR := 6
const ACTION_SLOT_1 := 7
const ACTION_SLOT_2 := 8
const ACTION_SLOT_3 := 9
const ACTION_SLOT_4 := 10
const ACTION_SLOT_5 := 11
const ACTION_SLOT_6 := 12
const ACTION_NUM_7 := 13
const ACTION_NUM_8 := 14
const ACTION_NUM_9 := 15
const ACTION_NUM_0 := 16
const ACTION_DOUBLE_TAP_OFFSET := 17
const ACTION_ESCAPE := 21

# CConfig::CConfig (0x8E0A66 @ 0x8e0cb5): *(_DWORD *)(this + 3448) = 6 ticks (180ms @ 30ms/tick)
const DOUBLE_TAP_WINDOW_TICKS := 6

# Per-player [0..1] double-tap tracking (CConfig::this[856..861], 0x8DD392)
var _last_action: PackedInt32Array = PackedInt32Array([-1, -1])
var _last_tick: PackedInt32Array = PackedInt32Array([0, 0])
var _last_was_echo: Array[bool] = [false, false]

func reset() -> void:
	_last_action[0] = -1
	_last_action[1] = -1
	_last_tick[0] = 0
	_last_tick[1] = 0
	_last_was_echo[0] = false
	_last_was_echo[1] = false

static func is_rejected_numpad_dir(keycode: int) -> bool:
	# 0x8dcddf: explicitly rejects VK_NUMPAD2(98), VK_NUMPAD4(100), VK_NUMPAD6(102), VK_NUMPAD8(104)
	return keycode == KEY_KP_2 or keycode == KEY_KP_4 or keycode == KEY_KP_6 or keycode == KEY_KP_8

static func map_key(
	keycode: int,
	physical_keycode: int,
	location: int,
	is_2p: bool,
	is_in_game: bool = true,
	is_tutorial: bool = false
) -> Dictionary:
	# Port of sub_8DCD96 (CConfig::MapKey)
	if is_rejected_numpad_dir(keycode):
		return {}

	var phys: int = physical_keycode if physical_keycode != KEY_NONE else keycode

	if keycode == KEY_ESCAPE:
		return {"player_idx": 0, "action": ACTION_ESCAPE}

	# Number row 1..6 (slots 0..5) and 7..9, 0 always target player 0 in both 1P and 2P
	match keycode:
		KEY_1: return {"player_idx": 0, "action": ACTION_SLOT_1}
		KEY_2: return {"player_idx": 0, "action": ACTION_SLOT_2}
		KEY_3: return {"player_idx": 0, "action": ACTION_SLOT_3}
		KEY_4: return {"player_idx": 0, "action": ACTION_SLOT_4}
		KEY_5: return {"player_idx": 0, "action": ACTION_SLOT_5}
		KEY_6: return {"player_idx": 0, "action": ACTION_SLOT_6}
		KEY_7: return {"player_idx": 0, "action": ACTION_NUM_7}
		KEY_8: return {"player_idx": 0, "action": ACTION_NUM_8}
		KEY_9: return {"player_idx": 0, "action": ACTION_NUM_9}
		KEY_0: return {"player_idx": 0, "action": ACTION_NUM_0}

	if is_2p:
		# --- 2P Mode (v7 == 2) ---
		# Player 2: Arrow keys & navigation cluster (Insert..PageDown)
		match keycode:
			KEY_LEFT: return {"player_idx": 1, "action": ACTION_LEFT}
			KEY_UP: return {"player_idx": 1, "action": ACTION_UP}
			KEY_RIGHT: return {"player_idx": 1, "action": ACTION_RIGHT}
			KEY_DOWN: return {"player_idx": 1, "action": ACTION_DOWN}
			KEY_INSERT: return {"player_idx": 1, "action": ACTION_SLOT_1}
			KEY_HOME: return {"player_idx": 1, "action": ACTION_SLOT_2}
			KEY_PAGEUP: return {"player_idx": 1, "action": ACTION_SLOT_3}
			KEY_DELETE: return {"player_idx": 1, "action": ACTION_SLOT_4}
			KEY_END: return {"player_idx": 1, "action": ACTION_SLOT_5}
			KEY_PAGEDOWN: return {"player_idx": 1, "action": ACTION_SLOT_6}

		# Tutorial/minigame overrides (a7 != 0): Space -> P1 bomb, Enter -> P2 bomb
		if is_tutorial:
			if keycode == KEY_SPACE:
				return {"player_idx": 0, "action": ACTION_PLACE_BOMB}
			if keycode == KEY_ENTER:
				return {"player_idx": 1, "action": ACTION_PLACE_BOMB}

		# Player 1 movement by hardware scan code (layout/IME independent): R/D/F(or V)/G
		match phys:
			KEY_D: return {"player_idx": 0, "action": ACTION_LEFT}
			KEY_R: return {"player_idx": 0, "action": ACTION_UP}
			KEY_G: return {"player_idx": 0, "action": ACTION_RIGHT}
			KEY_F, KEY_V: return {"player_idx": 0, "action": ACTION_DOWN}

		# Left/Right Shift (scan 0x2A -> P1 bomb, scan 0x36 -> P2 bomb)
		if keycode == KEY_SHIFT:
			if location == KEY_LOCATION_RIGHT:
				return {"player_idx": 1, "action": ACTION_PLACE_BOMB}
			if location == KEY_LOCATION_LEFT:
				return {"player_idx": 0, "action": ACTION_PLACE_BOMB}
			return {}

		# Left/Right Ctrl (scan 0x1D + ext bit: 0 -> P1, 1 -> P2)
		if keycode == KEY_CTRL:
			var ctrl_act: int = ACTION_PLACE_BOMB if is_tutorial else ACTION_USE_ITEM
			if location == KEY_LOCATION_RIGHT:
				return {"player_idx": 1, "action": ctrl_act}
			if location == KEY_LOCATION_LEFT:
				return {"player_idx": 0, "action": ctrl_act}
			return {}

		# Left/Right Alt (scan 0x38 + ext bit: 0 -> P1, 1 -> P2)
		if keycode == KEY_ALT:
			var alt_act: int = ACTION_PLACE_BOMB if is_tutorial else ACTION_ITEM_SELECTOR
			if location == KEY_LOCATION_RIGHT:
				return {"player_idx": 1, "action": alt_act}
			if location == KEY_LOCATION_LEFT:
				return {"player_idx": 0, "action": alt_act}
			return {}

		# In-game alternate Item Box Selector keys: Z (scan 0x2C -> P1), / (scan 0x35 -> P2)
		if is_in_game:
			if phys == KEY_Z:
				return {"player_idx": 0, "action": ACTION_ITEM_SELECTOR}
			if phys == KEY_SLASH:
				return {"player_idx": 1, "action": ACTION_ITEM_SELECTOR}

		return {}

	# --- 1P Mode (v7 == 1) ---
	match keycode:
		KEY_LEFT: return {"player_idx": 0, "action": ACTION_LEFT}
		KEY_UP: return {"player_idx": 0, "action": ACTION_UP}
		KEY_RIGHT: return {"player_idx": 0, "action": ACTION_RIGHT}
		KEY_DOWN: return {"player_idx": 0, "action": ACTION_DOWN}
		KEY_SPACE: return {"player_idx": 0, "action": ACTION_PLACE_BOMB}
		KEY_CTRL:
			return {"player_idx": 0, "action": ACTION_PLACE_BOMB if is_tutorial else ACTION_USE_ITEM}
		KEY_ALT:
			return {"player_idx": 0, "action": ACTION_PLACE_BOMB if is_tutorial else ACTION_ITEM_SELECTOR}

	if is_tutorial and (keycode == KEY_ENTER or keycode == KEY_SHIFT):
		return {"player_idx": 0, "action": ACTION_PLACE_BOMB}

	return {}

func map_key_down(
	keycode: int,
	physical_keycode: int,
	location: int,
	is_2p: bool,
	current_tick: int,
	is_echo: bool = false,
	is_in_game: bool = true,
	is_tutorial: bool = false
) -> Dictionary:
	# Port of sub_8DD392 (CConfig::MapKeyDown): MapKey + double-tap detection
	var mapped: Dictionary = map_key(keycode, physical_keycode, location, is_2p, is_in_game, is_tutorial)
	if mapped.is_empty():
		return mapped
	var pidx: int = int(mapped["player_idx"])
	var act: int = int(mapped["action"])
	if pidx == 0 or pidx == 1:
		if not is_echo and not _last_was_echo[pidx]:
			var prev_act: int = _last_action[pidx]
			if prev_act >= 0 and prev_act < 4 and prev_act == act:
				var dt: int = current_tick - _last_tick[pidx]
				if dt >= 0 and dt < DOUBLE_TAP_WINDOW_TICKS:
					act += ACTION_DOUBLE_TAP_OFFSET
					mapped["action"] = act
		_last_tick[pidx] = current_tick
		_last_action[pidx] = act
		_last_was_echo[pidx] = is_echo
	return mapped

func map_input_event(
	ev: InputEventKey,
	is_2p: bool,
	current_tick: int,
	is_in_game: bool = true,
	is_tutorial: bool = false
) -> Dictionary:
	if ev == null:
		return {}
	if ev.pressed:
		return map_key_down(ev.keycode, ev.physical_keycode, ev.location, is_2p, current_tick, ev.echo, is_in_game, is_tutorial)
	return map_key(ev.keycode, ev.physical_keycode, ev.location, is_2p, is_in_game, is_tutorial)

static func is_item_selector_held(
	player_idx: int,
	is_2p: bool,
	held_left_alt: bool,
	held_right_alt: bool,
	held_z: bool,
	held_slash: bool,
	is_in_game: bool = true
) -> bool:
	# Port of sub_8DDF4B (CConfig::IsItemSelectorKeyHeld)
	if not is_2p:
		return held_left_alt or held_right_alt
	if player_idx == 0:
		return held_left_alt or (is_in_game and held_z)
	if player_idx == 1:
		return held_right_alt or (is_in_game and held_slash)
	return false

static func get_move_vector_from_keys(player_idx: int, is_2p: bool, pressed_keys: Dictionary) -> Vector2:
	# Pure headless helper for movement vector calculation matching 0x8DCD96
	var mv := Vector2.ZERO
	if is_2p and player_idx == 0:
		if bool(pressed_keys.get(KEY_G, false)):
			mv.x += 1.0
		elif bool(pressed_keys.get(KEY_D, false)):
			mv.x -= 1.0
		elif bool(pressed_keys.get(KEY_F, false)) or bool(pressed_keys.get(KEY_V, false)):
			mv.y += 1.0
		elif bool(pressed_keys.get(KEY_R, false)):
			mv.y -= 1.0
	elif (not is_2p and player_idx == 0) or (is_2p and player_idx == 1):
		if bool(pressed_keys.get(KEY_RIGHT, false)):
			mv.x += 1.0
		elif bool(pressed_keys.get(KEY_LEFT, false)):
			mv.x -= 1.0
		elif bool(pressed_keys.get(KEY_DOWN, false)):
			mv.y += 1.0
		elif bool(pressed_keys.get(KEY_UP, false)):
			mv.y -= 1.0
	return mv

static func poll_move_vector(player_idx: int, is_2p: bool) -> Vector2:
	# Live Input polling matching 0x8DCD96 (no WASD in 1P/2P, no Numpad 2/4/6/8)
	var mv := Vector2.ZERO
	if is_2p and player_idx == 0:
		if Input.is_physical_key_pressed(KEY_G):
			mv.x += 1.0
		elif Input.is_physical_key_pressed(KEY_D):
			mv.x -= 1.0
		elif Input.is_physical_key_pressed(KEY_F) or Input.is_physical_key_pressed(KEY_V):
			mv.y += 1.0
		elif Input.is_physical_key_pressed(KEY_R):
			mv.y -= 1.0
	elif (not is_2p and player_idx == 0) or (is_2p and player_idx == 1):
		if Input.is_key_pressed(KEY_RIGHT):
			mv.x += 1.0
		elif Input.is_key_pressed(KEY_LEFT):
			mv.x -= 1.0
		elif Input.is_key_pressed(KEY_DOWN):
			mv.y += 1.0
		elif Input.is_key_pressed(KEY_UP):
			mv.y -= 1.0
	return mv
