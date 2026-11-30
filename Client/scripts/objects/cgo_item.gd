class_name CGOItem
extends "res://scripts/objects/c_game_object.gd"

## CGOItem - Collectible item dropped on map (CA.exe RTTI .?AVCGOItem@@ @ 0xe2ffac, vtable 0xc35f64).
## Implements exact spawn delay (0x5B6282 -> SFX 69), pop-out/flight arc (0x5B5C2A / 0x5B5940),
## pickup guard (0x5B589E), lifetime fade/blink alpha (0x5B61F3 / 0x5B61D3), and replace guard (0x5B617B).

signal collected(item: CGOItem, player: Node2D)
signal incinerated(item: CGOItem)
signal expired(item: CGOItem)

const PROTECTED_ATTR_ID := 209 # sub_5B617B: cannot overwrite while visible
const ARC_DURATION_BOX := 5 # 150ms in-place box break pop-out (sub_5B5C2A)
const ARC_DURATION_DROP := 15 # 450ms parabolic flight from bomber/airplane (sub_5B5C2A)
const DROP_SPAWN_DELAY_TICKS := 10 # 300ms delay for bomber drops (sub_71FC77)
const LIFETIME_FADE_START := 166 # 0xA6 ticks (~5.0s, sub_5B61F3)
const LIFETIME_BLINK_START := 66 # 0x42 ticks (~2.0s, sub_5B61F3)
const ALPHA_OPAQUE := 255
const ALPHA_FADE := 170
const ALPHA_BLINK_LOW := 50
const SFX_REVEAL_ID := 69 # sub_5B6282 @ 0x5b62e6

@export var item_code: String = "Item/Bomb"

var item_uid: int = -1 # CItemMan runtime slot 0..999 (this+152)
var attr_id: int = -1 # CItemAttr index (this+164)
var item_state: int = 0 # -1 = pop-out/flight, 0 = idle, 1 = sparkle (vtable+88/+92)
var alpha: int = ALPHA_OPAQUE # 0..255 (this+144)
var spawn_delay_ticks: int = 0 # Countdown before pop-out & SFX 69 (this+148)
var arc_duration_ticks: int = 0 # 5 for box break, 15 for flight (this+184)
var arc_tick: int = 0
var start_pos: Vector2 = Vector2(-1.0, -1.0) # Origin px (this+176, this+180)
var is_parachuting: bool = false # Airplane/bounce flag (this+236, sub_5B5D09)
var is_animated: bool = false # CItemAttr::IsAnimated (this+224)
var max_lifetime_ticks: int = -1 # -1 = infinite (this+300)
var remaining_ticks: int = -1 # -1 = infinite (this+312)
var is_active: bool = true
var last_sfx_id: int = -1

var shadow_node: Sprite2D
var bob_time: float = 0.0

func setup(
	col: int,
	row: int,
	code: String,
	uid: int = -1,
	p_attr_id: int = -1,
	delay_ticks: int = 0,
	p_start_pos: Vector2 = Vector2(-1.0, -1.0),
	lifetime_ticks: int = -1,
	animated: bool = false,
	immediate_ready: bool = true
) -> void:
	set_cell(col, row)
	z_index = calc_row_z(row, Z_SUB_ITEM)
	item_code = code
	init_lifecycle(uid, p_attr_id, delay_ticks, p_start_pos, lifetime_ticks, animated, immediate_ready)

func init_lifecycle(
	uid: int,
	p_attr_id: int,
	delay_ticks: int = 0,
	p_start_pos: Vector2 = Vector2(-1.0, -1.0),
	lifetime_ticks: int = -1,
	animated: bool = false,
	immediate_ready: bool = false
) -> void:
	# From CGOItem::Init (0x5B6578) & CGOItem::Setup (0x5B5C2A)
	item_uid = uid
	attr_id = p_attr_id
	spawn_delay_ticks = maxi(delay_ticks, 0)
	start_pos = p_start_pos
	is_animated = animated
	is_parachuting = false
	is_active = true
	alpha = ALPHA_OPAQUE
	last_sfx_id = -1
	arc_tick = 0
	max_lifetime_ticks = lifetime_ticks
	remaining_ticks = lifetime_ticks if lifetime_ticks > 0 else -1
	if immediate_ready and spawn_delay_ticks <= 0:
		item_state = 0
		arc_duration_ticks = 0
	else:
		item_state = -1
		arc_duration_ticks = ARC_DURATION_BOX if (p_start_pos.x < 0.0 or p_start_pos.y < 0.0) else ARC_DURATION_DROP

func can_replace(_new_attr_id: int) -> bool:
	# From CGOItem::CanReplace (0x5B617B): active attr_id == 209 is protected
	if is_active and attr_id == PROTECTED_ATTR_ID:
		return false
	return true

func is_pickupable() -> bool:
	# From CGOItem::IsPickupable (0x5B589E): state != -1 && !is_parachuting
	return is_active and spawn_delay_ticks <= 0 and item_state != -1 and not is_parachuting

func is_expired() -> bool:
	# From CGOItem::IsExpired (0x5B61D3)
	return max_lifetime_ticks > 0 and remaining_ticks <= 0

static func compute_lifetime_alpha(rem_ticks: int) -> int:
	# From CGOItem::UpdateLifetime (0x5B61F3 @ 0x5b6226..0x5b625b)
	if rem_ticks > LIFETIME_FADE_START:
		return ALPHA_OPAQUE
	if rem_ticks > LIFETIME_BLINK_START or (rem_ticks & 3) < 2:
		return ALPHA_FADE
	return ALPHA_BLINK_LOW

static func compute_arc_render(tick: int, duration: int, start_p: Vector2, target_p: Vector2) -> Dictionary:
	# From CGOItem::Render (0x5B5940 @ 0x5b59ab..0x5b5ad3)
	if duration <= 0:
		return {"pos": target_p, "scale_ratio": 1.0, "hop_dy": 0}
	var t: int = clampi(tick, 0, duration)
	var d2: int = duration * duration
	var dt: int = t - duration
	var num: int = dt * dt
	var px: float = target_p.x + float(num * int(start_p.x - target_p.x)) / float(d2)
	var py: float = target_p.y + float(num * int(start_p.y - target_p.y)) / float(d2)
	var hop_dy: int = 0
	if int(start_p.x) != int(target_p.x) or int(start_p.y) != int(target_p.y):
		var mid_dt: int = t - int(duration / 2)
		hop_dy = 4 * int(70 * mid_dt * mid_dt / d2) - 40
		py += float(hop_dy)
	return {
		"pos": Vector2(px, py),
		"scale_ratio": float(t) / float(duration),
		"hop_dy": hop_dy,
	}

func step_tick(rng: RandomNumberGenerator = null) -> int:
	# From CGOItem::Update (0x5B6282) + CGOItem::UpdateLifetime (0x5B61F3)
	last_sfx_id = -1
	if not is_active:
		return 0
	if max_lifetime_ticks > 0:
		if remaining_ticks > 0:
			remaining_ticks -= 1
			alpha = compute_lifetime_alpha(remaining_ticks)
		if remaining_ticks <= 0:
			is_active = false
			expired.emit(self)
			return 0
	if spawn_delay_ticks > 0:
		spawn_delay_ticks -= 1
		if spawn_delay_ticks > 0:
			return 4
		last_sfx_id = SFX_REVEAL_ID
	if is_parachuting:
		return 4
	if item_state == -1:
		arc_tick += 1
		if arc_tick >= arc_duration_ticks:
			item_state = 0
		return 4
	if is_animated:
		if item_state == 1:
			item_state = 0
		else:
			var roll: int = rng.randi_range(0, 99) if rng != null else randi() % 100
			if roll < 30:
				item_state = 1
	return 4

func _ready() -> void:
	shadow_node = Sprite2D.new()
	shadow_node.centered = false
	shadow_node.z_as_relative = false
	shadow_node.z_index = Z_SHADOW
	var sdb: Object = _get_sprite_db()
	if sdb:
		var sh_data: Dictionary = sdb.get_frame("Shadow/Shadow", 0)
		if not sh_data.is_empty() and sh_data.get("texture"):
			shadow_node.texture = sh_data.texture
			shadow_node.position = -sh_data.offset
	add_child(shadow_node)
	super._ready()
	play_anim(item_code, [[0, -1]], false)

func _on_update(delta: float) -> void:
	bob_time += delta
	var bob_y: float = sin(bob_time * 6.0) * 3.0
	if sprite_node:
		var sdb: Object = _get_sprite_db()
		if sdb:
			var data: Dictionary = sdb.get_frame(current_sprite_path, 0)
			if not data.is_empty():
				sprite_node.position = -data.offset + Vector2(0, bob_y - 4.0)
		sprite_node.modulate.a = float(alpha) / 255.0

func collect(player: Node2D) -> void:
	if player != null and player.has_method("apply_item"):
		player.apply_item(item_code)
	var ml: MainLoop = Engine.get_main_loop()
	if ml is SceneTree and (ml as SceneTree).root.has_node("AudioManager"):
		(ml as SceneTree).root.get_node("AudioManager").call("play_sfx", "Itm_ItemEaten")
	is_active = false
	collected.emit(self, player)
	queue_free()

func incinerate() -> void:
	is_active = false
	incinerated.emit(self)
	queue_free()
