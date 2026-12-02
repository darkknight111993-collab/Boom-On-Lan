extends SceneTree

const CShopItemManClass = preload("res://scripts/modes/c_shop_item_man.gd")
const CUserInventoryManClass = preload("res://scripts/modes/c_user_inventory_man.gd")
const CGOItemBoxClass = preload("res://scripts/objects/cgo_item_box.gd")
const CGOShopBomberClass = preload("res://scripts/objects/cgo_shop_bomber.gd")
const SpriteDBScript = preload("res://scripts/sprite_db.gd")

var _fails: int = 0

func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_fails += 1
		printerr("[FAIL] " + msg)
	else:
		print("[PASS] " + msg)

func _init() -> void:
	var shop := CShopItemManClass.new()
	_test_tv_s1_catalog_and_tabs(shop)
	_test_tv_s2_currency_and_search(shop)
	_test_tv_s3_pagination(shop)
	_test_tv_s4_purchase_and_funds(shop)
	_test_tv_s5_equip_and_unequip(shop)
	_test_tv_s6_loadout_to_item_box(shop)
	_test_tv_s7_serialization(shop)
	_test_tv_s8_shop_bomber_preview(shop)

	if _fails > 0:
		printerr("Shop system tests FAILED: %d" % _fails)
		quit(1)
	else:
		print("ALL SHOP SYSTEM TESTS PASSED")
		quit(0)

func _test_tv_s1_catalog_and_tabs(shop: CShopItemManClass) -> void:
	_assert(shop.catalog.size() >= 15, "TV-S1: shop_catalog.json loaded (%d items)" % shop.catalog.size())
	for tab in CShopItemManClass.VALID_TABS:
		var list: Array[Dictionary] = shop.get_items(tab)
		_assert(not list.is_empty(), "TV-S1: tab '%s' has items (%d)" % [tab, list.size()])
		for e: Dictionary in list:
			_assert(str(e.get("tab", "")) == tab, "TV-S1: item '%s' matches tab '%s'" % [str(e.get("id", "")), tab])

func _test_tv_s2_currency_and_search(shop: CShopItemManClass) -> void:
	var lucci_items: Array[Dictionary] = shop.get_items("all", "all", "lucci")
	_assert(not lucci_items.is_empty(), "TV-S2: lucci filter returns items")
	for e: Dictionary in lucci_items:
		_assert(str(e.get("currency", "")) == "lucci", "TV-S2: lucci filter excludes cash item '%s'" % str(e.get("id", "")))

	var kw_vn: Array[Dictionary] = shop.get_items("all", "all", "all", "Kim Tự Cứu")
	_assert(kw_vn.size() == 1 and str(kw_vn[0].get("id", "")) == "item_needle_10", "TV-S2: Vietnamese keyword matches Kim Tự Cứu")

	var kw_id: Array[Dictionary] = shop.get_items("all", "all", "all", "bomb_001")
	_assert(kw_id.size() == 1, "TV-S2: ASCII ID keyword matches bomb_001")

func _test_tv_s3_pagination(shop: CShopItemManClass) -> void:
	var all_items: Array[Dictionary] = shop.get_items("all")
	var p0: Dictionary = shop.get_page(all_items, 0, 8)
	_assert((p0["items"] as Array).size() == 8 and int(p0["page"]) == 0, "TV-S3: page 0 returns 8 items")
	var p_oob: Dictionary = shop.get_page(all_items, 999, 8)
	_assert(int(p_oob["page"]) == int(p_oob["total_pages"]) - 1, "TV-S3: out-of-range page clamps cleanly")
	var p_neg: Dictionary = shop.get_page(all_items, -5, 8)
	_assert(int(p_neg["page"]) == 0, "TV-S3: negative page clamps to 0")

func _test_tv_s4_purchase_and_funds(shop: CShopItemManClass) -> void:
	var inv := CUserInventoryManClass.new()
	inv.lucci = 1000
	var needle: Dictionary = shop.get_item_by_id("item_needle_10") # 500 Lucci, 10 charges
	var res1: Dictionary = inv.purchase_item(needle)
	_assert(bool(res1["ok"]) and inv.lucci == 500 and inv.get_owned_consumable_count("Item/ItemNiddle") == 10, "TV-S4: buy 500 Lucci item succeeds (lucci=500, count=10)")

	var hat: Dictionary = shop.get_item_by_id("hat_cat_01") # 2000 Lucci
	var res2: Dictionary = inv.purchase_item(hat)
	_assert(not bool(res2["ok"]) and str(res2["reason"]) == "insufficient_funds" and inv.lucci == 500, "TV-S4: insufficient funds rejected without changing balance")

func _test_tv_s5_equip_and_unequip(shop: CShopItemManClass) -> void:
	var inv := CUserInventoryManClass.new()
	var bomb1: Dictionary = shop.get_item_by_id("bomb_001")
	inv.purchase_item(bomb1)
	_assert(inv.equip_item(bomb1) and str(inv.equipped_cosmetics["bomb_skin"]) == "BombDeco/Bomb001", "TV-S5: equip bomb_skin updates equipped_cosmetics")
	inv.unequip_slot("bomb_skin")
	_assert(str(inv.equipped_cosmetics["bomb_skin"]) == "Bomb/Bomb00", "TV-S5: unequip bomb_skin restores default Bomb/Bomb00")

func _test_tv_s6_loadout_to_item_box(shop: CShopItemManClass) -> void:
	var inv := CUserInventoryManClass.new()
	inv.purchase_item(shop.get_item_by_id("item_needle_10"))
	inv.purchase_item(shop.get_item_by_id("item_dart_10"))
	inv.purchase_item(shop.get_item_by_id("item_banana_10"))
	var box := CGOItemBoxClass.new()
	inv.apply_to_bomber_item_box(box)
	_assert(box.get_needle_total_count() == 10, "TV-S6: Needle loaded into CGOItemBox (10)")
	_assert(box.get_count_by_type(21) == 10, "TV-S6: Dart loaded into CGOItemBox (10)")
	_assert(box.get_count_by_type(11, 3) == 10, "TV-S6: Banana loaded into CGOItemBox (10)")
	var bar: Array[Dictionary] = box.get_personal_bar_slots()
	_assert(bar.size() == 6 and int(bar[0]["count"]) == 10, "TV-S6: get_personal_bar_slots populated")

func _test_tv_s7_serialization(shop: CShopItemManClass) -> void:
	var inv := CUserInventoryManClass.new()
	inv.lucci = 7777
	inv.cash = 333
	var hat: Dictionary = shop.get_item_by_id("hat_cat_01")
	inv.purchase_item(hat)
	inv.equip_item(hat)
	var saved: Dictionary = inv.to_dict()

	var inv2 := CUserInventoryManClass.new()
	inv2.from_dict(saved)
	_assert(inv2.lucci == 5777 and inv2.cash == 333, "TV-S7: serialization preserves lucci/cash")
	_assert(inv2.is_owned("hat_cat_01") and str(inv2.equipped_cosmetics["hat"]) == "AvatarDeco/A02_10_0001", "TV-S7: serialization preserves owned_items & equipped_cosmetics")

func _test_tv_s8_shop_bomber_preview(shop: CShopItemManClass) -> void:
	var sdb := SpriteDBScript.new()
	sdb.name = "SpriteDB"
	root.add_child(sdb)
	var sb := CGOShopBomberClass.new()
	root.add_child(sb)
	sb.setup_preview("Character/C02", Color(1.0, 0.2, 0.2), {"hat": "", "bomb_skin": "Bomb/Bomb00"})
	sb.try_on(shop.get_item_by_id("hat_cat_01"))
	_assert(sb.cosmetics.slots[1] == "AvatarDeco/A02_10_0001" and sb.demo_action == CGOShopBomberClass.ACTION_USE_SPECIAL_ITEM, "TV-S8: try_on hat triggers UseSpecialItem")

	# Verify SetBomb, UseShield, UseSpring, UseNormalItem demo transitions & return to Wait
	sb.undo_preview()
	_assert(not sb.visible, "TV-S9: CGOShopBomber in mini-arena is hidden by default during Wait (0x7EEC02)")
	sb.try_on(shop.get_item_by_id("bomb_001"))
	_assert(sb.visible and sb.demo_action == CGOShopBomberClass.ACTION_SET_BOMB, "TV-S9: try_on bomb shows CGOShopBomber and triggers SetBomb")
	_assert(sb._preview_bomb_sprite.visible and absf(sb._preview_bomb_sprite.position.x) < 40.0, "TV-S9: preview bomb placed at bomber feet inside mini-arena")
	for _i in range(35):
		sb.tick_demo()
	_assert(sb.in_bubble and is_equal_approx(sb.sp_bubble.modulate.a, 0.5) and sb.sp_static.scale == Vector2(0.85, 0.85), "TV-S9: SetBomb explosion traps bomber in 50% translucent bubble at 85% scale")
	for _i in range(45):
		sb.tick_demo()
	_assert(sb.demo_action == CGOShopBomberClass.ACTION_WAIT and not sb.in_bubble and not sb.visible and sb.sp_static.scale == Vector2.ONE, "TV-S9: SetBomb completes 33-tick BomberLocked -> BomberRelease back to Wait (hidden)")

	sb.try_on(shop.get_item_by_id("item_shield_10"))
	_assert(sb.demo_action == CGOShopBomberClass.ACTION_USE_SHIELD, "TV-S9: try_on shield triggers UseShield")
	for _i in range(52):
		sb.tick_demo()
	_assert(sb.demo_action == CGOShopBomberClass.ACTION_WAIT, "TV-S9: UseShield completes back to Wait")

	sb.try_on(shop.get_item_by_id("item_spring_10"))
	_assert(sb.demo_action == CGOShopBomberClass.ACTION_USE_SPRING, "TV-S9: try_on spring triggers UseSpring")
	for _i in range(12):
		sb.tick_demo()
	_assert(sb.position.y < 262.0, "TV-S9: UseSpring animates upward jump arc")
	for _i in range(15):
		sb.tick_demo()
	_assert(sb.demo_action == CGOShopBomberClass.ACTION_WAIT and is_equal_approx(sb.position.y, 262.0), "TV-S9: UseSpring lands back at anchor")

	sb.try_on(shop.get_item_by_id("item_dart_10"))
	_assert(sb.demo_action == CGOShopBomberClass.ACTION_USE_NORMAL_ITEM, "TV-S9: try_on dart triggers UseNormalItem")

	_assert(shop.catalog.size() >= 1500, "TV-S9: full catalog loaded with all 845 IDDecos (%d >= 1500 items)" % shop.catalog.size())

	sb.hide_preview_cosmetics()
	_assert(not sb.cosmetics.has_any_avatar_deco(), "TV-S8: CGOShopBomber hide_preview_cosmetics strips cosmetics")
	sb.try_on(shop.get_item_by_id("hat_cat_01"))
	sb.undo_preview()
	_assert(not sb.cosmetics.has_any_avatar_deco(), "TV-S8: CGOShopBomber undo_preview restores saved state")

	# TV-S10: Shop layout parity & dynamic Assets/fx/Shop binding (Task 33)
	var pg10: Dictionary = shop.get_page(shop.get_items("special"), 0, 10)
	_assert(pg10["items"].size() == 10, "TV-S10: Shop grid page size is 10")
	_assert(not sdb.get_frame("Shop/S_TabSpecial", 3).is_empty(), "TV-S10: S_TabSpecial active frame 3 bound")
	_assert(not sdb.get_frame("Shop/S_ScrNumBack", 3).is_empty(), "TV-S10: S_ScrNumBack active frame 3 bound")
	_assert(not sdb.get_frame("Shop/S_ScrNum", 33).is_empty(), "TV-S10: S_ScrNum active digit frame 33 bound")
	_assert(not sdb.get_frame("Shop/S_MoneyCount", 0).is_empty(), "TV-S10: S_MoneyCount LCD digit 0 bound")
	_assert(not sdb.get_frame("Shop/S_DlgBuy", 0).is_empty(), "TV-S10: S_DlgBuy bound")
	_assert(not sdb.get_frame("Shop/S_DlgSearch", 0).is_empty(), "TV-S10: S_DlgSearch bound")
	_assert(not sdb.get_button_textures("Shop/S_BtBuy", 0).is_empty(), "TV-S10: S_BtBuy 4-state button bound")
	_assert(not sdb.get_button_textures("Shop/S_BtRent", 0).is_empty(), "TV-S10: S_BtRent 4-state button bound")
	_assert(not sdb.get_frame("Shop/S_Main", 0).is_empty(), "TV-S10: S_Main featured view bound")
	_assert(not sdb.get_button_textures("Shop/S_BtItemSlot01", 0).is_empty(), "TV-S10: S_BtItemSlot01 bound")
	_assert(not sdb.get_button_textures("Shop/S_BtItemSlot02", 0).is_empty(), "TV-S10: S_BtItemSlot02 bound")

	# TV-S11: UI preview z-index isolation & layer order
	_assert(sb.ui_preview_mode and sb.z_index == 0, "TV-S11: CGOShopBomber keeps z_index=0 in UI preview mode")
	_assert(sb.shadow.z_as_relative and sb.shadow.z_index == -1, "TV-S11: shadow uses relative z_index=-1 in UI preview")
	_assert(sb.sp_id_deco.z_as_relative and sb.sp_id_deco.z_index == 7, "TV-S11: sp_id_deco uses relative z_index=7 in UI preview")
	_assert(sb.sp_char_deco.z_index == 1 and sb.sp_char_deco.get_index() > sb._deco_layer.get_index(), "TV-S11: sp_char_deco renders above character body & deco layer")

	# TV-S12: Try-on continuous cosmetic animation (CharDeco, IDDeco, AvatarDeco Hurrah)
	sb.try_on(shop.get_item_by_id("hat_cat_01"))
	_assert(sb.cur_state_idx == CGOShopBomberClass.STATE_HURRAH, "TV-S12: try_on hat enters STATE_HURRAH")
	sb.try_on(shop.get_item_by_id("chardeco_wiz"))
	var cd_tex0: Texture2D = sb.sp_char_deco.texture
	for _i in range(4):
		sb.tick_demo()
	_assert(sb.sp_char_deco.visible and sb.sp_char_deco.texture != null and sb.sp_char_deco.texture != cd_tex0, "TV-S12: CharDeco advances animation frames immediately on try_on")
	sb.try_on(shop.get_item_by_id("iddeco_001"))
	_assert(sb.sp_id_deco.visible and sb.sp_id_deco.texture != null, "TV-S12: IDDeco visible in Shop preview even when name_lbl is hidden")

	sb.queue_free()
	sdb.queue_free()

	# TV-S13: Re-grouped Shop sub-tabs & CUserInventoryMan slot conflict clearing (0x8BE9E1)
	for pair: Array in [["item", "face"], ["item", "upper"], ["item", "pants"], ["item", "back"], ["item", "shoes"], ["set", "cloth"], ["set", "set_21"]]:
		var sub_items: Array[Dictionary] = shop.get_items(str(pair[0]), str(pair[1]))
		_assert(not sub_items.is_empty(), "TV-S13: group %s/%s has items (%d)" % [str(pair[0]), str(pair[1]), sub_items.size()])

	var inv_conf := CUserInventoryManClass.new()
	var pants_item: Dictionary = shop.get_items("item", "pants")[0]
	var shoes_item: Dictionary = shop.get_items("item", "shoes")[0]
	var cloth_item: Dictionary = shop.get_items("set", "cloth")[0]
	inv_conf.equip_item(pants_item)
	inv_conf.equip_item(shoes_item)
	_assert(str(inv_conf.equipped_cosmetics["pants"]) != "" and str(inv_conf.equipped_cosmetics["shoes"]) != "", "TV-S13: pants & shoes equipped")
	inv_conf.equip_item(cloth_item)
	_assert(str(inv_conf.equipped_cosmetics["cloth"]) != "" and str(inv_conf.equipped_cosmetics["pants"]) == "" and str(inv_conf.equipped_cosmetics["shoes"]) == "", "TV-S13: equipping cloth(41) clears conflicting pants(40) & shoes(60)")
	inv_conf.equip_item({"id": "cd_a", "slot_type": "char_deco", "item_code": "CharDeco/CharDeco_A0015"})
	_assert(str(inv_conf.equipped_cosmetics["cloth"]) == "" and str(inv_conf.equipped_cosmetics["char_deco"]) == "CharDeco/CharDeco_A0015", "TV-S13: CharDeco_A(0) clears conflicting cloth(41)")
	inv_conf.equip_item({"id": "hat_c02", "slot_type": "hat", "item_code": "AvatarDeco/A02_10_0001"})
	var cleared_compat: Array[String] = inv_conf.filter_incompatible_avatar_cosmetics("Character/C00")
	_assert(cleared_compat.has("hat") and str(inv_conf.equipped_cosmetics["hat"]) == "", "TV-S13: switching char to C00 clears incompatible A02 hat")

	# TV-S14: Character selector popup assets (S_DlgSelecChar_1 + S_SelChara00..15)
	var sdb_pop := SpriteDBScript.new()
	_assert(not sdb_pop.get_frame("Shop/S_DlgSelecChar_1", 0).is_empty(), "TV-S14: Shop/S_DlgSelecChar_1 popup frame bound")
	_assert(not sdb_pop.get_button_textures("Shop/S_SelChara00", 0).is_empty(), "TV-S14: Shop/S_SelChara00 button bound")
	sdb_pop.free()
