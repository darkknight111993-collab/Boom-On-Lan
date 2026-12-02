class_name CAIGoal
extends RefCounted

## Crazy Arcade AI Goal-Tree hierarchy (CA.exe RTTI 0xe41efc..0xe42204).
## Includes CAIGoal, CAIGoalComposite, 5 CAIGoal*Evaluators, 14 concrete CAIGoal* classes,
## and root brain CAIGoalThink (0x791166, 0x790E77, 0x7903CB, 0x790C15).

const CGridManClass = preload("res://scripts/ai/c_grid_man.gd")
const CComponentAddOnAIClass = preload("res://scripts/modes/c_component_addon_ai.gd")

const STATUS_INACTIVE := 0
const STATUS_ACTIVE := 1
const STATUS_COMPLETED := 2
const STATUS_FAILED := 3

const GOAL_THINK := 1
const GOAL_FIGHT := 2
const GOAL_GET_ITEM := 3
const GOAL_BLOCK_BREAK := 4
const GOAL_ESCAPE := 5
const GOAL_SAVE := 6           # 0x78EE20
const GOAL_MOVE_ASIDE := 7
const GOAL_PUSH_BLOCK := 8
const GOAL_STUPID := 9
const GOAL_AVOID_STALKER := 10 # 0x78B0B9
const GOAL_WAIT := 13
const GOAL_PROVOCATION := 16
const GOAL_MOVE := 20
const GOAL_BOMB := 21
const GOAL_MOVE_ONE_DIR := 22

var goal_id: int = 0
var status: int = STATUS_INACTIVE

func _init(p_goal_id: int = 0) -> void:
	goal_id = p_goal_id

func activate(_ctx: Dictionary, _now_tick: int) -> void:
	status = STATUS_ACTIVE

func process(_ctx: Dictionary, _now_tick: int) -> Dictionary:
	# Returns {status: int, action: int}
	return {"status": status, "action": 0}

func terminate() -> void:
	status = STATUS_COMPLETED

func is_complete_or_failed() -> bool:
	return status == STATUS_COMPLETED or status == STATUS_FAILED

static func _should_opportunistic_bomb(ctx: Dictionary, min_bombs: int, mode_bit: int, pct: int, now_tick: int) -> bool:
	# Exact sub_788EE0 (0x788EE0): Ability 11 bitmask (GetItem=1, Fight=2, MoveAside=4),
	# bomb reserve, 4-way intersection (0x795781==4 when ab11.start!=0), escape check (0x79942D), and roll < pct
	var lv: int = int(ctx.get("ai_level", -1))
	if lv < 0:
		return false
	var ab11: Array = CComponentAddOnAIClass.get_level_abilities(lv).get("abilities", {}).get(11, [])
	if ab11.size() < 2:
		return false
	var require_4way: bool = int(ab11[0]) != 0
	var mode_mask: int = int(ab11[1])
	if (mode_mask & mode_bit) == 0:
		return false
	var rem_bombs: int = int(ctx.get("bombs_cap", 1)) - int(ctx.get("bombs_placed", 0))
	if rem_bombs < min_bombs:
		return false
	var grid: CGridManClass = ctx.get("grid", null)
	if grid == null:
		return false
	var cur: Vector2i = ctx.get("cell", Vector2i.ZERO)
	if require_4way and grid.count_open_neighbors(cur) < 4:
		return false
	if not grid.can_escape_bomb(cur, int(ctx.get("bomb_power", 1)), now_tick):
		return false
	var rng: RandomNumberGenerator = ctx.get("rng", null)
	var roll: int = rng.randi_range(0, 99) if rng != null else (randi() % 100)
	return roll < pct


## Composite goal managing a LIFO/FIFO subgoal stack (0x789C68, 0x789CE3, 0x789A2C, 0x789A3F).
class CAIGoalComposite extends CAIGoal:
	var subgoals: Array[CAIGoal] = []

	func add_subgoal(g: CAIGoal) -> void:
		# sub_789A2C: append to back
		if g != null:
			subgoals.append(g)

	func push_front(g: CAIGoal) -> void:
		# sub_789A3F: high-priority interrupt (e.g., Escape)
		if g != null:
			subgoals.push_front(g)

	func remove_subgoals_by_id(gid: int) -> void:
		for i in range(subgoals.size() - 1, -1, -1):
			if subgoals[i].goal_id == gid:
				subgoals[i].terminate()
				subgoals.remove_at(i)

	func remove_all_subgoals() -> void:
		for g in subgoals:
			g.terminate()
		subgoals.clear()

	func has_subgoal_id(gid: int) -> bool:
		for g in subgoals:
			if g.goal_id == gid:
				return true
		return false

	func get_active_subgoal() -> CAIGoal:
		return subgoals[0] if not subgoals.is_empty() else null

	func process_subgoals(ctx: Dictionary, now_tick: int) -> Dictionary:
		# From sub_789CE3: propagate child status to composite (this[3] = result)
		while not subgoals.is_empty() and subgoals[0].is_complete_or_failed():
			subgoals[0].terminate()
			subgoals.remove_at(0)
		if subgoals.is_empty():
			status = STATUS_COMPLETED
			return {"status": STATUS_COMPLETED, "action": 0}
		var front: CAIGoal = subgoals[0]
		if front.status == STATUS_INACTIVE:
			front.activate(ctx, now_tick)
		var res: Dictionary = front.process(ctx, now_tick)
		if int(res.status) == STATUS_COMPLETED and subgoals.size() > 1:
			subgoals.remove_at(0)
			status = STATUS_ACTIVE
			return {"status": STATUS_ACTIVE, "action": int(res.action)}
		status = int(res.status)
		return res


## Leaf: follow a precomputed cell path (CAIGoalMove 0xe420d4, 0x78E5BC / 0x78E2B3 / 0x788924).
class CAIGoalMove extends CAIGoal:
	const STUCK_TIMEOUT_TICKS := 66 # 0x42 @ 0x78e2dc

	var path: Array[Vector2i] = []
	var allow_danger: bool = false
	var exact_stop: bool = true
	var allow_push_box: bool = false # mode == 7 (sub_78DEFE @ 0x78DF19)
	var last_dir: int = -1       # *a3 in sub_788924 (0=L,1=U,2=R,3=D)
	var hold_count: int = 0      # *a4 in sub_788924 (holds direction up to 3 ticks)
	var last_waypoint_tick: int = -1
	var prev_waypoint: Vector2i = Vector2i(-1, -1)

	func _init(p_path: Array[Vector2i] = [], p_allow_danger: bool = false, p_exact_stop: bool = true, p_allow_push_box: bool = false) -> void:
		super._init(GOAL_MOVE)
		path = p_path.duplicate()
		allow_danger = p_allow_danger
		exact_stop = p_exact_stop
		allow_push_box = p_allow_push_box

	func activate(ctx: Dictionary, now_tick: int) -> void:
		status = STATUS_ACTIVE
		last_waypoint_tick = now_tick
		last_dir = -1
		hold_count = 0
		prev_waypoint = ctx.get("cell", Vector2i(-1, -1))

	func _steer_pixel(cur_px: Vector2, target_px: Vector2) -> int:
		# Exact sub_788924 (0x788924): 3-tick direction hysteresis preventing walk-anim flicker
		var horiz_dir: int = 2 if cur_px.x <= target_px.x else 0 # 2=R, 0=L
		var vert_dir: int = 3 if cur_px.y <= target_px.y else 1  # 3=D, 1=U
		var chosen: int = -1
		if last_dir == horiz_dir or last_dir == vert_dir:
			if hold_count < 3:
				hold_count += 1
				chosen = last_dir
			else:
				hold_count = 0
		if chosen == -1:
			var dx: float = absf(target_px.x - cur_px.x)
			var dy: float = absf(target_px.y - cur_px.y)
			chosen = horiz_dir if dx > dy else vert_dir
		last_dir = chosen
		return chosen + 1

	func process(ctx: Dictionary, now_tick: int) -> Dictionary:
		if last_waypoint_tick < 0:
			last_waypoint_tick = now_tick
		# Exact 0x78e2dc: abort if stuck > 66 ticks without advancing waypoint
		if (now_tick - last_waypoint_tick) > STUCK_TIMEOUT_TICKS:
			status = STATUS_FAILED
			return {"status": STATUS_FAILED, "action": 0}
		if ctx.has("local_pos"):
			var cur_px: Vector2 = ctx["local_pos"] as Vector2
			if prev_waypoint == Vector2i(-1, -1):
				prev_waypoint = ctx.get("cell", Vector2i.ZERO)
			while not path.is_empty():
				var wp: Vector2i = path[0]
				var wp_px := Vector2(float(wp.x * CGridManClass.CELL_SIZE) + 20.0, float(wp.y * CGridManClass.CELL_SIZE) + 20.0)
				# Exact 0x78e45e..0x78e4a2: 14x14 (+/-7) at turns or final exact_stop, else 34x34 (+/-17)
				var is_turn_or_end: bool = (path.size() == 1 and exact_stop)
				if not is_turn_or_end and path.size() >= 2:
					var d1: Vector2i = path[1] - wp
					var d0: Vector2i = wp - prev_waypoint
					if d0 != Vector2i.ZERO and d0 != d1:
						is_turn_or_end = true
				var half: float = 7.0 if is_turn_or_end else 17.0
				if absf(cur_px.x - wp_px.x) <= half and absf(cur_px.y - wp_px.y) <= half:
					prev_waypoint = wp
					path.remove_at(0)
					last_waypoint_tick = now_tick
				else:
					break
			if path.is_empty():
				status = STATUS_COMPLETED
				return {"status": STATUS_COMPLETED, "action": 0}
			var tgt: Vector2i = path[0]
			var tgt_px := Vector2(float(tgt.x * CGridManClass.CELL_SIZE) + 20.0, float(tgt.y * CGridManClass.CELL_SIZE) + 20.0)
			status = STATUS_ACTIVE
			return {"status": STATUS_ACTIVE, "action": _steer_pixel(cur_px, tgt_px)}
		var cur: Vector2i = ctx.get("cell", Vector2i.ZERO)
		while not path.is_empty() and path[0] == cur:
			path.remove_at(0)
			last_waypoint_tick = now_tick
		if path.is_empty():
			status = STATUS_COMPLETED
			return {"status": STATUS_COMPLETED, "action": 0}
		var move_bits: int = CGridManClass.dir_to_move_bits(cur, path[0])
		status = STATUS_ACTIVE
		return {"status": STATUS_ACTIVE, "action": move_bits}


## Leaf: move 1 step in a fixed direction (CAIGoalMoveOneDir 0xe42110).
class CAIGoalMoveOneDir extends CAIGoal:
	var move_bits: int = 0
	var ticks_left: int = 1

	func _init(p_dir_idx: int = 0, p_ticks: int = 1) -> void:
		super._init(GOAL_MOVE_ONE_DIR)
		move_bits = clampi(p_dir_idx, 0, 3) + 1
		ticks_left = maxi(1, p_ticks)

	func process(_ctx: Dictionary, _now_tick: int) -> Dictionary:
		# Exact 0x78EAA9: *a2 |= (dir + 1) | 0x2000
		if ticks_left <= 0:
			status = STATUS_COMPLETED
			return {"status": STATUS_COMPLETED, "action": 0}
		ticks_left -= 1
		status = STATUS_ACTIVE if ticks_left > 0 else STATUS_COMPLETED
		return {"status": status, "action": move_bits | CComponentAddOnAIClass.ACTION_WAIT}


## Leaf: place bomb once (CAIGoalBomb 0xe41f78, 0x78B43B).
class CAIGoalBomb extends CAIGoal:
	func _init() -> void:
		super._init(GOAL_BOMB)

	func process(ctx: Dictionary, _now_tick: int) -> Dictionary:
		# Exact 0x78B43B: check bombs_placed < bombs_cap -> *a2 |= 0x10, status = 3
		status = STATUS_FAILED
		if int(ctx.get("bombs_placed", 0)) < int(ctx.get("bombs_cap", 1)):
			return {"status": STATUS_FAILED, "action": CComponentAddOnAIClass.ACTION_BOMB}
		return {"status": STATUS_FAILED, "action": 0}


## Leaf: wait for duration_ticks (CAIGoalWait 0x7916D4 / 0x79176A, ID 13).
class CAIGoalWait extends CAIGoal:
	var duration_ticks: int = 10
	var start_tick: int = 0

	func _init(p_duration_ticks: int = 10) -> void:
		super._init(GOAL_WAIT)
		duration_ticks = maxi(1, p_duration_ticks)

	func activate(_ctx: Dictionary, now_tick: int) -> void:
		start_tick = now_tick
		status = STATUS_ACTIVE

	func process(_ctx: Dictionary, now_tick: int) -> Dictionary:
		# Exact 0x79176A: leaves *a2 = 0 while now <= start + duration, then status = 3
		if now_tick <= start_tick + duration_ticks:
			return {"status": STATUS_ACTIVE, "action": 0}
		status = STATUS_FAILED
		return {"status": STATUS_FAILED, "action": 0}


## Leaf: provocation taunt holding ACTION_STOP (0x1000) for duration_ticks (0x78EB5D/0x78EBD9/0x78EBF3, ID 16).
class CAIGoalProvocation extends CAIGoal:
	var duration_ticks: int = 30
	var start_tick: int = 0

	func _init(p_duration_ticks: int = 30) -> void:
		super._init(GOAL_PROVOCATION)
		duration_ticks = maxi(1, p_duration_ticks)

	func activate(_ctx: Dictionary, now_tick: int) -> void:
		start_tick = now_tick
		status = STATUS_ACTIVE

	func process(_ctx: Dictionary, now_tick: int) -> Dictionary:
		# Exact sub_78EBF3: while now <= start + duration -> *action = 4096 (0x1000), else status = 3
		if now_tick <= start_tick + duration_ticks:
			return {"status": STATUS_ACTIVE, "action": CComponentAddOnAIClass.ACTION_STOP}
		status = STATUS_FAILED
		return {"status": STATUS_FAILED, "action": 0}


## Leaf/Composite: stupid hesitation / random wander (CAIGoalStupid 0x78F22E, ID 9).
class CAIGoalStupid extends CAIGoal:
	var duration_ticks: int = 20
	var start_tick: int = 0

	func _init(p_duration_ticks: int = 20) -> void:
		super._init(GOAL_STUPID)
		duration_ticks = maxi(1, p_duration_ticks)

	func activate(_ctx: Dictionary, now_tick: int) -> void:
		start_tick = now_tick
		status = STATUS_ACTIVE

	func process(_ctx: Dictionary, now_tick: int) -> Dictionary:
		if now_tick - start_tick >= duration_ticks:
			status = STATUS_COMPLETED
			return {"status": STATUS_COMPLETED, "action": 0}
		return {"status": STATUS_ACTIVE, "action": CComponentAddOnAIClass.ACTION_STOP}


## Composite: escape to nearest safe cell (CAIGoalEscape 0x78B642/0x78B95F, ID 5).
class CAIGoalEscape extends CAIGoalComposite:
	var start_tick: int = -1
	var requested_spring_dir: int = -1 # CA dir 0=L,1=U,2=R,3=D (sub_78B82C)

	func _init() -> void:
		super._init(GOAL_ESCAPE)

	func activate(ctx: Dictionary, now_tick: int) -> void:
		start_tick = now_tick
		requested_spring_dir = -1
		status = STATUS_ACTIVE
		remove_all_subgoals()
		var grid: CGridManClass = ctx.get("grid", null)
		var cur: Vector2i = ctx.get("cell", Vector2i.ZERO)
		if grid == null:
			status = STATUS_FAILED
			return
		var path: Array[Vector2i] = grid.find_path(cur, func(c: Vector2i) -> bool: return grid.is_cell_safe(c, now_tick), true, now_tick)
		if path.is_empty():
			status = STATUS_FAILED
			return
		add_subgoal(CAIGoalMove.new(path, true))

	func _try_spring_escape(ctx: Dictionary, now_tick: int) -> bool:
		# Exact CA.exe sub_78B82C (0x78B82C) + sub_7888B2 (0x7888B2) + sub_794D06 (0x794D06)
		requested_spring_dir = -1
		if not bool(ctx.get("alive", true)) or bool(ctx.get("in_bubble", false)) or bool(ctx.get("is_springing", false)):
			return false
		var flags: Array = ctx.get("ability_flags", [])
		if not (4 in flags):
			return false
		var max_j: int = mini(int(ctx.get("spring_charges", 0)), 3)
		if max_j <= 0:
			return false
		var grid: CGridManClass = ctx.get("grid", null)
		if grid == null:
			return false
		var cur: Vector2i = ctx.get("cell", Vector2i.ZERO)
		for d in range(4):
			if grid.can_spring_escape(cur, d, max_j, now_tick):
				requested_spring_dir = d
				return true
		return false

	func process(ctx: Dictionary, now_tick: int) -> Dictionary:
		requested_spring_dir = -1
		if status == STATUS_INACTIVE:
			activate(ctx, now_tick)
		if status == STATUS_FAILED:
			if _try_spring_escape(ctx, now_tick):
				remove_all_subgoals()
				status = STATUS_ACTIVE
				return {"status": STATUS_ACTIVE, "action": 0}
			return {"status": STATUS_FAILED, "action": 0}
		var res: Dictionary = process_subgoals(ctx, now_tick)
		status = int(res.status)
		# Exact 0x78B95F -> 0x78B6AD (Ability 6 hesitation): clear move bits during initial hesitation ticks
		var lv: int = int(ctx.get("ai_level", -1))
		if lv >= 0 and start_tick >= 0:
			var ab6: Array = CComponentAddOnAIClass.get_level_abilities(lv).get("abilities", {}).get(6, [])
			if not ab6.is_empty():
				var hes_ticks: int = int(round(CComponentAddOnAIClass.eval_ability_ramp(ab6, now_tick)))
				if hes_ticks > 0 and (now_tick - start_tick) < hes_ticks:
					res["action"] = int(res.action) & ~CComponentAddOnAIClass.ACTION_MOVE_MASK
		# Exact 0x78BA29 -> sub_78B82C: when walking escape fails, try Item/Spring leap over obstacle
		if status == STATUS_FAILED and _try_spring_escape(ctx, now_tick):
			remove_all_subgoals()
			status = STATUS_ACTIVE
			res["status"] = STATUS_ACTIVE
			res["action"] = int(res.action) & ~CComponentAddOnAIClass.ACTION_MOVE_MASK
		# Exact 0x78B95F -> 0x78B82C: if path finished but cell still unsafe, loop & re-escape
		if status == STATUS_COMPLETED:
			var grid: CGridManClass = ctx.get("grid", null)
			var cur: Vector2i = ctx.get("cell", Vector2i.ZERO)
			if grid != null and not grid.is_cell_safe(cur, now_tick):
				remove_all_subgoals()
				status = STATUS_INACTIVE
				return {"status": STATUS_ACTIVE, "action": int(res.action) & ~CComponentAddOnAIClass.ACTION_MOVE_MASK}
		return res


## Composite: fight enemy (move to attack cell + place bomb, CAIGoalFight 0x78DB22/0x78DA1C, ID 2).
class CAIGoalFight extends CAIGoalComposite:
	var target_path: Array[Vector2i] = []

	func _init(p_path: Array[Vector2i] = []) -> void:
		super._init(GOAL_FIGHT)
		target_path = p_path.duplicate()

	func activate(_ctx: Dictionary, _now_tick: int) -> void:
		status = STATUS_ACTIVE
		remove_all_subgoals()
		if not target_path.is_empty():
			add_subgoal(CAIGoalMove.new(target_path, false))
		add_subgoal(CAIGoalBomb.new())

	func process(ctx: Dictionary, now_tick: int) -> Dictionary:
		if status == STATUS_INACTIVE:
			activate(ctx, now_tick)
		var res: Dictionary = process_subgoals(ctx, now_tick)
		status = int(res.status)
		if status == STATUS_ACTIVE and _should_opportunistic_bomb(ctx, 2, 2, 50, now_tick):
			res["action"] = int(res.action) | CComponentAddOnAIClass.ACTION_BOMB
		return res


## Composite: collect item along safe path (CAIGoalGetItem 0x78DE14/0x78DCC5, ID 3).
class CAIGoalGetItem extends CAIGoalComposite:
	var target_path: Array[Vector2i] = []
	var target_cell: Vector2i = Vector2i(-1, -1)

	func _init(p_path: Array[Vector2i] = []) -> void:
		super._init(GOAL_GET_ITEM)
		target_path = p_path.duplicate()
		if not target_path.is_empty():
			target_cell = target_path[target_path.size() - 1]

	func activate(_ctx: Dictionary, _now_tick: int) -> void:
		status = STATUS_ACTIVE
		remove_all_subgoals()
		if not target_path.is_empty():
			add_subgoal(CAIGoalMove.new(target_path, false))

	func process(ctx: Dictionary, now_tick: int) -> Dictionary:
		if status == STATUS_INACTIVE:
			activate(ctx, now_tick)
		# Exact 0x78DCC5 -> 0x78DC20: abort early (status=3) if target item disappeared
		if target_cell != Vector2i(-1, -1):
			var grid: CGridManClass = ctx.get("grid", null)
			if grid != null:
				var still_there: bool = false
				for it in grid.items:
					if it.get("cell", Vector2i(-1, -1)) == target_cell:
						still_there = true
						break
				if not still_there:
					status = STATUS_FAILED
					return {"status": STATUS_FAILED, "action": 0}
		var res: Dictionary = process_subgoals(ctx, now_tick)
		status = int(res.status)
		if status == STATUS_ACTIVE and _should_opportunistic_bomb(ctx, 1, 1, 50, now_tick):
			res["action"] = int(res.action) | CComponentAddOnAIClass.ACTION_BOMB
		return res


## Composite: break box (move adjacent + place bomb, CAIGoalBlockBreak 0x78B272, ID 4).
class CAIGoalBlockBreak extends CAIGoalComposite:
	var target_path: Array[Vector2i] = []

	func _init(p_path: Array[Vector2i] = []) -> void:
		super._init(GOAL_BLOCK_BREAK)
		target_path = p_path.duplicate()

	func activate(_ctx: Dictionary, _now_tick: int) -> void:
		status = STATUS_ACTIVE
		remove_all_subgoals()
		if not target_path.is_empty():
			add_subgoal(CAIGoalMove.new(target_path, false))
		add_subgoal(CAIGoalBomb.new())

	func process(ctx: Dictionary, now_tick: int) -> Dictionary:
		if status == STATUS_INACTIVE:
			activate(ctx, now_tick)
		return process_subgoals(ctx, now_tick)


## Composite: roam/reposition to a safe neighbor (CAIGoalMoveAside 0x78E993, ID 7).
class CAIGoalMoveAside extends CAIGoalComposite:
	var target_path: Array[Vector2i] = []

	func _init(p_path: Array[Vector2i] = []) -> void:
		super._init(GOAL_MOVE_ASIDE)
		target_path = p_path.duplicate()

	func activate(_ctx: Dictionary, _now_tick: int) -> void:
		status = STATUS_ACTIVE
		remove_all_subgoals()
		if not target_path.is_empty():
			add_subgoal(CAIGoalMove.new(target_path, false))

	func process(ctx: Dictionary, now_tick: int) -> Dictionary:
		if status == STATUS_INACTIVE:
			activate(ctx, now_tick)
		var res: Dictionary = process_subgoals(ctx, now_tick)
		status = int(res.status)
		if status == STATUS_ACTIVE and _should_opportunistic_bomb(ctx, 1, 4, 50, now_tick):
			res["action"] = int(res.action) | CComponentAddOnAIClass.ACTION_BOMB
		return res


## Composite: push movable box (CAIGoalPushBlock 0x78ED6F/0x78ECF3/0x78EC92, ID 8).
class CAIGoalPushBlock extends CAIGoalComposite:
	var target_path: Array[Vector2i] = []
	var push_box_cell: Vector2i = Vector2i(-1, -1)
	var push_beyond_cell: Vector2i = Vector2i(-1, -1)

	func _init(p_path: Array[Vector2i] = []) -> void:
		super._init(GOAL_PUSH_BLOCK)
		target_path = p_path.duplicate()

	func activate(ctx: Dictionary, _now_tick: int) -> void:
		# Exact sub_78ECF3: spawns CAIGoalMove (mode 7) along target_path ending ON the movable box cell
		status = STATUS_ACTIVE
		push_box_cell = Vector2i(-1, -1)
		push_beyond_cell = Vector2i(-1, -1)
		remove_all_subgoals()
		if target_path.is_empty():
			status = STATUS_COMPLETED
			return
		push_box_cell = target_path[target_path.size() - 1]
		var prev_c: Vector2i = target_path[target_path.size() - 2] if target_path.size() >= 2 else ctx.get("cell", Vector2i.ZERO)
		push_beyond_cell = push_box_cell + (push_box_cell - prev_c)
		add_subgoal(CAIGoalMove.new(target_path, false, true, true))

	func process(ctx: Dictionary, now_tick: int) -> Dictionary:
		if status == STATUS_INACTIVE:
			activate(ctx, now_tick)
		if status == STATUS_COMPLETED or subgoals.is_empty():
			return {"status": STATUS_COMPLETED, "action": 0}
		var grid: CGridManClass = ctx.get("grid", null)
		if grid != null and push_box_cell != Vector2i(-1, -1):
			# Abort cleanly if target box disappeared or far side became blocked before we pushed it
			if grid.get_tile(push_box_cell) == CGridManClass.TILE_MOVABLE_BOX:
				if not grid.is_walkable(push_beyond_cell) or grid.bomb_cells.has(push_beyond_cell) or grid.player_cells.has(push_beyond_cell):
					remove_all_subgoals()
					status = STATUS_FAILED
					return {"status": STATUS_FAILED, "action": 0}
		var res: Dictionary = process_subgoals(ctx, now_tick)
		status = int(res.status)
		return res


## Composite: rescue trapped teammate (CAIGoalSave 0x78EE20/0x78EF70, ID 6).
class CAIGoalSave extends CAIGoalComposite:
	var target_path: Array[Vector2i] = []

	func _init(p_path: Array[Vector2i] = []) -> void:
		super._init(GOAL_SAVE)
		target_path = p_path.duplicate()

	func activate(_ctx: Dictionary, _now_tick: int) -> void:
		status = STATUS_ACTIVE
		remove_all_subgoals()
		if not target_path.is_empty():
			add_subgoal(CAIGoalMove.new(target_path, false))

	func process(ctx: Dictionary, now_tick: int) -> Dictionary:
		if status == STATUS_INACTIVE:
			activate(ctx, now_tick)
		var res: Dictionary = process_subgoals(ctx, now_tick)
		status = int(res.status)
		# Exact 0x78EF70 -> 0x78EE9C: if path finished but ally still trapped elsewhere, keep chasing
		if status == STATUS_COMPLETED:
			var grid: CGridManClass = ctx.get("grid", null)
			var cur: Vector2i = ctx.get("cell", Vector2i.ZERO)
			if grid != null and not grid.trapped_allies.is_empty() and grid.trapped_allies[0] != cur:
				status = STATUS_INACTIVE
				return {"status": STATUS_ACTIVE, "action": int(res.action)}
		return res


## Composite: Idols retreat to corner & never place bombs when Stalker/Santa appears (0x78B0B9, ID 11).
class CAIGoalAvoidStalker extends CAIGoalComposite:
	var corner_path: Array[Vector2i] = []

	func _init(p_path: Array[Vector2i] = []) -> void:
		super._init(GOAL_AVOID_STALKER)
		corner_path = p_path.duplicate()

	func activate(_ctx: Dictionary, _now_tick: int) -> void:
		status = STATUS_ACTIVE
		remove_all_subgoals()
		if not corner_path.is_empty():
			add_subgoal(CAIGoalMove.new(corner_path, true))

	func process(ctx: Dictionary, now_tick: int) -> Dictionary:
		if status == STATUS_INACTIVE:
			activate(ctx, now_tick)
		if subgoals.is_empty():
			return {"status": STATUS_ACTIVE, "action": CComponentAddOnAIClass.ACTION_STOP}
		var res: Dictionary = process_subgoals(ctx, now_tick)
		# Stay active & stationary at corner until Event 8 clears AvoidStalker
		if int(res.status) == STATUS_COMPLETED:
			status = STATUS_ACTIVE
			return {"status": STATUS_ACTIVE, "action": CComponentAddOnAIClass.ACTION_STOP}
		return res


## Base evaluator for CAIGoalThink arbitration (CAIGoalEvaluator 0xe41fb0).
class CAIGoalEvaluator extends RefCounted:
	var goal_id: int = 0
	var last_path: Array[Vector2i] = []

	func _init(p_goal_id: int = 0) -> void:
		goal_id = p_goal_id

	static func _roll_range(lo: int, hi: int, rng: RandomNumberGenerator = null) -> int:
		# sub_78BB75(lo, hi)
		if hi <= lo:
			return lo
		if rng != null:
			return rng.randi_range(lo, hi)
		return lo + (randi() % (hi - lo + 1))

	func calculate_desirability(_ctx: Dictionary, _now_tick: int, _rng: RandomNumberGenerator = null) -> int:
		return 0


class CAIGoalFightEvaluator extends CAIGoalEvaluator:
	func _init() -> void:
		super._init(GOAL_FIGHT)

	func calculate_desirability(ctx: Dictionary, now_tick: int, rng: RandomNumberGenerator = null) -> int:
		# Exact sub_78CD7D: 0 if at bomb cap or no enemy path; else 25..45 (flag 0) / 35..55
		last_path.clear()
		if int(ctx.get("bombs_placed", 0)) >= int(ctx.get("bombs_cap", 1)):
			return 0
		var grid: CGridManClass = ctx.get("grid", null)
		if grid == null or grid.enemies.is_empty():
			return 0
		var cur: Vector2i = ctx.get("cell", Vector2i.ZERO)
		var path: Array[Vector2i] = grid.find_path(cur, func(c: Vector2i) -> bool:
			for e in grid.enemies:
				if absi(c.x - e.x) + absi(c.y - e.y) <= 2:
					return true
			return false
		, false, now_tick)
		var already_near: bool = false
		for e in grid.enemies:
			if absi(cur.x - e.x) + absi(cur.y - e.y) <= 2:
				already_near = true
				break
		if path.is_empty() and not already_near:
			return 0
		last_path = path
		var flags: Array = ctx.get("ability_flags", [])
		return _roll_range(25, 45, rng) if (0 in flags) else _roll_range(35, 55, rng)


class CAIGoalGetItemEvaluator extends CAIGoalEvaluator:
	const EXCLUDED_ITEM_TYPES: Array[int] = [7, 8, 11] # sub_78D45B

	func _init() -> void:
		super._init(GOAL_GET_ITEM)

	func calculate_desirability(ctx: Dictionary, now_tick: int, rng: RandomNumberGenerator = null) -> int:
		# Exact sub_78D754: skips {7,8,11}; 30..50 for priority (unless flag 2), else 20..40
		last_path.clear()
		var grid: CGridManClass = ctx.get("grid", null)
		if grid == null or grid.items.is_empty():
			return 0
		var cur: Vector2i = ctx.get("cell", Vector2i.ZERO)
		var flags: Array = ctx.get("ability_flags", [])
		var check_priority: bool = not (2 in flags)
		var best_prio_path: Array[Vector2i] = []
		var best_any_path: Array[Vector2i] = []
		for it in grid.items:
			var it_type: int = int(it.get("item_type", 0))
			if it_type in EXCLUDED_ITEM_TYPES:
				continue
			var ic: Vector2i = it.get("cell", Vector2i(-1, -1))
			if not grid.is_cell_safe(ic, now_tick):
				continue
			var p: Array[Vector2i] = grid.find_path(cur, func(c: Vector2i) -> bool: return c == ic, false, now_tick)
			if p.is_empty():
				continue
			if check_priority and bool(it.get("priority", false)):
				if best_prio_path.is_empty() or p.size() < best_prio_path.size():
					best_prio_path = p
			elif best_any_path.is_empty() or p.size() < best_any_path.size():
				best_any_path = p
		if not best_prio_path.is_empty():
			last_path = best_prio_path
			return _roll_range(30, 50, rng)
		if not best_any_path.is_empty():
			last_path = best_any_path
			return _roll_range(20, 40, rng)
		return 0


class CAIGoalBlockBreakEvaluator extends CAIGoalEvaluator:
	func _init() -> void:
		super._init(GOAL_BLOCK_BREAK)

	func calculate_desirability(ctx: Dictionary, now_tick: int, rng: RandomNumberGenerator = null) -> int:
		# Exact sub_78CCB9: 0 if at bomb cap; 20..40 if path len <= 5, else 10..30
		last_path.clear()
		if int(ctx.get("bombs_placed", 0)) >= int(ctx.get("bombs_cap", 1)):
			return 0
		var grid: CGridManClass = ctx.get("grid", null)
		if grid == null:
			return 0
		var cur: Vector2i = ctx.get("cell", Vector2i.ZERO)
		var has_adj_box := func(c: Vector2i) -> bool:
			for d in CGridManClass.DIRS:
				if grid.get_tile(c + d) == CGridManClass.TILE_BOX:
					return true
			return false
		var already_adj: bool = has_adj_box.call(cur)
		var path: Array[Vector2i] = []
		if not already_adj:
			path = grid.find_path(cur, has_adj_box, false, now_tick)
		if path.is_empty() and not already_adj:
			return 0
		var bomb_c: Vector2i = cur if already_adj else path[path.size() - 1]
		if not grid.can_escape_bomb(bomb_c, int(ctx.get("bomb_power", 1)), now_tick):
			return 0
		last_path = path
		return _roll_range(20, 40, rng) if path.size() <= 5 else _roll_range(10, 30, rng)


class CAIGoalMoveAsideEvaluator extends CAIGoalEvaluator:
	func _init() -> void:
		super._init(GOAL_MOVE_ASIDE)

	func calculate_desirability(ctx: Dictionary, now_tick: int, rng: RandomNumberGenerator = null) -> int:
		# Exact sub_78CE49: 5..30 (flag 1) / 5..15; pick randomly among safe neighbors (0x791497 top 2..5)
		last_path.clear()
		var grid: CGridManClass = ctx.get("grid", null)
		if grid == null:
			return 0
		var cur: Vector2i = ctx.get("cell", Vector2i.ZERO)
		var safe_nbrs: Array[Vector2i] = []
		for d_idx in range(4):
			var nc: Vector2i = cur + CGridManClass.DIRS[d_idx]
			if grid.can_step_dir(cur, d_idx) and grid.is_walkable(nc) and not grid.bomb_cells.has(nc) and grid.is_cell_safe(nc, now_tick):
				safe_nbrs.append(nc)
		if safe_nbrs.is_empty():
			return 0
		var pick: int = rng.randi_range(0, safe_nbrs.size() - 1) if rng != null else (randi() % safe_nbrs.size())
		last_path = [safe_nbrs[pick]]
		var flags: Array = ctx.get("ability_flags", [])
		return _roll_range(5, 30, rng) if (1 in flags) else _roll_range(5, 15, rng)


class CAIGoalPushBlockEvaluator extends CAIGoalEvaluator:
	func _init() -> void:
		super._init(GOAL_PUSH_BLOCK)

	func calculate_desirability(ctx: Dictionary, now_tick: int, rng: RandomNumberGenerator = null) -> int:
		# Exact sub_78CED8 -> sub_79BA1D: 1..10 if movable box path found (ending on the box cell)
		last_path.clear()
		var grid: CGridManClass = ctx.get("grid", null)
		if grid == null:
			return 0
		var cur: Vector2i = ctx.get("cell", Vector2i.ZERO)
		var path: Array[Vector2i] = grid.find_push_block_path(cur, now_tick)
		if path.is_empty():
			return 0
		last_path = path
		return _roll_range(1, 10, rng)


## Root AI brain (CAIGoalThink 0xe421e8, ctor 0x791166, process 0x790E77, arbitrate 0x7903CB, msg 0x790C15).
class CAIGoalThink extends CAIGoalComposite:
	var evaluators: Array[CAIGoalEvaluator] = []
	var move_aside_streak: int = 0 # this[27]
	var move_aside_limit: int = 3  # this[28]: 3 or 6 (0x791382)
	var requested_item: String = "" # "Item/Shield" (0x790CB5), "Item/ItemNiddle" (0x790D50), or "Item/Spring" (0x78B82C)
	var requested_spring_dir: int = -1 # CA dir 0=L,1=U,2=R,3=D
	var abilities_nerfed: bool = false

	func _init(is_tutorial: bool = false, disable_fight: bool = false, extended_streak: bool = false) -> void:
		super._init(GOAL_THINK)
		move_aside_limit = 6 if extended_streak else 3
		# Exact registration order from sub_791166:
		evaluators.append(CAIGoalMoveAsideEvaluator.new())
		if not disable_fight:
			evaluators.append(CAIGoalFightEvaluator.new())
		evaluators.append(CAIGoalBlockBreakEvaluator.new())
		if not is_tutorial:
			evaluators.append(CAIGoalGetItemEvaluator.new())
		evaluators.append(CAIGoalPushBlockEvaluator.new())

	func arbitrate(ctx: Dictionary, now_tick: int, rng: RandomNumberGenerator = null) -> void:
		# Exact sub_7903CB (CAIGoalThink::AddNextSubgoal)
		var best_score: int = 0
		var best_eval: CAIGoalEvaluator = null
		for ev in evaluators:
			var sc: int = ev.calculate_desirability(ctx, now_tick, rng)
			if sc > best_score:
				best_score = sc
				best_eval = ev
		if best_eval == null:
			return
		var gid: int = best_eval.goal_id
		if gid != GOAL_MOVE_ASIDE:
			move_aside_streak = 0
		match gid:
			GOAL_FIGHT:
				add_subgoal(CAIGoalFight.new(best_eval.last_path))
			GOAL_GET_ITEM:
				add_subgoal(CAIGoalGetItem.new(best_eval.last_path))
			GOAL_BLOCK_BREAK:
				add_subgoal(CAIGoalBlockBreak.new(best_eval.last_path))
			GOAL_PUSH_BLOCK:
				add_subgoal(CAIGoalPushBlock.new(best_eval.last_path))
			GOAL_MOVE_ASIDE:
				var grid: CGridManClass = ctx.get("grid", null)
				var cur: Vector2i = ctx.get("cell", Vector2i.ZERO)
				if move_aside_streak >= move_aside_limit and grid != null and grid.is_cell_safe(cur, now_tick, 5):
					var r_ms: int = (rng.randi_range(0, 799) if rng != null else (randi() % 800)) + 100
					add_subgoal(CAIGoalWait.new(maxi(1, r_ms / 30)))
					move_aside_streak = 0
				else:
					add_subgoal(CAIGoalMoveAside.new(best_eval.last_path))
					move_aside_streak += 1

	func handle_message(msg_id: int, ctx: Dictionary, now_tick: int) -> bool:
		# Exact sub_790C15 (Events 1..8)
		match msg_id:
			1: # OnEventDanger (0x78F854)
				remove_subgoals_by_id(GOAL_ESCAPE)
				push_front(CAIGoalEscape.new())
				return true
			2: # OnEventSaveTeammate (0x78F322)
				var grid: CGridManClass = ctx.get("grid", null)
				if grid != null and not grid.trapped_allies.is_empty() and not has_subgoal_id(GOAL_SAVE):
					var cur: Vector2i = ctx.get("cell", Vector2i.ZERO)
					var ally_c: Vector2i = grid.trapped_allies[0]
					var spath: Array[Vector2i] = grid.find_path(cur, func(c: Vector2i) -> bool: return c == ally_c, false, now_tick)
					if not spath.is_empty():
						add_subgoal(CAIGoalSave.new(spath))
				return true
			3: # Path blocked (0x790733)
				remove_all_subgoals()
				return true
			4: # EventManyBombs -> Stupid (0x7907AF)
				if not has_subgoal_id(GOAL_STUPID):
					remove_all_subgoals()
					add_subgoal(CAIGoalStupid.new(20))
				return true
			5: # Special Event NPC Provocation (0x78F3D1)
				if not has_subgoal_id(GOAL_PROVOCATION):
					var dur: int = maxi(1, int(ctx.get("provocation_ticks", 30)))
					push_front(CAIGoalProvocation.new(dur))
				return true
			6: # All humans dead -> nerf abilities + Stupid (0x790829)
				abilities_nerfed = true
				remove_all_subgoals()
				add_subgoal(CAIGoalStupid.new(30))
				return true
			7: # Stalker/Santa appear -> AvoidStalker (0x790932)
				remove_all_subgoals()
				var corner_path: Array[Vector2i] = _find_corner_path(ctx, now_tick)
				add_subgoal(CAIGoalAvoidStalker.new(corner_path))
				return true
			8: # Stalker/Santa end -> MoveAside (0x7909AC)
				remove_all_subgoals()
				add_subgoal(CAIGoalMoveAside.new([]))
				return true
		return false

	func _find_corner_path(ctx: Dictionary, now_tick: int) -> Array[Vector2i]:
		# Exact sub_78FB5B (0x78fb98..0x78fc78): retreat to corner opposite Stalker, with closest-reachable fallback if corner is blocked
		var grid: CGridManClass = ctx.get("grid", null)
		if grid == null:
			return []
		var cur: Vector2i = ctx.get("cell", Vector2i.ZERO)
		var stalker_c: Vector2i = ctx.get("stalker_cell", Vector2i(7, 6))
		var target := Vector2i(
			0 if stalker_c.x >= cur.x else grid.cols - 1,
			0 if stalker_c.y >= cur.y else grid.rows - 1
		)
		var exact: Array[Vector2i] = grid.find_path(cur, func(c: Vector2i) -> bool: return c == target, true, now_tick)
		if not exact.is_empty() or cur == target:
			return exact
		var queue: Array[Vector2i] = [cur]
		var parent: Dictionary = {cur: cur}
		var best_c: Vector2i = cur
		var best_d: int = absi(cur.x - target.x) + absi(cur.y - target.y)
		var head: int = 0
		while head < queue.size() and head < 256:
			var c: Vector2i = queue[head]
			head += 1
			for d in CGridManClass.DIRS:
				var nxt: Vector2i = c + d
				if parent.has(nxt) or not grid.is_walkable(nxt) or grid.bomb_cells.has(nxt):
					continue
				parent[nxt] = c
				queue.append(nxt)
				var md: int = absi(nxt.x - target.x) + absi(nxt.y - target.y)
				if md < best_d:
					best_d = md
					best_c = nxt
		if best_c == cur:
			return []
		var path: Array[Vector2i] = []
		var step: Vector2i = best_c
		while step != cur:
			path.append(step)
			step = parent[step]
		path.reverse()
		return path

	func process(ctx: Dictionary, now_tick: int) -> Dictionary:
		# Exact sub_790E77: arbitrate if empty -> process_subgoals -> Spring Escape (0x78B82C), Auto-Shield (0x790CB5) & Auto-Needle (0x790D50)
		requested_item = ""
		requested_spring_dir = -1
		var rng: RandomNumberGenerator = ctx.get("rng", null)
		if subgoals.is_empty():
			arbitrate(ctx, now_tick, rng)
		var res: Dictionary = process_subgoals(ctx, now_tick)
		var active_sg: CAIGoal = get_active_subgoal()
		if active_sg is CAIGoalEscape and (active_sg as CAIGoalEscape).requested_spring_dir >= 0:
			requested_item = "Item/Spring"
			requested_spring_dir = (active_sg as CAIGoalEscape).requested_spring_dir
		var flags: Array = ctx.get("ability_flags", [])
		var grid: CGridManClass = ctx.get("grid", null)
		# Auto-Shield (0x790CB5)
		if requested_item.is_empty() and (4 in flags) and not bool(ctx.get("is_shielded", false)) and bool(ctx.get("has_shield", false)):
			var hb: Rect2 = ctx.get("hitbox", Rect2())
			if grid != null and grid.is_hitbox_in_danger(hb, now_tick):
				requested_item = "Item/Shield"
		# Auto-Needle (0x790D50)
		if (4 in flags) and bool(ctx.get("in_bubble", false)) and bool(ctx.get("has_needle", false)):
			var cur: Vector2i = ctx.get("cell", Vector2i.ZERO)
			var enemy_close: bool = false
			if grid != null:
				for e in grid.enemies:
					if absi(e.x - cur.x) + absi(e.y - cur.y) <= 3:
						enemy_close = true
						break
			var low_bubble_time: bool = int(ctx.get("bubble_remaining_ticks", 999)) < int(ctx.get("bubble_needle_threshold", 30))
			if enemy_close or low_bubble_time:
				requested_item = "Item/ItemNiddle"
		# Save trapped teammate check (0x78F3A5)
		if grid != null and not grid.trapped_allies.is_empty() and not has_subgoal_id(GOAL_ESCAPE) and not has_subgoal_id(GOAL_SAVE) and not has_subgoal_id(GOAL_AVOID_STALKER):
			var cur: Vector2i = ctx.get("cell", Vector2i.ZERO)
			var ally_c: Vector2i = grid.trapped_allies[0]
			var spath: Array[Vector2i] = grid.find_path(cur, func(c: Vector2i) -> bool: return c == ally_c, false, now_tick)
			if not spath.is_empty():
				push_front(CAIGoalSave.new(spath))
		return res
