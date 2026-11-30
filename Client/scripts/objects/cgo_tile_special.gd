class_name CGOTileSpecial
extends RefCounted

## Specialized ground tiles (CGOTileEntrance, CGOTileGBB, CGOTileLap), decorative overlay
## (CGOTileDecorator), and SpecialTile managers (CSpecialTileAttrList, CComponentAddOnSpecialTile,
## CMapActionTileControl).
## Spec: docs/migration/specs/special_tiles_hierarchy.md

const CTileInfoClass = preload("res://scripts/objects/ctile_info.gd")
const CGOTileGroundClass = preload("res://scripts/objects/cgo_tile_ground.gd")
const CGOTileStaticClass = preload("res://scripts/objects/cgo_tile_static.gd")
const CGameObjectClass = preload("res://scripts/objects/c_game_object.gd")

## Factory matching CPlayMap::CreateGroundTile (sub_72E942).
static func create_ground_tile(info: CTileInfoClass, t_name: String = "") -> CGOTileGroundClass:
	var tile_name: String = t_name if not t_name.is_empty() else (info.tile_name if info != null else "")
	if info != null and info.is_lap_tile:
		return CGOTileLap.new()
	if tile_name.begins_with("TileSquare_Ground/SquareGroundGBB"):
		return CGOTileGBB.new()
	if tile_name.begins_with("TileRPG_Ground/Entrance01") or tile_name.begins_with("TileRPG_Ground/Entrance02"):
		return CGOTileEntrance.new()
	return CGOTileGroundClass.new()


## RPG warp / exit portal tile (RTTI 0xe3039c, ctor sub_5BF068, open sub_5BF0C6, extends CGOTileGround).
class CGOTileEntrance extends CGOTileGround:
	var state_id: int = 0

	func open() -> void:
		# From sub_5BF0C6: if state == 0 -> state = 1
		if state_id == 0:
			state_id = 1

	func is_open() -> bool:
		return state_id != 0


## Rock-Paper-Scissors (Gawi-Bawi-Bo) ground tile (RTTI 0xe303d8, ctor sub_5BF877, init sub_5BF98B,
## set_state sub_5BF92D, update sub_5BF8E2, extends CGOTileGround).
class CGOTileGBB extends CGOTileGround:
	var choice: int = 0       # this[59] = i16(b[42..43]): 0/1/2
	var state_id: int = 0
	var queued_state: int = 0 # this[61]

	func init_tile(info: CTileInfoClass, obj_id: int, col: int, row: int) -> void:
		super.init_tile(info, obj_id, col, row)
		choice = info.special_ground_param if info != null else 0
		state_id = 0
		queued_state = 0

	func set_tile_state(new_state: int) -> void:
		# From sub_5BF92D: states 3 and 5 play immediately and guard non-3/5 updates via queued_state
		if new_state == 3 or new_state == 5:
			state_id = new_state
			return
		queued_state = new_state
		if state_id != 3 and state_id != 5:
			state_id = new_state

	func on_anim_finished() -> int:
		# From sub_5BF8E2: 2 -> 4; 3 or 5 -> queued_state
		if state_id == 2:
			set_tile_state(4)
		elif state_id == 3 or state_id == 5:
			state_id = queued_state
		return state_id


## Kart / Race lap & finish ground tile (RTTI 0xe30474, ctor sub_5C0424, init sub_5C05BF,
## pass sub_5C04D9, clear sub_5C0525, finish sub_5C056E, update sub_5C049F, extends CGOTileGround).
class CGOTileLap extends CGOTileGround:
	const SFX_LAP_FINISH := 125 # sub_5C056E @ 0x5c05b5

	var team_count: Array[int] = [0, 0] # this[59..60]
	var team_mask: int = 0              # this[61]
	var lap_index: int = -2             # this[62] = i16(b[42..43])
	var state_id: int = 0

	func init_tile(info: CTileInfoClass, obj_id: int, col: int, row: int) -> void:
		super.init_tile(info, obj_id, col, row)
		lap_index = info.special_ground_param if info != null else -2
		team_count = [0, 0]
		team_mask = 0
		state_id = 0

	func on_team_pass(team: int) -> int:
		# From sub_5C04D9: team in 0..1
		if team < 0 or team > 1:
			return state_id
		team_mask |= (1 << team)
		team_count[team] += 1
		if team_count[team] <= 1 or lap_index != 0:
			state_id = team_mask
		else:
			state_id = team_mask + 5
		return state_id

	func on_other_tile_clear(team: int) -> int:
		# From sub_5C0525
		if team < 0 or team > 1:
			return state_id
		team_mask &= ~(1 << team)
		state_id = 4
		return state_id

	func on_team_finish(team: int) -> Dictionary:
		# From sub_5C056E: clears team bit, transitions to 9 (if state in 6..8) else 4, SFX 125
		if team >= 0 and team <= 1:
			team_mask &= ~(1 << team)
		if state_id >= 6 and state_id <= 8:
			state_id = 9
		else:
			state_id = 4
		return {"state": state_id, "sfx_id": SFX_LAP_FINISH}

	func on_anim_finished() -> int:
		# From sub_5C049F: states 4 or 9 settle to team_mask
		if state_id == 4 or state_id == 9:
			state_id = team_mask
		return state_id


## Decorative tile overlay (RTTI 0xe3037c, ctor sub_5BEF8F, copy sub_72BC53, extends CGameObject directly).
class CGOTileDecorator extends CGameObject:
	var deco_sprite_name: String = ""
	var deco_offset: Vector2i = Vector2i.ZERO

	func init_decorator(sprite_name: String, col: int, row: int, off_x: int = 0, off_y: int = 0) -> void:
		deco_sprite_name = sprite_name
		deco_offset = Vector2i(off_x, off_y)
		set_cell(col, row)

	func blocks_movement() -> bool:
		return false

	func blocks_flame() -> bool:
		return false


## Special tile attribute list parsed from <specialtile><tile .../></specialtile> (RTTI 0xe220c8,
## ctor sub_4020A4, XML parser sub_492577 -> sub_49235C).
class CSpecialTileAttrList extends RefCounted:
	const TYPE_NONE := 0
	const TYPE_RANK_RECORD := 1       # "rankrecord"
	const TYPE_HACKING_CHECK_AREA := 2 # "hackingcheckarea"

	var entries: Array[Dictionary] = [] # [{col, row, type, attr1}]

	func add_entry(col: int, row: int, tile_type: int, attr1: int = -1) -> void:
		var a1: int = attr1
		if a1 <= 0 and tile_type == TYPE_HACKING_CHECK_AREA:
			a1 = -1 # sub_49235C @ 0x49254a
		entries.append({"col": col, "row": row, "type": tile_type, "attr1": a1})

	func parse_tile_dict(attrs: Dictionary) -> void:
		# From sub_48F299 ("%d%*c%d") -> sub_49235C -> sub_A21090: pos="col,row" (col first, row second)
		var col: int = int(attrs.get("col", 0))
		var row: int = int(attrs.get("row", 0))
		if attrs.has("pos"):
			var parts: PackedStringArray = str(attrs["pos"]).split(",")
			if parts.size() >= 2:
				col = int(parts[0].strip_edges())
				row = int(parts[1].strip_edges())
		var t_str: String = str(attrs.get("type", "")).to_lower()
		var t_val: int = TYPE_NONE
		if t_str == "rankrecord":
			t_val = TYPE_RANK_RECORD
		elif t_str == "hackingcheckarea":
			t_val = TYPE_HACKING_CHECK_AREA
		var attr1: int = int(attrs.get("attr1", -1))
		add_entry(col, row, t_val, attr1)

	func get_entries() -> Array[Dictionary]:
		return entries

	func clear() -> void:
		entries.clear()


## Special tile component AddOn (RTTI 0xe255cc, AddOnID = 5, ctor sub_485A26, init sub_485319,
## update sub_4858DA -> sub_48552E + sub_485759, packet 578 sub_4858FE, HUD render sub_484A05).
class CComponentAddOnSpecialTile extends RefCounted:
	const ADDON_ID := 5
	const MAX_SLOTS := 17       # slot <= 16 (sub_4849D1 @ 0x4849e6)
	const MAX_LOCAL_PLAYERS := 2
	const MAX_CHECKPOINT_PLAYERS := 3 # player <= 2 (sub_485701 @ 0x48571d)
	const OLYMPIC_GROUPS: Array[int] = [131, 134] # sub_484A05 @ 0x484a30

	var attr_list: CSpecialTileAttrList = null
	var finished: Array[bool] = [false, false]
	var player_times: Array[int] = []
	var visited_checkpoints: Array[Dictionary] = [{}, {}, {}]

	func _init() -> void:
		player_times.resize(MAX_SLOTS)
		player_times.fill(0)

	func init_addon(list: CSpecialTileAttrList) -> void:
		# From sub_485319
		attr_list = list
		finished = [false, false]
		player_times.fill(0)
		visited_checkpoints = [{}, {}, {}]

	func update_players(players: Array, elapsed_ms: int) -> Array[Dictionary]:
		# From sub_4858DA -> sub_48552E (rankrecord) + sub_485759 (checkpoints).
		# players: [{local_idx, slot, player_id, cell: Vector2i}]
		# Returns outbound event records mirroring packet 215 sub 0 / sub 1.
		var events: Array[Dictionary] = []
		if attr_list == null:
			return events
		var entries: Array[Dictionary] = attr_list.get_entries()
		for p in players:
			if not (p is Dictionary):
				continue
			var lidx: int = int(p.get("local_idx", 0))
			var slot: int = int(p.get("slot", lidx))
			var pid: int = int(p.get("player_id", slot))
			var p_cell: Vector2i = p.get("cell", Vector2i(-1, -1))
			if lidx < 0 or lidx >= MAX_LOCAL_PLAYERS or slot < 0 or slot >= MAX_SLOTS:
				continue
			# sub_48552E: RankRecord (type == 1)
			if not finished[lidx]:
				player_times[slot] = elapsed_ms
				for e in entries:
					if int(e.type) == CSpecialTileAttrList.TYPE_RANK_RECORD \
							and int(e.col) == p_cell.x and int(e.row) == p_cell.y:
						finished[lidx] = true
						events.append({"packet": 215, "sub": 0, "player_id": pid, "time_ms": player_times[slot]})
						break
			# sub_485759: HackingCheckArea / Checkpoints (type == 2)
			for e in entries:
				if int(e.type) == CSpecialTileAttrList.TYPE_HACKING_CHECK_AREA \
						and int(e.col) == p_cell.x and int(e.row) == p_cell.y:
					var cp_id: int = int(e.attr1)
					if not visited_checkpoints[lidx].has(cp_id):
						visited_checkpoints[lidx][cp_id] = true
						events.append({
							"packet": 215,
							"sub": 1,
							"player_id": pid,
							"checkpoint_id": cp_id,
							"col": p_cell.x,
							"row": p_cell.y,
						})
		return events

	func sync_player_time(slot: int, time_ms: int) -> void:
		# From sub_4849D1 (packet 578 sub 0)
		if slot >= 0 and slot < MAX_SLOTS:
			player_times[slot] = time_ms

	func sync_checkpoints(local_idx: int, count: int) -> void:
		# From sub_485701 (packet 578 sub 1, player <= 2 @ 0x48571d)
		if local_idx < 0 or local_idx >= MAX_CHECKPOINT_PLAYERS:
			return
		for i in range(count):
			visited_checkpoints[local_idx][i] = true

	static func is_olympic_hud_group(map_group_id: int) -> bool:
		return map_group_id in OLYMPIC_GROUPS


## StageClearScript tile control action (RTTI 0xe418b0, ctor sub_776DA9, parse sub_776F14, exec sub_776E2D).
class CMapActionTileControl extends RefCounted:
	const TILE_TYPE_INVALID := -1
	const TILE_TYPE_STATIC := 1
	const PACKET_ID := 125
	const SUB_OPCODE := 36

	var tile_type: int = TILE_TYPE_INVALID
	var col: int = -1
	var row: int = -1
	var state: int = -1
	var repeat: int = 0

	func parse_attrs(attrs: Dictionary) -> bool:
		# From sub_776F14: requires tiletype, col, row, state; repeat optional (default 0)
		if not (attrs.has("tiletype") and attrs.has("col") and attrs.has("row") and attrs.has("state")):
			tile_type = TILE_TYPE_INVALID
			return false
		var t_str: String = str(attrs["tiletype"])
		tile_type = TILE_TYPE_STATIC if t_str == "static" else TILE_TYPE_INVALID
		col = int(attrs["col"])
		row = int(attrs["row"])
		state = int(attrs["state"])
		repeat = int(attrs.get("repeat", 0))
		return tile_type != TILE_TYPE_INVALID

	func build_packet_payload() -> Dictionary:
		# From sub_776E2D: packet 125 sub-opcode 36
		return {
			"packet": PACKET_ID,
			"sub": SUB_OPCODE,
			"tiletype": tile_type,
			"col": col,
			"row": row,
			"state": state,
			"repeat": repeat,
		}

	func apply_to_static_tile(tile: CGOTileStaticClass, state_count: int = -1) -> bool:
		# Matches sub_7BFD01 @ 0x7c06dd..0x7c078b (inbound sub-opcode 40):
		# SetState(state) + sub_58D3AE(tile, repeat == 0) (one-shot when repeat == 0).
		if tile_type != TILE_TYPE_STATIC or tile == null:
			return false
		if tile is CGOTileStaticClass.CGOTileStaticLucci:
			return (tile as CGOTileStaticClass.CGOTileStaticLucci).apply_script_state(state, repeat != 0, state_count)
		tile.set_tile_state(state)
		tile.anim_loop = (repeat != 0)
		return true
