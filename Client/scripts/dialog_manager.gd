class_name DialogManager
extends Control
# Manages modal/popup sub-screens defined in res://data/dialogs.json.
# Reuses ScreenBuilder.build() for identical CA.exe offset/button rendering.

const ScreenBuilder = preload("res://scripts/screen_builder.gd")

var _defs := {}
var _stack: Array[Dictionary] = []
var _owner_screen: Control
var _tut_page := 1
var _selected_map := ""
var _map_show_all := false
var _map_theme_filter := ""
var _map_codes: Array[String] = []
var _map_tree_rows: Array[Dictionary] = []
var _map_scroll_offset := 0
var _map_hover_row := -1
const MAP_RENEW_ROWS := 21
const MAP_RENEW_ROW_Y0 := 124
const MAP_RENEW_ROW_STEP := 14
const MAP_RENEW_BAR_X := 195
const MAP_RENEW_TREE_X := 193
const MAP_RENEW_BOOKMARK_X := 427
const MAP_RENEW_SCROLL_RECT := Rect2(500, 124, 19, 303)
var _pending_mode := "normal"
var _pending_team_arrange := 0
var _pending_ri_comp_id := 0
var _pending_ri_arrange := 0
var _wait_timer: Timer

func _init(owner_screen: Control) -> void:
	_owner_screen = owner_screen
	size = Vector2(800, 600)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 200
	var raw := FileAccess.get_file_as_string("res://data/dialogs.json")
	if raw != "":
		_defs = JSON.parse_string(raw)

func has_open() -> bool:
	return not _stack.is_empty()

func show_notice(msg: String) -> void:
	open("notice", {"msg": msg})

func open(dlg_id: String, params: Dictionary = {}) -> void:
	if not _defs.has(dlg_id):
		return
	# Toggle popup menu if already open
	if dlg_id == "menu" and not _stack.is_empty() and _stack.back().id == "menu":
		close_top()
		return
	# Close menu before opening another dialog
	if not _stack.is_empty() and _stack.back().id == "menu":
		close_top()

	var def: Dictionary = _defs[dlg_id]
	var layer := Control.new()
	layer.size = Vector2(800, 600)
	layer.mouse_filter = Control.MOUSE_FILTER_STOP if def.get("modal", true) else Control.MOUSE_FILTER_PASS

	if def.get("modal", true):
		var dim := ColorRect.new()
		dim.size = Vector2(800, 600)
		dim.color = Color(0, 0, 0, 0.35)
		layer.add_child(dim)
	else:
		# Non-modal popup (e.g. menu): click outside closes it
		var catcher := Control.new()
		catcher.size = Vector2(800, 600)
		catcher.gui_input.connect(func(ev: InputEvent):
			if ev is InputEventMouseButton and ev.pressed:
				close_top()
		)
		layer.add_child(catcher)

	var panel := Control.new()
	panel.position = Vector2(def.x, def.y)
	panel.size = Vector2(def.w, def.h)
	ScreenBuilder.build(panel, def, self)
	layer.add_child(panel)
	add_child(layer)

	var entry := {"id": dlg_id, "layer": layer, "panel": panel, "params": params, "modal": bool(def.get("modal", true))}
	_stack.append(entry)
	if entry.modal and has_node("/root/CursorManager"):
		get_node("/root/CursorManager").call("push_modal_suspend")
	_setup_dialog(entry)

func close_top() -> void:
	if _stack.is_empty():
		return
	var top: Dictionary = _stack.pop_back()
	if bool(top.get("modal", false)) and has_node("/root/CursorManager"):
		get_node("/root/CursorManager").call("pop_modal_suspend")
	if top.id == "login_wait" and _wait_timer:
		_wait_timer.stop()
		_wait_timer.queue_free()
		_wait_timer = null
	(top.layer as Control).queue_free()

func _setup_dialog(entry: Dictionary) -> void:
	var panel: Control = entry.panel
	match entry.id:
		"notice":
			var lbl := panel.get_node_or_null("msg") as Label
			if lbl:
				lbl.text = str(entry.params.get("msg", ""))
		"create_room":
			var rn := panel.get_node_or_null("room_name") as LineEdit
			if rn:
				rn.text = Session.room_title
			_filter_create_room_modes(panel)
			_pending_mode = "normal" # Default mode 1 (ĐẠI CHIẾN)
			_apply_mode_selection(panel, _pending_mode)
			_apply_team_arrange_selection(panel, 0)
			var lk := panel.get_node_or_null("room_lock") as CheckBox
			var pw := panel.get_node_or_null("room_pw") as LineEdit
			if lk and pw:
				pw.editable = false
				lk.toggled.connect(func(on: bool): pw.editable = on)
		"create_room_stage_clear", "create_room_ladder":
			var lk2 := panel.get_node_or_null("room_lock") as CheckBox
			var pw2 := panel.get_node_or_null("room_pw") as LineEdit
			if lk2 and pw2:
				pw2.editable = false
				lk2.toggled.connect(func(on: bool): pw2.editable = on)
		"room_password":
			var jpw := panel.get_node_or_null("join_pw") as LineEdit
			if jpw:
				jpw.text = ""
				jpw.grab_focus()
		"room_info":
			_pending_ri_comp_id = Session.selected_component_id
			_pending_ri_arrange = Session.team_arrange
			var rt := panel.get_node_or_null("ri_title") as LineEdit
			if rt:
				rt.text = Session.room_title
			var rpw := panel.get_node_or_null("ri_pw") as LineEdit
			var rpriv := panel.get_node_or_null("ri_private") as BaseButton
			var has_pw: bool = Session.room_password.strip_edges() != ""
			if rpw:
				rpw.text = Session.room_password
				rpw.editable = has_pw if rpriv != null else true
			if rpriv:
				rpriv.button_pressed = has_pw
				rpriv.toggled.connect(func(on: bool) -> void:
					if rpw:
						rpw.editable = on
						if not on:
							rpw.text = ""
				)
			_refresh_room_info_preview(panel)
		"lobby_room_info":
			var flow = Session.get_lobby_flow()
			var rid: int = int(entry.params.get("room_id", Session.active_room_id))
			var room: Dictionary = flow.get_room(rid)
			var slots: Array = room.get("slots", [])
			for i in range(8):
				var p_lbl := panel.get_node_or_null("ri_p%d" % (i + 1)) as Label
				var lv_lbl := panel.get_node_or_null("ri_lv%d" % (i + 1)) as Label
				if i < slots.size() and str(slots[i].get("state", "")) == "occupied":
					var s: Dictionary = slots[i]
					var tag := " (Chủ phòng)" if bool(s.get("is_host", false)) else (" [Bot]" if bool(s.get("is_bot", false)) else "")
					if p_lbl: p_lbl.text = "%s%s" % [str(s.get("nickname", "Player")), tag]
					if lv_lbl: lv_lbl.text = str(int(s.get("level", 1)))
				else:
					if p_lbl: p_lbl.text = "[Đóng]" if (i < slots.size() and str(slots[i].get("state", "")) == "closed") else "[Chỗ trống]"
					if lv_lbl: lv_lbl.text = "-"
		"register":
			var male := panel.get_node_or_null("reg_male") as CheckBox
			var female := panel.get_node_or_null("reg_female") as CheckBox
			if male and female:
				male.pressed.connect(func(): male.button_pressed = true; female.button_pressed = false)
				female.pressed.connect(func(): female.button_pressed = true; male.button_pressed = false)
		"option":
			var s_bgm := panel.get_node_or_null("opt_bgm") as HSlider
			var s_sfx := panel.get_node_or_null("opt_sfx") as HSlider
			if s_bgm:
				s_bgm.value = AudioManager.bgm_volume
				s_bgm.value_changed.connect(AudioManager.set_bgm_volume)
			if s_sfx:
				s_sfx.value = AudioManager.sfx_volume
				s_sfx.value_changed.connect(AudioManager.set_sfx_volume)
		"tutorial":
			_tut_page = 1
			_refresh_tutorial(panel)
		"select_map":
			_populate_map_list(panel)
		"login_wait":
			_start_login_wait(panel, entry.params)

func _refresh_room_info_preview(panel: Control) -> void:
	var mode_key: String = Session.get_lobby_flow().component_id_to_mode_key(_pending_ri_comp_id)
	var mode_vn := Session.get_mode_name_vn(mode_key)
	var rmh := panel.get_node_or_null("ri_mode_header") as Label
	if rmh:
		rmh.text = "Chế độ chơi: %s" % mode_vn
	var rml := panel.get_node_or_null("ri_mode_lbl") as Label
	if rml:
		var arr_names := ["Tự do", "Đấu đội (4)", "Ngẫu nhiên"]
		var arr_txt: String = arr_names[clampi(_pending_ri_arrange, 0, 2)]
		rml.text = "%s (%s)" % [mode_vn, arr_txt]
	var arr_btns := [["ri_arrange_0", 0, "Tự do"], ["ri_arrange_1", 1, "Đấu đội (4)"], ["ri_arrange_2", 2, "Ngẫu nhiên"]]
	for ab in arr_btns:
		var b := panel.get_node_or_null(str(ab[0])) as Button
		if b:
			var a_sel := (_pending_ri_arrange == int(ab[1]))
			b.text = ("● %s" if a_sel else "○ %s") % str(ab[2])
			b.add_theme_color_override("font_color", Color(1.0, 0.95, 0.35) if a_sel else Color.WHITE)
	# Roominfo_Gametype_bt02 (0x62F85F): cxunibold + cxunibold_outline layered at same (x,y), exact RGB colors
	var font_bold: Font = load("res://fonts/cxunibold.fnt")
	var font_bold_out: Font = load("res://fonts/cxunibold_outline.fnt")
	var sub_defs := [
		["ri_btn_survival", 10, "Sinh tồn"],
		["ri_btn_hedgehog", 11, "Săn nhím"],
		["ri_btn_captain", 12, "Đội trưởng"],
		["ri_btn_timebomb", 13, "Hẹn giờ"],
	]
	for sd in sub_defs:
		var btn := panel.get_node_or_null(str(sd[0])) as TextureButton
		if btn == null:
			continue
		var lbl_out := btn.get_node_or_null("ModeLblOut") as Label
		var lbl := btn.get_node_or_null("ModeLbl") as Label
		if lbl == null:
			lbl_out = Label.new()
			lbl_out.name = "ModeLblOut"
			lbl_out.text = str(sd[2])
			lbl_out.position = Vector2(0, 6)
			lbl_out.size = Vector2(146, 20)
			lbl_out.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			if font_bold_out:
				lbl_out.add_theme_font_override("font", font_bold_out)
			lbl_out.add_theme_font_size_override("font_size", 12)
			lbl_out.mouse_filter = Control.MOUSE_FILTER_IGNORE
			btn.add_child(lbl_out)

			lbl = Label.new()
			lbl.name = "ModeLbl"
			lbl.text = str(sd[2])
			lbl.position = Vector2(0, 6)
			lbl.size = Vector2(146, 20)
			lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			if font_bold:
				lbl.add_theme_font_override("font", font_bold)
			lbl.add_theme_font_size_override("font_size", 12)
			lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			btn.add_child(lbl)
			# Exact 0x62F85F: hover also switches label to gold RGB(255,219,0)/RGB(0,48,90)
			var cid_ref: int = int(sd[1])
			btn.mouse_entered.connect(func() -> void:
				lbl.add_theme_color_override("font_color", Color8(255, 219, 0))
				lbl_out.add_theme_color_override("font_color", Color8(0, 48, 90))
			)
			btn.mouse_exited.connect(func() -> void:
				var sel_now := (_pending_ri_comp_id == cid_ref)
				lbl.add_theme_color_override("font_color", Color8(255, 219, 0) if sel_now else Color8(159, 246, 255))
				lbl_out.add_theme_color_override("font_color", Color8(0, 48, 90) if sel_now else Color8(0, 98, 179))
			)
		var is_sel := (_pending_ri_comp_id == int(sd[1]))
		# Exact 0x62F85F: normal RGB(159,246,255)/RGB(0,98,179), hover/selected RGB(255,219,0)/RGB(0,48,90)
		lbl.add_theme_color_override("font_color", Color8(255, 219, 0) if is_sel else Color8(159, 246, 255))
		if lbl_out:
			lbl_out.add_theme_color_override("font_color", Color8(0, 48, 90) if is_sel else Color8(0, 98, 179))
		var bt := SpriteDB.get_button_textures("Prepare/Roominfo_Gametype_bt02", 3 if is_sel else 0)
		for prop in bt.textures:
			btn.set(prop, bt.textures[prop])
	var btn_norm := panel.get_node_or_null("ri_btn_normal") as TextureButton
	if btn_norm:
		var bt_n := SpriteDB.get_button_textures("Prepare/Roominfo_Normal_bt01", 3 if _pending_ri_comp_id == 0 else 0)
		for prop in bt_n.textures:
			btn_norm.set(prop, bt_n.textures[prop])
	var btn_gt := panel.get_node_or_null("ri_btn_gametype") as TextureButton
	if btn_gt:
		var is_gt := _pending_ri_comp_id in [10, 11, 12, 13]
		var bt_g := SpriteDB.get_button_textures("Prepare/Roominfo_Gametype_bt01", 3 if is_gt else 0)
		for prop in bt_g.textures:
			btn_gt.set(prop, bt_g.textures[prop])

func _refresh_tutorial(panel: Control) -> void:
	_tut_page = clampi(_tut_page, 1, 20)
	var sp := "Tutorial/%02d" % _tut_page
	var f := SpriteDB.get_frame(sp, 0)
	var img := panel.get_node_or_null("tut_page") as TextureRect
	if img and not f.is_empty():
		img.texture = f.texture
	var lbl := panel.get_node_or_null("tut_counter") as Label
	if lbl:
		lbl.text = "Trang %d / 20" % _tut_page

func _filter_create_room_modes(panel: Control) -> void:
	# Filter create-room cards by channel allowed_component_ids + special_component_ids (sub_6277FC)
	var allowed: Array[int] = Session.get_lobby_flow().get_channel_creatable_modes(Session.selected_channel_id)
	var cards := panel.get_node_or_null("mode_strip/Cards")
	if cards == null:
		return
	var flow = Session.get_lobby_flow()
	for c in cards.get_children():
		if not (c is TextureButton):
			continue
		var btn := c as TextureButton
		var cid := str(btn.get_meta("mode_id", ""))
		if cid == "gametype":
			var any_sub := false
			for child in btn.get_children():
				if child is Button and child.has_meta("component_id"):
					var sub_ok: bool = allowed.has(int(child.get_meta("component_id", -1)))
					child.visible = sub_ok
					if sub_ok:
						any_sub = true
			btn.visible = any_sub
		else:
			var comp_id: int = flow.mode_key_to_component_id(cid)
			btn.visible = allowed.has(comp_id)

func _apply_mode_selection(panel: Control, mode_id: String) -> void:
	# Clicking the outer gametype card defaults to its first visible sub-mode (e.g. captain/hedgehog)
	var resolved_id := mode_id
	var cards := panel.get_node_or_null("mode_strip/Cards")
	if resolved_id == "gametype" and cards:
		var gt := cards.get_node_or_null("mode_gametype")
		if gt:
			for child in gt.get_children():
				if child is Button and child.visible and child.has_meta("mode_id"):
					resolved_id = str(child.get_meta("mode_id", "hedgehog"))
					break
	_pending_mode = resolved_id
	var chosen_label := resolved_id
	const SUB_MODES := ["captain", "hedgehog", "survival", "timebomb"]
	var is_sub_selected := SUB_MODES.has(resolved_id)
	if cards:
		for c in cards.get_children():
			if not (c is TextureButton):
				continue
			var btn := c as TextureButton
			var cid := str(btn.get_meta("mode_id", ""))
			var sp := str(btn.get_meta("mode_sprite", ""))
			var is_sel := (cid == resolved_id) or (cid == "gametype" and is_sub_selected)
			var bt := SpriteDB.get_button_textures(sp, 3 if is_sel else 0)
			for prop in bt.textures:
				btn.set(prop, bt.textures[prop])
			if cid == resolved_id:
				chosen_label = str(btn.get_meta("mode_label", cid))
			if cid == "gametype":
				for child in btn.get_children():
					if child is Button and child.has_meta("mode_id"):
						var sm_sel := str(child.get_meta("mode_id", "")) == resolved_id
						var lbl_n := child.get_node_or_null("Label") as Label
						if lbl_n:
							lbl_n.add_theme_color_override("font_color", Color(1.0, 0.95, 0.3) if sm_sel else Color.WHITE)
						if sm_sel:
							chosen_label = str(child.get_meta("mode_label", resolved_id))
	var lbl := panel.get_node_or_null("mode_label") as Label
	if lbl:
		lbl.text = chosen_label

func _apply_team_arrange_selection(panel: Control, arrange_idx: int) -> void:
	_pending_team_arrange = clampi(arrange_idx, 0, 2)
	const NAMES := ["Tự do", "Đấu đội", "Tự động"]
	for i in range(3):
		var tb := panel.get_node_or_null("team_arrange_%d" % i) as Button
		if tb:
			tb.text = ("%s %s" % ["●" if i == _pending_team_arrange else "○", NAMES[i]])
			tb.add_theme_color_override("font_color", Color(1.0, 0.95, 0.35) if i == _pending_team_arrange else Color.WHITE)

func _populate_map_list(panel: Control) -> void:
	var il := panel.get_node_or_null("map_list") as ItemList
	if il == null:
		return
	il.clear()
	var mode_id: String = Session.get_lobby_flow().component_id_to_mode_key(Session.selected_component_id)
	Session.game_mode = mode_id
	var mode_info := Session.get_mode_info(mode_id)
	var mode_vn := Session.get_mode_name_vn(mode_id)
	var maps: Array = Session.get_maps_for_active_room(_map_show_all, _map_theme_filter)
	if maps.is_empty() and _map_theme_filter != "":
		_map_theme_filter = ""
		maps = Session.get_maps_for_active_room(_map_show_all, "")
	if maps.is_empty():
		maps = DirAccess.get_directories_at(SpriteDB.root.path_join("Map"))
	maps = Session.get_map_man().sort_maps_by_name(maps, func(c: String) -> String: return Session.get_map_name_vn(c))

	var theme_btn := panel.get_node_or_null("map_theme_btn") as Button
	if theme_btn:
		theme_btn.text = "Chủ đề: %s" % (_map_theme_filter if _map_theme_filter != "" else "Tất cả")
	var btn_avail := panel.get_node_or_null("map_list_available") as TextureButton
	if btn_avail:
		var bt_a := SpriteDB.get_button_textures("Prepare/Dlg_PRE-SelMapBt_ListAvailable", 0 if _map_show_all else 3)
		for prop in bt_a.textures:
			btn_avail.set(prop, bt_a.textures[prop])
	var btn_all := panel.get_node_or_null("map_list_all") as TextureButton
	if btn_all:
		var bt_all := SpriteDB.get_button_textures("Prepare/Dlg_PRE-SelMapBt_ListAll", 3 if _map_show_all else 0)
		for prop in bt_all.textures:
			btn_all.set(prop, bt_all.textures[prop])

	# Update mode and header labels
	var mode_lbl := panel.get_node_or_null("map_mode") as Label
	if mode_lbl:
		mode_lbl.text = mode_vn
	var header_lbl := panel.get_node_or_null("map_list_header") as Label
	if header_lbl:
		header_lbl.text = "Bản đồ (%s) - %d bản đồ" % [mode_vn, maps.size()]

	_selected_map = Session.selected_map
	var typed_maps: Array[String] = []
	for m_v in maps:
		typed_maps.append(str(m_v))
	if not typed_maps.has(_selected_map) and typed_maps.size() > 0:
		var def_map: String = str(mode_info.get("default_map", typed_maps[0]))
		_selected_map = def_map if typed_maps.has(def_map) else typed_maps[0]

	var map_man := Session.get_map_man()
	if _selected_map != "":
		map_man.set_group_expanded(map_man.get_map_sub_category(_selected_map), true)

	_map_codes = typed_maps
	_map_tree_rows = map_man.build_map_tree(typed_maps, func(c: String) -> String: return Session.get_map_name_vn(c))
	var sel_idx := 0
	for i in _map_tree_rows.size():
		var row: Dictionary = _map_tree_rows[i]
		if str(row.get("kind", "")) == "map" and str(row.get("map_code", "")) == _selected_map:
			sel_idx = i
			break

	var fallback_icon: Texture2D = null
	var f0 := SpriteDB.get_frame("Prepare/Dlg_PRE-SelMapListIcon", 0)
	if not f0.is_empty():
		fallback_icon = f0.texture

	# Use exact 0x648F3F 21-row Renew bar UI (SelMapBar_Renew + OverMapBar_Renew + Icon_BookMark_Renew + SelMapListIcon + Theme/*)
	il.visible = false
	_ensure_map_renew_ui(panel, fallback_icon)
	var max_scroll := maxi(0, _map_tree_rows.size() - MAP_RENEW_ROWS)
	_map_scroll_offset = clampi(sel_idx - 4, 0, max_scroll)
	_refresh_map_renew_rows(panel)
	if _selected_map != "":
		_update_map_info(panel, _selected_map)

func _ensure_map_renew_ui(panel: Control, list_icon: Texture2D) -> void:
	if panel.get_node_or_null("MapRenewContainer") != null:
		return
	var root := Control.new()
	root.name = "MapRenewContainer"
	root.position = Vector2.ZERO
	root.size = panel.size
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(root)

	# Wheel catcher over list area
	var wheel := Control.new()
	wheel.position = Vector2(MAP_RENEW_BAR_X, MAP_RENEW_ROW_Y0)
	wheel.size = Vector2(304, MAP_RENEW_ROWS * MAP_RENEW_ROW_STEP + 6)
	wheel.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed:
			var max_sc := maxi(0, _map_tree_rows.size() - MAP_RENEW_ROWS)
			if ev.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				_map_scroll_offset = clampi(_map_scroll_offset + 3, 0, max_sc)
				_refresh_map_renew_rows(panel)
			elif ev.button_index == MOUSE_BUTTON_WHEEL_UP:
				_map_scroll_offset = clampi(_map_scroll_offset - 3, 0, max_sc)
				_refresh_map_renew_rows(panel)
	)
	root.add_child(wheel)

	var vn_font: Font = load("res://fonts/cxuni.fnt") if ResourceLoader.exists("res://fonts/cxuni.fnt") else null

	for r in range(MAP_RENEW_ROWS):
		var ry := MAP_RENEW_ROW_Y0 + r * MAP_RENEW_ROW_STEP
		var row_btn := Button.new()
		row_btn.name = "MapRow%d" % r
		row_btn.flat = true
		row_btn.position = Vector2(MAP_RENEW_BAR_X, ry)
		row_btn.size = Vector2(230, MAP_RENEW_ROW_STEP)
		row_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

		var bar := TextureRect.new()
		bar.name = "Bar"
		bar.position = Vector2.ZERO
		bar.size = Vector2(298, MAP_RENEW_ROW_STEP)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row_btn.add_child(bar)

		var ico := TextureRect.new()
		ico.name = "Icon"
		ico.position = Vector2(20, 0)
		ico.size = Vector2(14, 14)
		ico.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ico.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ico.texture = list_icon
		ico.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row_btn.add_child(ico)

		var lbl := Label.new()
		lbl.name = "Lbl"
		lbl.position = Vector2(36, -1)
		lbl.size = Vector2(114, 15)
		if vn_font:
			lbl.add_theme_font_override("font", vn_font)
		lbl.add_theme_font_size_override("font_size", 11)
		lbl.add_theme_color_override("font_color", Color.WHITE)
		lbl.clip_text = true
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row_btn.add_child(lbl)

		var mode_lbl := Label.new()
		mode_lbl.name = "ModeLbl"
		mode_lbl.position = Vector2(150, -1)
		mode_lbl.size = Vector2(42, 15)
		if vn_font:
			mode_lbl.add_theme_font_override("font", vn_font)
		mode_lbl.add_theme_font_size_override("font_size", 10)
		mode_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		mode_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row_btn.add_child(mode_lbl)

		var max_lbl := Label.new()
		max_lbl.name = "MaxLbl"
		max_lbl.position = Vector2(194, -1)
		max_lbl.size = Vector2(34, 15)
		if vn_font:
			max_lbl.add_theme_font_override("font", vn_font)
		max_lbl.add_theme_font_size_override("font_size", 10)
		max_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		max_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row_btn.add_child(max_lbl)

		var row_i: int = r
		row_btn.mouse_entered.connect(func() -> void:
			_map_hover_row = row_i
			_refresh_map_renew_rows(panel)
		)
		row_btn.mouse_exited.connect(func() -> void:
			if _map_hover_row == row_i:
				_map_hover_row = -1
				_refresh_map_renew_rows(panel)
		)
		row_btn.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton and ev.pressed:
				var max_sc := maxi(0, _map_tree_rows.size() - MAP_RENEW_ROWS)
				if ev.button_index == MOUSE_BUTTON_WHEEL_DOWN:
					_map_scroll_offset = clampi(_map_scroll_offset + 3, 0, max_sc)
					_refresh_map_renew_rows(panel)
				elif ev.button_index == MOUSE_BUTTON_WHEEL_UP:
					_map_scroll_offset = clampi(_map_scroll_offset - 3, 0, max_sc)
					_refresh_map_renew_rows(panel)
				elif ev.button_index == MOUSE_BUTTON_LEFT and ev.double_click:
					var idx := _map_scroll_offset + row_i
					if idx >= 0 and idx < _map_tree_rows.size():
						var rinfo: Dictionary = _map_tree_rows[idx]
						if str(rinfo.get("kind", "")) == "map":
							_selected_map = str(rinfo.get("map_code", ""))
							on_action("dialog:submit_select_map")
		)
		row_btn.pressed.connect(func() -> void:
			var idx := _map_scroll_offset + row_i
			if idx >= 0 and idx < _map_tree_rows.size():
				var rinfo: Dictionary = _map_tree_rows[idx]
				var kind: String = str(rinfo.get("kind", "map"))
				_selected_map = str(rinfo.get("map_code", ""))
				if kind == "group" and not bool(rinfo.get("expanded", false)):
					var gname: String = str(rinfo.get("group", ""))
					Session.get_map_man().set_group_expanded(gname, true)
					_rebuild_map_tree_keep_scroll()
				_update_map_info(panel, _selected_map)
				_refresh_map_renew_rows(panel)
		)
		root.add_child(row_btn)

		var tree_btn := TextureButton.new()
		tree_btn.name = "TreeBtn%d" % r
		tree_btn.position = Vector2(MAP_RENEW_TREE_X, ry - 1)
		tree_btn.size = Vector2(21, 14)
		tree_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		tree_btn.pressed.connect(func() -> void:
			var idx := _map_scroll_offset + row_i
			if idx >= 0 and idx < _map_tree_rows.size():
				var rinfo: Dictionary = _map_tree_rows[idx]
				if str(rinfo.get("kind", "")) == "group":
					Session.get_map_man().toggle_group_expanded(str(rinfo.get("group", "")))
					_rebuild_map_tree_keep_scroll()
					_refresh_map_renew_rows(panel)
		)
		root.add_child(tree_btn)

		var bm := TextureButton.new()
		bm.name = "MapRowBM%d" % r
		bm.position = Vector2(MAP_RENEW_BOOKMARK_X, ry)
		bm.size = Vector2(21, 14)
		bm.pressed.connect(func() -> void:
			var idx := _map_scroll_offset + row_i
			if idx >= 0 and idx < _map_tree_rows.size():
				var rinfo: Dictionary = _map_tree_rows[idx]
				if str(rinfo.get("kind", "")) == "map":
					var code: String = str(rinfo.get("map_code", ""))
					Session.bookmarked_maps[code] = not bool(Session.bookmarked_maps.get(code, false))
					_refresh_map_renew_rows(panel)
					if code == _selected_map:
						_update_map_info(panel, code)
		)
		root.add_child(bm)

	var vsb := VScrollBar.new()
	vsb.name = "MapRenewScroll"
	vsb.position = MAP_RENEW_SCROLL_RECT.position
	vsb.size = MAP_RENEW_SCROLL_RECT.size
	vsb.min_value = 0
	vsb.step = 1
	vsb.value_changed.connect(func(v: float) -> void:
		_map_scroll_offset = int(v)
		_refresh_map_renew_rows(panel)
	)
	root.add_child(vsb)

func _rebuild_map_tree_keep_scroll() -> void:
	var map_man := Session.get_map_man()
	_map_tree_rows = map_man.build_map_tree(_map_codes, func(c: String) -> String: return Session.get_map_name_vn(c))
	var max_sc := maxi(0, _map_tree_rows.size() - MAP_RENEW_ROWS)
	_map_scroll_offset = clampi(_map_scroll_offset, 0, max_sc)

func _refresh_map_renew_rows(panel: Control) -> void:
	var root := panel.get_node_or_null("MapRenewContainer")
	if root == null:
		return
	var vsb := root.get_node_or_null("MapRenewScroll") as VScrollBar
	if vsb:
		var max_sc := maxi(0, _map_tree_rows.size() - MAP_RENEW_ROWS)
		vsb.max_value = float(maxi(1, _map_tree_rows.size()))
		vsb.page = float(MAP_RENEW_ROWS)
		vsb.set_value_no_signal(float(clampi(_map_scroll_offset, 0, max_sc)))
	var sel_bar := SpriteDB.get_frame("Prepare/Dlg_PRE-SelMapBar_Renew", 0)
	var over_bar := SpriteDB.get_frame("Prepare/Dlg_PRE-OverMapBar_Renew", 0)
	var bm_off := SpriteDB.get_frame("Prepare/Dlg_PRE-Icon_BookMark_Renew", 0)
	var bm_on := SpriteDB.get_frame("Prepare/Dlg_PRE-Icon_BookMark_Renew", 1)
	var tree_closed := SpriteDB.get_frame("Prepare/Dlg_PRE-SelMapListIcon", 0)
	var tree_open := SpriteDB.get_frame("Prepare/Dlg_PRE-SelMapListIcon", 1)
	var map_man := Session.get_map_man()
	for r in range(MAP_RENEW_ROWS):
		var row_btn := root.get_node_or_null("MapRow%d" % r) as Button
		var tree_btn := root.get_node_or_null("TreeBtn%d" % r) as TextureButton
		var bm := root.get_node_or_null("MapRowBM%d" % r) as TextureButton
		var idx := _map_scroll_offset + r
		if idx < 0 or idx >= _map_tree_rows.size():
			if row_btn: row_btn.visible = false
			if tree_btn: tree_btn.visible = false
			if bm: bm.visible = false
			continue
		var rinfo: Dictionary = _map_tree_rows[idx]
		var kind: String = str(rinfo.get("kind", "map"))
		var code: String = str(rinfo.get("map_code", ""))
		var indent: int = int(rinfo.get("indent", 0))
		var is_group: bool = (kind == "group")
		var is_sel: bool = (not is_group and code == _selected_map) or (is_group and code == _selected_map and not bool(rinfo.get("expanded", false)))
		var is_hov: bool = (r == _map_hover_row)
		if tree_btn:
			tree_btn.visible = is_group
			if is_group:
				var tf: Dictionary = tree_open if bool(rinfo.get("expanded", false)) else tree_closed
				if not tf.is_empty():
					tree_btn.texture_normal = tf.texture
		if row_btn:
			row_btn.visible = true
			var bar := row_btn.get_node("Bar") as TextureRect
			if is_sel and not sel_bar.is_empty():
				bar.texture = sel_bar.texture
			elif is_hov and not over_bar.is_empty():
				bar.texture = over_bar.texture
			else:
				bar.texture = null
			var ico := row_btn.get_node("Icon") as TextureRect
			var theme_name: String = str(rinfo.get("theme_icon", "ThemeDefault"))
			var tf_ico := SpriteDB.get_frame("Theme/" + theme_name, 0)
			if not tf_ico.is_empty():
				ico.texture = tf_ico.texture
			ico.position.x = 20.0 + float(indent)
			var lbl := row_btn.get_node("Lbl") as Label
			lbl.position.x = 36.0 + float(indent)
			lbl.size.x = 114.0 - float(indent)
			var mode_lbl := row_btn.get_node("ModeLbl") as Label
			var max_lbl := row_btn.get_node("MaxLbl") as Label
			var col: Color = Color(1.0, 0.85, 0.01) if is_sel else Color(0.06, 1.0, 0.97)
			if is_group:
				lbl.text = "%s (%d)" % [str(rinfo.get("group", "")), int(rinfo.get("count", 0))]
				mode_lbl.text = ""
				max_lbl.text = ""
				col = Color(1.0, 0.85, 0.01) if is_sel else Color(1.0, 0.96, 0.72)
			else:
				lbl.text = Session.get_map_name_vn(code)
				var vi: Dictionary = map_man.get_map_vi_info(code)
				var spawns: int = int(vi.get("spawns", map_man.get_map_max_players(code)))
				var mg: String = str(vi.get("mode_guess", ""))
				mode_lbl.text = mg.substr(0, 7) if mg != "" else ""
				max_lbl.text = "%dP" % spawns
			lbl.add_theme_color_override("font_color", col)
			mode_lbl.add_theme_color_override("font_color", col)
			max_lbl.add_theme_color_override("font_color", col)
		if bm:
			bm.visible = not is_group
			if not is_group:
				var is_bm := bool(Session.bookmarked_maps.get(code, false))
				var bf: Dictionary = bm_on if is_bm else bm_off
				if not bf.is_empty():
					bm.texture_normal = bf.texture

func _hydrate_visible_map_icons(il: ItemList) -> void:
	if not is_instance_valid(il) or il.item_count == 0:
		return
	var hydrated: Dictionary = il.get_meta("hydrated", {})
	var vsb := il.get_v_scroll_bar()
	var total_h: float = maxf(vsb.max_value, float(il.item_count) * 27.0)
	var row_h: float = maxf(total_h / float(il.item_count), 20.0)
	var first := maxi(0, int(floor(vsb.value / row_h)) - 4)
	var vis_rows := int(ceil(il.size.y / row_h)) + 8
	var last := mini(il.item_count - 1, first + vis_rows)
	for i in range(first, last + 1):
		if hydrated.has(i):
			continue
		hydrated[i] = true
		var code := str(il.get_item_metadata(i))
		var icon := SpriteDB.get_map_icon(code if code != "" else il.get_item_text(i))
		if icon:
			il.set_item_icon(i, icon)

func _update_map_info(panel: Control, map_name: String) -> void:
	var t := panel.get_node_or_null("map_title") as Label
	if t:
		var star := "★ " if bool(Session.bookmarked_maps.get(map_name, false)) else ""
		t.text = star + Session.get_map_name_vn(map_name)
	var bm_btn := panel.get_node_or_null("map_bookmark_btn") as TextureButton
	if bm_btn:
		var bm_f := SpriteDB.get_frame("Prepare/Dlg_PRE-Icon_BookMark_Renew", 1 if bool(Session.bookmarked_maps.get(map_name, false)) else 0)
		if not bm_f.is_empty():
			bm_btn.texture_normal = bm_f.texture
	var desc_lbl := panel.get_node_or_null("map_desc") as Label
	if desc_lbl:
		var d_vn := Session.get_map_desc_vn(map_name)
		var base_desc := d_vn if d_vn != "" else "Không có mô tả."
		if Session.selected_component_id in [16, 32]:
			var ai_cls := load("res://scripts/prepare/c_prepare_strategy_ai_battle.gd")
			base_desc += "\nKỷ lục AI: %s" % ai_cls.format_ai_record(-1)
		desc_lbl.text = base_desc
		desc_lbl.size = desc_lbl.custom_minimum_size if desc_lbl.custom_minimum_size.x > 0.0 else Vector2(142, 100)
	var prev := panel.get_node_or_null("map_preview") as TextureRect
	if prev:
		var mm := SpriteDB.get_map_minimap(map_name)
		if mm:
			prev.texture = mm
	var path := SpriteDB.root.path_join("Map").path_join(map_name).path_join("map.json")
	if not FileAccess.file_exists(path):
		return
	var m: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if m is Dictionary:
		var d := panel.get_node_or_null("map_dim") as Label
		var sp := panel.get_node_or_null("map_spawns") as Label
		if d:
			d.text = "%d x %d" % [int(m.get("cols", 15)), int(m.get("rows", 13))]
		if sp:
			sp.text = str(Session.get_map_man().get_map_max_players(map_name))

func _start_login_wait(panel: Control, params: Dictionary) -> void:
	var steps := [2]
	_wait_timer = Timer.new()
	_wait_timer.wait_time = 0.25
	panel.add_child(_wait_timer)
	_wait_timer.timeout.connect(func():
		steps[0] -= 1
		var d2 := panel.get_node_or_null("wait_d2") as TextureRect
		if d2 and steps[0] >= 0:
			var f := SpriteDB.get_frame("LoginStage/Dlg_LO-WaitingNumber", steps[0])
			if not f.is_empty():
				d2.texture = f.texture
		if steps[0] <= 0:
			_wait_timer.stop()
			close_top()
			var on_done: Callable = params.get("on_done", Callable())
			if on_done.is_valid():
				on_done.call()
	)
	_wait_timer.start()

func on_action(action: String) -> void:
	if action == "dialog:close" or action == "dialog:cancel_login_wait":
		close_top()
	elif action.begins_with("dialog:open:"):
		open(action.substr(12))
	elif action.begins_with("dialog:notice:"):
		show_notice(action.substr(14))
	elif action == "dialog:check_id":
		var p: Control = _stack.back().panel
		var id_txt := (p.get_node("reg_id") as LineEdit).text.strip_edges()
		if id_txt == "":
			show_notice("Vui lòng nhập tên nhân vật trước khi kiểm tra.")
		else:
			show_notice("Tên nhân vật '%s' hợp lệ (chế độ LAN offline)." % id_txt)
	elif action == "dialog:submit_register":
		var p: Control = _stack.back().panel
		var id_txt := (p.get_node("reg_id") as LineEdit).text.strip_edges()
		var pw1 := (p.get_node("reg_pw") as LineEdit).text
		var pw2 := (p.get_node("reg_pw2") as LineEdit).text
		if id_txt == "" or pw1 == "":
			show_notice("Vui lòng nhập đầy đủ Tên nhân vật và Mật khẩu.")
		elif pw1 != pw2:
			show_notice("Mật khẩu xác nhận không khớp.")
		else:
			# TODO(db): lưu tài khoản mới vào DB khi làm backend
			close_top()
			show_notice("Đăng ký thành công '%s'! Bạn có thể đăng nhập ngay." % id_txt)
	elif action == "dialog:submit_forgot_pw":
		var p: Control = _stack.back().panel
		var id_txt := (p.get_node("pw_id") as LineEdit).text.strip_edges()
		if id_txt == "":
			show_notice("Vui lòng nhập tên tài khoản cần tìm mật khẩu.")
		else:
			# TODO(db): truy vấn khôi phục mật khẩu từ DB
			close_top()
			show_notice("Chế độ LAN offline chấp nhận mọi mật khẩu cho tài khoản '%s'." % id_txt)
	elif action.begins_with("dialog:select_mode:"):
		_apply_mode_selection(_stack.back().panel, action.substr(19))
	elif action.begins_with("dialog:select_team_arrange:"):
		_apply_team_arrange_selection(_stack.back().panel, int(action.substr(27)))
	elif action == "dialog:submit_create_room" or action == "dialog:submit_create_room_stage_clear" or action == "dialog:submit_create_room_ladder":
		var p: Control = _stack.back().panel
		var rn := (p.get_node("room_name") as LineEdit).text.strip_edges()
		var lk := p.get_node_or_null("room_lock") as CheckBox
		var pw_edit := p.get_node_or_null("room_pw") as LineEdit
		var room_pw := pw_edit.text.strip_edges() if (lk and lk.button_pressed and pw_edit) else ""
		var flow = Session.get_lobby_flow()
		var comp_id: int = flow.mode_key_to_component_id(_pending_mode)
		if action == "dialog:submit_create_room_stage_clear":
			comp_id = 14
		elif action == "dialog:submit_create_room_ladder":
			comp_id = 0
		var mode_key: String = flow.component_id_to_mode_key(comp_id)
		var mode_info := Session.get_mode_info(mode_key)
		var def_map: String = str(mode_info.get("default_map", Session.selected_map))
		var title := rn if rn != "" else "Phòng của %s" % (Session.nickname if Session.nickname != "" else "Guest")
		var host_user := {"id": int(Session.user_id) if Session.user_id.is_valid_int() else 1, "nickname": Session.nickname if Session.nickname != "" else "Player", "level": Session.level, "selected_char": Session.selected_char, "team_color_idx": Session.team_color_idx}
		var created: Dictionary = flow.create_room(Session.selected_channel_id, title, room_pw, comp_id, def_map, host_user, _pending_team_arrange)
		Session.apply_room_to_session(created)
		NetworkManager.host_room()
		close_top()
		Session.goto("prepare")
	elif action == "dialog:submit_room_password":
		var top_entry: Dictionary = _stack.back()
		var p: Control = top_entry.panel
		var rid: int = int(top_entry.params.get("room_id", -1))
		var entered_pw := (p.get_node("join_pw") as LineEdit).text.strip_edges()
		var res: Dictionary = Session.get_lobby_flow().can_join_room(rid, entered_pw)
		if not bool(res.get("ok", false)):
			show_notice(str(res.get("error", "Mật khẩu không chính xác.")))
			return
		Session.apply_room_to_session(res.get("room", {}))
		close_top()
		Session.goto("prepare")
	elif action.begins_with("dialog:ri_select_comp:"):
		_pending_ri_comp_id = int(action.substr(22))
		_refresh_room_info_preview(_stack.back().panel)
	elif action.begins_with("dialog:ri_arrange:"):
		_pending_ri_arrange = clampi(int(action.substr(18)), 0, 2)
		_refresh_room_info_preview(_stack.back().panel)
	elif action == "dialog:submit_room_info":
		var p: Control = _stack.back().panel
		var rt := (p.get_node("ri_title") as LineEdit).text.strip_edges()
		var rpw_edit := p.get_node_or_null("ri_pw") as LineEdit
		var rpriv_btn := p.get_node_or_null("ri_private") as BaseButton
		if rt != "":
			Session.room_title = rt
			var lbl := _owner_screen.get_node_or_null("RoomTitle") as Label
			if lbl:
				lbl.text = rt
		if rpw_edit != null:
			var keep_pw: bool = (rpriv_btn == null) or rpriv_btn.button_pressed
			Session.room_password = rpw_edit.text.strip_edges() if keep_pw else ""
		Session.selected_component_id = _pending_ri_comp_id
		Session.game_mode = Session.get_lobby_flow().component_id_to_mode_key(_pending_ri_comp_id)
		Session.team_arrange = _pending_ri_arrange
		var active_room: Dictionary = Session.get_lobby_flow().get_room(Session.active_room_id)
		if not active_room.is_empty():
			active_room["title"] = Session.room_title
			active_room["password"] = Session.room_password
			active_room["locked"] = Session.room_password != ""
			active_room["component_id"] = Session.selected_component_id
			active_room["mode_id"] = Session.game_mode
			active_room["team_arrange"] = Session.team_arrange
		close_top()
		if _owner_screen.has_method("on_action"):
			_owner_screen.call("on_action", "prepare:refresh_strategy")
	elif action == "dialog:map_toggle_all":
		_map_show_all = not _map_show_all
		_populate_map_list(_stack.back().panel)
	elif action == "dialog:map_show_available":
		_map_show_all = false
		_populate_map_list(_stack.back().panel)
	elif action == "dialog:map_show_all":
		_map_show_all = true
		_populate_map_list(_stack.back().panel)
	elif action == "dialog:map_toggle_bookmark":
		if _selected_map != "":
			Session.bookmarked_maps[_selected_map] = not bool(Session.bookmarked_maps.get(_selected_map, false))
			_update_map_info(_stack.back().panel, _selected_map)
	elif action == "dialog:map_cycle_theme":
		var all_mode_maps: Array[String] = []
		for mc in Session.get_maps_for_active_room(_map_show_all, ""):
			all_mode_maps.append(str(mc))
		var themes: Array[String] = Session.get_map_man().get_themes_for_maps(all_mode_maps)
		if themes.is_empty():
			_map_theme_filter = ""
		elif _map_theme_filter == "":
			_map_theme_filter = themes[0]
		else:
			var tidx: int = themes.find(_map_theme_filter)
			_map_theme_filter = "" if (tidx < 0 or tidx >= themes.size() - 1) else themes[tidx + 1]
		_populate_map_list(_stack.back().panel)
	elif action == "dialog:submit_select_map":
		if _selected_map != "":
			var flow = Session.get_lobby_flow()
			var active_room: Dictionary = flow.get_room(Session.active_room_id)
			var pcount: int = flow.get_occupied_count(active_room) if not active_room.is_empty() else (2 if Session.is_2p else 1)
			var lim: Dictionary = Session.get_map_man().check_player_limit(_selected_map, pcount)
			if not bool(lim.get("ok", true)):
				show_notice(str(lim.get("error", "Bản đồ vượt quá giới hạn người chơi.")))
				return
			Session.selected_map = _selected_map
			if not active_room.is_empty():
				active_room["map_code"] = _selected_map
			var lbl := _owner_screen.get_node_or_null("MapName") as Label
			if lbl:
				lbl.text = Session.get_map_name_vn(_selected_map)
			var mp := _owner_screen.get_node_or_null("MapPreview") as TextureRect
			if mp:
				var mm := SpriteDB.get_map_minimap(_selected_map)
				if mm:
					mp.texture = mm
		close_top()
	elif action == "dialog:tut_prev":
		_tut_page -= 1
		_refresh_tutorial(_stack.back().panel)
	elif action == "dialog:tut_next":
		_tut_page += 1
		_refresh_tutorial(_stack.back().panel)
	elif action.begins_with("dialog:tut_chapter:"):
		# 8 chapters mapped cleanly across the 20 VN tutorial pages
		var starts := [1, 4, 7, 10, 13, 15, 17, 19]
		var ch := clampi(int(action.substr(19)), 0, starts.size() - 1)
		_tut_page = starts[ch]
		_refresh_tutorial(_stack.back().panel)
	else:
		close_top()
		_owner_screen.call("on_action", action)
