class_name CGameItemMan
extends RefCounted

## Match-level map item & ground-trap manager (CA.exe CItemMan @ 0xe48008 -> CGameItemMan @ 0xe47fec).
## Coordinates:
## - 1000-slot runtime item table (0x89DB3A / 0x89D56E / 0x89AF2C / 0x89B014)
## - CPlayMap CGOItem grid lifecycle (0x71F9C2 / 0x725E7F / 0x71FC77)
## - Pickup routing & passive ability dispatch (0x89D093 / 0x89CAC8 / 0x89C202 / 0x89B587)
## - Death-drop shuffle (0x89C7B1) & hit-drop priority (0x89C8C2)
## - Ground trap placement/trigger/execution (0x5BFE98 / 0x59AA2B / 0x89B145 / 0x89B623)

const CGOTileGroundClass = preload("res://scripts/objects/cgo_tile_ground.gd")
const CTileInfoClass = preload("res://scripts/objects/ctile_info.gd")
const CGOItemClass = preload("res://scripts/objects/cgo_item.gd")
const CItemAttrClass = preload("res://scripts/objects/citem_attr.gd")

const MAX_RUNTIME_SLOTS := 1000 # 0..999 (0x3E7 guard in 0x89AF2C / 0x89B014)
const MAX_INITIAL_ITEMS := 600 # 0x258 cap in sub_89AEA3
const RANDOM_ARRAY_SIZE := 32768 # 0x8000 slots in RandomItemArray (0x8C2DCB / 0x8C287F / 0x8C28BF)
const CHANNEL_TYPE_NOVICE := 1 # Tập Sự channel (sub_8C11D1: bans curses/mounts in random drops)
const CHANNEL_TYPE_RPG := 130 # 0x82 RPG channel (sub_8C11D1: bans curses/mounts/RedDevil in random & cell_items)
const ZOMBIE_ROLLER_PCT: Array[int] = [13, 25, 38, 50, 63, 75, 88, 100] # 0x8C23C1 for 1..8 players
const OWNER_NONE := -1 # 0x80000000 in CA.exe
const OWNER_SYSTEM := 19 # Burn/system claim in sub_89D093 @ 0x89d13b
const BOND_DURATION_TICKS := 400 # 12s @ 30ms (sub_597233)
const SKELETON_DURATION_TICKS := 400 # 12s = 12 * 1000 / 30 (0x5A20B6 / 0x5A2100)
const MOONWALK_DURATION_TICKS := 144 # 4.32s (0x59F3CC)
const SUPERMAN_DURATION_TICKS := 144 # 4.32s (0x599A24)
const HOLLOW_GOGGLE_DURATION_TICKS := 244 # 7.32s (0x597134 / 0x5971FD)
const BLACK_DEVIL_DURATION_MS := 6000 # sub_89B587 @ 0x89b613
const SFX_SKELETON_START_ID := 40 # sub_59966A @ 0x5996ba
const SFX_SKELETON_END_ID := 39 # sub_59966A @ 0x599711
const SFX_HIT_DROP_ID := 60 # sub_89C8C2 @ 0x89c9cb
const SFX_SUPERMAN_START_ID := 150 # sub_599A24 @ 0x599a5f
const SFX_SUPERMAN_END_ID := 149 # sub_599A24 @ 0x599aac
const SFX_BLACK_DEVIL_ID := 196 # sub_89B587 @ 0x89b5b6

var runtime_slots: Array[Dictionary] = []
var grid_items: Dictionary = {} # Vector2i -> CGOItem (mirrors CPlayMap CGOItem[101x101] @ 0x71F9C2)
var ground_traps: Dictionary = {} # Vector2i -> {tile: CGOTileGround, sprite: Sprite2D}
var random_item_array: PackedInt32Array = PackedInt32Array() # Prefix of 0x8000 RandomItemArray (0x8C20A1)
var total_random_slots: int = 0
var item_drop_rate: int = 100
var map_item_overrides: Dictionary = {} # attr_id: int -> override weight: int
var _next_uid: int = 0
var last_sfx_id: int = -1
var last_blackout_ms: int = 0
var last_green_devil_drop_uid: int = -1

func _init() -> void:
	_init_runtime_slots()

func _init_runtime_slots() -> void:
	runtime_slots.clear()
	runtime_slots.resize(MAX_RUNTIME_SLOTS)
	for i in range(MAX_RUNTIME_SLOTS):
		runtime_slots[i] = {
			"is_active": false,
			"owner_id": OWNER_NONE,
			"attr_id": -1,
			"col": 0,
			"row": 0,
		}
	_next_uid = 0

func clear() -> void:
	reset_match()

func reset_match() -> void:
	# From CItemMan::InitMatch (0x89D56E)
	for entry in ground_traps.values():
		var t: Variant = entry.get("tile", null)
		if is_instance_valid(t):
			t.free()
		var sp: Variant = entry.get("sprite", null)
		if is_instance_valid(sp):
			(sp as Node).queue_free()
	ground_traps.clear()
	for it in grid_items.values():
		if is_instance_valid(it):
			if (it as Node).is_inside_tree():
				(it as Node).queue_free()
			else:
				(it as Node).free()
	grid_items.clear()
	random_item_array = PackedInt32Array()
	total_random_slots = 0
	item_drop_rate = 100
	map_item_overrides.clear()
	_init_runtime_slots()
	last_sfx_id = -1
	last_blackout_ms = 0
	last_green_devil_drop_uid = -1

func alloc_uid() -> int:
	for offset in range(MAX_RUNTIME_SLOTS):
		var idx: int = (_next_uid + offset) % MAX_RUNTIME_SLOTS
		var slot: Dictionary = runtime_slots[idx]
		if not bool(slot.is_active) and int(slot.owner_id) == OWNER_NONE:
			_next_uid = (idx + 1) % MAX_RUNTIME_SLOTS
			return idx
	var fallback: int = _next_uid
	_next_uid = (_next_uid + 1) % MAX_RUNTIME_SLOTS
	return fallback

func register_map_item(uid: int, attr_id: int, col: int, row: int) -> bool:
	# From sub_89AF2C + sub_89AF70 + sub_89B56A
	if uid < 0 or uid >= MAX_RUNTIME_SLOTS:
		return false
	var slot: Dictionary = runtime_slots[uid]
	slot.attr_id = attr_id
	slot.is_active = true
	slot.owner_id = OWNER_NONE
	slot.col = col
	slot.row = row
	return true

func move_slot_pos(uid: int, col: int, row: int) -> void:
	# From sub_89B56A (called when CGOTileMoveAbleBox is pushed @ 0x5C0682)
	if uid < 0 or uid >= MAX_RUNTIME_SLOTS:
		return
	var slot: Dictionary = runtime_slots[uid]
	slot.col = col
	slot.row = row

static func is_item_banned(channel_type: int, attr_id: int, is_cell_item: bool = false) -> bool:
	# From sub_8C11D1: channel_type item ban filter (1 = Novice/Tập Sự, 130 = 0x82 RPG)
	if channel_type == CHANNEL_TYPE_NOVICE:
		return (not is_cell_item) and (attr_id == 7 or attr_id == 8 or attr_id == 11 or attr_id == 34 or attr_id == 36 or attr_id == 38)
	if channel_type == CHANNEL_TYPE_RPG:
		return attr_id == 7 or attr_id == 8 or attr_id == 11 or attr_id == 112 or (attr_id >= 34 and attr_id <= 46)
	return false

func build_map_item_table(map_data: Dictionary, mode_flag: int = 0, map_name: String = "", player_count: int = 0) -> int:
	# From CItemMan::InitMatch (0x89D56E) + sub_8C20A1 + sub_8C23C1 + sub_8C287F
	CItemAttrClass.load_data()
	map_item_overrides.clear()
	item_drop_rate = int(map_data.get("item_drop_rate", 100))
	for entry in map_data.get("items", map_data.get("drops", [])):
		if not entry is Dictionary:
			continue
		var item_name: String = str(entry.get("name", entry.get("item", "")))
		var attr_id: int = CItemAttrClass.get_item_attr_id(item_name)
		if attr_id != -1:
			map_item_overrides[attr_id] = int(entry.get("weight", 0))
	# Zombie mode Roller scaling (0x8C23C1)
	if map_name.begins_with("Zombie") and map_item_overrides.has(2):
		var rw: int = int(map_item_overrides[2])
		if rw > 0 and player_count >= 1 and player_count <= ZOMBIE_ROLLER_PCT.size():
			map_item_overrides[2] = int(rw * ZOMBIE_ROLLER_PCT[player_count - 1] / 100)
	var item_count: int = CItemAttrClass.get_item_count()
	var buf := PackedInt32Array()
	var total: int = 0
	for attr_id in range(item_count):
		if is_item_banned(mode_flag, attr_id, false):
			continue
		var w: int = int(CItemAttrClass.get_item_default_weight(attr_id) * item_drop_rate / 100)
		if map_item_overrides.has(attr_id):
			w = int(map_item_overrides[attr_id])
		if w > 0:
			if total + w >= RANDOM_ARRAY_SIZE:
				break
			var start_idx: int = total
			total += w
			buf.resize(total)
			for k in range(start_idx, total):
				buf[k] = attr_id
	random_item_array = buf
	total_random_slots = total
	return total_random_slots

func get_random_item_at(idx: int) -> int:
	# From sub_8C28BF: returns attr_id or -1 (empty) if idx >= total_random_slots
	if idx < 0 or idx >= RANDOM_ARRAY_SIZE or idx >= total_random_slots:
		return -1
	return random_item_array[idx]

func roll_random_item(rng: RandomNumberGenerator = null) -> int:
	# From sub_89B521: rand() % 0x8000 -> RandomItemArray[idx] (returns -1 when empty)
	var idx: int = rng.randi_range(0, RANDOM_ARRAY_SIZE - 1) if rng != null else (randi() % RANDOM_ARRAY_SIZE)
	return get_random_item_at(idx)

func roll_guaranteed_item(rng: RandomNumberGenerator = null) -> int:
	# From sub_89B545: rand() % total_random_slots -> RandomItemArray[idx]
	if total_random_slots <= 0:
		return -1
	var idx: int = rng.randi_range(0, total_random_slots - 1) if rng != null else (randi() % total_random_slots)
	return random_item_array[idx]

func allocate_initial_map_items(
	map_data: Dictionary,
	breakable_cells: Array[Vector2i],
	mode_flag: int = 0,
	map_name: String = "",
	player_count: int = 0,
	rng: RandomNumberGenerator = null
) -> Dictionary:
	# From CPlayMap::ApplyInitialItems (0x729F44) + sub_89AEA3 (600-item cap)
	build_map_item_table(map_data, mode_flag, map_name, player_count)
	var breakable_set: Dictionary = {}
	for gp in breakable_cells:
		breakable_set[gp] = true
	var box_items: Dictionary = {} # Vector2i -> {uid, attr_id, name}
	var open_items: Array[Dictionary] = [] # [{cell, uid, attr_id, name}]
	var allocated: int = 0
	for ci in map_data.get("cell_items", []):
		if allocated >= MAX_INITIAL_ITEMS:
			break
		if not ci is Dictionary or ci.get("name") == null:
			continue
		var attr_id: int = CItemAttrClass.get_item_attr_id(str(ci.name))
		if attr_id == -1 or is_item_banned(mode_flag, attr_id, true):
			continue
		var chance: int = int(ci.get("chance", 100))
		var roll: int = rng.randi_range(0, 99) if rng != null else (randi() % 100)
		if roll >= chance:
			continue
		var gp := Vector2i(int(ci.x), int(ci.y))
		var uid: int = alloc_uid()
		register_map_item(uid, attr_id, gp.x, gp.y)
		allocated += 1
		var code: String = str(CItemAttrClass.get_item_by_id(attr_id).get("code", str(ci.name)))
		if breakable_set.has(gp):
			box_items[gp] = {"uid": uid, "attr_id": attr_id, "name": code}
		else:
			open_items.append({"cell": gp, "uid": uid, "attr_id": attr_id, "name": code})
	for gp in breakable_cells:
		if allocated >= MAX_INITIAL_ITEMS:
			break
		if box_items.has(gp):
			continue
		var attr_id: int = roll_random_item(rng)
		if attr_id == -1:
			continue
		var uid: int = alloc_uid()
		register_map_item(uid, attr_id, gp.x, gp.y)
		allocated += 1
		var code: String = str(CItemAttrClass.get_item_by_id(attr_id).get("code", ""))
		box_items[gp] = {"uid": uid, "attr_id": attr_id, "name": code}
	return {"box_items": box_items, "open_items": open_items}

func claim_item(uid: int, eater_id: int) -> bool:
	# From sub_89B014: clears is_active and records owner_id
	if uid < 0 or uid >= MAX_RUNTIME_SLOTS:
		return false
	var slot: Dictionary = runtime_slots[uid]
	if not bool(slot.is_active):
		return false
	slot.is_active = false
	slot.owner_id = eater_id
	return true

func spawn_grid_item(
	gp: Vector2i,
	item_code: String,
	delay_ticks: int = 0,
	start_pos: Vector2 = Vector2(-1.0, -1.0),
	lifetime_ticks: int = -1,
	immediate_ready: bool = false,
	explicit_uid: int = -1
) -> CGOItemClass:
	# From CPlayMap::CreateItem (0x725E7F) + CGOItem::CanReplace (0x5B617B)
	var attr_id: int = CItemAttrClass.get_item_attr_id(item_code)
	if grid_items.has(gp):
		var existing: Variant = grid_items[gp]
		if is_instance_valid(existing) and not (existing as CGOItemClass).can_replace(attr_id):
			return null
		remove_grid_item(gp, false)
	var uid: int = explicit_uid if (explicit_uid >= 0 and explicit_uid < MAX_RUNTIME_SLOTS) else alloc_uid()
	register_map_item(uid, attr_id, gp.x, gp.y)
	var item := CGOItemClass.new()
	var animated: bool = CItemAttrClass.is_item_animated(attr_id)
	item.setup(gp.x, gp.y, item_code, uid, attr_id, delay_ticks, start_pos, lifetime_ticks, animated, immediate_ready)
	grid_items[gp] = item
	return item

func get_grid_item(gp: Vector2i) -> CGOItemClass:
	var it: Variant = grid_items.get(gp, null)
	if is_instance_valid(it):
		return it as CGOItemClass
	grid_items.erase(gp)
	return null

func remove_grid_item(gp: Vector2i, mark_burned: bool = true) -> void:
	if not grid_items.has(gp):
		return
	var it: Variant = grid_items[gp]
	grid_items.erase(gp)
	if is_instance_valid(it):
		var go_item := it as CGOItemClass
		if mark_burned and go_item.item_uid >= 0:
			claim_item(go_item.item_uid, OWNER_SYSTEM)
		go_item.is_active = false
		if go_item.is_inside_tree():
			go_item.queue_free()
		else:
			go_item.free()

func step_grid_items(rng: RandomNumberGenerator = null) -> Array[Vector2i]:
	var expired_cells: Array[Vector2i] = []
	for gp_v in grid_items.keys():
		var gp: Vector2i = gp_v
		var it: CGOItemClass = get_grid_item(gp)
		if it == null:
			continue
		it.step_tick(rng)
		if it.is_expired() or not it.is_active:
			expired_cells.append(gp)
	for gp in expired_cells:
		remove_grid_item(gp, true)
	return expired_cells

func on_eat_item(uid: int, attr_id: int, bomber: Variant, item_code: String = "", force: bool = false) -> bool:
	# From CItemMan::OnEatItem (0x89D093) -> CItemMan::EatItem (0x89CAC8)
	last_sfx_id = -1
	last_blackout_ms = 0
	last_green_devil_drop_uid = -1
	if bomber == null:
		return false
	var eater_id: int = int(bomber.player_id) if "player_id" in bomber else 0
	if uid >= 0 and uid < MAX_RUNTIME_SLOTS:
		var slot: Dictionary = runtime_slots[uid]
		if not bool(slot.is_active) and not force:
			return false
		claim_item(uid, eater_id)
		if attr_id < 0:
			attr_id = int(slot.attr_id)
	var info: Dictionary = CItemAttrClass.get_item_by_id(attr_id) if attr_id >= 0 else CItemAttrClass.get_item_info(item_code)
	if info.is_empty():
		if item_code != "" and bomber.has_method("apply_item_legacy"):
			bomber.apply_item_legacy(item_code)
			return true
		return false
	return apply_item_record(info, bomber)

func apply_item_record(info: Dictionary, bomber: Variant) -> bool:
	# From sub_89D093 & sub_89CAC8
	last_green_devil_drop_uid = -1
	var res: Dictionary = apply_item_record_static(info, bomber)
	if int(res.sfx_id) != -1:
		last_sfx_id = int(res.sfx_id)
	if int(res.blackout_ms) > 0:
		last_blackout_ms = int(res.blackout_ms)
	if bool(res.get("trigger_green_devil", false)) and bomber != null:
		var eater_id: int = int(bomber.player_id) if "player_id" in bomber else 0
		last_green_devil_drop_uid = pop_hit_drop_uid(eater_id, true)
	return bool(res.applied)

static func apply_item_record_static(info: Dictionary, bomber: Variant) -> Dictionary:
	# Zero-allocation static dispatcher (avoids constructing 1000 runtime_slots on hot path)
	var vals: Array = info.get("values", info.get("fields", []))
	var charges: int = int(vals[1]) if vals.size() > 1 else 0
	var item_type: int = int(vals[2]) if vals.size() > 2 else 0
	var code: String = str(info.get("code", info.get("name", "")))
	var attr_id: int = int(info.get("id", -1))
	if charges > 0:
		if "item_box" in bomber and bomber.item_box != null:
			bomber.item_box.add_item(code)
			if item_type == 12 and bomber.has_method("try_use_mount_upgrade"):
				bomber.try_use_mount_upgrade()
			return {"applied": true, "sfx_id": -1, "blackout_ms": 0}
		return {"applied": false, "sfx_id": -1, "blackout_ms": 0}
	match item_type:
		1:
			# Passive item: apply up to 4 ability slots (+184, +196, +208, +220 = vals[3..6])
			var sfx_id: int = -1
			var green_devil: bool = false
			for i in range(3, mini(vals.size(), 7)):
				var ab_code: int = int(vals[i])
				if ab_code > 0:
					apply_passive_ability(attr_id, ab_code, bomber)
					if ab_code == 8 or ab_code == 9:
						sfx_id = SFX_SKELETON_START_ID
					elif ab_code == 11:
						sfx_id = SFX_SUPERMAN_START_ID
					elif ab_code == 12:
						green_devil = true
			return {"applied": true, "sfx_id": sfx_id, "blackout_ms": 0, "trigger_green_devil": green_devil}
		2:
			# Mount / Ship item (sub_89CAC8 type == 2)
			var ship_id: int = int(vals[3]) if vals.size() > 3 else -1
			if ship_id >= 0 and bomber.has_method("equip_mount"):
				var ship_res: Variant = CItemAttrClass.get_ship_resource(ship_id)
				if ship_res != null:
					bomber.equip_mount(ship_res.short_name)
					return {"applied": true, "sfx_id": -1, "blackout_ms": 0}
			if bomber.has_method("apply_item_legacy"):
				bomber.apply_item_legacy(code)
				return {"applied": true, "sfx_id": -1, "blackout_ms": 0}
			return {"applied": false, "sfx_id": -1, "blackout_ms": 0}
		3:
			# BlackDevil (sub_89B587): param0 == 1 -> SFX 196 + 6000ms map blackout
			var p0: int = int(vals[3]) if vals.size() > 3 else 0
			if p0 == 1:
				return {"applied": true, "sfx_id": SFX_BLACK_DEVIL_ID, "blackout_ms": BLACK_DEVIL_DURATION_MS}
			return {"applied": true, "sfx_id": -1, "blackout_ms": 0}
		4, 97, 99:
			return {"applied": true, "sfx_id": -1, "blackout_ms": 0}
	if bomber.has_method("apply_item_legacy"):
		bomber.apply_item_legacy(code)
		return {"applied": true, "sfx_id": -1, "blackout_ms": 0}
	return {"applied": false, "sfx_id": -1, "blackout_ms": 0}

static func apply_item_by_code(code: String, bomber: Variant) -> bool:
	var info: Dictionary = CItemAttrClass.get_item_info(code)
	if info.is_empty():
		return false
	return bool(apply_item_record_static(info, bomber).applied)

static func apply_passive_ability(_attr_id: int, ability_code: int, bomber: Variant) -> bool:
	# From CItemMan::ApplyPassiveAbility (0x89C202 -> IAbilityObject vtable 0xC347AC)
	if bomber == null:
		return false
	match ability_code:
		1: # 0x594EDB: Bomb +1 (Item/ItemBomb)
			bomber.bombs_cur = mini(int(bomber.bombs_cur) + 1, int(bomber.bombs_max))
			return true
		2: # 0x594EE9: Power +1 (Item/ItemFire)
			bomber.power_cur = mini(int(bomber.power_cur) + 1, int(bomber.power_max))
			return true
		3: # 0x599499: Speed +1 (Item/ItemRoller)
			bomber.speed = mini(int(bomber.speed) + 1, int(bomber.speed_max))
			return true
		4: # 0x5995CD: Kick bomb (Item/ItemShoe, RedDevil)
			bomber.can_kick = true
			return true
		5: # 0x59974B: Punch / Throw bomb (Item/ItemPunch)
			bomber.can_punch = true
			return true
		6: # 0x594EF7: Max flame power (Item/ItemMaxPower)
			bomber.power_cur = int(bomber.power_max)
			return true
		7: # 0x597134: Hollow invisibility 244t + clears Goggle (Item/ItemHollow)
			bomber.hollow_ticks = HOLLOW_GOGGLE_DURATION_TICKS
			if "goggle_ticks" in bomber:
				bomber.goggle_ticks = 0
			return true
		8: # 0x5A20B6 -> 0x59F383: Skeleton0 auto-bomb curse 400t (12s) + SFX 40/39
			bomber.auto_bomb_ticks = SKELETON_DURATION_TICKS
			return true
		9: # 0x5A2100 -> 0x59F3AC: Skeleton1 reverse-dir curse 400t (12s) + SFX 40/39
			bomber.reverse_dir_ticks = SKELETON_DURATION_TICKS
			return true
		10: # 0x59F3CC: MoonWalk 144t (Item/ItemMoonWalk)
			if "moonwalk_ticks" in bomber:
				bomber.moonwalk_ticks = MOONWALK_DURATION_TICKS
			return true
		11: # 0x599A24: SuperMan 144t + SFX 150/149 (Item/ItemSuperMan)
			if "superman_ticks" in bomber:
				bomber.superman_ticks = SUPERMAN_DURATION_TICKS
			return true
		12: # 0x889ED4 -> 0x706E9E: GreenDevil (pop 1 owned item via CGameItemMan.pop_hit_drop_uid)
			return true
		14: # 0x59C6CC -> 0x59760E: Life +1 (Item/ItemLifeItem)
			if "life_count" in bomber:
				bomber.life_count = int(bomber.life_count) + 1
			return true
		15: # 0x599526: Skate / MaxSpeed (Skate, RedDevil)
			bomber.speed = int(bomber.speed_max)
			return true
		16: # 0x594F05: MaxBombCount
			bomber.bombs_cur = int(bomber.bombs_max)
			return true
		17: # 0x5971FD: Goggle 244t + clears Hollow (Goggle)
			if "goggle_ticks" in bomber:
				bomber.goggle_ticks = HOLLOW_GOGGLE_DURATION_TICKS
			bomber.hollow_ticks = 0
			return true
		18: # 0x593E9F -> 0x578E84: ItemSnow counter increment
			if "snow_bomb_count" in bomber:
				bomber.snow_bomb_count = int(bomber.snow_bomb_count) + 1
			return true
		19: # 0x599881: Camouflage 244t (Camouflage)
			bomber.camouflage_ticks = HOLLOW_GOGGLE_DURATION_TICKS
			return true
		21, 99:
			return true
		27, 28: # 0x41E608 / 0x41E60B: no-op on base CGOBomber
			return false
	return false

func collect_death_drop_uids(dead_player_id: int, drop_pct: int, rng: RandomNumberGenerator = null) -> Array[int]:
	# From CItemMan::CollectDeathDropItems (0x89C7B1)
	var owned: Array[int] = []
	for uid in range(MAX_RUNTIME_SLOTS):
		if int(runtime_slots[uid].owner_id) == dead_player_id:
			owned.append(uid)
	if owned.is_empty():
		return []
	# Fisher-Yates shuffle (sub_422430)
	for i in range(owned.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i) if rng != null else randi() % (i + 1)
		var tmp: int = owned[i]
		owned[i] = owned[j]
		owned[j] = tmp
	var dropped: Array[int] = []
	for uid in owned:
		var attr_id: int = int(runtime_slots[uid].attr_id)
		if CItemAttrClass.is_item_undroppable(attr_id):
			continue
		var roll: int = rng.randi_range(0, 99) if rng != null else randi() % 100
		if roll < drop_pct:
			dropped.append(uid)
			runtime_slots[uid].owner_id = OWNER_NONE
	return dropped

func pop_hit_drop_uid(player_id: int, prefer_high: bool = true, rng: RandomNumberGenerator = null) -> int:
	# From CItemMan::PopSingleHitDropItem (0x89C8C2): prioritizes attr_id 3/4, then <= 2; SFX 60
	last_sfx_id = -1
	var owned: Array[int] = []
	for uid in range(MAX_RUNTIME_SLOTS):
		if int(runtime_slots[uid].owner_id) == player_id:
			owned.append(uid)
	if owned.is_empty():
		return -1
	for i in range(owned.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i) if rng != null else randi() % (i + 1)
		var tmp: int = owned[i]
		owned[i] = owned[j]
		owned[j] = tmp
	if not prefer_high:
		for uid in owned:
			if not CItemAttrClass.is_item_undroppable(int(runtime_slots[uid].attr_id)):
				return uid
		return -1
	var chosen: int = -1
	for uid in owned:
		var attr_id: int = int(runtime_slots[uid].attr_id)
		if CItemAttrClass.is_item_undroppable(attr_id):
			continue
		if attr_id == 3 or attr_id == 4:
			chosen = uid
			break
		if attr_id <= 2:
			chosen = uid
	if chosen != -1:
		last_sfx_id = SFX_HIT_DROP_ID
		runtime_slots[chosen].owner_id = OWNER_NONE
	return chosen

static func revert_dropped_stat(attr_id: int, bomber: Variant) -> void:
	# From sub_701B11: reverts bomber stat when dropping attr_id 0..4 on hit / GreenDevil
	if bomber == null:
		return
	match attr_id:
		0:
			bomber.bombs_cur = maxi(int(bomber.bombs_cur) - 1, 1)
		1:
			bomber.power_cur = maxi(int(bomber.power_cur) - 1, 1)
		2:
			bomber.speed = maxi(int(bomber.speed) - 1, 1)
		3:
			bomber.can_kick = false
		4:
			bomber.can_punch = false

static func can_use_active_item(bomber: Variant) -> bool:
	# From sub_89B21F & sub_889E0B
	if bomber == null:
		return false
	return bool(bomber.alive) and not bool(bomber.is_ghost) and int(bomber.start_ticks) <= 0

func can_place_ground_trap(gp: Vector2i, trap_type: int, cols: int, rows: int, tile_kind: int) -> bool:
	# From sub_59AA2B / sub_5BFE98
	if gp.x < 0 or gp.x >= cols or gp.y < 0 or gp.y >= rows:
		return false
	if trap_type == CGOTileGroundClass.TRAP_NONE or ground_traps.has(gp):
		return false
	return tile_kind == 0 or tile_kind == 3

func place_ground_trap(
	gp: Vector2i,
	trap_type: int,
	owner_id: int,
	cols: int,
	rows: int,
	tile_kind: int,
	ground_info: Variant = null,
	map_origin: Vector2 = Vector2.ZERO,
	parent_node: Node2D = null,
	cell_anchor: Vector2 = Vector2.ZERO,
	sprite_db: Object = null
) -> bool:
	# From CGOTileGround::SetGroundTrap (0x5BFE98)
	if not can_place_ground_trap(gp, trap_type, cols, rows, tile_kind):
		return false
	var g_tile := CGOTileGroundClass.new()
	g_tile.map_origin = map_origin
	g_tile.init_tile(ground_info if ground_info is CTileInfoClass else null, -1, gp.x, gp.y)
	g_tile.set_ground_trap(trap_type, owner_id)
	var sp: Sprite2D = null
	if parent_node != null and sprite_db != null:
		var sp_path: String = CGOTileGroundClass.get_trap_sprite_path(trap_type)
		if sp_path != "":
			var f: Dictionary = sprite_db.call("get_frame", sp_path, 0)
			if not f.is_empty():
				sp = Sprite2D.new()
				sp.centered = false
				sp.texture = f.texture
				sp.position = Vector2(cell_anchor.x - f.offset.x, cell_anchor.y - f.offset.y)
				sp.z_index = CGameObject.Z_PASSABLE_UNDER # Pass 1 ground trap (0x72c90c)
				parent_node.add_child(sp)
	ground_traps[gp] = {"tile": g_tile, "sprite": sp}
	return true

func try_place_bomber_trap(
	bomber: Variant,
	trap_type: int,
	cols: int,
	rows: int,
	tile_kind: int,
	ground_info: Variant = null,
	map_origin: Vector2 = Vector2.ZERO,
	parent_node: Node2D = null,
	cell_anchor: Vector2 = Vector2.ZERO,
	sprite_db: Object = null
) -> bool:
	# From CGOBomber::PlaceGroundTrap (0x59AA2B): check placement before consuming charge
	if not can_use_active_item(bomber) or bool(bomber.in_bubble):
		return false
	if trap_type == CGOTileGroundClass.TRAP_NONE:
		return false
	if not can_place_ground_trap(bomber.cell, trap_type, cols, rows, tile_kind):
		return false
	if not bomber.consume_ground_trap(trap_type):
		return false
	if not place_ground_trap(bomber.cell, trap_type, int(bomber.player_id), cols, rows, tile_kind, ground_info, map_origin, parent_node, cell_anchor, sprite_db):
		return false
	bomber._placed_trap_cell = bomber.cell # 0x59AA2B @ 0x59ad96
	return true

static func resolve_banana_slide_dir(bomber_dir: int, move_dir: Vector2, ground_info: Variant = null) -> int:
	# From CGOBomber::StartSlide (0x593737): active move_dir -> conveyor visual dir (0x5BFA0A) -> bomber_dir
	if move_dir != Vector2.ZERO:
		if absf(move_dir.x) > absf(move_dir.y):
			return 3 if move_dir.x > 0 else 2
		return 0 if move_dir.y > 0 else 1
	if ground_info is CTileInfoClass and ground_info.is_conveyor:
		var vis_dir: int = CGOTileGroundClass.get_conveyor_visual_dir(
			ground_info.conveyor_speed_px_per_tick,
			ground_info.conveyor_in_mask,
			ground_info.conveyor_out_dir
		)
		if vis_dir >= 0 and vis_dir < 4:
			const CONV_TO_BOMBER_DIR: Array[int] = [2, 1, 3, 0] # 0=L->2, 1=U->1, 2=R->3, 3=D->0
			return CONV_TO_BOMBER_DIR[vis_dir]
	return clampi(bomber_dir, 0, 3)

func check_bomber_ground_trap(
	bomber: Variant,
	move_dir: Vector2,
	ground_info: Variant,
	can_fit_cb: Callable,
	cell_anchor: Vector2,
	dismount_cb: Callable = Callable()
) -> int:
	# From sub_59C2B2 -> sub_89B145 (guard) -> sub_89B623 (execute) -> sub_593737 (Banana slide)
	if bomber == null or not bool(bomber.alive) or bool(bomber.in_bubble) or bool(bomber.is_ghost) or int(bomber.slide_ticks) > 0 or int(bomber.spring_ticks) > 0:
		return CGOTileGroundClass.TRAP_NONE
	if bomber.cell == bomber._placed_trap_cell:
		return CGOTileGroundClass.TRAP_NONE # Self-trap immunity until bomber leaves cell (0x59C2B2 @ 0x59c376)
	if not ground_traps.has(bomber.cell):
		return CGOTileGroundClass.TRAP_NONE
	var entry: Dictionary = ground_traps[bomber.cell]
	var g_tile: CGOTileGroundClass = entry.get("tile", null)
	if g_tile == null:
		ground_traps.erase(bomber.cell)
		return CGOTileGroundClass.TRAP_NONE
	var is_flying: bool = bomber.mount != null and bool(bomber.mount.get("is_flying", false))
	if not g_tile.can_trigger_trap(is_flying, bool(bomber.is_shielded)):
		return CGOTileGroundClass.TRAP_NONE
	var t_type: int = g_tile.trap_type
	g_tile.clear_ground_trap()
	var sp: Variant = entry.get("sprite", null)
	if is_instance_valid(sp):
		(sp as Node).queue_free()
	if is_instance_valid(g_tile):
		g_tile.free()
	ground_traps.erase(bomber.cell)
	match t_type:
		CGOTileGroundClass.TRAP_BANANA:
			var slide_dir: int = resolve_banana_slide_dir(int(bomber.dir), move_dir, ground_info)
			bomber.start_slide(slide_dir, 0, can_fit_cb)
		CGOTileGroundClass.TRAP_BOND:
			bomber.bond_ticks = BOND_DURATION_TICKS
		CGOTileGroundClass.TRAP_MINE:
			if bomber.mount != null and dismount_cb.is_valid():
				dismount_cb.call(bomber)
			elif bomber.mount != null:
				bomber.destroy_mount()
			else:
				bomber.position = cell_anchor
				bomber.trap_in_bubble()
	return t_type
