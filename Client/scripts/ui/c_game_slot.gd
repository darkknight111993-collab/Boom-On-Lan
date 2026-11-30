class_name CGameSlot
extends Control
## CGameSlot / CIDSlot (CA.exe 0xE34520 / 0xE3458C, vtable 0xC488FC, 4232 B).
## Shared avatar slot widget reused across CPrepareStage, AIBattle, Shop, and MyInfo.
## Every child layer is positioned relative to the slot origin (slot_x, slot_y) per 0x64FFFE.

const SLOT_WIDTH := 98
const SLOT_HEIGHT := 140

const OFFSET_BG := Vector2(0, 0)              # this + 12 (0x65001F)
const OFFSET_DEFAULT_FLAG := Vector2(57, 46)  # PRE_Img frame 10 (0x65053B)
const OFFSET_CHAR_BASE := Vector2(12, 94)     # this + 1692 foot anchor (0x650032)
const OFFSET_CHAR_SOLO_DELTA := Vector2(17, -9)  # 0x64FC4C..0x64FC58
const OFFSET_OVERLAY := Vector2(72, 60)       # this + 1892 (0x650043)
const OFFSET_PET := Vector2(-8, 95)           # this[1047] (0x6500B2 / 0x650A6A)
const OFFSET_NICK_RECT := Rect2(6, 107, 86, 18)  # 0x6CEEE5 (centered in 86px)
const OFFSET_BADGE := Vector2(2, 122)         # PRE_Img 0/1/2/3 (0x6C2E81)
const OFFSET_BADGE_RPG := Vector2(2, 151)     # RPG_PRE_Img (0x6CF1E5)

# Sprite top-left offsets relative to (slot_x, slot_y) for Character/*-Start_ALayer* (52x55) & Shadow
const OFFSET_CHAR_SPRITE_SOLO := Vector2(21, 22)
const OFFSET_SHADOW_SOLO := Vector2(33, 73)

var slot_origin: Vector2 = Vector2.ZERO
var is_2p_or_deco: bool = false
var is_rpg_mode: bool = false

var _bg_rect: TextureRect = null
var _shadow_rect: TextureRect = null
var _char_adjust_rect: TextureRect = null
var _char_static_rect: TextureRect = null
var _badge_rect: TextureRect = null
var _nick_out_label: Label = null
var _nick_label: Label = null

## Exact waiting-room slot grid positions from CPrepareStage::ctor (0x6CF82B -> dword_EA4E48).
static func get_prepare_slot_positions(component_id: int, is_special_3slot: bool = false) -> Array[Vector2]:
	var out: Array[Vector2] = []
	if is_special_3slot:
		for c in range(3):
			out.append(Vector2(54 + c * 132, 113))
		return out
	if component_id == 14 or component_id == 19:
		for c in range(4):
			out.append(Vector2(27 + c * 106, 113))
		return out
	if component_id == 17:
		# RPG (0x6D006A..0x6D00C3) + SetPos (+46, +10) @ 0x6CC4C2
		for c in range(4):
			out.append(Vector2(39 + c * 189 + 46, 116 + 10))
		return out
	# Default 8-slot PvP (0x6CFECB..0x6CFE9F): Row 0 y=94, Row 1 y=239 (step +145)
	for r in range(2):
		var ry: int = 94 if r == 0 else 239
		for c in range(4):
			out.append(Vector2(27 + c * 106, ry))
	return out

## Exact 1P character foot anchor offset from CGameSlot::SetPos (0x64FFFE) + GetCharacterPos (0x64FC0B).
static func get_character_foot_offset(p_is_2p_or_deco: bool) -> Vector2:
	return OFFSET_CHAR_BASE if p_is_2p_or_deco else (OFFSET_CHAR_BASE + OFFSET_CHAR_SOLO_DELTA)

static func get_badge_offset(p_is_rpg: bool = false) -> Vector2:
	return OFFSET_BADGE_RPG if p_is_rpg else OFFSET_BADGE

static func get_nick_rect_offset() -> Rect2:
	return OFFSET_NICK_RECT

static func get_pet_offset() -> Vector2:
	return OFFSET_PET

static func get_overlay_offset() -> Vector2:
	return OFFSET_OVERLAY

static func get_default_flag_offset() -> Vector2:
	return OFFSET_DEFAULT_FLAG

## Aligns existing flat Slot{i}* nodes (from prepare.json) to exact CGameSlot relative offsets.
static func align_prepare_slot_nodes(parent: Node, slot_i: int, origin: Vector2, p_is_rpg: bool, p_is_2p: bool) -> void:
	var nick_r := get_nick_rect_offset()
	var nick := parent.get_node_or_null("Slot%dNick" % slot_i) as Label
	var nick_out := parent.get_node_or_null("Slot%dNickOut" % slot_i) as Label
	if nick:
		nick.position = origin + nick_r.position
		nick.size = nick_r.size
		nick.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if nick_out:
		nick_out.position = origin + nick_r.position
		nick_out.size = nick_r.size
		nick_out.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if nick:
			nick_out.text = nick.text
			nick_out.visible = nick.visible

	var badge_off := get_badge_offset(p_is_rpg)
	var badge := parent.get_node_or_null("Slot%dBadge" % slot_i) as Control
	if badge:
		badge.position = origin + badge_off

	var toggle_btn := parent.get_node_or_null("Slot%dToggleSprite" % slot_i) as Control
	if toggle_btn:
		toggle_btn.position = origin + OFFSET_BG

	var shift_x: float = -OFFSET_CHAR_SOLO_DELTA.x if (p_is_2p and slot_i == 0) else 0.0
	var char_pos := origin + OFFSET_CHAR_SPRITE_SOLO + Vector2(shift_x, 0.0)
	var shad_pos := origin + OFFSET_SHADOW_SOLO + Vector2(shift_x, 0.0)
	var c_adj := parent.get_node_or_null("Slot%dCharAdjust" % slot_i) as Control
	if c_adj:
		c_adj.position = char_pos
	var c_stat := parent.get_node_or_null("Slot%dCharStatic" % slot_i) as Control
	if c_stat:
		c_stat.position = char_pos
	var shad := parent.get_node_or_null("Slot%dShadow" % slot_i) as Control
	if shad:
		shad.position = shad_pos

func _ready() -> void:
	size = Vector2(SLOT_WIDTH, SLOT_HEIGHT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ensure_children()

func _ensure_children() -> void:
	if _bg_rect != null:
		return
	_bg_rect = TextureRect.new()
	_bg_rect.position = OFFSET_BG
	_bg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg_rect)

	_shadow_rect = TextureRect.new()
	_shadow_rect.position = OFFSET_SHADOW_SOLO
	_shadow_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_shadow_rect)

	_char_adjust_rect = TextureRect.new()
	_char_adjust_rect.position = OFFSET_CHAR_SPRITE_SOLO
	_char_adjust_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_char_adjust_rect)

	_char_static_rect = TextureRect.new()
	_char_static_rect.position = OFFSET_CHAR_SPRITE_SOLO
	_char_static_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_char_static_rect)

	_badge_rect = TextureRect.new()
	_badge_rect.position = get_badge_offset(is_rpg_mode)
	_badge_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_badge_rect)

	var font_out: Font = load("res://fonts/cxuni_outline.fnt")
	_nick_out_label = Label.new()
	_nick_out_label.position = OFFSET_NICK_RECT.position
	_nick_out_label.size = OFFSET_NICK_RECT.size
	_nick_out_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if font_out:
		_nick_out_label.add_theme_font_override("font", font_out)
	_nick_out_label.add_theme_font_size_override("font_size", 12)
	_nick_out_label.add_theme_color_override("font_color", Color.BLACK)
	_nick_out_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_nick_out_label)

	_nick_label = Label.new()
	_nick_label.position = OFFSET_NICK_RECT.position
	_nick_label.size = OFFSET_NICK_RECT.size
	_nick_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_nick_label.add_theme_font_size_override("font_size", 12)
	_nick_label.add_theme_color_override("font_color", Color.WHITE)
	_nick_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_nick_label)

func set_slot_pos(pos: Vector2) -> void:
	slot_origin = pos
	position = pos

func set_nickname(nick: String) -> void:
	_ensure_children()
	_nick_label.text = nick
	_nick_out_label.text = nick

func set_status_badge(frame_idx: int) -> void:
	_ensure_children()
	_badge_rect.position = get_badge_offset(is_rpg_mode)
	var sdb := get_node_or_null("/root/SpriteDB")
	if sdb == null or frame_idx < 0:
		_badge_rect.visible = false
		return
	var spr := "RPG/RPG_PRE_Img" if is_rpg_mode else "Prepare/PRE_Img"
	var f: Dictionary = sdb.call("get_frame", spr, frame_idx)
	_badge_rect.visible = not f.is_empty()
	if not f.is_empty():
		_badge_rect.texture = f.texture

## Attaches a live CGOShopBomber / CGODisplayBomber into this slot and hides static sprite layers.
func attach_live_bomber(bomber: Node2D) -> Vector2:
	_ensure_children()
	_shadow_rect.visible = false
	_char_adjust_rect.visible = false
	_char_static_rect.visible = false
	add_child(bomber)
	return get_character_foot_offset(is_2p_or_deco)
