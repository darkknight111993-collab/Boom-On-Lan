class_name CGOMonMissile
extends Node2D

## Season 2 Monster Missile projectile (createmonmissile action).
## Renders real MonsterSeason2/Bomb_M_Missile00..06 sprites and travels along angle.

var velocity: Vector2 = Vector2.ZERO
var max_dist: float = 300.0
var traveled: float = 0.0
var missile_type: int = 5
var angle_deg: float = 0.0
var active: bool = true
var sprite_path: String = ""
var _sp: Sprite2D = null
var _anim_t: float = 0.0

static func resolve_missile_sprite_path(p_type: int, p_angle_deg: float) -> String:
	var t := clampi(p_type, 0, 6)
	if t == 5:
		var ang_idx := int(round(fposmod(p_angle_deg, 360.0) / 30.0)) % 12
		return "MonsterSeason2/Bomb_M_Missile05_%02d" % ang_idx
	return "MonsterSeason2/Bomb_M_Missile%02d" % t

func setup(start_pos: Vector2, p_angle_deg: float, p_speed: float = 5.0, p_max_len: float = 300.0, p_type: int = 5) -> void:
	position = start_pos
	angle_deg = p_angle_deg
	missile_type = p_type
	max_dist = maxf(40.0, p_max_len)
	traveled = 0.0
	active = true
	var rad := deg_to_rad(p_angle_deg)
	var px_per_sec := clampf(p_speed * 36.0, 60.0, 360.0)
	velocity = Vector2(cos(rad), sin(rad)) * px_per_sec
	sprite_path = resolve_missile_sprite_path(p_type, p_angle_deg)
	z_index = CGameObject.Z_AIRBORNE_BASE + 10
	if _sp == null:
		_sp = Sprite2D.new()
		_sp.centered = false
		add_child(_sp)
	_update_frame()

func _update_frame() -> void:
	if _sp == null or not is_inside_tree():
		return
	var sdb := get_node_or_null("/root/SpriteDB")
	if sdb == null:
		return
	var f_idx := int(_anim_t * 12.0) % 4
	var f: Dictionary = sdb.get_frame(sprite_path, f_idx)
	if f.is_empty():
		f = sdb.get_frame(sprite_path, 0)
	if not f.is_empty() and f.get("texture") != null:
		_sp.texture = f["texture"]
		_sp.position = -f["offset"]

static func get_hitbox_spec(p_type: int) -> Rect2:
	# Exact CA.exe sub_6D8346 -> sub_57A39F(ox, oy, w, h) per missiletype (0..6)
	var t := clampi(p_type, 0, 6)
	if t <= 1:
		return Rect2(9.0, 5.0, 17.0, 17.0)
	if t == 2:
		return Rect2(10.0, -5.0, 20.0, 10.0)
	if t <= 4:
		return Rect2(10.0, -42.0, 35.0, 35.0)
	if t == 5:
		return Rect2(8.0, 6.0, 8.0, 8.0)
	return Rect2(-2.0, -50.0, 35.0, 35.0)

func get_hitbox_rect() -> Rect2:
	var spec := get_hitbox_spec(missile_type)
	return Rect2(position + spec.position, spec.size)

func step_missile(
	delta: float,
	players: Array,
	map_origin: Vector2 = Vector2.ZERO,
	grid_cols: int = 0,
	grid_rows: int = 0,
	tile_blocked_cb: Callable = Callable(),
	flame_check_cb: Callable = Callable()
) -> bool:
	if not active:
		return false
	var dp := velocity * delta
	position += dp
	traveled += dp.length()
	_anim_t += delta
	_update_frame()

	# Map bounds check (CA.exe sub_57AFBF: 0 <= cx <= 40*cols && 0 <= cy <= 40*rows + 39)
	if grid_cols > 0 and grid_rows > 0:
		var local_pos := position - map_origin
		if local_pos.x < 0.0 or local_pos.x > 40.0 * float(grid_cols) or local_pos.y < 0.0 or local_pos.y > 40.0 * float(grid_rows) + 39.0:
			active = false
			return false

	# Solid/box tile collision (CA.exe sub_57B0EB -> sub_72C18E(map, row, col, 1, 1); inclusive max bound)
	if tile_blocked_cb.is_valid():
		var hb := get_hitbox_rect()
		var min_local := hb.position - map_origin
		var max_local := (hb.position + hb.size - Vector2.ONE) - map_origin
		var min_gx := int(floor(min_local.x / 40.0))
		var max_gx := int(floor(max_local.x / 40.0))
		var min_gy := int(floor(min_local.y / 40.0))
		var max_gy := int(floor(max_local.y / 40.0))
		for gy in range(min_gy, max_gy + 1):
			for gx in range(min_gx, max_gx + 1):
				if bool(tile_blocked_cb.call(gx, gy)):
					active = false
					return false

	# Bomber collision (CA.exe sub_57BCFF)
	for p in players:
		if not is_instance_valid(p) or not p.get("alive") or p.get("in_bubble"):
			continue
		var p_center: Vector2 = p.position + Vector2(20.0, -20.0)
		if position.distance_to(p_center) < 24.0:
			if p.has_method("trap_in_bubble"):
				p.trap_in_bubble()
			active = false
			return false

	# Active flame collision (CA.exe sub_57B196)
	if flame_check_cb.is_valid():
		var lp := position - map_origin
		var c := Vector2i(int(floor(lp.x / 40.0)), int(floor(lp.y / 40.0)))
		if bool(flame_check_cb.call(c)):
			active = false
			return false

	if traveled >= max_dist:
		active = false
		return false
	return true
