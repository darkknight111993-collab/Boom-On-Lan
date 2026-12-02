class_name CGOBomber
extends "res://scripts/objects/cgo_bomber_base.gd"

const CBomberAttrScript = preload("res://scripts/objects/cbomber_attr.gd")
const CItemAttrClass = preload("res://scripts/objects/citem_attr.gd")
const CShipAttrClass = preload("res://scripts/objects/cship_attr.gd")
const CGOShipClass = preload("res://scripts/objects/cgo_ship.gd")
const CGOItemBoxClass = preload("res://scripts/objects/cgo_item_box.gd")

## CGOBomber - Playable Character & Bot entity
## Ported from CA.exe CGOBomber with 4-direction movement, Corner Sliding Assist,
## bubble trap, teammate rescue, pop kill, item progression, and layer rendering.

signal bomb_requested(player: CGOBomber, col: int, row: int)
signal tank_shot(start_pos: Vector2, dir_vec: Vector2, owner_id: int)
signal trapped(player: CGOBomber)
signal rescued(player: CGOBomber)
signal died(player: CGOBomber)
signal tile33_bounce(player: CGOBomber, hit_cell: Vector2i, action: String, sfx_id: int)

# 4 directions: 0: Down, 1: Up, 2: Left, 3: Right
const DIR_NAMES := ["Down", "Up", "Left", "Right"]
const DIR_VECTORS: Array[Vector2] = [
	Vector2(0, 1),
	Vector2(0, -1),
	Vector2(-1, 0),
	Vector2(1, 0)
]

@export var player_id: int = 0
@export var player_name: String = "Player"
@export var team_color: Color = Color(1.0, 0.2, 0.2)
@export var is_bot: bool = false
# Local player ownership (CGOBomber::this+394, sub_597F30): -1 = remote/AI, 0 = P1, 1 = P2
var local_player_index: int = -1
var local_is_2p_mode: bool = false
var self_indicator_sprite: String = ""
var start_indicator_adjust_sprite: String = ""
var start_indicator_static_sprite: String = ""
var show_self_indicator_override: int = -1 # -1 = read Session.show_self_indicator, 0 = hide, 1 = show
@export var bomb_skin: String = "Bomb/Bomb00"
@export var can_kick: bool = false
@export var can_punch: bool = false
var item_box: CGOItemBoxClass = CGOItemBoxClass.new() # Embedded CGOItemBox (CGOBomber::this[655], 0xe30044)
var dart_count: int:
	get: return item_box.get_count_by_type(21)
	set(v): item_box.set_item_count("Item/ItemDart", v, 21, 0, "Item/Dart")
var needle_count: int:
	get: return item_box.get_needle_total_count()
	set(v): item_box.set_item_count("Item/ItemNiddle", v, 23, 0, "Item/Niddle")
var oxygen_count: int:
	get: return item_box.get_count_by_type(22)
	set(v): item_box.set_item_count("Item/ItemOxygen", v, 22, 0, "Item/Oxygen")
var banana_count: int:
	get: return item_box.get_count_by_type(11, 3)
	set(v): item_box.set_item_count("Banana1", v, 11, 3, "Item/Banana00")
var bond_count: int:
	get: return item_box.get_count_by_type(11, 1)
	set(v): item_box.set_item_count("Item/ItemBond", v, 11, 1, "Item/Bond")
var mine_count: int:
	get: return item_box.get_count_by_type(11, 2)
	set(v): item_box.set_item_count("Item/ItemTrap", v, 11, 2, "Item/Trap")
var pushpin_count: int:
	get: return item_box.get_count_by_type(11, 4)
	set(v): item_box.set_item_count("Pin", v, 11, 4, "Item/Pushpin")
@export var shield_ticks: int = 0
var shield_flash_ticks: int = 33 # param1 from item_attr.json (1000ms = 33t, 0x5A796E)
var shield_is_team: bool = false
var shield_anim_tick: int = 0 # this[498] ping-pong counter (+1 on *On, +3 on *Flash, 0x5A7989/0x5A79BA)
var shield_flash_sfx_played: bool = false
var spring_ticks: int = 0 # Remaining parabolic leap ticks (0x598B26 / 0x598840)
var spring_total_ticks: int = 0
var spring_start_pos: Vector2 = Vector2.ZERO
var spring_target_pos: Vector2 = Vector2.ZERO
var spring_target_cell: Vector2i = Vector2i(-1, -1)
var spring_dir: int = 0 # Bomber dir (0=D, 1=U, 2=L, 3=R)
var spring_t: int = 0 # Signed parabola param this[1788], decremented by 2 each tick (0x598840)
var spring_denom: int = 1 # this[1791]
var spring_peak: int = 0 # this[1794]
var spring_dy: int = 0 # Current integer vertical arc offset <= 0 px
var spring_peak_height: float = 40.0
var drill_ticks: int = 0 # Drill anim movement lock (0x59A700 / 0x5A0F75 case 35..38)
var ginseng_ticks: int = 0 # Item/ItemWildGinseng (333t = 10s) / ItemMyriadGinseng (500t = 15s) (0x59A1B8)
var ginseng_total_ticks: int = 0
var ginseng_off_ticks: int = 0 # 8-frame Item/GinsengEffectOff outro (0x5745C3)
var current_map_id: int = 0 # Map ID for CA.exe per-map guards (e.g. map 239 in 0x4AD113 / 0x4AD0D1)
@export var devil_ticks: int = 0
@export var auto_bomb_ticks: int = 0   # Skeleton0 (400 ticks = 12s, 0x5A20B6 -> 0x59F383)
@export var reverse_dir_ticks: int = 0 # Skeleton1 (400 ticks = 12s, 0x5A2100 -> 0x59F3AC)
@export var camouflage_ticks: int = 0  # Item/Camouflage (ngụy trang 244 ticks, 0x599881)
@export var hollow_ticks: int = 0      # Item/ItemHollow (tàng hình 244 ticks, 0x597134)
@export var goggle_ticks: int = 0      # Goggle (244 ticks, 0x5971FD; clears hollow_ticks)
@export var moonwalk_ticks: int = 0    # Item/ItemMoonWalk (144 ticks, 0x59F3CC)
@export var superman_ticks: int = 0    # Item/ItemSuperMan (144 ticks, 0x599A24)
@export var life_count: int = 0        # Item/ItemLifeItem (this+2612, 0x59C6CC -> 0x59760E)
var snow_bomb_count: int = 0           # Item/ItemSnow (CBombUseAble+12, 0x593E9F -> 0x578E84)
@export var kart_nitro_ticks: int = 0  # Item/Nitro (boost xe đua Kart speed 10, 0x59BAF6)
@export var kart_fuel_ticks: int = 0   # Item/ItemFuel (168 ticks Kart energy, 0x59BA8A)
@export var cookie_roller_ticks: int = 0 # Item/ItemCookieRoller (77 ticks temp speed, 0x5972E3)
@export var sensor_ticks: int = 0      # Item/ItemSensor (30000ms = 1000 ticks, 0x59C5F7 / 0x734345)
@export var mount_upgrade_lock_ticks: int = 0 # Type 12/13 mount upgrade lock (33 ticks, 0x59ADD8 / 0x59AEA1)
@export var scanner_ticks: int = 0 # Item/ItemScanner total duration (244 ticks = 7.32s, 0x5971BE / 0x599847)
@export var scanner_solid_ticks: int = 0 # Item/ItemScanner solid phase (144 ticks = 4.32s, 0x5971BE / 0x5A6C85)
var scanner_active: bool:
	get: return scanner_ticks > 0
@export var team_id: int = 0           # Team index for TeamShield (0x5A585E) & CpNiddle (0x59BEB9)

var is_shielded: bool:
	get: return shield_ticks > 0

var is_devil: bool:
	get: return devil_ticks > 0 or reverse_dir_ticks > 0 or auto_bomb_ticks > 0

var is_trapped: bool:
	get: return in_bubble

# Compatibility properties
var id: int:
	get: return player_id
	set(val): player_id = val

var grid_pos: Vector2i:
	get: return cell
	set(val): set_cell(val.x, val.y)

var world_pos: Vector2:
	get: return get_center()

# Afterimage ("Bóng mờ") cosmetic slot 8 & trail ring buffer (0x595CB6 / 0x5A2960 / 0x5A2136 / 0x5A7C19 / 0x594D68 / 0x5A9322)
const AFTERIMAGE_STYLE_NONE := 255
const AFTERIMAGE_TRAIL_SIZE := 18
const AFTERIMAGE_ALPHA_NORMAL: Array[int] = [0, 128, 80, 60] # dword_E2E74C (0x5A2788)
const AFTERIMAGE_ALPHA_BOOSTED: Array[int] = [160, 128, 96, 64, 48, 32, 24, 16, 12, 8, 4, 1] # dword_E2E768 (0x5A2839)
const AFTERIMAGE_FX_OFFSET_X: Array[int] = [-24, -32, -116, -32] # 0x5A2136 @ 0x5a2651..0x5a266b (ot_dir L,U,R,D)
const AFTERIMAGE_FX_OFFSET_Y: Array[int] = [-44, -31, -44, -126] # 0x5A2136 @ 0x5a2658..0x5a2679
const AFTERIMAGE_RAINBOW_PALETTE: Array[Color] = [ # dword_E62624 (0x5a2280..0x5a22f9)
	Color8(255, 32, 32), Color8(255, 210, 0), Color8(255, 116, 0), Color8(0, 210, 20),
	Color8(0, 229, 255), Color8(0, 145, 255), Color8(185, 0, 255), Color8(156, 154, 156),
]
const AFTERIMAGE_STRIPE_PALETTE: Array[Color] = [ # dword_E6260C (0x5a2327..0x5a2375)
	Color8(0, 0, 0), Color8(87, 87, 87), Color8(126, 126, 126),
	Color8(173, 173, 173), Color8(203, 203, 203), Color8(255, 255, 255),
]
const AFTERIMAGE_STYLE_TEMPLATES := { # sub_5A7C19 (0x5a7c51..0x5a825f)
	4: "MotionBlur/ShinyBlur%02d", 5: "MotionBlur/HeartBlur%02d", 6: "MotionBlur/CloverBlur%02d",
	7: "MotionBlur/StarBlur%02d", 8: "MotionBlur/BigStarBlur%02d", 9: "MotionBlur/RoseBlur%02d",
	10: "MotionBlur/FireBlur%02d", 11: "MotionBlur/SnowBlur%02d", 12: "MotionBlur/FortuneStarBlur%02d",
	13: "MotionBlur/FireKingBlur%02d", 14: "MotionBlur/BublefishBlur%02d", 15: "MotionBlur/LegendaryBlur%02d",
	16: "MotionBlur/DarkDustBlur%02d", 17: "MotionBlur/BubbleBlur%02d", 18: "MotionBlur/BinggleBlur%02d",
	19: "MotionBlur/MaridBubbleBlur%02d", 20: "MotionBlur/BazziBubbleBlur%02d",
	21: "MotionBlur/UniBubbleBlur%02d", 22: "MotionBlur/GalagaBlur%02d",
}
var afterimage_style: int = AFTERIMAGE_STYLE_NONE # this[2330] @ +0x2468 (0x594E1E)
var afterimage_speed_boost: bool = false # this[2331] @ +0x246C (0x594E25; enabled by Item/AdvMotionBlur)
var move_tick_counter: int = 0 # this[2466] (0x594A06, used for % 3 != 0 bonus in 0x595CB6)
var afterimage_trail: Array[Vector2] = [] # 18-slot position ring buffer (this[2292..2329])
var afterimage_trail_idx: int = 0 # this[2329]

# Stats from CBomberAttr
var bomber_attr: CBomberAttrScript = null
var speed: int = 5
var base_speed: int = 5
var speed_max: int = 7
var bombs_cur: int = 1
var bombs_max: int = 10
var active_bombs: int = 0
var power_cur: int = 1
var power_max: int = 7

# Abilities from mounts (CShipAttr / sub_585800)
var m_fAbNotEatItem: bool = false
var m_fAbPassBox: bool = false
var m_fAbTank: bool = false
var on_special_ground: bool = false # Rail/Race ground flag for GetSpeed (sub_597EC6 / sub_5BFDFE)
var on_rail_or_race_ground: bool = false # b[32] != 0 (sub_5BFDFE: hides shadow @ 0x5A6574 / 0x5A72F8)
var bond_ticks: int = 0 # Glue slow debuff (sub_597233: 12s = 400 ticks @ 30ms)
var _placed_trap_cell: Vector2i = Vector2i(-1, -1) # Self-immunity cell until bomber leaves (0x59AA2B / 0x59C2B2 / 0x5A6244)
var slide_ticks: int = 0
var slide_bounces: int = 0 # 0x44D47D this[386] (Tile33 SnowBall bounce counter, max 6)
var tile33_lookup_cb: Callable = Callable() # func(cell: Vector2i) -> int (CPlayMap::GetTile33Type @ 0x726FE4)
var _slide_can_fit_cb: Callable = Callable()
var is_ghost: bool = false
var ghost_rebirth_enabled: bool = false

# Bubble trap (CGOBubble / sub_44DA8F / sub_4F3D22)
const BUBBLE_TOTAL_TICKS := 200 # 6.0s (200 ticks * 0.03s)
const BUBBLE_GRACE_TICKS := 16  # 480ms grace period (16 ticks * 0.03s)
var bubble_elapsed_ticks: int = 0
var bubble_anim_ticks: int = 0
var bubble_state: String = "lock" # "lock", "live", "kill"
var rescue_invuln_ticks: int = 0  # 33 ticks (1.0s) invulnerability after rescue (sub_44A18B)
var ship_dismount_ticks: int = 0  # 50 ticks (1.5s) flame invulnerability after mount hit (sub_5A3F7D / sub_59F248)
var ship_ride_count: int = 0  # 15 ticks (450ms) suction to tile center on mount (sub_5A3F7D)
var _dismount_ship_sprite_path: String = "" # Last ship sprite shown blinking during dismount (sub_59923A)

# Hurrah animation sequence (Character/Cxx_A group 3 in objecttable.json)
const HURRAH_CYCLE_TICKS := 204 # 6.12s
const HURRAH_SEQUENCE: Array = [
	[0, 66],
	[1, 6], [0, 6], [2, 6], [0, 6],
	[3, 6], [0, 6], [3, 6], [0, 6], [3, 6], [0, 6], [3, 6], [0, 6],
	[1, 6], [0, 6], [2, 6], [0, 6],
	[3, 6], [0, 6], [3, 6], [0, 6], [3, 6], [3, 6], [0, 6]
]

# State
var alive: bool = true
var in_bubble: bool = false
var bubble_ticks: int = 0
var bubble_max_ticks: int = 200 # 6.0 seconds (sub_4F3D22)
var dir: int = 0
var action: String = "start"
var go_ship: CGOShipClass = CGOShipClass.new() # Embedded m_goShip (CGOBomber + 2104)
var mount: Variant = null # Backwards-compatible mount Dictionary synced with go_ship
var is_shooting: bool = false
var shoot_ticks: int = 0
var shoot_cooldown: float = 0.0

# Animation & state counters
var anim_tick: int = 0
var anim_frame: int = 0
var idle_ticks: int = 0
var throw_ticks: int = 0
var start_ticks: int = 85
var hurrah_ticks: int = 0
var die_ticks: int = 0

# Bot AI
var ai_timer: float = 0.0
var bot_dir: Vector2 = Vector2.ZERO
var bot_target_cell: Vector2i = Vector2i(-1, -1)

# Visual nodes
var shadow: Sprite2D
var _afterimage_layer: Node2D
var _afterimage_adjust_nodes: Array[Sprite2D] = [] # Layer 1 for RainbowBlurAdjust / StripeBlurAdjust (0x5A2136)
var _afterimage_static_nodes: Array[Sprite2D] = [] # Layer 2 for RainbowBlurStatic / StripeBlurStatic (0x5A2136)
var _afterimage_nodes: Array[Sprite2D] = [] # Up to 6 pooled ghost sprites (0x5A2788 / 0x5A2839)
var sp_afterimage_fx: Sprite2D # Directional MotionBlur/<Name>Blur00..11 overlay for styles 4..22 (0x5A2136)
var _floor_fx_nodes: Array[Sprite2D] = [] # 10-slot ground FloorEffect pool for style > 100 (0x5A0413 / 0x4C6AD1)
var _floor_fx_slots: Array[Dictionary] = []
var _floor_fx_state_idx: int = 0 # this[2646] alternating footprint state index (0x4C6AD1)
var _last_floor_fx_pos: Vector2 = Vector2(-9999.0, -9999.0)
var sp_mount: Sprite2D
var sp_char_deco: Sprite2D
var sp_adjust: Sprite2D
var sp_static: Sprite2D
var _deco_layer: Node2D
var _deco_adjust_nodes: Array[Sprite2D] = []
var _deco_static_nodes: Array[Sprite2D] = []
var sp_bubble: Sprite2D
var sp_shield_ring: Sprite2D # Item/ShieldOn|ShieldFlash|TeamShieldOn|TeamShieldFlash (0x5A0D6F..0x5A0E17)
var sp_ginseng_fx: Sprite2D # Item/GinsengEffectStart|On|Off (0x5745C3 / 0x5A787B)
var sp_indicator: Sprite2D
var sp_indicator_static: Sprite2D # StartIndicator1P/2P_LayerStatic (0x597F30 this[657])
var sp_id_deco: Sprite2D
var name_lbl: Label
var ui_preview_mode: bool = false
var cosmetic_anim_ticks: int = 0

func set_local_player(local_idx: int, is_2p_mode: bool) -> void:
	# Port of sub_597F30 (CGOBomber::SetLocalPlayer)
	local_player_index = local_idx
	local_is_2p_mode = is_2p_mode
	if local_idx < 0:
		self_indicator_sprite = ""
		start_indicator_adjust_sprite = ""
		start_indicator_static_sprite = ""
	elif local_idx == 0 and not is_2p_mode:
		self_indicator_sprite = "Game/SelfIndicator"
		start_indicator_adjust_sprite = "Game/StartIndicator"
		start_indicator_static_sprite = ""
	elif local_idx == 0:
		self_indicator_sprite = "Game/SelfIndicator00"
		start_indicator_adjust_sprite = "Game/StartIndicator1P_LayerAdjust"
		start_indicator_static_sprite = "Game/StartIndicator1P_LayerStatic"
	else:
		self_indicator_sprite = "Game/SelfIndicator01"
		start_indicator_adjust_sprite = "Game/StartIndicator2P_LayerAdjust"
		start_indicator_static_sprite = "Game/StartIndicator2P_LayerStatic"
	if is_instance_valid(sp_indicator):
		sp_indicator.visible = false
	if is_instance_valid(sp_indicator_static):
		sp_indicator_static.visible = false
	if is_instance_valid(name_lbl):
		name_lbl.visible = _is_player_name_enabled()

static func get_self_indicator_offset(riding_ship: bool) -> Vector2:
	# Port of sub_59EA9D @ 0x59eaf0..0x59eb1c: (x + 20, y - 62) or (x + 20, y - 87) when mounted
	return Vector2(20.0, -87.0 if riding_ship else -62.0)

static func get_start_indicator_y(bomber_y: float) -> float:
	# Port of sub_595E9D @ 0x595ec0..0x595eed: max(y - 50, 19)
	return maxf(bomber_y - 50.0, 19.0)

func _is_self_indicator_enabled() -> bool:
	if show_self_indicator_override >= 0:
		return show_self_indicator_override != 0
	if not is_inside_tree():
		return true
	var sess: Node = get_node_or_null("/root/Session")
	if sess != null and "show_self_indicator" in sess:
		return bool(sess.get("show_self_indicator"))
	return true

func _is_player_name_enabled() -> bool:
	# Port of CGOBomber::Render (0x5A700B @ 0x5a7405..0x5a7540):
	# Local player with SelfIndicator ON never renders name_lbl; hidden when dead/camouflaged/hollow.
	if not alive or camouflage_ticks > 0 or hollow_ticks > 0:
		return false
	if local_player_index >= 0 and _is_self_indicator_enabled():
		return false
	if not is_inside_tree():
		return true
	var sess: Node = get_node_or_null("/root/Session")
	if sess != null and "show_player_names" in sess:
		return bool(sess.get("show_player_names"))
	return true

func _update_local_indicator_visual(sdb: Variant) -> void:
	# Port of CGOBomber::Render (0x5A700B @ 0x5a7408..0x5a74d2)
	if not is_instance_valid(sp_indicator):
		return
	var show_ind: bool = local_player_index >= 0 and alive and _is_self_indicator_enabled()
	if not show_ind or sdb == null:
		sp_indicator.visible = false
		if is_instance_valid(sp_indicator_static):
			sp_indicator_static.visible = false
		return

	if start_ticks > 0:
		# Match start countdown -> StartIndicator (0x595E9D: anchor = (bomber_x, max(local_y - 50, 19)), draw = anchor - offset)
		var f_idx: int = (anim_frame / 2) % 8
		var local_y: float = position.y - map_origin.y
		var sy: float = get_start_indicator_y(local_y) - local_y
		var adj_f: Dictionary = sdb.get_frame(start_indicator_adjust_sprite, f_idx)
		if not adj_f.is_empty():
			sp_indicator.visible = true
			sp_indicator.texture = adj_f.texture
			sp_indicator.modulate = team_color
			sp_indicator.position = Vector2(0.0, sy) - adj_f.offset
		else:
			sp_indicator.visible = false
		if is_instance_valid(sp_indicator_static):
			if start_indicator_static_sprite != "":
				var st_f: Dictionary = sdb.get_frame(start_indicator_static_sprite, f_idx)
				if not st_f.is_empty():
					sp_indicator_static.visible = true
					sp_indicator_static.texture = st_f.texture
					sp_indicator_static.modulate = Color.WHITE
					sp_indicator_static.position = Vector2(0.0, sy) - st_f.offset
				else:
					sp_indicator_static.visible = false
			else:
				sp_indicator_static.visible = false
	else:
		# Active match -> SelfIndicator following player (0x594E58 + 0x59EA9D: draw = anchor - offset)
		if is_instance_valid(sp_indicator_static):
			sp_indicator_static.visible = false
		var sf_idx: int = (anim_frame / 2) % 9
		var self_f: Dictionary = sdb.get_frame(self_indicator_sprite, sf_idx)
		if not self_f.is_empty():
			sp_indicator.visible = true
			sp_indicator.texture = self_f.texture
			sp_indicator.modulate = Color.WHITE
			sp_indicator.position = get_self_indicator_offset(go_ship != null and go_ship.is_valid()) - self_f.offset
		else:
			sp_indicator.visible = false

func apply_character_attr(key: Variant) -> bool:
	# From sub_97124A / CBomberAttr getters (0x971A0F..0x971620)
	var attr_res: CBomberAttrScript = CBomberAttrScript.get_attr(key)
	if attr_res == null:
		return false
	bomber_attr = attr_res
	char_code = attr_res.char_name
	char_prefix = attr_res.short_name
	base_speed = attr_res.speed_init
	speed = attr_res.speed_init
	speed_max = attr_res.speed_max
	bombs_cur = attr_res.bomb_init
	bombs_max = attr_res.bomb_max
	power_cur = attr_res.power_init
	power_max = attr_res.power_max
	load_bomber_states(char_prefix, char_variant)
	return true

func setup(p_id: int, p_name: String, c_code: String, col: int, row: int, color: Color, bot: bool = false, skin: String = "", initial_mount: String = "", attr: Dictionary = {}, equipped_items: Dictionary = {}) -> void:
	player_id = p_id
	player_name = p_name
	char_code = c_code
	team_color = color
	is_bot = bot
	bomb_skin = skin if skin != "" else "Bomb/Bomb00"
	apply_avatar_cosmetics(equipped_items)

	var attr_loaded := apply_character_attr(char_code)
	var eq_style: int = int(equipped_items.get("afterimage_style", AFTERIMAGE_STYLE_NONE))
	var cid: int = bomber_attr.char_id if bomber_attr != null else 0
	afterimage_style = resolve_match_afterimage_style(cid, eq_style)
	afterimage_speed_boost = bool(equipped_items.get("afterimage_speed_boost", false))
	if not attr.is_empty():
		base_speed = int(attr.get("base_speed", base_speed))
		speed = base_speed
		speed_max = int(attr.get("max_speed", speed_max))
		bombs_cur = int(attr.get("base_bomb", bombs_cur))
		bombs_max = mini(int(attr.get("max_bomb", bombs_max)), CBomberAttrScript.BOMB_MAX_CAP)
		power_cur = int(attr.get("base_power", power_cur))
		power_max = int(attr.get("max_power", power_max))
		can_kick = bool(attr.get("can_kick", false))
		can_punch = bool(attr.get("can_punch", false))
	else:
		can_kick = false
		can_punch = false

	alive = true
	in_bubble = false
	visible = true
	modulate.a = 1.0
	die_ticks = 0
	action = "start"
	start_ticks = 78
	anim_frame = 0
	if not attr_loaded:
		load_bomber_states(char_prefix, char_variant)
	set_bomber_state(STATE_START, false, true)
	item_box.on_match_start() # Auto-select Scanner -> Dart (0x5A517F)

	if sp_adjust != null:
		sp_adjust.modulate = team_color
	if name_lbl != null:
		name_lbl.text = player_name
		name_lbl.visible = _is_player_name_enabled()

	set_cell(col, row)

	if initial_mount != "":
		equip_mount(initial_mount)

	_update_visuals()

func _init() -> void:
	# Build composite visual nodes immediately upon instantiation
	shadow = Sprite2D.new()
	shadow.centered = false
	shadow.z_as_relative = false
	shadow.z_index = Z_SHADOW
	add_child(shadow)

	_afterimage_layer = Node2D.new()
	add_child(_afterimage_layer)
	for _gi in range(6):
		var a_sp := Sprite2D.new()
		a_sp.centered = false
		a_sp.visible = false
		_afterimage_layer.add_child(a_sp)
		_afterimage_adjust_nodes.append(a_sp)
		var s_sp := Sprite2D.new()
		s_sp.centered = false
		s_sp.visible = false
		_afterimage_layer.add_child(s_sp)
		_afterimage_static_nodes.append(s_sp)
		var g_sp := Sprite2D.new()
		g_sp.centered = false
		g_sp.visible = false
		_afterimage_layer.add_child(g_sp)
		_afterimage_nodes.append(g_sp)
	sp_afterimage_fx = Sprite2D.new()
	sp_afterimage_fx.centered = false
	sp_afterimage_fx.visible = false
	_afterimage_layer.add_child(sp_afterimage_fx)
	for _fi in range(10):
		var f_sp := Sprite2D.new()
		f_sp.centered = false
		f_sp.visible = false
		f_sp.z_as_relative = false
		f_sp.z_index = Z_SHADOW + 1
		add_child(f_sp)
		_floor_fx_nodes.append(f_sp)
		_floor_fx_slots.append({"active": false, "pos": Vector2.ZERO, "ticks": 0, "max_ticks": 12, "offset": Vector2.ZERO})

	sp_mount = Sprite2D.new()
	sp_mount.centered = false
	sp_mount.visible = false
	add_child(sp_mount)

	sp_adjust = Sprite2D.new()
	sp_adjust.centered = false
	sp_adjust.modulate = team_color
	add_child(sp_adjust)

	sp_static = Sprite2D.new()
	sp_static.centered = false
	add_child(sp_static)

	_deco_layer = Node2D.new()
	add_child(_deco_layer)

	sp_char_deco = Sprite2D.new()
	sp_char_deco.centered = false
	sp_char_deco.visible = false
	sp_char_deco.z_index = 1
	add_child(sp_char_deco)

	sp_bubble = Sprite2D.new()
	sp_bubble.centered = false
	sp_bubble.visible = false
	sp_static.scale = Vector2.ONE
	sp_adjust.scale = Vector2.ONE
	sp_bubble.z_index = 1
	add_child(sp_bubble)

	sp_shield_ring = Sprite2D.new()
	sp_shield_ring.centered = false
	sp_shield_ring.visible = false
	sp_shield_ring.z_index = 3
	sp_shield_ring.modulate = Color(1.0, 1.0, 1.0, 191.0 / 255.0) # Exact CA.exe alpha 191 @ 0x5a79b7
	add_child(sp_shield_ring)

	sp_ginseng_fx = Sprite2D.new()
	sp_ginseng_fx.centered = false
	sp_ginseng_fx.visible = false
	sp_ginseng_fx.z_index = 2
	add_child(sp_ginseng_fx)

	sp_indicator = Sprite2D.new()
	sp_indicator.centered = false
	sp_indicator.visible = false
	sp_indicator.z_as_relative = false
	sp_indicator.z_index = Z_HUD_BASE + 10
	add_child(sp_indicator)

	sp_indicator_static = Sprite2D.new()
	sp_indicator_static.centered = false
	sp_indicator_static.visible = false
	sp_indicator_static.z_as_relative = false
	sp_indicator_static.z_index = Z_HUD_BASE + 11
	add_child(sp_indicator_static)

	sp_id_deco = Sprite2D.new()
	sp_id_deco.centered = true
	sp_id_deco.visible = false
	sp_id_deco.z_as_relative = false
	sp_id_deco.z_index = Z_HUD_BASE + 12
	add_child(sp_id_deco)

	name_lbl = Label.new()
	name_lbl.text = player_name
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_lbl.size = Vector2(40, 14)
	name_lbl.position = Vector2(0, -42)
	name_lbl.z_as_relative = false
	name_lbl.z_index = Z_HUD_BASE + 13
	name_lbl.add_theme_font_size_override("font_size", 9)
	name_lbl.add_theme_color_override("font_color", Color(1, 1, 0.8))
	add_child(name_lbl)

func _ready() -> void:
	_update_anchor_position()
	_update_visuals()

func get_center() -> Vector2:
	return position + Vector2(20.0, -19.5)

func get_bomb_placement_cell() -> Vector2i:
	# CA.exe sub_449C1D converts the continuous pixel position with x+20 and y-15 offsets.
	return Vector2i(
		int(floor((position.x - map_origin.x + 20.0) / float(CELL_SIZE))),
		int(floor((position.y - map_origin.y - 15.0) / float(CELL_SIZE)))
	)

func get_flame_hitbox() -> Rect2:
	# CA.exe sub_4EDB76: clips a 32x15 rect from (x+4, y-15) against flame cells.
	return Rect2(position + Vector2(4.0, -15.0), Vector2(32.0, 15.0))

static func get_hurrah_frame(ticks: int) -> int:
	var t: int = ticks % HURRAH_CYCLE_TICKS
	for pair in HURRAH_SEQUENCE:
		var fr: int = int(pair[0])
		var dur: int = int(pair[1])
		if t < dur:
			return fr
		t -= dur
	return 0

static func resolve_match_afterimage_style(char_id: int, equipped_style: int = AFTERIMAGE_STYLE_NONE) -> int:
	# From sub_6E1EA3 (0x6e1ec7..0x6e1ed9): char 18/37 -> style 15; char > 18 with none -> style 0
	var style: int = equipped_style
	if char_id == 37 or char_id == 18:
		style = 15
	if style == AFTERIMAGE_STYLE_NONE and char_id > 18:
		style = 0
	return style

func equip_afterimage_slot(variant_id: int) -> void:
	# From sub_5A9322 (a3 == 8): variant 1 enables speed boost (0x594D68), else sets visual style (0x5A7C19)
	if variant_id == 1:
		afterimage_speed_boost = true
	else:
		afterimage_style = variant_id

static func resolve_afterimage_fx_template(style_id: int, ot_dir: int, eff_speed: int, boosted: bool) -> String:
	# From sub_5A7C19 + sub_5A2136 (0x5a26d0..0x5a2752): 12 directional templates (00..03 T1, 04..07 T2, 08..11 T3)
	if eff_speed < 6 or not AFTERIMAGE_STYLE_TEMPLATES.has(style_id):
		return ""
	var tier_off: int = (4 if boosted else 0) + (4 if eff_speed >= 8 else 0)
	var slot_idx: int = clampi(ot_dir, 0, 3) + tier_off
	return str(AFTERIMAGE_STYLE_TEMPLATES[style_id]) % slot_idx

static func resolve_floor_effect_template(style_id: int, ot_dir: int) -> String:
	# From sub_5A04A4 -> sub_5A0413 -> sub_4C6AD1 (0xc23218): MotionBlur/FloorEffect%d_%d for style > 100
	if style_id <= 100:
		return ""
	return "MotionBlur/FloorEffect%d_%d" % [style_id, clampi(ot_dir, 0, 3)]

func get_afterimage_trail_length(on_special_tile: bool = false) -> int:
	# From sub_5A2960 (0x5a29a7..0x5a29c8): requires style != 255 and speed >= 6
	if afterimage_style == AFTERIMAGE_STYLE_NONE:
		return 0
	var spd: int = get_effective_speed(on_special_tile)
	if spd < 6:
		return 0
	if afterimage_speed_boost:
		return 12 if spd >= 8 else 10
	return 4 if spd >= 8 else 3

func _get_mount_speed(on_special_tile: bool = false) -> int:
	if go_ship != null and go_ship.is_valid():
		return go_ship.get_speed(on_special_tile)
	if mount != null:
		if on_special_tile:
			var alt: int = int(mount.get("speed_alt", 0))
			if alt > 0:
				return alt
		return int(mount.get("speed", 5))
	return -1

func get_effective_speed(on_special_tile: bool = false) -> int:
	# Exact CA.exe sub_59EC93 precedence: SuperMan/CookieRoller > Bond (2) > Mount > Ginseng > cur_speed
	var mount_spd: int = _get_mount_speed(on_special_tile)
	if superman_ticks > 0 or cookie_roller_ticks > 0:
		return mount_spd if mount_spd >= 0 else speed_max
	if bond_ticks > 0:
		return 2 # sub_59EC93 @ 0x59ecd6 -> sub_599A12 (this[451] != 0)
	if mount_spd >= 0:
		return mount_spd
	if ginseng_ticks > 0:
		return mini(speed + 4, mini(speed_max + 1, 10)) # sub_4ACF5A + sub_4AD0AA: cap = min(speed_max + 1, 10)
	return speed

func get_move_pixels_per_tick(on_special_tile: bool = false) -> int:
	# Exact CA.exe sub_595CB6 (CGOBomber::GetMovePixelsPerTick, vtable+300)
	var base_spd: int = get_effective_speed(on_special_tile)
	var bonus: int = 0
	if afterimage_style != AFTERIMAGE_STYLE_NONE and afterimage_speed_boost and base_spd >= 6:
		bonus = 1 if (move_tick_counter % 3 != 0) else 0
	return base_spd + bonus

func get_move_pixels_per_sec(on_special_tile: bool = false) -> float:
	# Continuous px/s equivalent of sub_595CB6 (base_spd + 2/3 px/tick when speed-boosted afterimage is active)
	var base_spd: int = get_effective_speed(on_special_tile)
	var avg_px_per_tick: float = float(base_spd)
	if afterimage_style != AFTERIMAGE_STYLE_NONE and afterimage_speed_boost and base_spd >= 6:
		avg_px_per_tick += 2.0 / 3.0
	return avg_px_per_tick / (CBomberAttrScript.TICK_MS / 1000.0)

static func ship_speed_to_pixels_per_sec(speed_px_per_tick: int) -> float:
	# From sub_59EC93: ship speed is integer pixels per 30ms tick (10 -> 333.33 px/s, 2 -> 66.67 px/s)
	return float(speed_px_per_tick) / CGOShipClass.TICK_SEC

func can_eat_item() -> bool:
	return alive and not in_bubble and not m_fAbNotEatItem

func can_pass_box() -> bool:
	return m_fAbPassBox or (mount != null and mount.get("can_pass_box", false))

func set_ab_pass_box(enabled: bool) -> bool:
	# From sub_599B78 (CGOBomber::SetAbPassBox)
	if m_fAbPassBox == enabled:
		return false
	m_fAbPassBox = enabled
	return true

func set_ab_not_eat_item(enabled: bool) -> bool:
	# From sub_599BAC (CGOBomber::SetAbNotEatItem)
	if m_fAbNotEatItem == enabled:
		return false
	m_fAbNotEatItem = enabled
	return true

static func get_ship_jump_arc_dy(ride_count: int) -> int:
	return CGOShipClass.calc_jump_arc_dy(ride_count)

static func is_ship_visible_for_ride_count(ride_count: int) -> bool:
	return CGOShipClass.calc_visible_for_ride_count(ride_count)

func try_use_oxygen() -> bool:
	# From CA.exe sub_597391 -> sub_5960C2 (type 22, requires in_bubble)
	if not alive or not in_bubble:
		return false
	if item_box.consume_by_type(22).is_empty():
		return false
	bubble_elapsed_ticks = 0
	bubble_ticks = BUBBLE_TOTAL_TICKS
	_play_audio("Cha_Release")
	_update_visuals()
	return true

func get_shield_sprite_name() -> String:
	# Exact CA.exe sub_5A700B @ 0x5a796e..0x5a7a5b
	if shield_ticks <= 0:
		return ""
	var flashing: bool = shield_ticks <= shield_flash_ticks
	if shield_is_team:
		return "Item/TeamShieldFlash" if flashing else "Item/TeamShieldOn"
	return "Item/ShieldFlash" if flashing else "Item/ShieldOn"

func get_shield_pingpong_frame() -> int:
	# Exact CA.exe sub_5A700B @ 0x5a7aa0..0x5a7ac4 (8-frame ping-pong)
	const N := 8
	var rem: int = shield_anim_tick % N
	if (int(shield_anim_tick / N) % 2) == 1:
		return (N - rem) % N
	return rem

func try_use_shield() -> bool:
	# From CA.exe sub_89BDEA -> vtable+52 (0x593F20) & sub_5A700B (0x5A7919): type 29/53/54, param0=2000ms (67t), param1=1000ms (33t)
	if not alive or in_bubble:
		return false
	var consumed: Dictionary = {}
	for t in [29, 53, 54]:
		consumed = item_box.consume_by_type(t)
		if not consumed.is_empty():
			break
	if consumed.is_empty():
		return false
	var dur_ms: int = int(consumed.get("param", 2000))
	var flash_ms: int = int(consumed.get("param1", 1000))
	shield_ticks = maxi(1, int(ceil(float(dur_ms if dur_ms > 0 else 2000) / 30.0)))
	shield_flash_ticks = maxi(1, int(flash_ms if flash_ms > 0 else 1000) / 30)
	shield_is_team = false
	shield_anim_tick = 0
	shield_flash_sfx_played = false
	_play_audio("Itm_ShieldOn")
	_update_visuals()
	return true

func try_use_team_shield(teammates: Array = []) -> bool:
	# From CA.exe sub_5A585E (type 51): param0 = 5000ms (166 ticks @ 30ms), SFX 135
	if not alive or in_bubble:
		return false
	var consumed: Dictionary = item_box.consume_by_type(51)
	if consumed.is_empty():
		return false
	var dur_ms: int = int(consumed.get("param", 5000))
	var flash_ms: int = int(consumed.get("param1", 1000))
	var ticks: int = maxi(1, int(dur_ms if dur_ms > 0 else 5000) / 30)
	var f_ticks: int = maxi(1, int(flash_ms if flash_ms > 0 else 1000) / 30)
	shield_ticks = maxi(shield_ticks, ticks)
	shield_flash_ticks = f_ticks
	shield_is_team = true
	shield_anim_tick = 0
	shield_flash_sfx_played = false
	for mate in teammates:
		if mate != null and mate != self and bool(mate.alive) and not bool(mate.in_bubble) and int(mate.team_id) == team_id:
			mate.shield_ticks = maxi(int(mate.shield_ticks), ticks)
			mate.shield_flash_ticks = f_ticks
			mate.shield_is_team = true
			mate.shield_anim_tick = 0
			mate.shield_flash_sfx_played = false
			mate._update_visuals()
	_play_audio("Itm_TeamShieldOn")
	_update_visuals()
	return true

func try_use_potion() -> bool:
	# From CA.exe sub_59A383 (type 25): active item, only usable when afflicted by debuff, clears all 4 debuffs (SFX 68)
	if not alive:
		return false
	if auto_bomb_ticks <= 0 and reverse_dir_ticks <= 0 and devil_ticks <= 0 and bond_ticks <= 0:
		return false
	if item_box.consume_by_type(25).is_empty():
		return false
	auto_bomb_ticks = 0
	reverse_dir_ticks = 0
	devil_ticks = 0
	bond_ticks = 0
	modulate = Color.WHITE
	_play_audio("Cha_Release")
	_update_visuals()
	return true

func try_use_nitro() -> bool:
	# From CA.exe sub_59BAF6 (type 31): active item, requires Kart mount (SFX 74)
	if not alive or in_bubble or go_ship == null or not go_ship.is_kart():
		return false
	if item_box.consume_by_type(31).is_empty():
		return false
	go_ship.speed_override = 10
	if mount != null:
		mount["speed"] = 10
	kart_nitro_ticks = 300
	_play_audio("Itm_KartNitro")
	return true

func try_use_fuel() -> bool:
	# From CA.exe sub_59BA8A (type 32): requires Kart mount, sets 168 ticks energy & auto-selects Nitro
	if not alive or in_bubble or go_ship == null or not go_ship.is_kart():
		return false
	if item_box.consume_by_type(32).is_empty():
		return false
	kart_fuel_ticks = 168
	var nitro_idx: int = item_box.find_slot_by_type(31)
	if nitro_idx >= 0:
		item_box.select_slot(nitro_idx)
	return true

func try_use_scanner() -> bool:
	# From CA.exe sub_59A316 -> sub_5971BE (type 24): 144 solid + 244 total ticks (~7.32s), blocked in bubble
	if not alive or in_bubble:
		return false
	if item_box.consume_by_type(24).is_empty():
		return false
	scanner_solid_ticks = 144
	scanner_ticks = 244
	return true

func try_use_sensor() -> bool:
	# From CA.exe sub_59C5F7 / sub_734345 (type 30): param0 = 30000ms (1000 ticks @ 30ms)
	if not alive or in_bubble:
		return false
	var consumed: Dictionary = item_box.consume_by_type(30)
	if consumed.is_empty():
		return false
	var dur_ms: int = int(consumed.get("param", 30000))
	sensor_ticks = maxi(1, int(dur_ms if dur_ms > 0 else 30000) / 30)
	return true

func try_use_cookie_roller() -> bool:
	# From CA.exe sub_5972E3 (type 34): temp speed buff 77 ticks (~2.3s), SFX 32
	if not alive or in_bubble:
		return false
	if item_box.consume_by_type(34).is_empty():
		return false
	cookie_roller_ticks = 77
	_play_audio("Itm_CookieRoller")
	return true

func get_ginseng_sprite_info() -> Dictionary:
	# Exact CA.exe sub_5745C3 / ObjectTable Item/GinsengEffect (Start/On/Off, 8 frames each)
	if ginseng_ticks > 0:
		var elapsed: int = maxi(0, ginseng_total_ticks - ginseng_ticks)
		if elapsed < 8:
			return {"sprite": "Item/GinsengEffectStart", "frame": elapsed % 8}
		return {"sprite": "Item/GinsengEffectOn", "frame": elapsed % 8}
	if ginseng_off_ticks > 0:
		return {"sprite": "Item/GinsengEffectOff", "frame": clampi(8 - ginseng_off_ticks, 0, 7)}
	return {}

func try_use_ginseng() -> bool:
	# From CA.exe sub_593EAE -> sub_59A1B8 -> sub_59F515 (type 48): WildGinseng (10s=333t) / MyriadGinseng (15s=500t)
	if not alive or in_bubble or ginseng_ticks > 0:
		return false
	var consumed: Dictionary = item_box.consume_by_type(48)
	if consumed.is_empty():
		return false
	var is_myriad: bool = int(consumed.get("param2", 0)) != 0
	ginseng_total_ticks = 500 if is_myriad else 333 # 15s (500t) / 10s (333t) @ 30ms
	ginseng_ticks = ginseng_total_ticks
	ginseng_off_ticks = 0
	_play_audio("Itm_Ginseng_Start_Sp" if mount != null else "Itm_Ginseng_Start")
	_update_visuals()
	return true

func try_use_mount_upgrade() -> bool:
	# From CA.exe sub_59ADD8 (type 12): Can (Turtle0->1, Octopus0->1), Spanner (AirshipBroken->Airship), MonS2Spanner (WaterTank1->2)
	if not alive or in_bubble or mount == null:
		return false
	var m_short: String = str(mount.get("short_name", mount.get("id", "")))
	var target_mount: String = ""
	var req_param: int = -1
	match m_short:
		"Turtle0":
			target_mount = "Turtle1"
			req_param = 4
		"Octopus0":
			target_mount = "Octopus1"
			req_param = 4
		"AirshipBroken":
			target_mount = "Airship"
			req_param = 1
		"MonS2Tank", "WaterTank1":
			target_mount = "MonS2UpgradeTank"
			req_param = 15
	if target_mount == "":
		return false
	if item_box.consume_by_type(12, req_param).is_empty():
		return false
	go_ship.clear()
	mount = null
	equip_mount(target_mount)
	mount_upgrade_lock_ticks = 33
	_play_audio("Itm_UseCan" if req_param == 4 else "Itm_UseSpanner")
	return true

func try_use_motor() -> bool:
	# From CA.exe sub_59AEA1 (type 13): upgrades RailCar (ship_id == 8), 33 ticks upgrade lock, SFX 169
	if not alive or in_bubble or mount == null:
		return false
	var m_short: String = str(mount.get("short_name", mount.get("id", "")))
	if m_short != "RailCar":
		return false
	var consumed: Dictionary = item_box.consume_by_type(13)
	if consumed.is_empty():
		return false
	var boost_spd: int = int(consumed.get("param1", 0))
	if boost_spd > 0:
		go_ship.speed_override = boost_spd
		mount["speed"] = boost_spd
	mount_upgrade_lock_ticks = 33
	_play_audio("Itm_UseMotor")
	return true

func try_use_couple_needle(teammates: Array) -> bool:
	# From CA.exe sub_59BEB9 (type 45): rescues alive trapped couple/teammate on same team
	if not alive or in_bubble:
		return false
	var target: Variant = null
	for mate in teammates:
		if mate != null and mate != self and bool(mate.alive) and bool(mate.in_bubble) and int(mate.team_id) == team_id:
			target = mate
			break
	if target == null:
		return false
	if item_box.consume_by_type(45).is_empty():
		return false
	_play_audio("Itm_CoupleNiddle")
	target.rescue()
	return true

func try_use_spring(
	is_blocked_cb: Callable,
	cols: int,
	rows: int,
	is_no_spring_cb: Callable = Callable(),
	can_exit_start_cb: Callable = Callable(),
	can_land_cb: Callable = Callable()
) -> int:
	# From CA.exe sub_59A458 (type 26) + sub_59D510 + sub_598B26:
	# Jumps 1..3 consecutive blocked cells in facing dir; consumes jump_dist charges.
	if not alive or in_bubble or mount != null or slide_ticks > 0 or spring_ticks > 0 or drill_ticks > 0 or mount_upgrade_lock_ticks > 0 or action == "drill":
		return 0
	var slot_idx: int = item_box.find_slot_by_type(26)
	if slot_idx < 0:
		return 0
	var avail: int = item_box.get_slot_count(slot_idx)
	if avail <= 0:
		return 0
	const DIR_DX: Array[int] = [0, 0, -1, 1] # 0=D, 1=U, 2=L, 3=R
	const DIR_DY: Array[int] = [1, -1, 0, 0]
	var d: int = clampi(dir, 0, 3)
	var ot_d: int = bomber_dir_to_ot_dir(d)
	# Starting cell guards: no_spring (0x59a508) and Passable exit dir (0x59a522)
	if is_no_spring_cb.is_valid() and bool(is_no_spring_cb.call(cell)):
		return 0
	if can_exit_start_cb.is_valid() and not bool(can_exit_start_cb.call(cell, ot_d)):
		return 0
	var cx: int = cell.x
	var cy: int = cell.y
	var jumped: int = 0
	while true:
		cx += DIR_DX[d]
		cy += DIR_DY[d]
		if cx < 0 or cx >= cols or cy < 0 or cy >= rows:
			return 0
		var gp := Vector2i(cx, cy)
		if is_no_spring_cb.is_valid() and bool(is_no_spring_cb.call(gp)):
			return 0
		var blocked: bool = bool(is_blocked_cb.call(gp)) if is_blocked_cb.is_valid() else false
		if blocked:
			jumped += 1
			if jumped > 3:
				return 0
			continue
		if jumped == 0 or jumped > avail:
			return 0
		if can_land_cb.is_valid() and not bool(can_land_cb.call(gp)):
			return 0
		if item_box.consume_charges(slot_idx, jumped).is_empty():
			return 0
		# Exact integer parabolic leap init (CA.exe sub_598B26: state 31..34, 7px/tick)
		spring_start_pos = position
		spring_target_cell = gp
		spring_target_pos = map_origin + Vector2(cx * CELL_SIZE, cy * CELL_SIZE + 39)
		spring_dir = d
		var dist_px: int = maxi(absi(int(round(spring_target_pos.x)) - int(round(position.x))), absi(int(round(spring_target_pos.y)) - int(round(position.y))))
		var t0: int = int((dist_px + 6) / 7) - 1 + (2 if d == 1 else 0)
		var h_target: int = 5 * (jumped + (7 if d == 1 else 6))
		spring_t = t0
		spring_denom = maxi(1, int((t0 * t0) / h_target))
		spring_peak = int((t0 * t0) / spring_denom)
		spring_peak_height = float(spring_peak)
		spring_dy = 0
		spring_total_ticks = maxi(1, int(ceil(float(dist_px) / 7.0)))
		spring_ticks = spring_total_ticks
		action = "spring"
		set_bomber_state(STATE_SLIDE_JUMP_HOLD_BASE + ot_d, true, true)
		_play_audio("Itm_Spring")
		_update_visuals()
		return jumped
	return 0

func try_use_drill(is_breakable_cb: Callable, break_cb: Callable, cols: int, rows: int) -> bool:
	# From CA.exe sub_59A700 (type 27): destroys 1 adjacent breakable block in facing dir; blocked while mounted
	if not alive or in_bubble or mount != null:
		return false
	if item_box.find_slot_by_type(27) < 0:
		return false
	const DIR_DX: Array[int] = [0, 0, -1, 1]
	const DIR_DY: Array[int] = [1, -1, 0, 0]
	var d: int = clampi(dir, 0, 3)
	var target := Vector2i(cell.x + DIR_DX[d], cell.y + DIR_DY[d])
	if target.x < 0 or target.x >= cols or target.y < 0 or target.y >= rows:
		return false
	if not is_breakable_cb.is_valid() or not bool(is_breakable_cb.call(target)):
		return false
	if item_box.consume_by_type(27).is_empty():
		return false
	drill_ticks = 12
	trigger_drill_anim()
	_play_audio("Itm_Drill")
	if break_cb.is_valid():
		break_cb.call(target)
	return true

func consume_remote_bomb() -> bool:
	# From CA.exe sub_59A895 (type 28)
	if not alive or in_bubble:
		return false
	return not item_box.consume_by_type(28).is_empty()

func consume_hollow_bomb() -> bool:
	# From CA.exe sub_594D3B (type 33)
	if not alive or in_bubble:
		return false
	return not item_box.consume_by_type(33).is_empty()

func can_be_hit_by_flame() -> bool:
	if not alive:
		return false
	if in_bubble:
		return false # CA.exe sub_449CB9: trapped bombers are IMMUNE to flames!
	if ship_dismount_ticks > 0:
		return false # CA.exe sub_44AF53: 50 ticks invulnerability after mount loss
	if rescue_invuln_ticks > 0:
		return false # CA.exe sub_44A18B: 33 ticks invulnerability after rescue
	return true

func can_pop_or_rescue() -> bool:
	return in_bubble and bubble_elapsed_ticks >= BUBBLE_GRACE_TICKS and bubble_state == "lock"

func can_kick_bomb() -> bool:
	return can_kick and mount == null and alive and not in_bubble

func can_punch_bomb() -> bool:
	return can_punch and mount == null and alive and not in_bubble

func trigger_throw_anim() -> void:
	if not alive or in_bubble or is_ghost:
		return
	action = "throw"
	throw_ticks = 6
	anim_tick = 0
	set_bomber_state(STATE_THROW_BASE + bomber_dir_to_ot_dir(dir), false, true)
	_update_visuals()

func trigger_drill_anim() -> void:
	# From CGOBomber::OnStateTick (0x5A0F75 case 35..38): plays drill then returns to Stop
	if not alive or in_bubble or is_ghost:
		return
	action = "drill"
	set_bomber_state(STATE_DRILL_BASE + bomber_dir_to_ot_dir(dir), false, true)
	_update_visuals()

func start_slide(slide_dir: int, duration_ticks: int = 8, can_fit_callback: Callable = Callable(), tile33_callback: Callable = Callable()) -> void:
	# From CGOBomber::OnStateTick (0x5A0F75 case 27..30 / 39..42) & 0x593737/0x59E23F/0x44D47D: fixed 10 px/tick slide until blocked
	if not alive or in_bubble or is_ghost:
		return
	dir = clampi(slide_dir, 0, 3)
	slide_ticks = 999 if (duration_ticks <= 0 and can_fit_callback.is_valid()) else maxi(1, duration_ticks)
	slide_bounces = 0
	_slide_can_fit_cb = can_fit_callback
	if tile33_callback.is_valid():
		tile33_lookup_cb = tile33_callback
	var ot_d: int = bomber_dir_to_ot_dir(dir)
	if mount != null:
		action = "slide_ride"
		set_bomber_state(STATE_SLIDE_RIDE_BASE + ot_d, true, true)
	else:
		action = "slide_jump"
		set_bomber_state(STATE_SLIDE_JUMP_BASE + ot_d, true, true)
	_update_visuals()

func enter_ghost_mode() -> void:
	# From sub_59E9D2 (RebirthToGhost) & 0x5A0F75 case 43 -> 51
	if mount != null:
		destroy_mount()
	in_bubble = false
	bubble_state = ""
	alive = true
	is_ghost = true
	visible = true
	modulate = Color(1.0, 1.0, 1.0, 1.0)
	set_bomber_visible(true)
	action = "ghost_in"
	set_bomber_state(STATE_GHOST_IN, false, true)
	_update_visuals()

func exit_ghost_mode() -> void:
	# From 0x5A0F75 case 57: GhostOut -> deactivate
	if not is_ghost:
		return
	action = "ghost_out"
	set_bomber_state(STATE_GHOST_OUT, false, true)
	_update_visuals()

func trigger_tank_shoot_anim() -> void:
	is_shooting = true
	shoot_ticks = 24
	_play_audio("Itm_TankFire")
	_update_visuals()

## Pure CA.exe CGOBomber::MoveSimple (0x59DA6F):
## Phase 1: full 40x40 rectFeet [x, x+39] x [y-39, y] flush against walls/boxes/passables.
## Phase 2: inset +15px [x+15, x+24] x [y-24, y-15] against active bombs (0x6E7FF1), skipped if can_pass_box.
## dir_ca: 0=Left, 1=Up, 2=Right, 3=Down.
static func compute_move_simple(
	local_pos: Vector2,
	dir_ca: int,
	step: float,
	cols: int,
	rows: int,
	is_tile_blocked_cb: Callable,
	has_bomb_cb: Callable,
	allow_pass_box: bool = false
) -> Vector2:
	if step <= 0.0:
		return local_pos
	var x: float = local_pos.x
	var y: float = local_pos.y
	var left: float = x
	var top: float = y - 39.0
	var right: float = x + 39.0
	var bottom: float = y
	var col0: int = int(floor(left / float(CELL_SIZE)))
	var row0: int = int(floor(top / float(CELL_SIZE)))
	var col1: int = int(floor(right / float(CELL_SIZE)))
	var row1: int = int(floor(bottom / float(CELL_SIZE)))
	var max_x: float = float(cols * CELL_SIZE - 1)
	var max_y: float = float(rows * CELL_SIZE - 1)

	# Expand rectFeet by step and clamp to map bounds (0x59dafd..0x59db1d)
	match dir_ca:
		0: left = maxf(0.0, left - step)
		1: top = maxf(0.0, top - step)
		2: right = minf(max_x, right + step)
		3: bottom = minf(max_y, bottom + step)
		_: return local_pos

	# Phase 1: Solid tiles / boxes / walls / passables (0x59dd23..0x59df9c)
	var ec0: int = int(floor(left / float(CELL_SIZE)))
	var er0: int = int(floor(top / float(CELL_SIZE)))
	var ec1: int = int(floor(right / float(CELL_SIZE)))
	var er1: int = int(floor(bottom / float(CELL_SIZE)))
	if is_tile_blocked_cb.is_valid():
		match dir_ca:
			0:
				if ec0 != col0 and (is_tile_blocked_cb.call(ec0, row0, 0, col0, row0) or is_tile_blocked_cb.call(ec0, row1, 0, col0, row1)):
					left = float(col0 * CELL_SIZE)
			1:
				if er0 != row0 and (is_tile_blocked_cb.call(col0, er0, 1, col0, row0) or is_tile_blocked_cb.call(col1, er0, 1, col1, row0)):
					top = float(row0 * CELL_SIZE)
			2:
				if ec1 != col1 and (is_tile_blocked_cb.call(ec1, row0, 2, col1, row0) or is_tile_blocked_cb.call(ec1, row1, 2, col1, row1)):
					right = float(col1 * CELL_SIZE + 39)
			3:
				if er1 != row1 and (is_tile_blocked_cb.call(col0, er1, 3, col0, row1) or is_tile_blocked_cb.call(col1, er1, 3, col1, row1)):
					bottom = float(row1 * CELL_SIZE + 39)

	# Phase 2: Bombs inset +15px (0x59dfa2..0x59e164), skipped when flying/can_pass_box
	if not allow_pass_box and has_bomb_cb.is_valid():
		var ic0: int = int(floor((x + 15.0) / float(CELL_SIZE)))
		var ir0: int = int(floor((y - 24.0) / float(CELL_SIZE)))
		var ic1: int = int(floor((x + 24.0) / float(CELL_SIZE)))
		var ir1: int = int(floor((y - 15.0) / float(CELL_SIZE)))
		var eic0: int = int(floor((left + 15.0) / float(CELL_SIZE)))
		var eir0: int = int(floor((top + 15.0) / float(CELL_SIZE)))
		var eic1: int = int(floor((right - 15.0) / float(CELL_SIZE)))
		var eir1: int = int(floor((bottom - 15.0) / float(CELL_SIZE)))
		match dir_ca:
			0:
				if eic0 != ic0 and (has_bomb_cb.call(eic0, eir0) or has_bomb_cb.call(eic0, eir1)):
					left = maxf(left, float(ic0 * CELL_SIZE - 15))
			1:
				if eir0 != ir0 and (has_bomb_cb.call(eic0, eir0) or has_bomb_cb.call(eic1, eir0)):
					top = maxf(top, float(ir0 * CELL_SIZE - 15))
			2:
				if eic1 != ic1 and (has_bomb_cb.call(eic1, eir0) or has_bomb_cb.call(eic1, eir1)):
					right = minf(right, float(ic1 * CELL_SIZE + 54))
			3:
				if eir1 != ir1 and (has_bomb_cb.call(eic0, eir1) or has_bomb_cb.call(eic1, eir1)):
					bottom = minf(bottom, float(ir1 * CELL_SIZE + 54))

	var moved: float = maxf(0.0, (right - left + 1.0) + (bottom - top + 1.0) - 80.0)
	match dir_ca:
		0: return Vector2(x - moved, y)
		1: return Vector2(x, y - moved)
		2: return Vector2(x + moved, y)
		3: return Vector2(x, y + moved)
	return local_pos

## Pure CA.exe CGOBomber::CornerAssistVertical (0x5931E3) & CornerAssistHorizontal (0x5933A6).
static func compute_corner_assist(
	local_pos: Vector2,
	dir_ca: int,
	step: float,
	cols: int,
	rows: int,
	is_tile_blocked_cb: Callable,
	has_bomb_cb: Callable,
	allow_pass_box: bool = false
) -> Vector2:
	if step <= 0.0 or not is_tile_blocked_cb.is_valid():
		return local_pos
	var x: float = local_pos.x
	var y: float = local_pos.y
	if dir_ca == 0 or dir_ca == 2:
		# Horizontal blocked -> Vertical slide (0x5931E3 -> 0x72C18E includes both tiles & bombs)
		var next_col: int = int(floor((x + 15.0) / float(CELL_SIZE))) - 1 if dir_ca == 0 else int(floor((x + 24.0) / float(CELL_SIZE))) + 1
		if next_col < 0 or next_col >= cols:
			return local_pos
		var top: float = y - 39.0
		var r0: int = int(floor(top / float(CELL_SIZE)))
		var r1: int = int(floor(y / float(CELL_SIZE)))
		var from_c: int = next_col - (1 if dir_ca == 2 else -1)
		var b0: bool = is_tile_blocked_cb.call(next_col, r0, dir_ca, from_c, r0) or (not allow_pass_box and has_bomb_cb.is_valid() and has_bomb_cb.call(next_col, r0))
		var b1: bool = is_tile_blocked_cb.call(next_col, r1, dir_ca, from_c, r1) or (not allow_pass_box and has_bomb_cb.is_valid() and has_bomb_cb.call(next_col, r1))
		if b0 and b1:
			return local_pos
		if not b0 and (b1 or r0 != r1):
			if top + 30.0 < float(40 * r1 + 14):
				var slide_up: float = minf(fposmod(top, float(CELL_SIZE)), step)
				if slide_up > 0.0:
					return compute_move_simple(local_pos, 1, slide_up, cols, rows, is_tile_blocked_cb, has_bomb_cb, allow_pass_box)
		if not b1 and top + 30.0 >= float(40 * r0 + 26):
			var slide_dn: float = minf(float(40 * r1) - top, step)
			if slide_dn > 0.0:
				return compute_move_simple(local_pos, 3, slide_dn, cols, rows, is_tile_blocked_cb, has_bomb_cb, allow_pass_box)
	elif dir_ca == 1 or dir_ca == 3:
		# Vertical blocked -> Horizontal slide (0x5933A6 -> 0x72C18E includes both tiles & bombs)
		var next_row: int = int(floor((y - 24.0) / float(CELL_SIZE))) - 1 if dir_ca == 1 else int(floor((y - 15.0) / float(CELL_SIZE))) + 1
		if next_row < 0 or next_row >= rows:
			return local_pos
		var c0: int = int(floor(x / float(CELL_SIZE)))
		var c1: int = int(floor((x + 39.0) / float(CELL_SIZE)))
		var from_r: int = next_row - (1 if dir_ca == 3 else -1)
		var b0: bool = is_tile_blocked_cb.call(c0, next_row, dir_ca, c0, from_r) or (not allow_pass_box and has_bomb_cb.is_valid() and has_bomb_cb.call(c0, next_row))
		var b1: bool = is_tile_blocked_cb.call(c1, next_row, dir_ca, c1, from_r) or (not allow_pass_box and has_bomb_cb.is_valid() and has_bomb_cb.call(c1, next_row))
		if b0 and b1:
			return local_pos
		if not b0 and (b1 or c0 != c1):
			if x + 20.0 < float(40 * c1 + 14):
				var slide_l: float = minf(fposmod(x, float(CELL_SIZE)), step)
				if slide_l > 0.0:
					return compute_move_simple(local_pos, 0, slide_l, cols, rows, is_tile_blocked_cb, has_bomb_cb, allow_pass_box)
		if not b1 and x + 20.0 >= float(40 * c0 + 26):
			var slide_r: float = minf(float(40 * c1) - x, step)
			if slide_r > 0.0:
				return compute_move_simple(local_pos, 2, slide_r, cols, rows, is_tile_blocked_cb, has_bomb_cb, allow_pass_box)
	return local_pos

func move(move_dir: Vector2, delta: float, can_fit_callback: Callable = Callable(), move_step_callback: Callable = Callable()) -> void:
	if not alive:
		return

	if in_bubble:
		if move_dir != Vector2.ZERO:
			if abs(move_dir.x) > abs(move_dir.y):
				dir = 3 if move_dir.x > 0 else 2
			else:
				dir = 0 if move_dir.y > 0 else 1
			# Slow crawl: 1 px per 2 ticks = 16.67 px/s (CA.exe 0x5A0F75 case 52..55)
			set_bomber_state(STATE_LOCKED_IN_MOVE_BASE + bomber_dir_to_ot_dir(dir), true)
			var slow_step: float = 16.67 * delta
			var target_pos: Vector2 = position + move_dir * slow_step
			if not can_fit_callback.is_valid() or can_fit_callback.call(target_pos, player_id):
				position = target_pos
				_update_grid_cell()
		else:
			set_bomber_state(STATE_LOCKED_IN_STOP, true)
		return

	if is_ghost:
		if action == "ghost_in" or action == "ghost_out":
			return
		if move_dir == Vector2.ZERO:
			action = "ghost_stop"
			_update_visuals()
			return
		action = "ghost_walk"
		if abs(move_dir.x) > abs(move_dir.y):
			dir = 3 if move_dir.x > 0 else 2
		else:
			dir = 0 if move_dir.y > 0 else 1
		# Half speed in Ghost mode (0x5A0F75 case 44..47: max(1, speed / 2))
		var g_speed: int = maxi(1, int(get_effective_speed() / 2))
		var g_step: float = CBomberAttrScript.speed_to_pixels_per_sec(g_speed) * delta
		var g_target: Vector2 = position + move_dir * g_step
		if not can_fit_callback.is_valid() or can_fit_callback.call(g_target, player_id):
			position = g_target
			_update_grid_cell()
		_update_visuals()
		return

	if slide_ticks > 0 or spring_ticks > 0 or drill_ticks > 0 or mount_upgrade_lock_ticks > 0 or action == "drill":
		return

	if start_ticks > 0:
		return

	if ship_dismount_ticks > 20:
		return # Midair dismount bounce

	if (is_devil or reverse_dir_ticks > 0) and move_dir != Vector2.ZERO:
		move_dir = -move_dir

	if move_dir == Vector2.ZERO:
		_sync_mount_move_sfx(false)
		if action != "start" and action != "throw" and action != "die" and action != "hurrah":
			idle_ticks += 1
			action = "blink" if idle_ticks >= 100 else "idle"
		anim_tick = 0
		_update_visuals()
		return

	_sync_mount_move_sfx(true)
	idle_ticks = 0
	if action != "start" and action != "hurrah":
		action = "walk"

	# Update direction
	if abs(move_dir.x) > abs(move_dir.y):
		dir = 3 if move_dir.x > 0 else 2 # Right / Left
	else:
		dir = 0 if move_dir.y > 0 else 1 # Down / Up

	var step_speed: float = get_move_pixels_per_sec(on_special_ground)
	var step: float = step_speed * delta
	if move_step_callback.is_valid():
		# Exact CA.exe CGOBomber::MoveSimple (0x59DA6F) + CornerAssist (0x5931E3 / 0x5933A6)
		var dir_ca: int = 2 if dir == 3 else (0 if dir == 2 else (1 if dir == 1 else 3))
		position = move_step_callback.call(position, dir_ca, step, player_id)
	else:
		var target_pos: Vector2 = position + move_dir * step
		if not can_fit_callback.is_valid() or can_fit_callback.call(target_pos, player_id):
			position = target_pos
		else:
			if move_dir.y != 0:
				var nearest_col := roundf((position.x - map_origin.x) / float(CELL_SIZE))
				var col_center := map_origin.x + nearest_col * float(CELL_SIZE)
				var offset_x: float = col_center - position.x
				if absf(offset_x) > 1.5 and absf(offset_x) < 19.0:
					var slide_pos := position + Vector2(signf(offset_x) * step * 0.85, 0)
					if can_fit_callback.call(slide_pos, player_id):
						position = slide_pos
			elif move_dir.x != 0:
				var nearest_row := roundf((position.y - map_origin.y - 39.0) / float(CELL_SIZE))
				var row_center := map_origin.y + nearest_row * float(CELL_SIZE) + 39.0
				var offset_y: float = row_center - position.y
				if absf(offset_y) > 1.5 and absf(offset_y) < 19.0:
					var slide_pos := position + Vector2(0, signf(offset_y) * step * 0.85)
					if can_fit_callback.call(slide_pos, player_id):
						position = slide_pos

	_update_grid_cell()
	_update_visuals()

func _update_grid_cell() -> void:
	# Match sub_449C1D: grid cell = ((x + 20) / 40, (y - 15) / 40).
	var bomb_cell := get_bomb_placement_cell()
	var new_col := bomb_cell.x
	var new_row := bomb_cell.y
	new_col = clampi(new_col, 0, 14)
	new_row = clampi(new_row, 0, 12)
	if new_col != cell.x or new_row != cell.y:
		var old := cell
		cell = Vector2i(new_col, new_row)
		if cell != _placed_trap_cell:
			_placed_trap_cell = Vector2i(-1, -1) # Clear self-trap immunity on leaving cell (0x5A6244 @ 0x5a6d9f)
		cell_changed.emit(old, cell)

	_update_visuals()

func get_effective_bomb_capacity() -> int:
	# CA.exe sub_5A021B -> sub_4AD113 & sub_4ACF5A: Tank/SuperMan use bombs_max; Ginseng +5 capped at min(bombs_max + 1, 10) (skipped on map 239)
	var cap: int = bombs_max if (m_fAbTank or superman_ticks > 0) else bombs_cur
	if ginseng_ticks > 0 and current_map_id != 239:
		return mini(cap + 5, mini(bombs_max + 1, 10))
	return cap

func get_effective_bomb_power() -> int:
	# CA.exe sub_5A0274 -> sub_4AD0D1 & sub_4ACF5A: SuperMan uses power_max; Ginseng +5 capped at min(power_max + 1, 10) (skipped on map 239)
	var pwr: int = power_max if superman_ticks > 0 else power_cur
	if ginseng_ticks > 0 and current_map_id != 239:
		return mini(pwr + 5, mini(power_max + 1, 10))
	return pwr

func request_place_bomb() -> bool:
	if not alive or in_bubble or start_ticks > 0:
		return false
	if active_bombs >= get_effective_bomb_capacity():
		return false
	var place_cell := get_bomb_placement_cell()
	bomb_requested.emit(self, place_cell.x, place_cell.y)
	return true

func equip_mount(mount_id: String) -> bool:
	# From sub_5992A0 (CGOBomber::RideShip): refuse if dead or already riding a ship
	if not alive or mount != null or (go_ship != null and go_ship.is_valid()):
		return false

	var ship_res: CShipAttrClass = CItemAttrClass.get_ship_resource(mount_id)
	if ship_res == null:
		ship_res = CShipAttrClass.new()
		ship_res.ship_name = mount_id
		ship_res.short_name = mount_id.substr(5) if mount_id.begins_with("Ship/") else mount_id
	go_ship.init_ship(ship_res)
	mount = go_ship.to_mount_dict()
	set_ab_not_eat_item(ship_res.ab_not_eat_item)
	set_ab_pass_box(ship_res.ab_pass_box)
	m_fAbTank = ship_res.ab_tank
	is_shooting = false
	ship_ride_count = CGOShipClass.MOUNT_TICKS
	if ship_res.ab_tank:
		_play_audio("Itm_TankRide")
	else:
		_play_audio("Obj_ItemShip00")
	_update_visuals()
	return true

func destroy_mount() -> void:
	# From sub_59937D (CGOBomber::UnrideShip), sub_59F248 (TakeOffShip) & sub_89C49E (RemoveShipAbilities)
	if mount == null and (go_ship == null or not go_ship.is_valid()):
		return
	_dismount_ship_sprite_path = go_ship.get_sprite_path(dir, false) if (go_ship != null and go_ship.is_valid()) else ""
	if go_ship != null:
		go_ship.clear()
	mount = null
	set_ab_not_eat_item(false)
	set_ab_pass_box(false)
	m_fAbTank = false
	is_shooting = false
	ship_ride_count = 0
	ship_dismount_ticks = CGOShipClass.DISMOUNT_TICKS
	action = "stop_ride"
	_sync_mount_move_sfx(false)
	_play_audio("Obj_ItemShip01")
	_update_visuals()

func trigger_kart_boost() -> bool:
	# From sub_5BCBB5 / sub_5BC639: Ctrl/E quick action triggers Kart Nitro boost (2x speed for 12 ticks)
	if not alive or in_bubble or go_ship == null or not go_ship.is_kart():
		return false
	if not go_ship.trigger_kart_boost():
		return false
	_play_audio("Itm_KartNitro")
	return true

func shoot_tank() -> bool:
	if not alive or in_bubble:
		return false
	if mount == null or not m_fAbTank:
		return false
	if shoot_cooldown > 0.0:
		return false

	shoot_cooldown = 0.4
	trigger_tank_shoot_anim()
	var d: Vector2 = DIR_VECTORS[dir]
	var start_pos := get_center() + d * 20.0
	tank_shot.emit(start_pos, d, player_id)
	return true

func trap_in_bubble() -> void:
	if not alive or in_bubble:
		return
	if shield_ticks > 0:
		shield_ticks = 0
		_play_audio("Itm_ShieldProtect")
		_update_visuals()
		return
	if mount != null:
		destroy_mount()
		return

	_sync_mount_move_sfx(false)
	in_bubble = true
	bubble_state = "lock"
	bubble_elapsed_ticks = 0
	bubble_anim_ticks = 0
	bubble_ticks = BUBBLE_TOTAL_TICKS
	action = "faint"
	item_box.on_trapped_in_bubble() # Auto-select Needle family -> Oxygen (0x59E53F / 0x59B51B)
	_play_audio("Wave/LockedIn")
	trapped.emit(self)
	_update_visuals()

func use_needle() -> bool:
	if not alive or not in_bubble:
		return false
	var consumed: Dictionary = item_box.consume_needle()
	if consumed.is_empty():
		return false
	var cname: String = str(consumed.get("name", ""))
	if cname.contains("SJNeedle"):
		var idx_str: String = cname.substr(cname.length() - 1)
		_play_audio("Itm_SJNeedle" + idx_str if idx_str.is_valid_int() else "Itm_Niddle")
	elif cname.contains("CokeNeedle"):
		_play_audio("Itm_CokeNeedle")
	else:
		_play_audio("Itm_Niddle")
	rescue()
	return true

func rescue() -> void:
	if not alive or not in_bubble:
		return
	in_bubble = false
	bubble_state = "live"
	bubble_anim_ticks = 0
	action = "release"
	rescue_invuln_ticks = 33 # 1.0s invulnerability (sub_44A18B)
	set_bomber_state(STATE_RELEASE, false, true)
	_play_audio("Cha_Release")
	rescued.emit(self)
	_update_visuals()

func cheer() -> void:
	if not alive:
		return
	action = "hurrah"
	hurrah_ticks = 0
	_update_visuals()

func pop_kill() -> void:
	if not alive:
		return
	if in_bubble:
		bubble_state = "kill"
		bubble_anim_ticks = 0
	in_bubble = false
	alive = false
	action = "die"
	die_ticks = 0
	anim_frame = 0
	set_bomber_state(STATE_DIE, false, true)
	_play_audio("Wave/Die")
	died.emit(self)
	_update_visuals()

func apply_item(code: String) -> void:
	# Route through CGameItemMan (0x89D093 -> 0x89CAC8 -> 0x89C202) first, fallback to legacy short-name aliases
	var item_man_cls: Variant = preload("res://scripts/objects/c_game_item_man.gd")
	if item_man_cls.apply_item_by_code(code, self):
		return
	apply_item_legacy(code)

func apply_item_legacy(code: String) -> void:
	# Legacy short-name aliases when code is not a direct CItemAttr key
	var attr_info: Dictionary = CItemAttrClass.get_item_info(code)
	var attr_vals: Array = attr_info.get("values", attr_info.get("fields", []))
	var attr_charges: int = int(attr_vals[1]) if attr_vals.size() > 1 else 0
	var attr_type: int = int(attr_vals[2]) if attr_vals.size() > 2 else 0
	if attr_charges > 0:
		item_box.add_item(str(attr_info.get("code", code)))
		if attr_type == 12:
			try_use_mount_upgrade()
		return
	if code.contains("Bomb") and not code.contains("Missile") and not code.contains("Hollow"):
		bombs_cur = mini(bombs_cur + 1, bombs_max)
	elif code.contains("Fire"):
		power_cur = mini(power_cur + 1, power_max)
	elif code.contains("Roller") and not code.contains("Cookie"):
		speed = mini(speed + 1, speed_max)
	elif code.contains("MaxPower"):
		power_cur = power_max
	elif code.contains("Shoe"):
		can_kick = true
	elif code.contains("Punch"):
		can_punch = true
	elif code.contains("RedDevil"): # RedDevil: kick bomb (ab 4, 0x5995CD) + max speed (ab 15, 0x599526)
		can_kick = true
		speed = speed_max
	elif code.contains("Skeleton0"):
		auto_bomb_ticks = 144
	elif code.contains("Skeleton1"):
		reverse_dir_ticks = 144
		devil_ticks = 144
	elif code.contains("Skeleton"):
		reverse_dir_ticks = 144
		devil_ticks = 144
	elif code.contains("Turtle0"):
		equip_mount("Turtle0")
	elif code.contains("Turtle1"):
		equip_mount("Turtle1")
	elif code.contains("Octopus0"):
		equip_mount("Octopus0")
	elif code.contains("Octopus1"):
		equip_mount("Octopus1")
	elif code.contains("Owl"):
		equip_mount("Owl")
	elif code.contains("Kart"):
		equip_mount("Kart")
	elif code.contains("AirshipBroken"):
		equip_mount("AirshipBroken")
	elif code.contains("Airship"):
		equip_mount("Airship")
	elif code.contains("MonS2UpgradeTank"):
		equip_mount("MonS2UpgradeTank")
	elif code.contains("MonS2Tank"):
		equip_mount("MonS2Tank")
	elif code.contains("Tank"):
		equip_mount("Tank")
	elif code.contains("Larva"):
		equip_mount("Larva")
	elif code.contains("Shark"):
		equip_mount("Shark")
	elif code.contains("RailCar"):
		equip_mount("RailCar")
	elif code.contains("Chicken"):
		equip_mount("Chicken")
	elif code.contains("Can"):
		item_box.add_item("Item/ItemCan", 1, 12, 4, "Item/Can")
		try_use_mount_upgrade()
	elif code.contains("Spanner"):
		item_box.add_item("Item/ItemSpanner", 1, 12, 1, "Item/Spanner")
		try_use_mount_upgrade()
	elif code.contains("Nitro"):
		item_box.add_item("Nitro", 3, 31, 0, "Item/Nitro")
	elif code.contains("Dart"):
		item_box.add_item("Item/ItemDart", 3, 21, 0, "Item/Dart")
	elif code.contains("Banana8") or code.contains("Banana03"):
		item_box.add_item("Banana8", 8, 11, 3, "Item/Banana00")
	elif code.contains("Banana3") or code.contains("Banana02"):
		item_box.add_item("Banana3", 3, 11, 3, "Item/Banana00")
	elif code.contains("Banana2") or code.contains("Banana01"):
		item_box.add_item("Banana2", 2, 11, 3, "Item/Banana00")
	elif code.contains("Banana"):
		item_box.add_item("Banana1", 1, 11, 3, "Item/Banana00")
	elif code.contains("Bond"):
		item_box.add_item("Item/ItemBond", 3, 11, 1, "Item/Bond")
	elif code.contains("ItemTrap") or code == "Trap":
		item_box.add_item("Item/ItemTrap", 2, 11, 2, "Item/Trap")
	elif code == "Pin" or code.contains("Pushpin"):
		item_box.add_item("Pin", 3, 11, 4, "Item/Pushpin")
	elif code.contains("Needle") or code.contains("Niddle"):
		item_box.add_item(code if code.begins_with("Item/") else "Item/ItemNiddle", 1, 23, 0, "Item/Niddle")
	elif code.contains("Oxygen"):
		item_box.add_item("Item/ItemOxygen", 1, 22, 0, "Item/Oxygen")
	elif code.contains("TeamShield"):
		item_box.add_item("Item/ItemTeamShield", 1, 51, 5000, "Item/TeamShield")
	elif code.contains("Shield"):
		item_box.add_item("Item/ItemShield", 2, 29, 2000, "Item/Shield")
	elif code.contains("Camouflage") or code.contains("Mask"):
		camouflage_ticks = 244
	elif code.contains("Hollow"):
		hollow_ticks = 244
	elif code.contains("Potion"):
		item_box.add_item("Item/ItemPotion", 3, 25, 0, "Item/Potion")

func try_fire_dart(p_max_distance: int = 600, p_target_bomb: Node2D = null) -> Node:
	if not alive or in_bubble:
		return null
	if item_box.consume_by_type(21).is_empty():
		return null
	trigger_throw_anim()
	var dart = preload("res://scripts/objects/cgo_dart.gd").new()
	dart.setup(self, position, dir, map_origin, p_max_distance, p_target_bomb)
	return dart

func peek_ground_trap() -> int:
	if not alive or in_bubble or is_ghost:
		return 0
	return item_box.peek_ground_trap()

func consume_ground_trap(trap_type: int) -> bool:
	return not item_box.consume_by_type(11, trap_type).is_empty()

func get_quick_item_hud() -> Dictionary:
	# Returns {sprite: String, count: int} for the 1P/2P Ctrl quick-item slot (Game/ItemBox01)
	if not alive:
		return {}
	return item_box.get_quick_hud_info(in_bubble)

func get_inventory_slots() -> Array[Dictionary]:
	# 6 personal HUD slots (keys 1..6 on Game/GameStageItem)
	return item_box.get_personal_bar_slots()

func _on_tick() -> void:
	if alive:
		if ship_ride_count > 0:
			ship_ride_count -= 1
			# CA.exe sub_5A6244 (0x5a6811..0x5a691a): pull smoothly towards tile center at 4 px/tick & animate -16px mount arc
			var center_pos := map_origin + Vector2(float(cell.x * CELL_SIZE), float(cell.y * CELL_SIZE + 39))
			position = position.move_toward(center_pos, 4.0)
			_update_visuals()
		if rescue_invuln_ticks > 0:
			rescue_invuln_ticks -= 1
		if ship_dismount_ticks > 0:
			ship_dismount_ticks -= 1
			var blink: bool = ((ship_dismount_ticks / 3) % 2) == 0
			modulate.a = 0.35 if blink else 1.0
			if ship_dismount_ticks <= 0:
				_dismount_ship_sprite_path = ""
				if action == "stop_ride":
					action = "idle"
				modulate.a = 1.0
			_update_visuals()
		if shield_ticks > 0:
			shield_ticks -= 1
			var flashing: bool = shield_ticks <= shield_flash_ticks
			shield_anim_tick += 3 if flashing else 1 # Exact CA.exe +1 (*On) / +3 (*Flash) @ 0x5a7989/0x5a79ba
			if flashing and not shield_flash_sfx_played and shield_ticks > 0:
				shield_flash_sfx_played = true
				_play_audio("Itm_ShieldFlash")
		if spring_ticks > 0:
			# Exact CA.exe sub_598840: 7 px/tick along primary axis, T -= 2, dy = min(0, T*T/denom - peak)
			var gx: float = position.x
			var gy: float = position.y
			var tx: float = spring_target_pos.x
			var ty: float = spring_target_pos.y
			var dx_rem: float = gx - tx
			var dy_rem: float = gy - ty
			var nx: float = tx
			var ny: float = ty
			if spring_dir == 2: # Left
				nx = maxf(tx, gx - 7.0)
				ny = ty + dy_rem * ((nx - tx) / dx_rem) if absf(dx_rem) > 0.001 else ty
			elif spring_dir == 3: # Right
				nx = minf(tx, gx + 7.0)
				ny = ty + dy_rem * ((nx - tx) / dx_rem) if absf(dx_rem) > 0.001 else ty
			elif spring_dir == 1: # Up
				ny = maxf(ty, gy - 7.0)
				nx = tx + dx_rem * ((ny - ty) / dy_rem) if absf(dy_rem) > 0.001 else tx
			else: # Down
				ny = minf(ty, gy + 7.0)
				nx = tx + dx_rem * ((ny - ty) / dy_rem) if absf(dy_rem) > 0.001 else tx
			position = Vector2(nx, ny)
			spring_t -= 2
			if absf(nx - tx) < 0.5 and absf(ny - ty) < 0.5:
				position = spring_target_pos
				cell = spring_target_cell
				spring_ticks = 0
				spring_dy = 0
				action = "idle"
				set_bomber_state(STATE_STOP_BASE + bomber_dir_to_ot_dir(dir), true, true)
			else:
				cell = Vector2i(int(round((nx - map_origin.x) / float(CELL_SIZE))), int(round((ny - map_origin.y - 39.0) / float(CELL_SIZE))))
				spring_dy = mini(0, int((spring_t * spring_t) / maxi(1, spring_denom)) - spring_peak)
				spring_ticks = maxi(1, int(ceil(maxf(absf(tx - nx), absf(ty - ny)) / 7.0)))
			_update_visuals()
		if drill_ticks > 0:
			drill_ticks -= 1
			if drill_ticks <= 0 and action == "drill":
				action = "idle"
				set_bomber_state(STATE_STOP_BASE + bomber_dir_to_ot_dir(dir), true, true)
				_update_visuals()
		if bond_ticks > 0:
			bond_ticks -= 1
		move_tick_counter += 1 # this[2466] (0x594A06)
		if afterimage_trail.size() != AFTERIMAGE_TRAIL_SIZE:
			afterimage_trail.resize(AFTERIMAGE_TRAIL_SIZE)
			afterimage_trail.fill(position)
		afterimage_trail_idx = (afterimage_trail_idx + 1) % AFTERIMAGE_TRAIL_SIZE
		afterimage_trail[afterimage_trail_idx] = position
		for f_slot: Dictionary in _floor_fx_slots:
			if bool(f_slot["active"]):
				f_slot["ticks"] = int(f_slot["ticks"]) - 1
				if int(f_slot["ticks"]) <= 0:
					f_slot["active"] = false
		if devil_ticks > 0:
			devil_ticks -= 1
		var was_skeleton: bool = auto_bomb_ticks > 0 or reverse_dir_ticks > 0
		if auto_bomb_ticks > 0:
			auto_bomb_ticks -= 1
			if auto_bomb_ticks % 6 == 0:
				request_place_bomb()
		if reverse_dir_ticks > 0:
			reverse_dir_ticks -= 1
		if was_skeleton and auto_bomb_ticks <= 0 and reverse_dir_ticks <= 0:
			_play_sfx_id(39) # sub_59966A @ 0x599711
		if camouflage_ticks > 0:
			camouflage_ticks -= 1
			if is_instance_valid(name_lbl):
				name_lbl.visible = false
			if camouflage_ticks <= 0 and is_instance_valid(name_lbl):
				name_lbl.visible = _is_player_name_enabled()
		if hollow_ticks > 0:
			hollow_ticks -= 1
		if goggle_ticks > 0:
			goggle_ticks -= 1
		if moonwalk_ticks > 0:
			moonwalk_ticks -= 1
			if moonwalk_ticks <= 0:
				dir = dir ^ 1 # sub_593D9A: flip facing back on MoonWalk end
		if superman_ticks > 0:
			superman_ticks -= 1
			if superman_ticks <= 0:
				_play_sfx_id(149) # sub_599A24 @ 0x599aac
		if kart_nitro_ticks > 0:
			kart_nitro_ticks -= 1
			if kart_nitro_ticks <= 0 and mount != null and mount.get("is_kart", false):
				go_ship.speed_override = -1
				mount["speed"] = 5
		if kart_fuel_ticks > 0:
			kart_fuel_ticks -= 1
		if cookie_roller_ticks > 0:
			cookie_roller_ticks -= 1
		if ginseng_ticks > 0:
			ginseng_ticks -= 1
			if ginseng_ticks <= 0:
				ginseng_off_ticks = 8
				_play_audio("Itm_Ginseng_End")
		elif ginseng_off_ticks > 0:
			ginseng_off_ticks -= 1
		if sensor_ticks > 0:
			sensor_ticks -= 1
		if scanner_solid_ticks > 0:
			scanner_solid_ticks -= 1
		if scanner_ticks > 0:
			scanner_ticks -= 1
		if mount_upgrade_lock_ticks > 0:
			mount_upgrade_lock_ticks -= 1

		# Purple flash for skeleton debuffs (sub_44769A: timer % 6 < 3)
		var debuff_ticks := maxi(auto_bomb_ticks, maxi(reverse_dir_ticks, devil_ticks))
		if debuff_ticks > 0:
			var purple_on: bool = (debuff_ticks % 6) < 3
			modulate = Color(0.85, 0.45, 1.0, 1.0) if purple_on else Color.WHITE
		elif ship_dismount_ticks <= 0 and start_ticks <= 0 and die_ticks <= 0:
			if camouflage_ticks > 0:
				modulate = Color(1.0, 1.0, 1.0, 0.35)
			elif hollow_ticks > 0:
				modulate = Color(1.0, 1.0, 1.0, 0.5)
			else:
				modulate = Color.WHITE

		if go_ship != null and go_ship.is_valid():
			go_ship.tick_ship()
		# Step ObjectTable 30ms fixed-tick animation player (sub_58DF45); coalesce visual refresh with mount/indicator/shield
		var visuals_dirty := step_bomber_state_tick() or (shield_ticks > 0) or (ginseng_ticks > 0) or (ginseng_off_ticks > 0)
		if action == "release" and state_finished:
			action = "idle"
			set_bomber_state(STATE_STOP_BASE + bomber_dir_to_ot_dir(dir), true, true)
			visuals_dirty = true
		if action == "walk":
			anim_tick += 1
			if anim_tick >= 3:
				anim_tick = 0
				anim_frame += 1
				visuals_dirty = true
		if visuals_dirty:
			_update_visuals()
		if is_shooting:
			shoot_ticks -= 1
			if shoot_ticks <= 0:
				is_shooting = false
				_update_visuals()
		if in_bubble:
			bubble_elapsed_ticks += 1
			bubble_ticks = maxi(BUBBLE_TOTAL_TICKS - bubble_elapsed_ticks, 0)
			if bubble_state == "lock":
				if bubble_elapsed_ticks >= BUBBLE_TOTAL_TICKS:
					if oxygen_count > 0:
						oxygen_count -= 1
						bubble_elapsed_ticks = 0
						bubble_ticks = BUBBLE_TOTAL_TICKS
						_play_audio("Wave/Release")
						_update_visuals()
					else:
						pop_kill()
				else:
					_update_visuals()
		elif bubble_state == "live":
			bubble_anim_ticks += 1
			if bubble_anim_ticks >= 12:
				bubble_state = ""
				if is_instance_valid(sp_bubble):
					sp_bubble.visible = false
				sp_static.scale = Vector2.ONE
				sp_adjust.scale = Vector2.ONE
			_update_visuals()
		elif bubble_state == "kill":
			bubble_anim_ticks += 1
			if bubble_anim_ticks >= 12:
				bubble_state = ""
				if is_instance_valid(sp_bubble):
					sp_bubble.visible = false
				sp_static.scale = Vector2.ONE
				sp_adjust.scale = Vector2.ONE
			_update_visuals()
		elif action == "ghost_in":
			if state_finished:
				action = "ghost_stop"
				dir = 0
				set_bomber_state(STATE_GHOST_STOP_BASE + 3, true)
				_update_visuals()
		elif action == "ghost_out":
			if state_finished:
				is_ghost = false
				alive = false
				set_bomber_visible(false)
				_update_visuals()
		elif slide_ticks > 0:
			const DIR_VECS: Array[Vector2] = [Vector2(0, 1), Vector2(0, -1), Vector2(-1, 0), Vector2(1, 0)]
			const BOMBER_TO_CA_DIR: Array[int] = [3, 1, 0, 2] # 0=D->3, 1=U->1, 2=L->0, 3=R->2
			const CA_TO_BOMBER_DIR: Array[int] = [2, 1, 3, 0] # 0=L->2, 1=U->1, 2=R->3, 3=D->0
			var d_idx: int = clampi(dir, 0, 3)
			var dv: Vector2 = DIR_VECS[d_idx]
			var next_slide_pos: Vector2 = position + dv * 10.0 # Fixed 10 px/tick (0x5A0F75)
			var prev_cell: Vector2i = cell
			if _slide_can_fit_cb.is_valid() and not _slide_can_fit_cb.call(next_slide_pos, player_id):
				# Check Tile33 TurnBlock/TurnBox mirror ahead (0x44D47D case 5..8, 10..13)
				var ahead_cell := prev_cell + Vector2i(int(dv.x), int(dv.y))
				var handled_t33 := false
				if tile33_lookup_cb.is_valid():
					var t33_code: int = int(tile33_lookup_cb.call(ahead_cell))
					if t33_code != CTileInfo.TILE33_NONE:
						var res: Dictionary = CTileInfo.resolve_tile33_hit(t33_code, BOMBER_TO_CA_DIR[d_idx], slide_bounces)
						if str(res.get("action", "stop")) == "redirect":
							slide_bounces += 1
							dir = CA_TO_BOMBER_DIR[int(res["new_dir"])]
							var ot_d2: int = bomber_dir_to_ot_dir(dir)
							set_bomber_state((STATE_SLIDE_RIDE_BASE if mount != null else STATE_SLIDE_JUMP_BASE) + ot_d2, true, true)
							tile33_bounce.emit(self, ahead_cell, "redirect", CTileInfo.TILE33_SNOW_DUST_SFX)
							handled_t33 = true
				if not handled_t33:
					slide_ticks = 0
					_slide_can_fit_cb = Callable()
					action = "idle"
			else:
				position = next_slide_pos
				_update_grid_cell()
				slide_ticks -= 1
				# Check Tile33 Pass_* (1..4) or SnowBoom* (9) upon entering a new cell (0x44D47D)
				if cell != prev_cell and tile33_lookup_cb.is_valid():
					var enter_code: int = int(tile33_lookup_cb.call(cell))
					if enter_code != CTileInfo.TILE33_NONE:
						var res2: Dictionary = CTileInfo.resolve_tile33_hit(enter_code, BOMBER_TO_CA_DIR[d_idx], slide_bounces)
						var act2: String = str(res2.get("action", "stop"))
						if act2 == "redirect":
							slide_bounces += 1
							dir = CA_TO_BOMBER_DIR[int(res2["new_dir"])]
							var ot_d3: int = bomber_dir_to_ot_dir(dir)
							set_bomber_state((STATE_SLIDE_RIDE_BASE if mount != null else STATE_SLIDE_JUMP_BASE) + ot_d3, true, true)
							tile33_bounce.emit(self, cell, "redirect", CTileInfo.TILE33_SNOW_DUST_SFX)
						elif act2 == "explode":
							slide_ticks = 0
							_slide_can_fit_cb = Callable()
							action = "idle"
							tile33_bounce.emit(self, cell, "explode", int(res2.get("sfx_id", CTileInfo.TILE33_SNOW_BOOM_SFX)))
						else:
							slide_ticks = 0
							_slide_can_fit_cb = Callable()
							action = "idle"
				if slide_ticks <= 0:
					_slide_can_fit_cb = Callable()
					action = "idle"
			_update_visuals()
		elif action == "drill":
			if state_finished:
				action = "idle"
				set_bomber_state(get_state_finish_transition(cur_state_idx), true)
				_update_visuals()
		elif throw_ticks > 0:
			throw_ticks -= 1
			if throw_ticks <= 0 and action == "throw":
				action = "idle"
			_update_visuals()
		elif start_ticks > 0:
			start_ticks -= 1
			anim_frame += 1
			var blink: bool = ((start_ticks / 5) % 2) == 0
			modulate.a = 0.35 if blink else 1.0
			if start_ticks <= 0:
				action = "idle"
				modulate.a = 1.0
				if is_instance_valid(sp_indicator):
					sp_indicator.visible = false
			_update_visuals()
		elif action == "hurrah":
			hurrah_ticks += 1
			_update_visuals()
		elif action == "blink":
			if state_finished:
				action = "idle"
				idle_ticks = 0
				anim_frame = 0
				_update_visuals()
	else:
		if action == "die":
			die_ticks += 1
			step_bomber_state_tick()
			if die_ticks >= 92:
				if ghost_rebirth_enabled:
					enter_ghost_mode()
					return
				if die_ticks < 132:
					var blink: bool = (((die_ticks - 92) / 5) % 2) == 0
					modulate.a = 0.2 if blink else 1.0
				else:
					visible = false
					modulate.a = 0.0
					if is_instance_valid(shadow):
						shadow.visible = false
					if is_instance_valid(name_lbl):
						name_lbl.visible = false
			else:
				modulate.a = 1.0
			_update_visuals()

func _on_update(delta: float) -> void:
	if shoot_cooldown > 0.0:
		shoot_cooldown = maxf(shoot_cooldown - delta, 0.0)

static func _get_mount_sprite_path(mount_id: String, d: int, shooting := false, kart_boost := false) -> String:
	var dirs_capital: Array[String] = ["-Down", "-Up", "-Left", "-Right"]
	var dirs_lower: Array[String] = ["_down", "_up", "_left", "_right"]
	var dirs_kart: Array[String] = ["_Down", "_Up", "_Left", "_Right"]
	var clean_id := mount_id.substr(5) if mount_id.begins_with("Ship/") else mount_id
	if clean_id == "Tank" or clean_id == "MonS2Tank":
		var suffix: String = dirs_lower[d]
		if shooting:
			suffix += "_shooting"
		return "Ship/Tank" + suffix
	elif clean_id.begins_with("Kart"):
		if kart_boost:
			return "Ship/KartBoost" + dirs_kart[d]
		return "Ship/Kart" + dirs_kart[d]
	elif clean_id == "Chicken":
		return "Ship/Chicken_Box00" + dirs_capital[d]
	else:
		return "Ship/" + clean_id + dirs_capital[d]

func _update_visuals() -> void:
	if ui_preview_mode:
		z_index = 0
		if is_instance_valid(shadow):
			shadow.z_as_relative = true
			shadow.z_index = -1
		if is_instance_valid(sp_id_deco):
			sp_id_deco.z_as_relative = true
			sp_id_deco.z_index = 7
	else:
		var local_x: float = position.x - map_origin.x
		var local_y: float = position.y - map_origin.y
		var mounted_up: bool = go_ship != null and go_ship.is_valid() and dir == 1 # 0x7330C3 @ 0x733161
		if can_pass_box() or mounted_up or spring_ticks > 0 or ship_dismount_ticks > 20:
			# CA.exe CPlayMap::Render List 3 (0x72cf1f..0x72cf9f): flying mounts, mounted-up & leaping bombers above all rows
			z_index = calc_airborne_z(local_x, local_y)
		else:
			z_index = calc_dynamic_z(local_y, Z_SUB_BUCKET1)
		if is_instance_valid(shadow):
			shadow.z_as_relative = false
			shadow.z_index = Z_SHADOW
		if is_instance_valid(sp_id_deco):
			sp_id_deco.z_as_relative = false
			sp_id_deco.z_index = Z_HUD_BASE + 12
	if not is_bomber_visible():
		# From sub_5A700B @ 0x5a70f3 (vtable[117] sub_59F107): skip rendering when hidden
		if is_instance_valid(shadow): shadow.visible = false
		if is_instance_valid(sp_mount): sp_mount.visible = false
		if is_instance_valid(sp_static): sp_static.visible = false
		if is_instance_valid(sp_adjust): sp_adjust.visible = false
		if is_instance_valid(sp_bubble): sp_bubble.visible = false
		if is_instance_valid(sp_shield_ring): sp_shield_ring.visible = false
		if is_instance_valid(sp_ginseng_fx): sp_ginseng_fx.visible = false
		if is_instance_valid(sp_indicator): sp_indicator.visible = false
		if is_instance_valid(name_lbl): name_lbl.visible = false
		_hide_cosmetics(false)
		return
	if is_instance_valid(name_lbl):
		name_lbl.visible = _is_player_name_enabled()
	var sdb: Object = _get_sprite_db()
	if sdb == null:
		return

	# Draw shadow
	var sh_data: Dictionary = sdb.get_frame("Shadow/Shadow", 0)
	if not sh_data.is_empty():
		shadow.visible = not in_bubble and alive and not on_rail_or_race_ground
		shadow.texture = sh_data.texture
		shadow.position = -sh_data.offset

	# Bubble trapped visual (CA.exe CGOBomber::RenderLockedIn 0x596F58 & bubble alpha 0x574463)
	if in_bubble or action == "faint" or bubble_state == "live" or bubble_state == "kill":
		sp_static.visible = true
		sp_adjust.visible = true
		sp_mount.visible = false
		sp_bubble.visible = true
		if in_bubble and action != "die":
			sp_static.scale = Vector2(0.85, 0.85)
			sp_adjust.scale = Vector2(0.85, 0.85)
		else:
			sp_static.scale = Vector2.ONE
			sp_adjust.scale = Vector2.ONE

		var v8: int = (bubble_elapsed_ticks % 60) / 5
		var bob_y: float = float(v8 - 3 if v8 <= 5 else 9 - v8) if (in_bubble and action != "die") else 0.0
		var v9: int = (bubble_elapsed_ticks % 30) / 5
		var bob_x: float = float(v9 - 1 if v9 <= 2 else 4 - v9) if (in_bubble and action != "die") else 0.0

		if action != "die":
			var locked_frame_idx: int = (bubble_elapsed_ticks % 8) / 4
			var locked_action: String = ""
			if STATE_LOCKED_IN < ot_states.size():
				locked_action = extract_action_from_sprite(str(ot_states[STATE_LOCKED_IN].get("sprite", "")))
			var fcf: Dictionary = {}
			var bubble_tint: Color = Color(-1.0, -1.0, -1.0, -1.0) if is_static_only_character(char_prefix) else team_color
			for cand_action: String in [locked_action, "LockedIn", "Faint", "Die"]:
				if cand_action == "":
					continue
				fcf = sdb.get_character_frame(char_prefix, cand_action, locked_frame_idx, false, false, bubble_tint)
				if fcf.is_empty() and locked_frame_idx > 0:
					fcf = sdb.get_character_frame(char_prefix, cand_action, 0, false, false, bubble_tint)
				if not fcf.is_empty():
					break
			if not fcf.is_empty():
				sp_static.texture = fcf.static_texture
				sp_adjust.texture = fcf.adjust_texture
				var ref_tex: Texture2D = fcf.static_texture if fcf.static_texture != null else fcf.adjust_texture
				var fw: float = float(ref_tex.get_width()) if ref_tex != null else 0.0
				var fh: float = float(ref_tex.get_height()) if ref_tex != null else 0.0
				# Exact CA.exe 0x597083..0x5970d7: centered at tile x+20, bottom lifted -5..-6 px
				var locked_pos := Vector2(20.0 + bob_x - 0.85 * (fw * 0.5), bob_y - 0.85 * fh - 6.0)
				sp_static.position = locked_pos
				sp_adjust.position = locked_pos
			else:
				sp_static.texture = null
				sp_adjust.texture = null

		var b_frame: int = 6
		if bubble_state == "live":
			b_frame = 6 + mini(bubble_anim_ticks / 4, 2)
			sp_bubble.modulate = Color(1.0, 1.0, 1.0, 196.0 / 256.0)
		elif bubble_state == "kill":
			b_frame = 3 + mini(bubble_anim_ticks / 4, 2)
			sp_bubble.modulate = Color(1.0, 1.0, 1.0, 196.0 / 256.0)
		else: # "lock"
			if bubble_elapsed_ticks < 4:
				b_frame = 0
			elif bubble_elapsed_ticks < 8:
				b_frame = 1
			elif bubble_elapsed_ticks < 12:
				b_frame = 2
			else:
				b_frame = 6

			var b_alpha_256: float = 128.0
			if bubble_elapsed_ticks > 150:
				b_alpha_256 = minf(110.0 * float(bubble_elapsed_ticks - 150) / 50.0 + 128.0, 256.0)
			sp_bubble.modulate = Color(1.0, 1.0, 1.0, b_alpha_256 / 256.0)

		var bf: Dictionary = sdb.get_frame("Bomb/Bubble00", b_frame)
		if not bf.is_empty():
			sp_bubble.texture = bf.texture
			sp_bubble.position = -bf.offset + Vector2(0.0, bob_y - 5.0)

		name_lbl.position = Vector2(0, -42)
		_hide_cosmetics(true)
		_update_id_deco_visual(sdb)
		if action != "die":
			return

	sp_bubble.visible = false
	sp_static.scale = Vector2.ONE
	sp_adjust.scale = Vector2.ONE

	# Mount / Riding visual
	if mount != null:
		sp_mount.visible = true
		sp_static.visible = true
		sp_adjust.visible = true

		var mount_id: String = str(mount.get("short_name", mount.get("id", "")))
		var is_kart_boost: bool = go_ship != null and go_ship.is_valid() and go_ship.kart_boosting
		var mount_path := _get_mount_sprite_path(mount_id, dir, is_shooting, is_kart_boost)
		var mf_idx: int = 0
		if is_shooting:
			mf_idx = mini((24 - shoot_ticks) / 4, 5)
		elif is_kart_boost:
			mf_idx = mini((CGOShipClass.KART_BOOST_TICKS - go_ship.kart_boost_ticks) / 3, 3)
		elif action == "walk":
			if mount_id.begins_with("Tank") or mount_id.begins_with("Kart"):
				mf_idx = (anim_frame / 3) % 6
			else:
				const PING_PONG := [0, 1, 2, 3, 2, 1]
				mf_idx = PING_PONG[(anim_frame / 3) % 6]

		var mf: Dictionary = sdb.get_frame(mount_path, mf_idx)
		if not mf.is_empty():
			sp_mount.texture = mf.texture
			sp_mount.position = -mf.offset

		var ot_d: int = bomber_dir_to_ot_dir(dir)
		set_bomber_state((STATE_RIDE_BASE + ot_d) if action == "walk" else (STATE_STOP_RIDE_BASE + ot_d), true)
		var r_sf: Dictionary = get_bomber_state_frame()
		var r_act: String = str(r_sf.get("action", "Ride" + str(DIR_NAMES[dir])))
		var rf_idx: int = int(r_sf.get("frame", 0))
		var arc_dy: float = float(get_ship_jump_arc_dy(ship_ride_count)) if ship_ride_count > 0 else 0.0
		var r_hide_body: bool = cosmetics != null and cosmetics.slots.size() >= 13 and (not cosmetics.slots[4].is_empty() or not cosmetics.slots[11].is_empty() or not cosmetics.slots[12].is_empty())
		var r_hide_hat: bool = cosmetics != null and cosmetics.slots.size() >= 13 and (not cosmetics.slots[1].is_empty() or not cosmetics.slots[2].is_empty() or not cosmetics.slots[3].is_empty() or not cosmetics.slots[10].is_empty() or not cosmetics.slots[12].is_empty())
		var r_tint: Color = Color(-1.0, -1.0, -1.0, -1.0) if is_static_only_character(char_prefix) else team_color
		var rcf: Dictionary = sdb.get_character_frame(char_prefix, r_act, rf_idx, r_hide_body, r_hide_hat, r_tint)
		if not rcf.is_empty():
			sp_static.texture = rcf.static_texture
			sp_static.position = -rcf.offset + Vector2(0.0, arc_dy)
			sp_adjust.texture = rcf.adjust_texture
			sp_adjust.position = -rcf.offset + Vector2(0.0, arc_dy)
		else:
			sp_static.texture = null
			sp_adjust.texture = null

		name_lbl.position = Vector2(0, -50)
		name_lbl.visible = _is_player_name_enabled()
		_update_local_indicator_visual(sdb)
		_update_cosmetics_visuals(sdb, cur_state_idx, rf_idx, arc_dy)
		_update_shield_ring_visual(sdb, arc_dy)
		_update_ginseng_fx_visual(sdb, arc_dy)
		_update_afterimage_trail_visual(sdb)
		return

	# Dismounting ship blink visibility (sub_59923A: c = -ship_dismount_ticks)
	if ship_dismount_ticks > 0 and _dismount_ship_sprite_path != "":
		var dismount_c: int = -ship_dismount_ticks
		var ship_vis: bool = is_ship_visible_for_ride_count(dismount_c)
		sp_mount.visible = ship_vis
		if ship_vis:
			var dmf: Dictionary = sdb.get_frame(_dismount_ship_sprite_path, 0)
			if not dmf.is_empty():
				sp_mount.texture = dmf.texture
				sp_mount.position = -dmf.offset
	else:
		sp_mount.visible = false
	name_lbl.position = Vector2(0, -42)
	name_lbl.visible = _is_player_name_enabled()

	# Local player indicator: StartIndicator during countdown, SelfIndicator during match (0x5A700B)
	_update_local_indicator_visual(sdb)

	# Action sprite resolution (on foot) via ObjectTable 90-state player (sub_58DF45)
	sp_static.visible = true
	sp_adjust.visible = true
	var visual_dir: int = (dir ^ 1) if moonwalk_ticks > 0 else dir
	var ot_d: int = bomber_dir_to_ot_dir(visual_dir)
	_resolve_on_foot_state(ot_d)

	var sf: Dictionary = get_bomber_state_frame()
	var sprite_path: String = str(sf.get("sprite", ""))
	var act_name: String = str(sf.get("action", "Walk" + str(DIR_NAMES[visual_dir])))
	var f_idx: int = int(sf.get("frame", 0))

	var dismount_dy: float = float(get_ship_jump_arc_dy(-ship_dismount_ticks)) if ship_dismount_ticks > 0 else 0.0
	if spring_ticks > 0:
		dismount_dy += float(spring_dy)
	if sprite_path != "" and not sprite_path.begins_with("Character/"):
		# Non-character sprites (e.g. StaticChar/Hedgehog-*) are single-layer frames
		var raw_f: Dictionary = sdb.get_frame(sprite_path, f_idx)
		sp_adjust.visible = false
		sp_adjust.texture = null
		if not raw_f.is_empty():
			sp_static.texture = raw_f.texture
			sp_static.position = -raw_f.offset + Vector2(0.0, dismount_dy)
		else:
			sp_static.texture = null
	else:
		var hide_body: bool = cosmetics != null and cosmetics.slots.size() >= 13 and (not cosmetics.slots[4].is_empty() or not cosmetics.slots[11].is_empty() or not cosmetics.slots[12].is_empty())
		var hide_hat: bool = cosmetics != null and cosmetics.slots.size() >= 13 and (not cosmetics.slots[1].is_empty() or not cosmetics.slots[2].is_empty() or not cosmetics.slots[3].is_empty() or not cosmetics.slots[10].is_empty() or not cosmetics.slots[12].is_empty())
		var static_only := is_static_only_character(char_prefix)
		var char_tint: Color = Color(-1.0, -1.0, -1.0, -1.0) if static_only else team_color
		var cf: Dictionary = sdb.get_character_frame(char_prefix, act_name, f_idx, hide_body, hide_hat, char_tint)
		if not cf.is_empty():
			sp_static.texture = cf.static_texture
			sp_static.position = -cf.offset + Vector2(0.0, dismount_dy)
			if static_only:
				sp_adjust.visible = false
				sp_adjust.texture = null
			else:
				sp_adjust.texture = cf.adjust_texture
				sp_adjust.position = -cf.offset + Vector2(0.0, dismount_dy)
		else:
			sp_static.texture = null
			sp_adjust.texture = null
	_update_cosmetics_visuals(sdb, cur_state_idx, f_idx, dismount_dy)
	_update_shield_ring_visual(sdb, dismount_dy)
	_update_ginseng_fx_visual(sdb, dismount_dy)
	_update_afterimage_trail_visual(sdb)

func _hide_afterimage_trail() -> void:
	for sp: Sprite2D in _afterimage_adjust_nodes:
		if is_instance_valid(sp):
			sp.visible = false
	for sp: Sprite2D in _afterimage_static_nodes:
		if is_instance_valid(sp):
			sp.visible = false
	for sp: Sprite2D in _afterimage_nodes:
		if is_instance_valid(sp):
			sp.visible = false
	if is_instance_valid(sp_afterimage_fx):
		sp_afterimage_fx.visible = false

func _step_floor_effect_pool(sdb: Object = null) -> void:
	# Port of sub_5A04A4 -> sub_5A0413 -> sub_4C6AD1 (10-slot MotionBlur/FloorEffect%d_%d pool for style > 100)
	var can_spawn: bool = alive and not in_bubble and not is_ghost and afterimage_style > 100 and is_bomber_visible()
	if can_spawn and position.distance_to(_last_floor_fx_pos) >= 14.0:
		var ot_d: int = bomber_dir_to_ot_dir(dir)
		var tpl_name: String = resolve_floor_effect_template(afterimage_style, ot_d)
		var states: Array = CGameObjectTemplateLibClass.get_states(tpl_name)
		if not states.is_empty():
			var st_i: int = _floor_fx_state_idx % states.size()
			_floor_fx_state_idx = (_floor_fx_state_idx + 1) % states.size()
			var st_dict: Dictionary = states[st_i]
			var sp_name: String = str(st_dict.get("sprite", ""))
			var fr_list: Array = st_dict.get("frames", [])
			var fr_idx: int = int(fr_list[0][0]) if not fr_list.is_empty() else 0
			for i in range(_floor_fx_slots.size()):
				var slot: Dictionary = _floor_fx_slots[i]
				if not bool(slot["active"]):
					var ff: Dictionary = sdb.get_frame(sp_name, fr_idx) if sdb != null else {}
					slot["active"] = true
					slot["pos"] = position
					slot["ticks"] = 12
					slot["max_ticks"] = 12
					slot["offset"] = ff.offset if not ff.is_empty() else Vector2.ZERO
					if not ff.is_empty() and is_instance_valid(_floor_fx_nodes[i]):
						_floor_fx_nodes[i].texture = ff.texture
					_last_floor_fx_pos = position
					break
	for i in range(_floor_fx_slots.size()):
		var slot: Dictionary = _floor_fx_slots[i]
		var f_sp: Sprite2D = _floor_fx_nodes[i]
		if not bool(slot["active"]):
			if is_instance_valid(f_sp):
				f_sp.visible = false
			continue
		var t_left: int = int(slot["ticks"])
		if t_left <= 0:
			slot["active"] = false
			if is_instance_valid(f_sp):
				f_sp.visible = false
			continue
		if is_instance_valid(f_sp) and f_sp.texture != null:
			f_sp.visible = true
			f_sp.position = (Vector2(slot["pos"]) - position) - Vector2(slot["offset"])
			f_sp.modulate = Color(1.0, 1.0, 1.0, float(t_left) / float(maxi(1, int(slot["max_ticks"]))))

func _update_afterimage_trail_visual(sdb: Object = null) -> void:
	# Port of sub_5A2960 -> sub_5A2788 (3..4 ghosts) / sub_5A2839 (10..12 odd ghosts) -> sub_5A2136 (styles 0..22 & >100)
	_step_floor_effect_pool(sdb)
	var trail_len: int = get_afterimage_trail_length(on_special_ground)
	if trail_len <= 0 or afterimage_style > 100 or not alive or in_bubble or is_ghost or not is_bomber_visible() or afterimage_trail.size() != AFTERIMAGE_TRAIL_SIZE:
		_hide_afterimage_trail()
		return
	var base_tex: Texture2D = sp_static.texture if is_instance_valid(sp_static) else null
	if base_tex == null:
		_hide_afterimage_trail()
		return
	var base_off: Vector2 = sp_static.position
	# Skip when bomber is stationary across the trail window (sub_5A2839 @ 0x5a2860..0x5a289b)
	var moved: bool = false
	var start_idx: int = (afterimage_trail_idx - trail_len + AFTERIMAGE_TRAIL_SIZE) % AFTERIMAGE_TRAIL_SIZE
	for step in range(trail_len):
		var idx: int = (start_idx + step + 1) % AFTERIMAGE_TRAIL_SIZE
		if afterimage_trail[idx] != position:
			moved = true
			break
	if not moved:
		_hide_afterimage_trail()
		return
	var cid: int = bomber_attr.char_id if bomber_attr != null else 0
	var eff_style: int = 0 if (cid >= 19 and (afterimage_style == 2 or afterimage_style == 3)) else afterimage_style
	var ot_d: int = bomber_dir_to_ot_dir(dir)
	var blur_frame_idx: int = ot_d + 4 * cid # sub_5A2136 @ 0x5a2488 / 0x5a2584
	var mount_dy: float = -25.0 if (mount != null or (go_ship != null and go_ship.is_valid())) else 0.0
	var rb_adj: Dictionary = sdb.get_frame("MotionBlur/RainbowBlurAdjust", blur_frame_idx) if (eff_style == 2 and sdb != null) else {}
	var rb_sta: Dictionary = sdb.get_frame("MotionBlur/RainbowBlurStatic", blur_frame_idx) if (eff_style == 2 and sdb != null) else {}
	var rb_base: Dictionary = sdb.get_frame("MotionBlur/RainbowBlur", blur_frame_idx) if (eff_style == 2 and sdb != null) else {}
	var st_adj: Dictionary = sdb.get_frame("MotionBlur/StripeBlurAdjust", blur_frame_idx) if (eff_style == 3 and sdb != null) else {}
	var st_sta: Dictionary = sdb.get_frame("MotionBlur/StripeBlurStatic", blur_frame_idx) if (eff_style == 3 and sdb != null) else {}
	var node_i: int = 0
	for step in range(trail_len):
		if node_i >= _afterimage_nodes.size():
			break
		var rem: int = trail_len - 1 - step
		var alpha_i: int = 0
		if afterimage_speed_boost:
			if rem % 2 != 1:
				continue
			alpha_i = AFTERIMAGE_ALPHA_BOOSTED[clampi(rem, 0, AFTERIMAGE_ALPHA_BOOSTED.size() - 1)]
		else:
			alpha_i = AFTERIMAGE_ALPHA_NORMAL[clampi(rem, 0, AFTERIMAGE_ALPHA_NORMAL.size() - 1)]
		if alpha_i <= 0:
			continue
		var idx: int = (start_idx + step + 1) % AFTERIMAGE_TRAIL_SIZE
		var rel_pos: Vector2 = afterimage_trail[idx] - position
		var a_f: float = float(alpha_i) / 255.0
		var a_sp: Sprite2D = _afterimage_adjust_nodes[node_i]
		var s_sp: Sprite2D = _afterimage_static_nodes[node_i]
		var g_sp: Sprite2D = _afterimage_nodes[node_i]
		if eff_style == 2 and not rb_base.is_empty():
			# 3-layer RainbowBlur (0x5a2510..0x5a254a): Adjust (team) + Static + RainbowBlur (8-color palette)
			var rb_col: Color = AFTERIMAGE_RAINBOW_PALETTE[(node_i + int(move_tick_counter / 4)) % AFTERIMAGE_RAINBOW_PALETTE.size()]
			if not rb_adj.is_empty():
				a_sp.visible = true
				a_sp.texture = rb_adj.texture
				a_sp.position = rel_pos - rb_adj.offset + Vector2(0.0, mount_dy)
				a_sp.modulate = Color(team_color.r, team_color.g, team_color.b, a_f)
			else:
				a_sp.visible = false
			if not rb_sta.is_empty():
				s_sp.visible = true
				s_sp.texture = rb_sta.texture
				s_sp.position = rel_pos - rb_sta.offset + Vector2(0.0, mount_dy)
				s_sp.modulate = Color(1.0, 1.0, 1.0, a_f)
			else:
				s_sp.visible = false
			g_sp.visible = true
			g_sp.texture = rb_base.texture
			g_sp.position = rel_pos - rb_base.offset + Vector2(0.0, mount_dy)
			g_sp.modulate = Color(rb_col.r, rb_col.g, rb_col.b, a_f)
		elif eff_style == 3 and (not st_adj.is_empty() or not st_sta.is_empty()):
			# 2-layer StripeBlur (0x5a2605..0x5a2616): StripeBlurAdjust + StripeBlurStatic tinted by 6-level gray palette
			var st_col: Color = AFTERIMAGE_STRIPE_PALETTE[(node_i + int(move_tick_counter / 2)) % AFTERIMAGE_STRIPE_PALETTE.size()]
			if not st_adj.is_empty():
				a_sp.visible = true
				a_sp.texture = st_adj.texture
				a_sp.position = rel_pos - st_adj.offset + Vector2(0.0, mount_dy)
				a_sp.modulate = Color(st_col.r, st_col.g, st_col.b, a_f)
			else:
				a_sp.visible = false
			if not st_sta.is_empty():
				s_sp.visible = true
				s_sp.texture = st_sta.texture
				s_sp.position = rel_pos - st_sta.offset + Vector2(0.0, mount_dy)
				s_sp.modulate = Color(st_col.r, st_col.g, st_col.b, a_f)
			else:
				s_sp.visible = false
			g_sp.visible = false
		else:
			a_sp.visible = false
			s_sp.visible = false
			g_sp.visible = true
			g_sp.texture = base_tex
			g_sp.position = rel_pos + base_off
			var tint: Color = Color.WHITE
			if eff_style == 2:
				tint = AFTERIMAGE_RAINBOW_PALETTE[(node_i + int(move_tick_counter / 4)) % AFTERIMAGE_RAINBOW_PALETTE.size()]
			elif eff_style == 3:
				tint = AFTERIMAGE_STRIPE_PALETTE[(node_i + int(move_tick_counter / 2)) % AFTERIMAGE_STRIPE_PALETTE.size()]
			g_sp.modulate = Color(tint.r, tint.g, tint.b, a_f)
		node_i += 1
	for k in range(node_i, _afterimage_nodes.size()):
		_afterimage_adjust_nodes[k].visible = false
		_afterimage_static_nodes[k].visible = false
		_afterimage_nodes[k].visible = false
	# Directional MotionBlur/<Name>Blur00..11 sprite overlay for styles 4..22 (0x5A2136 @ 0x5a2647..0x5a275d)
	if is_instance_valid(sp_afterimage_fx):
		var eff_spd: int = get_effective_speed(on_special_ground)
		var fx_tpl: String = resolve_afterimage_fx_template(eff_style, ot_d, eff_spd, afterimage_speed_boost)
		if fx_tpl != "" and sdb != null:
			var states: Array = CGameObjectTemplateLibClass.get_states(fx_tpl)
			if not states.is_empty():
				var st0: Dictionary = states[0]
				var fx_sprite: String = str(st0.get("sprite", ""))
				var fx_frames: Array = st0.get("frames", [])
				var fx_fi: int = int(fx_frames[move_tick_counter % fx_frames.size()][0]) if not fx_frames.is_empty() else 0
				var ff: Dictionary = sdb.get_frame(fx_sprite, fx_fi)
				if not ff.is_empty():
					sp_afterimage_fx.visible = true
					sp_afterimage_fx.texture = ff.texture
					sp_afterimage_fx.position = Vector2(float(AFTERIMAGE_FX_OFFSET_X[ot_d]), float(AFTERIMAGE_FX_OFFSET_Y[ot_d]) + mount_dy) - ff.offset
					return
		sp_afterimage_fx.visible = false

func _update_ginseng_fx_visual(sdb: Object, dy_offset: float = 0.0) -> void:
	# Exact CA.exe sub_5A700B @ 0x5A787B..0x5A78DF: Item/GinsengEffectStart|On|Off, y-25 on mount
	if not is_instance_valid(sp_ginseng_fx):
		return
	var gi: Dictionary = get_ginseng_sprite_info()
	if gi.is_empty() or not alive or in_bubble or is_ghost or sdb == null:
		sp_ginseng_fx.visible = false
		return
	var sf: Dictionary = sdb.get_frame(str(gi["sprite"]), int(gi["frame"]))
	if sf.is_empty():
		sf = sdb.get_frame(str(gi["sprite"]), 0)
	if sf.is_empty():
		sp_ginseng_fx.visible = false
		return
	sp_ginseng_fx.visible = true
	sp_ginseng_fx.texture = sf.texture
	var mount_dy: float = -25.0 if mount != null else 0.0
	sp_ginseng_fx.position = -sf.offset + Vector2(0.0, dy_offset + mount_dy)

func _update_shield_ring_visual(sdb: Object, dy_offset: float = 0.0) -> void:
	# Exact CA.exe sub_5A700B @ 0x5A7919..0x5A7AF6: Item/ShieldOn|ShieldFlash|TeamShieldOn|TeamShieldFlash, alpha 191, y-25 on mount
	if not is_instance_valid(sp_shield_ring):
		return
	if shield_ticks <= 0 or not alive or in_bubble or sdb == null:
		sp_shield_ring.visible = false
		return
	var sp_name: String = get_shield_sprite_name()
	var fr: int = get_shield_pingpong_frame()
	var sf: Dictionary = sdb.get_frame(sp_name, fr)
	if sf.is_empty():
		sf = sdb.get_frame(sp_name, 0)
	if sf.is_empty():
		sp_shield_ring.visible = false
		return
	sp_shield_ring.visible = true
	sp_shield_ring.texture = sf.texture
	var mount_dy: float = -25.0 if mount != null else 0.0
	sp_shield_ring.position = -sf.offset + Vector2(0.0, dy_offset + mount_dy)

func _hide_cosmetics(keep_id_deco: bool = false) -> void:
	if is_instance_valid(sp_char_deco):
		sp_char_deco.visible = false
	for sp: Sprite2D in _deco_adjust_nodes:
		if is_instance_valid(sp):
			sp.visible = false
	for sp: Sprite2D in _deco_static_nodes:
		if is_instance_valid(sp):
			sp.visible = false
	if not keep_id_deco and is_instance_valid(sp_id_deco):
		sp_id_deco.visible = false

func _update_id_deco_visual(sdb: Object) -> void:
	if not is_instance_valid(sp_id_deco):
		return
	var id_path: String = cosmetics.id_deco if cosmetics.id_deco != "" else equipped_id_deco
	var show_name: bool = is_instance_valid(name_lbl) and name_lbl.visible
	if id_path == "" or (not show_name and not ui_preview_mode):
		sp_id_deco.visible = false
		return
	var norm_id: String = id_path if id_path.begins_with("IDDeco/") else "IDDeco/" + id_path
	var id_cnt: int = maxi(1, int(sdb.get_frame_count(norm_id)))
	var id_frame: int = (cosmetic_anim_ticks / 3) % id_cnt
	var f: Dictionary = sdb.get_frame(norm_id, id_frame)
	if f.is_empty():
		f = sdb.get_frame(norm_id, 0)
	if f.is_empty():
		sp_id_deco.visible = false
		return
	sp_id_deco.visible = true
	sp_id_deco.texture = f.texture
	var id_y: float = -54.0 if ui_preview_mode else (-76.0 if mount == null else -84.0)
	sp_id_deco.position = Vector2(20.0, id_y)
	if is_instance_valid(name_lbl):
		name_lbl.position = Vector2(0.0, id_y - name_lbl.size.y * 0.5)

func _update_cosmetics_visuals(sdb: Object, state_idx: int, base_frame_idx: int, dy_offset: float) -> void:
	_update_id_deco_visual(sdb)
	# CharDeco overlay (hidden in bubble, ghost, dead, or hedgehog transform)
	if is_instance_valid(sp_char_deco):
		var cd_path: String = cosmetics.char_deco if cosmetics.char_deco != "" else equipped_char_deco
		if cd_path == "" or not alive or in_bubble or is_ghost or is_hedgehog_state(state_idx):
			sp_char_deco.visible = false
		else:
			var norm_cd: String = cd_path if cd_path.begins_with("CharDeco/") else "CharDeco/" + cd_path
			var cd_dir_path: String = "%s%s" % [norm_cd, DIR_NAMES[clampi(dir, 0, 3)]]
			var cd_cnt: int = int(sdb.get_frame_count(cd_dir_path))
			if cd_cnt <= 0:
				cd_dir_path = norm_cd
				cd_cnt = maxi(1, int(sdb.get_frame_count(cd_dir_path)))
			var cd_frame: int = (cosmetic_anim_ticks / 3) % maxi(1, cd_cnt)
			var cf: Dictionary = sdb.get_frame(cd_dir_path, cd_frame)
			if cf.is_empty():
				cf = sdb.get_frame(cd_dir_path, 0)
			if not cf.is_empty():
				sp_char_deco.visible = true
				sp_char_deco.texture = cf.texture
				sp_char_deco.position = -cf.offset + Vector2(0.0, dy_offset)
			else:
				sp_char_deco.visible = false

	# 13-slot AvatarDeco (0x5C9741 / 0x8D5463: exact 90-state -> 44-frame lookup)
	var mapping: Dictionary = CGOBomberCosmeticsClass.resolve_avatar_deco_frame(state_idx, base_frame_idx)
	if mapping.is_empty() or not cosmetics.has_any_avatar_deco():
		for sp: Sprite2D in _deco_adjust_nodes:
			if is_instance_valid(sp): sp.visible = false
		for sp: Sprite2D in _deco_static_nodes:
			if is_instance_valid(sp): sp.visible = false
		return

	var sheet_idx: int = int(mapping["sheet_idx"])
	var deco_frame: int = int(mapping["frame_idx"])
	var active: Array[String] = cosmetics.get_active_slots()
	while _deco_adjust_nodes.size() < active.size():
		var a_sp := Sprite2D.new()
		a_sp.centered = false
		_deco_layer.add_child(a_sp)
		_deco_adjust_nodes.append(a_sp)
		var s_sp := Sprite2D.new()
		s_sp.centered = false
		_deco_layer.add_child(s_sp)
		_deco_static_nodes.append(s_sp)

	for i in range(_deco_adjust_nodes.size()):
		var a_sp: Sprite2D = _deco_adjust_nodes[i]
		var s_sp: Sprite2D = _deco_static_nodes[i]
		if i >= active.size():
			a_sp.visible = false
			s_sp.visible = false
			continue
		var df: Dictionary = sdb.get_avatar_deco_frame(active[i], sheet_idx, deco_frame)
		if df.is_empty():
			a_sp.visible = false
			s_sp.visible = false
			continue
		if df.get("adjust_texture") != null:
			a_sp.visible = true
			a_sp.texture = df["adjust_texture"]
			a_sp.modulate = team_color
			a_sp.z_index = -1 if active[i].contains("_50_") else 0
			a_sp.position = -Vector2(df["adjust_offset"]) + Vector2(0.0, dy_offset)
		else:
			a_sp.visible = false
		if df.get("static_texture") != null:
			s_sp.visible = true
			s_sp.texture = df["static_texture"]
			s_sp.z_index = -1 if active[i].contains("_50_") else 0
			s_sp.position = -Vector2(df["static_offset"]) + Vector2(0.0, dy_offset)
		else:
			s_sp.visible = false

func _resolve_on_foot_state(ot_d: int) -> void:
	match action:
		"die":
			set_bomber_state(STATE_DIE, false)
		"throw":
			set_bomber_state(STATE_THROW_BASE + ot_d, false)
		"drill":
			set_bomber_state(STATE_DRILL_BASE + ot_d, false)
		"release":
			set_bomber_state(STATE_RELEASE, false)
		"spring":
			set_bomber_state(STATE_SLIDE_JUMP_HOLD_BASE + ot_d, true)
		"slide_jump":
			set_bomber_state(STATE_SLIDE_JUMP_BASE + ot_d, true)
		"slide_ride":
			set_bomber_state(STATE_SLIDE_RIDE_BASE + ot_d, true)
		"ghost_in":
			set_bomber_state(STATE_GHOST_IN, false)
		"ghost_walk":
			set_bomber_state(STATE_GHOST_WALK_BASE + ot_d, true)
		"ghost_stop":
			set_bomber_state(STATE_GHOST_STOP_BASE + ot_d, true)
		"ghost_out":
			set_bomber_state(STATE_GHOST_OUT, false)
		"snow_throw":
			set_bomber_state(STATE_SNOW_THROW_BASE + ot_d, false)
		"snow_hit":
			set_bomber_state(STATE_SNOW_HIT, false)
		"snow_dying":
			set_bomber_state(STATE_SNOW_DYING, false)
		"snow_spin":
			set_bomber_state(STATE_SNOW_SPIN_BASE + ot_d, true)
		"hurrah":
			set_bomber_state(STATE_HURRAH, true)
		"start":
			set_bomber_state(STATE_START, false)
		"blink":
			set_bomber_state(STATE_BLINK, false)
		"stop_ride":
			set_bomber_state(STATE_STOP_RIDE_BASE + ot_d, true)
		"walk":
			set_bomber_state(STATE_WALK_BASE + ot_d, true)
		_: # idle
			set_bomber_state(STATE_STOP_BASE + ot_d, true)

func _exit_tree() -> void:
	_sync_mount_move_sfx(false)

func _sync_mount_move_sfx(is_moving: bool) -> void:
	var ml: MainLoop = Engine.get_main_loop()
	if not (ml is SceneTree) or not (ml as SceneTree).root.has_node("AudioManager"):
		return
	var am: Node = (ml as SceneTree).root.get_node("AudioManager")
	var key := "mount_%d" % player_id
	if is_moving and alive and not in_bubble and mount != null:
		if m_fAbTank:
			am.call("play_loop_sfx", key, "Itm_TankMove")
			return
		if bool(mount.get("is_kart", false)):
			am.call("play_loop_sfx", key, "Itm_KartMove")
			return
	am.call("stop_loop_sfx", key)

static func _play_sfx_id(sfx_id: int) -> void:
	if sfx_id < 0:
		return
	var ml: MainLoop = Engine.get_main_loop()
	if ml is SceneTree and (ml as SceneTree).root.has_node("AudioManager"):
		(ml as SceneTree).root.get_node("AudioManager").call("play_sfx_id", sfx_id)

static func _play_audio(sfx_name: String) -> void:
	var mapped := sfx_name
	match sfx_name:
		"Wave/LockedIn":
			mapped = "Cha_LockedIn"
		"Wave/Release":
			mapped = "Cha_Release"
		"Wave/Die":
			mapped = "Cha_Die"
		"Wave/BombIgnite":
			mapped = "Cha_BombIgnite"
		"Wave/BombExplode":
			mapped = "Cha_BombExplode"
	var ml: MainLoop = Engine.get_main_loop()
	if ml is SceneTree and (ml as SceneTree).root.has_node("AudioManager"):
		(ml as SceneTree).root.get_node("AudioManager").call("play_sfx", mapped)

# --- Skill Table Casting (CSkillTableMan 0x9C7188 / 0x9C7E66 / 0x9C4419 / 0x9C4399) ---
var active_skill_type: int = -1
var skill_level: int = 1
var skill_cooldown_ms: int = 0

func step_skill_cooldown(delta_ms: int) -> void:
	if skill_cooldown_ms > 0:
		skill_cooldown_ms = maxi(0, skill_cooldown_ms - maxi(0, delta_ms))

func try_cast_skill(skill_table: RefCounted, skill_type: int = -1) -> Dictionary:
	if not alive or in_bubble or skill_table == null or skill_cooldown_ms > 0:
		return {"ok": false}
	var skills_dict: Dictionary = skill_table.get("skills")
	if skills_dict.is_empty():
		return {"ok": false}
	var stype: int = skill_type if skill_type >= 0 else active_skill_type
	if stype < 0 or not skills_dict.has(stype):
		stype = int(skills_dict.keys()[0])
	var rank: int = int(skill_table.call("get_skill_rank_for_level", stype, skill_level))
	if rank < 1:
		return {"ok": false}
	var s_entry: Dictionary = skills_dict[stype]
	var props: Array = s_entry.get("props", [])
	var vals := {"len": 1, "damage": 1, "power": 1, "cooltime": 1000, "distance": 3, "shape": 0}
	for i in range(props.size()):
		var pname: String = String(props[i].get("name", "")).to_lower()
		var pv: Dictionary = skill_table.call("get_property_value", stype, i, rank)
		if bool(pv.get("ok", false)):
			vals[pname] = int(pv.get("value", 0))
	skill_cooldown_ms = maxi(100, int(vals["cooltime"]))
	return {
		"ok": true,
		"skill_type": stype,
		"name": String(s_entry.get("name", "")),
		"rank": rank,
		"len": int(vals["len"]),
		"damage": int(vals["damage"]),
		"power": int(vals["power"]),
		"cooltime_ms": int(vals["cooltime"]),
		"distance": int(vals["distance"]),
		"shape": int(vals["shape"]),
	}

# Season 2 (CGOMonSeason2Bomber sub_7D737F -> sub_7D7113: HP - 1, 80t invuln, knockback) & RPG (sub_7AF8E3: HP - mon.damage)
var mode_hp: int = 0
var mode_max_hp: int = 0

func init_mode_hp(p_max_hp: int) -> void:
	mode_max_hp = maxi(0, p_max_hp)
	mode_hp = mode_max_hp

func apply_monster_hp_damage(amount: int, invuln_ticks: int = 80, knockback_dx: float = 0.0, is_blocked_cb: Callable = Callable(), cols: int = 15) -> bool:
	if not alive or rescue_invuln_ticks > 0:
		return false
	if mode_max_hp <= 0:
		pop_kill()
		return true
	mode_hp = maxi(0, mode_hp - maxi(1, amount))
	rescue_invuln_ticks = maxi(1, invuln_ticks)
	if mode_hp > 0 and knockback_dx != 0.0:
		# CA.exe sub_7D5A1B (0x7d5a4a..0x7d5bec): ±30px clamped to [0, (cols-1)*40], stops at tile edge if blocked
		var cur_local_x: float = position.x - map_origin.x
		var max_x: float = float(maxi(0, cols - 1) * CELL_SIZE)
		var target_local_x: float = clampf(cur_local_x + knockback_dx, 0.0, max_x)
		var dest_col: int = clampi(int(floor((target_local_x + (39.0 if knockback_dx > 0.0 else 0.0)) / float(CELL_SIZE))), 0, maxi(0, cols - 1))
		if is_blocked_cb.is_valid() and is_blocked_cb.call(dest_col, cell.y):
			target_local_x = float(cell.x * CELL_SIZE)
		position.x = map_origin.x + clampf(target_local_x, 0.0, max_x)
		var new_col: int = clampi(int(round((position.x - map_origin.x) / float(CELL_SIZE))), 0, maxi(0, cols - 1))
		if new_col != cell.x:
			cell.x = new_col
	if mode_hp <= 0:
		pop_kill()
	return true
