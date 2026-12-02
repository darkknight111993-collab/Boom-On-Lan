extends Node2D
# Map viewer & Battleground engine with:
# - Full 30ms fixed-tick ObjectTable animations (CGameObjectTemplate::sub_45F608)
# - CGOTilePassable bush shaking (sub_45E96E), CGOTileFixedBox breaking (sub_45DBF1)
# - CGOTileStaticReactive random/proximity triggers (sub_5F2B61)
# - CGOItem floating/shadow (sub_457DA7)
# - Playable character movement with Corner Sliding / Corner Assist (GAME_PLAN.md §5.1)
# - Bomb placement, one-way exit collision, 2.7s fuse & chain reaction (GAME_PLAN.md §5.2)
# - 4-direction water flame propagation, box breaking & item drops (GAME_PLAN.md §5.2)
# - Bubble trap, 5s countdown, teammate rescue & enemy pop kill (GAME_PLAN.md §5.3)
# - Item pickups: Bomb, Fire, Roller, MaxPower (GAME_PLAN.md §5.4)
# - Bot AI with danger evasion, tactical bomb placement & item seeking
# - HUD digital timer countdown (3:00 -> 0:00) and Game Over WIN/LOSE banners

const CELL := 40
const TICK_SEC := 0.03 # CA.exe fixed 30ms update tick (0x1E ms)

@export var embedded := false
@export var initial_map := "Camp08"
@export var show_spawns := true
@export var spawn_monsters_enabled := false # Tạm thời ẩn quái và NPC theo yêu cầu
@export var bot_ai_enabled := true # Bật AI bot trong trận thật (tắt thủ công ở scene test)
@export var spawn_p2_enabled := true # Cho phép tắt P2/Bot trong màn test 1P thuần túy
@export var game_mode_id := 0 # CComponent::MODE_DEFAULT (0), MODE_HEDGEHOG (11) (sub_73D4B0)

const CComponentClass = preload("res://scripts/modes/c_component.gd")
const CGameStageControllerClass = preload("res://scripts/modes/c_game_stage_controller.gd")
const CComponentAddOnAIClass = preload("res://scripts/modes/c_component_addon_ai.gd")
const CGridManClass = preload("res://scripts/ai/c_grid_man.gd")
const CAIPlayerClass = preload("res://scripts/ai/c_ai_player.gd")
const CAIBattleComponentClass = preload("res://scripts/modes/c_ai_battle_component.gd")
const CMonsterComponentClass = preload("res://scripts/modes/c_monster_component.gd")
const CMapScriptSprinklerClass = preload("res://scripts/modes/c_map_script_sprinkler.gd")
const CDynamicMapManClass = preload("res://scripts/modes/c_dynamic_map_man.gd")
const CSkillTableManClass = preload("res://scripts/modes/c_skill_table_man.gd")
const CGOBossMonClass = preload("res://scripts/objects/cgo_boss_mon.gd")
const CGOMonMissileClass = preload("res://scripts/objects/cgo_mon_missile.gd")
const CKeyMapperClass = preload("res://scripts/input/c_key_mapper.gd")
var _mode_components: Array = [] # CGameStage::this[5413] active CComponent list (sub_70A304)
var _key_mapper: CKeyMapperClass = CKeyMapperClass.new() # CConfig::MapKey/MapKeyDown (0x8DCD96/0x8DD392)
var _held_left_alt: bool = false
var _held_right_alt: bool = false
var _stage_ctrl: CGameStageControllerClass = CGameStageControllerClass.new() # CGameStage lifecycle (0x70A647/0x70B57D)
var _monster_comp: CMonsterComponentClass = null
var _sprinkler_script: CMapScriptSprinklerClass = null
var _skill_table: CSkillTableManClass.CSkillTable = null
var _skill_vfx_nodes: Array = [] # Active skill VFX sprites stepped at 30ms
var _skill_hud_root: Control = null
var _skill_hud_lbl: Label = null
var _skill_hud_bar: ColorRect = null
var _hard_blocked := {} # Vector2i -> bool (CA.exe sub_7295D8 / sub_729890: always-solid multi-tile footprints)
var _no_spring_cells := {} # Vector2i -> bool (CA.exe sub_735E5F -> sub_7298E9: per-cell no_spring over multi-tile footprints)
var _mon_missiles: Array = []
var _ai_grid: CGridManClass = CGridManClass.new()
var _ai_grid_sync_tick: int = -1
var _ai_grid_bomb_sig: int = -1
var _bot_ai_players: Dictionary = {} # player_id -> CAIPlayer
var _ai_ctx_buf: Dictionary = {}

func get_component(mode_id: int) -> CComponentClass:
	# From sub_70A304 (CGameStage::GetComponent)
	for comp in _mode_components:
		if comp != null and comp.get_type() == mode_id:
			return comp
	return null

func get_active_component() -> CComponentClass:
	var comp: CComponentClass = get_component(game_mode_id)
	if comp == null:
		comp = CComponentClass.create_for_mode(game_mode_id, self)
		_mode_components.append(comp)
	return comp

func _is_test_mode() -> bool:
	if not bot_ai_enabled:
		return true
	if _maps.size() > 0 and _cur < _maps.size():
		var mname: String = str(_maps[_cur])
		if mname.begins_with("DevTest") or mname.begins_with("Test"):
			return true
	return false

var _table := {}
var _item_sprites := {}
var _maps: PackedStringArray = []
var _cur := 0
var _label := Label.new()
var _tick_accum := 0.0
var _global_tick := 0
var _anim_nodes: Array[Dictionary] = []
var _cell_objects := {} # Vector2i(x, y) -> anim entry (Static / FixedBox / MoveAbleBox)
var _passable_objects := {} # Vector2i(x, y) -> anim entry (CGOTilePassable separate layer, sub_7293B4)
var _tiles := {} # Vector2i(x, y) -> CGOTile instance (Static / FixedBox / MoveAbleBox)
var _passable_tiles := {} # Vector2i(x, y) -> CGOTilePassable instance (sub_7293B4)
var _ground_tiles := {} # Vector2i(x, y) -> CTileInfo (conveyor/special ground)
var _ground_entries := {} # tile_name: String -> Array[Dictionary] (for <ground name="..." state="..."/>)
var _special_ground_tiles := {} # Vector2i(x, y) -> CGOTileGround (CGOTileLap / CGOTileGBB / CGOTileEntrance)
var _decorator_tiles: Array = [] # CGOTileDecorator instances (type == 4, sub_5BEF8F)
var _special_tile_addon: CGOTileSpecialClass.CComponentAddOnSpecialTile = CGOTileSpecialClass.CComponentAddOnSpecialTile.new()
var _tile33_static := {} # Vector2i(x, y) -> int (1..9: CPlayMap + 0xA15798, sub_723F4A)
var _tile33_box := {} # Vector2i(x, y) -> int (10..13: CPlayMap + 0xA335C4, TurnBox)
var _player_cell_buf: Array[Vector2i] = []
var _reactive_tick_counter: int = 0
var _game_item_man: CGameItemManClass = CGameItemManClass.new() # CGameItemMan (0xe47fec)
var _rail_ground_cells := {} # Vector2i(x, y) -> true (Rail ground for RailCar speed_alt, sub_597EC6)
var _player_last_passable_cell := {} # player_id -> Vector2i
var _player_last_lap_cell := {} # player_id -> Vector2i (edge-trigger CGOTileLap pass) (triggers shake on every passable cell entry, ca.exe.c:343302)
var _flame_blocked := {} # Vector2i(x, y) -> bool (CPlayMap::loc_96C1F4, sub_72991D/sub_729970)
var _box_push_hold := {} # player_id -> {cell: Vector2i, dir: Vector2i, elapsed: float}
var _floating_items: Array[Dictionary] = []
var _pending_cell_items := {} # Vector2i(x, y) -> Dictionary (hidden item inside destructible block)
var _sensor_sprites: Dictionary = {} # Vector2i -> Sprite2D (Game/Sensor blast-zone preview, 0x734345)
var _cur_origin := Vector2.ZERO
var _cols := 15
var _rows := 13
var _next_id := 1

const CMapActionBombClass = preload("res://scripts/objects/c_map_action_bomb.gd")
const CTileInfoClass = preload("res://scripts/objects/ctile_info.gd")
const CGOTileClass = preload("res://scripts/objects/cgo_tile.gd")
const CGOTileGroundClass = preload("res://scripts/objects/cgo_tile_ground.gd")
const CGOTileStaticClass = preload("res://scripts/objects/cgo_tile_static.gd")
const CGOTileSpecialClass = preload("res://scripts/objects/cgo_tile_special.gd")
const CGOTileFixedBoxClass = preload("res://scripts/objects/cgo_tile_fixed_box.gd")
const CGOTileMoveAbleBoxClass = preload("res://scripts/objects/cgo_tile_movable_box.gd")
const CGOTilePassableClass = preload("res://scripts/objects/cgo_tile_passable.gd")
const CGONpcBasicMonClass = preload("res://scripts/objects/cgo_npc_basic_mon.gd")
const CGONpcAttackMonClass = preload("res://scripts/objects/cgo_npc_attack_mon.gd")
const CGONpcMonEggClass = preload("res://scripts/objects/cgo_npc_mon_egg.gd")
const CGODartClass = preload("res://scripts/objects/cgo_dart.gd")
const CItemAttrClass = preload("res://scripts/objects/citem_attr.gd")
const CGameItemManClass = preload("res://scripts/objects/c_game_item_man.gd")
const CGOGlyphClass = preload("res://scripts/objects/cgo_glyph.gd")
const CGOExplosionClass = preload("res://scripts/objects/cgo_explosion.gd")

# Gameplay state (when embedded in GameStage)
var _map_action_bomb: Node2D = null
var _players: Array[CGOBomber] = []
var _bombs: Array[Dictionary] = []
var _flames: Array[Dictionary] = []
var _tank_projectiles: Array[Dictionary] = []
var _monsters: Array[Node2D] = []
var _darts: Array[Node2D] = []
var _traps: Array[Node2D] = []
var _match_seconds_left := 180.0
var _match_over := false
var _match_over_timer := 0.0
var _pending_next_stage: String = ""
var _stage_change_timer := 0.0
# shortcut: server-driven kCCmdtNoticeStageChanged delay is UNKNOWN, upgrade when LAN server sends stage-change packet
const STAGE_CHANGE_DELAY_SEC := 2.5
# shortcut: server-driven post-kill loot window duration (Boss/StageClear & Stalker/Santa) is UNKNOWN in ca_unpacked.exe.i64; offline uses 5.0s
const POST_KILL_LOOT_WINDOW_SEC := 5.0
var _loot_window_timer: float = 0.0
var _loot_window_action: String = "" # "" | "win" | "next_stage"
var _loot_window_next_stage: String = ""
var _dyn_map_man: CDynamicMapManClass = null
var _ai_mid_match_event: Dictionary = {}
var _ai_event_banner: Sprite2D = null
var _ai_result_tip: Node2D = null
var _ai_event_cfg_cache: Dictionary = {}
var _start_banner: Node2D = null
var _result_banner: Node2D = null
var _item_hud_slots: Array[Dictionary] = [] # 1P/2P Ctrl item icons inside Game/ItemBox01 (647, 466)
var _personal_hud_slots: Array[Dictionary] = [] # 6 slots (keys 1..6) inside Game/GameStageItem (152, 564)

static func get_map_origin(cols: int, rows: int) -> Vector2:
	var ox := 20.0 if cols > 15 else (CELL * (15 - cols) / 2.0 + 20.0)
	var oy := 41.0 if rows > 13 else (CELL * (13 - rows) / 2.0 + 41.0)
	return Vector2(ox, oy)

var _camera_scroll: Vector2 = Vector2.ZERO
var _base_offset: Vector2 = Vector2.ZERO

static func compute_camera_focus(p1_pos: Vector2, p1_alive: bool, p2_pos: Vector2, p2_alive: bool, is_2p: bool) -> Vector2:
	if is_2p:
		if p1_alive and p2_alive:
			return (p1_pos + p2_pos) * 0.5
		if p2_alive and not p1_alive:
			return p2_pos
	return p1_pos

static func compute_camera_scroll(target_px: Vector2, cols: int, rows: int, origin: Vector2) -> Vector2:
	var max_x := maxf(0.0, float(cols * CELL) - 600.0)
	var max_y := maxf(0.0, float(rows * CELL) - 520.0)
	var sx := clampf(target_px.x - origin.x - 300.0, 0.0, max_x) if max_x > 0.0 else 0.0
	var sy := clampf(target_px.y - origin.y - 260.0, 0.0, max_y) if max_y > 0.0 else 0.0
	return Vector2(sx, sy)

func _update_scrolling_camera(delta: float, snap: bool = false) -> void:
	if _cols <= 15 and _rows <= 13:
		_camera_scroll = Vector2.ZERO
		position = _base_offset
		return
	var focus_px := _cur_origin
	if not _players.is_empty() and is_instance_valid(_players[0]):
		var p1: CGOBomber = _players[0]
		var p2: CGOBomber = _players[1] if _players.size() > 1 and is_instance_valid(_players[1]) else null
		focus_px = compute_camera_focus(
			p1.position, p1.alive,
			p2.position if p2 != null else p1.position,
			p2.alive if p2 != null else false,
			Session.is_2p
		)
	var desired := compute_camera_scroll(focus_px, _cols, _rows, _cur_origin)
	_camera_scroll = desired if snap else _camera_scroll.lerp(desired, clampf(delta * 8.0, 0.0, 1.0))
	position = _base_offset - _camera_scroll
	if not embedded and _label != null:
		_label.position = _camera_scroll + Vector2(8, 4)

const CGameObjectTemplateLibClass = preload("res://scripts/object_table.gd")

func _ready() -> void:
	if has_node("/root/CursorManager"):
		get_node("/root/CursorManager").call("set_auto_hide", true)
	_table = CGameObjectTemplateLibClass.get_all_by_id()
	CTileInfo.load_data()
	CItemAttrClass.load_data()
	for it: Dictionary in CItemAttrClass.get_all_items():
		_item_sprites[str(it.get("code", it.get("name", "")))] = str(it.get("name2", it.get("sprite", "")))

	_maps = DirAccess.get_directories_at(SpriteDB.root.path_join("Map"))
	if embedded and not initial_map.begins_with("Test") and not initial_map.begins_with("DevTest"):
		if Session.selected_map != "":
			initial_map = Session.selected_map
		game_mode_id = Session.selected_component_id
	_cur = maxi(_maps.find(initial_map), 0)
	if not embedded:
		_label.position = Vector2(10, 5)
		_label.z_index = CGameObject.Z_HUD_BASE + 150
		add_child(_label)
	_map_action_bomb = CMapActionBombClass.new()
	_map_action_bomb.map_origin = get_map_origin(_cols, _rows)
	_map_action_bomb.tile_check_callback = func(c: Vector2i) -> int:
		return get_tile_kind(c.x, c.y)
	_map_action_bomb.box_destroy_callback = func(c: Vector2i) -> void:
		break_box(c)
	_map_action_bomb.bomb_passable_callback = func(from_c: Vector2i, to_c: Vector2i, dir_idx: int) -> bool:
		return CGOTilePassableClass.can_traverse_step(_passable_tiles.get(from_c, null), _passable_tiles.get(to_c, null), dir_idx, 1)
	_map_action_bomb.bomb_can_rest_callback = func(c: Vector2i, dir_idx: int) -> bool:
		var p_obj: Variant = _passable_tiles.get(c, null)
		if p_obj is CGOTilePassableClass:
			var opp: int = (dir_idx + 2) % 4 if dir_idx >= 0 and dir_idx <= 3 else 0
			return (p_obj as CGOTilePassableClass).is_player_passable_from_dir(opp) and (p_obj as CGOTilePassableClass).is_bomb_passable_from_dir(opp)
		var g_info: Variant = _ground_tiles.get(c, null)
		if g_info is CTileInfoClass and g_info.is_special_ground:
			return false
		return true
	_map_action_bomb.flame_passable_callback = func(from_c: Vector2i, to_c: Vector2i, dir_idx: int) -> bool:
		return CGOTilePassableClass.can_traverse_step(_passable_tiles.get(from_c, null), _passable_tiles.get(to_c, null), dir_idx, 2)
	_map_action_bomb.pin_tile_callback = func(c: Vector2i) -> bool:
		if has_spike_for_dir(c, -1):
			return true
		if _game_item_man != null and _game_item_man.ground_traps.has(c):
			var g_tile: Variant = _game_item_man.ground_traps[c].get("tile", null)
			return g_tile != null and int(g_tile.trap_type) == CGOTileGroundClass.TRAP_PUSHPIN
		return false
	_map_action_bomb.chain_ground_cells_callback = func(center: Vector2i) -> Array[Vector2i]:
		var out: Array[Vector2i] = []
		var g_c: Variant = _ground_tiles.get(center, null)
		if not (g_c is CTileInfoClass) or not (g_c as CTileInfoClass).is_chain_explode_ground:
			return out
		for gp: Vector2i in _ground_tiles.keys():
			if gp == center:
				continue
			var gi: Variant = _ground_tiles[gp]
			if gi is CTileInfoClass and (gi as CTileInfoClass).is_chain_explode_ground:
				out.append(gp)
		return out
	_map_action_bomb.bomb_placed.connect(_on_map_action_bomb_placed)
	_map_action_bomb.bomb_exploded.connect(_on_map_action_bomb_exploded)
	add_child(_map_action_bomb)

	_show()

func tile_type(obj_id: int) -> int:
	if not _table.has(obj_id):
		return -1
	var info: CTileInfo = CTileInfo.get_info(str(_table[obj_id].name))
	return info.tile_type if info != null else -1

func get_tile_kind(gx: int, gy: int) -> int:
	if gx < 0 or gx >= _cols or gy < 0 or gy >= _rows:
		return 1 # treat outside map as solid wall
	var gp := Vector2i(gx, gy)
	if _hard_blocked.has(gp):
		return 1 # multi-tile static footprint (CA.exe sub_729890 / sub_72C345)
	if _cell_objects.has(gp):
		var obj_id := int(_cell_objects[gp].id)
		return tile_type(obj_id)
	if _passable_objects.has(gp):
		return 3
	return 0 # ground

func _create_tile_object(obj_id: int, gp: Vector2i) -> CGOTileClass:
	var t_name: String = str(_table[obj_id].name) if _table.has(obj_id) else ""
	var info: CTileInfoClass = CTileInfoClass.get_info(t_name)
	var tile: CGOTileClass
	if info == null:
		tile = CGOTileClass.new()
	else:
		match info.tile_type:
			1:
				tile = CGOTileStaticClass.create_for_info(info, t_name)
			2:
				tile = CGOTileMoveAbleBoxClass.new() if info.is_movable else CGOTileFixedBoxClass.new()
			3:
				tile = CGOTilePassableClass.new()
			_:
				tile = CGOTileSpecialClass.create_ground_tile(info, t_name)
	tile.map_origin = _cur_origin
	tile.init_tile(info, obj_id, gp.x, gp.y)
	if tile is CGOTileFixedBoxClass or tile is CGOTileMoveAbleBoxClass:
		tile.explode_requested.connect(_on_tile_explode_requested)
	return tile

func _on_tile_explode_requested(col: int, row: int) -> void:
	# From sub_5BF5BD -> sub_7322B5 (ExplodeBlock01 / JellyBombBlock00 chain explosion)
	if _map_action_bomb == null:
		return
	var b: Node2D = _map_action_bomb.place_bomb(col, row, 1, -1)
	if b != null and b.has_method("explode"):
		b.call("explode")

func _exit_tree() -> void:
	if has_node("/root/CursorManager"):
		get_node("/root/CursorManager").call("set_auto_hide", false)
	for t_obj in _tiles.values():
		if is_instance_valid(t_obj):
			t_obj.free()
	for sg_obj in _special_ground_tiles.values():
		if is_instance_valid(sg_obj):
			sg_obj.free()
	_special_ground_tiles.clear()
	_ground_entries.clear()
	for d_obj in _decorator_tiles:
		if is_instance_valid(d_obj):
			d_obj.free()
	_decorator_tiles.clear()
	_tile33_static.clear()
	_tile33_box.clear()
	_tiles.clear()
	for p_obj in _passable_tiles.values():
		if is_instance_valid(p_obj):
			p_obj.free()
	_passable_tiles.clear()
	_game_item_man.clear()

func set_flame_blocked(gx: int, gy: int, blocked: bool) -> void:
	# From sub_72991D (CPlayMap::SetFlameBlocked)
	var gp := Vector2i(gx, gy)
	if blocked:
		_flame_blocked[gp] = true
	else:
		_flame_blocked.erase(gp)

func is_flame_blocked(gx: int, gy: int) -> bool:
	# From sub_729970 (CPlayMap::IsFlameBlocked)
	if gx < 0 or gx >= _cols or gy < 0 or gy >= _rows:
		return true
	return _flame_blocked.get(Vector2i(gx, gy), false)

func _sync_box_concealment(gp: Vector2i) -> void:
	# Syncs visibility of MoveAbleBox (sub_5C0C2E), floating items (b[16]), and bombs (b[17]) inside active CGOTilePassable
	var p_tile: Variant = _passable_tiles.get(gp, null)
	var p_active: bool = (p_tile is CGOTilePassableClass) and (p_tile as CGOTilePassableClass).tile_active
	if _cell_objects.has(gp):
		var entry: Dictionary = _cell_objects[gp]
		var sp: Sprite2D = entry.get("sprite", null)
		var tile: Variant = _tiles.get(gp, null)
		if is_instance_valid(sp) and tile is CGOTileMoveAbleBoxClass:
			var t_name: String = tile.tile_info.tile_name if tile.tile_info != null else ""
			var is_turn_box: bool = t_name.find("TurnBox") != -1
			var conceals_box: bool = p_active and (p_tile as CGOTilePassableClass).is_concealing()
			sp.visible = not ((not is_turn_box) and conceals_box)
	var item_vis: bool = (not p_active) or (p_tile.tile_info != null and p_tile.tile_info.item_visible_inside)
	for it: Dictionary in _floating_items:
		if it.grid_pos == gp:
			if is_instance_valid(it.sprite):
				(it.sprite as Sprite2D).visible = item_vis
			if is_instance_valid(it.shadow):
				(it.shadow as Sprite2D).visible = item_vis
	if _map_action_bomb != null and _map_action_bomb.has_bomb_at(gp.x, gp.y):
		var b: Node2D = _map_action_bomb.get_bomb_at(gp.x, gp.y)
		if is_instance_valid(b):
			b.visible = (not p_active) or (p_tile.tile_info != null and p_tile.tile_info.bomb_visible_inside)

func set_tile33(gp: Vector2i, t_name: String) -> void:
	# From sub_723F4A (CPlayMap::SetTile33): splits TurnBox (10..13) vs static/passable (1..9)
	var code: int = CTileInfo.get_tile33_code(t_name)
	if code == CTileInfo.TILE33_NONE:
		return
	if CTileInfo.is_tile33_turn_box(code):
		_tile33_box[gp] = code
	else:
		_tile33_static[gp] = code

func has_tile33(gp: Vector2i) -> bool:
	# From sub_726F76 (CPlayMap::HasTile33)
	return _tile33_box.has(gp) or _tile33_static.has(gp)

func get_tile33_type(gp: Vector2i) -> int:
	# From sub_726FE4 (CPlayMap::GetTile33Type): TurnBox layer has priority over static/passable
	if _tile33_box.has(gp):
		return int(_tile33_box[gp])
	return int(_tile33_static.get(gp, CTileInfo.TILE33_NONE))

func move_tile33_box(from_cell: Vector2i, to_cell: Vector2i) -> void:
	# From sub_7241AF (CPlayMap::MoveTile33TurnBox, called in sub_730EF4 @ 0x730fbf)
	if _tile33_box.has(from_cell):
		var code: int = int(_tile33_box[from_cell])
		_tile33_box.erase(from_cell)
		_tile33_box[to_cell] = code

func clear_tile33_box(gp: Vector2i) -> void:
	# From sub_729573 @ 0x7295cc
	_tile33_box.erase(gp)

func push_movable_box(from_cell: Vector2i, to_cell: Vector2i) -> bool:
	# From sub_730EF4 (CPlayMap::PushMoveAbleBox): may enter CGOTilePassable layer (unless player-blocked)
	if to_cell.x < 0 or to_cell.x >= _cols or to_cell.y < 0 or to_cell.y >= _rows:
		return false
	if not _tiles.has(from_cell) or _cell_objects.has(to_cell):
		return false
	var dest_pass: Variant = _passable_tiles.get(to_cell, null)
	if dest_pass is CGOTilePassableClass and (dest_pass as CGOTilePassableClass).blocks_movement():
		return false
	var tile: Variant = _tiles[from_cell]
	if not (tile is CGOTileMoveAbleBoxClass) or not tile.can_push():
		return false
	if _map_action_bomb != null and _map_action_bomb.has_bomb_at(to_cell.x, to_cell.y):
		return false
	for pl: CGOBomber in _players:
		if is_instance_valid(pl) and pl.alive and pl.cell == to_cell:
			return false
	_tiles.erase(from_cell)
	move_tile33_box(from_cell, to_cell)
	set_flame_blocked(from_cell.x, from_cell.y, false)
	tile.push_to(to_cell.x, to_cell.y)
	_tiles[to_cell] = tile
	set_flame_blocked(to_cell.x, to_cell.y, true)
	if _cell_objects.has(from_cell):
		var entry: Dictionary = _cell_objects[from_cell]
		_cell_objects.erase(from_cell)
		var sp: Sprite2D = entry.sprite
		var old_pos: Vector2 = sp.position
		entry.grid_pos = to_cell
		entry.px = _cur_origin.x + to_cell.x * CELL
		entry.py = _cur_origin.y + to_cell.y * CELL
		sp.z_index = CGameObject.calc_row_z(to_cell.y, CGameObject.Z_SUB_TILE)
		_apply_anim_frame(entry)
		var target_pos: Vector2 = sp.position
		if is_inside_tree() and DisplayServer.get_name() != "headless":
			sp.position = old_pos
			var tw := create_tween()
			tw.tween_property(sp, "position", target_pos, 0.30) # Exact CA.exe CGOTileMoveAbleBox::Update: 4 px / 30ms tick (40px = 10 ticks = 0.30s)
		_cell_objects[to_cell] = entry
		_sync_box_concealment(to_cell)
	# Carry hidden pre-allocated item with MoveAbleBox (sub_5C0682 -> sub_89B56A)
	if _pending_cell_items.has(from_cell):
		var moved_item: Dictionary = _pending_cell_items[from_cell]
		_pending_cell_items.erase(from_cell)
		_pending_cell_items[to_cell] = moved_item
		var moved_uid: int = int(moved_item.get("uid", -1))
		if moved_uid >= 0:
			_game_item_man.move_slot_pos(moved_uid, to_cell.x, to_cell.y)
		var scan_sp: Variant = moved_item.get("scanner_sprite", null)
		if is_instance_valid(scan_sp):
			var sp_s := scan_sp as Sprite2D
			var f_s: Dictionary = SpriteDB.get_frame(_item_sprites.get(str(moved_item.get("name", "")), ""), 0)
			var off_s: Vector2 = f_s.offset if not f_s.is_empty() else Vector2.ZERO
			sp_s.position = _cur_origin + Vector2(to_cell.x * CELL - off_s.x, to_cell.y * CELL + 39 - off_s.y)
			sp_s.z_index = CGameObject.Z_HUD_BASE + to_cell.y
	if dest_pass is CGOTilePassableClass:
		shake_passable(to_cell, to_cell.x != from_cell.x)
	# Crush any floating ground item at destination (sub_730EF4 @ 0x731035..0x731071)
	_destroy_floating_item_at(to_cell)
	return true

func is_tile_concealing(gx: int, gy: int) -> bool:
	if gx < 0 or gx >= _cols or gy < 0 or gy >= _rows:
		return false
	var gp := Vector2i(gx, gy)
	if _passable_tiles.has(gp):
		return (_passable_tiles[gp] as CGOTilePassableClass).is_concealing()
	return false

func _get_player_by_id(who_id: int) -> CGOBomber:
	for p: CGOBomber in _players:
		if p.player_id == who_id:
			return p
	return null

func is_tile_walkable(gx: int, gy: int, who_id := -1) -> bool:
	if gx < 0 or gx >= _cols or gy < 0 or gy >= _rows:
		return false
	if _hard_blocked.has(Vector2i(gx, gy)):
		return false # CA.exe sub_729890: always-solid multi-tile footprint
	var k := get_tile_kind(gx, gy)
	if k == 1: # 1: wall
		return false
	if k == 2: # 2: box
		var p := _get_player_by_id(who_id)
		if p == null or not p.can_pass_box():
			return false
	var gp := Vector2i(gx, gy)
	if k == 3 and _passable_tiles.has(gp) and (_passable_tiles[gp] as CGOTilePassableClass).blocks_movement():
		return false # Passable tile with b[4..7] == 0 (Icewater00, TransparentBlock, Line01..04)
	if _map_action_bomb != null and _map_action_bomb.has_bomb_at(gx, gy):
		var p := _get_player_by_id(who_id)
		if p != null:
			# CA.exe CPlayMap::IsCellBlocked (0x72C18E): flying mounts pass over bombs
			if p.can_pass_box():
				return true
			# Only allow stepping OFF a bomb while the player's current hitbox still overlaps (gx, gy)
			if _is_hitbox_overlapping_cell(p.position, gx, gy):
				return true
		return false
	return true

func _is_tile_solid_for_bomber(gx: int, gy: int, who_id: int, dir_ca: int = -1, from_gx: int = -1, from_gy: int = -1) -> bool:
	# CA.exe CGOBomber::IsMovableGrid (0x598646) -> CPlayMap::IsCellBlocked (0x72C18E) without bomb check (bombs are Phase 2 @ 0x59dfa2)
	if gx < 0 or gx >= _cols or gy < 0 or gy >= _rows:
		return true
	if _hard_blocked.has(Vector2i(gx, gy)):
		return true
	var p := _get_player_by_id(who_id)
	var allow_pass_box: bool = p != null and p.can_pass_box()
	var k := get_tile_kind(gx, gy)
	if k == 1:
		return true
	if k == 2 and not allow_pass_box:
		return true
	var gp := Vector2i(gx, gy)
	if k == 3 and _passable_tiles.has(gp) and (_passable_tiles[gp] as CGOTilePassableClass).blocks_movement():
		return true
	if not allow_pass_box and dir_ca >= 0 and from_gx >= 0 and from_gy >= 0:
		var from_c := Vector2i(from_gx, from_gy)
		if from_c != gp and (_passable_tiles.has(from_c) or _passable_tiles.has(gp)):
			if not CGOTilePassableClass.can_traverse_step(_passable_tiles.get(from_c, null), _passable_tiles.get(gp, null), dir_ca, 0):
				return true
	return false

func _move_bomber_step(world_pos: Vector2, dir_ca: int, step: float, who_id: int) -> Vector2:
	# Exact CA.exe CGOBomber::MoveSimple (0x59DA6F) + CornerAssist (0x5931E3 / 0x5933A6)
	var p := _get_player_by_id(who_id)
	var allow_pass_box: bool = p != null and p.can_pass_box()
	var local_pos: Vector2 = world_pos - _cur_origin
	var tile_cb := func(gx: int, gy: int, d: int, fx: int, fy: int) -> bool:
		return _is_tile_solid_for_bomber(gx, gy, who_id, d, fx, fy)
	var bomb_cb := func(gx: int, gy: int) -> bool:
		return _map_action_bomb != null and _map_action_bomb.has_bomb_at(gx, gy)
	var next_local: Vector2 = CGOBomber.compute_move_simple(local_pos, dir_ca, step, _cols, _rows, tile_cb, bomb_cb, allow_pass_box)
	if next_local.is_equal_approx(local_pos):
		next_local = CGOBomber.compute_corner_assist(local_pos, dir_ca, step, _cols, _rows, tile_cb, bomb_cb, allow_pass_box)
	return _cur_origin + next_local

func _is_hitbox_overlapping_cell(anchor_pos: Vector2, gx: int, gy: int) -> bool:
	# CA.exe CGOBomber::MoveSimple Phase 2 (0x59dfa2): +15px inset rect [x+15, x+24] x [y-24, y-15]
	var lx: float = anchor_pos.x - _cur_origin.x
	var ly: float = anchor_pos.y - _cur_origin.y
	var c0: int = int(floor((lx + 15.0) / float(CELL)))
	var c1: int = int(floor((lx + 24.0) / float(CELL)))
	var r0: int = int(floor((ly - 24.0) / float(CELL)))
	var r1: int = int(floor((ly - 15.0) / float(CELL)))
	return gx >= c0 and gx <= c1 and gy >= r0 and gy <= r1

func _can_player_fit(anchor_pos: Vector2, who_id: int) -> bool:
	# Exact CA.exe 40x40 rectFeet [x, x+39] x [y-39, y] for solid tiles + +15px inset for bombs
	var p := _get_player_by_id(who_id)
	var allow_pass_box: bool = p != null and p.can_pass_box()
	var lx: float = anchor_pos.x - _cur_origin.x
	var ly: float = anchor_pos.y - _cur_origin.y
	if lx < 0.0 or ly - 39.0 < 0.0 or lx + 39.0 >= float(_cols * CELL) or ly >= float(_rows * CELL):
		return false
	var c0: int = int(floor(lx / float(CELL)))
	var c1: int = int(floor((lx + 39.0) / float(CELL)))
	var r0: int = int(floor((ly - 39.0) / float(CELL)))
	var r1: int = int(floor(ly / float(CELL)))
	for gx in range(c0, c1 + 1):
		for gy in range(r0, r1 + 1):
			var d_idx: int = _vec_to_dir_idx(Vector2i(gx, gy) - p.cell) if p != null else -1
			if _is_tile_solid_for_bomber(gx, gy, who_id, d_idx, p.cell.x if p != null else -1, p.cell.y if p != null else -1):
				return false
	if not allow_pass_box and _map_action_bomb != null:
		var bc0: int = int(floor((lx + 15.0) / float(CELL)))
		var bc1: int = int(floor((lx + 24.0) / float(CELL)))
		var br0: int = int(floor((ly - 24.0) / float(CELL)))
		var br1: int = int(floor((ly - 15.0) / float(CELL)))
		for gx in range(bc0, bc1 + 1):
			for gy in range(br0, br1 + 1):
				if _map_action_bomb.has_bomb_at(gx, gy):
					if p == null or not _is_hitbox_overlapping_cell(p.position, gx, gy):
						return false
	return true

func _update_bgm(map_name: String) -> void:
	var regex := RegEx.create_from_string("^([A-Za-z_-]+)")
	var match_result := regex.search(map_name)
	var theme := match_result.get_string(1) if match_result else map_name
	var file_path := SpriteDB.root.path_join("MP3").path_join(theme).path_join("sound.ogg")
	if FileAccess.file_exists(file_path):
		AudioManager.play_bgm(theme)
	else:
		AudioManager.stop_bgm()

func _find_state(id: int, state_name: String) -> Dictionary:
	if id < 0 or not _table.has(id) or _table[id].states == null:
		return {}
	var states: Array = _table[id].states
	for s: Dictionary in states:
		if str(s.state).nocasecmp_to(state_name) == 0:
			return s
	return states[0] if not states.is_empty() else {}

func _has_state(id: int, state_name: String) -> bool:
	if id < 0 or not _table.has(id) or _table[id].states == null:
		return false
	for s: Dictionary in _table[id].states:
		if str(s.state).nocasecmp_to(state_name) == 0:
			return true
	return false

func _apply_anim_frame(entry: Dictionary) -> void:
	var st: Dictionary = entry.state_data
	if st.is_empty() or (st.frames as Array).is_empty():
		return
	var pair: Array = st.frames[entry.frame_idx]
	var f := SpriteDB.get_frame(str(st.sprite), int(pair[0]))
	if f.is_empty():
		return
	var s: Sprite2D = entry.sprite
	s.texture = f.texture
	s.position = Vector2(entry.px - f.offset.x, entry.py + 39 - f.offset.y)

func _set_entry_state(entry: Dictionary, state_name: String, loop_override := true, next_state := "Default") -> void:
	var st := _find_state(int(entry.id), state_name)
	if st.is_empty() or (st.frames as Array).is_empty():
		return
	entry.state_name = state_name
	entry.state_data = st
	entry.frame_idx = 0
	entry.tick_in_frame = 0
	entry.loop = loop_override
	entry.next_state = next_state
	_apply_anim_frame(entry)
	if not _anim_nodes.has(entry):
		_anim_nodes.append(entry)

func set_cell_state(grid_pos: Vector2i, state_name: String, loop_override := true, next_state := "Default") -> void:
	if _cell_objects.has(grid_pos):
		_set_entry_state(_cell_objects[grid_pos], state_name, loop_override, next_state)
	elif _passable_objects.has(grid_pos):
		_set_entry_state(_passable_objects[grid_pos], state_name, loop_override, next_state)

func shake_passable(grid_pos: Vector2i, horizontal := true, play_sfx := true) -> void:
	# From sub_5C1175 (CGOTilePassable::SetShakeState): ShakenVert(1) / ShakenHorz(2) + SFX 158 (Tent) / 63 (Herb)
	if not _passable_objects.has(grid_pos):
		return
	var entry: Dictionary = _passable_objects[grid_pos]
	var target := "ShakenHorz" if horizontal else "ShakenVert"
	if not _has_state(int(entry.id), target) or (_find_state(int(entry.id), target).get("frames", []) as Array).size() <= 1:
		target = "ShakenHorz" if _has_state(int(entry.id), "ShakenHorz") else ""
	if target != "":
		_set_entry_state(entry, target, false, "Default")
	if play_sfx and _table.has(int(entry.id)):
		var t_name: String = str(_table[int(entry.id)].name)
		if t_name.find("Tent") != -1:
			AudioManager.play_sfx("Obj_Tent")
		elif t_name.find("Herb") != -1 or t_name.find("BasicBlock_Pass") != -1 or t_name.find("Plant") != -1 or t_name.find("Z_Passa") != -1 or t_name.find("Mons2_Pass") != -1:
			AudioManager.play_sfx("Obj_Herb")

func capture_static_tile(gp: Vector2i) -> bool:
	# From sub_7453F6 (10101..10199 -> swap CGOTileStatic sprite to "Tile15_Static/Aft%02d")
	var tile: Variant = _tiles.get(gp, null)
	if not (tile is CGOTileStaticClass) or not (tile as CGOTileStaticClass).is_capturable_static():
		return false
	var aft_name: String = (tile as CGOTileStaticClass).get_captured_sprite_name()
	if aft_name != "" and _cell_objects.has(gp):
		var entry: Dictionary = _cell_objects[gp]
		var sp: Sprite2D = entry.get("sprite", null)
		var f: Dictionary = SpriteDB.get_frame(aft_name, 0)
		if is_instance_valid(sp) and not f.is_empty():
			sp.texture = f.texture
			sp.position = Vector2(entry.px - f.offset.x, entry.py + 39 - f.offset.y)
	return true

func apply_tile_control(action: CGOTileSpecialClass.CMapActionTileControl) -> bool:
	# Offline dispatch for StageClearScript CMapActionTileControl (0x776E2D -> 0x7BFD01 @ 0x7c06dd)
	if action == null or action.tile_type != CGOTileSpecialClass.CMapActionTileControl.TILE_TYPE_STATIC:
		return false
	var gp := Vector2i(action.col, action.row)
	var tile: Variant = _tiles.get(gp, null)
	if not (tile is CGOTileStaticClass):
		return false
	var ok: bool = action.apply_to_static_tile(tile as CGOTileStaticClass)
	if ok and _cell_objects.has(gp):
		var entry: Dictionary = _cell_objects[gp]
		var obj_id: int = int(entry.get("id", -1))
		if _table.has(obj_id):
			var states: Array = _table[obj_id].get("states", [])
			if action.state >= 0 and action.state < states.size():
				_set_entry_state(entry, str(states[action.state].state), action.repeat != 0, "Default")
	return ok

func get_special_ground_tile(gp: Vector2i) -> CGOTileGroundClass:
	return _special_ground_tiles.get(gp, null) as CGOTileGroundClass

func attach_special_tiles(attr_list: CGOTileSpecialClass.CSpecialTileAttrList) -> void:
	# Attaches CSpecialTileAttrList to CComponentAddOnSpecialTile (AddOnID = 5, sub_485319)
	_special_tile_addon.init_addon(attr_list)

func step_special_tile_addon(elapsed_ms: int) -> Array[Dictionary]:
	# Runs CComponentAddOnSpecialTile::Update (sub_4858DA -> sub_48552E + sub_485759)
	if _special_tile_addon.attr_list == null:
		return []
	var p_list: Array = []
	for idx in range(mini(_players.size(), 2)):
		var p: CGOBomber = _players[idx]
		if is_instance_valid(p) and p.alive:
			p_list.append({"local_idx": idx, "slot": p.player_id, "player_id": p.player_id, "cell": p.cell})
	return _special_tile_addon.update_players(p_list, elapsed_ms)

func broadcast_lap_pass(lap_index: int, team: int) -> int:
	# From CPlayMap::BroadcastLapPass (0x72AE55 -> CGOTileLap::OnTeamPass 0x5C04D9)
	var count := 0
	for sg_obj in _special_ground_tiles.values():
		if sg_obj is CGOTileSpecialClass.CGOTileLap:
			var lap := sg_obj as CGOTileSpecialClass.CGOTileLap
			if lap.lap_index == lap_index:
				lap.on_team_pass(team)
				count += 1
	return count

func broadcast_lap_other_clear(lap_index: int, team: int) -> int:
	# From CPlayMap::BroadcastLapOtherClear (0x72AED6 -> CGOTileLap::OnOtherTileClear 0x5C0525)
	var count := 0
	for sg_obj in _special_ground_tiles.values():
		if sg_obj is CGOTileSpecialClass.CGOTileLap:
			var lap := sg_obj as CGOTileSpecialClass.CGOTileLap
			if lap.lap_index == lap_index:
				lap.on_other_tile_clear(team)
				count += 1
	return count

func broadcast_lap_finish(lap_index: int, team: int) -> int:
	# From CPlayMap::BroadcastLapFinish (0x72AF4E -> CGOTileLap::OnTeamFinish 0x5C056E + SFX 125)
	var count := 0
	var played_sfx := false
	for sg_obj in _special_ground_tiles.values():
		if sg_obj is CGOTileSpecialClass.CGOTileLap:
			var lap := sg_obj as CGOTileSpecialClass.CGOTileLap
			if lap.lap_index == lap_index:
				var res: Dictionary = lap.on_team_finish(team)
				if not played_sfx and int(res.get("sfx_id", -1)) >= 0:
					AudioManager.play_sfx_id(int(res["sfx_id"]))
					played_sfx = true
				count += 1
	return count

func open_rpg_entrances() -> int:
	# From RPG stage exit wiring (0x7B37E7 -> CGOTileEntrance::Open 0x5BF0C6)
	var opened := 0
	for sg_obj in _special_ground_tiles.values():
		if sg_obj is CGOTileSpecialClass.CGOTileEntrance:
			var ent := sg_obj as CGOTileSpecialClass.CGOTileEntrance
			if ent.state_id == 0:
				ent.open()
				opened += 1
	return opened

func get_gbb_tiles_by_choice(choice: int) -> Array:
	# From CPlayMap GBB zone table (0x878A05): choice 0/1/2 = Rock/Paper/Scissors
	var out: Array = []
	for sg_obj in _special_ground_tiles.values():
		if sg_obj is CGOTileSpecialClass.CGOTileGBB and (sg_obj as CGOTileSpecialClass.CGOTileGBB).choice == choice:
			out.append(sg_obj)
	return out

func set_gbb_zone_state(choice: int, new_state: int) -> int:
	var updated := 0
	for gbb in get_gbb_tiles_by_choice(choice):
		(gbb as CGOTileSpecialClass.CGOTileGBB).set_tile_state(new_state)
		updated += 1
	return updated

func break_box(grid_pos: Vector2i) -> void:
	# Burn passable bush/tile on separate passable layer if present (sub_70F346)
	if _passable_objects.has(grid_pos) and _passable_tiles.has(grid_pos):
		var p_tile: CGOTilePassableClass = _passable_tiles[grid_pos]
		if p_tile.on_flame_hit():
			var p_entry: Dictionary = _passable_objects[grid_pos]
			if _has_state(int(p_entry.id), "Broken"):
				_set_entry_state(p_entry, "Broken", false, "__remove__")
			else:
				if is_instance_valid(p_entry.sprite):
					(p_entry.sprite as Sprite2D).queue_free()
				_passable_objects.erase(grid_pos)
				_passable_tiles.erase(grid_pos)
				_sync_box_concealment(grid_pos)
	if not _cell_objects.has(grid_pos):
		return
	var entry: Dictionary = _cell_objects[grid_pos]
	var tile: Variant = _tiles.get(grid_pos, null)
	if tile is CGOTileFixedBoxClass or tile is CGOTileMoveAbleBoxClass:
		if not tile.on_hit():
			# Multi-hit box survived: play Shaken state then transition to damaged crack state (sub_5BF1B3 / sub_5BF5BD)
			if not tile.is_indestructible() and _table.has(int(entry.id)):
				var states: Array = _table[int(entry.id)].states
				if states.size() > 2:
					var cur_idx: int = 1
					for si in range(states.size()):
						if str(states[si].state).nocasecmp_to(str(entry.state_name)) == 0:
							cur_idx = si
							break
					var shaken_idx: int = CGOTileFixedBoxClass.calc_shaken_state_index(cur_idx)
					var next_idx: int = CGOTileFixedBoxClass.calc_damaged_state_index(int(tile.hp), states.size())
					if shaken_idx < states.size() and next_idx < states.size():
						_set_entry_state(entry, str(states[shaken_idx].state), false, str(states[next_idx].state))
					elif next_idx < states.size():
						_set_entry_state(entry, str(states[next_idx].state), true, str(states[next_idx].state))
			return
		set_flame_blocked(grid_pos.x, grid_pos.y, false)
	if _has_state(int(entry.id), "Broken"):
		_set_entry_state(entry, "Broken", false, "__remove__")

func clear_floating_items() -> void:
	for it: Dictionary in _floating_items:
		var sp: Variant = it.get("sprite", null)
		if is_instance_valid(sp):
			(sp as Node).queue_free()
		var sh: Variant = it.get("shadow", null)
		if is_instance_valid(sh):
			(sh as Node).queue_free()
		_game_item_man.remove_grid_item(it.grid_pos, false)
	_floating_items.clear()

func spawn_floating_item(
	grid_pos: Vector2i,
	item_code: String,
	delay_ticks: int = 0,
	start_pos: Vector2 = Vector2(-1.0, -1.0),
	lifetime_ticks: int = -1,
	immediate_ready: bool = true,
	explicit_uid: int = -1
) -> void:
	# Register CGOItem in CGameItemMan (0x725E7F + 0x5B617B CanReplace guard)
	if _hard_blocked.has(grid_pos) or get_tile_kind(grid_pos.x, grid_pos.y) == 1:
		return # CA.exe sub_72C0DF / sub_72C18E: never drop/spawn items onto static or hard-blocked footprints
	var go_item: Variant = _game_item_man.spawn_grid_item(
		grid_pos, item_code, delay_ticks, start_pos, lifetime_ticks, immediate_ready, explicit_uid
	)
	if go_item == null:
		return
	var sp_path: String = _item_sprites.get(item_code, "")
	if sp_path == "":
		if item_code.begins_with("Item/Item"):
			sp_path = "Item/" + item_code.substr(9)
		elif item_code.begins_with("Item/"):
			sp_path = item_code
		else:
			sp_path = "Item/" + item_code
	var f := SpriteDB.get_frame(sp_path, 0)
	if f.is_empty():
		_game_item_man.remove_grid_item(grid_pos, false)
		return
	var px := _cur_origin.x + grid_pos.x * CELL
	var py := _cur_origin.y + grid_pos.y * CELL
	var sh_idx := 7
	var sh_f := SpriteDB.get_frame("Shadow/Shadow", sh_idx)
	var sh_sprite := Sprite2D.new()
	sh_sprite.centered = false
	if not sh_f.is_empty():
		sh_sprite.texture = sh_f.texture
		sh_sprite.position = Vector2(px - sh_f.offset.x, py + 39 - sh_f.offset.y)
	sh_sprite.z_as_relative = false
	sh_sprite.z_index = CGameObject.Z_SHADOW
	add_child(sh_sprite)

	var item_sprite := Sprite2D.new()
	item_sprite.centered = false
	item_sprite.texture = f.texture
	item_sprite.position = Vector2(px - f.offset.x, py + 39 - f.offset.y)
	item_sprite.z_index = CGameObject.calc_row_z(grid_pos.y, CGameObject.Z_SUB_ITEM)
	add_child(item_sprite)

	_floating_items.append({
		"grid_pos": grid_pos,
		"item_code": item_code,
		"sprite_path": sp_path,
		"px": px,
		"py": py,
		"offset": f.offset,
		"sprite": item_sprite,
		"shadow": sh_sprite,
		"spawn_tick": _global_tick,
		"go_item": go_item,
	})
	_sync_box_concealment(grid_pos)

# -------------------------------------------------------------------------
# GAMEPLAY: PLAYERS, BOMBS, FLAMES & SIMULATION
# -------------------------------------------------------------------------

func _map_has_tank(mname: String) -> bool:
	var tank_maps := ["Camp04", "Camp05", "Camp10", "Camp11"]
	return mname in tank_maps or mname.to_lower().contains("tank")

func _get_mount_sprite_path(mount_id: String, dir: int, shooting := false) -> String:
	var dirs_capital: Array[String] = ["-Down", "-Up", "-Left", "-Right"]
	var dirs_lower: Array[String] = ["_down", "_up", "_left", "_right"]
	var dirs_kart: Array[String] = ["_Down", "_Up", "_Left", "_Right"]
	if mount_id == "Tank" or mount_id == "MonS2Tank":
		var suffix: String = dirs_lower[dir]
		if shooting:
			suffix += "_shooting"
		return "Ship/Tank" + suffix
	elif mount_id.begins_with("Kart"):
		return "Ship/Kart" + dirs_kart[dir]
	else:
		return "Ship/" + mount_id + dirs_capital[dir]

func _equip_player_mount(p: CGOBomber, mount_id: String) -> void:
	p.equip_mount(mount_id)

func _find_nearest_open_cell(origin_cell: Vector2i) -> Vector2i:
	if get_tile_kind(origin_cell.x, origin_cell.y) == 0:
		return origin_cell
	var best_cell := origin_cell
	var best_dist := 999999
	for r in range(1, maxi(_cols, _rows)):
		for gy in range(maxi(0, origin_cell.y - r), mini(_rows, origin_cell.y + r + 1)):
			for gx in range(maxi(0, origin_cell.x - r), mini(_cols, origin_cell.x + r + 1)):
				if get_tile_kind(gx, gy) == 0:
					var d := absi(gx - origin_cell.x) + absi(gy - origin_cell.y)
					if d < best_dist:
						best_dist = d
						best_cell = Vector2i(gx, gy)
		if best_dist < 999999:
			return best_cell
	return best_cell

func _destroy_player_mount(p: CGOBomber) -> void:
	# From sub_5AF1D0 (OnHitWhileRidingShip): dismount and snap out of any overlapped breakable box
	p.destroy_mount()
	if get_tile_kind(p.cell.x, p.cell.y) == 2:
		var safe_cell := _find_nearest_open_cell(p.cell)
		p.set_cell(safe_cell.x, safe_cell.y)
	_create_flame_at(p.cell)

func _shoot_tank(p: CGOBomber) -> void:
	p.shoot_tank()

func _spawn_players(m: Dictionary) -> void:
	for p: CGOBomber in _players:
		if is_instance_valid(p):
			p.queue_free()
	_players.clear()
	if _map_action_bomb != null:
		for child in _map_action_bomb.get_children():
			child.queue_free()
		_map_action_bomb._active_bombs.clear()
	for b: Dictionary in _bombs:
		if is_instance_valid(b.sprite):
			b.sprite.queue_free()
	_bombs.clear()
	for f: Dictionary in _flames:
		if is_instance_valid(f.sprite):
			f.sprite.queue_free()
	_flames.clear()
	for proj: Dictionary in _tank_projectiles:
		if is_instance_valid(proj.sprite):
			proj.sprite.queue_free()
	_tank_projectiles.clear()
	for mon in _monsters:
		if is_instance_valid(mon):
			mon.queue_free()
	_monsters.clear()
	for d in _darts:
		if is_instance_valid(d):
			d.queue_free()
	_darts.clear()
	if is_instance_valid(_start_banner):
		_start_banner.queue_free()
		_start_banner = null
	if is_instance_valid(_result_banner):
		_result_banner.queue_free()
		_result_banner = null

	var spawns: Array = m.get("spawns", [[1, 1], [13, 11]])
	if spawns.is_empty():
		spawns = [[1, 1], [13, 11]]

	var mname := _maps[_cur]
	var map_has_tank := _map_has_tank(mname)
	var map_gid: int = Session.get_map_man().get_map_group_id(mname)
	var eff_mode_id: int = CComponentAddOnAIClass.resolve_effective_mode_id(game_mode_id, map_gid, false)
	game_mode_id = eff_mode_id
	var is_pve_stage_clear: bool = eff_mode_id in [CComponentClass.MODE_STAGE_CLEAR, CComponentClass.MODE_ZZOLMAN, CComponentClass.MODE_MON_SEASON2]
	var is_ai_battle: bool = eff_mode_id in [CComponentClass.MODE_AI_BATTLE, CComponentClass.MODE_AI_BATTLE2]
	var used_spawns: Dictionary = {}

	# Player 1 (Local, slot 0)
	var p1_char := Session.selected_char if Session.selected_char != "" else "Character/C00"
	if p1_char == "Character/Random" or p1_char == "Random":
		p1_char = Session.roll_random_character()
	var p1_sp_idx: int = posmod(Session.team_color_idx, spawns.size())
	used_spawns[p1_sp_idx] = true
	var p1_sp: Array = spawns[p1_sp_idx]
	var p1_color := Session.get_team_color(Session.team_color_idx)
	var p1_mount := "Tank" if map_has_tank else Session.equipped_mount
	var p1_skin := Session.equipped_bomb_skin
	var p1_node: CGOBomber = _create_player(0, Session.nickname if Session.nickname != "" else "Player 1", p1_char, Vector2i(int(p1_sp[0]), int(p1_sp[1])), p1_color, false, p1_skin, p1_mount)
	p1_node.team_id = Session.team_color_idx
	p1_node.set_local_player(0, Session.is_2p)
	_players.append(p1_node)

	# Collect occupied Prepare room slots 1..7 (or 2..7 when local 2P owns slot 1) (0x6EB9A9 / 0x6EB788)
	var extra_slots: Array[int] = []
	var min_extra_slot: int = 1 if not Session.is_2p else 2
	var max_extra_slot: int = 3 if is_pve_stage_clear else 7
	for slot_i in range(min_extra_slot, max_extra_slot + 1):
		var eq_slot: Dictionary = Session.get_room_slot_cosmetics(slot_i)
		if eq_slot.is_empty():
			continue
		if is_pve_stage_clear and CComponentAddOnAIClass.is_ai_char_excluded_for_group(map_gid, CComponentAddOnAIClass.infer_ai_char_id(eq_slot)):
			continue
		extra_slots.append(slot_i)

	# Player 2 (Local 2P, or legacy single fallback bot ONLY in Classic PvP when no slots 2..7 are configured)
	var spawn_fallback_p2: bool = spawn_p2_enabled and not Session.is_2p and not is_pve_stage_clear and not is_ai_battle and extra_slots.is_empty()
	if Session.is_2p or spawn_fallback_p2:
		var p2_is_bot := not Session.is_2p
		var p2_name := Session.nickname2 if Session.is_2p and Session.nickname2 != "" else "Bot Bazzi"
		var p2_char := "Character/C01"
		var p2_team_idx: int = Session.user2_team_color_idx if Session.is_2p else ((Session.team_color_idx + 1) % 8)
		var p2_sp_idx: int = _pick_next_spawn_idx(spawns.size(), posmod(Session.user2_team_color_idx if Session.is_2p else (p1_sp_idx + 1), spawns.size()), used_spawns)
		used_spawns[p2_sp_idx] = true
		var p2_sp: Array = spawns[p2_sp_idx] if spawns.size() > 1 else [mini(int(spawns[0][0]) + 4, _cols - 2), mini(int(spawns[0][1]) + 4, _rows - 2)]
		var p2_color := Session.get_team_color(p2_team_idx)
		var p2_mount := "Tank" if map_has_tank else ""
		var p2_skin := Session.user2_equipped_bomb_skin if Session.is_2p else "Bomb/Bomb00"
		var p2_node: CGOBomber = _create_player(1, p2_name, p2_char, Vector2i(int(p2_sp[0]), int(p2_sp[1])), p2_color, p2_is_bot, p2_skin, p2_mount)
		p2_node.team_id = p2_team_idx
		if Session.is_2p and not p2_is_bot:
			p2_node.set_local_player(1, true)
		_players.append(p2_node)

	# Mode 16/32: roll start-of-match replacements (e.g. Mèo Ú) & schedule mid-match Stalker/Santa invasion (0x785BB2/0x78337A)
	var ai_event_slots: Dictionary = {}
	var ai_event_cfg: Dictionary = CComponentAddOnAIClass.load_event_config() if is_ai_battle else {}
	_ai_event_cfg_cache = ai_event_cfg
	_ai_mid_match_event = {}
	if is_instance_valid(_ai_event_banner):
		_ai_event_banner.queue_free()
		_ai_event_banner = null
	if is_instance_valid(_ai_result_tip):
		_ai_result_tip.queue_free()
		_ai_result_tip = null
	if is_ai_battle:
		var raw_ai_slots: Dictionary = {}
		for slot_i in extra_slots:
			if slot_i >= 4:
				raw_ai_slots[slot_i] = Session.get_room_slot_cosmetics(slot_i)
		var total_members: int = _players.size() + extra_slots.size()
		_ai_mid_match_event = CComponentAddOnAIClass.schedule_mid_match_event(ai_event_cfg, null, total_members)
		if not raw_ai_slots.is_empty():
			var start_only_cfg: Dictionary = ai_event_cfg.duplicate(true)
			var start_evs: Array = []
			for ev_v in start_only_cfg.get("events", []):
				if ev_v is Dictionary and int((ev_v as Dictionary).get("mid_match_trigger_remaining_ms", 0)) <= 0:
					start_evs.append(ev_v)
			start_only_cfg["events"] = start_evs
			var ev_res: Dictionary = CComponentAddOnAIClass.apply_event_replacements(raw_ai_slots, start_only_cfg, null, total_members)
			ai_event_slots = ev_res.get("slots", {})

	# Spawn all configured Prepare room slots 1..7 (bots, AI Battle slots 4..7, or co-op allies)
	var next_pid: int = _players.size()
	for slot_i in extra_slots:
		var eq_slot: Dictionary = (ai_event_slots[slot_i] as Dictionary) if ai_event_slots.has(slot_i) else Session.get_room_slot_cosmetics(slot_i)
		var s_char := str(eq_slot.get("char", "Character/N01"))
		if s_char == "" or s_char == "Character/Random" or s_char == "Random":
			s_char = Session.roll_random_character()
		var s_cid: int = CComponentAddOnAIClass.infer_ai_char_id(eq_slot)
		var s_nick := str(eq_slot.get("nick", "Bot %d" % (slot_i + 1)))
		var s_is_bot: bool = bool(eq_slot.get("is_bot", true)) or (is_ai_battle and slot_i >= 4)
		var s_team_idx: int = int(eq_slot.get("team_color_idx", slot_i % 8))
		if is_ai_battle and slot_i >= 4 and s_team_idx == Session.team_color_idx:
			s_team_idx = (Session.team_color_idx + 1) % 8
		elif is_pve_stage_clear:
			s_team_idx = Session.team_color_idx
		var s_sp_idx: int = _pick_next_spawn_idx(spawns.size(), posmod(slot_i, spawns.size()), used_spawns)
		used_spawns[s_sp_idx] = true
		var s_sp: Array = spawns[s_sp_idx]
		var s_color := Session.get_team_color(s_team_idx)
		var s_mount := "Tank" if map_has_tank else str(eq_slot.get("mount", ""))
		var s_skin := str(eq_slot.get("bomb_skin", ""))
		if (s_skin == "" or s_skin == "Bomb/Bomb00") and is_ai_battle and s_cid >= 20:
			s_skin = CComponentAddOnAIClass.get_npc_default_bomb_skin(s_cid, ai_event_cfg)
		if s_skin == "":
			s_skin = "Bomb/Bomb00"
		# Respect 0x6E1E5A (skip all 9 cosmetics on char 26/38) & 0x6E1E6F (skip hat on Santa 37)
		var spawn_eq: Dictionary = {} if s_cid in [26, 38] else eq_slot.duplicate(true)
		if s_cid == 37:
			spawn_eq.erase("hat")
		var s_node: CGOBomber = _create_player(next_pid, s_nick, s_char, Vector2i(int(s_sp[0]), int(s_sp[1])), s_color, s_is_bot, s_skin, s_mount, spawn_eq)
		s_node.team_id = s_team_idx
		var ai_lv: int = int(eq_slot.get("ai_level", 0))
		s_node.set_meta("ai_level", ai_lv)
		if str(eq_slot.get("event_id", "")) != "":
			s_node.set_meta("event_id", str(eq_slot["event_id"]))
			s_node.set_meta("event_type", int(eq_slot.get("event_type", 0)))
		if is_ai_battle and s_is_bot:
			s_node.set_meta("ai_startup_ticks", CComponentAddOnAIClass.AI_STARTUP_DELAY_TICKS)
			# Equip per-level starting active items from ai_battle_events.json (Needle/Shield/Spring)
			var loadout: Dictionary = CComponentAddOnAIClass.get_level_loadout(ai_lv, ai_event_cfg)
			var n_needle: int = int(loadout.get("needle", 0))
			var n_shield: int = int(loadout.get("shield", 0))
			var n_spring: int = int(loadout.get("spring", 0))
			if n_needle > 0:
				s_node.item_box.add_item("Item/ItemNiddle", n_needle, 23, 0, "Item/Niddle")
			if n_shield > 0:
				s_node.item_box.add_item("Item/ItemShield", n_shield, 29, 2000, "Item/Shield")
			if n_spring > 0:
				s_node.item_box.add_item("Spring", n_spring, 26, 0, "Item/Spring")
			var start_fx: String = str(eq_slot.get("start_effect", ""))
			if start_fx == "":
				start_fx = CComponentAddOnAIClass.get_npc_start_effect(s_cid)
			if start_fx != "":
				s_node.set_meta("start_effect", start_fx)
				_spawn_ai_start_effect(s_node, start_fx)
			var ev_id: String = str(eq_slot.get("event_id", ""))
			if ev_id == "stalker":
				_show_ai_say_bubble(s_node, CComponentAddOnAIClass.get_ai_say_line("stalker_in", ai_event_cfg))
			elif ev_id == "meo_u":
				_show_ai_say_bubble(s_node, CComponentAddOnAIClass.get_ai_say_line("meo_u_in", ai_event_cfg))
			elif ev_id == "santa":
				_show_ai_say_bubble(s_node, CComponentAddOnAIClass.get_ai_say_line("santa_in", ai_event_cfg))
		_players.append(s_node)
		next_pid += 1

	_spawn_monsters(m)
	_init_sprinkler_script(m)
	_update_scrolling_camera(0.0, true)

	# Match duration from StageClearScript playTime (0x70A647) or Classic default 180s
	var match_sec := 180
	if _monster_comp != null and _monster_comp.stage_script != null:
		var pt_ms := int(_monster_comp.stage_script.options.get("play_time_ms", 0))
		if pt_ms > 0:
			match_sec = maxi(30, pt_ms / 1000)
	_stage_ctrl.start_match(match_sec, mini(60, match_sec / 3))
	_match_seconds_left = _stage_ctrl.get_remaining_seconds()
	_match_over = false
	_match_over_timer = 0.0
	_pending_next_stage = ""
	_stage_change_timer = 0.0
	_loot_window_timer = 0.0
	_loot_window_action = ""
	_loot_window_next_stage = ""

	# Match start announcement and animated banner (exact screen positions in CGOGlyph)
	AudioManager.play_sfx("Ntc_GameStart")
	_start_banner = CGOGlyphClass.create_start_glyph()
	_start_banner.position = Vector2.ZERO
	_start_banner.tree_exited.connect(func(): _start_banner = null)
	add_child(_start_banner)

func _init_sprinkler_script(m: Dictionary) -> void:
	_sprinkler_script = null
	var script_xml: String = str(m.get("script_xml", ""))
	if script_xml.is_empty() or not CMapScriptSprinklerClass.is_sprinkler_script(script_xml):
		return
	var s := CMapScriptSprinklerClass.new()
	if s.load_xml(script_xml):
		_sprinkler_script = s

func _is_sprinkler_cell_valid(c: int, r: int) -> bool:
	# From 0x6E3C50: in-bounds, no bomb, no active breakable block, no blocking static/passable tile
	if c < 0 or c >= _cols or r < 0 or r >= _rows:
		return false
	var gp := Vector2i(c, r)
	if _map_action_bomb != null and _map_action_bomb.has_bomb_at(c, r):
		return false
	var kind := get_tile_kind(c, r)
	if kind == 1 or kind == 2:
		return false
	if _passable_objects.has(gp) and _cell_objects.has(gp):
		return false
	return true

func _step_sprinkler_script() -> void:
	if _sprinkler_script == null:
		return
	var actions := _sprinkler_script.step_tick(true)
	for act in actions:
		match str(act.get("type", "")):
			"bomb":
				if _map_action_bomb == null:
					continue
				var targets := CMapScriptSprinklerClass.collect_bomb_targets(
					_cols, _rows, int(act["count"]),
					int(act["targetcol"]), int(act["targetrow"]), int(act["extendscope"]),
					Callable(self, "_is_sprinkler_cell_valid")
				)
				for cell in targets:
					var b: Node2D = _map_action_bomb.place_bomb(
						cell.x, cell.y, int(act["power"]),
						CMapScriptSprinklerClass.SPRINKLER_OWNER_SLOT, "Bomb/SprinklerBomb", false
					)
					if b != null and b.has_method("start_sprinkler_throw"):
						b.start_sprinkler_throw(int(act["x"]), int(act["y"]), cell.x, cell.y)
			"state":
				var gp := Vector2i(int(act["col"]), int(act["row"]))
				if _cell_objects.has(gp):
					var entry: Dictionary = _cell_objects[gp]
					var st_idx := int(act["state"])
					var repeat := bool(act["repeat"])
					var etile: Variant = entry.get("tile", null)
					var obj_id := int(entry.get("id", -1))
					var ret_st_idx := 0
					if etile is CGOTileStaticClass.CGOTileStaticLucci:
						var lucci := etile as CGOTileStaticClass.CGOTileStaticLucci
						var st_cnt: int = (_table[obj_id].states as Array).size() if _table.has(obj_id) else -1
						lucci.apply_script_state(st_idx, repeat, st_cnt)
						ret_st_idx = lucci.return_state
					if _table.has(obj_id):
						var states_arr: Array = _table[obj_id].get("states", [])
						if st_idx >= 0 and st_idx < states_arr.size():
							var st_name := str(states_arr[st_idx].get("state", "Default"))
							var ret_name := str(states_arr[ret_st_idx].get("state", "Default")) if (not repeat and ret_st_idx >= 0 and ret_st_idx < states_arr.size()) else "Default"
							_set_entry_state(entry, st_name, repeat, ret_name)
			"ground":
				var gname := str(act.get("name", ""))
				var gst_idx := int(act.get("state", 0))
				for g_entry: Dictionary in _ground_entries.get(gname, []):
					var g_oid := int(g_entry.get("id", -1))
					if _table.has(g_oid):
						var g_states: Array = _table[g_oid].get("states", [])
						if gst_idx >= 0 and gst_idx < g_states.size():
							_set_entry_state(g_entry, str(g_states[gst_idx].get("state", "Default")), true, "Default")
			"item":
				var it_targets := CMapScriptSprinklerClass.collect_bomb_targets(
					_cols, _rows, int(act["count"]),
					int(act["targetcol"]), int(act["targetrow"]), int(act["targetcx"]),
					Callable(self, "_is_sprinkler_cell_valid")
				)
				var it_name := str(act.get("name", ""))
				var src_p := _cur_origin + Vector2(float(act["x"]), float(act["y"]))
				for icell in it_targets:
					spawn_floating_item(icell, it_name, 0, src_p)
			"airplane":
				var air_targets := CMapScriptSprinklerClass.collect_bomb_targets(
					_cols, _rows, int(act["count"]), -1, -1, -1,
					Callable(self, "_is_sprinkler_cell_valid")
				)
				var pool := ["Item/ItemBomb", "Item/ItemPower", "Item/ItemSpeed", "Item/ItemShoe"]
				for acell in air_targets:
					spawn_floating_item(acell, pool[randi() % pool.size()], 0, _cur_origin + Vector2(float(acell.x * CELL), -40.0))
			"wave":
				var wname := str(act.get("name", "")).get_file()
				if not wname.is_empty():
					AudioManager.play_sfx(wname)
			"mp3":
				var mname := str(act.get("name", "")).get_file()
				if not mname.is_empty():
					AudioManager.play_bgm(mname)

func _is_monster_arena_map(m: Dictionary) -> bool:
	if spawn_monsters_enabled:
		return true
	if get_active_component() is CMonsterComponentClass:
		return true
	var mname: String = str(m.get("name", ""))
	if mname.is_empty() and _maps.size() > 0 and _cur < _maps.size():
		mname = str(_maps[_cur])
	return mname.begins_with("Mon") or mname.begins_with("Boss") or mname.begins_with("BonusBigRPG") or mname.begins_with("RPG")

func _register_script_monster(mon: CGOBossMonClass) -> void:
	mon.map_origin = _cur_origin
	mon.set_cell(mon.cell.x, mon.cell.y)
	mon.drop_spawned.connect(func(code: String, c: Vector2i) -> void:
		spawn_floating_item(c, code)
	)
	mon.boss_damaged.connect(func(src: CGOBossMonClass, _hp: int) -> void:
		if _monster_comp != null:
			_monster_comp.on_monster_damaged(src)
	)
	mon.boss_angered.connect(func(src: CGOBossMonClass) -> void:
		if _monster_comp != null:
			_monster_comp.on_monster_angered(src)
	)
	mon.monster_died.connect(func(src: CGONpcBasicMonClass, _c: Vector2i) -> void:
		if _monster_comp != null:
			_monster_comp.on_monster_died(src)
	)
	mon.create_object_requested.connect(func(target_cls: int, spawn_c: Vector2i) -> void:
		if _monster_comp != null:
			_monster_comp.spawn_class_monsters(target_cls, spawn_c, func(child_mon: CGOBossMonClass) -> void:
				_register_script_monster(child_mon)
			)
	)
	mon.attack_requested.connect(func(src: CGOBossMonClass, attack_info: Dictionary) -> void:
		_on_monster_attack_requested(src, attack_info)
	)
	mon.order_script_requested.connect(func(target_cls: int, list_name: String) -> void:
		if _monster_comp == null:
			return
		for other in _monster_comp.active_monsters:
			if is_instance_valid(other) and bool(other.get("alive")):
				if target_cls == 0 or int(other.get("obj_class")) == target_cls:
					other.start_action_list(list_name)
	)
	mon.say_requested.connect(func(src: CGOBossMonClass, txt: String) -> void:
		_show_monster_say_bubble(src, txt)
	)
	mon.shell_kicked.connect(func(_src: CGOBossMonClass, pos: Vector2) -> void:
		_spawn_one_shot_fx("Game/SmallStarFishKickEffect", pos)
	)
	mon.mode_id = game_mode_id
	add_child(mon)
	_monsters.append(mon)

func _spawn_one_shot_fx(sprite_path: String, world_pos: Vector2) -> void:
	var f0 := SpriteDB.get_frame(sprite_path, 0)
	if f0.is_empty():
		return
	var frames: Array[Dictionary] = [f0]
	for fi in range(1, 24):
		var fr := SpriteDB.get_frame(sprite_path, fi)
		if fr.is_empty():
			break
		frames.append(fr)
	var fx := Sprite2D.new()
	fx.centered = false
	fx.position = world_pos
	fx.z_as_relative = false
	fx.z_index = CGameObject.Z_HUD_BASE + 25
	fx.texture = f0.texture
	fx.offset = f0.offset
	add_child(fx)
	var tw := create_tween()
	for fi in range(1, frames.size()):
		var fr: Dictionary = frames[fi]
		tw.tween_interval(0.05)
		tw.tween_callback(func() -> void:
			if is_instance_valid(fx):
				fx.texture = fr.texture
				fx.offset = fr.offset
		)
	tw.tween_interval(0.05)
	tw.tween_callback(func() -> void:
		if is_instance_valid(fx):
			fx.queue_free()
	)

func _spawn_ai_start_effect(bomber: CGOBomber, sprite_path: String) -> void:
	# Exact 0x786860: plays Effect/AIBattleStartGirl|Boy|Stalker once on spawn if unpacked in Assets/fx
	var f0 := SpriteDB.get_frame(sprite_path, 0)
	if f0.is_empty():
		return
	var frames: Array[Dictionary] = [f0]
	for fi in range(1, 32):
		var fr := SpriteDB.get_frame(sprite_path, fi)
		if fr.is_empty():
			break
		frames.append(fr)
	var fx := Sprite2D.new()
	fx.name = "AIStartEffect"
	fx.centered = false
	fx.position = Vector2(0, -39)
	fx.z_as_relative = false
	fx.z_index = CGameObject.Z_HUD_BASE + 25
	fx.texture = f0.texture
	fx.offset = f0.offset
	bomber.add_child(fx)
	var tw := bomber.create_tween()
	for fi in range(1, frames.size()):
		var fr: Dictionary = frames[fi]
		tw.tween_interval(0.06)
		tw.tween_callback(func() -> void:
			if is_instance_valid(fx):
				fx.texture = fr.texture
				fx.offset = fr.offset
		)
	tw.tween_interval(0.06)
	tw.tween_callback(func() -> void:
		if is_instance_valid(fx):
			fx.queue_free()
	)

func _show_ai_say_bubble(bomber: CGOBomber, txt: String) -> void:
	if bomber == null or not is_instance_valid(bomber) or txt.is_empty():
		return
	var bubble := bomber.get_node_or_null("AISayBubble") as PanelContainer
	if bubble == null:
		bubble = PanelContainer.new()
		bubble.name = "AISayBubble"
		bubble.z_as_relative = false
		bubble.z_index = CGameObject.Z_HUD_BASE + 30
		bubble.position = Vector2(-28, -74)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(1.0, 1.0, 0.94, 0.95)
		sb.border_color = Color(0.15, 0.15, 0.2, 1.0)
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(4)
		sb.content_margin_left = 5
		sb.content_margin_right = 5
		sb.content_margin_top = 2
		sb.content_margin_bottom = 2
		bubble.add_theme_stylebox_override("panel", sb)
		var lbl := Label.new()
		lbl.name = "Lbl"
		lbl.add_theme_font_size_override("font_size", 11)
		lbl.add_theme_color_override("font_color", Color(0.1, 0.1, 0.15, 1.0))
		bubble.add_child(lbl)
		bomber.add_child(bubble)
	(bubble.get_node("Lbl") as Label).text = txt
	bubble.visible = true
	var tw := bomber.create_tween()
	tw.tween_interval(2.4)
	tw.tween_callback(func() -> void:
		if is_instance_valid(bubble):
			bubble.visible = false
	)

func _show_ai_event_banner(sprite_path: String, screen_pos: Vector2) -> void:
	# Exact sub_78337A (0x783466..0x78353e): Game/StokerImg@(437,386) or Game/SantaImg@(429,382) for 60 frames (2.0s)
	if sprite_path.is_empty():
		return
	var f0 := SpriteDB.get_frame(sprite_path, 0)
	if f0.is_empty():
		return
	if is_instance_valid(_ai_event_banner):
		_ai_event_banner.queue_free()
	var sp := Sprite2D.new()
	sp.name = "AIEventBanner"
	sp.centered = false
	sp.texture = f0.texture
	sp.position = screen_pos - f0.offset
	sp.z_index = CGameObject.Z_HUD_BASE + 90
	add_child(sp)
	_ai_event_banner = sp
	var tw := create_tween()
	tw.tween_interval(2.0)
	tw.tween_callback(func() -> void:
		if is_instance_valid(sp):
			sp.queue_free()
		if _ai_event_banner == sp:
			_ai_event_banner = null
	)

func trigger_ai_mid_match_event(ev_override: Dictionary = {}) -> CGOBomber:
	# Exact sub_78393D -> sub_78337A: mid-match Stalker (36) or Santa (39) invasion, Idol invincibility + corner retreat
	var ev: Dictionary = ev_override if not ev_override.is_empty() else _ai_mid_match_event
	var cid: int = int(ev.get("char_id", 36))
	var binfo: Dictionary = CComponentAddOnAIClass.get_event_banner_info(cid)
	var ev_type: int = int(ev.get("event_type", binfo.get("event_type", 1)))
	_ai_mid_match_event = ev.duplicate(true)
	_ai_mid_match_event["event_type"] = ev_type
	_ai_mid_match_event["triggered"] = true
	var ev_char: String = CComponentAddOnAIClass.char_id_to_asset(cid)
	var ev_nick: String = str(ev.get("nick", CComponentAddOnAIClass.get_npc_display_name(cid, _ai_event_cfg_cache)))
	# Pick a walkable spawn tile farthest from P1
	var p1_cell: Vector2i = _players[0].cell if not _players.is_empty() else Vector2i(1, 1)
	var spawn_cell := Vector2i(_cols / 2, _rows / 2)
	var best_dist := -1
	for r in range(_rows):
		for c in range(_cols):
			if get_tile_kind(c, r) != 0:
				continue
			var d: int = abs(c - p1_cell.x) + abs(r - p1_cell.y)
			if d > best_dist:
				best_dist = d
				spawn_cell = Vector2i(c, r)
	var ev_team: int = (Session.team_color_idx + 1) % 8
	var ev_bot: CGOBomber = _create_player(_players.size(), ev_nick, ev_char, spawn_cell, Session.get_team_color(ev_team), true, "Bomb/Bomb00", "", {})
	ev_bot.team_id = ev_team
	ev_bot.set_meta("ai_level", 0)
	ev_bot.set_meta("is_event_npc", true)
	ev_bot.set_meta("event_id", str(ev.get("event_id", "stalker" if cid == 36 else "santa")))
	ev_bot.set_meta("event_type", ev_type)
	ev_bot.set_meta("instant_win_on_kill", bool(ev.get("instant_win_on_kill", true)))
	_players.append(ev_bot)
	var start_fx: String = str(ev.get("start_effect", CComponentAddOnAIClass.get_npc_start_effect(cid)))
	if start_fx != "":
		ev_bot.set_meta("start_effect", start_fx)
		_spawn_ai_start_effect(ev_bot, start_fx)
	# Cut-in banner & SFX 443 (Wave/Cha_AppearStalker)
	_show_ai_event_banner(str(ev.get("banner_sprite", binfo.get("banner_sprite", ""))), ev.get("banner_pos", binfo.get("banner_pos", Vector2(437, 386))))
	AudioManager.play_sfx(str(ev.get("sfx", binfo.get("sfx", "Cha_AppearStalker"))))
	# Mark all other alive AI Idols invincible (0x59C894) & retreat to corner (CAIGoalAvoidStalker 0x78B0B9)
	var say_key: String = str(ev.get("say_key", binfo.get("say_key", "stalker_in")))
	var say_line: String = CComponentAddOnAIClass.get_ai_say_line(say_key, _ai_event_cfg_cache)
	for pl: CGOBomber in _players:
		if pl != ev_bot and pl.is_bot and pl.alive and not bool(pl.get_meta("is_event_npc", false)):
			pl.set_meta("avoid_stalker_invincible", true)
			pl.set_meta("avoid_event_type", ev_type)
			pl.set_meta("ai_goal", "avoid_stalker")
			pl.bot_target_cell = Vector2i(-1, -1)
			if say_line != "":
				_show_ai_say_bubble(pl, say_line)
	return ev_bot

func _show_monster_say_bubble(mon: CGOBossMonClass, txt: String) -> void:
	if mon == null or not is_instance_valid(mon) or txt.is_empty():
		return
	var bubble := mon.get_node_or_null("MonSayBubble") as PanelContainer
	if bubble == null:
		bubble = PanelContainer.new()
		bubble.name = "MonSayBubble"
		bubble.z_as_relative = false
		bubble.z_index = CGameObject.Z_HUD_BASE + 30
		var bubble_y := -float(maxi(mon.collision_size.y, 48)) - 48.0
		bubble.position = Vector2(2, bubble_y)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(1.0, 1.0, 0.94, 0.95)
		sb.border_color = Color(0.15, 0.15, 0.2, 1.0)
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(4)
		sb.content_margin_left = 5
		sb.content_margin_right = 5
		sb.content_margin_top = 2
		sb.content_margin_bottom = 2
		bubble.add_theme_stylebox_override("panel", sb)
		var lbl := Label.new()
		lbl.name = "Lbl"
		lbl.add_theme_font_size_override("font_size", 11)
		lbl.add_theme_color_override("font_color", Color(0.1, 0.1, 0.15, 1.0))
		bubble.add_child(lbl)
		mon.add_child(bubble)
	var lb := bubble.get_node("Lbl") as Label
	lb.text = txt
	bubble.visible = true
	var token := int(bubble.get_meta("tok", 0)) + 1
	bubble.set_meta("tok", token)
	var tree := get_tree()
	if tree != null:
		tree.create_timer(1.8).timeout.connect(func() -> void:
			if is_instance_valid(bubble) and int(bubble.get_meta("tok", 0)) == token:
				bubble.visible = false
		)

func _on_monster_attack_requested(mon: CGOBossMonClass, attack_info: Dictionary) -> void:
	if _match_over or mon == null or not mon.alive:
		return
	var afunc := String(attack_info.get("func", "direction")).to_lower()
	if afunc == "createmonmissile":
		var missile: CGOMonMissileClass = CGOMonMissileClass.new()
		missile.setup(
			mon.position + Vector2(20.0, -20.0),
			float(attack_info.get("angle", 0.0)),
			float(attack_info.get("speed", 5.0)),
			float(attack_info.get("maxmovelen", 300.0)),
			int(attack_info.get("missiletype", 5))
		)
		add_child(missile)
		_mon_missiles.append(missile)
		return
	if (afunc == "bombmissile" or afunc == "createboxmon") and _monster_comp != null:
		var cls_id := int(attack_info.get("class", 0))
		if cls_id > 0:
			_monster_comp.spawn_class_monsters(cls_id, mon.cell, func(child_mon: CGOBossMonClass) -> void:
				_register_script_monster(child_mon)
			)
			return
	if _map_action_bomb == null:
		return
	var power := clampi(int(attack_info.get("power", 2)), 1, 7)
	var owner_id := -100 - mon.instance_id
	for tc in mon.compute_attack_cells(attack_info):
		if get_tile_kind(tc.x, tc.y) in [1, 2]:
			continue
		if not _map_action_bomb.has_bomb_at(tc.x, tc.y):
			_map_action_bomb.place_bomb(tc.x, tc.y, power, owner_id, "Bomb/Bomb00")

func _spawn_monsters(m: Dictionary) -> void:
	_monster_comp = null
	_skill_table = null
	if game_mode_id == CComponentClass.MODE_RPG:
		_skill_table = CSkillTableManClass.query_rpg_skill_table()
	if not _is_monster_arena_map(m):
		return
	var script_xml: String = m.get("script_xml", "")
	if script_xml.is_empty():
		return

	var comp: CComponentClass = get_active_component()
	if comp is CMonsterComponentClass:
		_monster_comp = comp
	else:
		_monster_comp = CMonsterComponentClass.new(CComponentClass.MODE_STAGE_CLEAR, self)

	var mon_lv: int = maxi(1, int(Session.get("stage_clear_mon_level"))) if Session.get("stage_clear_mon_level") != null else 1
	var mon_diff: int = maxi(0, int(Session.get("stage_clear_difficulty"))) if Session.get("stage_clear_difficulty") != null else 0
	if _monster_comp.load_script_xml(script_xml, mon_lv, mon_diff):
		var cur_map_code: String = str(_maps[_cur]) if _cur >= 0 and _cur < _maps.size() else initial_map
		if game_mode_id in [CComponentClass.MODE_STAGE_CLEAR, CComponentClass.MODE_MON_SEASON2, CComponentClass.MODE_SNOW_BEAR]:
			if _dyn_map_man == null:
				_dyn_map_man = CDynamicMapManClass.new()
			_monster_comp.configure_stage_progression(
				_dyn_map_man.get_stage_index(cur_map_code),
				_dyn_map_man.get_next_stage(cur_map_code)
			)
		else:
			_monster_comp.configure_stage_progression(0, "")
		_monster_comp.grid_cols = _cols
		_monster_comp.grid_rows = _rows
		if _monster_comp.stage_script != null:
			var st_name := String(_monster_comp.stage_script.options.get("skill_table_name", ""))
			if not st_name.is_empty():
				_skill_table = CSkillTableManClass.query_skill_table(st_name)
			if not _monster_comp.stage_script.special_tiles.get_entries().is_empty():
				attach_special_tiles(_monster_comp.stage_script.special_tiles)
		if not _monster_comp.stage_cleared.is_connected(_on_monster_stage_cleared):
			_monster_comp.stage_cleared.connect(_on_monster_stage_cleared)
		_monster_comp.spawn_start_monsters(func(mon: CGOBossMonClass) -> void:
			_register_script_monster(mon)
		)
		if game_mode_id == CComponentClass.MODE_MON_SEASON2:
			for pl: CGOBomber in _players:
				pl.init_mode_hp(3)
		elif game_mode_id == CComponentClass.MODE_RPG:
			for pl: CGOBomber in _players:
				pl.init_mode_hp(100)
		return

	# Fallback for legacy maps without <ScriptObject> blocks
	var regex := RegEx.new()
	regex.compile("<InitInfo[^>]+pos=\"(\\d+),(\\d+)\"[^>]*>")
	var matches := regex.search_all(script_xml)
	for mat in matches:
		var x := int(mat.get_string(1))
		var y := int(mat.get_string(2))
		var full_tag := mat.get_string(0)
		var mon_id := "SM02" if full_tag.contains("SmallMonster2") else "SM01"
		if full_tag.contains("Egg"):
			var egg := CGONpcMonEggClass.new()
			egg.setup_egg(x, y, "SM01", 10.0, _cur_origin)
			add_child(egg)
			_monsters.append(egg)
			continue
		var mon: Node2D = CGONpcBasicMonClass.new()
		var mon_drop_id: int = _game_item_man.roll_guaranteed_item()
		var mon_drop_code: String = str(CItemAttrClass.get_item_by_id(mon_drop_id).get("code", "")) if mon_drop_id >= 0 else ""
		mon.setup(mon_id, x, y, 70.0, mon_drop_code, 1)
		mon.map_origin = _cur_origin
		mon.set_cell(x, y)
		mon.drop_spawned.connect(func(code: String, c: Vector2i) -> void:
			spawn_floating_item(c, code)
		)
		add_child(mon)
		_monsters.append(mon)

func _fire_dart(p: CGOBomber) -> void:
	if not p.alive or p.in_bubble or _match_over:
		return
	var find_bomb := func(c: Vector2i) -> Node2D:
		return _map_action_bomb.get_bomb_at(c.x, c.y) if _map_action_bomb != null else null
	var is_blocked := func(c: Vector2i) -> bool:
		return get_tile_kind(c.x, c.y) in [1, 2]
	var rc: Dictionary = CGODartClass.raycast(p.cell, p.dir, _cols, _rows, find_bomb, is_blocked)
	var dart = p.try_fire_dart(int(rc.distance_px), rc.hit_bomb as Node2D)
	if dart != null:
		dart.map_origin = _cur_origin
		add_child(dart)
		_darts.append(dart)
		AudioManager.play_sfx("Itm_ThrowDart") # CA.exe SFX 160 @ 0xE35674

func _pick_next_spawn_idx(spawn_count: int, preferred: int, used: Dictionary) -> int:
	if spawn_count <= 0:
		return 0
	for offset in range(spawn_count):
		var cand := posmod(preferred + offset, spawn_count)
		if not used.has(cand):
			return cand
	return posmod(preferred, spawn_count)

func _create_player(id: int, p_name: String, char_code: String, grid_pos: Vector2i, team_color: Color, is_bot: bool, bomb_skin := "", initial_mount := "", slot_eq: Dictionary = {}) -> CGOBomber:
	var p: CGOBomber = get_active_component().create_bomber()
	p.map_origin = _cur_origin
	var eq := {}
	if id == 0:
		eq = {
			"hat": Session.equipped_hat,
			"cloth": Session.equipped_cloth,
			"face": Session.equipped_face,
			"char_deco": Session.equipped_char_deco,
			"id_deco": Session.equipped_id_deco,
			"afterimage_style": Session.equipped_afterimage_style,
			"afterimage_speed_boost": Session.equipped_afterimage_speed_boost,
		}
	elif not slot_eq.is_empty():
		eq = {
			"hat": str(slot_eq.get("hat", "")),
			"cloth": str(slot_eq.get("cloth", "")),
			"face": str(slot_eq.get("face", "")),
			"char_deco": str(slot_eq.get("char_deco", "")),
			"id_deco": str(slot_eq.get("id_deco", "")),
			"afterimage_style": int(slot_eq.get("afterimage_style", 255)),
			"afterimage_speed_boost": bool(slot_eq.get("afterimage_speed_boost", false)),
		}
	p.setup(id, p_name, char_code, grid_pos.x, grid_pos.y, team_color, is_bot, bomb_skin, initial_mount, {}, eq)
	if id == 0 and not is_bot:
		Session.get_inventory_man().apply_to_bomber_item_box(p.item_box)
	p.bomb_requested.connect(_on_bomber_bomb_requested)
	p.tank_shot.connect(_on_bomber_tank_shot)
	p.died.connect(_on_bomber_died)
	p.tile33_lookup_cb = get_tile33_type
	p.tile33_bounce.connect(_on_bomber_tile33_bounce)
	add_child(p)
	return p

func _on_bomber_tile33_bounce(_p: CGOBomber, hit_cell: Vector2i, act: String, sfx_id: int) -> void:
	# From 0x44D47D (redirect -> CGOSnowDustEffect 0x585D54 + SFX 523; SnowBoom -> sub_7322B5 + SFX 521)
	if act == "redirect":
		_spawn_snow_dust_effect(hit_cell)
		if sfx_id >= 0:
			AudioManager.play_sfx_id(sfx_id)
	elif act == "explode":
		_on_tile_explode_requested(hit_cell.x, hit_cell.y)
		if sfx_id >= 0:
			AudioManager.play_sfx_id(sfx_id)

func _spawn_snow_dust_effect(cell: Vector2i) -> void:
	# Exact CGOSnowDustEffect::Init (0x585D54): Effect/SnowDust one-shot at cell anchor
	var f0 := SpriteDB.get_frame(CTileInfo.TILE33_SNOW_DUST_SPRITE, 0)
	if f0.is_empty():
		return
	var frames: Array[Dictionary] = [f0]
	for fi in range(1, 24):
		var fr := SpriteDB.get_frame(CTileInfo.TILE33_SNOW_DUST_SPRITE, fi)
		if fr.is_empty():
			break
		frames.append(fr)
	var fx := Sprite2D.new()
	fx.name = "SnowDustEffect"
	fx.centered = false
	fx.position = get_cell_anchor(cell.x, cell.y)
	fx.z_index = CGameObject.calc_row_z(cell.y, CGameObject.Z_SUB_FLAME + 1)
	fx.texture = f0.texture
	fx.offset = f0.offset
	add_child(fx)
	var tw := create_tween()
	for fi in range(1, frames.size()):
		var fr: Dictionary = frames[fi]
		tw.tween_interval(0.03)
		tw.tween_callback(func() -> void:
			if is_instance_valid(fx):
				fx.texture = fr.texture
				fx.offset = fr.offset
		)
	tw.tween_interval(0.03)
	tw.tween_callback(func() -> void:
		if is_instance_valid(fx):
			fx.queue_free()
	)

func _on_bomber_died(p: CGOBomber) -> void:
	# From CItemMan::CollectDeathDropItems (0x89C7B1) -> CPlayMap::DropItemFromBomber (0x71FC77)
	if p == null:
		return
	if bool(p.get_meta("is_event_npc", false)):
		# Exact 0x70AF9C (Item/AIBattleEventReward) + 0x5898BB (Item/AIBattleE_RewardEffect) + SFX 197 (Ui_AIBattleReward) + 0x782EC3
		spawn_floating_item(p.cell, "Item/AIBattleEventReward", 10, p.position, -1, false)
		_spawn_ai_start_effect(p, "Item/AIBattleE_RewardEffect")
		AudioManager.play_sfx("Ui_AIBattleReward")
		for pl in _players:
			if is_instance_valid(pl) and pl != p and bool(pl.get_meta("avoid_stalker_invincible", false)):
				pl.set_meta("avoid_stalker_invincible", false)
				pl.set_meta("ai_goal", "")
		if bool(p.get_meta("instant_win_on_kill", false)) and not _match_over and embedded:
			_start_victory_loot_window("win")
	if _game_item_man == null:
		return
	var drop_pct: int = get_active_component().get_death_drop_pct()
	var drop_uids: Array[int] = _game_item_man.collect_death_drop_uids(p.player_id, drop_pct)
	_drop_uids_near_bomber(p, drop_uids)

func _drop_uids_near_bomber(p: CGOBomber, drop_uids: Array[int]) -> void:
	if p == null or _game_item_man == null or drop_uids.is_empty():
		return
	var open_cells: Array[Vector2i] = []
	for radius in range(1, 4):
		for dy in range(-radius, radius + 1):
			for dx in range(-radius, radius + 1):
				if abs(dx) != radius and abs(dy) != radius:
					continue
				var c := Vector2i(p.cell.x + dx, p.cell.y + dy)
				if c.x < 0 or c.x >= _cols or c.y < 0 or c.y >= _rows:
					continue
				if get_tile_kind(c.x, c.y) != 0:
					continue
				if _game_item_man.get_grid_item(c) != null:
					continue
				open_cells.append(c)
	for idx in range(mini(drop_uids.size(), open_cells.size())):
		var uid: int = drop_uids[idx]
		var attr_id: int = int(_game_item_man.runtime_slots[uid].attr_id)
		var info: Dictionary = CItemAttrClass.get_item_by_id(attr_id)
		var code: String = str(info.get("code", info.get("name", "")))
		if code == "":
			continue
		spawn_floating_item(open_cells[idx], code, 10, p.position, -1, false, uid)

func _update_player_visuals(p: Variant) -> void:
	if p is CGOBomber:
		p._update_visuals()

# -------------------------------------------------------------------------
# CORNER SLIDING & PLAYER MOVEMENT
# -------------------------------------------------------------------------

func _move_player(p: CGOBomber, move_dir: Vector2, delta: float) -> void:
	if not p.alive or _match_over:
		if not p.alive and p.action != "die":
			p.action = "die"
			p._update_visuals()
		elif p.alive and p.action != "hurrah":
			p.action = "hurrah"
			p._update_visuals()
		return

	if move_dir != Vector2.ZERO and p.can_kick_bomb():
		_check_bomb_kick(p, move_dir)
	if move_dir != Vector2.ZERO and not p.can_pass_box():
		_try_push_movable_box(p, move_dir, delta)
	else:
		_box_push_hold.erase(p.player_id)

	var g_here: Variant = _ground_tiles.get(p.cell, null)
	var is_rail_or_race: bool = g_here is CTileInfoClass and (g_here as CTileInfoClass).is_rail_or_race_ground
	p.on_rail_or_race_ground = is_rail_or_race
	p.on_special_ground = _rail_ground_cells.has(p.cell) or is_rail_or_race
	p.move(move_dir, delta, _can_player_fit, _move_bomber_step)
	_apply_conveyor_push(p, delta, move_dir)
	_clamp_2p_viewport_leash(p)
	_check_ground_trap(p, move_dir)
	_update_player_bush_state(p, move_dir)
	_check_item_pickup(p)
	_check_bubble_touch(p)

func _clamp_2p_viewport_leash(p: CGOBomber) -> void:
	if not Session.is_2p or (_cols <= 15 and _rows <= 13):
		return
	if _players.size() < 2 or not is_instance_valid(_players[0]) or not is_instance_valid(_players[1]):
		return
	if not _players[0].alive or not _players[1].alive:
		return
	if p != _players[0] and p != _players[1]:
		return
	var pos := p.position
	if _cols > 15:
		pos.x = clampf(pos.x, _cur_origin.x + _camera_scroll.x, _cur_origin.x + _camera_scroll.x + 560.0)
	if _rows > 13:
		pos.y = clampf(pos.y, _cur_origin.y + _camera_scroll.y + 39.0, _cur_origin.y + _camera_scroll.y + 519.0)
	if pos != p.position:
		p.position = pos
		var nc := clampi(int(round((pos.x - _cur_origin.x) / float(CELL))), 0, _cols - 1)
		var nr := clampi(int(round((pos.y - _cur_origin.y - 39.0) / float(CELL))), 0, _rows - 1)
		p.cell = Vector2i(nc, nr)

func _try_use_spring_for(p: CGOBomber) -> int:
	# From CA.exe sub_59A458 + sub_5CA183 (no_spring) + sub_72C18E (wall/box/special_ground/bomb) + sub_5C1027/sub_5C0EE2 + sub_72906D (2P leash)
	var ot_d: int = CGOBomber.bomber_dir_to_ot_dir(p.dir)
	var is_no_spring_cb := func(gp: Vector2i) -> bool:
		if _no_spring_cells.has(gp):
			return true
		var t_obj: Variant = _tiles.get(gp, null)
		if t_obj != null and t_obj.tile_info != null and bool(t_obj.tile_info.no_spring):
			return true
		var p_obj: Variant = _passable_tiles.get(gp, null)
		if p_obj is CGOTilePassableClass and p_obj.tile_info != null and bool(p_obj.tile_info.no_spring):
			return true
		return false
	var can_exit_start_cb := func(gp: Vector2i, exit_ot_dir: int) -> bool:
		var p_obj: Variant = _passable_tiles.get(gp, null)
		if p_obj is CGOTilePassableClass:
			return (p_obj as CGOTilePassableClass).is_player_passable_from_dir(exit_ot_dir)
		return true
	var is_blocked_cb := func(gp: Vector2i) -> bool:
		if get_tile_kind(gp.x, gp.y) in [1, 2]:
			return true
		var g_info: Variant = _ground_tiles.get(gp, null)
		if g_info is CTileInfoClass and g_info.is_special_ground:
			return true
		if _map_action_bomb != null and _map_action_bomb.has_bomb_at(gp.x, gp.y):
			return true
		for mon in _monsters: # sub_729826 (0x9C5C78): blocking alive NPC/monster (full multi-cell boss footprint)
			if not is_instance_valid(mon) or not bool(mon.get("alive")):
				continue
			if mon is CGOBossMonClass:
				if (mon as CGOBossMonClass).occupies_cell(gp):
					return true
			elif mon.get("cell") == gp:
				return true
		var p_obj: Variant = _passable_tiles.get(gp, null)
		if p_obj is CGOTilePassableClass and not (p_obj as CGOTilePassableClass).is_player_passable_from_dir((ot_d + 2) % 4):
			return true
		return false
	var can_land_cb := func(target_gp: Vector2i) -> bool:
		if not Session.is_2p or (_cols <= 15 and _rows <= 13):
			return true
		if _players.size() < 2 or not is_instance_valid(_players[0]) or not is_instance_valid(_players[1]):
			return true
		if not _players[0].alive or not _players[1].alive:
			return true
		if p != _players[0] and p != _players[1]:
			return true
		var other: CGOBomber = _players[1] if p == _players[0] else _players[0]
		var tx: float = _cur_origin.x + float(target_gp.x * CELL)
		var ty: float = _cur_origin.y + float(target_gp.y * CELL + 39)
		if _cols > 15 and absf(tx - other.position.x) > 560.0:
			return false
		if _rows > 13 and absf(ty - other.position.y) > 480.0:
			return false
		return true
	return p.try_use_spring(is_blocked_cb, _cols, _rows, is_no_spring_cb, can_exit_start_cb, can_land_cb)

func _apply_conveyor_push(p: CGOBomber, delta: float, move_dir := Vector2.ZERO) -> void:
	# From sub_5BFA43 (CGOTileGround::ApplyConveyor): b[12] px/tick, center-pull b[16], push-out b[20]
	if p.can_pass_box() or p.in_bubble:
		return
	var g_info: Variant = _ground_tiles.get(p.cell, null)
	if not (g_info is CTileInfoClass) or not g_info.is_conveyor:
		return
	# From sub_593737 -> sub_5BFA0A: face & animate along conveyor visual dir when no manual input
	if move_dir == Vector2.ZERO and (p.action == "idle" or p.action == "blink" or p.action == "walk"):
		var vis_dir: int = CGOTileGroundClass.get_conveyor_visual_dir(
			g_info.conveyor_speed_px_per_tick, g_info.conveyor_in_mask, g_info.conveyor_out_dir
		)
		if vis_dir >= 0 and vis_dir < 4:
			const CONV_TO_BOMBER_DIR: Array[int] = [2, 1, 3, 0] # 0=L->2, 1=U->1, 2=R->3, 3=D->0
			p.dir = CONV_TO_BOMBER_DIR[vis_dir]
			p.action = "walk"
			p.idle_ticks = 0
	var tile_anchor: Vector2 = get_cell_anchor(p.cell.x, p.cell.y)
	var step: Vector2 = CGOTileGroundClass.compute_conveyor_step(
		p.position, tile_anchor, g_info.conveyor_speed_px_per_tick, g_info.conveyor_in_mask, g_info.conveyor_out_dir, delta
	)
	if step == Vector2.ZERO:
		return
	var next_pos: Vector2 = p.position + step
	if _can_player_fit(next_pos, p.player_id):
		p.position = next_pos
		p._update_grid_cell()

func place_ground_trap(gp: Vector2i, trap_type: int, owner_id: int = -1) -> bool:
	# Delegated to CGameItemMan (0x5BFE98 / 0x59AA2B)
	var placed: bool = _game_item_man.place_ground_trap(
		gp, trap_type, owner_id, _cols, _rows, get_tile_kind(gp.x, gp.y),
		_ground_tiles.get(gp, null), _cur_origin, self, get_cell_anchor(gp.x, gp.y), SpriteDB
	)
	if placed:
		match trap_type:
			CGOTileGroundClass.TRAP_BANANA: AudioManager.play_sfx("Itm_PutBanana")
			CGOTileGroundClass.TRAP_BOND: AudioManager.play_sfx("Itm_PutBond")
			_: AudioManager.play_sfx("Itm_PutTrap")
	return placed

func _check_ground_trap(p: CGOBomber, move_dir: Vector2) -> void:
	# Delegated to CGameItemMan (0x59C2B2 -> 0x89B145 -> 0x89B623 -> 0x593737)
	var triggered: int = _game_item_man.check_bomber_ground_trap(
		p, move_dir, _ground_tiles.get(p.cell, null), _can_player_fit,
		get_cell_anchor(p.cell.x, p.cell.y), _destroy_player_mount
	)
	match triggered:
		CGOTileGroundClass.TRAP_BANANA: AudioManager.play_sfx("Itm_UseBanana")
		CGOTileGroundClass.TRAP_BOND: AudioManager.play_sfx("Itm_UseBond")
		CGOTileGroundClass.TRAP_MINE: AudioManager.play_sfx("Itm_UseTrap")

func _update_player_bush_state(p: CGOBomber, move_dir: Vector2) -> void:
	# From sub_59F04D / sub_59F107: conceal bomber if either logical cell (v7) or foot-anchor cell (v6, sub_59C48A) is a concealing passable tile
	var foot_cell: Vector2i = p.get_foot_cell()
	var is_flying: bool = p.mount != null and bool(p.mount.get("is_flying", false))
	var on_concealing: bool = is_tile_concealing(p.cell.x, p.cell.y) or (foot_cell != p.cell and is_tile_concealing(foot_cell.x, foot_cell.y))
	var concealed: bool = on_concealing and not p.in_bubble and not is_flying
	# Shake passable tile on EVERY new passable cell entry (including bush-to-bush, ca.exe.c:343302 -> sub_5C1175)
	var cur_pass_cell := Vector2i(-1, -1)
	if not is_flying:
		if _passable_tiles.has(p.cell):
			cur_pass_cell = p.cell
		elif foot_cell != p.cell and _passable_tiles.has(foot_cell):
			cur_pass_cell = foot_cell
	var last_pass: Vector2i = _player_last_passable_cell.get(p.player_id, Vector2i(-1, -1))
	if cur_pass_cell != last_pass:
		_player_last_passable_cell[p.player_id] = cur_pass_cell
		if cur_pass_cell != Vector2i(-1, -1):
			shake_passable(cur_pass_cell, absf(move_dir.x) >= absf(move_dir.y))
	if p.in_bush != concealed:
		p.in_bush = concealed
		p._update_visuals()

func _try_push_movable_box(p: CGOBomber, move_dir: Vector2, delta: float) -> void:
	# From sub_730EF4: require short hold (0.15s = 5 ticks) against adjacent CGOTileMoveAbleBox before pushing
	var push_dir := Vector2i(1 if move_dir.x > 0 else -1, 0) if absf(move_dir.x) > absf(move_dir.y) else Vector2i(0, 1 if move_dir.y > 0 else -1)
	var box_cell: Vector2i = p.cell + push_dir
	if not (_tiles.get(box_cell, null) is CGOTileMoveAbleBoxClass):
		_box_push_hold.erase(p.player_id)
		return
	var box_anchor := get_cell_anchor(box_cell.x, box_cell.y)
	if p.position.distance_to(box_anchor) > 42.0:
		_box_push_hold.erase(p.player_id)
		return
	var st: Dictionary = _box_push_hold.get(p.player_id, {})
	if st.get("cell", Vector2i(-1, -1)) == box_cell and st.get("dir", Vector2i.ZERO) == push_dir:
		st["elapsed"] = float(st.get("elapsed", 0.0)) + delta
	else:
		st = {"cell": box_cell, "dir": push_dir, "elapsed": delta}
	_box_push_hold[p.player_id] = st
	if float(st["elapsed"]) >= 0.15:
		_box_push_hold.erase(p.player_id)
		push_movable_box(box_cell, box_cell + push_dir)

func _check_bomb_kick(p: CGOBomber, move_dir: Vector2) -> void:
	if _map_action_bomb == null:
		return
	var kick_dir_v: Vector2i
	if absf(move_dir.x) > absf(move_dir.y):
		kick_dir_v = Vector2i(1 if move_dir.x > 0 else -1, 0)
	else:
		kick_dir_v = Vector2i(0, 1 if move_dir.y > 0 else -1)

	var check_cell := p.cell + kick_dir_v
	if not _map_action_bomb.has_bomb_at(check_cell.x, check_cell.y):
		return

	var b: Node2D = _map_action_bomb.get_bomb_at(check_cell.x, check_cell.y)
	if b == null or b.get("bomb_state") != CGOBomb.State.IDLE:
		return

	var b_anchor := get_cell_anchor(check_cell.x, check_cell.y)
	if p.position.distance_to(b_anchor) > 38.0:
		return

	var target_cell: Vector2i = _map_action_bomb.trace_kick_target(check_cell.x, check_cell.y, kick_dir_v)
	if target_cell == check_cell:
		# From sub_702DE4 @ 0x702e9f: kicking bomb into adjacent spike face triggers 300ms rapid fuse
		if has_spike_for_dir(check_cell + kick_dir_v, _vec_to_dir_idx(kick_dir_v)):
			b.countdown = minf(float(b.get("countdown")), 0.3)
			p.trigger_throw_anim()
			AudioManager.play_sfx("Cha_KickBomb")
		return

	b.start_slide(kick_dir_v, target_cell)
	p.trigger_throw_anim()
	AudioManager.play_sfx("Cha_KickBomb")

func _check_item_pickup(p: CGOBomber) -> void:
	if not p.alive or p.in_bubble or p.spring_ticks > 0 or not p.can_eat_item():
		return
	var i := _floating_items.size() - 1
	while i >= 0:
		var it: Dictionary = _floating_items[i]
		if it.grid_pos == p.cell:
			var go_item: Variant = it.get("go_item", null)
			if is_instance_valid(go_item) and not go_item.is_pickupable():
				i -= 1
				continue # CGOItem::IsPickupable guard (0x5B589E): still popping out or flying
			var code: String = str(it.item_code)
			if is_instance_valid(go_item):
				_game_item_man.on_eat_item(int(go_item.item_uid), int(go_item.attr_id), p, code)
				_game_item_man.remove_grid_item(it.grid_pos, false)
				if _game_item_man.last_sfx_id >= 0:
					AudioManager.play_sfx_id(_game_item_man.last_sfx_id)
				if _game_item_man.last_green_devil_drop_uid >= 0:
					var drop_uid: int = _game_item_man.last_green_devil_drop_uid
					var dropped_attr: int = int(_game_item_man.runtime_slots[drop_uid].attr_id)
					CGameItemManClass.revert_dropped_stat(dropped_attr, p)
					_drop_uids_near_bomber(p, [drop_uid])
			else:
				p.apply_item(code)
			AudioManager.play_sfx("Itm_ItemEaten")
			if is_instance_valid(it.sprite):
				(it.sprite as Sprite2D).queue_free()
			if is_instance_valid(it.shadow):
				(it.shadow as Sprite2D).queue_free()
			_floating_items.remove_at(i)
		i -= 1

func _check_bubble_touch(p: CGOBomber) -> void:
	if not p.alive:
		return
	for other: CGOBomber in _players:
		if other.player_id == p.player_id or not other.alive or not other.in_bubble:
			continue
		if not other.can_pop_or_rescue():
			continue # 16-tick grace period (sub_4F3D22)
		if other.cell == p.cell or p.get_center().distance_to(other.get_center()) < 26.0:
			if (Session.is_2p and p.player_id == 0 and other.player_id == 1) or p.team_id == other.team_id:
				other.rescue()
				other.cheer()
				AudioManager.play_sfx("Cha_BomberRelease_SnowBall")
			else:
				if not get_active_component().on_player_popped(other):
					other.pop_kill()
					AudioManager.play_sfx("Cha_BomberDie_SnowBall")


# -------------------------------------------------------------------------
# BOMBS & FLAMES
# -------------------------------------------------------------------------

func _place_bomb(p: CGOBomber) -> void:
	if not p.alive or p.in_bubble or _match_over:
		return
	if p.active_bombs >= p.get_effective_bomb_capacity():
		return
	if _map_action_bomb == null:
		return

	var place_cell := p.get_bomb_placement_cell()
	if place_cell.x < 0 or place_cell.x >= _cols or place_cell.y < 0 or place_cell.y >= _rows:
		return
	if get_tile_kind(place_cell.x, place_cell.y) in [1, 2]:
		return # From sub_5B1D7B / sub_59A895 / sub_6E3E58: sub_72C18E(..., 1, 0) blocks bombs on boxes/walls
	var skin: String = p.bomb_skin

	if p.m_fAbTank:
		# Tank shoots bomb along the lane (sub_4E5022 & sub_442542)
		p.trigger_tank_shoot_anim()
		var dir_v := Vector2i(int(CGOBomber.DIR_VECTORS[p.dir].x), int(CGOBomber.DIR_VECTORS[p.dir].y))
		var target_cell: Vector2i = _map_action_bomb.trace_tank_shot_target(place_cell.x, place_cell.y, dir_v)
		if target_cell != place_cell:
			var b: Node2D = _map_action_bomb.place_bomb(place_cell.x, place_cell.y, p.get_effective_bomb_power(), p.player_id, skin)
			if b != null:
				p.active_bombs += 1
				b.exploded.connect(func(_b: Node2D) -> void:
					p.active_bombs = maxi(p.active_bombs - 1, 0)
				)
				b.start_tank_shot(target_cell.x, target_cell.y)
			return
		elif not _map_action_bomb.has_bomb_at(place_cell.x, place_cell.y):
			var b: Node2D = _map_action_bomb.place_bomb(place_cell.x, place_cell.y, p.get_effective_bomb_power(), p.player_id, skin)
			if b != null:
				p.active_bombs += 1
				b.exploded.connect(func(_b: Node2D) -> void:
					p.active_bombs = maxi(p.active_bombs - 1, 0)
				)
			return
		return

	if _map_action_bomb.has_bomb_at(place_cell.x, place_cell.y):
		if p.can_punch_bomb():
			if p.has_method("can_trigger_multi_bomb") and not p.call("can_trigger_multi_bomb"):
				return
			var dir_v := Vector2i(int(CGOBomber.DIR_VECTORS[p.dir].x), int(CGOBomber.DIR_VECTORS[p.dir].y))
			var b: Node2D = _map_action_bomb.get_bomb_at(place_cell.x, place_cell.y)
			if b != null and b.get("bomb_state") == CGOBomb.State.IDLE:
				var target_cell: Vector2i = _map_action_bomb.trace_throw_target(place_cell.x, place_cell.y, dir_v)
				_map_action_bomb._active_bombs.erase(place_cell)
				b.start_throw(target_cell.x, target_cell.y, dir_v)
				p.trigger_throw_anim()
				if p.has_method("record_multi_bomb_tick"):
					p.call("record_multi_bomb_tick")
				AudioManager.play_sfx("Cha_ThrowBomb")
		return

	var b: Node2D = _map_action_bomb.place_bomb(place_cell.x, place_cell.y, p.get_effective_bomb_power(), p.player_id, skin)
	if b != null:
		p.active_bombs += 1
		b.exploded.connect(func(_b: Node2D) -> void:
			p.active_bombs = maxi(p.active_bombs - 1, 0)
		)

func _on_bomber_bomb_requested(player: CGOBomber, _col: int, _row: int) -> void:
	_place_bomb(player)

func _on_bomber_tank_shot(_start_pos: Vector2, _d: Vector2, owner_id: int) -> void:
	for p: CGOBomber in _players:
		if p.player_id == owner_id:
			_place_bomb(p)
			break

func _vec_to_dir_idx(v: Vector2i) -> int:
	if v.x < 0: return 0
	if v.y < 0: return 1
	if v.x > 0: return 2
	if v.y > 0: return 3
	return -1

func has_spike_for_dir(at_cell: Vector2i, dir_idx: int) -> bool:
	# From sub_7299A8 (CPlayMap::HasSpikeForDir) & sub_729A24 (PinGround01 @ 0x71F913 -> 0x72975F -> 0x58F806)
	if dir_idx == -1:
		var g_info: Variant = _ground_tiles.get(at_cell, null)
		if g_info is CTileInfoClass and (g_info as CTileInfoClass).is_pin_ground:
			return true
	var p_tile: Variant = _passable_tiles.get(at_cell, null)
	if p_tile is CGOTilePassableClass and (p_tile as CGOTilePassableClass).detonates_bomb_on_touch():
		return dir_idx == -1
	var tile: Variant = _tiles.get(at_cell, null)
	if tile is CGOTileFixedBoxClass or tile is CGOTileMoveAbleBoxClass:
		if tile.tile_active and not tile.is_broken:
			return CTileInfoClass.has_spike_for_dir(int(tile.spike_dir_mask), dir_idx)
	elif tile is CGOTileStaticClass:
		var smask: int = (tile as CGOTileStaticClass).get_spike_dir_mask()
		if tile.tile_active and smask != 0:
			return CTileInfoClass.has_spike_for_dir(smask, dir_idx)
	return false

func _on_map_action_bomb_placed(bomb: Node2D) -> void:
	if bomb == null:
		return
	bomb.cell_changed.connect(func(old_c: Vector2i, new_c: Vector2i) -> void:
		if _passable_tiles.has(new_c):
			shake_passable(new_c, new_c.x != old_c.x)
		_sync_box_concealment(old_c)
		_sync_box_concealment(new_c)
		_check_pin_tile_detonate(bomb, new_c)
	)
	if bomb.has_signal("slide_stopped"):
		bomb.slide_stopped.connect(func(b: Node2D, stop_cell: Vector2i, s_dir: Vector2i) -> void:
			# From sub_5BE35F @ 0x5be498: sliding bomb stopping against a spike face detonates
			if is_instance_valid(b) and has_spike_for_dir(stop_cell + s_dir, _vec_to_dir_idx(s_dir)):
				if b.has_method("explode"):
					b.call_deferred("explode")
		)
	if _passable_tiles.has(bomb.cell):
		shake_passable(bomb.cell, true)
	_sync_box_concealment(bomb.cell)
	_check_pin_tile_detonate(bomb, bomb.cell)

func _check_pin_tile_detonate(bomb: Node2D, at_cell: Vector2i) -> void:
	# PinTile01 / omni-spike (b[18] != 0 or mask & 0x10 @ sub_58F806) OR Pushpin ground trap (type 11 param 4)
	if not is_instance_valid(bomb):
		return
	var pin_hit: bool = has_spike_for_dir(at_cell, -1)
	if not pin_hit and _game_item_man.ground_traps.has(at_cell):
		var trap_entry: Dictionary = _game_item_man.ground_traps[at_cell]
		var g_tile: Variant = trap_entry.get("tile", null)
		if g_tile != null and int(g_tile.trap_type) == CGOTileGroundClass.TRAP_PUSHPIN:
			pin_hit = true
			g_tile.clear_ground_trap()
			var sp: Variant = trap_entry.get("sprite", null)
			if is_instance_valid(sp):
				(sp as Node).queue_free()
			g_tile.free()
			_game_item_man.ground_traps.erase(at_cell)
	if not pin_hit:
		# CA.exe sub_58F806 -> sub_729009 -> sub_71C8AD -> sub_5B90E6 case 8 (CollisionAttr.bomb)
		var b_owner: int = int(bomb.get("owner_id")) if bomb.get("owner_id") != null else 0
		for mon in _monsters:
			if is_instance_valid(mon) and mon is CGOBossMonClass and (mon as CGOBossMonClass).intersects_bomb_cell(at_cell, b_owner):
				pin_hit = true
				if bomb is CGOBomb and (bomb as CGOBomb).bomb_state == CGOBomb.State.SLIDING:
					(bomb as CGOBomb).bomb_state = CGOBomb.State.IDLE
				break
	if pin_hit:
		if bomb.has_method("explode"):
			bomb.call_deferred("explode")

func _on_map_action_bomb_exploded(_center: Vector2i, blast_cells: Array[Vector2i]) -> void:
	for cell in blast_cells:
		if _passable_tiles.has(cell):
			break_box(cell) # Burn passable bushes with b[24] == 0 (sub_70F346)
		_destroy_floating_item_at(cell)
		for mon in _monsters:
			if is_instance_valid(mon) and mon.get("alive"):
				mon.hit_by_flame(cell)
	_check_players_hit_flames(blast_cells)

func _create_flame_at(cell: Vector2i) -> void:
	if _map_action_bomb != null:
		_map_action_bomb._spawn_explosion_segment(cell.x, cell.y)
	_check_players_hit_flames([cell])

func _destroy_floating_item_at(cell: Vector2i) -> void:
	_game_item_man.remove_grid_item(cell, true)
	var i := _floating_items.size() - 1
	while i >= 0:
		var it: Dictionary = _floating_items[i]
		if it.grid_pos == cell:
			if is_instance_valid(it.sprite):
				(it.sprite as Sprite2D).queue_free()
			if is_instance_valid(it.shadow):
				(it.shadow as Sprite2D).queue_free()
			_floating_items.remove_at(i)
		i -= 1

func _check_players_hit_flames(cells: Array[Vector2i]) -> void:
	for p: CGOBomber in _players:
		if not p.alive or not p.can_be_hit_by_flame() or bool(p.get_meta("avoid_stalker_invincible", false)):
			continue
		var hb: Rect2 = p.get_flame_hitbox()
		var total_overlap_area: float = 0.0
		for cell in cells:
			var flame_rect := Rect2(_cur_origin + Vector2(cell.x * CELL, cell.y * CELL), Vector2(CELL, CELL))
			var inter := hb.intersection(flame_rect)
			if inter.size.x > 0.0 and inter.size.y > 0.0:
				total_overlap_area += inter.size.x * inter.size.y
		# CA.exe sub_4EDB76: requires total overlap area >= 2/3 of 32x15 hitbox (320 px^2 out of 480 px^2)
		if total_overlap_area >= 320.0:
			if p.mount != null:
				_destroy_player_mount(p)
			elif not get_active_component().on_player_hit_by_flame(p):
				p.trap_in_bubble()

func _check_player_hit_flame(cell: Vector2i) -> void:
	_check_players_hit_flames([cell])

# -------------------------------------------------------------------------
# BOT AI & TACTICAL DECISION ENGINE
# -------------------------------------------------------------------------

func get_danger_map() -> Dictionary:
	var danger: Dictionary = {}
	if _map_action_bomb == null:
		return danger

	# 1. Active flame / explosion segments
	for child in _map_action_bomb.get_children():
		if child is CGOExplosionClass:
			danger[child.cell] = true

	# 2. Active bombs and their cross blast rays
	for bomb_pos: Vector2i in _map_action_bomb._active_bombs:
		var bomb = _map_action_bomb._active_bombs[bomb_pos]
		var power: int = int(bomb.power) if "power" in bomb else 1
		danger[bomb_pos] = true

		for d: Vector2i in [Vector2i(0, 1), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(1, 0)]:
			for step in range(1, power + 1):
				var ray_cell: Vector2i = bomb_pos + d * step
				if ray_cell.x < 0 or ray_cell.x >= _cols or ray_cell.y < 0 or ray_cell.y >= _rows:
					break
				var kind := get_tile_kind(ray_cell.x, ray_cell.y)
				if kind == 1: # Hard wall blocks blast ray
					break
				danger[ray_cell] = true
				if kind == 2: # Soft destructible box is hit, but blocks further blast
					break

	return danger

func _find_safe_path(start: Vector2i, is_goal: Callable, is_traversable: Callable) -> Array[Vector2i]:
	if is_goal.call(start):
		return []

	var queue: Array[Vector2i] = [start]
	var visited: Dictionary = {start: true}
	var parent: Dictionary = {}
	var found_goal := Vector2i(-1, -1)

	var dirs: Array[Vector2i] = [Vector2i(0, 1), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(1, 0)]
	while not queue.is_empty():
		var cur: Vector2i = queue.pop_front()
		if is_goal.call(cur):
			found_goal = cur
			break
		for d in dirs:
			var nxt := cur + d
			if nxt.x < 0 or nxt.x >= _cols or nxt.y < 0 or nxt.y >= _rows:
				continue
			if visited.has(nxt):
				continue
			if not is_traversable.call(nxt):
				continue
			visited[nxt] = true
			parent[nxt] = cur
			queue.append(nxt)

	if found_goal == Vector2i(-1, -1):
		return []

	var path: Array[Vector2i] = []
	var trace := found_goal
	while trace != start:
		path.push_front(trace)
		trace = parent[trace]
	return path

func _can_safely_place_bomb(b: CGOBomber, current_danger: Dictionary) -> bool:
	if _map_action_bomb == null or _map_action_bomb.has_bomb_at(b.cell.x, b.cell.y):
		return false
	if b.active_bombs >= b.get_effective_bomb_capacity():
		return false

	var sim_danger := current_danger.duplicate()
	sim_danger[b.cell] = true
	var power: int = b.get_effective_bomb_power()
	for d: Vector2i in [Vector2i(0, 1), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(1, 0)]:
		for step in range(1, power + 1):
			var ray_cell: Vector2i = b.cell + d * step
			if ray_cell.x < 0 or ray_cell.x >= _cols or ray_cell.y < 0 or ray_cell.y >= _rows:
				break
			var k := get_tile_kind(ray_cell.x, ray_cell.y)
			if k == 1:
				break
			sim_danger[ray_cell] = true
			if k == 2:
				break

	# Check if an escape path to a tile NOT in sim_danger exists from b.cell
	var is_traversable := func(c: Vector2i) -> bool:
		if c == b.cell:
			return true
		return is_tile_walkable(c.x, c.y, b.player_id)

	var is_goal := func(c: Vector2i) -> bool:
		return not sim_danger.has(c) and is_tile_walkable(c.x, c.y, b.player_id)

	var esc := _find_safe_path(b.cell, is_goal, is_traversable)
	return not esc.is_empty() and esc.size() <= 5

func get_cell_anchor(col: int, row: int) -> Vector2:
	return _cur_origin + Vector2(float(col * CELL), float(row * CELL + 39))

func _direction_to_cell(pos: Vector2, target_cell: Vector2i) -> Vector2:
	var cur_col := int(round((pos.x - _cur_origin.x) / CELL))
	var cur_row := int(round((pos.y - _cur_origin.y - 39.0) / CELL))
	var anchor: Vector2 = get_cell_anchor(target_cell.x, target_cell.y)
	var diff: Vector2 = anchor - pos

	# Align on perpendicular axis only when significantly off-lane (> 10px); Corner Assist handles <= 10px without flipping walk anim
	if target_cell.x != cur_col and absf(diff.y) > 10.0:
		return Vector2(0.0, 1.0 if diff.y > 0 else -1.0)
	if target_cell.y != cur_row and absf(diff.x) > 10.0:
		return Vector2(1.0 if diff.x > 0 else -1.0, 0.0)

	if absf(diff.x) > absf(diff.y):
		if absf(diff.x) > 2.0:
			return Vector2(1.0 if diff.x > 0 else -1.0, 0.0)
		elif absf(diff.y) > 2.0:
			return Vector2(0.0, 1.0 if diff.y > 0 else -1.0)
	else:
		if absf(diff.y) > 2.0:
			return Vector2(0.0, 1.0 if diff.y > 0 else -1.0)
		elif absf(diff.x) > 2.0:
			return Vector2(1.0 if diff.x > 0 else -1.0, 0.0)
	return Vector2.ZERO

func _sync_ai_grid(for_bot: CGOBomber) -> void:
	if _ai_grid_sync_tick != _global_tick:
		_ai_grid_sync_tick = _global_tick
		if _ai_grid.cols != _cols or _ai_grid.rows != _rows:
			_ai_grid.resize(_cols, _rows)
			_ai_grid_bomb_sig = -1
		for gy in _rows:
			for gx in _cols:
				var gp := Vector2i(gx, gy)
				var k: int = get_tile_kind(gx, gy)
				var grid_k: int = CGridManClass.TILE_OPEN
				var pmask: int = 0xF
				if k == 1:
					grid_k = CGridManClass.TILE_STATIC
				elif k == 2:
					grid_k = CGridManClass.TILE_MOVABLE_BOX if (_tiles.get(gp, null) is CGOTileMoveAbleBoxClass) else CGridManClass.TILE_BOX
				elif k == 3 and _passable_tiles.has(gp):
					var pt: CGOTilePassableClass = _passable_tiles[gp]
					if pt.blocks_movement():
						grid_k = CGridManClass.TILE_STATIC
					else:
						pmask = 0
						for d_idx in range(4):
							if pt.is_player_passable_from_dir(d_idx):
								pmask |= (1 << d_idx)
				_ai_grid.set_tile(gp, grid_k)
				_ai_grid.set_passable_mask(gp, pmask)
				var g_info_ai: Variant = _ground_tiles.get(gp, null)
				_ai_grid.set_chain_ground_cell(gp, g_info_ai is CTileInfoClass and (g_info_ai as CTileInfoClass).is_chain_explode_ground)
		_ai_grid.clear_danger()
		var bomb_sig: int = 0
		var prev_gen: int = _ai_grid.bomb_gen
		if _map_action_bomb != null:
			var ab_dict: Dictionary = _map_action_bomb._active_bombs
			bomb_sig = ab_dict.size()
			for bc: Vector2i in ab_dict.keys():
				var b_node: Node2D = ab_dict[bc]
				if not is_instance_valid(b_node):
					continue
				var pwr: int = int(b_node.get("power")) if b_node.get("power") != null else 1
				var cd_val: Variant = b_node.get("countdown")
				var rem_t: int = maxi(1, int(ceil(float(cd_val) / TICK_SEC))) if cd_val != null else 100
				var elapsed_t: int = maxi(0, 100 - rem_t)
				var place_t: int = maxi(1, _global_tick - elapsed_t)
				_ai_grid.add_bomb(bc, pwr, place_t, 100)
				bomb_sig = bomb_sig * 31 + bc.x * 17 + bc.y * 7 + pwr
			for child in _map_action_bomb.get_children():
				if child is CGOExplosionClass:
					_ai_grid.set_flame(child.cell, _global_tick)
		if bomb_sig == _ai_grid_bomb_sig:
			_ai_grid.bomb_gen = prev_gen
		else:
			_ai_grid_bomb_sig = bomb_sig
		_ai_grid.items.clear()
		for it: Dictionary in _floating_items:
			_ai_grid.items.append({
				"cell": it.grid_pos,
				"item_type": int(it.get("item_type", 0)),
				"priority": int(it.get("item_type", 0)) in [1, 2, 3, 4],
			})
	_ai_grid.enemies.clear()
	_ai_grid.trapped_allies.clear()
	_ai_grid.player_cells.clear()
	for pl: CGOBomber in _players:
		if pl.player_id == for_bot.player_id or not pl.alive:
			continue
		_ai_grid.player_cells[pl.cell] = true
		if pl.team_id == for_bot.team_id:
			if pl.in_bubble:
				_ai_grid.trapped_allies.append(pl.cell)
		else:
			_ai_grid.enemies.append(pl.cell)

func _update_bot(b: CGOBomber, delta: float) -> void:
	if not b.alive or _match_over:
		return
	# CAIBattleComponent::Update (0x78499e): 76-tick (30ms) startup freeze runs from match tick 0 (in parallel with start_ticks=78)
	var start_wait: int = int(b.get_meta("ai_startup_ticks", 0))
	if start_wait > 0:
		if int(b.get_meta("ai_startup_last_tick", -1)) != _global_tick:
			b.set_meta("ai_startup_last_tick", _global_tick)
			b.set_meta("ai_startup_ticks", start_wait - 1)
		return
	if b.start_ticks > 0:
		return
	var ai_lv: int = int(b.get_meta("ai_level", 0))
	_sync_ai_grid(b)
	var ap: CAIPlayerClass = _bot_ai_players.get(b.player_id, null)
	if ap == null:
		ap = CAIPlayerClass.new(b.player_id, ai_lv, _ai_grid)
		_bot_ai_players[b.player_id] = ap
	var local_pos: Vector2 = b.position - _cur_origin
	# b.position is cell bottom-left anchor (col*40, row*40+39) -> center is (+20, -20)
	var center_px := Vector2(local_pos.x + 20.0, local_pos.y - 20.0)
	var hb := Rect2(center_px.x - 15.0, center_px.y - 15.0, 30.0, 30.0)
	_ai_ctx_buf["cell"] = b.cell
	_ai_ctx_buf["local_pos"] = center_px
	_ai_ctx_buf["hitbox"] = hb
	_ai_ctx_buf["alive"] = b.alive
	_ai_ctx_buf["bombs_placed"] = b.active_bombs
	_ai_ctx_buf["bombs_cap"] = b.get_effective_bomb_capacity()
	_ai_ctx_buf["bomb_power"] = b.get_effective_bomb_power()
	_ai_ctx_buf["in_bubble"] = b.in_bubble
	_ai_ctx_buf["is_shielded"] = b.shield_ticks > 0
	_ai_ctx_buf["is_springing"] = b.spring_ticks > 0
	_ai_ctx_buf["has_shield"] = b.item_box.find_slot_by_type(29) >= 0
	var sp_slot: int = b.item_box.find_slot_by_type(26)
	_ai_ctx_buf["spring_charges"] = b.item_box.get_slot_count(sp_slot) if sp_slot >= 0 else 0
	_ai_ctx_buf["has_needle"] = b.needle_count > 0
	_ai_ctx_buf["bubble_remaining_ticks"] = maxi(0, b.bubble_max_ticks - b.bubble_ticks)
	_ai_ctx_buf["grid"] = _ai_grid
	var eff_lv: int = 0 if ap.think.abilities_nerfed else ai_lv
	_ai_ctx_buf["ai_level"] = eff_lv
	_ai_ctx_buf["ability_flags"] = CComponentAddOnAIClass.get_level_abilities(eff_lv).get("flags", [])
	if str(b.get_meta("ai_goal", "")) == "avoid_stalker" and ap.get_active_goal_id() != 10: # GOAL_AVOID_STALKER (0x78B0B9)
		var stalker_c := Vector2i(7, 6)
		for pl: CGOBomber in _players:
			if pl.alive and bool(pl.get_meta("is_event_npc", false)):
				stalker_c = pl.cell
				break
		_ai_ctx_buf["stalker_cell"] = stalker_c
		ap.send_event(7, _ai_ctx_buf, _global_tick)

	var act: int = ap.update(_ai_ctx_buf, _global_tick)
	var active_comp: CComponentClass = get_component(game_mode_id)
	if active_comp is CAIBattleComponentClass:
		var ai_comp := active_comp as CAIBattleComponentClass
		if ai_comp.balancer.update_player(b.player_id, b.position, ap.get_active_goal_id(), b.in_bubble, _global_tick * 30):
			ap.send_event(3, _ai_ctx_buf, _global_tick)
	# Exact 0x792a57: ACTION_WAIT (0x2000) suppresses move, stop, bomb, and item
	if (act & CComponentAddOnAIClass.ACTION_WAIT) != 0:
		b.bot_dir = Vector2.ZERO
		if b.in_bubble:
			return
	else:
		if (act & CComponentAddOnAIClass.ACTION_ITEM) != 0:
			if ap.last_requested_item == "Item/Shield" and b.try_use_shield():
				_show_ai_say_bubble(b, CComponentAddOnAIClass.get_ai_say_line("use_shield"))
			elif ap.last_requested_item == "Item/ItemNiddle" and b.use_needle():
				_show_ai_say_bubble(b, CComponentAddOnAIClass.get_ai_say_line("use_needle"))
			elif ap.last_requested_item == "Item/Spring" and ap.last_requested_spring_dir >= 0:
				const CA_DIR_TO_BOMBER_DIR: Array[int] = [2, 1, 3, 0] # 0=L->2, 1=U->1, 2=R->3, 3=D->0
				b.dir = CA_DIR_TO_BOMBER_DIR[clampi(ap.last_requested_spring_dir, 0, 3)]
				if _try_use_spring_for(b) > 0:
					_show_ai_say_bubble(b, CComponentAddOnAIClass.get_ai_say_line("use_spring"))
		if b.in_bubble:
			return
		if (act & CComponentAddOnAIClass.ACTION_BOMB) != 0:
			var danger_map := get_danger_map()
			if _can_safely_place_bomb(b, danger_map):
				_place_bomb(b)
				_ai_grid_sync_tick = -1
		if (act & CComponentAddOnAIClass.ACTION_STOP) != 0:
			b.bot_dir = Vector2.ZERO
		else:
			var step_i := Vector2i.ZERO
			match (act & CComponentAddOnAIClass.ACTION_MOVE_MASK):
				1: step_i = Vector2i(-1, 0)
				2: step_i = Vector2i(0, -1)
				3: step_i = Vector2i(1, 0)
				4: step_i = Vector2i(0, 1)
			if step_i == Vector2i.ZERO:
				b.bot_dir = Vector2.ZERO
			else:
				# CAIGoalMove already applies 0x788924 3-tick pixel steering & 14x14 turn/stop arrival
				b.bot_dir = Vector2(float(step_i.x), float(step_i.y))

	# Boxed-in Lv 3..5 bot can leap out with Spring
	if b.bot_dir == Vector2.ZERO and _ai_grid.is_hitbox_in_danger(hb, _global_tick) and b.item_box.find_slot_by_type(26) >= 0:
		var sp_pct: int = CComponentAddOnAIClass.get_item_use_pct(ai_lv)
		if sp_pct > 0 and (sp_pct >= 100 or (randi() % 100) < sp_pct):
			if _try_use_spring_for(b) > 0:
				_show_ai_say_bubble(b, CComponentAddOnAIClass.get_ai_say_line("use_spring"))
				return

	# Bot tank / dart shooting (gated by CAIBattleAbility)
	b.ai_timer -= delta
	if b.ai_timer <= 0.0:
		var think_delay_t: int = CComponentAddOnAIClass.get_think_delay_ticks(ai_lv, _global_tick)
		var agg_pct: int = CComponentAddOnAIClass.get_aggression_pct(ai_lv)
		var item_pct: int = CComponentAddOnAIClass.get_item_use_pct(ai_lv)
		b.ai_timer = maxf(TICK_SEC, float(think_delay_t + 1) * TICK_SEC)
		if b.mount != null and b.mount.get("can_shoot", false) and (agg_pct >= 100 or (randi() % 100) < agg_pct):
			for target: CGOBomber in _players:
				if target.player_id != b.player_id and target.team_id != b.team_id and target.alive:
					var dx: int = int(target.cell.x) - int(b.cell.x)
					var dy: int = int(target.cell.y) - int(b.cell.y)
					if (dx == 0 and abs(dy) <= 5 and sign(dy) == (1 if b.dir == 0 else -1 if b.dir == 1 else 0)) or \
					   (dy == 0 and abs(dx) <= 5 and sign(dx) == (1 if b.dir == 3 else -1 if b.dir == 2 else 0)):
						b.shoot_tank()
						break
		if b.dart_count > 0 and item_pct > 0 and (item_pct >= 100 or (randi() % 100) < item_pct):
			for target: CGOBomber in _players:
				if target.player_id != b.player_id and target.team_id != b.team_id and target.alive:
					var dx: int = int(target.cell.x) - int(b.cell.x)
					var dy: int = int(target.cell.y) - int(b.cell.y)
					if (dx == 0 and abs(dy) <= 6) or (dy == 0 and abs(dx) <= 6):
						_fire_dart(b)
						break

	_move_player(b, b.bot_dir, delta)

func _update_timer_hud() -> void:
	if not embedded:
		return
	var parent := get_parent()
	if parent != null and parent.name == "PlayfieldClip":
		parent = parent.get_parent()
	if parent == null:
		return
	var secs := maxi(int(_match_seconds_left), 0)
	var mins := secs / 60
	var rem_s := secs % 60
	var digits := [mins / 10, mins % 10, rem_s / 10, rem_s % 10]
	var ids := ["TimerMinTens", "TimerMinOnes", "TimerSecTens", "TimerSecOnes"]
	var flash_on: bool = not _match_over and _stage_ctrl.get_remaining_ms() <= CGameStageControllerClass.HURRY_UP_FLASH_MS
	var timer_tint: Color = Color(1.0, 0.3, 0.3, 1.0) if (flash_on and ((_global_tick / 5) % 2) == 0) else Color.WHITE
	for i in 4:
		var node := parent.get_node_or_null(ids[i]) as TextureRect
		if node:
			var f := SpriteDB.get_frame("Game/Timer", digits[i])
			if not f.is_empty():
				node.texture = f.texture
			node.modulate = timer_tint
	_update_item_hud(parent)
	_update_player_portraits_hud(parent)

func _update_player_portraits_hud(parent: Node) -> void:
	for i in mini(_players.size(), 8):
		var pl: CGOBomber = _players[i]
		if not is_instance_valid(pl):
			continue
		var p_name := "HudPortrait%d" % i
		var tr := parent.get_node_or_null(p_name) as TextureRect
		if tr == null:
			tr = TextureRect.new()
			tr.name = p_name
			tr.position = Vector2(662, 110 + i * 42)
			tr.size = Vector2(36, 30)
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			parent.add_child(tr)
		var tex := SpriteDB.get_character_portrait(pl.char_prefix, not pl.alive)
		if tex != null:
			tr.texture = tex
		_update_portrait_cosmetics_hud(tr, pl)
		var n_name := "HudNick%d" % i
		var lbl := parent.get_node_or_null(n_name) as Label
		if lbl == null:
			lbl = Label.new()
			lbl.name = n_name
			lbl.position = Vector2(710, 114 + i * 42)
			lbl.size = Vector2(76, 22)
			lbl.add_theme_font_size_override("font_size", 11)
			lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			parent.add_child(lbl)
		lbl.text = pl.player_name
		lbl.modulate = Color(1, 1, 1, 1) if pl.alive else Color(0.55, 0.55, 0.55, 1)

func _update_item_hud(parent: Node) -> void:
	if _item_hud_slots.is_empty():
		const SLOT_POS: Array[Vector2] = [Vector2(663, 488), Vector2(729, 488)]
		for i in range(2):
			var icon := TextureRect.new()
			icon.position = SLOT_POS[i]
			icon.size = Vector2(40, 40)
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			icon.z_index = 20
			parent.add_child(icon)
			var lbl := Label.new()
			lbl.position = SLOT_POS[i] + Vector2(18, 26)
			lbl.size = Vector2(28, 16)
			lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			lbl.add_theme_font_size_override("font_size", 11)
			lbl.add_theme_color_override("font_color", Color(1.0, 1.0, 0.2))
			lbl.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0))
			lbl.add_theme_constant_override("outline_size", 3)
			lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			lbl.z_index = 21
			parent.add_child(lbl)
			_item_hud_slots.append({"icon": icon, "lbl": lbl, "sprite": "", "count": -1})
	for i in range(2):
		var slot: Dictionary = _item_hud_slots[i]
		var icon: TextureRect = slot.icon
		var lbl: Label = slot.lbl
		if not is_instance_valid(icon) or not is_instance_valid(lbl):
			continue
		var info: Dictionary = {}
		if i < _players.size() and (i == 0 or Session.is_2p):
			info = _players[i].get_quick_item_hud()
		var sp_name: String = str(info.get("sprite", ""))
		var cnt: int = int(info.get("count", 0))
		if sp_name == slot.sprite and cnt == slot.count:
			continue
		slot.sprite = sp_name
		slot.count = cnt
		if sp_name == "" or cnt <= 0:
			icon.visible = false
			lbl.visible = false
		else:
			var f := SpriteDB.get_frame(sp_name, 0)
			icon.texture = f.texture if not f.is_empty() else null
			icon.visible = icon.texture != null
			lbl.text = "x%d" % cnt
			lbl.visible = icon.visible
	if _personal_hud_slots.is_empty():
		for i in range(6):
			var base_pos := Vector2(246 + i * 40, 568)
			var p_icon := TextureRect.new()
			p_icon.position = base_pos
			p_icon.size = Vector2(28, 28)
			p_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			p_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			p_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			p_icon.z_index = 20
			parent.add_child(p_icon)
			var p_lbl := Label.new()
			p_lbl.position = base_pos + Vector2(10, 16)
			p_lbl.size = Vector2(22, 14)
			p_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			p_lbl.add_theme_font_size_override("font_size", 10)
			p_lbl.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0))
			p_lbl.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0))
			p_lbl.add_theme_constant_override("outline_size", 3)
			p_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			p_lbl.z_index = 21
			parent.add_child(p_lbl)
			_personal_hud_slots.append({"icon": p_icon, "lbl": p_lbl, "count": -1})
	var p1_slots: Array[Dictionary] = _players[0].get_inventory_slots() if _players.size() > 0 else []
	for i in range(mini(6, _personal_hud_slots.size())):
		var ps: Dictionary = _personal_hud_slots[i]
		var p_icon: TextureRect = ps.icon
		var p_lbl: Label = ps.lbl
		if not is_instance_valid(p_icon) or not is_instance_valid(p_lbl):
			continue
		var s_info: Dictionary = p1_slots[i] if i < p1_slots.size() else {}
		var cnt: int = int(s_info.get("count", 0))
		if cnt == ps.count:
			continue
		ps.count = cnt
		if cnt <= 0:
			p_icon.visible = false
			p_lbl.visible = false
		else:
			var f := SpriteDB.get_frame(str(s_info.get("sprite", "")), 0)
			p_icon.texture = f.texture if not f.is_empty() else null
			p_icon.visible = p_icon.texture != null
			p_lbl.text = "%d" % cnt
			p_lbl.visible = p_icon.visible

func _on_monster_stage_cleared(_win_team: int) -> void:
	open_rpg_entrances()
	_check_match_status()

func _update_portrait_cosmetics_hud(portrait_rect: TextureRect, pl: CGOBomber) -> void:
	# CA.exe CGOTAvatar::ComposeFrames (0x5C9741 @ 0x5c996d): AvatarDeco sheet _1, frame 41 (alive) / 43 (dead)
	var active_slots: Array[String] = pl.cosmetics.get_active_slots() if pl.cosmetics != null else []
	var frame_idx: int = 41 if pl.alive else 43
	var sig := "%d|%s|%s" % [frame_idx, ",".join(active_slots), pl.team_color.to_html()]
	if str(portrait_rect.get_meta("_deco_sig", "")) == sig:
		return
	portrait_rect.set_meta("_deco_sig", sig)
	var slot_idx := 0
	for s_path: String in active_slots:
		var df: Dictionary = SpriteDB.get_avatar_deco_frame(s_path, 1, frame_idx)
		for kind in [["Adj", "adjust_texture", pl.team_color], ["Sta", "static_texture", Color.WHITE]]:
			var node_name := "Deco%s%d" % [kind[0], slot_idx]
			var deco_tr := portrait_rect.get_node_or_null(node_name) as TextureRect
			var deco_tex: Texture2D = df.get(kind[1], null) if not df.is_empty() else null
			if deco_tex != null:
				if deco_tr == null:
					deco_tr = TextureRect.new()
					deco_tr.name = node_name
					deco_tr.set_anchors_preset(Control.PRESET_FULL_RECT)
					deco_tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
					deco_tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
					deco_tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
					portrait_rect.add_child(deco_tr)
				deco_tr.texture = deco_tex
				deco_tr.modulate = kind[2]
				deco_tr.visible = true
			elif deco_tr != null:
				deco_tr.visible = false
		slot_idx += 1
	for child in portrait_rect.get_children():
		if child is TextureRect and child.name.begins_with("Deco"):
			var idx_s: String = child.name.substr(7)
			if idx_s.is_valid_int() and int(idx_s) >= slot_idx:
				child.visible = false

func _start_victory_loot_window(action: String, next_stage: String = "") -> void:
	if _match_over or _loot_window_action != "":
		return
	_loot_window_action = action
	_loot_window_next_stage = next_stage
	_loot_window_timer = POST_KILL_LOOT_WINDOW_SEC

func _check_match_status() -> void:
	if _match_over or _loot_window_action != "" or not embedded or (_is_test_mode() and _monster_comp == null):
		return
	if is_instance_valid(_start_banner):
		return
	if _players.size() > 0 and _players[0].start_ticks > 0:
		return

	var local_team: int = int(_players[0].team_id) if _players.size() > 0 else 0
	var active_comp: CComponentClass = _monster_comp if _monster_comp != null else get_active_component()
	var outcome: Dictionary = _stage_ctrl.evaluate_match_end(active_comp, _players, local_team, false)
	if not bool(outcome.get("ended", false)):
		return

	var reason: String = str(outcome.get("reason", ""))
	if reason == "next_stage" and _monster_comp != null and _monster_comp.has_next_stage():
		_start_victory_loot_window("next_stage", _monster_comp.next_stage_code)
		return
	if reason == "stage_clear":
		_start_victory_loot_window("win")
		return

	var result: String = str(outcome.get("result", "draw"))
	if _monster_comp != null and result == "draw":
		result = "loss"
	_finish_match_with_result(result)

func _begin_next_stage_transition(next_code: String) -> void:
	# Mirrors CA.exe CStageClearComponent::OnStageClear (0x7560FB this[15]==0 -> CGOStageClearGlyph 0x5875BF / CGOStageChangeGlyph 0x586F9B)
	_match_over = true
	_pending_next_stage = next_code
	_stage_change_timer = 0.0
	if is_instance_valid(_result_banner):
		_result_banner.queue_free()
		_result_banner = null
	AudioManager.play_sfx("Ntc_Win")
	var banner := Node2D.new()
	banner.name = "StageClearBanner"
	banner.z_index = CGameObject.Z_HUD_BASE + 90
	var cur_code: String = str(_maps[_cur]) if _cur >= 0 and _cur < _maps.size() else initial_map
	var grp_id: int = _dyn_map_man.get_map_group_id(cur_code) if _dyn_map_man != null else 118
	var fx_ot_name: String = _dyn_map_man.get_stage_change_effect(grp_id) if _dyn_map_man != null else "Effect/StageChangeMonster"
	var fx_dir: String = "StageClear/" + fx_ot_name.get_file()
	var fx_frame := SpriteDB.get_frame(fx_dir, 0)
	if not fx_frame.is_empty():
		var sp := Sprite2D.new()
		sp.centered = false
		sp.texture = fx_frame.texture
		# Exact CA.exe sub_586F9B (0x58702B..0x587048): MonBig (249) at (146, 99), others at (79, 119)
		var base_pos := Vector2(146, 99) if grp_id == 249 else Vector2(79, 119)
		sp.position = base_pos - fx_frame.offset
		banner.add_child(sp)
	var st_idx: int = _monster_comp.stage_index if _monster_comp != null else 0
	var clear_glyph := CGOGlyphClass.create_stage_clear_glyph(st_idx)
	clear_glyph.position = Vector2.ZERO
	banner.add_child(clear_glyph)
	_result_banner = banner
	add_child(_result_banner)

func _finish_match_with_result(result: String) -> void:
	_match_over = true
	AuthService.record_match_result(Session.user_id, result)

	if is_instance_valid(_result_banner):
		_result_banner.queue_free()
		_result_banner = null

	if result == "win":
		AudioManager.play_sfx("Ntc_Win")
		_result_banner = CGOGlyphClass.create_win_glyph()
	elif result == "loss":
		AudioManager.play_sfx("Ntc_Lose")
		_result_banner = CGOGlyphClass.create_lose_glyph()
		for mon in _monsters:
			if is_instance_valid(mon) and mon is CGOBossMonClass:
				(mon as CGOBossMonClass).play_hurrah()
	else:
		AudioManager.play_sfx("Ntc_Draw")
		_result_banner = CGOGlyphClass.create_draw_glyph()
	if result != "loss":
		for mon in _monsters:
			if is_instance_valid(mon) and mon is CGOBossMonClass:
				(mon as CGOBossMonClass)._stop_move_loop()

	_result_banner.position = Vector2.ZERO
	add_child(_result_banner)

	# Exact sub_64DCB7: show AIBattle/Dlg_Result_StalkerTip when Stalker (1) or Santa (2) event triggered
	var ev_type: int = int(_ai_mid_match_event.get("event_type", 0))
	if bool(_ai_mid_match_event.get("triggered", false)) and ev_type in [1, 2]:
		_show_ai_result_stalker_tip(ev_type, result == "win")

func _show_ai_result_stalker_tip(event_type: int, is_win: bool) -> void:
	var tip_txt: String = CComponentAddOnAIClass.get_event_result_tip(event_type, is_win, _ai_event_cfg_cache)
	if tip_txt.is_empty():
		return
	var f0 := SpriteDB.get_frame("AIBattle/Dlg_Result_StalkerTip", 0)
	if f0.is_empty():
		return
	if is_instance_valid(_ai_result_tip):
		_ai_result_tip.queue_free()
	var root_n := Node2D.new()
	root_n.name = "AIResultStalkerTip"
	root_n.position = Vector2(470, 175)
	root_n.z_index = CGameObject.Z_HUD_BASE + 95
	var sp := Sprite2D.new()
	sp.centered = false
	sp.texture = f0.texture
	sp.position = -f0.offset
	root_n.add_child(sp)
	var lbl := Label.new()
	lbl.text = tip_txt
	lbl.position = Vector2(14, 22)
	lbl.size = Vector2(92, 72)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.add_theme_font_size_override("font_size", 12)
	# Exact sub_64DCB7 text color (101, 22, 0) + outline (255, 237, 0)
	lbl.add_theme_color_override("font_color", Color8(101, 22, 0))
	lbl.add_theme_color_override("font_outline_color", Color8(255, 237, 0))
	lbl.add_theme_constant_override("outline_size", 2)
	root_n.add_child(lbl)
	add_child(root_n)
	_ai_result_tip = root_n

# -------------------------------------------------------------------------
# MAIN PROCESS LOOP
# -------------------------------------------------------------------------

func _process(delta: float) -> void:
	_tick_accum += delta
	var steps := mini(int(_tick_accum / TICK_SEC), 15)
	if steps > 0:
		_tick_accum -= steps * TICK_SEC
		for _s in steps:
			_global_tick += 1
			_step_animations()
			_step_floating_items()
			_step_scanner_sprites()
			_step_sensor_overlay()
			if not _players.is_empty():
				get_active_component().on_tick(_players)
			_step_sprinkler_script()

	if embedded or _players.size() > 0:
		# Tank projectiles tick
		var proj_idx := _tank_projectiles.size() - 1
		while proj_idx >= 0:
			var proj: Dictionary = _tank_projectiles[proj_idx]
			var move_step: float = proj.speed * delta
			proj.pos += proj.dir * move_step
			proj.range_left -= move_step
			(proj.sprite as Sprite2D).position = proj.pos

			var gx := int(floor((proj.pos.x - _cur_origin.x) / CELL))
			var gy := int(floor((proj.pos.y - _cur_origin.y) / CELL))
			var gp := Vector2i(gx, gy)
			var hit := false

			if gx < 0 or gx >= _cols or gy < 0 or gy >= _rows:
				hit = true
			else:
				var kind := get_tile_kind(gx, gy)
				if kind == 1:
					hit = true
					_create_flame_at(gp)
				elif kind == 2:
					hit = true
					break_box(gp)
					_create_flame_at(gp)

				if not hit:
					for pl: CGOBomber in _players:
						if pl.player_id != proj.owner_id and pl.alive and not bool(pl.get_meta("avoid_stalker_invincible", false)) and pl.get_center().distance_to(proj.pos) < 18.0:
							hit = true
							if pl.in_bubble:
								pl.pop_kill()
								AudioManager.play_sfx("Cha_BomberDie_SnowBall")
							elif pl.mount != null:
								_destroy_player_mount(pl)
							else:
								pl.trap_in_bubble()
							break

			if hit or proj.range_left <= 0:
				if is_instance_valid(proj.sprite):
					(proj.sprite as Sprite2D).queue_free()
				_tank_projectiles.remove_at(proj_idx)
			proj_idx -= 1

		# Darts tick (0x57EC6C: 30px per 30ms tick, zero per-frame alloc)
		var dart_idx := _darts.size() - 1
		while dart_idx >= 0:
			var d = _darts[dart_idx]
			if not is_instance_valid(d) or not d.get("active"):
				_darts.remove_at(dart_idx)
				dart_idx -= 1
				continue
			d.step_tick()
			if not d.get("active"):
				_darts.remove_at(dart_idx)
			dart_idx -= 1

		# Monsters tick
		var is_blocked := func(gx: int, gy: int) -> bool:
			if gx < 0 or gx >= _cols or gy < 0 or gy >= _rows:
				return true
			var k := get_tile_kind(gx, gy)
			if k == 1 or k == 2:
				return true
			if k == 3 and _passable_tiles.has(Vector2i(gx, gy)) and (_passable_tiles[Vector2i(gx, gy)] as CGOTilePassableClass).blocks_movement():
				return true
			if _map_action_bomb != null and _map_action_bomb.has_bomb_at(gx, gy):
				return true
			if _map_action_bomb != null:
				for child in _map_action_bomb.get_children():
					if child is CGOExplosionClass and child.cell == Vector2i(gx, gy):
						return true
			return false

		var player_targets: Array = []
		var mon_targets: Array = []
		var step_ms: int = int(round(delta * 1000.0))
		for pl: CGOBomber in _players:
			pl.step_skill_cooldown(step_ms)
		_step_skill_vfx()
		_update_skill_hud()
		if not _monsters.is_empty():
			for pl: CGOBomber in _players:
				player_targets.append({"cell": pl.cell, "pos": pl.position, "alive": pl.alive, "in_bubble": pl.in_bubble})
			for mm in _monsters:
				if is_instance_valid(mm) and mm is CGOBossMonClass:
					mon_targets.append({"id": mm.instance_id, "cell": mm.cell, "pos": mm.position, "alive": mm.alive, "node": mm})

		var mon_idx := _monsters.size() - 1
		while mon_idx >= 0:
			var m = _monsters[mon_idx]
			if not is_instance_valid(m):
				_monsters.remove_at(mon_idx)
				mon_idx -= 1
				continue
			if m is CGOBossMonClass:
				# CA.exe CMovable::m_passFlags (0x9518FB / 0x72C0DF): true (1) = BLOCKED, false (0) = PASSABLE
				var block_b: bool = m.pass_box
				var block_s: bool = m.pass_static
				var block_bm: bool = m.pass_bomb
				var mon_from: Vector2i = m.cell
				var mon_blocked := func(gx: int, gy: int) -> bool:
					if gx < 0 or gx >= _cols or gy < 0 or gy >= _rows:
						return true
					if _hard_blocked.has(Vector2i(gx, gy)):
						return true # CA.exe sub_729890: always-solid regardless of passType.static
					if not m.is_cell_in_movable_area(gx, gy):
						return true
					var to_c := Vector2i(gx, gy)
					# CA.exe sub_778043: check CGOTilePassable exit (sub_5C1027) & entry (sub_5C0EE2) before walls/boxes
					var d_idx: int = _vec_to_dir_idx(to_c - mon_from)
					if d_idx >= 0:
						if not CGOTilePassableClass.can_traverse_step(_passable_tiles.get(mon_from, null), _passable_tiles.get(to_c, null), d_idx, 0):
							return true
					elif _passable_tiles.has(to_c) and (_passable_tiles[to_c] as CGOTilePassableClass).blocks_movement():
						return true
					var k := get_tile_kind(gx, gy)
					if k == 1 and block_s:
						return true
					if k == 2 and block_b:
						return true
					if block_bm and _map_action_bomb != null and _map_action_bomb.has_bomb_at(gx, gy):
						return true
					return false
				m.step_script_ai(delta, mon_blocked, player_targets, mon_targets)
				if not _match_over:
					# CA.exe sub_59164B -> sub_58F806 -> sub_729009 -> sub_71C8AD: monster with CollisionAttr.bomb=1 detonates overlapping bombs
					if m.alive and m.collide_bomb and _map_action_bomb != null:
						for b_node in _map_action_bomb.get_children():
							if b_node is CGOBomb and not (b_node as CGOBomb).is_exploded:
								if m.intersects_bomb_cell((b_node as CGOBomb).cell, (b_node as CGOBomb).owner_id):
									(b_node as CGOBomb).bomb_state = CGOBomb.State.IDLE
									(b_node as CGOBomb).explode()
					for pl: CGOBomber in _players:
						m.check_bomber_collision(pl, is_blocked)
			elif m is CGONpcBasicMonClass:
				if m is CGONpcAttackMonClass:
					m.scan_for_target(_players, is_blocked)
				m.step_ai(delta, is_blocked)
				for pl: CGOBomber in _players:
					m.check_bomber_collision(pl)
			mon_idx -= 1

		var missile_tile_blocked := func(gx: int, gy: int) -> bool:
			return get_tile_kind(gx, gy) in [1, 2]
		var missile_flame_hit := func(c: Vector2i) -> bool:
			if _map_action_bomb != null:
				for child in _map_action_bomb.get_children():
					if child is CGOExplosionClass and child.cell == c:
						return true
			return false
		var mis_idx := _mon_missiles.size() - 1
		while mis_idx >= 0:
			var mis = _mon_missiles[mis_idx]
			if not is_instance_valid(mis) or not mis.step_missile(delta, _players, _cur_origin, _cols, _rows, missile_tile_blocked, missile_flame_hit):
				if is_instance_valid(mis):
					mis.queue_free()
				_mon_missiles.remove_at(mis_idx)
			mis_idx -= 1

		_update_scrolling_camera(delta)

		# Match clock only counts down after start banner finishes and until match is over (paused during victory loot window)
		var match_running := (_start_banner == null) and not _match_over and _loot_window_action == "" and (_players.is_empty() or _players[0].start_ticks <= 0)
		if match_running:
			var t_ev: Dictionary = _stage_ctrl.step_timer(int(round(delta * 1000.0)))
			_match_seconds_left = _stage_ctrl.get_remaining_seconds()
			if bool(t_ev.get("hurry_up_now", false)):
				AudioManager.play_sfx("Ntc_HurryUp")
			var cd_sfx: int = int(t_ev.get("countdown_sfx", 0))
			if cd_sfx == CGameStageControllerClass.COUNTDOWN_TICK_SFX:
				AudioManager.play_sfx("Ntc_TimerGo")
			elif cd_sfx == CGameStageControllerClass.COUNTDOWN_FINAL_SFX:
				AudioManager.play_sfx("UI_MissionGameOverCount")
			if bool(_ai_mid_match_event.get("scheduled", false)) and not bool(_ai_mid_match_event.get("triggered", false)):
				if _stage_ctrl.get_remaining_ms() <= int(_ai_mid_match_event.get("trigger_remaining_ms", 163000)):
					_ai_mid_match_event["triggered"] = true
					trigger_ai_mid_match_event(_ai_mid_match_event)
		_update_timer_hud()

		# Post-kill 5.0s loot window (Boss/StageClear & Stalker/Santa): players stay free to pick up dropped rewards before win/next_stage
		if embedded and not _match_over and _loot_window_action != "":
			_loot_window_timer -= delta
			if _loot_window_timer <= 0.0:
				var act: String = _loot_window_action
				var nxt: String = _loot_window_next_stage
				_loot_window_action = ""
				_loot_window_next_stage = ""
				if act == "next_stage" and nxt != "":
					_begin_next_stage_transition(nxt)
				else:
					_finish_match_with_result("win")

		# Post-match return to room timing (6.5s) or intermediate StageClear next-stage transition (0x7560FB / 0x755898)
		elif embedded and _match_over:
			if _pending_next_stage != "":
				_stage_change_timer += delta
				if _stage_change_timer >= STAGE_CHANGE_DELAY_SEC:
					var next_code: String = _pending_next_stage
					_pending_next_stage = ""
					var next_idx: int = _maps.find(next_code)
					if next_idx >= 0:
						_cur = next_idx
						_show()
						return
					Session.goto("prepare")
					return
			else:
				_match_over_timer += delta
				if _match_over_timer >= 6.5:
					Session.goto("prepare")
					return

		# Shared local player movement & bot update via CKeyMapper (0x8DCD96) + CGamePlayMap (0x6E5C77)
		var local_count: int = 2 if Session.is_2p else 1
		for lidx in range(local_count):
			var lp: CGOBomber = _get_local_player(lidx)
			if lp != null:
				_move_player(lp, CKeyMapperClass.poll_move_vector(lidx, Session.is_2p), delta)
		for p in _players:
			if p != null and p.is_bot and not _is_test_mode():
				_update_bot(p, delta)

		_check_match_status()

func _step_animations() -> void:
	_reactive_tick_counter += 1
	_player_cell_buf.clear()
	for p in _players:
		if is_instance_valid(p) and p.alive:
			_player_cell_buf.append(p.cell)
			var last_lap: Vector2i = _player_last_lap_cell.get(p.player_id, Vector2i(-1, -1))
			if p.cell != last_lap:
				_player_last_lap_cell[p.player_id] = p.cell
				var sg_here: Variant = _special_ground_tiles.get(p.cell, null)
				if sg_here is CGOTileSpecialClass.CGOTileLap:
					var lap_here := sg_here as CGOTileSpecialClass.CGOTileLap
					broadcast_lap_pass(lap_here.lap_index, p.player_id % 2)
	if _special_tile_addon.attr_list != null:
		step_special_tile_addon(_global_tick * 30)
	var i := _anim_nodes.size() - 1
	while i >= 0:
		var entry: Dictionary = _anim_nodes[i]
		if not is_instance_valid(entry.sprite):
			_anim_nodes.remove_at(i)
			i -= 1
			continue
		var entry_tile: Variant = entry.get("tile", null)
		if entry_tile is CGOTileStaticClass.CGOTileStaticButton:
			var btn_tile := entry_tile as CGOTileStaticClass.CGOTileStaticButton
			for p_h in _players:
				if is_instance_valid(p_h) and p_h.alive:
					var rel_p: Vector2 = p_h.position - _cur_origin
					var hsfx: int = btn_tile.update_hover(int(rel_p.x), int(rel_p.y))
					if hsfx >= 0:
						AudioManager.play_sfx_id(hsfx)
		elif entry_tile is CGOTileStaticClass.CGOTileStaticReactive and entry.state_name == "Default":
			var react_tile := entry_tile as CGOTileStaticClass.CGOTileStaticReactive
			var prev_st: int = react_tile.state_id
			var next_st: int = react_tile.update_reactive(_reactive_tick_counter, _player_cell_buf, false)
			if next_st != prev_st and (next_st == 3 or next_st == 2):
				var r_st := "User" if (next_st == 3 and _has_state(int(entry.id), "User")) else ("Timer" if (next_st == 2 and _has_state(int(entry.id), "Timer")) else ("Twinkle" if _has_state(int(entry.id), "Twinkle") else ""))
				if r_st != "":
					set_cell_state(entry.grid_pos, r_st, false, "Default")
					i -= 1
					continue
				react_tile.state_id = 0
		elif entry.get("reactive", false) and entry.state_name == "Default":
			entry.reactive_cd = int(entry.get("reactive_cd", 220)) - 1
			if entry.reactive_cd <= 0:
				entry.reactive_cd = 200 + (randi() % 67)
				var r_state := "User" if _has_state(int(entry.id), "User") else ("Twinkle" if _has_state(int(entry.id), "Twinkle") else "")
				if r_state != "":
					set_cell_state(entry.grid_pos, r_state, false, "Default")
					i -= 1
					continue

		var frames: Array = entry.state_data.frames
		if frames.is_empty():
			i -= 1
			continue
		var dur := int(frames[entry.frame_idx][1])
		if dur < 0:
			i -= 1
			continue
		entry.tick_in_frame += 1
		if entry.tick_in_frame >= maxi(dur, 1):
			entry.tick_in_frame = 0
			entry.frame_idx += 1
			if entry.frame_idx >= frames.size():
				if entry.loop:
					entry.frame_idx = 0
					_apply_anim_frame(entry)
				else:
					var nxt := str(entry.get("next_state", "Default"))
					if nxt == "__remove__":
						var gp: Vector2i = entry.grid_pos
						if entry.get("is_passable", false):
							_passable_tiles.erase(gp)
							_passable_objects.erase(gp)
							(entry.sprite as Sprite2D).queue_free()
							_anim_nodes.remove_at(i)
							_sync_box_concealment(gp)
						else:
							if _tiles.has(gp):
								var finished_tile: Variant = _tiles[gp]
								if finished_tile is CGOTileFixedBoxClass or finished_tile is CGOTileMoveAbleBoxClass:
									finished_tile.finish_break()
								_tiles.erase(gp)
								clear_tile33_box(gp)
							set_flame_blocked(gp.x, gp.y, false)
							(entry.sprite as Sprite2D).queue_free()
							_cell_objects.erase(gp)
							_anim_nodes.remove_at(i)
							if _pending_cell_items.has(gp):
								var ci: Dictionary = _pending_cell_items[gp]
								_pending_cell_items.erase(gp)
								var scan_sp: Variant = ci.get("scanner_sprite", null)
								if is_instance_valid(scan_sp):
									(scan_sp as Node).queue_free()
								spawn_floating_item(gp, str(ci.get("name", "")), 0, Vector2(-1.0, -1.0), -1, false, int(ci.get("uid", -1)))
					else:
						if entry_tile is CGOTileStaticClass.CGOTileStaticReactive:
							(entry_tile as CGOTileStaticClass.CGOTileStaticReactive).update_reactive(_reactive_tick_counter, _player_cell_buf, true)
						elif entry_tile is CGOTileStaticClass.CGOTileStaticLucci:
							(entry_tile as CGOTileStaticClass.CGOTileStaticLucci).on_anim_finished()
						elif entry_tile is CGOTileStaticClass.CGOTileStaticButton:
							(entry_tile as CGOTileStaticClass.CGOTileStaticButton).on_anim_finished()
						elif entry_tile is CGOTileSpecialClass.CGOTileLap:
							(entry_tile as CGOTileSpecialClass.CGOTileLap).on_anim_finished()
						elif entry_tile is CGOTileSpecialClass.CGOTileGBB:
							(entry_tile as CGOTileSpecialClass.CGOTileGBB).on_anim_finished()
						_set_entry_state(entry, nxt, true, "Default")
			else:
				_apply_anim_frame(entry)
		i -= 1

func _step_floating_items() -> void:
	var i := _floating_items.size() - 1
	while i >= 0:
		var it: Dictionary = _floating_items[i]
		var go_item: Variant = it.get("go_item", null)
		if is_instance_valid(go_item):
			go_item.step_tick()
			if go_item.is_expired() or not go_item.is_active:
				_game_item_man.remove_grid_item(it.grid_pos, true)
				if is_instance_valid(it.sprite):
					(it.sprite as Sprite2D).queue_free()
				if is_instance_valid(it.shadow):
					(it.shadow as Sprite2D).queue_free()
				_floating_items.remove_at(i)
				i -= 1
				continue
		if not is_instance_valid(it.sprite):
			i -= 1
			continue
		var sp := it.sprite as Sprite2D
		var it_offset: Vector2 = it.get("offset", Vector2.ZERO)
		if is_instance_valid(go_item):
			# CGOItem::Render (0x5B5940): hidden while spawn_delay_ticks > 0
			if go_item.spawn_delay_ticks > 0:
				sp.visible = false
				if is_instance_valid(it.shadow):
					(it.shadow as Sprite2D).visible = false
				i -= 1
				continue
			if not sp.visible:
				_sync_box_concealment(it.grid_pos)
			sp.modulate.a = float(go_item.alpha) / 255.0
			if go_item.item_state == -1 and go_item.arc_duration_ticks > 0:
				var target_p := Vector2(float(it.px), float(it.py) + 39.0)
				var origin_p: Vector2 = target_p if (go_item.start_pos.x < 0.0 or go_item.start_pos.y < 0.0) else go_item.start_pos
				var arc: Dictionary = go_item.compute_arc_render(go_item.arc_tick, go_item.arc_duration_ticks, origin_p, target_p)
				var arc_p: Vector2 = arc.pos
				var sc: float = float(arc.scale_ratio)
				sp.scale = Vector2(sc, sc)
				sp.position = Vector2(arc_p.x - it_offset.x * sc, arc_p.y - it_offset.y * sc)
				i -= 1
				continue
			if sp.scale != Vector2.ONE:
				sp.scale = Vector2.ONE
		var age := _global_tick - int(it.spawn_tick)
		var n5 := int((age % 60) / 5)
		var dy := (9 - n5) if n5 > 5 else (n5 - 3)
		sp.position = Vector2(it.px - it_offset.x, it.py + 39 - it_offset.y + dy)
		var sh_idx := 8 if dy > 0 else 7
		var sh_f := SpriteDB.get_frame("Shadow/Shadow", sh_idx)
		if not sh_f.is_empty() and is_instance_valid(it.shadow):
			(it.shadow as Sprite2D).texture = sh_f.texture
			(it.shadow as Sprite2D).position = Vector2(it.px - sh_f.offset.x, it.py + 39 - sh_f.offset.y)
		i -= 1

func _show() -> void:
	_anim_nodes.clear()
	_cell_objects.clear()
	_passable_objects.clear()
	for t_obj in _tiles.values():
		if is_instance_valid(t_obj):
			t_obj.free()
	_tiles.clear()
	for p_obj in _passable_tiles.values():
		if is_instance_valid(p_obj):
			p_obj.free()
	_passable_tiles.clear()
	_game_item_man.clear()
	_ground_tiles.clear()
	for sg_obj in _special_ground_tiles.values():
		if is_instance_valid(sg_obj):
			sg_obj.free()
	_special_ground_tiles.clear()
	_ground_entries.clear()
	for d_obj in _decorator_tiles:
		if is_instance_valid(d_obj):
			d_obj.free()
	_decorator_tiles.clear()
	_tile33_static.clear()
	_tile33_box.clear()
	_reactive_tick_counter = 0
	_game_item_man.clear()
	_rail_ground_cells.clear()
	_player_last_passable_cell.clear()
	_player_last_lap_cell.clear()
	_flame_blocked.clear()
	_hard_blocked.clear()
	_no_spring_cells.clear()
	for vfx in _skill_vfx_nodes:
		var sp_v: Variant = vfx.get("sprite", null)
		if is_instance_valid(sp_v):
			(sp_v as Node).queue_free()
	_skill_vfx_nodes.clear()
	_floating_items.clear()
	_pending_cell_items.clear()
	_sensor_sprites.clear()
	_bot_ai_players.clear()
	_ai_grid_sync_tick = -1
	_ai_grid_bomb_sig = -1
	for c in get_children():
		if c != _label and c != _map_action_bomb:
			c.queue_free()
	var mname := _maps[_cur]
	var path := SpriteDB.root.path_join("Map").path_join(mname).path_join("map.json")
	var m: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	if not embedded:
		var vn_name := Session.get_map_name_vn(mname)
		_label.text = "%s [%s] (%d/%d)  [Mũi tên/WASD: di chuyển | Space: đặt bom | Ctrl: item/kích nổ | [/] hoặc PgUp/PgDn: đổi map]" % [vn_name, mname, _cur + 1, _maps.size()]
	_update_bgm(mname)
	if m == null:
		if not embedded:
			_label.text += "  no map.json"
		return
	_cols = int(m.cols)
	_rows = int(m.rows)
	var origin := get_map_origin(_cols, _rows)
	_cur_origin = origin
	if _map_action_bomb != null:
		_map_action_bomb.map_origin = _cur_origin
	for y in _rows:
		for x in _cols:
			var cell: Dictionary = m.grid[y][x]
			for layer in ["ground", "object"]:
				var obj_id := int(cell[layer])
				var st := _find_state(obj_id, "Default")
				if st.is_empty() or (st.frames as Array).is_empty():
					continue
				var f := SpriteDB.get_frame(str(st.sprite), int(st.frames[0][0]))
				if f.is_empty():
					continue
				var s := Sprite2D.new()
				s.centered = false
				s.texture = f.texture
				var px := origin.x + x * CELL
				var py := origin.y + y * CELL
				s.position = Vector2(px - f.offset.x, py + 39 - f.offset.y)
				s.z_index = CGameObject.Z_GROUND if layer == "ground" else CGameObject.calc_row_z(y, CGameObject.Z_SUB_TILE)
				add_child(s)

				var is_reactive := _has_state(obj_id, "User") or _has_state(obj_id, "Twinkle")
				var entry := {
					"id": obj_id,
					"layer": layer,
					"grid_pos": Vector2i(x, y),
					"sprite": s,
					"px": px,
					"py": py,
					"state_name": str(st.state),
					"state_data": st,
					"frame_idx": 0,
					"tick_in_frame": 0,
					"loop": true,
					"next_state": "Default",
					"reactive": is_reactive,
					"reactive_cd": 120 + (randi() % 120),
				}
				if layer == "ground":
					var g_name: String = str(_table[obj_id].name) if _table.has(obj_id) else ""
					if not g_name.is_empty():
						if not _ground_entries.has(g_name):
							_ground_entries[g_name] = []
						(_ground_entries[g_name] as Array).append(entry)
					var g_info: CTileInfoClass = CTileInfoClass.get_info(g_name)
					if g_info != null and (g_info.is_conveyor or g_info.is_pin_ground or g_info.is_special_ground or g_info.is_chain_explode_ground or g_info.is_rail_or_race_ground):
						_ground_tiles[Vector2i(x, y)] = g_info
					var sg_tile: CGOTileGroundClass = CGOTileSpecialClass.create_ground_tile(g_info, g_name)
					if sg_tile is CGOTileSpecialClass.CGOTileLap or sg_tile is CGOTileSpecialClass.CGOTileGBB or sg_tile is CGOTileSpecialClass.CGOTileEntrance:
						sg_tile.map_origin = _cur_origin
						sg_tile.init_tile(g_info, obj_id, x, y)
						_special_ground_tiles[Vector2i(x, y)] = sg_tile
						entry["tile"] = sg_tile
					else:
						sg_tile.free()
					if g_name.find("Rail") != -1:
						_rail_ground_cells[Vector2i(x, y)] = true
				elif layer == "object":
					var gp_obj := Vector2i(x, y)
					var obj_name_s: String = str(_table[obj_id].name) if _table.has(obj_id) else ""
					var obj_info_s: CTileInfoClass = CTileInfoClass.get_info(obj_name_s)
					if obj_info_s != null and obj_info_s.tile_type == 4:
						var deco := CGOTileSpecialClass.CGOTileDecorator.new()
						deco.map_origin = _cur_origin
						deco.init_decorator(obj_name_s, x, y)
						_decorator_tiles.append(deco)
						entry["tile"] = deco
					else:
						var tile_obj: CGOTileClass = _create_tile_object(obj_id, gp_obj)
						entry["tile"] = tile_obj
						if not obj_name_s.is_empty():
							set_tile33(gp_obj, obj_name_s)
						if tile_obj is CGOTilePassableClass:
							entry["is_passable"] = true
							_passable_tiles[gp_obj] = tile_obj
							_passable_objects[gp_obj] = entry
							if tile_obj.tile_info != null and tile_obj.tile_info.draw_under_player:
								s.z_index = CGameObject.Z_PASSABLE_UNDER # Draw over ground (0) & strictly under shadows(2)/objects (sub_71F938, b[20] != 0)
							if tile_obj.blocks_flame():
								set_flame_blocked(x, y, true)
						else:
							_tiles[gp_obj] = tile_obj
							set_flame_blocked(x, y, tile_obj.blocks_flame())
							_cell_objects[gp_obj] = entry
							if tile_obj.tile_info != null and tile_obj.tile_info.tile_type == 1 and (tile_obj.tile_info.width > 1 or tile_obj.tile_info.height > 1):
								# CA.exe sub_7295D8 (0x735e05..0x735e29) + sub_7298E9 (0x735e5f..0x735ef3):
								# mark full footprint (x + dx, y - dy) as hard-blocked, flame-blocked, and no_spring if set
								for dx_f in range(tile_obj.tile_info.width):
									for dy_f in range(tile_obj.tile_info.height):
										var fx: int = x + dx_f
										var fy: int = y - dy_f
										if fx >= 0 and fx < _cols and fy >= 0 and fy < _rows:
											var f_gp := Vector2i(fx, fy)
											if not (dx_f == 0 and dy_f == 0):
												_hard_blocked[f_gp] = true
											set_flame_blocked(fx, fy, true)
											if tile_obj.tile_info.no_spring:
												_no_spring_cells[f_gp] = true
				if (st.frames as Array).size() > 1 or is_reactive:
					_anim_nodes.append(entry)

	_spawn_players(m)
	# Pre-allocate map items via CA.exe CItemMan::InitMatch (0x89D56E -> 0x8C20A1) & CPlayMap::ApplyInitialItems (0x729F44)
	var breakable_cells: Array[Vector2i] = []
	for y in _rows:
		for x in _cols:
			var gp_b := Vector2i(x, y)
			var t_b: Variant = _tiles.get(gp_b, null)
			if (t_b is CGOTileFixedBoxClass or t_b is CGOTileMoveAbleBoxClass) and not t_b.is_indestructible():
				breakable_cells.append(gp_b)
	var ch_type: int = int(Session.get_lobby_flow().get_channel(Session.selected_channel_id).get("channel_type", 0))
	if ch_type == 0 and game_mode_id == CComponentClass.MODE_RPG:
		ch_type = CGameItemManClass.CHANNEL_TYPE_RPG
	var alloc: Dictionary = _game_item_man.allocate_initial_map_items(m, breakable_cells, ch_type, mname, _players.size())
	_pending_cell_items = alloc.box_items
	for oi: Dictionary in alloc.open_items:
		spawn_floating_item(oi.cell, str(oi.name), 0, Vector2(-1.0, -1.0), -1, true, int(oi.uid))
	if not embedded and show_spawns:
		for sp: Array in m.spawns:
			var r := ColorRect.new()
			r.color = Color(1, 0, 0, 0.25)
			r.position = origin + Vector2(sp[0], sp[1]) * CELL
			r.size = Vector2(CELL, CELL)
			r.z_index = CGameObject.Z_HUD_BASE + 40
			add_child(r)

func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		var local_pos := get_local_mouse_position() - _cur_origin
		var gx := int(floor(local_pos.x / CELL))
		var gy := int(floor(local_pos.y / CELL))
		var gp := Vector2i(gx, gy)
		if _cell_objects.has(gp):
			var obj_id := int(_cell_objects[gp].id)
			if _has_state(obj_id, "ShakenHorz") or _has_state(obj_id, "ShakenVert"):
				shake_passable(gp, randf() < 0.5)
			elif _has_state(obj_id, "Broken"):
				break_box(gp)
			elif _has_state(obj_id, "User"):
				set_cell_state(gp, "User", false, "Default")

func _try_place_specific_ground_trap(p: CGOBomber, trap_type: int) -> bool:
	var placed: bool = _game_item_man.try_place_bomber_trap(
		p, trap_type, _cols, _rows, get_tile_kind(p.cell.x, p.cell.y),
		_ground_tiles.get(p.cell, null), _cur_origin, self, get_cell_anchor(p.cell.x, p.cell.y), SpriteDB
	)
	if placed:
		match trap_type:
			CGOTileGroundClass.TRAP_BANANA: AudioManager.play_sfx("Itm_PutBanana")
			CGOTileGroundClass.TRAP_BOND: AudioManager.play_sfx("Itm_PutBond")
			_: AudioManager.play_sfx("Itm_PutTrap")
	return placed

func _try_place_player_ground_trap(p: CGOBomber) -> bool:
	return _try_place_specific_ground_trap(p, p.peek_ground_trap())

func _place_remote_bomb(p: CGOBomber) -> bool:
	if not p.alive or p.in_bubble or _match_over or _map_action_bomb == null:
		return false
	var place_cell := p.get_bomb_placement_cell()
	if place_cell.x < 0 or place_cell.x >= _cols or place_cell.y < 0 or place_cell.y >= _rows:
		return false
	if get_tile_kind(place_cell.x, place_cell.y) in [1, 2] or _map_action_bomb.has_bomb_at(place_cell.x, place_cell.y):
		return false
	if not p.consume_remote_bomb():
		return false
	var b: Node2D = _map_action_bomb.place_bomb(place_cell.x, place_cell.y, p.get_effective_bomb_power(), p.player_id, "Bomb/RemoteBomb", true)
	if b != null:
		p.active_bombs += 1
		b.exploded.connect(func(_b: Node2D) -> void:
			p.active_bombs = maxi(p.active_bombs - 1, 0)
		)
		return true
	return false

func _place_hollow_bomb(p: CGOBomber) -> bool:
	if not p.alive or p.in_bubble or _match_over or _map_action_bomb == null:
		return false
	if p.active_bombs >= p.get_effective_bomb_capacity():
		return false
	var place_cell := p.get_bomb_placement_cell()
	if place_cell.x < 0 or place_cell.x >= _cols or place_cell.y < 0 or place_cell.y >= _rows:
		return false
	if get_tile_kind(place_cell.x, place_cell.y) in [1, 2] or _map_action_bomb.has_bomb_at(place_cell.x, place_cell.y):
		return false
	if not p.consume_hollow_bomb():
		return false
	p.hollow_ticks = maxi(p.hollow_ticks, 244)
	var b: Node2D = _map_action_bomb.place_bomb(place_cell.x, place_cell.y, p.get_effective_bomb_power(), p.player_id, p.bomb_skin)
	if b != null:
		b.modulate.a = 0.35 # Stealth/HollowBomb translucent visual (0x594D3B)
		p.active_bombs += 1
		b.exploded.connect(func(_b: Node2D) -> void:
			p.active_bombs = maxi(p.active_bombs - 1, 0)
		)
		return true
	return false

func _reveal_scanner_hidden_items() -> void:
	# Item/ItemScanner (0x59A316): reveal translucent preview of hidden items inside breakable boxes
	for gp_v in _pending_cell_items.keys():
		var gp: Vector2i = gp_v
		var entry: Dictionary = _pending_cell_items[gp]
		if entry.get("scanner_sprite", null) != null:
			continue
		var code: String = str(entry.get("name", entry.get("item", entry.get("code", ""))))
		var sp_path: String = _item_sprites.get(code, code)
		var f: Dictionary = SpriteDB.get_frame(sp_path, 0)
		if f.is_empty():
			continue
		var sp := Sprite2D.new()
		sp.centered = false
		sp.texture = f.texture
		sp.position = _cur_origin + Vector2(gp.x * CELL - f.offset.x, gp.y * CELL + 39 - f.offset.y)
		sp.modulate = Color(1.0, 1.0, 1.0, 0.55)
		sp.z_index = CGameObject.Z_HUD_BASE + gp.y
		add_child(sp)
		entry["scanner_sprite"] = sp

func _step_scanner_sprites() -> void:
	# CA.exe sub_5971BE / sub_599847: 144 solid ticks -> 100 blink ticks -> auto-clear at 244 ticks
	var max_ticks: int = 0
	var max_solid: int = 0
	for pl in _players:
		if is_instance_valid(pl):
			max_ticks = maxi(max_ticks, int(pl.scanner_ticks))
			max_solid = maxi(max_solid, int(pl.scanner_solid_ticks))
	for gp_v in _pending_cell_items.keys():
		var entry: Variant = _pending_cell_items[gp_v]
		if not (entry is Dictionary):
			continue
		var sp: Variant = entry.get("scanner_sprite", null)
		if sp == null:
			continue
		if max_ticks <= 0 or not is_instance_valid(sp):
			if is_instance_valid(sp):
				(sp as Node).queue_free()
			entry.erase("scanner_sprite")
		else:
			(sp as Sprite2D).visible = true if max_solid > 0 else (((_global_tick / 3) % 2) == 0)

func _step_sensor_overlay() -> void:
	# CA.exe sub_59C5F7 / sub_734345: draw Game/Sensor on all cells reachable by active bombs while sensor_ticks > 0
	var max_sensor: int = 0
	for pl in _players:
		if is_instance_valid(pl):
			max_sensor = maxi(max_sensor, int(pl.sensor_ticks))
	var danger_cells: Dictionary = {}
	if max_sensor > 0 and _map_action_bomb != null:
		const DIRS: Array[Vector2i] = [Vector2i(-1, 0), Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1)]
		for b in _map_action_bomb._active_bombs.values():
			if not is_instance_valid(b) or bool(b.is_exploded):
				continue
			var center: Vector2i = b.cell
			var pwr: int = int(b.power)
			danger_cells[center] = true
			for d in DIRS:
				for step in range(1, pwr + 1):
					var c: Vector2i = center + d * step
					if c.x < 0 or c.x >= _cols or c.y < 0 or c.y >= _rows:
						break
					var tk: int = get_tile_kind(c.x, c.y)
					if tk == 1:
						break
					danger_cells[c] = true
					if tk == 2:
						break
	for gp_v in _sensor_sprites.keys().duplicate():
		if not danger_cells.has(gp_v):
			var old_sp: Variant = _sensor_sprites[gp_v]
			if is_instance_valid(old_sp):
				(old_sp as Node).queue_free()
			_sensor_sprites.erase(gp_v)
	if danger_cells.is_empty():
		return
	var sensor_frame: int = (_global_tick / 3) % 4
	var f: Dictionary = SpriteDB.get_frame("Game/Sensor", sensor_frame)
	if f.is_empty():
		f = SpriteDB.get_frame("Game/Sensor", 0)
	if f.is_empty():
		return
	var blink_vis: bool = true if max_sensor > 166 else (((_global_tick / 3) % 2) == 0)
	for gp_v in danger_cells.keys():
		var gp: Vector2i = gp_v
		if not _sensor_sprites.has(gp):
			var sp := Sprite2D.new()
			sp.centered = false
			sp.modulate = Color(1.0, 1.0, 1.0, 0.7)
			sp.z_index = CGameObject.Z_SHADOW + 1
			add_child(sp)
			_sensor_sprites[gp] = sp
		var s: Sprite2D = _sensor_sprites[gp]
		if is_instance_valid(s):
			s.texture = f.texture
			s.position = _cur_origin + Vector2(gp.x * CELL - f.offset.x, gp.y * CELL + 39 - f.offset.y)
			s.visible = blink_vis

func _trigger_player_quick_action(p: CGOBomber) -> void:
	if not p.alive or p.start_ticks > 0 or _match_over:
		return
	if p.in_bubble:
		if p.needle_count > 0:
			p.use_needle()
		elif p.oxygen_count > 0:
			p.try_use_oxygen()
		return
	if p.m_fAbTank:
		_place_bomb(p)
		return
	# Detonate any active RemoteBomb owned by this player first (0x59A895)
	if _map_action_bomb != null and _map_action_bomb.detonate_owner_remote_bomb(p.player_id):
		return
	# Dispatch ONLY the active slot from CGOItemBox (CA.exe sub_59F5C6 -> sub_89BDEA): NEVER fall through to other items!
	var active_idx: int = p.item_box.get_active_slot()
	if active_idx >= 0:
		var slot: Dictionary = p.item_box.get_slot(active_idx)
		var itype: int = int(slot.get("item_type", 0))
		match itype:
			11:
				_try_place_specific_ground_trap(p, int(slot.get("param", 0)))
			12:
				p.try_use_mount_upgrade()
			13:
				p.try_use_motor()
			21:
				_fire_dart(p)
			22:
				p.try_use_oxygen()
			23, 46:
				p.use_needle()
			24:
				if p.try_use_scanner():
					_reveal_scanner_hidden_items()
			25:
				p.try_use_potion()
			26:
				_try_use_spring_for(p)
			27:
				p.try_use_drill(func(gp: Vector2i) -> bool: return get_tile_kind(gp.x, gp.y) == 2, func(gp: Vector2i) -> void: break_box(gp), _cols, _rows)
			28:
				_place_remote_bomb(p)
			29, 53, 54:
				p.try_use_shield()
			30:
				p.try_use_sensor()
			31:
				p.try_use_nitro()
			32:
				p.try_use_fuel()
			33:
				_place_hollow_bomb(p)
			34:
				p.try_use_cookie_roller()
			41:
				if p.has_method("use_fake_hedgehog") and bool(p.call("use_fake_hedgehog")):
					p.item_box.consume_slot(active_idx)
			42:
				if p.has_method("use_super_hedgehog") and bool(p.call("use_super_hedgehog")):
					p.item_box.consume_slot(active_idx)
			45:
				p.try_use_couple_needle(_players)
			48:
				p.try_use_ginseng()
			51:
				p.try_use_team_shield(_players)
		return
	# Only when CGOItemBox has NO active item slot: allow Kart boost or active SkillTable skill fallback
	if p.go_ship != null and p.go_ship.is_kart():
		p.trigger_kart_boost()
		return
	if _skill_table != null:
		_try_cast_player_skill(p)

func _try_cast_player_skill(p: CGOBomber) -> bool:
	if _skill_table == null or _map_action_bomb == null:
		return false
	var res: Dictionary = p.try_cast_skill(_skill_table)
	if not bool(res.get("ok", false)):
		return false
	var stype: int = int(res.get("skill_type", -1))
	var slen: int = maxi(1, int(res.get("len", 3)))
	var spow: int = maxi(1, int(res.get("power", slen)))
	var sdist: int = maxi(1, int(res.get("distance", 3)))
	var dir_vecs := [Vector2i(0, 1), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(1, 0)] # 0=D,1=U,2=L,3=R
	var dv: Vector2i = dir_vecs[clampi(p.dir, 0, 3)]
	var targets: Array[Vector2i] = []
	match stype:
		0: # DirectBomb: line ahead
			for step_i in range(1, slen + 1):
				var tc := p.cell + dv * step_i
				if tc.x < 0 or tc.x >= _cols or tc.y < 0 or tc.y >= _rows or get_tile_kind(tc.x, tc.y) == 1:
					break
				targets.append(tc)
		1: # CrossBomb: 4-way cross around player
			targets.append(p.cell)
			for d_v in dir_vecs:
				for step_i in range(1, slen + 1):
					var tc: Vector2i = p.cell + d_v * step_i
					if tc.x < 0 or tc.x >= _cols or tc.y < 0 or tc.y >= _rows or get_tile_kind(tc.x, tc.y) == 1:
						break
					targets.append(tc)
		2: # RectNuclearBomb: high-power blast at player cell
			targets.append(p.cell)
		10, 11: # BigSnowBall / ThrowNuclearBomb: thrown target ahead by distance
			var land := p.cell + dv * sdist
			land.x = clampi(land.x, 0, _cols - 1)
			land.y = clampi(land.y, 0, _rows - 1)
			targets.append(land)
		_:
			targets.append(p.cell)
	var b_pow: int = spow if stype == 2 else slen
	for tc in targets:
		_spawn_skill_vfx(stype, tc)
		var b: Node2D = _map_action_bomb.place_bomb(tc.x, tc.y, b_pow, p.player_id, p.bomb_skin)
		if b != null and b.has_method("explode"):
			b.call("explode")
	return not targets.is_empty()

static func _resolve_skill_vfx_path(stype: int) -> String:
	match stype:
		0: return "RPG/RPG_SkillEffect_DirBomb"
		1: return "RPG/RPG_SkillEffect_CrossBomb"
		2: return "RPG/RPG_SkillEffect_RectNuclear"
		10: return "Effect/SnowDust"
		11: return "MonsterSeason2/Effect_Skill_ThrowNuclear"
		_: return "RPG/RPG_SkillEffect_DirBomb"

func _spawn_skill_vfx(stype: int, cell_pos: Vector2i) -> void:
	var spr_path := _resolve_skill_vfx_path(stype)
	var f0: Dictionary = SpriteDB.get_frame(spr_path, 0)
	if f0.is_empty() or f0.get("texture") == null:
		return
	var sp := Sprite2D.new()
	sp.centered = false
	sp.texture = f0.texture
	sp.position = _cur_origin + Vector2(cell_pos.x * CELL - f0.offset.x, cell_pos.y * CELL + 39 - f0.offset.y)
	sp.z_index = CGameObject.Z_HUD_BASE + 50 + cell_pos.y
	add_child(sp)
	_skill_vfx_nodes.append({"sprite": sp, "path": spr_path, "cell": cell_pos, "frame": 0, "tick": 0})

func _step_skill_vfx() -> void:
	var idx := _skill_vfx_nodes.size() - 1
	while idx >= 0:
		var v: Dictionary = _skill_vfx_nodes[idx]
		var sp: Variant = v.get("sprite", null)
		if not is_instance_valid(sp):
			_skill_vfx_nodes.remove_at(idx)
			idx -= 1
			continue
		v["tick"] = int(v["tick"]) + 1
		if int(v["tick"]) >= 2:
			v["tick"] = 0
			var nf: int = int(v["frame"]) + 1
			var f: Dictionary = SpriteDB.get_frame(String(v["path"]), nf)
			if f.is_empty() or f.get("texture") == null:
				(sp as Node).queue_free()
				_skill_vfx_nodes.remove_at(idx)
			else:
				v["frame"] = nf
				var c: Vector2i = v["cell"]
				(sp as Sprite2D).texture = f.texture
				(sp as Sprite2D).position = _cur_origin + Vector2(c.x * CELL - f.offset.x, c.y * CELL + 39 - f.offset.y)
		idx -= 1

func _update_skill_hud() -> void:
	if _skill_table == null or _skill_table.skills.is_empty():
		if is_instance_valid(_skill_hud_root):
			_skill_hud_root.visible = false
		return
	var p := _get_local_player(0)
	if p == null:
		return
	if not is_instance_valid(_skill_hud_root):
		_skill_hud_root = Control.new()
		_skill_hud_root.position = Vector2(652, 448)
		_skill_hud_root.size = Vector2(134, 40)
		_skill_hud_root.z_index = CGameObject.Z_HUD_BASE + 120
		var bg := ColorRect.new()
		bg.color = Color(0.06, 0.1, 0.18, 0.85)
		bg.size = Vector2(134, 40)
		_skill_hud_root.add_child(bg)
		_skill_hud_bar = ColorRect.new()
		_skill_hud_bar.color = Color(0.25, 0.78, 0.95, 0.9)
		_skill_hud_bar.position = Vector2(4, 30)
		_skill_hud_bar.size = Vector2(126, 6)
		_skill_hud_root.add_child(_skill_hud_bar)
		_skill_hud_lbl = Label.new()
		_skill_hud_lbl.position = Vector2(6, 4)
		_skill_hud_lbl.size = Vector2(122, 24)
		var fnt: Font = load("res://fonts/cxuni_outline.fnt")
		if fnt != null:
			_skill_hud_lbl.add_theme_font_override("font", fnt)
		_skill_hud_lbl.add_theme_font_size_override("font_size", 12)
		_skill_hud_root.add_child(_skill_hud_lbl)
		add_child(_skill_hud_root)
	_skill_hud_root.visible = true
	var stype: int = p.active_skill_type if p.active_skill_type >= 0 and _skill_table.skills.has(p.active_skill_type) else int(_skill_table.skills.keys()[0])
	var sname: String = String(_skill_table.skills[stype].get("name", "Skill"))
	if p.skill_cooldown_ms > 0:
		_skill_hud_lbl.text = "%s\nCD %.1fs" % [sname, float(p.skill_cooldown_ms) / 1000.0]
		_skill_hud_bar.color = Color(0.95, 0.55, 0.15, 0.9)
		_skill_hud_bar.size.x = clampf(126.0 * (1.0 - float(p.skill_cooldown_ms) / 8000.0), 4.0, 126.0)
	else:
		_skill_hud_lbl.text = "%s\nREADY" % sname
		_skill_hud_bar.color = Color(0.25, 0.85, 0.45, 0.95)
		_skill_hud_bar.size.x = 126.0

func _use_player_inventory_slot(p: CGOBomber, slot: int) -> void:
	if not p.alive or p.start_ticks > 0:
		return
	match slot:
		0:
			p.use_needle()
		1:
			p.try_use_oxygen()
		2:
			_fire_dart(p)
		3:
			_try_place_specific_ground_trap(p, CGOTileGroundClass.TRAP_BANANA)
		4:
			_try_place_specific_ground_trap(p, CGOTileGroundClass.TRAP_BOND)
		5:
			_try_place_specific_ground_trap(p, CGOTileGroundClass.TRAP_MINE)

func _get_local_player(local_idx: int) -> CGOBomber:
	# Port of CGamePlayMap::GetLocalBomber (0x6E5C77)
	for p in _players:
		if p != null and p.local_player_index == local_idx:
			return p
	if local_idx >= 0 and local_idx < _players.size() and _players[local_idx] != null and not _players[local_idx].is_bot:
		return _players[local_idx]
	return null

func _cycle_player_item_box(p: CGOBomber) -> void:
	# Action 6 (0x5B8997): cycle active selection through non-empty CGOItemBox slots
	if p == null or p.item_box == null:
		return
	var cur: int = p.item_box.get_active_slot()
	for offset in range(1, 25):
		var idx: int = (cur + offset) % 24
		var sl: Dictionary = p.item_box.get_slot(idx)
		if int(sl.get("count", 0)) > 0:
			p.item_box.select_manual_slot(idx)
			return

func _unhandled_key_input(ev: InputEvent) -> void:
	if not (ev is InputEventKey):
		return
	var kev := ev as InputEventKey
	var key := kev.keycode

	# Track Left/Right Alt held state for CConfig::IsItemSelectorKeyHeld (0x8DDF4B)
	if key == KEY_ALT:
		if kev.location == KEY_LOCATION_LEFT:
			_held_left_alt = kev.pressed
		elif kev.location == KEY_LOCATION_RIGHT:
			_held_right_alt = kev.pressed
		else:
			_held_left_alt = kev.pressed
			_held_right_alt = kev.pressed

	if not kev.pressed:
		return

	if _match_over:
		if key == KEY_ESCAPE or key == KEY_ENTER:
			get_viewport().set_input_as_handled()
			Session.goto("prepare" if embedded else "lobby")
		return # Lock all player gameplay input once match ends (0x709969 @ 0x7099c8)

	# Global function keys from CGameStage::OnWindowMessage (0x7120F6)
	if key == KEY_F2:
		get_viewport().set_input_as_handled()
		Session.show_player_names = not Session.show_player_names
		return
	elif key == KEY_F3:
		get_viewport().set_input_as_handled()
		Session.show_self_indicator = not Session.show_self_indicator
		return
	elif key == KEY_F6:
		get_viewport().set_input_as_handled()
		Session.show_chat_balloon = not Session.show_chat_balloon
		return

	# Unified 1P / 2P key mapping & dispatch (0x8DCD96 -> 0x8DD392 -> 0x708CC8 -> 0x6E5E05)
	var mapped: Dictionary = _key_mapper.map_input_event(kev, Session.is_2p, _reactive_tick_counter, true, false)
	if not mapped.is_empty():
		var pidx: int = int(mapped["player_idx"])
		var act: int = int(mapped["action"])
		var target: CGOBomber = _get_local_player(pidx)
		if target != null and target.start_ticks <= 0:
			match act:
				CKeyMapperClass.ACTION_PLACE_BOMB:
					get_viewport().set_input_as_handled()
					_place_bomb(target)
					return
				CKeyMapperClass.ACTION_USE_ITEM:
					get_viewport().set_input_as_handled()
					_trigger_player_quick_action(target)
					return
				CKeyMapperClass.ACTION_ITEM_SELECTOR:
					get_viewport().set_input_as_handled()
					_cycle_player_item_box(target)
					return
				CKeyMapperClass.ACTION_SLOT_1, CKeyMapperClass.ACTION_SLOT_2, CKeyMapperClass.ACTION_SLOT_3, CKeyMapperClass.ACTION_SLOT_4, CKeyMapperClass.ACTION_SLOT_5, CKeyMapperClass.ACTION_SLOT_6:
					var sel_held: bool = CKeyMapperClass.is_item_selector_held(
						pidx,
						Session.is_2p,
						_held_left_alt,
						_held_right_alt,
						Input.is_physical_key_pressed(KEY_Z),
						Input.is_physical_key_pressed(KEY_SLASH),
						true
					)
					if not sel_held:
						get_viewport().set_input_as_handled()
						_use_player_inventory_slot(target, act - CKeyMapperClass.ACTION_SLOT_1)
						return

	# Standalone Map Viewer mode keys: đổi map bằng [ ] (hoặc PgUp/PgDn khi không ở 2P)
	if not embedded:
		match key:
			KEY_BRACKETRIGHT:
				_cur = (_cur + 1) % _maps.size()
				_show()
			KEY_BRACKETLEFT:
				_cur = (_cur - 1 + _maps.size()) % _maps.size()
				_show()
			KEY_PAGEDOWN:
				if not Session.is_2p:
					_cur = (_cur + 1) % _maps.size()
					_show()
			KEY_PAGEUP:
				if not Session.is_2p:
					_cur = (_cur - 1 + _maps.size()) % _maps.size()
					_show()
			KEY_ESCAPE:
				Session.goto("lobby")
