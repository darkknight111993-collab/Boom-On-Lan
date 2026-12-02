class_name CMonsterComponent
extends "res://scripts/modes/c_component.gd"

## Monster Arena / StageClear / Boss / Season 2 game mode component.
## Ported from CA.exe CMonsterComponent (0xe412e4) & CStageClearComponent (0xe3e894).

signal stage_cleared(win_team: int)
signal trigger_dispatched(trigger_name: String, source: Node)

const CStageClearScriptClass = preload("res://scripts/modes/c_stage_clear_script.gd")
const CGOBossMonClass = preload("res://scripts/objects/cgo_boss_mon.gd")

var stage_script: CStageClearScriptClass = null
var active_monsters: Array = []
var total_killed: int = 0
var is_stage_cleared: bool = false
var stage_index: int = 0
var is_final_stage: bool = true
var next_stage_code: String = ""
var _next_instance_id: int = 1

func _init(p_component_id: int = MODE_STAGE_CLEAR, p_stage: Node = null) -> void:
	super._init(p_component_id, p_stage)
	stage_script = CStageClearScriptClass.new()

func configure_stage_progression(p_stage_index: int, p_next_stage_code: String) -> void:
	# Mirrors CA.exe CStageClearComponent this[14] (stage_index) & this[15] (is_final_stage, 0x7560FB)
	stage_index = maxi(0, p_stage_index)
	next_stage_code = p_next_stage_code.strip_edges()
	is_final_stage = next_stage_code.is_empty()

func has_next_stage() -> bool:
	return not is_final_stage and not next_stage_code.is_empty()

func load_script_xml(xml_text: String, mon_level: int = 1, difficulty: int = 0) -> bool:
	active_monsters.clear()
	total_killed = 0
	is_stage_cleared = false
	_next_instance_id = 1
	return stage_script.parse_xml(xml_text, mon_level, difficulty)

var grid_cols: int = 15
var grid_rows: int = 13

func create_monster_node(obj_def: Dictionary) -> CGOBossMonClass:
	var mon: CGOBossMonClass = CGOBossMonClass.new()
	mon.setup_from_script(obj_def, _next_instance_id, grid_cols, grid_rows)
	_next_instance_id += 1
	active_monsters.append(mon)
	return mon

func spawn_start_monsters(add_node_cb: Callable) -> Array:
	var spawned: Array = []
	if stage_script == null:
		return spawned
	for obj_def in stage_script.get_start_objects():
		var mon := create_monster_node(obj_def)
		if add_node_cb.is_valid():
			add_node_cb.call(mon)
		spawned.append(mon)
	return spawned

func spawn_class_monsters(obj_class: int, spawn_cell: Vector2i, add_node_cb: Callable) -> Array:
	var spawned: Array = []
	if stage_script == null or active_monsters.size() >= 18:
		return spawned
	var defs := stage_script.get_objects_by_class(obj_class)
	if defs.is_empty():
		return spawned
	var def_copy: Dictionary = defs[0].duplicate(true)
	var info: Dictionary = def_copy.get("init_info", {})
	info["pos"] = spawn_cell
	def_copy["init_info"] = info
	var mon := create_monster_node(def_copy)
	if add_node_cb.is_valid():
		add_node_cb.call(mon)
	spawned.append(mon)
	return spawned

func on_monster_damaged(mon: Node) -> void:
	if mon == null:
		return
	var is_b := bool(mon.get("is_boss"))
	if is_b:
		dispatch_trigger("bossdamaged", mon)
	else:
		dispatch_trigger("damaged", mon)
	dispatch_trigger("monhpchanged", mon)

func on_monster_angered(mon: Node) -> void:
	dispatch_trigger("bossanger", mon)

func on_monster_died(mon: Node) -> void:
	if mon == null:
		return
	active_monsters.erase(mon)
	total_killed += 1
	if total_killed == 1:
		dispatch_trigger("firstmondie", mon)
	if active_monsters.size() == 1:
		dispatch_trigger("lastmonleft", mon)

	# Check classalldie
	var dead_cls := int(mon.get("obj_class"))
	var any_same_cls := false
	for m in active_monsters:
		if is_instance_valid(m) and bool(m.get("alive")) and int(m.get("obj_class")) == dead_cls:
			any_same_cls = true
			break
	if not any_same_cls:
		dispatch_trigger("classalldie", mon)

	# Check stage clear (all required monsters/bosses dead)
	if not is_stage_cleared and get_alive_count() == 0:
		is_stage_cleared = true
		stage_cleared.emit(0)

func get_alive_count() -> int:
	# CA.exe sub_726C5C: monsters with noinfluencegameend="true" do not block stage clear
	var cnt := 0
	for m in active_monsters:
		if is_instance_valid(m) and bool(m.get("alive")) and not bool(m.get("no_influence_game_end")):
			cnt += 1
	return cnt

func on_pre_match_end_survivor(_bomber: Node) -> bool:
	# CA.exe CMonsterComponent::OnPreMatchEndSurvivor (0x7B5B5D, vtable[+100]): suppress Classic alive_teams <= 1 finish
	return true

func on_match_end(players: Array, win_team: int) -> void:
	# Rescue trapped winners, dismount mounts & cheer on StageClear win (0x709969 / 0x7190C6)
	if not is_stage_cleared or win_team < 0:
		return
	for pl in players:
		if pl == null or not bool(pl.alive):
			continue
		if bool(pl.in_bubble):
			pl.rescue()
		if pl.mount != null:
			pl.destroy_mount()
		pl.cheer()

func check_match_end(players: Array, remaining_ms: int) -> Dictionary:
	# CA.exe CStageClearComponent::Update (0x755C72 -> 0x75535F -> 0x726C5C)
	if is_stage_cleared:
		var win_t := 0
		for pl in players:
			if pl != null:
				win_t = int(pl.team_id)
				break
		if has_next_stage():
			return {"ended": true, "win_team": win_t, "reason": "next_stage", "next_stage": next_stage_code}
		return {"ended": true, "win_team": win_t, "reason": "stage_clear"}
	var alive_players := 0
	for pl in players:
		if pl != null and bool(pl.alive):
			alive_players += 1
	if not players.is_empty() and alive_players == 0:
		return {"ended": true, "win_team": -1, "reason": "all_players_dead"}
	if remaining_ms <= 0:
		return {"ended": true, "win_team": -1, "reason": "time_over"}
	return {"ended": false, "win_team": -1, "reason": ""}

func dispatch_trigger(trigger_name: String, source: Node = null) -> void:
	trigger_dispatched.emit(trigger_name, source)
	for m in active_monsters:
		if is_instance_valid(m) and bool(m.get("alive")) and m.has_method("fire_trigger"):
			m.fire_trigger(trigger_name)
