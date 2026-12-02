class_name CGridMan
extends RefCounted

## Pure AI tactical grid (CA.exe RTTI .?AVCGridMan@@ @ 0xe422bc, ctor sub_799BB2,
## AddBomb sub_79A241, IsCellInDanger sub_798FFE -> sub_798E02, PathCheck sub_79AC4A).

const CComponentAddOnAIClass = preload("res://scripts/modes/c_component_addon_ai.gd")

const CELL_SIZE := 40
const TILE_OPEN := 0
const TILE_STATIC := 1
const TILE_BOX := 2
const TILE_MOVABLE_BOX := 3

const DIRS: Array[Vector2i] = [Vector2i(-1, 0), Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1)] # 0=L,1=U,2=R,3=D

var cols: int = 15
var rows: int = 13
var tiles: PackedInt32Array = PackedInt32Array()
var passable_masks: PackedInt32Array = PackedInt32Array() # 4-bit player passability (0=L,1=U,2=R,3=D), 0xF = all open (0x793999)
var danger_until: PackedInt32Array = PackedInt32Array()
var bomb_place_tick: PackedInt32Array = PackedInt32Array()  # Earliest bomb place_tick (0x7938FB / 0x793E62)
var flame_start_tick: PackedInt32Array = PackedInt32Array() # Active flame start_tick (0x793911 / 0x793E62)
var bomb_cells: Dictionary = {} # Vector2i -> true (solid bomb cells cannot be walked into)
var chain_ground_cells: Dictionary = {} # Vector2i -> true (b[24] != 0: IslandA* / Cliff* / Waterway*)
var player_cells: Dictionary = {} # Vector2i -> true (alive other players, 0x798821)
var _bombs_list: Array[Dictionary] = [] # [{cell, power, place_tick, fuse_ticks}] for chain propagation (0x799C96)
var bomb_gen: int = 0 # this[5] incremented on add_bomb (0x79a33c)
var items: Array[Dictionary] = [] # [{cell: Vector2i, item_type: int, priority: bool}]
var enemies: Array[Vector2i] = []
var trapped_allies: Array[Vector2i] = []

func _init(p_cols: int = 15, p_rows: int = 13) -> void:
	resize(p_cols, p_rows)

func resize(p_cols: int, p_rows: int) -> void:
	cols = maxi(1, p_cols)
	rows = maxi(1, p_rows)
	var n: int = cols * rows
	tiles.resize(n)
	tiles.fill(TILE_OPEN)
	passable_masks.resize(n)
	passable_masks.fill(0xF)
	danger_until.resize(n)
	danger_until.fill(0)
	bomb_place_tick.resize(n)
	bomb_place_tick.fill(0)
	flame_start_tick.resize(n)
	flame_start_tick.fill(0)
	bomb_cells.clear()
	chain_ground_cells.clear()
	_bombs_list.clear()
	bomb_gen = 0
	items.clear()
	enemies.clear()
	trapped_allies.clear()

func in_bounds(c: Vector2i) -> bool:
	return c.x >= 0 and c.x < cols and c.y >= 0 and c.y < rows

func _idx(c: Vector2i) -> int:
	return c.y * cols + c.x

func set_tile(c: Vector2i, kind: int) -> void:
	if in_bounds(c):
		tiles[_idx(c)] = kind

func set_passable_mask(c: Vector2i, mask: int) -> void:
	if in_bounds(c):
		passable_masks[_idx(c)] = mask & 0xF

func set_chain_ground_cell(c: Vector2i, enabled: bool = true) -> void:
	if not in_bounds(c):
		return
	if enabled:
		chain_ground_cells[c] = true
	else:
		chain_ground_cells.erase(c)

func can_step_dir(from_c: Vector2i, dir_idx: int) -> bool:
	# Exact sub_793999 + sub_793D20 (0x793999 / 0x793D20): exit bit on from_c & opposite entry bit on to_c
	if dir_idx < 0 or dir_idx > 3 or not in_bounds(from_c):
		return false
	var to_c: Vector2i = from_c + DIRS[dir_idx]
	if not in_bounds(to_c):
		return false
	if (passable_masks[_idx(from_c)] & (1 << dir_idx)) == 0:
		return false
	var opp: int = (dir_idx + 2) % 4
	return (passable_masks[_idx(to_c)] & (1 << opp)) != 0

func get_tile(c: Vector2i) -> int:
	return tiles[_idx(c)] if in_bounds(c) else TILE_STATIC

func is_walkable(c: Vector2i) -> bool:
	return in_bounds(c) and tiles[_idx(c)] == TILE_OPEN

func clear_danger() -> void:
	danger_until.fill(0)
	bomb_place_tick.fill(0)
	flame_start_tick.fill(0)
	bomb_cells.clear()
	chain_ground_cells.clear()
	_bombs_list.clear()

func set_cell_danger(c: Vector2i, until_tick: int) -> void:
	if not in_bounds(c):
		return
	var i: int = _idx(c)
	if until_tick > danger_until[i]:
		danger_until[i] = until_tick

func set_flame(c: Vector2i, start_tick: int) -> void:
	# Exact 0x793E62: active flame blocks cell for 26 ticks (enter_tick < v5 + 26)
	if not in_bounds(c):
		return
	var i: int = _idx(c)
	if flame_start_tick[i] == 0 or start_tick > flame_start_tick[i]:
		flame_start_tick[i] = maxi(1, start_tick)
	set_cell_danger(c, start_tick + 26)

func _stamp_cell(nc: Vector2i, p_tick: int, until_t: int, affected: Array[Vector2i]) -> int:
	if not in_bounds(nc):
		return TILE_STATIC
	var k: int = tiles[_idx(nc)]
	if k == TILE_STATIC:
		return TILE_STATIC
	var ni: int = _idx(nc)
	if bomb_place_tick[ni] == 0 or p_tick < bomb_place_tick[ni]:
		bomb_place_tick[ni] = p_tick
	set_cell_danger(nc, until_t)
	if not affected.has(nc):
		affected.append(nc)
	return k

func _stamp_bomb_ray(c: Vector2i, power: int, p_tick: int, until_t: int) -> Array[Vector2i]:
	var affected: Array[Vector2i] = []
	_stamp_cell(c, p_tick, until_t, affected)
	for d in DIRS:
		for step in range(1, maxi(1, power) + 1):
			var nc: Vector2i = c + d * step
			var k: int = _stamp_cell(nc, p_tick, until_t, affected)
			if k == TILE_STATIC or k == TILE_BOX or k == TILE_MOVABLE_BOX:
				break
	# Exact 0x72AFC1 (0x72b250..0x72b48b): b[24] != 0 links all other b[24] cells + 1-cell cross
	if chain_ground_cells.has(c):
		for lc: Vector2i in chain_ground_cells.keys():
			if lc == c:
				continue
			_stamp_cell(lc, p_tick, until_t, affected)
			for d in DIRS:
				_stamp_cell(lc + d, p_tick, until_t, affected)
	return affected

func add_bomb(c: Vector2i, power: int, now_tick: int, fuse_ticks: int = 100) -> void:
	# Exact sub_79A241 + chain-reaction propagation sub_799C96
	if not in_bounds(c):
		return
	var p_tick: int = maxi(1, now_tick)
	# If this bomb sits inside an earlier bomb's blast ray, inherit its earlier explosion time
	var cur_earliest: int = bomb_place_tick[_idx(c)]
	if cur_earliest > 0 and cur_earliest < p_tick:
		p_tick = cur_earliest
	var until_t: int = p_tick + maxi(1, fuse_ticks)
	bomb_cells[c] = true
	var entry := {"cell": c, "power": power, "place_tick": p_tick, "fuse_ticks": fuse_ticks}
	_bombs_list.append(entry)
	var affected: Array[Vector2i] = _stamp_bomb_ray(c, power, p_tick, until_t)
	# Chain-reaction: propagate earlier p_tick to any existing bomb caught in this ray
	var queue: Array[Dictionary] = [entry]
	while not queue.is_empty():
		var cur_b: Dictionary = queue.pop_front()
		var cur_aff: Array[Vector2i] = affected if cur_b == entry else _stamp_bomb_ray(cur_b.cell, int(cur_b.power), int(cur_b.place_tick), int(cur_b.place_tick) + maxi(1, int(cur_b.fuse_ticks)))
		for other in _bombs_list:
			if other != cur_b and int(other.place_tick) > int(cur_b.place_tick) and (other.cell in cur_aff):
				other["place_tick"] = int(cur_b.place_tick)
				_stamp_bomb_ray(other.cell, int(other.power), int(other.place_tick), int(other.place_tick) + maxi(1, int(other.fuse_ticks)))
				queue.append(other)
	bomb_gen += 1

func is_cell_safe(c: Vector2i, now_tick: int, lookahead_ticks: int = 0) -> bool:
	if not in_bounds(c):
		return false
	var du: int = danger_until[_idx(c)]
	return du == 0 or du < (now_tick + lookahead_ticks)

func is_cell_safe_interval(c: Vector2i, enter_tick: int, exit_tick: int) -> bool:
	# Exact CGridCell::IsSafe (0x794CB3 -> 0x793E62): 26t flame block, 40t fresh-bomb traversal window
	if not in_bounds(c) or not is_walkable(c):
		return false
	var i: int = _idx(c)
	var f_t: int = flame_start_tick[i]
	if f_t > 0 and enter_tick < f_t + 26:
		return false
	var b_t: int = bomb_place_tick[i]
	if b_t > 0 and exit_tick > b_t + 40:
		return false
	return true

func count_open_neighbors(c: Vector2i) -> int:
	# Exact sub_795781 -> sub_794C6B: number of walkable & passable adjacent cells (4 = open intersection)
	var cnt: int = 0
	for d_idx in range(4):
		var nc: Vector2i = c + DIRS[d_idx]
		if can_step_dir(c, d_idx) and is_walkable(nc) and not bomb_cells.has(nc):
			cnt += 1
	return cnt

func is_hitbox_in_danger(hitbox: Rect2, now_tick: int) -> bool:
	# Exact sub_798E02 @ 0x798fb5: unsafe overlap area >= 2 * w * h / 3
	if hitbox.size.x <= 0.0 or hitbox.size.y <= 0.0:
		return false
	var min_x: int = int(floor(hitbox.position.x / float(CELL_SIZE)))
	var max_x: int = int(floor((hitbox.position.x + hitbox.size.x - 0.001) / float(CELL_SIZE)))
	var min_y: int = int(floor(hitbox.position.y / float(CELL_SIZE)))
	var max_y: int = int(floor((hitbox.position.y + hitbox.size.y - 0.001) / float(CELL_SIZE)))
	var unsafe_area: float = 0.0
	for gy in range(min_y, max_y + 1):
		for gx in range(min_x, max_x + 1):
			var cell := Vector2i(gx, gy)
			if not is_cell_safe(cell, now_tick):
				var cell_rect := Rect2(gx * CELL_SIZE, gy * CELL_SIZE, CELL_SIZE, CELL_SIZE)
				var inter: Rect2 = hitbox.intersection(cell_rect)
				if inter.size.x > 0.0 and inter.size.y > 0.0:
					unsafe_area += inter.size.x * inter.size.y
	@warning_ignore("integer_division")
	var threshold: float = float((2 * int(hitbox.size.x) * int(hitbox.size.y)) / 3)
	return unsafe_area >= threshold

static func calc_search_tick_jitter(ai_level: int, has_nearby_enemy: bool, rng: RandomNumberGenerator = null, safe_cnt: int = 0, unsafe_cnt: int = 0, enemy_min_dist: int = 999) -> int:
	# Exact sub_7900A8 (0x7900A8) + sub_78FE89 ("Threat Surrounded", 0x78FE89):
	# Ability 7 delay + Ability 8 panic delay when < pct% safe & enemy <= dist; Lv4..5 == 0
	var ab_map: Dictionary = CComponentAddOnAIClass.get_level_abilities(ai_level).get("abilities", {})
	var v8: int = 0
	if has_nearby_enemy:
		var ab7: Array = ab_map.get(7, [])
		if ab7.size() >= 3:
			@warning_ignore("integer_division")
			v8 += maxi(0, int(ab7[2]) / 30)
	var ab8: Array = ab_map.get(8, [])
	if ab8.size() >= 3 and (safe_cnt + unsafe_cnt) > 9:
		if 100 * safe_cnt < int(ab8[0]) * (safe_cnt + unsafe_cnt) and enemy_min_dist <= int(ab8[1]):
			@warning_ignore("integer_division")
			v8 += maxi(0, int(ab8[2]) / 30)
	if v8 == 0:
		return 0
	var neg: bool = (rng.randi() & 1) != 0 if rng != null else (randi() & 1) != 0
	return -v8 if neg else v8

func find_path(start: Vector2i, goal_pred: Callable, allow_danger: bool, now_tick: int, max_steps: int = 64, ticks_per_cell: int = 8, top_k: int = 1, rng: RandomNumberGenerator = null) -> Array[Vector2i]:
	# Space-time BFS using 0x793E62 (is_cell_safe_interval) + escape tie-breaking (sub_79B760) + top-K sampling (0x790697)
	if not in_bounds(start):
		return []
	if goal_pred.call(start):
		return []
	var queue: Array[Vector2i] = [start]
	var parent: Dictionary = {start: start}
	var dist: Dictionary = {start: 0}
	var head: int = 0
	var candidates: Array[Dictionary] = [] # [{cell, dist, exits}]
	var best_dist: int = 999999
	var max_cand: int = maxi(1, top_k)
	while head < queue.size() and head < max_steps * 4:
		var cur: Vector2i = queue[head]
		head += 1
		var cur_d: int = int(dist[cur])
		if candidates.size() >= max_cand and cur_d >= best_dist:
			break
		var next_d: int = cur_d + 1
		var enter_t: int = now_tick + next_d * ticks_per_cell
		var exit_t: int = enter_t + ticks_per_cell
		for d_idx in range(4):
			var nxt: Vector2i = cur + DIRS[d_idx]
			if parent.has(nxt) or not can_step_dir(cur, d_idx) or not is_walkable(nxt) or bomb_cells.has(nxt):
				continue
			if allow_danger:
				# Never walk into active flames (0x793E62: enter_t < flame_start + 26)
				var f_t: int = flame_start_tick[_idx(nxt)]
				if f_t > 0 and enter_t < f_t + 26:
					continue
			else:
				if not is_cell_safe(nxt, now_tick) and not is_cell_safe_interval(nxt, enter_t, exit_t):
					continue
			parent[nxt] = cur
			dist[nxt] = next_d
			if goal_pred.call(nxt):
				var exits: int = count_open_neighbors(nxt)
				if next_d < best_dist:
					best_dist = next_d
				candidates.append({"cell": nxt, "dist": next_d, "exits": exits})
			elif candidates.size() < max_cand or next_d < best_dist:
				queue.append(nxt)
	if candidates.is_empty():
		return []
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a.dist) != int(b.dist):
			return int(a.dist) < int(b.dist)
		return int(a.exits) > int(b.exits)
	)
	var pick_n: int = mini(max_cand, candidates.size())
	var pick_idx: int = 0 if pick_n <= 1 else (rng.randi_range(0, pick_n - 1) if rng != null else (randi() % pick_n))
	var found: Vector2i = candidates[pick_idx].cell
	var path: Array[Vector2i] = []
	var step_c: Vector2i = found
	while step_c != start:
		path.append(step_c)
		step_c = parent[step_c]
	path.reverse()
	return path

func can_escape_bomb(bomb_c: Vector2i, power: int, now_tick: int) -> bool:
	# Quick BFS: checks if at least 1 walkable cell within 5 steps is outside bomb_c's cross blast
	if not in_bounds(bomb_c):
		return false
	var blast: Dictionary = {bomb_c: true}
	for d in DIRS:
		for step in range(1, maxi(1, power) + 1):
			var nc: Vector2i = bomb_c + d * step
			if not in_bounds(nc):
				break
			var k: int = tiles[_idx(nc)]
			if k == TILE_STATIC:
				break
			blast[nc] = true
			if k == TILE_BOX or k == TILE_MOVABLE_BOX:
				break
	var esc := find_path(bomb_c, func(c: Vector2i) -> bool: return not blast.has(c) and is_cell_safe(c, now_tick), true, now_tick, 20)
	return not esc.is_empty() and esc.size() <= 5

func find_push_block_path(start: Vector2i, now_tick: int, max_steps: int = 32, ticks_per_cell: int = 8) -> Array[Vector2i]:
	# Exact sub_79BA1D + sub_798899 (0x79BA1D / 0x798899): BFS to a pushable TILE_MOVABLE_BOX whose far side is open, safe & unoccupied; path ends ON the box cell (mode 7)
	if not in_bounds(start):
		return []
	var queue: Array[Vector2i] = [start]
	var parent: Dictionary = {start: start}
	var dist: Dictionary = {start: 0}
	var head: int = 0
	while head < queue.size() and head < max_steps * 4:
		var cur: Vector2i = queue[head]
		head += 1
		var next_d: int = int(dist[cur]) + 1
		var enter_t: int = now_tick + next_d * ticks_per_cell
		var exit_t: int = enter_t + ticks_per_cell
		for d_idx in range(4):
			var d: Vector2i = DIRS[d_idx]
			var nxt: Vector2i = cur + d
			if parent.has(nxt) or not can_step_dir(cur, d_idx):
				continue
			if get_tile(nxt) == TILE_MOVABLE_BOX:
				var beyond: Vector2i = nxt + d
				if can_step_dir(nxt, d_idx) and is_walkable(beyond) and not bomb_cells.has(beyond) and not player_cells.has(beyond) and is_cell_safe(beyond, now_tick) and is_cell_safe(nxt, now_tick):
					var path: Array[Vector2i] = [nxt]
					var step_c: Vector2i = cur
					while step_c != start:
						path.append(step_c)
						step_c = parent[step_c]
					path.reverse()
					return path
				continue
			if not is_walkable(nxt) or bomb_cells.has(nxt):
				continue
			if not is_cell_safe(nxt, now_tick) and not is_cell_safe_interval(nxt, enter_t, exit_t):
				continue
			parent[nxt] = cur
			dist[nxt] = next_d
			queue.append(nxt)
	return []

func is_path_valid(cur_cell: Vector2i, path: Array[Vector2i], now_tick: int, allow_danger: bool = false, allow_push_box: bool = false) -> bool:
	# From sub_79AC4A + sub_78DEFE (mode 7 allows final TILE_MOVABLE_BOX cell)
	if path.is_empty():
		return false
	var prev: Vector2i = cur_cell
	var last_idx: int = path.size() - 1
	for idx in range(path.size()):
		var c: Vector2i = path[idx]
		var diff: Vector2i = c - prev
		if absi(diff.x) + absi(diff.y) != 1:
			if idx == 0 and diff == Vector2i.ZERO:
				pass
			else:
				return false
		else:
			var d_idx: int = -1
			for k in range(4):
				if DIRS[k] == diff:
					d_idx = k
					break
			if d_idx < 0 or not can_step_dir(prev, d_idx):
				return false
		var is_push_target: bool = allow_push_box and idx == last_idx and get_tile(c) == TILE_MOVABLE_BOX
		if not is_push_target and not is_walkable(c):
			return false
		if not allow_danger and not is_cell_safe(c, now_tick):
			return false
		prev = c
	return true

func can_spring_escape(cur_cell: Vector2i, dir_idx: int, max_jump_cells: int, now_tick: int) -> bool:
	# Exact CA.exe sub_794D06 (0x794D06): dist=1 must be blocked, first open cell at dist 2..max_jump_cells+1 must be safe
	var max_j: int = clampi(max_jump_cells, 0, 3)
	if max_j <= 0 or dir_idx < 0 or dir_idx > 3 or not in_bounds(cur_cell):
		return false
	var step_v: Vector2i = DIRS[dir_idx]
	var c1: Vector2i = cur_cell + step_v
	if not in_bounds(c1) or (is_walkable(c1) and not bomb_cells.has(c1)):
		return false
	for jumped in range(1, max_j + 1):
		var land: Vector2i = cur_cell + step_v * (jumped + 1)
		if not in_bounds(land):
			return false
		if not is_walkable(land) or bomb_cells.has(land):
			continue
		return is_cell_safe(land, now_tick)
	return false

static func dir_to_move_bits(from_cell: Vector2i, to_cell: Vector2i) -> int:
	# CAIPlayer::Update (0x7929E9): 1=L, 2=U, 3=R, 4=D
	var d: Vector2i = to_cell - from_cell
	if d.x < 0: return 1
	if d.y < 0: return 2
	if d.x > 0: return 3
	if d.y > 0: return 4
	return 0
