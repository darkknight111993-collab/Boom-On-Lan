class_name CGOTileStatic
extends "res://scripts/objects/cgo_tile_fixed.gd"

## Unbreakable wall / obstacle tile (CA.exe RTTI .?AVCGOTileStatic@@ @ 0xe24184, ctor sub_5C157A, Init sub_5C1611, type == 1).
## Includes factory sub_72E66B and specialized static subclasses (Button, Reactive, Lucci, Fishing).

const FISHING_STATIC_NAME := "TileTransParent_Static/FishingStatic" # dword_E3EC5C @ 0xC01DD6

var spike_dir_mask: int = 0
var state_id: int = 0

func init_tile(info: CTileInfoClass, obj_id: int, col: int, row: int) -> void:
	super.init_tile(info, obj_id, col, row)
	spike_dir_mask = info.spike_dir_mask if info != null else 0
	state_id = 0

func get_spike_dir_mask() -> int:
	if spike_dir_mask != 0:
		return spike_dir_mask
	return tile_info.spike_dir_mask if tile_info != null else 0

func get_custom_static_id() -> int:
	# From sub_5C15DF (returns *(DWORD*)(this[43] + 16))
	return tile_info.custom_static_id if tile_info != null else 0

func is_capturable_static() -> bool:
	# From sub_743780 @ 0x743913: custom_static_id in 10001..10199
	var cid: int = get_custom_static_id()
	return cid >= 10001 and cid <= 10199

func get_captured_sprite_name() -> String:
	# From sub_7453F6 @ 0x745461..0x745485: 10101..10199 -> "Tile15_Static/Aft%02d"
	var cid: int = get_custom_static_id()
	if cid >= 10101 and cid <= 10199:
		return "Tile15_Static/Aft%02d" % (cid - 10100)
	return ""

func set_tile_state(new_state: int) -> void:
	state_id = new_state

func get_tile_state() -> int:
	return state_id

## Factory matching CPlayMap::CreateStaticTile (sub_72E66B).
static func create_for_info(info: CTileInfoClass, t_name: String = "", is_square: bool = true) -> CGOTileStatic:
	var tile_name: String = t_name if not t_name.is_empty() else (info.tile_name if info != null else "")
	if tile_name.begins_with("Tile17_Static/") or tile_name.begins_with("Tile22_Static/"):
		return CGOTileStaticLucci.new()
	if tile_name.begins_with("Tile18_Static/RabbitStone") or tile_name.begins_with("Tile19_Static/Coffee"):
		return CGOTileStaticReactive.new()
	var btn_prefix: String = "TileSquare/SquareStaticBt" if is_square else "TileLobbySquare/SquareBt"
	if tile_name.begins_with(btn_prefix):
		return CGOTileStaticButton.new(tile_name, is_square)
	if tile_name == FISHING_STATIC_NAME:
		return CGOTileStaticFishing.new()
	return CGOTileStatic.new()


## Interactive Square/Lobby static button (RTTI 0xe24160, ctor sub_5C189F, update sub_5C168E, hover sub_876528/sub_4C38C5).
class CGOTileStaticButton extends CGOTileStatic:
	const SFX_FRIEND_SEARCH := 208 # 0x5C1A1F
	const SFX_GAME_PLAY := 77      # 0x5C1A45

	var initialized: bool = false
	var button_sprite_name: String = ""
	var hover_sfx_id: int = -1
	var button_id: int = -1
	var ui_offset: Vector2i = Vector2i.ZERO
	var tooltip_offset: Vector2i = Vector2i.ZERO
	var tooltip_enabled: bool = false

	func _init(tile_name: String = "", is_square: bool = true) -> void:
		if tile_name.is_empty():
			return
		var prefix: String = "TileSquare/" if is_square else "TileLobbySquare/"
		var idx: int = tile_name.find(prefix)
		if idx != -1:
			var suffix: String = tile_name.substr(idx + prefix.length())
			button_sprite_name = ("Square/%sBt" if is_square else "LobbySquare/%sBt") % suffix
			if tile_name.find("SquareStaticBtFriendSearch") != -1:
				hover_sfx_id = SFX_FRIEND_SEARCH
			if tile_name.find("SquareStaticBtGamePlay") != -1:
				hover_sfx_id = SFX_GAME_PLAY

	func setup_button(btn_id: int, off_x: int, off_y: int) -> void:
		# From sub_5C1A6C
		button_id = btn_id
		ui_offset = Vector2i(off_x, off_y)
		if button_sprite_name == "LobbySquare/SquareBtFishingBoardBt":
			tooltip_enabled = true
			tooltip_offset = Vector2i(-2, -5)
		else:
			tooltip_enabled = false
		initialized = true

	func is_point_in_hover_box(px: int, py: int) -> bool:
		# From sub_876528 / sub_4C38C5: padded pixel bounds around tile footprint
		var w: int = tile_info.width if tile_info != null else 1
		var h: int = tile_info.height if tile_info != null else 1
		var tile_x: int = 40 * cell.x
		var tile_y: int = 40 * (cell.y + 1)
		return px >= tile_x - 80 and px <= tile_x + 40 * (w + 2) \
			and py >= tile_y - 40 * (h + 2) and py <= tile_y + 80

	func update_hover(px: int, py: int) -> int:
		# Returns hover_sfx_id on hover enter (state 0 -> 1), else -1.
		var inside: bool = is_point_in_hover_box(px, py)
		if inside:
			if state_id == 0:
				state_id = 1
				return hover_sfx_id
		elif state_id != 0:
			state_id = 0
		return -1

	func on_anim_finished() -> void:
		# From sub_5C168E: initialized && ret == 2 && state == 1 -> state = 2
		if initialized and state_id == 1:
			state_id = 2


## Proximity & idle-fidget reactive static tile (RTTI 0xe304d4, ctor sub_5C1D0A, proximity sub_5C1C6A, update sub_5C1DC6).
class CGOTileStaticReactive extends CGOTileStatic:
	const MAX_PLAYERS := 16
	const IDLE_BASE := 200
	const IDLE_RANGE := 66 # rand() % 66 + 200 (sub_5C1C36)

	var player_near: Array[bool] = []
	var idle_interval: int = IDLE_BASE
	var last_trigger_time: int = 0

	func _init() -> void:
		player_near.resize(MAX_PLAYERS)
		player_near.fill(false)
		idle_interval = roll_idle_interval()

	static func roll_idle_interval() -> int:
		# From sub_5C1C36: rand() % 66 + 200 -> [200..265]
		return (randi() % IDLE_RANGE) + IDLE_BASE

	func check_player_proximity(player_cells: Array) -> bool:
		# From sub_5C1C6A: edge-triggered 3x3 Chebyshev neighborhood for up to 16 players
		var triggered: bool = false
		var count: int = mini(player_cells.size(), MAX_PLAYERS)
		for i in range(count):
			var p_cell: Variant = player_cells[i]
			if not (p_cell is Vector2i):
				continue
			var dx: int = absi(cell.x - (p_cell as Vector2i).x)
			var dy: int = absi(cell.y - (p_cell as Vector2i).y)
			if dx > 1 or dy > 1:
				player_near[i] = false
			elif not player_near[i]:
				triggered = true
				player_near[i] = true
		return triggered

	func update_reactive(now_time: int, player_cells: Array, anim_done: bool = false) -> int:
		# From sub_5C1DC6
		if state_id != 0:
			if state_id > 0 and state_id <= 3 and anim_done:
				state_id = 0
		elif check_player_proximity(player_cells):
			last_trigger_time = now_time
			state_id = 3
		elif (now_time - last_trigger_time) > idle_interval:
			last_trigger_time = now_time
			idle_interval = roll_idle_interval()
			state_id = 2
		return state_id


## Lucci / script-controlled static pillar (RTTI 0xe41010, ctor sub_752606, update sub_7526AC, set_state sub_7526F2, oneshot sub_75266E).
class CGOTileStaticLucci extends CGOTileStatic:
	var loop_mode: bool = true # this[44] = 1
	var return_state: int = 0  # this[45]

	func is_lucci_pillar() -> bool:
		return tile_info != null and tile_info.is_lucci_pillar

	func set_tile_state(new_state: int) -> void:
		# From sub_7526F2
		loop_mode = true
		state_id = new_state

	func set_oneshot_state(new_state: int) -> void:
		# From sub_75266E
		if loop_mode or new_state != state_id:
			loop_mode = false
			return_state = state_id
		state_id = new_state

	func on_anim_finished() -> int:
		# From sub_7526AC: b[24] == 1 && state == 2 -> state = 1; else !loop_mode -> return_state
		if is_lucci_pillar() and state_id == 2:
			set_tile_state(1)
		elif not loop_mode:
			set_tile_state(return_state)
		return state_id

	func apply_script_state(target_state: int, repeat: bool, state_count: int = -1) -> bool:
		# From sub_752F7A: validate bounds if state_count known, then loop vs one-shot
		if target_state < 0 or (state_count > 0 and target_state >= state_count):
			return false
		if repeat:
			set_tile_state(target_state)
		else:
			set_oneshot_state(target_state)
		return true


## Fishing spot static marker subclass (RTTI 0xe242ec, ctor sub_4529F2, exact name TileTransParent_Static/FishingStatic).
class CGOTileStaticFishing extends CGOTileStatic:
	pass
