extends CanvasLayer
## CCursor (CA.exe 0xE5F27C, vtable 0xC99E98, singleton dword_E60FC4).
## Renders Boom Online's custom Etc/Cursor and Etc/Cursor_Img_Resize sprites
## with 1000 ms in-game auto-hide (suspended while modal dialogs are open).

const NORMAL_SPRITE := "Etc/Cursor"
const RESIZE_SPRITE := "Etc/Cursor_Img_Resize"
const AUTO_HIDE_MS := 1000

# Resize cursor type (1..4) -> Etc/Cursor_Img_Resize frame index (sub_A81689)
const RESIZE_FRAME_MAP := {
	1: 0,
	2: 3,
	3: 1,
	4: 2,
}

var cursor_visible: bool = true      # this[8] (0xA8177E)
var cursor_type: int = 0             # this[9] (0=normal, 1..4=resize)
var cursor_action: int = 0           # this[10] (0=idle, 1=pressed)
var current_frame: int = 1           # this[11] (default 1 @ 0xA81787)
var auto_hide_in_game: bool = false  # this[7] (0xA816EE)

var _last_move_ms: int = 0           # this[6] (0xA81799)
var _modal_suspend_count: int = 0    # CDialog::DoModal (0xA707F2)
var _last_mouse_pos: Vector2 = Vector2(-1.0, -1.0)
var _sprite: Sprite2D = null

## Pure frame resolver matching CCursor::SetAction (sub_A81689).
static func resolve_frame(c_type: int, action: int) -> int:
	if c_type == 0:
		return 0 if action == 1 else 1
	return int(RESIZE_FRAME_MAP.get(c_type, 1))

## Pure sprite path resolver matching CCursor::SetType (sub_A816FF).
static func resolve_sprite_path(c_type: int) -> String:
	return RESIZE_SPRITE if (c_type >= 1 and c_type <= 4) else NORMAL_SPRITE

## Pure visibility check matching CCursor::Render (sub_A8180A @ 0xA8188A).
static func should_show_cursor(is_vis: bool, auto_hide: bool, idle_ms: int, modal_suspended: bool = false) -> bool:
	if not is_vis:
		return false
	if auto_hide and not modal_suspended and idle_ms >= AUTO_HIDE_MS:
		return false
	return true

func _ready() -> void:
	layer = 128
	process_mode = Node.PROCESS_MODE_ALWAYS
	_last_move_ms = Time.get_ticks_msec()

	_sprite = Sprite2D.new()
	_sprite.name = "CursorSprite"
	_sprite.centered = false  # Etc/Cursor hotspot = (0, 0)
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_sprite)
	_apply_sprite_frame()

	if DisplayServer.get_name() != "headless":
		Input.set_mouse_mode(Input.MOUSE_MODE_HIDDEN)

func _exit_tree() -> void:
	if DisplayServer.get_name() != "headless":
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

func set_cursor_visible(vis: bool) -> void:
	cursor_visible = vis
	_update_visibility(Time.get_ticks_msec())

func set_auto_hide(enabled: bool) -> void:
	auto_hide_in_game = enabled
	_last_move_ms = Time.get_ticks_msec()
	_update_visibility(_last_move_ms)

func push_modal_suspend() -> void:
	_modal_suspend_count += 1
	_update_visibility(Time.get_ticks_msec())

func pop_modal_suspend() -> void:
	_modal_suspend_count = maxi(0, _modal_suspend_count - 1)
	_last_move_ms = Time.get_ticks_msec()
	_update_visibility(_last_move_ms)

func set_cursor_type(c_type: int) -> void:
	if cursor_type == c_type:
		return
	cursor_type = c_type
	set_action(cursor_action)

func set_action(action: int) -> void:
	cursor_action = action
	current_frame = resolve_frame(cursor_type, cursor_action)
	_apply_sprite_frame()

func _apply_sprite_frame() -> void:
	if _sprite == null:
		return
	var sdb := get_node_or_null("/root/SpriteDB")
	if sdb == null:
		return
	var f: Dictionary = sdb.call("get_frame", resolve_sprite_path(cursor_type), current_frame)
	if not f.is_empty():
		_sprite.texture = f.texture
		_sprite.offset = f.offset

func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			# Exact 0xA78ABE: WM_LBUTTONDOWN -> action 1 (frame 0), WM_LBUTTONUP -> action 0 (frame 1)
			set_action(1 if mb.pressed else 0)
			_last_move_ms = Time.get_ticks_msec()
	elif event is InputEventMouseMotion:
		_last_move_ms = Time.get_ticks_msec()

func _process(_delta: float) -> void:
	if _sprite == null:
		return
	var vp := get_viewport()
	if vp == null:
		return
	var mpos := vp.get_mouse_position()
	if mpos != _last_mouse_pos:
		_last_mouse_pos = mpos
		_last_move_ms = Time.get_ticks_msec()
	_sprite.position = mpos.floor()
	_update_visibility(Time.get_ticks_msec())

func _update_visibility(now_ms: int) -> void:
	if _sprite == null:
		return
	_sprite.visible = should_show_cursor(
		cursor_visible,
		auto_hide_in_game,
		now_ms - _last_move_ms,
		_modal_suspend_count > 0
	)
