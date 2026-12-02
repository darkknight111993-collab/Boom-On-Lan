extends Control

## CShopStageNew controller (CA.exe .?AVCShopStageNew@@ @ 0xe44fb0).
## Layout parity from 0x7F59A0, 0x7F66C4, 0x7FEC22, 0x7FA44E, 0x7FB041, 0x804C7E, 0x806B85, 0x6354E5, 0x4ECCB9.

const ScreenBuilder = preload("res://scripts/screen_builder.gd")
const DialogManagerScript = preload("res://scripts/dialog_manager.gd")
const CGOShopBomberClass = preload("res://scripts/objects/cgo_shop_bomber.gd")
const CGameSlotClass = preload("res://scripts/ui/c_game_slot.gd")

const FONT_REG: Font = preload("res://fonts/cxuni.fnt")
const FONT_OUT: Font = preload("res://fonts/cxuni_outline.fnt")

# Exact 10-card item grid coordinates from 0xE44D60 (2 cols x 5 rows)
const GRID_COLS: Array[int] = [27, 256]
const GRID_ROWS: Array[int] = [124, 204, 284, 364, 444]
const PAGE_SIZE: int = 10

const TAB_ORDER: Array[String] = ["special", "item", "set", "char", "slot"]
const TAB_NODE_IDS: Array[String] = ["tab_special", "tab_item", "tab_set", "tab_char", "tab_slot"]
const TAB_SPRITES: Array[String] = [
	"Shop/S_TabSpecial",
	"Shop/S_TabItem",
	"Shop/S_TabSet",
	"Shop/S_TabChar",
	"Shop/S_TabSlot",
]

const S_MAIN_TOP_X: Array[int] = [33, 108, 183, 258, 333, 408]
const S_MAIN_BOT_X: Array[int] = [25, 139, 253, 367]

# Sub-tabs per main tab (origin (18, 83) per 0x7F59A0 + 0xE44C64)
const SUB_TABS: Dictionary = {
	"special": [
		{"id": "main", "label": "Nổi bật"},
		{"id": "all", "label": "Tất cả"},
		{"id": "hot", "label": "Bán chạy"},
		{"id": "new", "label": "Hàng mới"},
		{"id": "event", "label": "Sự kiện"},
	],
	"item": [
		{"id": "all", "label": "Tất cả"},
		{"id": "bomb", "label": "Bóng"},
		{"id": "hat", "label": "Nón/Tóc"},
		{"id": "face", "label": "Mặt/Kính"},
		{"id": "upper", "label": "Áo"},
		{"id": "pants", "label": "Quần"},
		{"id": "shoes", "label": "Giày"},
		{"id": "back", "label": "Cánh"},
		{"id": "deco", "label": "Trang trí"},
		{"id": "id_deco", "label": "Khung ID"},
		{"id": "active", "label": "Chiến đấu"},
		{"id": "trap", "label": "Bẫy"},
	],
	"set": [
		{"id": "all", "label": "Tất cả"},
		{"id": "cloth", "label": "Bộ đồ"},
		{"id": "set_21", "label": "Bộ Mặt+Áo"},
	],
	"char": [
		{"id": "all", "label": "Tất cả"},
		{"id": "basic", "label": "Cơ bản"},
		{"id": "rare", "label": "Hiếm"},
	],
	"slot": [
		{"id": "all", "label": "Tất cả"},
		{"id": "bundle", "label": "Túi đồ"},
	],
}

var dialogs: DialogManagerScript
var _active_tab: String = "special"
var _active_sub_tab: String = "main"
var _currency_filter: String = "all"
var _keyword: String = ""
var _page: int = 0
var _total_pages: int = 1

var _grid_container: Control = null
var _sub_tab_container: Control = null
var _page_container: Control = null
var _lucci_digits: Control = null
var _cash_digits: Control = null
var _preview_bomber: CGOShopBomberClass = null
var _avatar_portrait_bomber: CGOShopBomberClass = null

# CShopBuyDlg (0x6354E5, Shop/S_DlgBuy 393x349)
var _buy_dlg_overlay: ColorRect = null
var _buy_dlg_icon: TextureRect = null
var _buy_dlg_title: Label = null
var _buy_dlg_detail: Label = null
var _buy_dlg_confirm_btn: TextureButton = null
var _pending_buy_entry: Dictionary = {}

# CItemSearchDlg (0x4ECCB9, Shop/S_DlgSearch 320x194)
var _search_dlg_overlay: ColorRect = null
var _search_input: LineEdit = null

# Character Selector Popup (0x8028A2, Shop/S_DlgSelecChar_1 282x178 + S_SelCharaXX)
var _char_select_popup: Control = null

func _audio() -> Node:
	return get_node_or_null("/root/AudioManager")

func _play_sfx(sfx_name: String) -> void:
	var am := _audio()
	if am and am.has_method("play_sfx"):
		am.call("play_sfx", sfx_name)

func _ready() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/screens/shop.json"))
	ScreenBuilder.build(self, data)
	dialogs = DialogManagerScript.new(self)
	add_child(dialogs)
	if data.has("bgm"):
		var am := _audio()
		if am and am.has_method("play_bgm"):
			am.call("play_bgm", data.bgm)

	_apply_font_to_label(get_node_or_null("NoticeMarquee") as Label)
	_apply_font_to_label(get_node_or_null("StatusLabel") as Label)

	_sub_tab_container = Control.new()
	_sub_tab_container.name = "SubTabBar"
	_sub_tab_container.position = Vector2(18, 83)
	_sub_tab_container.size = Vector2(450, 34)
	add_child(_sub_tab_container)

	_grid_container = Control.new()
	_grid_container.name = "ItemGrid"
	_grid_container.position = Vector2.ZERO
	_grid_container.size = Vector2(800, 600)
	_grid_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_grid_container)

	_page_container = Control.new()
	_page_container.name = "PaginationBar"
	_page_container.position = Vector2.ZERO
	_page_container.size = Vector2(800, 600)
	_page_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_page_container)
	_build_pagination()

	# Digital LCD containers inside right-panel VÀNG (614,359) & XU (614,392) boxes
	_lucci_digits = Control.new()
	_lucci_digits.position = Vector2(618, 362)
	_lucci_digits.size = Vector2(138, 19)
	_lucci_digits.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_lucci_digits)

	_cash_digits = Control.new()
	_cash_digits.position = Vector2(618, 395)
	_cash_digits.size = Vector2(138, 19)
	_cash_digits.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_cash_digits)

	# Left cyan avatar portrait box (CA.exe CShopStageNew::OnEnter 0x806B85 -> CGameSlot @ (529, 186))
	var avatar_slot := CGameSlotClass.new()
	avatar_slot.name = "ShopAvatarPortraitSlot"
	avatar_slot.set_slot_pos(Vector2(529.0, 186.0))
	add_child(avatar_slot)
	_avatar_portrait_bomber = CGOShopBomberClass.new()
	_avatar_portrait_bomber.set_process(false)
	_avatar_portrait_bomber.is_portrait_slot = true
	_avatar_portrait_bomber.shop_preview_active = true
	var portrait_anchor: Vector2 = avatar_slot.attach_live_bomber(_avatar_portrait_bomber)

	# Live preview character centered inside right grass/road stage (shopmap01 @ (643, 199))
	var preview_slot := CGameSlotClass.new()
	preview_slot.name = "ShopPreviewSlot"
	preview_slot.set_slot_pos(Vector2(675.0, 210.0))
	add_child(preview_slot)
	_preview_bomber = CGOShopBomberClass.new()
	var foot_anchor: Vector2 = preview_slot.attach_live_bomber(_preview_bomber)
	var inv := Session.get_inventory_man()
	_avatar_portrait_bomber.setup_preview(Session.selected_char, Session.get_team_color(Session.team_color_idx), inv.equipped_cosmetics, portrait_anchor)
	_preview_bomber.setup_preview(Session.selected_char, Session.get_team_color(Session.team_color_idx), inv.equipped_cosmetics, foot_anchor)

	_refresh_tabs()
	_rebuild_sub_tabs()
	_refresh_balances()
	_refresh_grid()
	_build_buy_dialog()
	_build_search_dialog()

func on_action(action: String) -> void:
	if action.begins_with("shop:tab:"):
		_active_tab = action.substr(9)
		_active_sub_tab = "main" if _active_tab == "special" else "all"
		_page = 0
		_refresh_tabs()
		_rebuild_sub_tabs()
		_refresh_grid()
	elif action.begins_with("shop:currency:"):
		var cur := action.substr(14)
		_currency_filter = "all" if _currency_filter == cur else cur
		_page = 0
		_refresh_grid()
	elif action == "shop:search":
		open_search_dialog()
	elif action == "shop:undo":
		if _preview_bomber:
			_preview_bomber.undo_preview()
		_sync_avatar_portrait()
		_set_status("Đã khôi phục trang phục đang mặc.")
	elif action == "shop:hide":
		if _preview_bomber:
			_preview_bomber.hide_preview_cosmetics()
		_sync_avatar_portrait()
		_set_status("Đã ẩn trang phục mặc thử.")
	elif action == "shop:cycle_char" or action == "shop:select_char":
		_toggle_char_select_popup()
	elif action == "shop:recharge" or action == "shop:lucky":
		dialogs.show_notice("Chức năng nạp Xu / Vòng quay chỉ khả dụng ở bản online.")
	elif action == "shop:back":
		Session.sync_from_inventory()
		AuthService.save_active_inventory()
		Session.goto(Session.shop_return_scene if Session.shop_return_scene != "" else "lobby")

func _sync_avatar_portrait() -> void:
	if _avatar_portrait_bomber == null or _preview_bomber == null:
		return
	_avatar_portrait_bomber.shop_preview_active = true
	_avatar_portrait_bomber.setup_preview(
		str(_preview_bomber._preview_cosmetics.get("character", Session.selected_char)),
		Session.get_team_color(Session.team_color_idx),
		_preview_bomber._preview_cosmetics,
		CGameSlotClass.get_character_foot_offset(false)
	)

func _toggle_char_select_popup() -> void:
	if is_instance_valid(_char_select_popup):
		_char_select_popup.visible = not _char_select_popup.visible
		return
	var popup := Control.new()
	popup.name = "CharSelectPopup"
	popup.position = Vector2(512, 28)
	popup.size = Vector2(282, 178)
	popup.z_index = 40
	add_child(popup)
	_char_select_popup = popup

	var bg_f: Dictionary = SpriteDB.get_frame("Shop/S_DlgSelecChar_1", 0)
	if not bg_f.is_empty():
		var bg := TextureRect.new()
		bg.texture = bg_f.texture
		bg.size = Vector2(282, 178)
		bg.mouse_filter = Control.MOUSE_FILTER_STOP
		popup.add_child(bg)

	var char_ids: Array[int] = [0, 1, 2, 3, 4, 5, 6, 7, 10, 11, 14, 15]
	for idx in range(char_ids.size()):
		var cid: int = char_ids[idx]
		var col: int = idx % 4
		var row: int = idx / 4
		var spr_name: String = "Shop/S_SelChara%02d" % cid
		var bt := _make_sprite_button(spr_name, Vector2(6 + col * 69, 6 + row * 47))
		bt.pressed.connect(func() -> void:
			_play_sfx("Bt_p_Default")
			Session.selected_char = "Character/C%02d" % cid
			var inv := Session.get_inventory_man()
			inv.equipped_cosmetics["character"] = Session.selected_char
			inv.filter_incompatible_avatar_cosmetics(Session.selected_char)
			_preview_bomber.setup_preview(Session.selected_char, Session.get_team_color(Session.team_color_idx), inv.equipped_cosmetics, CGameSlotClass.get_character_foot_offset(false))
			_sync_avatar_portrait()
			popup.visible = false
		)
		popup.add_child(bt)

	var close_btn := Button.new()
	close_btn.flat = true
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.text = "Đóng"
	close_btn.position = Vector2(44, 148)
	close_btn.size = Vector2(194, 24)
	close_btn.add_theme_font_override("font", FONT_REG)
	close_btn.add_theme_font_size_override("font_size", 12)
	close_btn.add_theme_color_override("font_color", Color(1, 1, 1))
	close_btn.pressed.connect(func() -> void:
		_play_sfx("Bt_p_Default")
		popup.visible = false
	)
	popup.add_child(close_btn)

func _apply_font_to_label(lbl: Label, sz: int = 12) -> void:
	if lbl == null:
		return
	lbl.add_theme_font_override("font", FONT_REG)
	lbl.add_theme_font_size_override("font_size", sz)

func _make_outlined_label(pos: Vector2, sz: Vector2, text_val: String, color: Color, outline_color: Color) -> Label:
	var container := Label.new()
	container.position = pos
	container.size = sz
	container.text = text_val
	container.clip_text = true
	container.add_theme_font_override("font", FONT_OUT)
	container.add_theme_font_size_override("font_size", 12)
	container.add_theme_color_override("font_color", outline_color)
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var fg := Label.new()
	fg.position = Vector2.ZERO
	fg.size = sz
	fg.text = text_val
	fg.clip_text = true
	fg.add_theme_font_override("font", FONT_REG)
	fg.add_theme_font_size_override("font_size", 12)
	fg.add_theme_color_override("font_color", color)
	fg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	container.add_child(fg)
	return container

func _make_sprite_button(sprite_path: String, pos: Vector2) -> TextureButton:
	var btn := TextureButton.new()
	btn.focus_mode = Control.FOCUS_NONE
	var bt: Dictionary = SpriteDB.get_button_textures(sprite_path, 0)
	if not bt.is_empty():
		for prop: String in bt.textures:
			btn.set(prop, bt.textures[prop])
		btn.position = pos + bt.origin
	else:
		btn.position = pos
	btn.mouse_entered.connect(func() -> void:
		if not btn.disabled:
			_play_sfx("Bt_r_Default")
	)
	btn.pressed.connect(func() -> void: _play_sfx("Bt_p_Default"))
	return btn

func _refresh_tabs() -> void:
	# 5-tab bar (0x7F59A0: container (2,36,446,40), 82px step per tab, active frame 3 = 118x40)
	var active_idx: int = TAB_ORDER.find(_active_tab)
	if active_idx < 0:
		active_idx = 0
	for i in range(TAB_ORDER.size()):
		var btn := get_node_or_null(TAB_NODE_IDS[i]) as TextureButton
		if btn == null:
			continue
		var sprite: String = TAB_SPRITES[i]
		var is_active: bool = (i == active_idx)
		# 4 inactive tabs (82px) + 1 active tab (118px) = 446px exact container width (0x7F59A0)
		var x_pos: int = 2 + i * 82 + (36 if i > active_idx else 0)
		if is_active:
			var f_act: Dictionary = SpriteDB.get_frame(sprite, 3)
			if not f_act.is_empty():
				btn.texture_normal = f_act.texture
				btn.texture_hover = f_act.texture
				btn.texture_pressed = f_act.texture
				btn.position = Vector2(x_pos, 36) - f_act.offset
			btn.z_index = 5
		else:
			var bt: Dictionary = SpriteDB.get_button_textures(sprite, 0)
			if not bt.is_empty():
				for prop: String in bt.textures:
					btn.set(prop, bt.textures[prop])
				btn.position = Vector2(x_pos, 36) + bt.origin
			btn.z_index = i

func _rebuild_sub_tabs() -> void:
	for ch in _sub_tab_container.get_children():
		ch.queue_free()
	var list: Array = SUB_TABS.get(_active_tab, [{"id": "all", "label": "Tất cả"}])
	var cur_x: int = 0
	var cur_y: int = 0
	var max_w: int = 450
	var sep_f: Dictionary = SpriteDB.get_frame("Shop/S_Bar", 3)
	for i in range(list.size()):
		var item: Dictionary = list[i]
		var sub_id: String = str(item["id"])
		var label_txt: String = str(item["label"])
		var w: int = int(ceilf(FONT_REG.get_string_size(label_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x)) + 6
		if cur_x > 0 and cur_x + w > max_w:
			cur_x = 0
			cur_y += 16
		var tb := Button.new()
		tb.flat = true
		tb.focus_mode = Control.FOCUS_NONE
		tb.text = label_txt
		tb.position = Vector2(cur_x, cur_y)
		tb.size = Vector2(w, 16)
		tb.add_theme_font_override("font", FONT_REG)
		tb.add_theme_font_size_override("font_size", 12)
		var is_sel: bool = (_active_sub_tab == sub_id)
		var col: Color = Color(1.0, 1.0, 1.0) if is_sel else Color(0.0, 0.39, 0.62)
		tb.add_theme_color_override("font_color", col)
		tb.add_theme_color_override("font_hover_color", Color(1.0, 0.9, 0.4))
		tb.pressed.connect(func() -> void:
			_play_sfx("Bt_p_Default")
			_active_sub_tab = sub_id
			_page = 0
			_rebuild_sub_tabs()
			_refresh_grid()
		)
		_sub_tab_container.add_child(tb)
		cur_x += w + 2
		if i < list.size() - 1 and not sep_f.is_empty():
			var sep := TextureRect.new()
			sep.texture = sep_f.texture
			sep.position = Vector2(cur_x, cur_y + 2)
			sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_sub_tab_container.add_child(sep)
			cur_x += 6

func _build_pagination() -> void:
	# 0x7F66C4: S_BtScrLeft (130, 528), 5x S_ScrNumBack (172+34*i, 530), S_BtScrRight (354, 528)
	var left_btn := _make_sprite_button("Shop/S_BtScrLeft", Vector2(130, 528))
	left_btn.name = "BtnScrLeft"
	left_btn.pressed.connect(func() -> void:
		_page = maxi(0, _page - 1)
		_refresh_grid()
	)
	_page_container.add_child(left_btn)

	for i in range(5):
		var slot := TextureButton.new()
		slot.name = "PageSlot%d" % i
		slot.focus_mode = Control.FOCUS_NONE
		slot.position = Vector2(172 + 34 * i, 530)
		slot.size = Vector2(32, 18)
		var idx: int = i
		slot.pressed.connect(func() -> void:
			_play_sfx("Bt_p_Default")
			var base_page: int = (_page / 5) * 5
			_page = clampi(base_page + idx, 0, maxi(0, _total_pages - 1))
			_refresh_grid()
		)
		_page_container.add_child(slot)

	var right_btn := _make_sprite_button("Shop/S_BtScrRight", Vector2(354, 528))
	right_btn.name = "BtnScrRight"
	right_btn.pressed.connect(func() -> void:
		_page = mini(maxi(0, _total_pages - 1), _page + 1)
		_refresh_grid()
	)
	_page_container.add_child(right_btn)

func _refresh_pagination() -> void:
	var base_page: int = (_page / 5) * 5
	var back_active: Dictionary = SpriteDB.get_frame("Shop/S_ScrNumBack", 3)
	for i in range(5):
		var slot := _page_container.get_node_or_null("PageSlot%d" % i) as TextureButton
		if slot == null:
			continue
		for ch in slot.get_children():
			ch.queue_free()
		var target_page: int = base_page + i
		var visible_page: bool = target_page < _total_pages
		slot.visible = visible_page
		if not visible_page:
			continue
		var is_cur: bool = (target_page == _page)
		slot.texture_normal = back_active.texture if (is_cur and not back_active.is_empty()) else null
		# Draw 1-based page number using S_ScrNum (state 3 = active, state 0 = normal)
		var state_offset: int = 33 if is_cur else 0
		var num_str: String = str(target_page + 1)
		var total_w: int = num_str.length() * 10
		var start_x: int = (32 - total_w) / 2
		for c_idx in range(num_str.length()):
			var d: int = int(num_str.substr(c_idx, 1))
			var df: Dictionary = SpriteDB.get_frame("Shop/S_ScrNum", state_offset + d)
			if not df.is_empty():
				var dr := TextureRect.new()
				dr.texture = df.texture
				dr.position = Vector2(start_x + c_idx * 10, 3) - df.offset
				dr.mouse_filter = Control.MOUSE_FILTER_IGNORE
				slot.add_child(dr)

func _render_lcd_digits(container: Control, value: int, max_digits: int = 10) -> void:
	if container == null:
		return
	for ch in container.get_children():
		ch.queue_free()
	var s: String = str(maxi(0, value))
	if s.length() > max_digits:
		s = s.substr(s.length() - max_digits)
	var x_cursor: float = container.size.x
	for i in range(s.length() - 1, -1, -1):
		var d: int = int(s.substr(i, 1))
		var f: Dictionary = SpriteDB.get_frame("Shop/S_MoneyCount", d)
		if f.is_empty():
			continue
		x_cursor -= 13.0
		var tr := TextureRect.new()
		tr.texture = f.texture
		tr.position = Vector2(x_cursor, 0.0) - f.offset
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		container.add_child(tr)

func _refresh_balances() -> void:
	var inv := Session.get_inventory_man()
	_render_lcd_digits(_lucci_digits, inv.lucci, 10)
	_render_lcd_digits(_cash_digits, inv.cash, 8)

func _set_status(msg: String) -> void:
	var sl := get_node_or_null("StatusLabel") as Label
	if sl:
		sl.text = msg

func _make_rent_entry(entry: Dictionary) -> Dictionary:
	var rent_entry: Dictionary = entry.duplicate(true)
	rent_entry["price"] = maxi(100, int(entry.get("price", 0)) / 2)
	rent_entry["name_vn"] = "%s (Thuê 7 ngày)" % str(entry.get("name_vn", ""))
	return rent_entry

func _on_buy_or_equip(entry: Dictionary) -> void:
	var inv := Session.get_inventory_man()
	var owned: bool = inv.is_owned(str(entry.get("id", "")))
	var is_consumable: bool = str(entry.get("slot_type", "")) == "consumable"
	if owned and not is_consumable:
		inv.equip_item(entry)
		Session.sync_from_inventory()
		AuthService.save_active_inventory()
		_preview_bomber.setup_preview(Session.selected_char, Session.get_team_color(Session.team_color_idx), inv.equipped_cosmetics, CGameSlotClass.get_character_foot_offset(false))
		_set_status("Đã trang bị: %s" % str(entry.get("name_vn", "")))
		_refresh_balances()
		_refresh_grid()
	else:
		open_buy_dialog(entry)

func _filter_special_items(items: Array[Dictionary], sub_tab: String) -> Array[Dictionary]:
	if sub_tab == "all" or sub_tab == "main":
		return items
	var out: Array[Dictionary] = []
	for e: Dictionary in items:
		var b: String = str(e.get("badge", "")).to_lower()
		if sub_tab == "event" and (b == "event" or b == "free"):
			out.append(e)
		elif b == sub_tab:
			out.append(e)
	return out

func _render_s_main(shop_man: CShopItemMan) -> void:
	# 0x7FF4A7 + 0x7F4192 + 0xE44F18: Shop/S_Main at (0, 108) with 6 top + 4 bottom featured slots
	var main_f: Dictionary = SpriteDB.get_frame("Shop/S_Main", 0)
	if not main_f.is_empty():
		var bg := TextureRect.new()
		bg.texture = main_f.texture
		bg.position = Vector2(0, 108) - main_f.offset
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_grid_container.add_child(bg)

	var all_sp: Array[Dictionary] = shop_man.get_items("special", "all", _currency_filter, _keyword)
	var top_items: Array[Dictionary] = _filter_special_items(all_sp, "hot")
	var bot_items: Array[Dictionary] = _filter_special_items(all_sp, "new")
	if top_items.size() < 6:
		for e: Dictionary in all_sp:
			if not top_items.has(e):
				top_items.append(e)
			if top_items.size() >= 6:
				break
	if bot_items.size() < 4:
		for e: Dictionary in all_sp:
			if not bot_items.has(e) and not top_items.slice(0, 6).has(e):
				bot_items.append(e)
			if bot_items.size() >= 4:
				break

	for i in range(mini(6, top_items.size())):
		var entry: Dictionary = top_items[i]
		var sx: int = S_MAIN_TOP_X[i]
		var slot_btn := _make_sprite_button("Shop/S_BtItemSlot01", Vector2(sx, 295))
		slot_btn.pressed.connect(func() -> void:
			if _preview_bomber:
				_preview_bomber.try_on(entry)
				_sync_avatar_portrait()
			_set_status("Đang mặc thử: %s" % str(entry.get("name_vn", "")))
		)
		_grid_container.add_child(slot_btn)
		var icon_f: Dictionary = SpriteDB.get_frame(str(entry.get("icon", entry.get("sprite", ""))), 0)
		if not icon_f.is_empty():
			var itr := TextureRect.new()
			itr.texture = icon_f.texture
			itr.position = Vector2(sx + 8, 303)
			itr.size = Vector2(46, 46)
			itr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			itr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			itr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_grid_container.add_child(itr)
		var buy_btn := _make_sprite_button("Shop/S_BtBuy", Vector2(sx + 14, 295 + 71))
		buy_btn.pressed.connect(func() -> void: _on_buy_or_equip(entry))
		_grid_container.add_child(buy_btn)

	for i in range(mini(4, bot_items.size())):
		var entry: Dictionary = bot_items[i]
		var sx: int = S_MAIN_BOT_X[i]
		var slot_btn := _make_sprite_button("Shop/S_BtItemSlot02", Vector2(sx, 407))
		slot_btn.pressed.connect(func() -> void:
			if _preview_bomber:
				_preview_bomber.try_on(entry)
				_sync_avatar_portrait()
			_set_status("Đang mặc thử: %s" % str(entry.get("name_vn", "")))
		)
		_grid_container.add_child(slot_btn)
		var icon_f: Dictionary = SpriteDB.get_frame(str(entry.get("icon", entry.get("sprite", ""))), 0)
		if not icon_f.is_empty():
			var itr := TextureRect.new()
			itr.texture = icon_f.texture
			itr.position = Vector2(sx + 24, 420)
			itr.size = Vector2(60, 60)
			itr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			itr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			itr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_grid_container.add_child(itr)
		var rname: String = str(entry.get("name_vn", ""))
		if rname.length() > 14:
			rname = rname.substr(0, 12) + ".."
		_grid_container.add_child(_make_outlined_label(Vector2(sx + 6, 488), Vector2(100, 16), rname, Color.WHITE, Color(0.0, 0.36, 0.64)))
		var cur_txt := "Xu" if str(entry.get("currency", "lucci")) == "cash" else "Lucci"
		_grid_container.add_child(_make_outlined_label(Vector2(sx + 6, 502), Vector2(100, 16), "%s %d" % [cur_txt, int(entry.get("price", 0))], Color(1.0, 0.89, 0.4), Color(0.0, 0.36, 0.64)))
		var rent_btn := _make_sprite_button("Shop/S_BtRent", Vector2(sx + 14, 407 + 112))
		rent_btn.pressed.connect(func() -> void: open_buy_dialog(_make_rent_entry(entry)))
		_grid_container.add_child(rent_btn)
		var buy_btn := _make_sprite_button("Shop/S_BtBuy", Vector2(sx + 57, 407 + 112))
		buy_btn.pressed.connect(func() -> void: _on_buy_or_equip(entry))
		_grid_container.add_child(buy_btn)

func _refresh_grid() -> void:
	for ch in _grid_container.get_children():
		ch.queue_free()
	var shop_man := Session.get_shop_man()
	if _active_tab == "special" and _active_sub_tab == "main" and _keyword == "":
		_page_container.visible = false
		_render_s_main(shop_man)
		return
	_page_container.visible = true

	var inv := Session.get_inventory_man()
	var items: Array[Dictionary]
	if _active_tab == "special":
		items = _filter_special_items(shop_man.get_items("special", "all", _currency_filter, _keyword), _active_sub_tab)
	else:
		items = shop_man.get_items(_active_tab, _active_sub_tab, _currency_filter, _keyword)
	var pg: Dictionary = shop_man.get_page(items, _page, PAGE_SIZE)
	_page = int(pg["page"])
	_total_pages = int(pg["total_pages"])
	_refresh_pagination()

	var page_items: Array = pg["items"]
	for i in range(page_items.size()):
		var entry: Dictionary = page_items[i]
		var col: int = i % 2
		var row: int = i / 2
		var cx: int = GRID_COLS[col]
		var cy: int = GRID_ROWS[row]

		# Transparent hit-area aligned over the baked-in Shop/Stage card frame (225x76)
		var card := Control.new()
		card.position = Vector2(cx, cy)
		card.size = Vector2(225, 76)
		card.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
				if _preview_bomber:
					_preview_bomber.try_on(entry)
					_sync_avatar_portrait()
				_set_status("Đang mặc thử: %s" % str(entry.get("name_vn", "")))
		)
		_grid_container.add_child(card)

		# Left icon box (14, 14, 48x48)
		var icon_tr := TextureRect.new()
		icon_tr.position = Vector2(14, 14)
		icon_tr.size = Vector2(48, 48)
		icon_tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon_tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var icon_f: Dictionary = SpriteDB.get_frame(str(entry.get("icon", entry.get("sprite", ""))), 0)
		if not icon_f.is_empty():
			icon_tr.texture = icon_f.texture
		card.add_child(icon_tr)

		# Item name at (82, 13) per 0x7FB041 (max 18 chars)
		var raw_name: String = str(entry.get("name_vn", entry.get("id", "")))
		if raw_name.length() > 18:
			raw_name = raw_name.substr(0, 16) + "..."
		card.add_child(_make_outlined_label(Vector2(82, 13), Vector2(138, 18), raw_name, Color.WHITE, Color(0.0, 0.36, 0.64)))

		# Currency & price at (82, 35) per 0x7FB041
		var cur_txt := "Xu" if str(entry.get("currency", "lucci")) == "cash" else "Lucci"
		var price_txt := "%s %d" % [cur_txt, int(entry.get("price", 0))]
		card.add_child(_make_outlined_label(Vector2(82, 35), Vector2(138, 18), price_txt, Color(1.0, 0.89, 0.4), Color(0.0, 0.36, 0.64)))

		# Native Shop/S_BtRent at (82, 52) & Shop/S_BtBuy at (172, 52) per 0x7FEC22
		var owned: bool = inv.is_owned(str(entry.get("id", "")))
		var is_consumable: bool = str(entry.get("slot_type", "")) == "consumable"
		if not is_consumable and not owned:
			var rent_btn := _make_sprite_button("Shop/S_BtRent", Vector2(82, 52))
			rent_btn.pressed.connect(func() -> void: open_buy_dialog(_make_rent_entry(entry)))
			card.add_child(rent_btn)
		var buy_btn := _make_sprite_button("Shop/S_BtBuy", Vector2(172, 52))
		buy_btn.pressed.connect(func() -> void: _on_buy_or_equip(entry))
		card.add_child(buy_btn)

		# Owned checkmark Shop/S_Check at (198, -7) per 0x7FB041
		if owned:
			var chk_f: Dictionary = SpriteDB.get_frame("Shop/S_Check", 0)
			if not chk_f.is_empty():
				var chk := TextureRect.new()
				chk.texture = chk_f.texture
				chk.position = Vector2(198, -7) - chk_f.offset
				chk.mouse_filter = Control.MOUSE_FILTER_IGNORE
				card.add_child(chk)

		# New / Hot badge at (0, 0) per 0x7FB041
		var badge: String = str(entry.get("badge", "")).to_lower()
		if badge == "new" or badge == "hot":
			var b_sprite: String = "Shop/IcoNew" if badge == "new" else "Shop/IcoHot"
			var bf: Dictionary = SpriteDB.get_frame(b_sprite, 0)
			if not bf.is_empty():
				var btr := TextureRect.new()
				btr.texture = bf.texture
				btr.position = Vector2.ZERO - bf.offset
				btr.mouse_filter = Control.MOUSE_FILTER_IGNORE
				card.add_child(btr)

func _build_buy_dialog() -> void:
	# CShopBuyDlg (0x6354E5): Shop/S_DlgBuy (393x349) centered at (203, 125)
	_buy_dlg_overlay = ColorRect.new()
	_buy_dlg_overlay.color = Color(0.0, 0.0, 0.0, 0.55)
	_buy_dlg_overlay.size = Vector2(800, 600)
	_buy_dlg_overlay.visible = false
	_buy_dlg_overlay.z_index = 50
	add_child(_buy_dlg_overlay)

	var bg_f: Dictionary = SpriteDB.get_frame("Shop/S_DlgBuy", 0)
	var panel := TextureRect.new()
	panel.position = Vector2(203, 125)
	if not bg_f.is_empty():
		panel.texture = bg_f.texture
		panel.size = bg_f.texture.get_size()
	else:
		panel.size = Vector2(393, 349)
	_buy_dlg_overlay.add_child(panel)

	_buy_dlg_icon = TextureRect.new()
	_buy_dlg_icon.position = Vector2(36, 62)
	_buy_dlg_icon.size = Vector2(56, 56)
	_buy_dlg_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_buy_dlg_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	panel.add_child(_buy_dlg_icon)

	_buy_dlg_title = Label.new()
	_buy_dlg_title.position = Vector2(108, 66)
	_buy_dlg_title.size = Vector2(250, 26)
	_buy_dlg_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_apply_font_to_label(_buy_dlg_title, 12)
	_buy_dlg_title.add_theme_color_override("font_color", Color.WHITE)
	panel.add_child(_buy_dlg_title)

	_buy_dlg_detail = Label.new()
	_buy_dlg_detail.position = Vector2(37, 193)
	_buy_dlg_detail.size = Vector2(320, 80)
	_buy_dlg_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_apply_font_to_label(_buy_dlg_detail, 12)
	_buy_dlg_detail.add_theme_color_override("font_color", Color(0.82, 0.94, 1.0))
	panel.add_child(_buy_dlg_detail)

	_buy_dlg_confirm_btn = _make_sprite_button("Etc/BtOk", Vector2(88, 304))
	_buy_dlg_confirm_btn.pressed.connect(confirm_buy_dialog)
	panel.add_child(_buy_dlg_confirm_btn)

	var cancel_btn := _make_sprite_button("Etc/BtCancel", Vector2(204, 304))
	cancel_btn.pressed.connect(close_buy_dialog)
	panel.add_child(cancel_btn)

func _build_search_dialog() -> void:
	# CItemSearchDlg (0x4ECCB9): Shop/S_DlgSearch (320x194) centered at (240, 203)
	_search_dlg_overlay = ColorRect.new()
	_search_dlg_overlay.color = Color(0.0, 0.0, 0.0, 0.55)
	_search_dlg_overlay.size = Vector2(800, 600)
	_search_dlg_overlay.visible = false
	_search_dlg_overlay.z_index = 50
	add_child(_search_dlg_overlay)

	var bg_f: Dictionary = SpriteDB.get_frame("Shop/S_DlgSearch", 0)
	var panel := TextureRect.new()
	panel.position = Vector2(240, 203)
	if not bg_f.is_empty():
		panel.texture = bg_f.texture
		panel.size = bg_f.texture.get_size()
	else:
		panel.size = Vector2(320, 194)
	_search_dlg_overlay.add_child(panel)

	_search_input = LineEdit.new()
	_search_input.position = Vector2(30, 109)
	_search_input.size = Vector2(155, 20)
	_search_input.placeholder_text = "Nhập tên vật phẩm..."
	_search_input.add_theme_font_override("font", FONT_REG)
	_search_input.add_theme_font_size_override("font_size", 12)
	_search_input.text_submitted.connect(func(txt: String) -> void:
		_keyword = txt
		_page = 0
		_search_dlg_overlay.visible = false
		_refresh_grid()
	)
	panel.add_child(_search_input)

	var ok_btn := _make_sprite_button("Shop/S_BtPSearch", Vector2(198, 104))
	ok_btn.pressed.connect(func() -> void:
		_keyword = _search_input.text
		_page = 0
		_search_dlg_overlay.visible = false
		_refresh_grid()
	)
	panel.add_child(ok_btn)

	var cancel_btn := _make_sprite_button("Etc/BtCancel", Vector2(109, 149))
	cancel_btn.pressed.connect(func() -> void:
		_search_dlg_overlay.visible = false
	)
	panel.add_child(cancel_btn)

func open_search_dialog() -> void:
	if _search_dlg_overlay == null:
		return
	_search_input.text = _keyword
	_search_dlg_overlay.visible = true
	_search_input.grab_focus()

func open_buy_dialog(entry: Dictionary) -> void:
	if _buy_dlg_overlay == null:
		return
	_pending_buy_entry = entry.duplicate(true)
	var inv := Session.get_inventory_man()
	var is_cash: bool = str(entry.get("currency", "lucci")).to_lower() == "cash"
	var cur_txt := "Xu" if is_cash else "Lucci"
	var price: int = int(entry.get("price", 0))
	var balance: int = inv.cash if is_cash else inv.lucci
	var can_buy: bool = inv.can_afford(entry)

	_buy_dlg_title.text = str(entry.get("name_vn", entry.get("id", "")))
	if can_buy:
		_buy_dlg_detail.text = "Giá: %d %s\nHiện có: %d %s\nCòn lại: %d %s" % [price, cur_txt, balance, cur_txt, balance - price, cur_txt]
		_buy_dlg_detail.add_theme_color_override("font_color", Color(0.82, 0.94, 1.0))
	else:
		_buy_dlg_detail.text = "Giá: %d %s\nHiện có: %d %s\nKhông đủ %s!" % [price, cur_txt, balance, cur_txt, cur_txt]
		_buy_dlg_detail.add_theme_color_override("font_color", Color(1.0, 0.45, 0.45))

	var icon_f: Dictionary = SpriteDB.get_frame(str(entry.get("icon", entry.get("sprite", ""))), 0)
	_buy_dlg_icon.texture = icon_f.texture if not icon_f.is_empty() else null
	_buy_dlg_confirm_btn.disabled = not can_buy
	_buy_dlg_overlay.visible = true

func confirm_buy_dialog() -> Dictionary:
	if _pending_buy_entry.is_empty():
		close_buy_dialog()
		return {"ok": false, "reason": "no_pending_item"}
	var entry: Dictionary = _pending_buy_entry
	var inv := Session.get_inventory_man()
	var res: Dictionary = inv.purchase_item(entry)
	if bool(res.get("ok", false)):
		inv.equip_item(entry)
		Session.sync_from_inventory()
		AuthService.save_active_inventory()
		if _preview_bomber:
			_preview_bomber.setup_preview(Session.selected_char, Session.get_team_color(Session.team_color_idx), inv.equipped_cosmetics, CGameSlotClass.get_character_foot_offset(false))
		_set_status("Đã mua & trang bị: %s" % str(entry.get("name_vn", "")))
	else:
		var cur_txt := "Xu" if str(entry.get("currency", "lucci")) == "cash" else "Lucci"
		_set_status("Không đủ %s để mua %s!" % [cur_txt, str(entry.get("name_vn", ""))])
	close_buy_dialog()
	_refresh_balances()
	_refresh_grid()
	return res

func close_buy_dialog() -> void:
	_pending_buy_entry = {}
	if _buy_dlg_overlay:
		_buy_dlg_overlay.visible = false
