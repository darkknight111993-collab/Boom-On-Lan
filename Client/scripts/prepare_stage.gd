extends "res://scripts/screen.gd"
## CPrepareStage (CA.exe 0xe3d460, InitUI 0x6CA170, Host/Guest/Slots 0x6C36C7, BG 0x6C3C22).
## Extends screen.gd to reuse ScreenBuilder + GlobalUI/DialogManager routing while delegating
## mode-specific waiting room rules to CPrepareStrategy subclasses.

const CBomberAttrClass = preload("res://scripts/objects/cbomber_attr.gd")
const CPrepareStrategyClass = preload("res://scripts/prepare/c_prepare_strategy.gd")
const CPrepareStrategyAIBattleClass = preload("res://scripts/prepare/c_prepare_strategy_ai_battle.gd")
const CComponentAddOnAIClass = preload("res://scripts/modes/c_component_addon_ai.gd")
const CGameSlotClass = preload("res://scripts/ui/c_game_slot.gd")

var prepare_strategy: CPrepareStrategyClass = null
var _team4_buttons: Array[TextureButton] = []
var _clover_buttons: Array[TextureButton] = []
var _slot_toggle_buttons: Array[TextureButton] = []
var _ability_popup: Control = null
var _ability_popup_header: TextureRect = null
var _ability_popup_title: Label = null
var _ability_popup_pips: Control = null
var _ability_popup_body: Label = null
var _chat_tab_whole: TextureButton = null
var _chat_tab_guild: TextureButton = null
var _chat_filter := "whole"
var _auto_ready_btn: TextureButton = null
var _primary_btn: TextureButton = null
var _select_map_btn: TextureButton = null
var _room_info_btn: TextureButton = null
var _event_widget_root: Control = null
var _event_widget_group_id: int = 0
var _event_widget_map_code: String = ""
var _event_widget_tickets: int = 0
var _ai_battle_controls_root: Control = null
var _ai_char_popup_root: Control = null
var _ai_popup_slot: int = -1
var _room_num_digits: Array[TextureRect] = []
var _header_lock_icon: TextureRect = null
var _header_mode_icon: TextureRect = null
var _header_arrange_icon: TextureRect = null

func _ready() -> void:
	super._ready()
	_refresh_prepare_strategy()
	_init_extra_prepare_widgets()
	_apply_prepare_strategy_ui()
	_sync_slot_nick_outlines_and_2p_offset()

func _refresh_prepare_strategy() -> void:
	prepare_strategy = CPrepareStrategyClass.create_for_mode(Session.selected_component_id, false)

func _init_extra_prepare_widgets() -> void:
	# Locate existing primary Start/Ready, Auto-Ready, SelectMap, and RoomInfo buttons from prepare.json
	for child in get_children():
		if child is TextureButton:
			var act: String = str(child.get_meta("action", ""))
			if act == "goto:game_stage":
				_primary_btn = child
			elif act == "prepare:toggle_auto_ready" or (child.position == Vector2(719, 525)):
				_auto_ready_btn = child
			elif act == "dialog:select_map":
				_select_map_btn = child
			elif act == "dialog:room_info":
				_room_info_btn = child
		elif child is Label and child.position == Vector2(32, 63) and child.name != "RoomTitle":
			# Replaced by native Etc/Room_Num 3-digit sprite (0x6C1C40..0x6C1C7B)
			child.visible = false

	# Room header: Etc/Room_Num (29,68 step +13) & 3 Prepare/PRE_Img icons beside PRE_Bt_Roominfo (0x6C1B9E)
	_room_num_digits.clear()
	for d in range(3):
		var dr := TextureRect.new()
		dr.name = "RoomNumDigit%d" % d
		dr.position = Vector2(29 + d * 13, 68)
		dr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(dr)
		_room_num_digits.append(dr)

	_header_lock_icon = TextureRect.new()
	_header_lock_icon.name = "HeaderLockIcon"
	_header_lock_icon.position = Vector2(277, 61)
	_header_lock_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_header_lock_icon)

	_header_mode_icon = TextureRect.new()
	_header_mode_icon.name = "HeaderModeIcon"
	_header_mode_icon.position = Vector2(300, 61)
	_header_mode_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_header_mode_icon)

	_header_arrange_icon = TextureRect.new()
	_header_arrange_icon.name = "HeaderArrangeIcon"
	_header_arrange_icon.position = Vector2(323, 61)
	_header_arrange_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_header_arrange_icon)

	# 4-Team picker (PRE_SelTeam-4_00..03 @ dword_E3D620: (486,280) step +72)
	_team4_buttons.clear()
	for i in range(4):
		var tb := TextureButton.new()
		tb.name = "Team4Btn%d" % i
		tb.position = Vector2(486 + i * 72, 280)
		var bt := SpriteDB.get_button_textures("Prepare/PRE_SelTeam-4_%02d" % i, 0)
		for prop in bt.textures:
			tb.set(prop, bt.textures[prop])
		tb.visible = false
		var t_idx: int = i
		tb.pressed.connect(func() -> void:
			AudioManager.play_sfx("Bt_c_Click")
			_apply_team_selection(t_idx)
		)
		add_child(tb)
		_team4_buttons.append(tb)

	# 2-Team Clover picker (PRE_SelTeamClover_00..01 @ 0xc53244)
	_clover_buttons.clear()
	for i in range(2):
		var cb := TextureButton.new()
		cb.name = "TeamCloverBtn%d" % i
		cb.position = Vector2(486 + i * 144, 280)
		var bt := SpriteDB.get_button_textures("Prepare/PRE_SelTeamClover_%02d" % i, 0)
		for prop in bt.textures:
			cb.set(prop, bt.textures[prop])
		cb.visible = false
		var c_idx: int = i
		cb.pressed.connect(func() -> void:
			AudioManager.play_sfx("Bt_c_Click")
			_apply_team_selection(c_idx)
		)
		add_child(cb)
		_clover_buttons.append(cb)

	# PRE_Ability hover card (0x6C02E9 -> 0x6BD344 -> 0x6BCF4D -> 0x6BC136)
	_init_ability_hover_popup()

	# Chat filter tabs (sub_6829F9: PRE_Tab-L "Tán gấu toàn bộ" / PRE_Tab-R "Chat Hội")
	_chat_tab_whole = _make_sprite_btn("ChatTabWhole", "Prepare/PRE_Tab-L", Vector2(24, 384))
	var tab_w: float = float(_chat_tab_whole.texture_normal.get_width()) if (_chat_tab_whole and _chat_tab_whole.texture_normal) else 210.0
	_chat_tab_guild = _make_sprite_btn("ChatTabGuild", "Prepare/PRE_Tab-R", Vector2(24.0 + tab_w, 384))
	if _chat_tab_whole:
		_chat_tab_whole.tooltip_text = "Tán gấu toàn bộ"
		_add_tab_label(_chat_tab_whole, "Tán gấu toàn bộ", tab_w)
		_chat_tab_whole.pressed.connect(func() -> void: _set_chat_filter("whole"))
	if _chat_tab_guild:
		var tab_rw: float = float(_chat_tab_guild.texture_normal.get_width()) if _chat_tab_guild.texture_normal else 210.0
		_chat_tab_guild.tooltip_text = "Chat Hội"
		_add_tab_label(_chat_tab_guild, "Chat Hội", tab_rw)
		_chat_tab_guild.pressed.connect(func() -> void: _set_chat_filter("guild"))

	# Center & outline Slot0Nick..Slot7Nick per 0x6ceee5 (centered in 86px slot + dark outline)
	var font_out: Font = load("res://fonts/cxuni_outline.fnt")
	for slot_i in range(8):
		var nick := get_node_or_null("Slot%dNick" % slot_i) as Label
		if nick == null:
			continue
		var col_n: int = slot_i % 4
		var rx_n: float = 27.0 + float(col_n) * 106.0
		nick.position.x = rx_n + 2.0
		nick.size = Vector2(94.0, 18.0)
		nick.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nick.add_theme_font_size_override("font_size", 12)
		var out_lbl := Label.new()
		out_lbl.name = "Slot%dNickOut" % slot_i
		out_lbl.text = nick.text
		out_lbl.position = nick.position
		out_lbl.size = nick.size
		out_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if font_out:
			out_lbl.add_theme_font_override("font", font_out)
		out_lbl.add_theme_font_size_override("font_size", 12)
		out_lbl.add_theme_color_override("font_color", Color.BLACK)
		out_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(out_lbl)
		move_child(out_lbl, nick.get_index())

	# Replace generic lock overlays on slots 2..7 with exact PRE_Bt_Slot-Open / PRE_Bt_Slot-Close (sub_6C36C7)
	# Positioned from shared CGameSlot grid (0x6CF82B: Row 0 y=94, Row 1 y=239)
	var default_grid: Array[Vector2] = CGameSlotClass.get_prepare_slot_positions(0)
	_slot_toggle_buttons.clear()
	for slot_i in range(2, 8):
		var old_lock := get_node_or_null("Slot%dLockImg" % slot_i)
		if old_lock:
			old_lock.visible = false
		var sb := TextureButton.new()
		sb.name = "Slot%dToggleSprite" % slot_i
		sb.position = default_grid[slot_i]
		sb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(sb)
		_slot_toggle_buttons.append(sb)

func _make_sprite_btn(node_name: String, sprite_path: String, pos: Vector2) -> TextureButton:
	var bt := SpriteDB.get_button_textures(sprite_path, 0)
	if bt.textures.is_empty():
		return null
	var tb := TextureButton.new()
	tb.name = node_name
	tb.position = pos
	for prop in bt.textures:
		tb.set(prop, bt.textures[prop])
	add_child(tb)
	return tb

func _add_tab_label(btn: TextureButton, text_vn: String, width: float) -> void:
	var lbl := Label.new()
	lbl.name = "TabLbl"
	lbl.text = text_vn
	lbl.position = Vector2(0, 3)
	lbl.size = Vector2(width, 18)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", Color8(215, 245, 255))
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(lbl)

func _refresh_room_header_icons() -> void:
	# Room number digits via Etc/Room_Num (0x6C1C40..0x6C1C7B)
	var room_num: int = Session.active_room_id if Session.active_room_id > 0 else 119
	var digits_str := "%03d" % clampi(room_num, 0, 999)
	for d in range(mini(3, _room_num_digits.size())):
		var digit_val: int = int(digits_str.substr(d, 1))
		var df := SpriteDB.get_frame("Etc/Room_Num", digit_val)
		if not df.is_empty():
			_room_num_digits[d].texture = df.texture
	# 1) Password lock icon (0x6C1DB5: PRE_Img frame 16 @ (277, 61))
	if _header_lock_icon:
		var has_pw: bool = Session.room_password.strip_edges() != ""
		_header_lock_icon.visible = has_pw
		if has_pw:
			var lf := SpriteDB.get_frame("Prepare/PRE_Img", 16)
			if not lf.is_empty():
				_header_lock_icon.texture = lf.texture
	# 2) Game mode icon (0x6C1E34: PRE_Img @ (300, 61))
	if _header_mode_icon:
		var mf_idx: int = CPrepareStrategyClass.get_header_mode_icon_frame(Session.selected_component_id)
		_header_mode_icon.visible = (mf_idx >= 0)
		if mf_idx >= 0:
			var mf := SpriteDB.get_frame("Prepare/PRE_Img", mf_idx)
			if not mf.is_empty():
				_header_mode_icon.texture = mf.texture
	# 3) Team arrange icon (0x6C1E88: PRE_Img @ (323, 61), hidden in RPG mode 17)
	if _header_arrange_icon:
		var show_arr: bool = (Session.selected_component_id != 17)
		_header_arrange_icon.visible = show_arr
		if show_arr:
			var af_idx: int = CPrepareStrategyClass.get_header_arrange_icon_frame(Session.team_arrange)
			var af := SpriteDB.get_frame("Prepare/PRE_Img", af_idx)
			if not af.is_empty():
				_header_arrange_icon.texture = af.texture

func _sync_slot_nick_outlines_and_2p_offset() -> void:
	# Align all 8 slots via shared CGameSlot geometry (0x64FFFE / 0x64FC0B / 0x6CF82B: Row 0 y=94, Row 1 y=239)
	var is_rpg: bool = (Session.selected_component_id == 17)
	var grid: Array[Vector2] = CGameSlotClass.get_prepare_slot_positions(0)
	for slot_i in range(mini(8, grid.size())):
		CGameSlotClass.align_prepare_slot_nodes(self, slot_i, grid[slot_i], is_rpg, Session.is_2p)

func _set_chat_filter(filter_id: String) -> void:
	_chat_filter = filter_id
	if _chat_tab_whole:
		_chat_tab_whole.modulate = Color.WHITE if _chat_filter == "whole" else Color(0.75, 0.75, 0.75)
	if _chat_tab_guild:
		_chat_tab_guild.modulate = Color.WHITE if _chat_filter == "guild" else Color(0.75, 0.75, 0.75)

func _apply_prepare_strategy_ui() -> void:
	if prepare_strategy == null:
		_refresh_prepare_strategy()
	# 1. Background per sub_6C3C22
	var ch: Dictionary = Session.get_lobby_flow().get_channel(Session.selected_channel_id)
	var ch_strat: String = str(ch.get("lobby_strategy", "normal"))
	var bg_path: String = prepare_strategy.get_background_sprite(ch_strat)
	if get_child_count() > 0 and get_child(0) is TextureRect:
		var bg_rect := get_child(0) as TextureRect
		var bg_f := SpriteDB.get_frame(bg_path, 0)
		if not bg_f.is_empty():
			bg_rect.texture = bg_f.texture
	_refresh_room_header_icons()

	# 2. Enforce max_slots (e.g. 4 for StageClear/Monster) & AI Battle default slot 4 AI (0x6D3571)
	var max_slots: int = prepare_strategy.get_max_slots()
	for slot_i in range(2, 8):
		if slot_i >= max_slots:
			Session.room_slot_locked[slot_i] = true
			Session.room_slot_cosmetics[slot_i] = {}
	if prepare_strategy.strategy_id in ["ai_battle", "ca_hero"]:
		var has_any_ai := false
		for slot_i in range(4, 8):
			if not Session.get_room_slot_cosmetics(slot_i).is_empty():
				has_any_ai = true
		if not has_any_ai:
			Session.room_slot_locked[4] = false
			Session.set_room_slot_cosmetics(4, {
				"char": "Character/N01",
				"ai_char_id": 20,
				"nick": CComponentAddOnAIClass.get_npc_display_name(20),
				"team_color_idx": 1,
				"ready": true,
				"is_bot": true,
				"ai_level": 0,
			})
		for slot_i in range(4, 8):
			if Session.get_room_slot_cosmetics(slot_i).is_empty():
				Session.room_slot_locked[slot_i] = true

	# 3. Primary Start/Ready & Host-only SelectMap / RoomInfo guards per sub_6C36C7 (0x6ca8db, 0x6ca9ba, 0x6c384d)
	var is_host: bool = Session.is_room_host
	if _primary_btn:
		var sp := prepare_strategy.get_primary_button_sprite(is_host)
		var bt := SpriteDB.get_button_textures(sp, 0)
		for prop in bt.textures:
			_primary_btn.set(prop, bt.textures[prop])
	if _select_map_btn:
		_select_map_btn.disabled = (not is_host) or (not prepare_strategy.allows_map_select())
	if _room_info_btn:
		_room_info_btn.disabled = not is_host

	# 4. Auto-Ready checkbox visual state
	_refresh_auto_ready_visual()

	# 5. Team picker visibility (basic8 / team4 / clover2 / none)
	var picker_mode: String = prepare_strategy.get_team_picker_mode(Session.team_arrange)
	for i in range(8):
		var b := get_node_or_null("TeamBtn%d" % i) as Control
		if b:
			b.visible = (picker_mode == "basic8")
	for i in range(_team4_buttons.size()):
		_team4_buttons[i].visible = (picker_mode == "team4")
	for i in range(_clover_buttons.size()):
		_clover_buttons[i].visible = (picker_mode == "clover2")
	var tchk := get_node_or_null("TeamCheck") as Control
	if tchk:
		tchk.visible = (picker_mode != "none")
		if picker_mode == "team4":
			tchk.position = Vector2(486 + (Session.team_color_idx % 4) * 72 + 22, 272)
		elif picker_mode == "clover2":
			tchk.position = Vector2(486 + (Session.team_color_idx % 2) * 144 + 48, 272)
		else:
			tchk.position = Vector2(486 + Session.team_color_idx * 36 + 10, 272)

	# 6. Update slot toggle sprites + StageClear event widget
	_refresh_stage_clear_event_widget()
	_update_room_slots()

func show_stage_clear_event_widget(group_id: int, event_map_code: String, ticket_count: int = 0) -> void:
	# Mirrors CPrepareStrategyStageClear::OnEventMapInfo (0x6D5B3A) + 784B widget (0x690516 / 0x690155)
	_event_widget_group_id = group_id
	_event_widget_map_code = event_map_code
	_event_widget_tickets = maxi(0, ticket_count)
	_refresh_stage_clear_event_widget()

func _refresh_stage_clear_event_widget() -> void:
	if _event_widget_root != null and is_instance_valid(_event_widget_root):
		_event_widget_root.queue_free()
		_event_widget_root = null
	if prepare_strategy == null or prepare_strategy.strategy_id != "stage_clear":
		return
	var sc_cls := load("res://scripts/prepare/c_prepare_strategy_stage_clear.gd")
	var spec: Dictionary = sc_cls.resolve_event_widget(_event_widget_group_id)
	if spec.is_empty():
		return
	var origin: Vector2 = spec["origin"]
	_event_widget_root = Control.new()
	_event_widget_root.name = "StageClearEventWidget"
	_event_widget_root.position = Vector2.ZERO
	_event_widget_root.z_index = 60
	_event_widget_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_event_widget_root)

	var bg_f := SpriteDB.get_frame(str(spec["bg_sprite"]), 0)
	if not bg_f.is_empty():
		var bg := TextureRect.new()
		bg.position = origin
		bg.texture = bg_f.texture
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_event_widget_root.add_child(bg)

	# 3-digit ticket counter (0x6905a5..0x6905bd, max_digits=3, spacing=3)
	var cnt_pos: Vector2 = origin + Vector2(spec["count_offset"])
	var digits_str := "%03d" % clampi(_event_widget_tickets, 0, 999)
	var dx := 0.0
	for ch_i in range(digits_str.length()):
		var d := int(digits_str.substr(ch_i, 1))
		var df := SpriteDB.get_frame(str(spec["count_sprite"]), d)
		if not df.is_empty():
			var tr := TextureRect.new()
			tr.position = cnt_pos + Vector2(dx, 0)
			tr.texture = df.texture
			tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_event_widget_root.add_child(tr)
			dx += df.size.x + 3.0

	# MapShortcutButton (ID 3900 EventGolem / 3901 Antarctic)
	var btn := TextureButton.new()
	btn.name = "MapShortcutButton"
	btn.position = origin + Vector2(spec["button_offset"])
	var bt := SpriteDB.get_button_textures(str(spec["button_sprite"]), 0)
	for prop in bt.textures:
		btn.set(prop, bt.textures[prop])
	btn.disabled = not Session.is_room_host
	var gid := _event_widget_group_id
	var bid := int(spec["button_id"])
	var ev_map := _event_widget_map_code
	btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("Bt_c_Click")
		if bid == 3901 and ev_map != "" and Session.selected_map == ev_map:
			# sub_6CBDEF: clicking Antarctic button when already on Antarctic map triggers Start (3500)
			on_action("goto:game_stage")
			return
		var guard: Dictionary = sc_cls.can_select_event_map(gid, 2 if Session.is_2p else 1)
		if not bool(guard.get("ok", true)):
			dialogs.show_notice("Chế độ 2 người chơi không thể vào Golem Run!")
			return
		if ev_map != "":
			Session.selected_map = ev_map
			var mn := get_node_or_null("MapName") as Label
			if mn:
				mn.text = Session.get_map_name_vn(ev_map)
			var mp := get_node_or_null("MapPreview") as TextureRect
			if mp:
				var mm := SpriteDB.get_map_minimap(ev_map)
				if mm:
					mp.texture = mm
	)
	_event_widget_root.add_child(btn)

func _init_ability_hover_popup() -> void:
	# Exact CPrepareCharInfoPopup::Render (0x6BC136 + 0x6BD344):
	# 1P BG (PRE_Ability frame 1) & header overlay (frame 2*i+4) at (283, 58)
	_ability_popup = Control.new()
	_ability_popup.name = "CharAbilityPopup"
	_ability_popup.position = Vector2.ZERO
	_ability_popup.z_index = 120
	_ability_popup.visible = false
	_ability_popup.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := TextureRect.new()
	bg.position = Vector2(283, 58)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var af := SpriteDB.get_frame("Prepare/PRE_Ability", 1)
	if not af.is_empty():
		bg.texture = af.texture
	_ability_popup.add_child(bg)

	_ability_popup_header = TextureRect.new()
	_ability_popup_header.position = Vector2(283, 58)
	_ability_popup_header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ability_popup.add_child(_ability_popup_header)

	var font_bold: Font = load("res://fonts/cxunibold.fnt")
	var font_bold_out: Font = load("res://fonts/cxunibold_outline.fnt")
	var title_out := Label.new()
	title_out.name = "AbilityTitleOut"
	title_out.position = Vector2(316, 65)
	title_out.size = Vector2(180, 20)
	title_out.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if font_bold_out:
		title_out.add_theme_font_override("font", font_bold_out)
	title_out.add_theme_font_size_override("font_size", 12)
	title_out.add_theme_color_override("font_color", Color8(0, 48, 90))
	title_out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ability_popup.add_child(title_out)

	_ability_popup_title = Label.new()
	_ability_popup_title.position = Vector2(316, 65)
	_ability_popup_title.size = Vector2(180, 20)
	_ability_popup_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if font_bold:
		_ability_popup_title.add_theme_font_override("font", font_bold)
	_ability_popup_title.add_theme_font_size_override("font_size", 12)
	_ability_popup_title.add_theme_color_override("font_color", Color.WHITE)
	_ability_popup_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ability_popup.add_child(_ability_popup_title)

	# Stat row labels (0x6bc211..0x6bc287: y=95, 114, 133) + legend (315,166 / 400,166)
	for pair in [["Bóng", 94], ["Nước", 113], ["Tốc độ", 132]]:
		var rl := Label.new()
		rl.text = str(pair[0])
		rl.position = Vector2(298, int(pair[1]))
		rl.size = Vector2(62, 16)
		rl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		rl.add_theme_font_size_override("font_size", 10)
		rl.add_theme_color_override("font_color", Color8(0, 76, 163))
		rl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_ability_popup.add_child(rl)
	for leg in [["Cơ bản", 315], ["Tối đa", 400]]:
		var ll := Label.new()
		ll.text = str(leg[0])
		ll.position = Vector2(int(leg[1]), 166)
		ll.size = Vector2(72, 16)
		ll.add_theme_font_size_override("font_size", 10)
		ll.add_theme_color_override("font_color", Color8(0, 89, 165))
		ll.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_ability_popup.add_child(ll)

	_ability_popup_pips = Control.new()
	_ability_popup_pips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ability_popup.add_child(_ability_popup_pips)

	_ability_popup_body = Label.new()
	_ability_popup_body.position = Vector2(304, 102)
	_ability_popup_body.size = Vector2(190, 56)
	_ability_popup_body.add_theme_font_size_override("font_size", 10)
	_ability_popup_body.add_theme_color_override("font_color", Color8(0, 76, 163))
	_ability_popup_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ability_popup_body.visible = false
	_ability_popup.add_child(_ability_popup_body)
	add_child(_ability_popup)

	var slots := Session.get_char_slots()
	for i in range(slots.size()):
		var btn := get_node_or_null("CharBtn%d" % i) as TextureButton
		if btn == null:
			continue
		var idx: int = i
		btn.mouse_entered.connect(func() -> void: _show_ability_hover(idx))
		btn.mouse_exited.connect(func() -> void:
			if _ability_popup:
				_ability_popup.visible = false
		)

static func get_ability_header_frame(color_idx: int, is_2p_diff: bool = false) -> int:
	# Exact 0x6bd690..0x6bd6fc: 1P even frames 2*i+4 (4..22), 2P diff odd frames 2*i+3 (3..21)
	var base := 3 if is_2p_diff else 4
	return (base + 2 * color_idx) if (color_idx >= 0 and color_idx < 10) else base

func _show_ability_hover(slot_idx: int) -> void:
	if _ability_popup == null:
		return
	var slots := Session.get_char_slots()
	if slot_idx < 0 or slot_idx >= slots.size():
		return
	var info: Dictionary = slots[slot_idx]
	var char_code: String = str(info.get("char", "Character/C00"))
	var name_vn: String = str(info.get("name_vn", char_code))
	_ability_popup_title.text = name_vn
	var title_out := _ability_popup.get_node_or_null("AbilityTitleOut") as Label
	if title_out:
		title_out.text = name_vn
	var hf := SpriteDB.get_frame("Prepare/PRE_Ability", get_ability_header_frame(slot_idx, false))
	_ability_popup_header.texture = hf.texture if not hf.is_empty() else null

	for ch in _ability_popup_pips.get_children():
		ch.queue_free()

	if char_code.ends_with("Random"):
		_ability_popup_body.text = "Ngẫu nhiên nhân vật\n(C00..C09 + nhân vật ẩn)"
		_ability_popup_body.visible = true
	else:
		_ability_popup_body.visible = false
		var attr: CBomberAttr = CBomberAttrClass.get_attr(char_code)
		if attr != null:
			# Exact 0x6bc53c..0x6bc66e: max=frame 27 (0x1B), init=frame 26 (0x1A), x=366+10*i, y=94/113/132
			var f_max := SpriteDB.get_frame("Prepare/PRE_Ability", 27)
			var f_init := SpriteDB.get_frame("Prepare/PRE_Ability", 26)
			var rows := [
				[attr.bomb_init, attr.bomb_max, 94],
				[attr.power_init, attr.power_max, 113],
				[attr.speed_init, attr.speed_max, 132],
			]
			for r in rows:
				var r_init: int = mini(int(r[0]), 10)
				var r_max: int = mini(int(r[1]), 10)
				var ry: int = int(r[2])
				if not f_max.is_empty():
					for p in range(r_max):
						var tr := TextureRect.new()
						tr.texture = f_max.texture
						tr.position = Vector2(366 + p * 10, ry)
						tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
						_ability_popup_pips.add_child(tr)
				if not f_init.is_empty():
					for p in range(r_init):
						var tr := TextureRect.new()
						tr.texture = f_init.texture
						tr.position = Vector2(366 + p * 10, ry)
						tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
						_ability_popup_pips.add_child(tr)
	_ability_popup.visible = true

func _refresh_auto_ready_visual() -> void:
	if _auto_ready_btn == null:
		return
	# Exact sub_6C3A62: frame 4 when AutoReady ON, frame 0 when OFF
	var frame_idx := 4 if Session.auto_ready else 0
	var f := SpriteDB.get_frame("Prepare/PRE_Bt_CheckBox", frame_idx)
	if not f.is_empty():
		_auto_ready_btn.texture_normal = f.texture
	_auto_ready_btn.tooltip_text = "Tự động sẵn sàng: BẬT" if Session.auto_ready else "Tự động sẵn sàng: TẮT"

func _apply_team_selection(team_idx: int) -> void:
	super._apply_team_selection(team_idx)
	if prepare_strategy != null:
		_apply_prepare_strategy_ui()
	_sync_slot_nick_outlines_and_2p_offset()

func _on_prepare_slot_clicked(slot_idx: int) -> void:
	if not Session.is_room_host:
		return
	if prepare_strategy != null and prepare_strategy.strategy_id in ["ai_battle", "ca_hero"] and slot_idx >= 4 and slot_idx <= 7:
		var human_cnt: int = 1 + (1 if Session.is_2p else 0)
		for hi in range(2, 4):
			if not Session.get_room_slot_cosmetics(hi).is_empty():
				human_cnt += 1
		var ai_cnt: int = 0
		for ai_i in range(4, 8):
			if not Session.get_room_slot_cosmetics(ai_i).is_empty():
				ai_cnt += 1
		var paired_top: int = slot_idx - 4
		var paired_occ: bool = (paired_top == 0) or (paired_top == 1 and Session.is_2p) or (paired_top >= 2 and not Session.get_room_slot_cosmetics(paired_top).is_empty())
		var slot_has_ai: bool = not Session.get_room_slot_cosmetics(slot_idx).is_empty()
		var res: Dictionary = CPrepareStrategyAIBattleClass.validate_ai_slot_toggle(
			slot_idx, slot_has_ai, paired_occ, human_cnt, ai_cnt, Session.team_arrange
		)
		if not bool(res.get("ok", false)):
			var err_key: String = str(res.get("error", ""))
			if err_key == CPrepareStrategyAIBattleClass.ERR_CANNOT_CLOSE_SLOT:
				dialogs.show_notice("Không thể khóa ô AI này (số AI không được ít hơn số người chơi)!")
			elif err_key == CPrepareStrategyAIBattleClass.ERR_CANNOT_OPEN_SLOT:
				dialogs.show_notice("Không thể mở thêm ô AI trong chế độ đội hiện tại!")
			return
		var act: String = str(res.get("action", ""))
		if act == "close_ai":
			Session.room_slot_cosmetics[slot_idx] = {}
			Session.room_slot_locked[slot_idx] = true
			if _ai_popup_slot == slot_idx:
				_close_ai_char_popup()
		elif act == "open_ai":
			var cid: int = 20 + (slot_idx - 4)
			Session.room_slot_locked[slot_idx] = false
			Session.set_room_slot_cosmetics(slot_idx, {
				"char": CPrepareStrategyAIBattleClass.ai_char_id_to_code(cid),
				"ai_char_id": cid,
				"nick": CComponentAddOnAIClass.get_npc_display_name(cid),
				"team_color_idx": 1,
				"ready": true,
				"is_bot": true,
				"ai_level": 0,
			})
		_update_room_slots()
		return
	super._on_prepare_slot_clicked(slot_idx)

func _update_room_slots() -> void:
	super._update_room_slots()
	if prepare_strategy == null:
		return
	# Hide static placeholder "Bot Bazzi" in Slot 1 for AI Battle / CAHero / StageClear when 1P solo
	var hide_slot1_placeholder: bool = (
		not Session.is_2p
		and Session.get_room_slot_cosmetics(1).is_empty()
		and prepare_strategy.strategy_id in ["ai_battle", "ca_hero", "stage_clear"]
	)
	for child in get_children():
		if child is CanvasItem and child.name.begins_with("Slot1"):
			child.visible = not hide_slot1_placeholder
	_sync_slot_nick_outlines_and_2p_offset()
	var is_host: bool = Session.is_room_host
	for idx in range(_slot_toggle_buttons.size()):
		var slot_i: int = idx + 2
		var sb: TextureButton = _slot_toggle_buttons[idx]
		var occupied: bool = not Session.get_room_slot_cosmetics(slot_i).is_empty()
		var locked: bool = Session.room_slot_locked[slot_i]
		sb.visible = is_host and not occupied
		if sb.visible:
			var sp: String = prepare_strategy.get_slot_toggle_sprite(locked, slot_i)
			var bt := SpriteDB.get_button_textures(sp, 0)
			for prop in bt.textures:
				sb.set(prop, bt.textures[prop])
		var old_lock := get_node_or_null("Slot%dLockImg" % slot_i)
		if old_lock:
			old_lock.visible = false
	_refresh_ai_battle_controls()

func _refresh_ai_battle_controls() -> void:
	if _ai_battle_controls_root != null and is_instance_valid(_ai_battle_controls_root):
		_ai_battle_controls_root.queue_free()
		_ai_battle_controls_root = null
	if prepare_strategy == null or prepare_strategy.strategy_id not in ["ai_battle", "ca_hero"]:
		_close_ai_char_popup()
		return
	_ai_battle_controls_root = Control.new()
	_ai_battle_controls_root.name = "AIBattleControls"
	_ai_battle_controls_root.position = Vector2.ZERO
	_ai_battle_controls_root.z_index = 65
	_ai_battle_controls_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_ai_battle_controls_root)

	var is_host: bool = Session.is_room_host
	for slot_i in range(CPrepareStrategyAIBattleClass.AI_SLOT_MIN, CPrepareStrategyAIBattleClass.AI_SLOT_MAX + 1):
		var eq: Dictionary = Session.get_room_slot_cosmetics(slot_i)
		if eq.is_empty():
			continue
		var layout: Dictionary = CPrepareStrategyAIBattleClass.get_ai_slot_controls_layout(slot_i)
		var ai_level: int = int(eq.get("ai_level", 0))
		var rank_idx: int = maxi(0, CPrepareStrategyAIBattleClass.level_to_rank_index(ai_level))
		var flag_f := SpriteDB.get_frame(str(layout["lev_flag_sprite"]), 0)
		if not flag_f.is_empty():
			var flag_tr := TextureRect.new()
			flag_tr.name = "AILevFlag%d" % slot_i
			# Exact CRenderD3D9 (sub_68B7A0): draw_pos = slot_base - sprite_offset ((27,239) - (-55,-20) = (82,259))
			flag_tr.position = Vector2(layout["slot_base"]) - Vector2(flag_f.offset)
			flag_tr.texture = flag_f.texture
			flag_tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_ai_battle_controls_root.add_child(flag_tr)
			var lv_lbl := Label.new()
			lv_lbl.text = str(rank_idx + 1)
			lv_lbl.position = Vector2(13, 36)
			lv_lbl.size = Vector2(24, 16)
			lv_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			lv_lbl.add_theme_font_size_override("font_size", 11)
			lv_lbl.add_theme_color_override("font_color", Color.WHITE)
			lv_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			flag_tr.add_child(lv_lbl)
		if not is_host:
			continue
		var s_idx: int = slot_i
		var btn_up := _make_ai_btn("AILevUp%d" % slot_i, str(layout["lev_up_sprite"]), Vector2(layout["lev_up"]))
		if btn_up:
			btn_up.pressed.connect(func() -> void: _on_ai_level_step(s_idx, 1))
		var btn_dn := _make_ai_btn("AILevDown%d" % slot_i, str(layout["lev_down_sprite"]), Vector2(layout["lev_down"]))
		if btn_dn:
			btn_dn.pressed.connect(func() -> void: _on_ai_level_step(s_idx, -1))
		var btn_ch := _make_ai_btn("AICharSel%d" % slot_i, str(layout["char_sel_sprite"]), Vector2(layout["char_sel"]))
		if btn_ch:
			btn_ch.pressed.connect(func() -> void: _open_ai_char_popup(s_idx))

func _make_ai_btn(node_name: String, sprite_path: String, pos: Vector2) -> TextureButton:
	var bt := SpriteDB.get_button_textures(sprite_path, 0)
	if bt.textures.is_empty():
		return null
	var tb := TextureButton.new()
	tb.name = node_name
	# Exact CRenderD3D9 (sub_68B7A0): apply SpriteDB padded button origin (-offset)
	tb.position = pos + Vector2(bt.get("origin", Vector2.ZERO))
	for prop in bt.textures:
		tb.set(prop, bt.textures[prop])
	_ai_battle_controls_root.add_child(tb)
	return tb

func _on_ai_level_step(slot_i: int, delta: int) -> void:
	AudioManager.play_sfx("Bt_c_Click")
	var eq: Dictionary = Session.get_room_slot_cosmetics(slot_i).duplicate(true)
	if eq.is_empty():
		return
	var cur_level: int = int(eq.get("ai_level", 0))
	var max_unlocked: int = int(eq.get("ai_max_level", 4))
	var res: Dictionary = CPrepareStrategyAIBattleClass.step_ai_level(cur_level, delta, max_unlocked)
	if not bool(res.get("ok", false)):
		if str(res.get("error", "")) == CPrepareStrategyAIBattleClass.ERR_CANNOT_OPEN_NEXT_LEVEL:
			dialogs.show_notice("Chưa mở khóa cấp độ AI tiếp theo!")
		return
	eq["ai_level"] = int(res["level"])
	Session.set_room_slot_cosmetics(slot_i, eq)
	_update_room_slots()

func _close_ai_char_popup() -> void:
	_ai_popup_slot = -1
	if _ai_char_popup_root != null and is_instance_valid(_ai_char_popup_root):
		_ai_char_popup_root.queue_free()
		_ai_char_popup_root = null

func _open_ai_char_popup(slot_i: int) -> void:
	AudioManager.play_sfx("Bt_c_Click")
	if _ai_popup_slot == slot_i:
		_close_ai_char_popup()
		return
	_close_ai_char_popup()
	_ai_popup_slot = slot_i
	var is_s2: bool = prepare_strategy != null and (prepare_strategy.strategy_id == "ca_hero" or int(prepare_strategy.get("ai_season")) >= 1)
	var layout: Dictionary = CPrepareStrategyAIBattleClass.get_popup_layout(slot_i, 2 if is_s2 else 1)
	var anchor: Vector2 = layout["anchor"]

	_ai_char_popup_root = Control.new()
	_ai_char_popup_root.name = "AICharSelectPopup"
	_ai_char_popup_root.position = Vector2.ZERO
	_ai_char_popup_root.z_index = 110
	_ai_char_popup_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_ai_char_popup_root)

	var bg_f := SpriteDB.get_frame(str(layout["dlg_sprite"]), 0)
	var bg_size := Vector2(220, 140)
	if not bg_f.is_empty():
		bg_size = bg_f.size
		var bg := TextureRect.new()
		bg.position = anchor
		bg.texture = bg_f.texture
		bg.mouse_filter = Control.MOUSE_FILTER_STOP
		_ai_char_popup_root.add_child(bg)

	var close_bt := SpriteDB.get_button_textures(str(layout["close_btn_sprite"]), 0)
	if not close_bt.textures.is_empty():
		var cbtn := TextureButton.new()
		cbtn.name = "AICharPopupClose"
		cbtn.position = anchor + Vector2(layout.get("close_btn_offset", Vector2(21, 109))) + Vector2(close_bt.get("origin", Vector2.ZERO))
		for prop in close_bt.textures:
			cbtn.set(prop, close_bt.textures[prop])
		cbtn.pressed.connect(func() -> void: _close_ai_char_popup())
		_ai_char_popup_root.add_child(cbtn)

	# Season 2 Gage & Count widgets (0x6BB9D1: AIBattleSeason2_Gage / AIBattleSeason2_Count)
	if is_s2:
		var gage_f := SpriteDB.get_frame(str(layout["gage_sprite"]), 0)
		if not gage_f.is_empty():
			var gage := TextureRect.new()
			gage.name = "AIS2Gage"
			gage.position = anchor + Vector2(12, bg_size.y - gage_f.size.y - 8)
			gage.texture = gage_f.texture
			gage.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_ai_char_popup_root.add_child(gage)
		var cnt_f := SpriteDB.get_frame(str(layout["count_sprite"]), 0)
		if not cnt_f.is_empty():
			var cnt := TextureRect.new()
			cnt.name = "AIS2Count"
			cnt.position = anchor + Vector2(bg_size.x - cnt_f.size.x - 12, bg_size.y - cnt_f.size.y - 8)
			cnt.texture = cnt_f.texture
			cnt.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_ai_char_popup_root.add_child(cnt)

	var cur_eq: Dictionary = Session.get_room_slot_cosmetics(slot_i)
	var cur_cid: int = int(cur_eq.get("ai_char_id", CPrepareStrategyAIBattleClass.AI_CHAR_ID_MIN))
	var unlocked_cids: Array[int] = CPrepareStrategyAIBattleClass.get_unlocked_ai_chars(int(cur_eq.get("player_wins", 999)))
	var char_sprites: Array = layout["char_sprites"]
	var hid_sprites: Array = layout["hid_sprites"]
	var char_ids: Array = layout.get("char_ids", [])
	var char_positions: Array = layout.get("char_positions", [])
	var over_offsets: Array = layout.get("select_over_offsets", [])
	var lock_f := SpriteDB.get_frame(str(layout["lock_sprite"]), 0) if str(layout["lock_sprite"]) != "" else {}
	var over_f := SpriteDB.get_frame(str(layout["select_over_sprite"]), 0) if str(layout["select_over_sprite"]) != "" else {}

	for i in range(char_sprites.size()):
		var cid: int = int(char_ids[i]) if i < char_ids.size() else (CPrepareStrategyAIBattleClass.AI_CHAR_ID_MIN + i)
		var is_unlocked: bool = unlocked_cids.has(cid)
		var sp_path: String = str(char_sprites[i]) if is_unlocked else (str(hid_sprites[i]) if i < hid_sprites.size() and str(hid_sprites[i]) != "" else str(char_sprites[i]))
		var cbt := SpriteDB.get_button_textures(sp_path, 0)
		if cbt.textures.is_empty():
			continue
		var rel_pos: Vector2 = Vector2(char_positions[i]) if i < char_positions.size() else Vector2(6 + (i % 2) * 68, 9 + (i / 2) * 46)
		var cell_pos := anchor + rel_pos + Vector2(cbt.get("origin", Vector2.ZERO))
		var row_idx: int = i / 4
		if is_unlocked and cid == cur_cid and not over_f.is_empty() and row_idx < over_offsets.size():
			var ov := TextureRect.new()
			ov.position = anchor + Vector2(over_offsets[row_idx])
			ov.texture = over_f.texture
			ov.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_ai_char_popup_root.add_child(ov)
		var cb := TextureButton.new()
		cb.name = "AICharOpt%d" % i
		cb.position = cell_pos
		cb.disabled = not is_unlocked
		for prop in cbt.textures:
			cb.set(prop, cbt.textures[prop])
		var s_idx: int = slot_i
		cb.pressed.connect(func() -> void:
			AudioManager.play_sfx("Bt_c_Click")
			var eq: Dictionary = Session.get_room_slot_cosmetics(s_idx).duplicate(true)
			eq["ai_char_id"] = cid
			eq["char"] = CPrepareStrategyAIBattleClass.ai_char_id_to_code(cid)
			eq["nick"] = CComponentAddOnAIClass.get_npc_display_name(cid)
			eq["is_bot"] = true
			Session.set_room_slot_cosmetics(s_idx, eq)
			_close_ai_char_popup()
			_update_room_slots()
		)
		_ai_char_popup_root.add_child(cb)
		if not is_unlocked and not lock_f.is_empty():
			var lk := TextureRect.new()
			lk.position = cell_pos + Vector2(4, 4)
			lk.texture = lock_f.texture
			lk.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_ai_char_popup_root.add_child(lk)

func _collect_active_team_ids() -> Array[int]:
	var teams: Array[int] = [Session.team_color_idx]
	if Session.is_2p or prepare_strategy.requires_multiple_teams():
		teams.append(Session.user2_team_color_idx)
	for slot_i in range(2, 8):
		var eq: Dictionary = Session.get_room_slot_cosmetics(slot_i)
		if not eq.is_empty():
			teams.append(int(eq.get("team_color_idx", slot_i % 8)))
	return teams

func on_action(action: String) -> void:
	if action == "prepare:toggle_auto_ready":
		Session.auto_ready = not Session.auto_ready
		if Session.auto_ready and not Session.is_room_host:
			Session.local_ready = true
			_update_room_slots()
		_refresh_auto_ready_visual()
		return
	if action == "prepare:refresh_strategy":
		_refresh_prepare_strategy()
		_apply_prepare_strategy_ui()
		_sync_slot_nick_outlines_and_2p_offset()
		return
	if action == "goto:game_stage":
		if prepare_strategy == null:
			_refresh_prepare_strategy()
		if not Session.is_room_host:
			Session.local_ready = not Session.local_ready
			_update_room_slots()
			return
		var map_gid: int = Session.get_map_man().get_map_group_id(Session.selected_map)
		var check: Dictionary = prepare_strategy.validate_start(_collect_active_team_ids(), Session.is_room_host, true, map_gid, Session.team_arrange)
		if not bool(check.get("ok", false)):
			dialogs.show_notice(str(check.get("error", "Không thể bắt đầu trận đấu!")))
			return
		if NetworkManager.is_host:
			NetworkManager.start_match()
		else:
			Session.goto("game_stage")
		return
	super.on_action(action)
