class_name CGOBossMon
extends "res://scripts/objects/cgo_npc_basic_mon.gd"

## Script-driven Monster & Boss runtime (CGONpcBasicMon / CGONpcBossMon / BM00..BM08).
## Drives <StageClearScript> ActionLists with CPatternHandler AI, multi-HP anger phase,
## HP gagebar rendering, multi-tile hitbox, and CNpcCollideStrategy overrides.

signal boss_angered(mon: CGOBossMon)
signal boss_damaged(mon: CGOBossMon, hp_left: int)
signal create_object_requested(obj_class: int, spawn_cell: Vector2i)
signal attack_requested(mon: CGOBossMon, attack_info: Dictionary)
signal order_script_requested(target_class: int, action_list_name: String)
signal say_requested(mon: CGOBossMon, text: String)
signal shell_kicked(mon: CGOBossMon, pos: Vector2)

const CStageClearScriptClass = preload("res://scripts/modes/c_stage_clear_script.gd")
const CPatternHandlerClass = preload("res://scripts/objects/c_pattern_handler.gd")
const CGameObjectTemplateLibClass = preload("res://scripts/object_table.gd")

var instance_id: int = 0
var npc_type: String = "BasicMon"
var npc_type_id: int = 5
var obj_class: int = 0
var is_boss: bool = false
var no_influence_game_end: bool = false
var anger_hp: int = 0
var is_angry: bool = false
var show_gagebar: bool = false
var has_gagebar_pos: bool = false
var gagebar_pos: Vector2i = Vector2i.ZERO
var collision_size: Vector2i = Vector2i(40, 40)
var fire_pos: Dictionary = {"left": -1, "top": -1, "right": 1, "bottom": 1}
# CA.exe CMovable::m_passFlags (0x95191B / 0x72C0DF): true (1) = BLOCKED, false (0) = PASSABLE
var pass_box: bool = true
var pass_static: bool = true
var pass_bomb: bool = true
# CA.exe CGONpcObject CollisionAttr (0x5B9646: default [1, 1, 1, 1])
var collide_user: bool = true
var collide_bomb: bool = true
var collide_flames: bool = true
var collide_mon: bool = true
var touch_damage: int = 1 # CA.exe sub_75DF90 (this + 1228, used by CGORPGBomber sub_7AF8E3)
var mode_id: int = 14     # 14=StageClear (sub_5AF0BD), 17=RPG (sub_7AF8E3), 22=Season2 (sub_7D737F)
var movable_area_enabled: bool = false
var movable_area_left: int = 0
var movable_area_top: int = 0
var movable_area_right: int = 0
var movable_area_bottom: int = 0
var ot_image_name: String = ""
var ot_states: Array = []
var sound_ids: Dictionary = {} # Per-family SoundTable wave IDs (InitSounds 0x75AE75..0x7D92C9)
var _ot_tick_acc: float = 0.0
var _ot_ticks: int = 0
var _die_duration: float = 0.7
var _move_sfx_playing: bool = false
var script_state: int = 0 # Used by CNpcCollideStrategy overrides
var additional_defense_percent: int = 0
var _freeze_timer: float = 0.0
var _shell_slide_dir: int = -1
const SHELL_SLIDE_SPEED := 360.0

var triggers: Dictionary = {}
var action_lists: Dictionary = {}
var current_list_name: String = ""
var current_action_idx: int = 0
var action_timer: float = 0.0
var hit_invuln_timer: float = 0.0
var hit_flash_timer: float = 0.0

# Active pattern state
var active_pattern_func: String = "free"
var active_pattern_event: String = "none"
var active_user_dist: int = 6
var active_defense_rect: Rect2i = Rect2i(0, 0, 15, 13)
var _prev_open_count: int = -1
var _last_decision_cell: Vector2i = Vector2i(-1, -1)
var _is_waiting: bool = false
var _scripted_move_steps: int = 0
var _scripted_move_dir: int = -1
var _scripted_move_target: Vector2i = Vector2i(-1, -1)
var trigger_options: Dictionary = {}
var last_say_text: String = ""

# Optional HP bar UI:
# - Boss (sub_75FBEA @ 0x75fc19/0x75fc2c): Monster/BM00_gagebar (86x11 frame, 82px inner fill)
# - Small monster (sub_75EF83 @ 0x75f0c5/0x75f0dc): Monster/mon_gagebar (42x11 frame, 38px inner fill)
const GAGEBAR_SMALL_WIDTH := 38
const GAGEBAR_BOSS_WIDTH := 82
var _hp_bar_sp_bg: Sprite2D = null
var _hp_bar_sp_fill: Sprite2D = null
var _hp_bar_bg: ColorRect = null
var _hp_bar_fill: ColorRect = null

func setup_from_script(obj_def: Dictionary, p_instance_id: int = 0, p_cols: int = 15, p_rows: int = 13) -> void:
	instance_id = p_instance_id
	grid_cols = maxi(1, p_cols)
	grid_rows = maxi(1, p_rows)
	active_defense_rect = Rect2i(0, 0, grid_cols, grid_rows)
	var info: Dictionary = obj_def.get("init_info", {})
	npc_type = String(info.get("type", "BasicMon"))
	npc_type_id = int(info.get("npc_type_id", CStageClearScriptClass.get_npc_type_id(npc_type)))
	obj_class = int(info.get("obj_class", 0))
	is_boss = bool(info.get("is_boss", false))
	no_influence_game_end = bool(info.get("no_influence_game_end", false))
	anger_hp = int(info.get("anger_hp", 0))
	is_angry = false
	show_gagebar = bool(info.get("show_gagebar", false))
	has_gagebar_pos = bool(info.get("has_gagebar_pos", false))
	gagebar_pos = info.get("gagebar_pos", Vector2i.ZERO)
	collision_size = info.get("collision_size", Vector2i(40, 40))
	fire_pos = (info.get("fire_pos", {"left": -1, "top": -1, "right": 1, "bottom": 1}) as Dictionary).duplicate()
	pass_box = bool(info.get("pass_box", true))
	pass_static = bool(info.get("pass_static", true))
	pass_bomb = bool(info.get("pass_bomb", true))
	collide_user = bool(info.get("collide_user", true))
	collide_bomb = bool(info.get("collide_bomb", true))
	collide_flames = bool(info.get("collide_flames", true))
	collide_mon = bool(info.get("collide_mon", true))
	touch_damage = maxi(1, int(info.get("damage", 1)))
	touch_damage_lethal = true # CA.exe CGOStageClearBomber/CGOMonGameBomber sub_5AF0BD -> sub_71538D (instant kill)
	var ma: Dictionary = info.get("movable_area", {})
	movable_area_enabled = bool(ma.get("enabled", false))
	movable_area_left = int(ma.get("left", 0))
	movable_area_top = int(ma.get("top", 0))
	movable_area_right = int(ma.get("right", 0))
	movable_area_bottom = int(ma.get("bottom", 0))
	ot_image_name = String(info.get("image", ""))
	ot_states = get_monster_ot_states(ot_image_name)
	sound_ids = resolve_sound_table(npc_type, ot_image_name, is_boss)
	_ot_tick_acc = 0.0
	_ot_ticks = 0
	var die_st := _find_ot_state("die", MON_DIR_NAMES[dir])
	_die_duration = maxf(0.7, _calc_ot_state_seconds(die_st)) if not die_st.is_empty() else 0.7
	triggers = (obj_def.get("triggers", {}) as Dictionary).duplicate(true)
	action_lists = (obj_def.get("action_lists", {}) as Dictionary).duplicate(true)

	var prefix: String = String(info.get("sprite_prefix", "SM01"))
	var pos: Vector2i = info.get("pos", Vector2i(7, 6))
	var init_hp: int = maxi(1, int(info.get("max_hp", 1)))
	var init_speed: float = 68.0 if is_boss else 84.0
	setup(prefix, clampi(pos.x, 0, grid_cols - 1), clampi(pos.y, 0, grid_rows - 1), init_speed, "Item/Bomb", init_hp)
	allow_random_turns = false
	mon_name = npc_type
	_build_hp_bar()
	_update_hp_bar()
	_play_sfx_slot("appear")

	if triggers.has("default"):
		start_action_list(String(triggers["default"]))

func get_gagebar_local_pos() -> Vector2:
	# CA.exe sub_75FC4B (0x75fd5c / 0x75fd76): (pos.x + gagebarPos.x, pos.y - gagebarPos.y)
	if has_gagebar_pos:
		return Vector2(float(gagebar_pos.x), -float(gagebar_pos.y))
	return Vector2(0.0, -float(maxi(collision_size.y, 48)) - 22.0)

func _get_gagebar_sprite_path() -> String:
	return "Monster/BM00_gagebar" if is_boss else "Monster/mon_gagebar"

func _get_gagebar_inner_width() -> int:
	return GAGEBAR_BOSS_WIDTH if is_boss else GAGEBAR_SMALL_WIDTH

func _build_hp_bar() -> void:
	if not show_gagebar:
		return
	var bar_pos := get_gagebar_local_pos()
	var g_path := _get_gagebar_sprite_path()
	var inner_w := _get_gagebar_inner_width()
	var sdb: Object = _get_sprite_db()
	if sdb != null:
		var f0: Dictionary = sdb.get_frame(g_path, 0)
		var f1: Dictionary = sdb.get_frame(g_path, 1)
		if not f0.is_empty() and f0.get("texture") != null and not f1.is_empty() and f1.get("texture") != null:
			if _hp_bar_sp_bg == null:
				_hp_bar_sp_bg = Sprite2D.new()
				_hp_bar_sp_bg.centered = false
				_hp_bar_sp_bg.texture = f0.texture
				_hp_bar_sp_bg.position = bar_pos
				_hp_bar_sp_bg.z_as_relative = false
				_hp_bar_sp_bg.z_index = Z_HUD_BASE + 20
				add_child(_hp_bar_sp_bg)

				_hp_bar_sp_fill = Sprite2D.new()
				_hp_bar_sp_fill.centered = false
				_hp_bar_sp_fill.texture = f1.texture
				_hp_bar_sp_fill.position = Vector2(2.0, 2.0) # 0x75fe04 / 0x75fe07: +2, +2
				_hp_bar_sp_bg.add_child(_hp_bar_sp_fill)
			return
	if _hp_bar_bg == null:
		_hp_bar_bg = ColorRect.new()
		_hp_bar_bg.color = Color(0.08, 0.08, 0.12, 0.85)
		_hp_bar_bg.position = bar_pos
		_hp_bar_bg.size = Vector2(float(inner_w + 4), 11.0)
		_hp_bar_bg.z_as_relative = false
		_hp_bar_bg.z_index = Z_HUD_BASE + 20
		add_child(_hp_bar_bg)

		_hp_bar_fill = ColorRect.new()
		_hp_bar_fill.color = Color(0.95, 0.25, 0.2, 1.0)
		_hp_bar_fill.position = Vector2(2.0, 2.0)
		_hp_bar_fill.size = Vector2(float(inner_w), 7.0)
		_hp_bar_bg.add_child(_hp_bar_fill)

func _update_hp_bar() -> void:
	var inner_w := _get_gagebar_inner_width()
	var fill_px: int = inner_w if hp >= max_hp else clampi(int((float(hp) / float(maxi(1, max_hp))) * float(inner_w)), 0, inner_w)
	if _hp_bar_sp_bg != null and _hp_bar_sp_fill != null:
		_hp_bar_sp_bg.visible = alive and show_gagebar and hp > 0
		_hp_bar_sp_fill.visible = fill_px > 0
		_hp_bar_sp_fill.scale = Vector2(float(fill_px), 1.0)
		var sdb: Object = _get_sprite_db()
		if sdb != null:
			var f_fill: Dictionary = sdb.get_frame(_get_gagebar_sprite_path(), 2 if is_angry else 1)
			if not f_fill.is_empty() and f_fill.get("texture") != null:
				_hp_bar_sp_fill.texture = f_fill.texture
		return
	if _hp_bar_bg == null or _hp_bar_fill == null:
		return
	_hp_bar_bg.visible = alive and show_gagebar and hp > 0
	_hp_bar_fill.size.x = float(fill_px)
	_hp_bar_fill.color = Color(1.0, 0.45, 0.1, 1.0) if is_angry else Color(0.95, 0.22, 0.2, 1.0)

func start_action_list(list_name: String) -> void:
	if not action_lists.has(list_name):
		return
	current_list_name = list_name
	current_action_idx = 0
	action_timer = 0.0
	_is_waiting = false
	_begin_current_action()

func fire_trigger(trigger_name: String) -> bool:
	var key := trigger_name.strip_edges().to_lower()
	if triggers.has(key):
		start_action_list(String(triggers[key]))
		return true
	return false

func _begin_current_action() -> void:
	if current_list_name.is_empty() or not action_lists.has(current_list_name):
		return
	var al: Dictionary = action_lists[current_list_name]
	var acts: Array = al.get("actions", [])
	while current_action_idx < acts.size():
		var act: Dictionary = acts[current_action_idx]
		var act_name: String = String(act.get("name", ""))
		match act_name:
			"wait":
				var ms := maxi(100, int(act.get("time", "500")))
				action_timer = float(ms) / 1000.0
				_is_waiting = true
				return
			"setstate":
				if act.has("speed"):
					var spd := float(act.get("speed", "4"))
					move_speed = clampf(spd * (1000.0 / 30.0), 32.0, 280.0)
				if act.has("anger"):
					is_angry = CStageClearScriptClass._parse_bool_attr(String(act.get("anger", "0")), false)
					_update_hp_bar()
				if act.has("additionaldefensepercent"):
					additional_defense_percent = clampi(int(act.get("additionaldefensepercent", "0")), 0, 100)
				current_action_idx += 1
			"pattern":
				active_pattern_func = String(act.get("func", "free")).to_lower()
				active_pattern_event = String(act.get("event", "none")).to_lower()
				active_user_dist = int(act.get("userdist", "6"))
				var dur := CStageClearScriptClass.parse_duration_range(String(act.get("duration", "2000")))
				var dur_ms := dur.x if dur.y <= dur.x else randi_range(dur.x, dur.y)
				action_timer = maxf(0.25, float(dur_ms) / 1000.0)
				_is_waiting = false
				return
			"createobj":
				var target_cls := int(act.get("class", "0"))
				if target_cls > 0:
					create_object_requested.emit(target_cls, cell)
				current_action_idx += 1
			"attack":
				var afunc := String(act.get("func", "direction")).to_lower()
				action = "attack"
				if afunc == "roll" or afunc == "directattack":
					var rush_spd := float(act.get("speed", "7"))
					move_speed = clampf(rush_spd * (1000.0 / 30.0), 80.0, 280.0)
					_scripted_move_target = Vector2i(-1, -1)
					_scripted_move_dir = -1
					_scripted_move_steps = 0
					var dir_str := String(act.get("direction", "")).to_lower()
					if not dir_str.is_empty():
						dir = _parse_dir_name(dir_str, dir)
						_scripted_move_dir = dir
					elif act.has("dest"):
						var d_val := int(act.get("dest", "0"))
						if d_val != 0:
							if dir == 0 or dir == 1:
								dir = 0 if d_val > 0 else 1
							else:
								dir = 3 if d_val > 0 else 2
							_scripted_move_dir = dir
							_scripted_move_steps = absi(d_val)
							_last_decision_cell = Vector2i(-1, -1)
					action_timer = maxf(0.4, (float(_scripted_move_steps) * float(CELL_SIZE)) / move_speed + 0.15) if _scripted_move_steps > 0 else 0.8
					_is_waiting = false
					return
				else:
					action_timer = 0.45
					_is_waiting = true
				var attack_info := {
					"func": afunc,
					"power": maxi(1, int(act.get("power", "2"))),
					"pos": String(act.get("pos", act.get("pos00", ""))),
					"dest": String(act.get("dest", "")).to_lower(),
					"direction": String(act.get("direction", "")).to_lower(),
					"dist": maxi(1, int(act.get("dist", "2"))),
					"forwarddistance": int(act.get("forwarddistance", "0")),
					"damage": int(act.get("damage", "1")),
					"stuntime": int(act.get("stuntime", "0")),
					"length": maxi(1, int(act.get("length", "3"))),
					"class": int(act.get("class", "0")),
					"num": maxi(1, int(act.get("num", "1"))),
					"cell": cell,
					"dir": dir,
					"fire_pos": fire_pos,
				}
				attack_requested.emit(self, attack_info)
				return
			"turn":
				dir = _parse_dir_name(String(act.get("direction", "")), dir)
				current_action_idx += 1
			"move":
				var mfunc := String(act.get("func", "")).to_lower()
				var t_ms := maxi(100, int(act.get("timeout", "1000")))
				action_timer = float(t_ms) / 1000.0
				_is_waiting = false
				var has_pos_target := (mfunc in ["absolute", "absolute2", "relative"] and act.has("pos")) or (mfunc == "absolutex" and act.has("posx")) or (mfunc == "absolutey" and act.has("posy"))
				if has_pos_target and not act.has("direction"):
					var tgt := cell
					if mfunc == "absolute" or mfunc == "absolute2":
						tgt = CStageClearScriptClass.parse_pos_attr(String(act.get("pos", "%d,%d" % [cell.x, cell.y])))
					elif mfunc == "relative":
						tgt = cell + CStageClearScriptClass.parse_pos_attr(String(act.get("pos", "0,0")))
					elif mfunc == "absolutex":
						tgt = Vector2i(int(act.get("posx", str(cell.x))), cell.y)
					elif mfunc == "absolutey":
						tgt = Vector2i(cell.x, int(act.get("posy", str(cell.y))))
					_scripted_move_target = Vector2i(clampi(tgt.x, 0, grid_cols - 1), clampi(tgt.y, 0, grid_rows - 1))
					_scripted_move_dir = -1
					_scripted_move_steps = 0
					_last_decision_cell = Vector2i(-1, -1)
				else:
					var m_dir := _parse_dir_name(String(act.get("direction", "")), dir)
					dir = m_dir
					_scripted_move_dir = m_dir
					_scripted_move_steps = maxi(1, int(act.get("len", "1")))
					_scripted_move_target = Vector2i(-1, -1)
					_last_decision_cell = cell
				return
			"playanim":
				var pfunc := String(act.get("func", "playandwait")).to_lower()
				var ani := String(act.get("anitype", "attack")).to_lower()
				var cnt := maxi(1, int(act.get("count", "1")))
				var target_act := "attack"
				if ani.contains("angry") or ani.contains("anger"):
					target_act = "anger"
				elif ani == "beforeattack2" or ani == "beforeattack3":
					target_act = ani
				elif ani.contains("beforeattack"):
					target_act = "beforeattack"
				elif ani == "attack2" or ani == "attack3":
					target_act = ani
				elif ani == "afterattack":
					target_act = "afterattack"
				elif ani == "bossappear":
					target_act = "appear"
					visible = true
				elif ani == "bossdisappear":
					target_act = "disappear"
				elif ani.contains("damage"):
					target_act = "damage"
				if pfunc != "waitonly":
					_set_mon_action(target_act)
				if pfunc == "playonly":
					_is_waiting = false
					current_action_idx += 1
					continue
				var st_ani := _find_ot_state(target_act, MON_DIR_NAMES[dir])
				if not st_ani.is_empty():
					action_timer = maxf(0.15, float(cnt) * _calc_ot_state_seconds(st_ani))
				else:
					action_timer = float(cnt) * 0.30
				_is_waiting = true
				return
			"say":
				var txt := String(act.get("say01", act.get("text", "")))
				if not txt.is_empty():
					last_say_text = txt
					say_requested.emit(self, txt)
				current_action_idx += 1
			"dropitem":
				var prob := clampi(int(act.get("prob", "100")), 0, 100)
				if prob >= 100 or (randi() % 100) < prob:
					var cnt := maxi(1, int(act.get("dropitemcount", "1")))
					var rad := maxi(0, int(act.get("radius", "0")))
					var tbl := String(act.get("tablename", ""))
					var explicit_item := String(act.get("item", ""))
					for _di in range(cnt):
						var code := explicit_item if not explicit_item.is_empty() else _resolve_drop_table_item(tbl, drop_item_code)
						var ox := randi_range(-rad, rad) if rad > 0 else 0
						var oy := randi_range(-rad, rad) if rad > 0 else 0
						var dc := Vector2i(clampi(cell.x + ox, 0, grid_cols - 1), clampi(cell.y + oy, 0, grid_rows - 1))
						drop_spawned.emit(code, dc)
				current_action_idx += 1
			"settriggeroption":
				var t_key := String(act.get("trigger", "")).strip_edges().to_lower()
				if not t_key.is_empty():
					trigger_options[t_key] = _parse_option_kv(String(act.get("option", "")))
				current_action_idx += 1
			"specialattack":
				action = "attack"
				action_timer = 0.35
				_is_waiting = true
				attack_requested.emit(self, {
					"func": "specialattack",
					"type": int(act.get("type", "0")),
					"power": maxi(1, int(act.get("power", "2"))),
					"cell": cell,
					"dir": dir,
					"fire_pos": fire_pos,
				})
				return
			"createmonmissile":
				var ang_deg := float(act.get("angle", "0"))
				attack_requested.emit(self, {
					"func": "createmonmissile",
					"missiletype": int(act.get("missiletype", "5")),
					"power": maxi(1, int(act.get("damage", "1"))),
					"speed": float(act.get("speed", "5")),
					"maxmovelen": float(act.get("maxmovelen", "300")),
					"angle": ang_deg,
					"cell": cell,
					"dir": dir,
					"fire_pos": fire_pos,
				})
				if int(act.get("continuouslyaction", "0")) != 0:
					current_action_idx += 1
				else:
					action_timer = 0.25
					_is_waiting = true
					return
			"orderscript":
				var tgt_cls := int(act.get("class", "0"))
				var tgt_list := String(act.get("actionlist", act.get("list", "")))
				if not tgt_list.is_empty():
					order_script_requested.emit(tgt_cls, tgt_list)
				current_action_idx += 1
			"appear":
				visible = true
				_set_mon_action("appear")
				current_action_idx += 1
			"disappear":
				_set_mon_action("disappear")
				visible = false
				current_action_idx += 1
			"transfer":
				if act.has("pos"):
					var tp := CStageClearScriptClass.parse_pos_attr(String(act.get("pos", "")))
					set_cell(clampi(tp.x, 0, grid_cols - 1), clampi(tp.y, 0, grid_rows - 1))
				current_action_idx += 1
			"suicide":
				die()
				return
			_:
				current_action_idx += 1

	# Finished list: loop or chain to "next"
	var next_list := String(al.get("next", ""))
	if not next_list.is_empty() and action_lists.has(next_list):
		current_list_name = next_list
		current_action_idx = 0
		_is_waiting = false
		action_timer = 0.05
	else:
		_is_waiting = false

func step_script_ai(delta: float, is_cell_blocked: Callable, players: Array = [], monsters: Array = []) -> void:
	if hit_invuln_timer > 0.0:
		hit_invuln_timer = maxf(0.0, hit_invuln_timer - delta)
	if hit_flash_timer > 0.0:
		hit_flash_timer = maxf(0.0, hit_flash_timer - delta)
		if sp_visual != null:
			sp_visual.modulate = Color(1.0, 0.5, 0.5, 1.0) if hit_flash_timer > 0.0 else Color.WHITE

	if not alive:
		_stop_move_loop()
		die_timer += delta
		_ot_tick_acc += delta
		while _ot_tick_acc >= 0.03:
			_ot_tick_acc -= 0.03
			_ot_ticks += 1
		_update_visuals()
		_update_hp_bar()
		if die_timer >= _die_duration:
			if drop_item_code != "" and randf() <= drop_chance:
				drop_spawned.emit(drop_item_code, cell)
			monster_died.emit(self, cell)
			queue_free()
		return

	_ot_tick_acc += delta
	while _ot_tick_acc >= 0.03:
		_ot_tick_acc -= 0.03
		_ot_ticks += 1

	# Check dynamic trigger options (e.g. setTriggerOption trigger="approach" option="dist=5")
	if trigger_options.has("approach") and triggers.has("approach"):
		var opt: Dictionary = trigger_options["approach"]
		var dist_lim := int(opt.get("dist", "0"))
		if dist_lim > 0:
			for p in players:
				var pd: Dictionary = p
				if not bool(pd.get("alive", true)):
					continue
				var pc: Vector2i = pd.get("cell", cell)
				if maxi(absi(pc.x - cell.x), absi(pc.y - cell.y)) <= dist_lim:
					trigger_options.erase("approach")
					fire_trigger("approach")
					break

	if _shell_slide_dir >= 0:
		_stop_move_loop()
		var s_step := SHELL_SLIDE_SPEED * delta
		var res := clamp_move_simple(position - map_origin, _shell_slide_dir, s_step, grid_cols, grid_rows, is_cell_blocked)
		position = map_origin + (res["pos"] as Vector2)
		var nc := clampi(int(round((position.x - map_origin.x) / float(CELL_SIZE))), 0, grid_cols - 1)
		var nr := clampi(int(round((position.y - map_origin.y - 39.0) / float(CELL_SIZE))), 0, grid_rows - 1)
		if nc != cell.x or nr != cell.y:
			cell = Vector2i(nc, nr)
		_update_visuals()
		_update_hp_bar()
		var my_center := position + Vector2(20.0, -20.0)
		for mt in monsters:
			var other: Variant = mt.get("node", null) if mt is Dictionary else mt
			if other != null and is_instance_valid(other) and other != self and bool(other.get("alive")):
				var o_pos: Vector2 = other.position + Vector2(20.0, -20.0)
				var o_sz: Vector2i = other.get("collision_size") if other.get("collision_size") is Vector2i else Vector2i(40, 40)
				if absf(my_center.x - o_pos.x) < maxf(24.0, float(o_sz.x) * 0.5) and absf(my_center.y - o_pos.y) < maxf(24.0, float(o_sz.y) * 0.5):
					# shortcut: server-side ram damage is server-only (0x73F353/0x9522DE), using 3 HP for offline parity; upgrade if golden value recorded
					if other.has_method("take_damage"):
						other.take_damage(3)
					_end_shell_slide()
					return
		if bool(res["blocked"]):
			_end_shell_slide()
		return

	if _freeze_timer > 0.0:
		_freeze_timer = maxf(0.0, _freeze_timer - delta)
		_stop_move_loop()
		_update_visuals()
		_update_hp_bar()
		if _freeze_timer <= 0.0:
			script_state = 0
			_is_waiting = false
			_set_mon_action("walk")
			fire_trigger("selfreleased")
		return

	if not current_list_name.is_empty():
		action_timer -= delta
		if action_timer <= 0.0:
			_set_mon_action("walk")
			_scripted_move_steps = 0
			_scripted_move_dir = -1
			_scripted_move_target = Vector2i(-1, -1)
			current_action_idx += 1
			_begin_current_action()

	if _is_waiting:
		_stop_move_loop()
		if action == "walk":
			action = "stop"
		_update_visuals()
		_update_hp_bar()
		return
	if action == "stop":
		_set_mon_action("walk")
	_start_move_loop()

	# Decide direction at tile center using scripted move or exact CPatternHandler algorithms
	var anchor_curr := get_cell_anchor(cell.x, cell.y)
	var step := move_speed * delta
	var near_center := absf(position.x - anchor_curr.x) <= step + 2.0 and absf(position.y - anchor_curr.y) <= step + 2.0
	if near_center and _scripted_move_target.x >= 0 and cell == _scripted_move_target:
		_scripted_move_target = Vector2i(-1, -1)
		action_timer = 0.0
	if near_center and cell != _last_decision_cell:
		_last_decision_cell = cell
		if _scripted_move_target.x >= 0:
			var tgt_px := get_cell_anchor(_scripted_move_target.x, _scripted_move_target.y)
			var pat_t := CPatternHandlerClass.step_chase(cell, position, CPatternHandlerClass.from_bomber_dir(dir), [{"cell": _scripted_move_target, "pos": tgt_px, "alive": true}], 0, is_cell_blocked, grid_cols, grid_rows)
			if pat_t >= 0:
				dir = CPatternHandlerClass.to_bomber_dir(pat_t)
		elif _scripted_move_steps > 0 and _scripted_move_dir >= 0:
			dir = _scripted_move_dir
			_scripted_move_steps -= 1
			if _scripted_move_steps <= 0:
				_scripted_move_dir = -1
				action_timer = 0.0
		else:
			var pat_dir := CPatternHandlerClass.from_bomber_dir(dir)
			var chosen := -1
			match active_pattern_event:
				"chase":
					chosen = CPatternHandlerClass.step_chase(cell, position, pat_dir, players, active_user_dist, is_cell_blocked, grid_cols, grid_rows)
				"avoid":
					chosen = CPatternHandlerClass.step_avoid(cell, pat_dir, players, is_cell_blocked, grid_cols, grid_rows)
				"defense":
					chosen = CPatternHandlerClass.step_defense(cell, pat_dir, active_defense_rect, is_cell_blocked, null, grid_cols, grid_rows)
				"monchase":
					chosen = CPatternHandlerClass.step_mon_chase(instance_id, cell, position, pat_dir, monsters, active_user_dist, is_cell_blocked, grid_cols, grid_rows)
			if chosen < 0:
				if active_pattern_func == "line":
					chosen = CPatternHandlerClass.step_line(cell, pat_dir, is_cell_blocked, null, grid_cols, grid_rows)
				else:
					var res := CPatternHandlerClass.step_free(cell, pat_dir, _prev_open_count, is_cell_blocked, null, grid_cols, grid_rows)
					chosen = int(res["dir"])
					_prev_open_count = int(res["open_count"])
			dir = CPatternHandlerClass.to_bomber_dir(chosen)

	step_ai(delta, is_cell_blocked)
	_update_hp_bar()

static func _parse_dir_name(dir_str: String, fallback: int = 0) -> int:
	match dir_str.strip_edges().to_lower():
		"down": return 0
		"up": return 1
		"left": return 2
		"right": return 3
		_: return fallback

static func _parse_option_kv(opt_str: String) -> Dictionary:
	var out: Dictionary = {}
	for part in opt_str.split(",", false):
		var kv := part.split("=", false)
		if kv.size() >= 2:
			out[kv[0].strip_edges().to_lower()] = kv[1].strip_edges()
	return out

static func _resolve_drop_table_item(table_name: String, fallback: String = "Item/ItemBomb") -> String:
	# shortcut: ItemTable00..04 are server-side drop tables absent from Client/Assets/fx/; upgrade when server drop XML is available
	var t := table_name.strip_edges().to_lower()
	var pool: Array[String] = []
	match t:
		"itemtable00", "itemtable01":
			pool = ["Item/ItemBomb", "Item/ItemFire", "Item/ItemRoller"]
		"itemtable02", "itemtable03":
			pool = ["Item/ItemBomb", "Item/ItemFire", "Item/ItemRoller", "Item/ItemNiddle"]
		"itemtable04":
			pool = ["Item/ItemFire", "Item/ItemRoller", "Item/ItemNiddle", "Item/ItemShield"]
		_:
			return fallback if not fallback.is_empty() else "Item/ItemBomb"
	return pool[randi() % pool.size()]

static func get_nametable_names() -> Array[String]:
	return CGameObjectTemplateLibClass.get_nametable_names()

static func get_monster_ot_states(image_name: String) -> Array:
	return CGameObjectTemplateLibClass.get_states(image_name)

func is_cell_in_movable_area(gx: int, gy: int) -> bool:
	# CA.exe sub_75C441: enforce movableArea rect when force != 0
	if not movable_area_enabled:
		return true
	return gx >= movable_area_left and gx <= movable_area_right and gy >= movable_area_top and gy <= movable_area_bottom

static func _calc_ot_state_seconds(st: Dictionary) -> float:
	var frames: Variant = st.get("frames", null)
	if not (frames is Array) or (frames as Array).is_empty():
		return 0.30
	var total_ticks := 0
	for pair in frames:
		if pair is Array and (pair as Array).size() >= 2:
			total_ticks += maxi(1, int(pair[1]))
	return maxf(0.03, float(total_ticks) * 0.03)

func _exit_tree() -> void:
	_stop_move_loop()

static func resolve_sound_table(p_npc_type: String, p_image: String, p_is_boss: bool) -> Dictionary:
	# Exact CA.exe InitSounds() (vtable+432: 0x75AE75..0x7D92C9) -> SoundTable wave IDs
	var t := p_npc_type.to_lower()
	var img := p_image.to_lower()
	var key := t + " " + img
	if key.contains("sandking"):
		return {"die": 402, "move": 406, "anger": 397, "attack": 399, "attack2": 400, "beforeattack": 401, "beforeattack2": 401, "hurrah": 404, "appear": 398, "disappear": 403}
	if key.contains("bossmon_fire") or t == "mon2ndking":
		return {"die": 351, "move": 345, "damage": 348, "anger": 350, "beforeattack": 346, "beforeattack2": 346, "hurrah": 349, "appear": 352, "disappear": 353}
	if key.contains("sancho"):
		return {"appear": 395, "die": 394, "attack": 393, "lockin": 396, "damage": 356}
	if key.contains("monkey"):
		return {"appear": 392, "die": 391, "attack": 390, "damage": 356}
	if key.contains("sflower"):
		return {"appear": 372, "die": 373, "attack": 374, "damage": 356}
	if key.contains("riguner"):
		return {"appear": 369, "die": 370, "attack": 371, "damage": 356}
	if key.contains("mkuo"):
		return {"appear": 366, "die": 367, "attack": 368, "damage": 356}
	if key.contains("rkuo"):
		return {"appear": 363, "die": 364, "attack": 365, "damage": 356}
	if key.contains("mon_kuo") or t == "mon2ndkuo":
		return {"appear": 360, "die": 361, "attack": 362, "damage": 356}
	if t == "bossturtle" or img.contains("bm00"):
		return {"die": 235, "move": 230, "damage": 231, "anger": 233, "beforeattack": 237, "attack": 238, "lockin": 234, "hurrah": 236}
	if t == "bossrobot" or (key.contains("monrobot") and p_is_boss):
		return {"die": 187, "move": 190, "damage": 186, "anger": 185, "beforeattack": 191, "beforeattack2": 192, "attack2": 193, "lockin": 189, "hurrah": 188}
	if t == "smallrobot" or key.contains("smallrobot"):
		return {"die": 177, "move": 180, "damage": 181, "beforeattack": 182, "hurrah": 183}
	if key.contains("seal"):
		if p_is_boss:
			return {"die": 85, "move": 88, "damage": 84, "anger": 82, "attack": 89, "attack2": 83, "lockin": 87, "hurrah": 86}
		return {"die": 79}
	if key.contains("golem"):
		return {"die": 278 if p_is_boss else 286, "beforeattack": 283, "beforeattack2": 283}
	if t == "largegourd" or key.contains("gourd"):
		return {"die": 314, "damage": 313}
	if t == "largepoopoo" or key.contains("poopoo"):
		return {"die": 327}
	if t == "zzolman":
		return {"die": 329}
	if key.contains("bigmonster") or key.contains("octo") or t == "bossmon1":
		return {"die": 92, "move": 95, "damage": 91, "anger": 90, "lockin": 94, "hurrah": 93}
	if key.contains("penguin") or t == "bossmon2":
		if p_is_boss:
			return {"die": 106, "move": 109, "damage": 105, "anger": 103, "beforeattack": 96, "beforeattack2": 104, "lockin": 108, "hurrah": 107}
		return {"die": 65}
	if key.contains("ghost") or key.contains("c14g"):
		return {"appear": 55, "disappear": 56, "die": 55}
	if t == "eggmon" or key.contains("egg"):
		return {"appear": 46, "die": 45}
	return {"die": 226}

func _get_audio_manager() -> Node:
	var ml: MainLoop = Engine.get_main_loop()
	if ml is SceneTree and (ml as SceneTree).root.has_node("AudioManager"):
		return (ml as SceneTree).root.get_node("AudioManager")
	return null

func _play_sfx_slot(slot: String) -> void:
	var sid: int = int(sound_ids.get(slot, -1))
	if sid < 0:
		return
	var mgr := _get_audio_manager()
	if mgr != null and mgr.has_method("play_sfx_id") and mgr.get("sound_table") != null and bool(mgr.sound_table.get("loaded")):
		mgr.call("play_sfx_id", sid)

func _start_move_loop() -> void:
	if _move_sfx_playing or not alive:
		return
	var sid: int = int(sound_ids.get("move", -1))
	if sid < 0:
		return
	var mgr := _get_audio_manager()
	if mgr != null and mgr.has_method("play_loop_sfx_id") and mgr.get("sound_table") != null and bool(mgr.sound_table.get("loaded")):
		mgr.call("play_loop_sfx_id", "mon_%d" % instance_id, sid)
		_move_sfx_playing = true

func _stop_move_loop() -> void:
	if not _move_sfx_playing:
		return
	_move_sfx_playing = false
	var mgr := _get_audio_manager()
	if mgr != null and mgr.has_method("stop_loop_sfx"):
		mgr.call("stop_loop_sfx", "mon_%d" % instance_id)

func _set_mon_action(new_act: String) -> void:
	if new_act != "walk":
		_stop_move_loop()
	if action != new_act:
		action = new_act
		_ot_ticks = 0
		if new_act != "walk" and new_act != "stop":
			_play_sfx_slot(new_act)

func _find_ot_state(act: String, d_name: String) -> Dictionary:
	if ot_states.is_empty():
		return {}
	var d_low := d_name.to_lower()
	var lr := "right" if d_low == "right" else "left"
	var wants: Array[String] = []
	var avoid: Array[String] = []
	match act:
		"die":
			if is_angry:
				wants = ["angerdie", "die", "dead"]
			else:
				wants = ["die", "dead"]
		"anger":
			wants = ["anger", "angry"]
			avoid = ["die"]
		"beforeattack2", "beforeattack3":
			wants = ["beforeattack2", "beforeattack3", "beforeattack", "before_attack"]
		"beforeattack":
			wants = ["beforeattack", "before_attack"]
			avoid = ["beforeattack2", "beforeattack3"]
		"attack2", "attack3":
			wants = ["attack2", "attack3", "attack"]
			avoid = ["beforeattack", "before_attack", "afterattack", "return"]
		"afterattack":
			wants = ["afterattack", "attackreturn", "stop", "blink"]
		"attack":
			wants = ["attack"]
			avoid = ["beforeattack", "before_attack", "attack2", "attack3", "afterattack", "return"]
		"damage":
			wants = ["damage", "damaged"]
		"lockin":
			wants = ["lockin", "locking", "locked1", "locked"]
			avoid = ["lockedout"]
		"spin":
			wants = ["kicked" + d_low, "spin" + d_low, "spin", "kicked", "lockin", "locking"]
			avoid = ["lockedout"]
		"thaw":
			wants = ["thaw", "lockedout"]
		"hurrah":
			wants = ["hurrah"]
		"start", "appear":
			wants = ["start", "appear", "00 in", " in"]
			avoid = ["disappear", "lockin"]
		"disappear", "out":
			wants = ["disappear", "01 out", " out"]
			avoid = ["lockedout"]
		"stop", "blink":
			wants = ["stop", "blink"]
		_:
			wants = ["walk", "move", "stop"]
	var best: Dictionary = {}
	var best_score := -1
	for st_v in ot_states:
		if not (st_v is Dictionary):
			continue
		var st: Dictionary = st_v
		var sname := String(st.get("state", "")).to_lower()
		var spr := String(st.get("sprite", "")).to_lower()
		var hay := sname + " " + spr
		var matched_idx := -1
		for wi in range(wants.size()):
			if hay.contains(wants[wi]):
				matched_idx = wi
				break
		if matched_idx < 0:
			continue
		var penalty := 0
		for av in avoid:
			if hay.contains(av):
				penalty += 4
				break
		var score := 10 - matched_idx * 2 - penalty
		if hay.contains(d_low):
			score += 3
		elif hay.contains(lr):
			score += 2
		if score > best_score:
			best_score = score
			best = st
	return best

func _update_visuals() -> void:
	z_index = calc_dynamic_z(position.y - map_origin.y, Z_SUB_BUCKET0)
	if sp_visual == null:
		return
	if not ot_states.is_empty():
		var sdb: Object = _get_sprite_db()
		if sdb != null:
			var st := _find_ot_state(action, MON_DIR_NAMES[dir])
			if not st.is_empty():
				var spr_path := String(st.get("sprite", ""))
				var frames: Variant = st.get("frames", null)
				var f_idx := 0
				if frames is Array and not (frames as Array).is_empty():
					var arr: Array = frames
					var total_t := 0
					for p in arr:
						total_t += maxi(1, int(p[1])) if p is Array and (p as Array).size() >= 2 else 1
					var cur_t := mini(_ot_ticks, maxi(0, total_t - 1)) if action == "die" else (_ot_ticks % maxi(1, total_t))
					var acc := 0
					for p in arr:
						var dur := maxi(1, int(p[1])) if p is Array and (p as Array).size() >= 2 else 1
						acc += dur
						if cur_t < acc:
							f_idx = int(p[0]) if p is Array and (p as Array).size() >= 1 else 0
							break
				var f: Dictionary = sdb.get_frame(spr_path, f_idx)
				if f.is_empty():
					f = sdb.get_frame(spr_path, 0)
				if not f.is_empty() and f.get("texture") != null:
					sp_visual.visible = true
					sp_visual.texture = f.texture
					sp_visual.position = -f.offset
					return
	super._update_visuals()

func _resolve_sprite_path(act: String, d_name: String) -> String:
	var d_low := d_name.to_lower()
	var key := "%s#%s#%s" % [monster_id, act, d_low]
	if _sprite_path_cache.has(key):
		return _sprite_path_cache[key]

	var base := monster_id if monster_id.contains("/") else ("Monster/%s" % monster_id)
	var is_right := d_low == "right"
	var lr := "Right" if is_right else "Left"
	var r_suf := "Right" if is_right else ""
	var candidates: Array[String] = []
	if act == "die":
		candidates = [
			"%s_Die" % base,
			"%s_Die_%s" % [base, lr],
			"%s_Die%s" % [base, r_suf],
			"%s_CDie%s" % [base, lr],
			"%s_die" % base,
			"%s_Dead" % base,
		]
	elif act == "attack":
		candidates = [
			"%s_attack_%s" % [base, d_low],
			"%s_Attack_%s" % [base, lr],
			"%s_Attack%s" % [base, r_suf],
			"%s_Attack%s" % [base, lr],
			"%s_Attack_%s" % [base, d_name],
			"%s_Walk_%s" % [base, lr],
			"%s_Walk%s" % [base, r_suf],
			"%s_walking_%s" % [base, d_low],
			"%s_Walking_%s" % [base, d_name],
		]
	elif act == "anger":
		candidates = [
			"%s_anger" % base,
			"%s_walking_%s" % [base, d_low],
		]
	else:
		candidates = [
			"%s_Walk_%s" % [base, lr],
			"%s_Walk%s" % [base, r_suf],
			"%s_Stop%s" % [base, r_suf],
			"%s_Walking%s" % [base, lr],
			"%s_walking_%s" % [base, d_low],
			"%s_Walking_%s" % [base, d_name],
			"%s_Walking%s" % [base, d_name],
			"%s_%s" % [base, d_name],
			"%s-Walking_%s" % [base, d_name],
		]

	var sdb: Object = _get_sprite_db()
	var selected := candidates[0]
	if sdb != null:
		for c in candidates:
			var dir_path: String = sdb.resolve_sprite_dir(c)
			if FileAccess.file_exists(dir_path.path_join("sprite.json")):
				selected = c
				break
	_sprite_path_cache[key] = selected
	return selected

func intersects_bomb_cell(bomb_cell: Vector2i, bomb_owner_id: int = 0) -> bool:
	# CA.exe sub_58F806 -> sub_729009 -> sub_71C8AD -> sub_5B90E6 case 8 (CollisionAttr.bomb)
	if not alive or not collide_bomb:
		return false
	if bomb_owner_id == (-100 - instance_id):
		return false
	var cell_rect := Rect2(
		map_origin.x + float(bomb_cell.x * CELL_SIZE),
		map_origin.y + float(bomb_cell.y * CELL_SIZE),
		float(CELL_SIZE),
		float(CELL_SIZE)
	)
	var cw := maxf(20.0, float(collision_size.x))
	var ch := maxf(20.0, float(collision_size.y))
	var mon_center := position + Vector2(20.0, -20.0)
	var mon_rect := Rect2(mon_center - Vector2(cw * 0.5, ch * 0.5), Vector2(cw, ch))
	return mon_rect.intersects(cell_rect)

func occupies_cell(target_cell: Vector2i) -> bool:
	# Multi-cell body footprint check for Spring jump obstacle scan (sub_729826)
	if not alive or not collide_user or CPatternHandlerClass.should_skip_collision(npc_type, script_state, npc_type_id):
		return false
	var cell_rect := Rect2(map_origin.x + float(target_cell.x * CELL_SIZE), map_origin.y + float(target_cell.y * CELL_SIZE), float(CELL_SIZE), float(CELL_SIZE))
	var cw := maxf(20.0, float(collision_size.x))
	var ch := maxf(20.0, float(collision_size.y))
	var mon_center := position + Vector2(20.0, -20.0)
	return Rect2(mon_center - Vector2(cw * 0.5, ch * 0.5), Vector2(cw, ch)).intersects(cell_rect)

func is_kickable_shell_mon() -> bool:
	return npc_type_id in [20, 50, 51] # StarFishMon (0xe41558), PebbleSnow / MonCrocodile (0x44D13E)

func kick_shell(k_dir: int) -> void:
	if not alive or not is_kickable_shell_mon():
		return
	var d := clampi(k_dir, 0, 3)
	dir = d
	_shell_slide_dir = d
	_freeze_timer = 0.0
	_is_waiting = false
	script_state = (15 + d) if npc_type_id in [50, 51] else (14 + d) # 0x44d2ba / 0x767cf1
	_set_mon_action("spin")
	shell_kicked.emit(self, position)

func _end_shell_slide() -> void:
	_shell_slide_dir = -1
	script_state = 19 if npc_type_id in [50, 51] else 18 # 0x44ca6b / 0x76789d
	die()

func check_bomber_collision(bomber: Node, knockback_blocked_cb: Callable = Callable()) -> void:
	if not alive or not collide_user or bomber == null:
		return
	if is_kickable_shell_mon() and script_state in [11, 12, 13, 14] and _shell_slide_dir < 0:
		if bool(bomber.get("alive")) and not bool(bomber.get("in_bubble")):
			var half_w := maxf(24.0, float(collision_size.x) * 0.45)
			var half_h := maxf(24.0, float(collision_size.y) * 0.45)
			var mc := position + Vector2(20.0, -20.0)
			var bp: Vector2 = bomber.position + Vector2(20.0, -20.0)
			if absf(mc.x - bp.x) < half_w and absf(mc.y - bp.y) < half_h:
				var dx := mc.x - bp.x
				var dy := mc.y - bp.y
				var k_dir := int(bomber.get("dir")) if bomber.get("dir") != null else dir
				if absf(dx) > 2.0 or absf(dy) > 2.0:
					if absf(dx) >= absf(dy):
						k_dir = 3 if dx > 0.0 else 2
					else:
						k_dir = 0 if dy > 0.0 else 1
				kick_shell(k_dir)
		return
	if CPatternHandlerClass.should_skip_collision(npc_type, script_state, npc_type_id):
		return
	if not bomber.get("alive") or bomber.get("in_bubble"):
		return
	# CA.exe sub_953675 (0x9536e0): skip AI bot slot (sub_59C61B), rescue invuln+blink (sub_596CE4), spring leap 31..34 (sub_592F29)
	if bool(bomber.get("is_bot")):
		return
	if int(bomber.get("rescue_invuln_ticks")) > 0:
		return
	if int(bomber.get("spring_ticks")) > 0:
		return
	var half_w := maxf(24.0, float(collision_size.x) * 0.45)
	var half_h := maxf(24.0, float(collision_size.y) * 0.45)
	var mon_center := position + Vector2(20.0, -20.0)
	var b_pos: Vector2 = bomber.position + Vector2(20.0, -20.0)
	if absf(mon_center.x - b_pos.x) < half_w and absf(mon_center.y - b_pos.y) < half_h:
		if mode_id == 22:
			# CA.exe CGOMonSeason2Bomber::OnMonTouch (sub_7D737F -> sub_7D7113 -> sub_7D5A1B): -1 HP, 80t invuln, ±30px wall-checked knockback
			if int(bomber.get("shield_ticks")) > 0 and not bool(bomber.get("shield_is_team")):
				return
			var kb_dx: float = 30.0 if b_pos.x > mon_center.x else -30.0
			if bomber.has_method("apply_monster_hp_damage"):
				bomber.apply_monster_hp_damage(1, 80, kb_dx, knockback_blocked_cb, grid_cols)
		elif mode_id == 17:
			# CA.exe CGORPGBomber::OnMonTouch (sub_7AF8E3): subtract mon.damage (sub_75DF90) from player HP
			if bomber.has_method("apply_monster_hp_damage"):
				bomber.apply_monster_hp_damage(touch_damage, 33, 0.0)
		elif touch_damage_lethal or CPatternHandlerClass.is_snowbear_charge_state(npc_type, script_state):
			# CA.exe sub_5AF0BD (0x5af0c0): personal Shield (sub_5A5423, type 1) blocks monster kill; TeamShield (sub_5A54B9) does not.
			if int(bomber.get("shield_ticks")) > 0 and not bool(bomber.get("shield_is_team")):
				return
			if bomber.has_method("pop_kill"):
				bomber.pop_kill()
		else:
			if bomber.has_method("trap_in_bubble"):
				bomber.trap_in_bubble()

func hit_by_flame(flame_cell: Vector2i) -> bool:
	if not alive or not collide_flames or hit_invuln_timer > 0.0 or additional_defense_percent >= 100:
		return false
	var rx := maxi(0, (collision_size.x / 40) / 2)
	var ry := maxi(0, (collision_size.y / 40) / 2)
	var in_grid_range := absi(flame_cell.x - cell.x) <= rx and absi(flame_cell.y - cell.y) <= ry
	if not in_grid_range:
		var cell_rect := Rect2(map_origin.x + float(flame_cell.x * CELL_SIZE), map_origin.y + float(flame_cell.y * CELL_SIZE), float(CELL_SIZE), float(CELL_SIZE))
		var cw := maxf(20.0, float(collision_size.x))
		var ch := maxf(20.0, float(collision_size.y))
		var mon_rect := Rect2((position + Vector2(20.0, -20.0)) - Vector2(cw * 0.5, ch * 0.5), Vector2(cw, ch))
		in_grid_range = mon_rect.intersects(cell_rect)
	if in_grid_range:
		hit_invuln_timer = 0.45 if is_boss else 0.15
		take_damage(1)
		return true
	return false

func compute_attack_cells(attack_info: Dictionary) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var afunc := String(attack_info.get("func", "direction")).to_lower()
	var origin: Vector2i = attack_info.get("cell", cell)
	var fp: Dictionary = attack_info.get("fire_pos", fire_pos)
	match afunc:
		"directiondest", "createmonmissile":
			var p_str := String(attack_info.get("pos", ""))
			if not p_str.is_empty():
				var p := CStageClearScriptClass.parse_pos_attr(p_str)
				cells.append(Vector2i(clampi(p.x, 0, grid_cols - 1), clampi(p.y, 0, grid_rows - 1)))
			else:
				cells.append(origin)
		"fallingrock", "fallingrocksnow", "avalanchesnow":
			var p_str := String(attack_info.get("pos", ""))
			if not p_str.is_empty():
				var p := CStageClearScriptClass.parse_pos_attr(p_str)
				cells.append(Vector2i(clampi(p.x, 0, grid_cols - 1), clampi(p.y, 0, grid_rows - 1)))
			else:
				var fwd := maxi(0, int(attack_info.get("forwarddistance", 0)))
				var dv: Vector2 = MON_DIR_VECTORS[clampi(int(attack_info.get("dir", dir)), 0, 3)]
				var iv := Vector2i(int(dv.x), int(dv.y))
				var tc := origin + iv * fwd
				cells.append(Vector2i(clampi(tc.x, 0, grid_cols - 1), clampi(tc.y, 0, grid_rows - 1)))
		"rectangle":
			var d := maxi(1, int(attack_info.get("dist", 2)))
			for off in [Vector2i(-d, -d), Vector2i(d, -d), Vector2i(-d, d), Vector2i(d, d)]:
				var c: Vector2i = origin + off
				if c.x >= 0 and c.x < grid_cols and c.y >= 0 and c.y < grid_rows:
					cells.append(c)
		"laser":
			var length := maxi(1, int(attack_info.get("length", 3)))
			var dv: Vector2 = MON_DIR_VECTORS[clampi(int(attack_info.get("dir", dir)), 0, 3)]
			var iv := Vector2i(int(dv.x), int(dv.y))
			for step_i in range(1, length + 1):
				var c := origin + iv * step_i
				if c.x >= 0 and c.x < grid_cols and c.y >= 0 and c.y < grid_rows:
					cells.append(c)
		"nuclearbomb":
			var p_str := String(attack_info.get("pos", ""))
			if not p_str.is_empty():
				var np := CStageClearScriptClass.parse_pos_attr(p_str)
				cells.append(Vector2i(clampi(np.x, 0, grid_cols - 1), clampi(np.y, 0, grid_rows - 1)))
			elif String(attack_info.get("dest", "")).to_lower() == "random":
				cells.append(Vector2i(randi() % grid_cols, randi() % grid_rows))
			else:
				cells.append(Vector2i(clampi(origin.x, 0, grid_cols - 1), clampi(origin.y, 0, grid_rows - 1)))
		_:
			# Default / direction / autokick: use fire_pos offsets along facing direction
			var f_dir := clampi(int(attack_info.get("dir", dir)), 0, 3)
			var off_cell := origin
			match f_dir:
				0: off_cell = origin + Vector2i(0, int(fp.get("bottom", 1)))
				1: off_cell = origin + Vector2i(0, int(fp.get("top", -1)))
				2: off_cell = origin + Vector2i(int(fp.get("left", -1)), 0)
				3: off_cell = origin + Vector2i(int(fp.get("right", 1)), 0)
			cells.append(Vector2i(clampi(off_cell.x, 0, grid_cols - 1), clampi(off_cell.y, 0, grid_rows - 1)))
	return cells

func play_hurrah() -> void:
	# CA.exe CGONpcAttackMon state 33 Hurrah (0x75B984 -> this[357]) on player defeat
	if not alive:
		return
	current_list_name = ""
	_is_waiting = true
	_set_mon_action("hurrah")
	_update_visuals()

func die() -> void:
	if not alive:
		return
	_stop_move_loop()
	alive = false
	die_timer = 0.0
	_ot_ticks = 0
	action = "die"
	_play_sfx_slot("die")
	_update_visuals()

func take_damage(amount: int = 1) -> void:
	if not alive or _shell_slide_dir >= 0:
		return
	if is_kickable_shell_mon():
		if script_state < 11 or script_state > 14:
			script_state = 11
			_freeze_timer = 5.0
			_is_waiting = true
			_set_mon_action("lockin")
			fire_trigger("selfdamaged")
			return
		elif npc_type_id in [50, 51] and script_state < 14:
			script_state += 1
			_freeze_timer = 5.0
			_is_waiting = true
			_set_mon_action("lockin")
			fire_trigger("selfdamaged")
			return
	hp = maxi(0, hp - amount)
	hit_flash_timer = 0.2
	boss_damaged.emit(self, hp)
	_update_hp_bar()
	if hp <= 0:
		die()
		return
	_play_sfx_slot("damage")
	if anger_hp > 0 and hp <= anger_hp and not is_angry:
		is_angry = true
		move_speed = minf(240.0, move_speed * 1.25)
		_play_sfx_slot("anger")
		boss_angered.emit(self)
		fire_trigger("bossanger")
		_update_hp_bar()
	elif npc_type_id == 6 and _freeze_timer <= 0.0 and triggers.has("selfreleased"):
		_freeze_timer = 4.0
		script_state = 19
		_is_waiting = true
		_set_mon_action("lockin")
		fire_trigger("selfdamaged")
	else:
		fire_trigger("selfdamaged")
