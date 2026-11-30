extends Control

## Task 15: Real Arena (game_stage.tscn) launcher hydrated from test_active_items_session.json.
## No custom hotkeys, no custom debug HUD, no altered rules — plays 100% identically to the main game.

const SESSION_FIXTURE_PATH := "res://data/test_active_items_session.json"
const GAME_STAGE_SCENE := preload("res://scenes/game_stage.tscn")

var _cfg: Dictionary = {}
var _stage_node: Node = null

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_cfg = load_session_fixture(SESSION_FIXTURE_PATH)
	_hydrate_session(_cfg)
	_stage_node = GAME_STAGE_SCENE.instantiate()
	add_child(_stage_node)
	call_deferred("_seed_match_items")

static func load_session_fixture(path: String = SESSION_FIXTURE_PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_warning("TestActiveItemsLauncher: Missing fixture %s" % path)
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}

func _hydrate_session(cfg: Dictionary) -> void:
	if cfg.is_empty():
		return
	Session.user_id = str(cfg.get("user_id", "arena_tester_01"))
	Session.username = str(cfg.get("username", "tester"))
	Session.nickname = str(cfg.get("nickname", "ArenaTester"))
	Session.is_2p = bool(cfg.get("is_2p", false))
	Session.selected_server_id = str(cfg.get("selected_server_id", "srv_hn"))
	Session.selected_channel_id = str(cfg.get("selected_channel_id", "ch_td_01"))
	Session.active_room_id = int(cfg.get("active_room_id", 999))
	Session.room_title = str(cfg.get("room_title", "Dau Truong"))
	Session.game_mode = str(cfg.get("game_mode", "normal"))
	Session.selected_component_id = int(cfg.get("selected_component_id", 0))
	Session.selected_map = str(cfg.get("selected_map", "Village10"))
	Session.selected_char = str(cfg.get("selected_char", "Character/C00"))
	Session.team_color_idx = int(cfg.get("team_color_idx", 0))

func _find_map_view() -> Node2D:
	if _stage_node == null:
		return null
	var clip: Node = _stage_node.get_node_or_null("PlayfieldClip")
	if clip != null and clip.get_child_count() > 0:
		return clip.get_child(0) as Node2D
	return null

func _seed_match_items() -> void:
	var mv: Node2D = _find_map_view()
	if mv == null:
		return
	mv.bot_ai_enabled = bool(_cfg.get("bot_ai_enabled", false))
	mv.spawn_p2_enabled = bool(_cfg.get("spawn_p2_enabled", false))
	mv.spawn_monsters_enabled = bool(_cfg.get("spawn_monsters_enabled", false))

	# Remove any NPC / Bot P2 spawned before deferred seed if spawn_p2_enabled is false
	if not mv.spawn_p2_enabled:
		for idx in range(mv._players.size() - 1, 0, -1):
			var npc: Variant = mv._players[idx]
			if is_instance_valid(npc):
				(npc as Node).queue_free()
			mv._players.remove_at(idx)
	if not mv.spawn_monsters_enabled:
		for m in mv._monsters:
			if is_instance_valid(m):
				(m as Node).queue_free()
		mv._monsters.clear()

	# Equip P1 personal bar items (keys 1..6) as if equipped in MyPage / Prepare
	if mv._players.size() > 0:
		var p1: Variant = mv._players[0]
		for code_v in _cfg.get("personal_bar_items", []):
			p1.apply_item(str(code_v))

	# Spawn active items naturally onto open ground cells (avoiding player spawn cells)
	var occupied: Dictionary = {}
	for pl in mv._players:
		if pl != null:
			occupied[pl.cell] = true
	var open_cells: Array[Vector2i] = []
	for y in range(mv._rows):
		for x in range(mv._cols):
			var c := Vector2i(x, y)
			if not occupied.has(c) and mv.get_tile_kind(x, y) == 0:
				open_cells.append(c)
	var spawn_list: Array = _cfg.get("map_spawn_items", [])
	for i in range(mini(spawn_list.size(), open_cells.size())):
		mv.spawn_floating_item(open_cells[i], str(spawn_list[i]))
