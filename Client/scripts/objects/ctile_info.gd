class_name CTileInfo
extends Resource

## Tile attribute resource & loader (CA.exe CMapObjToTileInfo, RTTI .?AVCMapObjToTileInfo@@ @ 0xe54e08).
## Parses 52-byte tagged-union hex blobs directly from TileInfo/TileInfoList/data.xml (0x97818D -> 0x977FFB).

const DATA_PATH := "res://Assets/fx/TileInfo/TileInfoList/data.xml"
const TILE_INFO_BYTES := 52
const DEFAULT_BOX_HP := 1
const INDESTRUCTIBLE_HP := 255

# Tile33 SnowBallFight special codes (CPlayMap::SetTile33 @ 0x723F4A, slide handler @ 0x44D47D)
const TILE33_NONE := 0
const TILE33_PASS_UP := 1
const TILE33_PASS_DOWN := 2
const TILE33_PASS_LEFT := 3
const TILE33_PASS_RIGHT := 4
const TILE33_TURN_BLOCK_RT := 5
const TILE33_TURN_BLOCK_LT := 6
const TILE33_TURN_BLOCK_RB := 7
const TILE33_TURN_BLOCK_LB := 8
const TILE33_SNOW_BOOM := 9
const TILE33_TURN_BOX_RT := 10
const TILE33_TURN_BOX_LT := 11
const TILE33_TURN_BOX_RB := 12
const TILE33_TURN_BOX_LB := 13
const TILE33_MAX_BOUNCES := 6 # 0x44D47D @ 0x44d788: this[386] > 6 stops slide
const TILE33_SNOW_BOOM_SFX := 521 # 0x44D47D @ 0x44db54
const TILE33_SNOW_DUST_SFX := 523 # CGOSnowDustEffect::Init 0x585D54 @ 0x585d92
const TILE33_SNOW_DUST_SPRITE := "Effect/SnowDust" # 0x585D54 @ 0x585d63

const _TILE33_BY_NAME := {
	"Tile33_Passble/Pass_Up": TILE33_PASS_UP,
	"Tile33_Passble/Pass_Down": TILE33_PASS_DOWN,
	"Tile33_Passble/Pass_Left": TILE33_PASS_LEFT,
	"Tile33_Passble/Pass_Right": TILE33_PASS_RIGHT,
	"Tile33_Static/TurnBlock_RT": TILE33_TURN_BLOCK_RT,
	"Tile33_Static/TurnBlock_LT": TILE33_TURN_BLOCK_LT,
	"Tile33_Static/TurnBlock_RB": TILE33_TURN_BLOCK_RB,
	"Tile33_Static/TurnBlock_LB": TILE33_TURN_BLOCK_LB,
	"Tile33_Passble/SnowBoom": TILE33_SNOW_BOOM,
	"Tile33_Passble/SnowBoom2": TILE33_SNOW_BOOM,
	"Tile33_Box/TurnBox_RT": TILE33_TURN_BOX_RT,
	"Tile33_Box/TurnBox_LT": TILE33_TURN_BOX_LT,
	"Tile33_Box/TurnBox_RB": TILE33_TURN_BOX_RB,
	"Tile33_Box/TurnBox_LB": TILE33_TURN_BOX_LB,
}

@export var tile_name: String = ""
@export var tile_type: int = 0 # 0=Ground, 1=Static, 2=Box, 3=Passable, 4=Deco
@export var width: int = 1
@export var height: int = 1

# type == 0 (Ground)
@export var is_conveyor: bool = false # b[12] > 0 (TileConv/Conv*: 2 px/tick @ 0x5C02AA -> 0x5BFA43)
@export var conveyor_speed_px_per_tick: int = 0 # b[12]: pixels per 30ms tick (2 px/tick = 66.67 px/s)
@export var conveyor_in_mask: int = 0 # b[16]: 1=Left, 2=Up, 4=Right, 8=Down
@export var conveyor_out_dir: int = -1 # b[20]: 0=Left, 1=Up, 2=Right, 3=Down, 255=-1
@export var is_special_ground: bool = false # b[24] == 1 (IslandA* / Cliff* / Waterway*: no bomb rest / no spring)
@export var is_chain_explode_ground: bool = false # b[28] != 0 (sub_5BFDF7: Tile03_Ground/Tile07 chain explode)
@export var is_rail_or_race_ground: bool = false # b[32] != 0 (sub_5BFDFE: Rail00..06 / Tile12_Ground/* speed & no-shadow)
@export var is_lap_tile: bool = false # b[40] != 0 (sub_5C02AA @ 0x5c0346, sub_72E942 -> CGOTileLap)
@export var special_ground_param: int = 0 # i16_le(b[42..43]) (sub_5C02AA @ 0x5c0350: Lap idx / GBB choice / 10000 PinGround01)
@export var is_pin_ground: bool = false # type == 0 and special_ground_param >= 10000 (0x71F913 -> 0x72975F -> 0x58F806)

# type == 1 (Static)
@export var custom_static_id: int = 0 # b[16..19] (sub_5C15DF -> sub_7453F6)
@export var is_lucci_pillar: bool = false # b[24] == 1 (sub_7526AC @ 0x7526d1: Tile17_Static/Lucci00)

# type == 2 (Box: CGOTileFixedBox / CGOTileMoveAbleBox)
@export var hp: int = 1 # b[4] (0 -> 1 @ 0x5BF3C0; >= 255 indestructible @ 0x5BF6F9)
@export var is_movable: bool = false # b[8] != 0 -> CGOTileMoveAbleBox
@export var spike_dir_mask: int = 0 # b[12] (v9[68], PinBlock01..05 / Urchins00: 1,2,4,8,16)
@export var explode_on_break: bool = false # b[13] != 0 (v9[69], ExplodeBlock01 -> sub_7322B5 @ 0x5BF5BD)

# type == 3 (Passable: CGOTilePassable)
@export var player_passable_dirs: Array[bool] = [true, true, true, true] # b[4..7] (sub_5C0E98)
@export var bomb_passable_dirs: Array[bool] = [true, true, true, true] # b[8..11] (sub_5C1030)
@export var passable_dirs: Array[bool] = [true, true, true, true] # b[12..15] flame passable (sub_5C10E1)
@export var item_visible_inside: bool = false # b[16] != 0 (ca.exe.c:666537)
@export var bomb_visible_inside: bool = false # b[17] != 0 (ca.exe.c:333307)
@export var detonate_bomb_on_touch: bool = false # b[18] != 0 (PinTile01 spike pit)
@export var conceals_bomber: bool = false # b[19] == 0 (sub_59F04D)
@export var draw_under_player: bool = false # b[20] != 0 (ca.exe.c:661370)
@export var indestructible_by_flame: bool = false # b[24] != 0 (sub_70F346 @ 0x70f47c)

@export var blocks_movement: bool = false
@export var blocks_flame: bool = false
@export var no_spring: bool = false # sub_5CA183 -> sub_72985E (type 1 b[12..15] != 0, type 3 b[28..31] != 0)

static var _by_name: Dictionary = {}
static var _loaded: bool = false

static func _hex_byte(raw_hex: String, byte_idx: int) -> int:
	var pos: int = byte_idx * 2
	if raw_hex.length() < pos + 2:
		return 0
	return raw_hex.substr(pos, 2).hex_to_int()

static func _hex_i16_le(raw_hex: String, byte_idx: int) -> int:
	var v: int = _hex_byte(raw_hex, byte_idx) | (_hex_byte(raw_hex, byte_idx + 1) << 8)
	return v - 0x10000 if (v & 0x8000) != 0 else v

static func _hex_u32_le(raw_hex: String, byte_idx: int) -> int:
	return _hex_byte(raw_hex, byte_idx) \
		| (_hex_byte(raw_hex, byte_idx + 1) << 8) \
		| (_hex_byte(raw_hex, byte_idx + 2) << 16) \
		| (_hex_byte(raw_hex, byte_idx + 3) << 24)

static func from_raw(t_name: String, raw_hex: String) -> CTileInfo:
	var res: CTileInfo = new()
	res.tile_name = t_name
	res.tile_type = _hex_u32_le(raw_hex, 0)
	res.width = _hex_u32_le(raw_hex, 4)
	res.height = _hex_u32_le(raw_hex, 8)

	match res.tile_type:
		0: # Ground (normal / conveyor / island)
			res.blocks_movement = false
			res.blocks_flame = false
			res.conveyor_speed_px_per_tick = _hex_byte(raw_hex, 12)
			res.is_conveyor = res.conveyor_speed_px_per_tick > 0
			res.conveyor_in_mask = _hex_byte(raw_hex, 16)
			var out_d: int = _hex_byte(raw_hex, 20)
			res.conveyor_out_dir = out_d if out_d < 4 else -1
			res.is_special_ground = _hex_byte(raw_hex, 24) != 0
			res.is_chain_explode_ground = _hex_byte(raw_hex, 28) != 0
			res.is_rail_or_race_ground = _hex_byte(raw_hex, 32) != 0
			res.is_lap_tile = _hex_byte(raw_hex, 40) != 0
			res.special_ground_param = _hex_i16_le(raw_hex, 42)
			res.is_pin_ground = res.special_ground_param >= 10000 # 0x71F913 (Tile16_Ground/PinGround01)
		1: # Static wall/obstacle
			res.blocks_movement = true
			res.blocks_flame = true
			res.no_spring = _hex_u32_le(raw_hex, 12) != 0 # sub_5CA183 (this[3] != 0 -> 161 unjumpable Static tiles)
			res.custom_static_id = _hex_u32_le(raw_hex, 16)
			res.is_lucci_pillar = _hex_byte(raw_hex, 24) == 1
			# Static 4-face spikes (CPlayMap::LoadMap 0x73673A..0x7367E4 -> sub_72964B):
			# b[20..23] indexed by incoming bomb dir (0=L->Right face 0x04, 1=U->Down 0x08, 2=R->Left 0x01, 3=D->Up 0x02).
			# Check s0..s3 <= 1 to match PinPillar01..05 & Temple08 while rejecting uninitialized stack padding (0x8c/0xcc/0xf0) in TileSquare/*Box_*.
			var s0: int = _hex_byte(raw_hex, 20)
			var s1: int = _hex_byte(raw_hex, 21)
			var s2: int = _hex_byte(raw_hex, 22)
			var s3: int = _hex_byte(raw_hex, 23)
			if s0 <= 1 and s1 <= 1 and s2 <= 1 and s3 <= 1:
				res.spike_dir_mask = (0x04 if s0 == 1 else 0) | (0x08 if s1 == 1 else 0) | (0x01 if s2 == 1 else 0) | (0x02 if s3 == 1 else 0)
		2: # Breakable / Movable Box
			res.blocks_movement = true
			res.blocks_flame = true
			var raw_hp: int = _hex_byte(raw_hex, 4)
			res.hp = raw_hp if raw_hp > 0 else DEFAULT_BOX_HP # 0x5BF3C0 @ 0x5bf46f
			res.is_movable = _hex_byte(raw_hex, 8) != 0
			res.spike_dir_mask = _hex_byte(raw_hex, 12) # v9[68]
			res.explode_on_break = _hex_byte(raw_hex, 13) != 0 # v9[69]
		3: # Passable bush / tent / water / pin tile
			res.player_passable_dirs = [
				_hex_byte(raw_hex, 4) != 0,
				_hex_byte(raw_hex, 5) != 0,
				_hex_byte(raw_hex, 6) != 0,
				_hex_byte(raw_hex, 7) != 0,
			]
			res.bomb_passable_dirs = [
				_hex_byte(raw_hex, 8) != 0,
				_hex_byte(raw_hex, 9) != 0,
				_hex_byte(raw_hex, 10) != 0,
				_hex_byte(raw_hex, 11) != 0,
			]
			res.passable_dirs = [
				_hex_byte(raw_hex, 12) != 0,
				_hex_byte(raw_hex, 13) != 0,
				_hex_byte(raw_hex, 14) != 0,
				_hex_byte(raw_hex, 15) != 0,
			]
			res.item_visible_inside = _hex_byte(raw_hex, 16) != 0
			res.bomb_visible_inside = _hex_byte(raw_hex, 17) != 0
			res.detonate_bomb_on_touch = _hex_byte(raw_hex, 18) != 0
			res.conceals_bomber = _hex_byte(raw_hex, 19) == 0 # sub_59F04D
			res.draw_under_player = _hex_byte(raw_hex, 20) != 0
			res.indestructible_by_flame = _hex_byte(raw_hex, 24) != 0 # sub_70F346
			res.no_spring = _hex_u32_le(raw_hex, 28) != 0 # sub_5CA183 (this[7] != 0 -> BasicBlock_pass00/01)
			res.blocks_movement = not (res.player_passable_dirs[0] or res.player_passable_dirs[1] or res.player_passable_dirs[2] or res.player_passable_dirs[3])
			res.blocks_flame = not (res.passable_dirs[0] or res.passable_dirs[1] or res.passable_dirs[2] or res.passable_dirs[3])
		_: # Deco (4)
			res.blocks_movement = false
			res.blocks_flame = false
	return res

static func from_dict(t_name: String, entry: Dictionary) -> CTileInfo:
	var raw_hex: String = str(entry.get("raw", ""))
	if raw_hex.length() >= 24:
		return from_raw(t_name, raw_hex)
	var res: CTileInfo = new()
	res.tile_name = t_name
	res.tile_type = int(entry.get("type", 0))
	res.width = int(entry.get("width", 1))
	res.height = int(entry.get("height", 1))
	return res

static func load_data(file_path: String = DATA_PATH) -> void:
	if _loaded and not _by_name.is_empty():
		return
	if not FileAccess.file_exists(file_path):
		return
	var xml := XMLParser.new()
	if xml.open(file_path) != OK:
		return
	_by_name.clear()
	while xml.read() == OK:
		if xml.get_node_type() == XMLParser.NODE_ELEMENT and xml.get_node_name() == "Tile":
			var t_name: String = xml.get_named_attribute_value_safe("Name")
			var raw_hex: String = xml.get_named_attribute_value_safe("Data")
			if not t_name.is_empty() and raw_hex.length() >= TILE_INFO_BYTES * 2:
				_by_name[t_name] = from_raw(t_name, raw_hex)
	_loaded = true

static func get_count() -> int:
	load_data()
	return _by_name.size()

static func has_spike_for_dir(mask: int, dir_idx: int) -> bool:
	# From sub_7299A8 (CPlayMap::HasSpikeForDir):
	# dir -1=omni(0x10), 0=Left->Right face(0x04), 1=Up->Down face(0x08), 2=Right->Left face(0x01), 3=Down->Up face(0x02)
	match dir_idx:
		-1: return (mask & 0x10) != 0
		0: return (mask & 0x04) != 0
		1: return (mask & 0x08) != 0
		2: return (mask & 0x01) != 0
		3: return (mask & 0x02) != 0
		_: return false

static func get_info(t_name: String) -> CTileInfo:
	load_data()
	return _by_name.get(t_name, null)

static func get_tile33_code(t_name: String) -> int:
	# Exact 14-name lookup from CPlayMap::SetTile33 (0x723F4A)
	return int(_TILE33_BY_NAME.get(t_name, TILE33_NONE))

static func is_tile33_turn_box(code: int) -> bool:
	return code >= TILE33_TURN_BOX_RT and code <= TILE33_TURN_BOX_LB

static func resolve_tile33_hit(code: int, cur_dir: int, bounce_count: int) -> Dictionary:
	# Exact redirect/mirror/explode switch from 0x44D47D (0x44d772..0x44db5c)
	# dir encoding: 0=Left, 1=Up, 2=Right, 3=Down
	if code <= TILE33_NONE or code >= 14 or bounce_count > TILE33_MAX_BOUNCES:
		return {"action": "stop", "new_dir": -1, "sfx_id": -1}
	match code:
		TILE33_PASS_UP:
			return {"action": "redirect", "new_dir": 1, "sfx_id": -1}
		TILE33_PASS_DOWN:
			return {"action": "redirect", "new_dir": 3, "sfx_id": -1}
		TILE33_PASS_LEFT:
			return {"action": "redirect", "new_dir": 0, "sfx_id": -1}
		TILE33_PASS_RIGHT:
			return {"action": "redirect", "new_dir": 2, "sfx_id": -1}
		TILE33_TURN_BLOCK_RT, TILE33_TURN_BOX_RT:
			if cur_dir == 2:
				return {"action": "redirect", "new_dir": 3, "sfx_id": -1}
			if cur_dir == 1:
				return {"action": "redirect", "new_dir": 0, "sfx_id": -1}
			return {"action": "stop", "new_dir": -1, "sfx_id": -1}
		TILE33_TURN_BLOCK_LT, TILE33_TURN_BOX_LT:
			if cur_dir == 0:
				return {"action": "redirect", "new_dir": 3, "sfx_id": -1}
			if cur_dir == 1:
				return {"action": "redirect", "new_dir": 2, "sfx_id": -1}
			return {"action": "stop", "new_dir": -1, "sfx_id": -1}
		TILE33_TURN_BLOCK_RB, TILE33_TURN_BOX_RB:
			if cur_dir == 2:
				return {"action": "redirect", "new_dir": 1, "sfx_id": -1}
			if cur_dir == 3:
				return {"action": "redirect", "new_dir": 0, "sfx_id": -1}
			return {"action": "stop", "new_dir": -1, "sfx_id": -1}
		TILE33_TURN_BLOCK_LB, TILE33_TURN_BOX_LB:
			if cur_dir == 0:
				return {"action": "redirect", "new_dir": 1, "sfx_id": -1}
			if cur_dir == 3:
				return {"action": "redirect", "new_dir": 2, "sfx_id": -1}
			return {"action": "stop", "new_dir": -1, "sfx_id": -1}
		TILE33_SNOW_BOOM:
			return {"action": "explode", "new_dir": -1, "sfx_id": TILE33_SNOW_BOOM_SFX}
		_:
			return {"action": "stop", "new_dir": -1, "sfx_id": -1}
