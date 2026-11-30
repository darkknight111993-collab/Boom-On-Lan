class_name CGODart
extends "res://scripts/objects/c_game_object.gd"

## CGODart - Visual thrown dart projectile (CA.exe ??_7CGODart@@6B@ @ 0xC30394).
## Exact parity with CGOBomber::UseDart (0x599ECE), CGODart::Init (0x57EC06), and CGODart::Update (0x57EC6C).
## Target/wall raycast happens once at fire time (0x599fa2..0x59a002); CGODart flies 30px per 30ms tick
## and triggers bomb detonation on arrival (1200 * dist / 1000 ms).

signal hit_target(target: Node2D)
signal expired()

# Directions matching CGOBomber: 0: Down, 1: Up, 2: Left, 3: Right
const DIR_DOWN := 0
const DIR_UP := 1
const DIR_LEFT := 2
const DIR_RIGHT := 3

const DIR_STEPS: Array[Vector2i] = [
	Vector2i(0, 1),  # DOWN
	Vector2i(0, -1), # UP
	Vector2i(-1, 0), # LEFT
	Vector2i(1, 0),  # RIGHT
]

# ThrownDart frames mapping from ObjectTable (0=Left, 1=Up, 2=Right, 3=Down) -> CGOBomber dir (0=D,1=U,2=L,3=R)
const DIR_FRAMES: Array[int] = [3, 1, 0, 2]
const STEP_PX := 30 # 30 px per 30ms tick = 1000 px/s (0x57EC6C @ 0x57ec98..0x57ecc6)

@export var direction: int = DIR_DOWN
@export var max_distance: int = 600 # this[36] (0x57ec57)

var owner_bomber: Node2D = null
var target_bomb: Node2D = null
var distance_traveled: int = 0 # this[37] (0x57ec50)
var active: bool = true
var _spawn_pos: Vector2 = Vector2.ZERO
var _has_spawn_pos: bool = false

static func raycast(
	start_cell: Vector2i,
	p_direction: int,
	cols: int,
	rows: int,
	find_bomb_cb: Callable = Callable(),
	is_blocked_cb: Callable = Callable()
) -> Dictionary:
	# Exact CA.exe CGOBomber::UseDart (0x599ECE @ 0x599fa2..0x59a002)
	var step_dir: Vector2i = DIR_STEPS[clampi(p_direction, 0, 3)]
	var cell: Vector2i = start_cell
	var dist_px: int = CELL_SIZE
	var hit_bomb: Node2D = null
	while true:
		cell += step_dir
		if cell.x < 0 or cell.x >= cols or cell.y < 0 or cell.y >= rows:
			break
		if find_bomb_cb.is_valid():
			var b: Variant = find_bomb_cb.call(cell)
			if b != null and is_instance_valid(b) and b.get("is_exploded") != true:
				hit_bomb = b as Node2D
				break
		if is_blocked_cb.is_valid() and bool(is_blocked_cb.call(cell)):
			break
		dist_px += CELL_SIZE
	return {
		"distance_px": dist_px,
		"hit_bomb": hit_bomb,
		"hit_cell": cell,
		"explode_delay_ms": int(1200 * dist_px / 1000),
	}

func _ready() -> void:
	super._ready()
	if _has_spawn_pos:
		position = _spawn_pos # Preserve exact spawn offset (CGameObject._ready resets to cell anchor)
	_update_direction_frame()

func setup(
	p_owner: Node2D,
	p_start_pos: Vector2,
	p_direction: int,
	p_map_origin: Vector2 = Vector2(20, 41),
	p_max_distance: int = 600,
	p_target_bomb: Node2D = null
) -> void:
	# Exact CA.exe sub_599ECE -> sub_57EC06: (40*gx, 40*(gy+1)-20)
	owner_bomber = p_owner
	map_origin = p_map_origin
	if p_owner != null and "cell" in p_owner:
		cell = p_owner.cell
	direction = clampi(p_direction, 0, 3)
	max_distance = maxi(p_max_distance, STEP_PX)
	distance_traveled = 0
	target_bomb = p_target_bomb
	active = true
	_spawn_pos = p_start_pos + Vector2(0.0, -20.0)
	_has_spawn_pos = true
	position = _spawn_pos
	z_index = calc_airborne_z(position.x - map_origin.x, position.y - map_origin.y)
	_update_direction_frame()

func _update_direction_frame() -> void:
	var fr_idx: int = DIR_FRAMES[clampi(direction, 0, 3)]
	play_anim("Item/ThrownDart", [[fr_idx, 999]], false)

func step_tick() -> void:
	# Exact CA.exe CGODart::Update (0x57EC6C): +30px/tick, disappear when traveled + 30 > max_distance
	if not active:
		return
	var step_dir: Vector2i = DIR_STEPS[clampi(direction, 0, 3)]
	position += Vector2(step_dir.x * STEP_PX, step_dir.y * STEP_PX)
	distance_traveled += STEP_PX
	if distance_traveled + STEP_PX > max_distance:
		distance_traveled = max_distance
		if target_bomb != null and is_instance_valid(target_bomb) and target_bomb.get("is_exploded") != true:
			hit_target.emit(target_bomb)
			if target_bomb.has_method("explode"):
				target_bomb.explode()
		expire()

func expire() -> void:
	if not active:
		return
	active = false
	expired.emit()
	queue_free()
