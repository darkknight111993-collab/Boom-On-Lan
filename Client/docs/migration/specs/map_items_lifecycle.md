# Map Items Lifecycle (`CGOItem`, `CPlayMap` Item Grid & `CItemMan` / `CGameItemMan`)

> **Source of truth:** `AnalizeVNClient/ca_unpacked.exe.i64` (IDA Pro `idalib-mcp`, base `0x00400000`) + decoded `Client/Assets/fx/Attr/ItemAttr/item_attr.json` + `Client/Assets/fx/ObjectTable/ObjectTable/objecttable.json`.
> **Complements:** `docs/migration/specs/item_box_manager.md` (which covers `CGOItemBox` 24-slot active inventory and `CItemMan::UseItem` @ `0x89BDEA`).

## Behavior summary
1. **Four-layer ownership (`CGameContext::Init` @ `0x6ED78A`):**
   - **`CItemAttr`** (`dword_E60934`, `0x89F3DE`): static table of 269 items (`244B` each) + 16 ships.
   - **`CPlayMap`** (`this[490512]`, ctor `0x734272`): embeds a fixed `101 × 101` (`10201`) array of **`CGOItem`** (`324B` each, at `+0x5CD910`, `GetItem(row, col)` @ `0x71F9C2`).
   - **`CItemMan` -> `CGameItemMan`** (`this[490515]`, factory `0x89AE38` -> `0x889DA8` -> `0x89DB3A`): owns the **1000-slot runtime item table** (`uid 0..999`), the `0x8000` weighted drop table (`0x8C2EA5`/`0x8C2DCB`), pickup/eat dispatch (`0x89D093` -> `0x89CAC8` -> `0x89C202`), active-item dispatch (`0x89BDEA`), ground-trap trigger/exec (`0x89B145`/`0x89B623`), and player death/hit drop collection (`0x89C7B1`/`0x89C8C2`).
   - **`CGOItemBox`** (`CGOBomber::this[655]`): per-bomber 24-slot active item box for items with `charges > 0`.
2. **Spawn & Pop-Out Guard (`0x5B5C2A`, `0x5B6282`, `0x5B589E`):**
   - Every spawned `CGOItem` enters `state = -1` (pop-out / flight) with an optional `spawn_delay_ticks` (`this[37]`). When `spawn_delay_ticks` decrements to `0`, it plays SFX `69` (`0x5B62E6`).
   - **Box break (`0x5BF711`):** `spawn_delay_ticks = break_anim_ticks` (`sub_5C55E2`), `start_pos = (-1, -1)` -> `arc_duration = 5` ticks (`150ms`) in-place pop-out.
   - **Bomber death/hit drop (`0x71FC77`):** `spawn_delay_ticks = 10` (`300ms`), `start_pos = (bomber_x, bomber_y)` -> `arc_duration = 15` ticks (`450ms`) parabolic flight to `(40*col, 40*row + 39)`.
   - **Airplane drop (`CGOItemBird` @ `0x5B69AA` -> `0x728F9E` -> `0x728FC7`):** sets parachute flag `*(byte*)(this+236) = 1` (`0x5B58C4` -> `0x5B5D09`).
   - **Pickup guard (`0x5B589E`):** `is_pickupable()` returns `state != -1 && !is_parachuting`. Bombers cannot eat an item mid-pop-out or mid-flight.
3. **Finite Lifetime Fade & Blink (`0x5B61F3`, `0x5B61D3`):**
   - Items with finite lifetime decrement `remaining_ticks` (`this+312`) every 30ms tick:
     - `> 166` ticks (`> ~5.0s`): `alpha = 255`.
     - `67..166` ticks (`~2.0s..5.0s`): `alpha = 170`.
     - `1..66` ticks (`<= ~2.0s`): blinks `alpha = 170` when `(ticks & 3) < 2`, else `alpha = 50`.
     - `0` ticks: `CGOItem::Update` (`0x5B6282`) disables/hides item (`vtable[+12](0)`).
4. **Pickup Routing (`0x59C2B2` -> `0x89D093` -> `0x89CAC8` -> `0x89C202`):**
   - `CItemMan::OnEatItem` (`0x89D093`) marks runtime slot `uid` as `is_active = 0`, `owner_id = eater_id` (`0x89B014`).
   - If `attr.charges != 0` (e.g., `RemoteBomb` `charges=3`, `Item/ItemTrap` `charges=2`, `Needle`, `Banana`, `Bond`, `Shield`): routes to `IEatObject::OnEatActiveItem` (`vtable[+24]`) -> `CGOItemBox` / active slot.
   - If `attr.charges == 0`: calls `CItemMan::EatItem` (`0x89CAC8`):
     - `item_type == 1` (passive, e.g. `Item/ItemBomb`, `RedDevil`, `Item/ItemRoller`, `Item/ItemGreenDevil`): applies up to 4 ability slots (`+184, +196, +208, +220`) via `ApplyPassiveAbility` (`0x89C202`).
     - `item_type == 2` (mount/ship): mounts via `CGOShip` (`0x5992A0`) and applies 4 ship abilities (`0x89B0D4`).
     - `item_type == 3` (`BlackDevil`): calls `0x89B587` (plays SFX `196`, spawns `CGOBlackDevilEffect` `0x580C4C`, darkens map for `6000ms` via `0x7223E3`).
     - `item_type == 4` (basket/event): prints localized `"BasketSysMsg%02d"`.
     - `item_type == 97` / `99`: plays SFX `151` if local, calls `sub_599D02` (special/cosmetic/event item pickup).
5. **Death Drop & Hit Drop (`0x89C7B1`, `0x89C8C2`, `0x701B11`):**
   - When a bomber dies, `CItemMan::CollectDeathDropItems(player_id, out_uids, drop_pct)` (`0x89C7B1`) scans all 1000 slots for `owner_id == player_id`, shuffles them (`0x422430`), skips undroppable items (`*(attr + 260) != 0`), and rolls `rand() % 100 < drop_pct`; selected slots reset `owner_id = 0x80000000` and are re-dropped onto nearby cells via `CPlayMap::DropItemFromBomber` (`0x71FC77`).
   - When a bomber drops a single item on hit (`0x89C8C2`), `prefer_high != 0` prioritizes `attr_id == 3 || 4`, else `<= 2`, plays SFX `60`, and resets `owner_id = 0x80000000`; `0x701B11` reverts the bomber's corresponding stat (`attr_id 0..4`).

## Class / state (original class -> Godot class)

### 1. `CGOItem` (RTTI `.?AVCGOItem@@` @ `0xe2ffac`, vtable `0xc35f64`, size `324B`) -> `Client/scripts/objects/cgo_item.gd`
- **Fields (byte offsets from `0x5B6003`, `0x5B5C2A`, `0x5B5940`, `0x5B6282`):**
  - `+144` (`this[36]`): `alpha: int = 255` (`0..255`, set by `0x5B5922`)
  - `+148` (`this[37]`): `spawn_delay_ticks: int = 0` (countdown before visible/pop-out; hits `0` -> SFX `69`)
  - `+152` (`this[38..40]`): `item_uid: int = -1` (encrypted int, `0..999` index into `CItemMan`)
  - `+164` (`this[41..43]`): `attr_id: int = -1` (encrypted int, index into `CItemAttr`)
  - `+176` (`this[44]`), `+180` (`this[45]`): `start_x: int`, `start_y: int` (pop-out / flight origin px)
  - `+184` (`this[46]`): `arc_duration_ticks: int` (`5` for box break, `15` for bomber/airplane drop)
  - `+188` (`this[47]`): `sprite_res` / `+192` (`this[48]`): `frame_count: int`
  - `+224` (`this[56]`): `is_animated: int` (from `CItemAttr::IsAnimated` @ `0x89F9E0`)
  - `+236` (`byte`): `is_parachuting: bool = false` (airplane drop state, updated by `0x5B5D09`)
  - `+300` (`this[75..77]`): `max_lifetime_ticks: int` / `+312` (`this[78..80]`): `remaining_ticks: int` (`-1` = infinite)
- **Methods:**
  - `can_replace(new_attr_id: int) -> bool` (`0x5B617B`: returns `false` if currently visible and `attr_id == 209`)
  - `setup(item_uid, attr_id, spawn_delay_ticks, col, row, start_x = -1, start_y = -1, lifetime_ticks = -1) -> void` (`0x5B6578` / `0x5B5C2A`)
  - `is_pickupable() -> bool` (`0x5B589E`: `state != -1 and not is_parachuting`)
  - `step_tick() -> int` (`0x5B6282` + `0x5B61F3` + `0x5B61D3`: advances lifetime/alpha, spawn delay, pop-out arc, and `30%` idle sparkle state `1`)
  - `compute_arc_render_pos(tick: int, target_pos: Vector2) -> Dictionary` (`0x5B5940`: returns `{pos, scale_ratio}` for pop-out / flight)

### 2. `CItemMan` (`0xe48008`, `0x89DB3A`) -> `CGameItemMan` (`0xe47fec`, `0x889DA8`) -> `Client/scripts/objects/c_game_item_man.gd`
- **Fields (from `0x89DB3A`, `0x89D56E`, `0x89AF2C`, `0x89B014`):**
  - `MAX_RUNTIME_SLOTS := 1000` (`0..999`, `0x3E7` guard in `0x89AF2C`, `0x89B014`)
  - `runtime_slots: Array[Dictionary]` — maps `this[11 + 5*uid .. 15 + 5*uid]`:
    - `is_active: bool` (`slot[0]`, `1` = on map, `0` = claimed/burned)
    - `owner_id: int` (`slot[1]`, `-1` / `0x80000000` = unowned, else `player_id` or `19` for burn/system)
    - `attr_id: int` (`slot[2]`, `-1` = empty)
    - `col: int` (`slot[3]`), `row: int` (`slot[4]`)
  - `grid_items: Dictionary` (`Vector2i -> CGOItem`) — mirrors `CPlayMap`'s `CGOItem[101×101]` (`0x71F9C2`)
  - `ground_traps: Dictionary` (`Vector2i -> {tile: CGOTileGround, sprite: Sprite2D}`) — already ported in Task 09
- **Methods:**
  - `reset_match() -> void` (`0x89D56E`: resets all 1000 slots to `is_active=false, owner_id=-1, attr_id=-1`, clears `grid_items` and `ground_traps`)
  - `register_map_item(uid: int, attr_id: int, col: int, row: int) -> bool` (`0x89AF2C` + `0x89AF70` + `0x89B56A`)
  - `claim_item(uid: int, eater_id: int) -> bool` (`0x89B014`)
  - `on_eat_item(uid: int, attr_id: int, bomber: Variant, force: bool = false) -> bool` (`0x89D093` -> `0x89CAC8` -> `0x89C202` / `0x89B587`)
  - `apply_passive_ability(attr_id: int, ability_code: int, bomber: Variant) -> void` (`0x89C202`)
  - `collect_death_drop_uids(dead_player_id: int, drop_pct: int, rng: RandomNumberGenerator = null) -> Array[int]` (`0x89C7B1`)
  - `pop_hit_drop_uid(player_id: int, prefer_high: bool = true, rng: RandomNumberGenerator = null) -> int` (`0x89C8C2`)

## Formulas and constants (with addresses)
- **Map item grid indexing (`0x71F9C2`, `0x725E7F`):** `addr = playmap + 0x5CD910 + 32724 * row + 324 * col` (`101 * 324 = 32724`, max `101×101` grid).
- **Pixel anchor (`0x5B5C2A` @ `0x5b5ca0`, `0x89D093` @ `0x89d15f`):** `px = 40 * col`, `py = 40 * row + 39`.
- **Pop-out / flight durations (`0x5B5C2A` @ `0x5b5ccb..0x5b5ceb`):**
  - Box break (`start_x == -1 || start_y == -1`): `arc_duration = 5` ticks (`150ms`), `spawn_delay = box_break_anim_ticks` (`0x5BF711`).
  - Bomber drop (`0x71FC77` @ `0x71fcf2`): `spawn_delay = 10` ticks (`300ms`), `arc_duration = 15` ticks (`450ms`).
- **Parabolic pop-out / flight curve (`0x5B5940` @ `0x5b59ab..0x5b5ad3`):**
  - Let `t = anim_tick`, `D = arc_duration`, `u = (t - D)^2 / D^2`:
  - `x = target_x + u * (start_x - target_x)`
  - `y = target_y + u * (start_y - target_y)`
  - If `start != target`: `y += 4 * int(70 * (t - D/2)^2 / D^2) - 40` (parabolic hop peaking at `-40` px at midpoint `t = D/2`).
  - Scale: `w_draw = w * t / D`, `h_draw = h * t / D` (grows linearly from `0` to `100%`).
- **Finite lifetime fade & blink (`0x5B61F3` @ `0x5b6226..0x5b625b`):**
  - `remaining_ticks > 166` (`0xA6`): `alpha = 255`
  - `66 < remaining_ticks <= 166` (`0x42..0xA6`): `alpha = 170`
  - `1 <= remaining_ticks <= 66` (`<= 0x42`): `alpha = 170` if `(remaining_ticks & 3) < 2` else `50`
  - `remaining_ticks == 0`: item expires and is disabled (`0x5B6282` @ `0x5b629d`).
- **Idle sparkle transition (`0x5B6282` @ `0x5b637b`):** when animated item finishes state `0` (`v6 == 2`), `rand() % 100 < 30` triggers state `1`; finishing state `1` returns to state `0`.
- **SFX IDs:**
  - `69`: item reveal / pop-out after `spawn_delay` (`0x5B62E6`).
  - `60`: single item hit-drop (`0x89C9CB`).
  - `151`: special/event item (`type 97/99`) eaten by local bomber (`0x89CF58`).
  - `196`: `BlackDevil` (`type 3`, `param0 == 1`) eaten (`0x89B5B6`) + `6000ms` map blackout (`0x89B613`).
- **`CItemMan::ApplyPassiveAbility` (`0x89C202`) `IAbilityObject` (`CGOBomber` vtable `0xC347AC` @ `this + 1532`) dispatch table (verified against `Assets/fx/Attr/ItemAttr/item_attr.json`):**
  - `1`: `0x594EDB` (`+4`) — **Bomb +1** (`Item/ItemBomb`, `attr_id 0`)
  - `2`: `0x594EE9` (`+8`) — **Flame power +1** (`Item/ItemFire`, `attr_id 1`)
  - `3`: `0x599499` (`+20`) — **Speed +1** (`Item/ItemRoller`, `attr_id 2`)
  - `4`: `0x5995CD` (`+24`, arg `1`) — **Kick bomb (`can_kick = true`, `this+26 = 1`)** (`Item/ItemShoe` `attr_id 3`, `RedDevil` `attr_id 112` `[4, 15]`)
  - `5`: `0x59974B` (`+28`, arg `1`) — **Punch / Throw bomb (`can_punch = true`, `this+32 = 1`)** (`Item/ItemPunch`, `attr_id 4`)
  - `6`: `0x594EF7` (`+12`) — **Max flame power** (`Item/ItemMaxPower`, `attr_id 5`)
  - `7`: `0x597134` (`+32`, arg `1`) — **Hollow / Invisibility (`hollow_ticks = 244`, `this+62 = 244` + clears `Goggle` via `vtable[+68](0)`)** (`Item/ItemHollow`, `attr_id 6`)
  - `8`: `0x5A20B6` (`+40`, args `1, 12`) -> `0x59F383` (`this+433 = 12 * 1000 / 30 = 400` ticks) + `0x59966A` (SFX `40` start / SFX `39` end) — **Skeleton0 (Auto-bomb curse, 12s = 400t)** (`Item/ItemSkeleton0`, `attr_id 7`)
  - `9`: `0x5A2100` (`+44`, args `1, 12`) -> `0x59F3AC` (`this+436 = 12 * 1000 / 30 = 400` ticks) + `0x59966A` (SFX `40` start / SFX `39` end) — **Skeleton1 (Reverse controls curse, 12s = 400t)** (`Item/ItemSkeleton1`, `attr_id 8`)
  - `10`: `0x59F3CC` (`+48`, arg `1`) — **MoonWalk (`this+56 = 144` ticks = 4.32s; on clear `0x593D9A` flips walk/stop facing `+2 mod 4`)** (`Item/ItemMoonWalk`, `attr_id 9`)
  - `11`: `0x599A24` (`+56`, args `1, -1`) — **SuperMan (`this+108 = 144` ticks = 4.32s, SFX `150` start / SFX `149` end)** (`Item/ItemSuperMan`, `attr_id 10`)
  - `12`: `CItemMan::vtable[+12](bomber)` -> `CGameItemMan::OnEatGreenDevil` (`0x889ED4` -> `0x706E9E`) — **GreenDevil: pops 1 owned droppable item via `PopSingleHitDropItem(bomber, prefer_high=1)` (`0x89C8C2`, SFX `60`, prioritizes `attr_id 3/4` then `<= 2`), drops it on nearby cell (`0x6ED056` + `0x71FC77`) and reverts stat (`0x701B11`)** (`Item/ItemGreenDevil`, `attr_id 11`)
  - `14`: `0x59C6CC` (`+60`) -> `0x59760E` (`this+2612 += 1`) — **Life +1** (`Item/ItemLifeItem`, `attr_id 13`)
  - `15`: `0x599526` (`+64`) — **Skate (`cur_speed = max_speed`, notifies `CBombOwner::vtable[+116](2)`)** (`Skate` `attr_id 113`, `RedDevil` `attr_id 112`)
  - `16`: `0x594F05` (`+16`) — **Max bomb count** (`CBombOwner::vtable[+64]`)
  - `17`: `0x5971FD` (`+68`, arg `1`) — **Goggle (`goggle_ticks = 244` ticks `~7.32s`, clears `Hollow` via `vtable[+32](0)`)** (`Goggle`, `attr_id 128`)
  - `18`: `0x593E9F` (`+80`) -> `0x578E84` — **ItemSnow (`CBombUseAble+12` snow-bomb counter increment)** (`Item/ItemSnow`, `attr_id 14`)
  - `19`: `0x599881` (`+72`, arg `attr_id`) — **Camouflage (`camouflage_ticks = 244` ticks `~7.32s`, disguises appearance via `sub_6E5C77`)** (`Camouflage`, `attr_id 114`)
  - `21`: inline `0x89C25C` — **QuestionMark** (spawns `CGOItemEffect` `0x5802FE`, `0x9C` bytes, at `(bomber_x + 20, bomber_y + 40)`) (`QuestionMark`, `attr_id 204`)
  - `27`: `0x41E608` (`+84`) & `28`: `0x41E60B` (`+88`) — **no-op (`return 0`)** on base `CGOBomber` (`Item/ItemHPNeedle` `attr_id 17`, `Item/ItemCloneBomber` `attr_id 18`; overridden in mode subclasses)
  - `99`: `0x5A35DE` (`+76`, arg `item_name_cstr`) — Event collectibles (`GoldFlag`, `RuinsSlate`, `Item/EventItem00..10`, `ItemCollectReward`)
  - *(Note: `ability_code 13` `ItemRandomBox`, `24` `BonusMapKey`, `25` `LiquidMedicine`, `26` `ItemClover` are not in `0x89C202`'s switch; handled by server/mode.)*
- **Item Bounce/Slide Lookup Tables (`sub_5B5D09`, `0xE2FE4C..0xE2FFA4`, wrapping around `40*cols`/`40*rows`):**
  - Phase 1 (`15` ticks, `0..14`): `dy = [-33,-33,-33,-33,-33,-33,-33,-33,-33,-33,-32,-30,-27,-23,-18]`, `step = 16` px/tick (`0xE2FE4C`/`0xE2FE88`). On hitting an obstacle (`0x729B30`), transitions to Phase 2.
  - Phase 2 (`12` ticks, `0..11`): `dy = [-35,-55,-70,-80,-85,-80,-75,-70,-60,-45,-30,-18]` (high bounce `-85px`), `step = 10` px/tick (`0xE2FEC4`/`0xE2FEF4`).
  - Phase 3 (`12` ticks, `0..11`): `dy = [-12,-17,-20,-17,-12,-17,-20,-17,-12,-17,-20,-17]`, `step = 10` px/tick (`0xE2FF24`/`0xE2FF54`).
  - Phase 4 (`4` ticks, `0..3`, loops until exact `(target_col, target_row)`): `dy = [-12,-17,-20,-17]`, `step = 10` px/tick (`0xE2FF84`/`0xE2FF94`).
- **Sprite & `ObjectTable` resolution (`0x89F9E0`, `0x5B6436`, `0x5B63DE`, `0x89CA61`, `0x89F7AB`):**
  - `CItemAttr::IsAnimated(attr_id)` (`0x89F9E0` @ `0x89fa0f..0x89fa25`): fetches `attr.name` (`0x89F7AB`) and returns `1` iff `len > 6 && strncmp(name, "SItem/", 6) == 0`, else `0`.
  - `CGOItem::LoadSprite(attr_id, is_animated)` (`0x5B6436`): resolves sprite name via `CItemMan::GetItemSpriteName` (`0x89CA61`, checks override map at `CItemMan+20052` before falling back to `CItemAttr::GetItemSpriteName` `0x89F7AB`):
    - **`is_animated != 0` (`SItem/...`):** loads from `ObjectTable` (`vtable[+20](this, name, -1)` @ `0x5b64de`), binds state `0` sprite (`sub_58D719` -> `sub_5C3828(*v9, 0)`), updates via 30ms ObjectTable state player (`sub_58DF45` @ `0x5b6358`, `30%` sparkle state `1`), and renders via `CGameObject::Render` (`sub_58DA94` @ `0x5b5ae9`).
    - **`is_animated == 0` (all 245 `Item/...` & 24 `Icon/...` entries in `Assets/fx/Attr/ItemAttr/item_attr.json`):** calls `sub_5B63DE` (`0x5b64c2`) -> `sub_8D98E8(name)` (direct `SpriteDB` lookup, bypassing `ObjectTable`).
  - **`ObjectTable` path migration:** `map_view.gd`, `cgo_explosion.gd`, and `cgo_bomber_base.gd` load directly from `res://Assets/fx/ObjectTable/ObjectTable/objecttable.json` (no fallback to legacy `res://data/objecttable.json`). Used for map objects, ground traps (`Item/TrapGround` #545, `Item/BondGround` #515), item effects (`Item/BlackDevilEffect` #513, `Item/QuestionMark` #535, `Item/LiquidMedicine` #530), and any `SItem/` animated map item.
- **Four representative items from `Client/Assets/fx/Attr/ItemAttr/item_attr.json`:**
  - `Item/ItemBomb` (bóng nước): `values = [3650, 0, 1, 1, 0, 0, 0, 0]` (`drop_weight=3650, charges=0, type=1, p0=1, undroppable=0`)
  - `RedDevil` (mặt quỷ đỏ): `values = [80, 0, 1, 4, 15, 0, 0, 1]` (`drop_weight=80, charges=0, type=1, params=[4, 15, 0, 0]` = RedDevil curse + Skate/MaxSpeed `15`, `undroppable=1`; differs from legacy `data/item_attr.json` which had `[4, 3, 3, 3]`)
  - `RemoteBomb` (boom hẹn giờ/điều khiển): `values = [0, 3, 28, 0, 0, 0, 0, 0]` (`charges=3, type=28`, sprite `Item/RadioBomb` -> `CGOItemBox` -> `0x89BDEA` -> `0x59A895` `"Bomb/RemoteBomb"`)
  - `Item/ItemTrap` (bẫy chuột): `values = [0, 2, 11, 2, 1, 1, 0, 0]` (`charges=2, type=11, p0=2`, sprite `Item/Trap` -> `CGOItemBox` -> `0x89BDEA` -> `0x59AA2B` -> `CGOTileGround` `TRAP_MINE`)
- **Undroppable flag (`0x89F3DE` @ `0x89f682..0x89f6a2`, `0x89C7B1` @ `0x89c878`, `0x89C8C2` @ `0x89c970`):**
  - Item record base is `v12 = 244 * attr_id + dword_E60934 + 28`. Offset `+260` from `dword_E60934` equals `v12 + 232` = **`values[7]` (`param[4]` in `Client/Assets/fx/Attr/ItemAttr/item_attr.json`)**.
  - `values[7] != 0` excludes the item from death/hit drops (**120** items in `Assets/fx/Attr/ItemAttr/item_attr.json`, including `RedDevil`, `QuestionMark`, `ItemClover`, and event collectibles; `Item/ItemBomb` and `Item/ItemRoller` have `values[7] == 0`).
- **`CItemMan::InitMatch` (`0x89D56E`) & Exact Map Item Distribution Rules (`0x8C20A1`, `0x8C287F`, `0x8C28BF`, `0x89B521`, `0x89B545`, `0x8C2127`, `0x89EE86`, `0x729F44`):**
  1. **Map Item Stream Format (`0x89D56E`):** Sequential 4-section binary stream loaded into `CMapItemInfo` (`CItemMan::this[6]`):
     - Section 1 (`0x89d62b..0x89d6ba`): `override_count` × `(len:i32, name:char[len], weight:i32)` -> `sub_8C2A91(attr_id, weight)` (matches `map.json["items"]`). **These are per-item OVERRIDES on top of `CItemAttr`, NOT a replacement pool.** All 1000 slots default to `-1` (`sub_8C2FF1`); setting `weight = 0` explicitly **disables/bans** that item on this map.
     - Section 2 (`0x89d6c0..0x89d6cc`): `item_drop_rate:i32` (`0..100`; across all 1,021 maps takes values `{0, 60, 70, 100}`) -> `sub_8C2AB2` (stored at `CMapItemInfo + 12000`, read via `sub_8C2CF6`).
     - Section 3 (`0x89d6d1..0x89d799`): `cell_item_count` × `(len:i32, name:char[len], col:u8, row:u8, chance:u8)` -> `sub_8C34AA` / `sub_8C2A3D` (matches `map.json["cell_items"]`, `chance` in `0..100`).
     - Section 4 (`0x89d7d1..0x89d8cb`): Channel event items (`sub_8E84B5`/`sub_8EB2A1`/`sub_8E84C8`) -> `sub_8C235B` (applied only when `sub_8C2CD3(attr_id) == -1`, i.e. not already overridden by `map.json["items"]`).
  2. **Name Resolution (`CItemAttr::FindByName` @ `0x89EE86`):** Strips leading `"Item/Item"` (9 chars) or `"Item/"` (5 chars) from both query and `CItemAttr` record `code`, and compares case-insensitively (`_stricmp` @ `0x9DFC92`).
  3. **Channel Item Ban Filter (`0x8C2086` -> `0x8C337C` + `0x8C11D1`):**
     - `channel_type == 1` (Novice / Tập Sự channel): bans `attr_id in {7, 8, 11, 34, 36, 38}` (`ItemSkeleton0`, `ItemSkeleton1`, `ItemGreenDevil`, `ItemAirship`, `ItemTurtle0`, `ItemAirshipBroken`) from random drops (`is_cell_item == 0` only).
     - `channel_type == 130` (`0x82`, RPG channel): bans `attr_id in {7, 8, 11, 34..46, 112}` (`RedDevil` + all mounts + curses) from both random drops and `cell_items`.
  4. **Zombie Mode Roller Scaling (`0x8C23C1`):** If map name starts with `"Zombie"` and `attr_id == 2` (`Item/ItemRoller`) has override weight `w > 0`, scales it to `w * pct[player_count] / 100` where `pct[1..8] = [13, 25, 38, 50, 63, 75, 88, 100]`.
  5. **32,768-Slot `RandomItemArray` Construction (`sub_8C20A1` + `sub_8C2DCB` + `sub_8C287F`):**
     - Initializes `int16[32768]` (`0x8000` slots, `0x10000` bytes) to `-1` (`0xFFFF`, empty/no-drop) and `total_slots = 0` (`this[0x4000] = 0`).
     - For each `attr_id` in `0 .. item_count - 1` (`0..268` in `Assets/fx/Attr/ItemAttr/item_attr.json`):
       - Skip if `sub_8C11D1(mode_flag, attr_id, 0) != 0`.
       - `w = int(ItemAttr[attr_id].values[0] * map.item_drop_rate / 100)` (integer division).
       - `override_w = map_items_override[attr_id]` (`sub_8C2CD3`, `-1` if absent).
       - If `override_w != -1`: `w = override_w` (replaces scaled default; `0` disables item).
       - If `w > 0`: if `total_slots + w >= 0x8000` (`32768`), `sub_8C287F` returns `0` and the loop breaks; otherwise appends `attr_id` `w` times and increments `total_slots += w`.
     - **Default baseline (`Assets/fx/Attr/ItemAttr/item_attr.json`):** 21 items have `values[0] > 0`, summing to `12,925 / 32,768 = 39.44%`.
  6. **Random Item Sampling (`0x89B521`, `0x89B545`, `0x8C2127`, `0x8C28BF`):**
     - **Box / open-cell roll (may return empty `-1`):** `idx = rand() % 0x8000` (`0x89B521`) or deterministic MSVC LCG `seed = seed * 214013 + 2531011; idx = (seed >> 16) & 0x7FFF` (`0x8C2127`) -> `RandomItemArray[idx]` (`0x8C28BF`). Overall drop rate is **`total_slots / 32768`** (NOT hardcoded `45%`!); per-item probability is **`effective_weight / 32768`**.
     - **Guaranteed roll (`0x89B545`):** `idx = rand() % total_slots` (`sub_8C2749`) -> `RandomItemArray[idx]` (always returns an item when `total_slots > 0`).
  7. **Pre-Allocation at Match Start (`0x729F44` `CPlayMap::ApplyInitialItems` -> `0x5BF485` / `0x5C0985` / `0x71FCFE`):**
     - Initial map items are **pre-assigned at match start** (capped at `0x258` = `600` initial slots via `0x89AEA3`), NOT rolled lazily on box destruction:
       - `cell_items` entries roll `rand() % 100 < chance`: if on a `FixedBox`/`MoveAbleBox`, bound to that box (`0x5BF485`/`0x5C0985`, taking priority over random roll); if on an open cell, spawned immediately (`0x71FCFE`).
       - Remaining breakable boxes (`FixedBox` & `MoveAbleBox`) roll `RandomItemArray[rand() % 32768]`: if `attr_id != -1`, bound to the box (`this[43] = uid`, `this[44] = attr_id`, `CItemMan::SetSlotPos` `0x89B56A`).
       - Pre-assignment enables **`Item/ItemScanner`** to reveal hidden items inside unbroken boxes and lets **`CGOTileMoveAbleBox`** carry its hidden item when pushed (`0x5C0682`).
- **Protected item ID (`0x5B617B` @ `0x5b61a0`):** `attr_id == 209` (`ItemClover` / `Item/ItemClover`) cannot be overwritten while visible.

## Flow / state machine
1. **Box Break -> Spawn (`0x5BF711` -> `0x5B6578`):**
   - Breakable box reaches `HP == 0` -> checks `CItemMan::IsItemActive(box.item_uid)` (`0x89AF95`) and `CGOItem::CanReplace` (`0x5B617B`) -> calls `CGOItem::Init(..., delay=break_anim_ticks, start=-1,-1)` -> `state = -1`, `arc_duration = 5`.
   - After `delay` ticks: plays SFX `69`. Over `5` ticks: scales `0 -> 100%`. On tick `5`: sets `state = 0` (`is_pickupable() == true`).
2. **Bomber Step -> Pickup (`0x59C2B2` -> `0x89D093`):**
   - Bomber enters/occupies cell `(col, row)`: first checks `CGOTileGround` trap (`0x89B145`/`0x89B623`).
   - Then if `!m_fAbNotEatItem` (`0x599BD8`) and `CGOItem` is visible (`0x58D4DA`) and `is_pickupable()` (`0x5B589E`):
     - `CItemMan::OnEatItem` (`0x89D093`) claims `uid` (`is_active = 0`, `owner_id = bomber_id`).
     - `charges != 0` -> adds to `CGOItemBox` / active slot.
     - `charges == 0` -> `CItemMan::EatItem` (`0x89CAC8`) applies passive abilities (`0x89C202`), mount (`type 2`), or `BlackDevil` (`type 3`).
3. **Bomber Death -> Re-Drop (`0x89C7B1` -> `0x71FC77`):**
   - `CollectDeathDropItems(dead_player_id, drop_pct)` selects random subset of `owner_id == dead_player_id` droppable slots, resets `owner_id = -1`, and calls `DropItemFromBomber` (`delay = 10`, `arc_duration = 15`, parabolic hop `-40px`).
4. **Finite Lifetime Expiry (`0x5B61F3` -> `0x5B6282`):**
   - Ticks down `remaining_ticks` -> `alpha 255 -> 170 -> blink 170/50 -> 0` (disabled).

## Test vectors (code-evidence)
- **TV-MI1 (Pop-Out & Flight Pickup Guard, `0x5B5C2A`, `0x5B589E`, `0x5B6282`):**
  - Box break spawn (`delay=3, start=(-1,-1)`): `arc_duration == 5`; `is_pickupable() == false` for ticks `0..7`; on tick `3` emits SFX `69`; on tick `8` transitions to `state = 0` and `is_pickupable() == true`.
  - Bomber drop (`delay=10, start=(120, 200)`): `arc_duration == 15`; at midpoint `t = 7` of flight, parabolic Y offset is `-40` px.
- **TV-MI2 (Lifetime Alpha & Expiry, `0x5B61F3`, `0x5B61D3`):**
  - `remaining_ticks = 167` -> `alpha == 255`; `166` -> `170`; `67` -> `170`; `66` (`66 & 3 == 2`) -> `50`; `65` (`65 & 3 == 1`) -> `170`; `0` -> `is_expired() == true` and item disabled.
- **TV-MI3 (1000-Slot Registration, Claim & Death Drop, `0x89AF2C`, `0x89B014`, `0x89C7B1`):**
  - Register `uid=5` (`Item/ItemBomb`) and `uid=6` (`RedDevil`), claim both for `player_id=1` -> both have `is_active == false, owner_id == 1`.
  - `collect_death_drop_uids(1, 100)` returns both `[5, 6]` (shuffled) and resets `owner_id == -1`.
  - An item with `undroppable == true` (`+260 != 0`) is excluded even at `drop_pct = 100`.
- **TV-MI4 (Hit-Drop Priority, `0x89C8C2`):**
  - Player `2` owns `uid=10 (attr_id=0)` and `uid=11 (attr_id=3)`. `pop_hit_drop_uid(2, true)` returns `11` first and resets its `owner_id = -1`; second call returns `10`.
- **TV-MI5 (4 Representative Items Dispatch, `0x89D093`, `0x89CAC8`, `0x89C202`, `0x89BDEA`):**
  - `Item/ItemBomb` -> `ApplyPassiveAbility(1)` -> `bomb_max_count + 1`.
  - `RedDevil` (`Assets/fx/Attr/ItemAttr/item_attr.json`: `values=[80,0,1,4,15,0,0,1]`) -> `ApplyPassiveAbility(4), (15)` -> auto-bomb/curse + `cur_speed = max_speed`.
  - `RemoteBomb` (`charges=3, type=28`) -> goes to `CGOItemBox`, not `EatItem`.
  - `Item/ItemTrap` (`charges=2, type=11, p0=2`) -> goes to `CGOItemBox`, places `TRAP_MINE` on `CGOTileGround`.
- **TV-MI6 (`CanReplace` Protection, `0x5B617B`):**
  - Visible `CGOItem` with `attr_id == 209` (`ItemClover`) returns `can_replace(1) == false`; any other `attr_id` returns `true`.
- **TV-MI7 (`Assets/fx` Data Sources & `IsAnimated` Dual Path, `0x89F9E0`, `0x5B6436`, `0x5B63DE`):**
  - `CItemAttr` loads `res://Assets/fx/Attr/ItemAttr/item_attr.json` (269 items, 16 ships, 120 undroppable).
  - `map_view.gd` loads `res://Assets/fx/ObjectTable/ObjectTable/objecttable.json` directly (4,522 entries, no `res://data/objecttable.json` fallback).
  - `CItemAttr.is_animated("Item/Bomb") == false` (direct `SpriteDB`), `CItemAttr.is_animated("SItem/Test") == true` (`ObjectTable` state `0`/`1` player).
- **TV-MI8 (Corrected Passive Ability Dispatch `0x89C202` against `Assets/fx/Attr/ItemAttr/item_attr.json`):**
  - `Item/ItemShoe` (`id=3`, `ab=4`): sets `can_kick = true`.
  - `Item/ItemPunch` (`id=4`, `ab=5`): sets `can_punch = true` (NOT `reverse_dir_ticks`).
  - `Item/ItemHollow` (`id=6`, `ab=7`): sets `hollow_ticks = 244` and clears `goggle_ticks = 0`.
  - `Item/ItemSkeleton0` (`id=7`, `ab=8`): sets `auto_bomb_ticks = 400` (`12s`), SFX `40` start / `39` end.
  - `Item/ItemSkeleton1` (`id=8`, `ab=9`): sets `reverse_dir_ticks = 400` (`12s`), SFX `40` start / `39` end.
  - `Item/ItemMoonWalk` (`id=9`, `ab=10`): sets `moonwalk_ticks = 144` (`4.32s`).
  - `Item/ItemSuperMan` (`id=10`, `ab=11`): sets `superman_ticks = 144` (`4.32s`), SFX `150` start / `149` end.
  - `Item/ItemGreenDevil` (`id=11`, `ab=12`): triggers `PopSingleHitDropItem(player_id, true)` (`0x89C8C2`, SFX `60`), dropping 1 owned droppable item (prioritizing `attr_id 3/4` then `<= 2`).
  - `Item/ItemLifeItem` (`id=13`, `ab=14`): increments `life_count + 1` (NOT `speed + 1`).
  - `Goggle` (`id=128`, `ab=17`): sets `goggle_ticks = 244` and clears `hollow_ticks = 0`.
- **TV-MI10 (`RandomItemArray` Override Merge & `item_drop_rate` Scaling, `0x8C20A1`, `0x8C287F`, `0x8C28BF`, `0x89B521`):**
  - Default map (`item_drop_rate = 100`, `items = []`): `total_slots == 12925` (`12925 / 32768 = 39.44%`), `Item/Bomb` has `3650` slots, `Item/Fire` `2800`, `Item/Roller` `2000`.
  - `Village10/map.json` (`item_drop_rate = 100`, 12/12 overrides including `ItemMaxPower=2000`, `ItemBomb=5500`, `ItemRoller=3000`, `ItemAirship=0`, `ItemAirshipBroken=200`, coins): `ItemAirship` has `0` slots (disabled), `Item/Fire` keeps default `2800` slots, `total_slots == 15760` (`48.10%`).
  - `Patrit01/map.json` (`item_drop_rate = 100`, 10/10 overrides including `ItemBond=300`, `ItemDart=300`, `ItemNiddle=300`, `ItemScanner=300`, `LucciBronze=50`): Bomb (`3650`), Fire (`2800`), Roller (`2000`) remain in pool alongside overrides (`LucciBronze` overrides `Item/CoinBronze` `800` -> `50`, `total_slots == 12430` = `37.93%`).
  - `Antarctic01/map.json` (`item_drop_rate = 100`, 23/25 overrides with `weight = 0`): all overridden items have `0` slots; remaining default items stay active (`total_slots == 8545` = `26.08%`), NOT `0%`.
  - Map with `item_drop_rate = 0` and no positive overrides: `total_slots == 0` -> `roll_random_item()` always returns `-1` (no random box drops).
- **TV-MI11 (`CItemAttr::FindByName` Prefix & Case Normalization, `0x89EE86`):**
  - `"Item/ItemBomb"`, `"Item/Bomb"`, `"bomb"`, `"Item/ItemNiddle"`, `"LucciBronze"` all resolve to their exact `attr_id` in `Assets/fx/Attr/ItemAttr/item_attr.json`.
- **TV-MI12 (Match-Start Pre-Allocation & `cell_items` Chance, `0x729F44`, `0x5BF485`, `0x5C0985`, `0x89AEA3`):**
  - Breakable boxes (`FixedBox` & `MoveAbleBox`) receive pre-assigned `(uid, attr_id)` at match start (capped at `600` initial slots); `cell_items` roll `rand() % 100 < chance` for BOTH boxed and open cells, taking priority over random box rolls; `ItemScanner` sees pre-allocated box items on maps without `cell_items`.

## Functions covered (address list)
- `0x5B589E`, `0x5B58C4`, `0x5B5922`, `0x5B5940`, `0x5B5C2A`, `0x5B5D09`, `0x5B6003`, `0x5B60E7`, `0x5B617B`, `0x5B61BF`, `0x5B61D3`, `0x5B61F3`, `0x5B6282`, `0x5B63DE`, `0x5B6436`, `0x5B6578`, `0x5B69AA`
- `0x578E84`, `0x593D9A`, `0x593E9F`, `0x597134`, `0x5971FD`, `0x59760E`, `0x5995CD`, `0x59966A`, `0x59974B`, `0x599A24`, `0x599D02`, `0x59C2B2`, `0x59C6CC`, `0x59F383`, `0x59F3AC`, `0x59F3CC`, `0x5A20B6`, `0x5A2100`, `0x5BF485`, `0x5BF524`, `0x5BF711`, `0x5C0682`, `0x5C0985`, `0x6ED78A`, `0x70048C`, `0x701B11`, `0x706E9E`, `0x7071AC`, `0x71F9C2`, `0x71FC77`, `0x71FCFE`, `0x725E7F`, `0x728F9E`, `0x728FC7`, `0x729F44`, `0x734272`, `0x744827`, `0x746264`, `0x746343`, `0x7A2CE5`
- `0x889DA8`, `0x889E0B`, `0x889ED4`, `0x89AE38`, `0x89AEA3`, `0x89AED8`, `0x89AF2C`, `0x89AF70`, `0x89B014`, `0x89B521`, `0x89B545`, `0x89B56A`, `0x89B587`, `0x89BA9A`, `0x89BDEA`, `0x89C202`, `0x89C7B1`, `0x89C8C2`, `0x89CA61`, `0x89CAC8`, `0x89D093`, `0x89D1B6`, `0x89D49F`, `0x89D56E`, `0x89DB3A`, `0x89EE86`, `0x89F3DE`, `0x89F7AB`, `0x89F9E0`, `0x8C11D1`, `0x8C2086`, `0x8C20A1`, `0x8C2127`, `0x8C235B`, `0x8C23C1`, `0x8C2749`, `0x8C287F`, `0x8C28BF`, `0x8C2A3D`, `0x8C2A91`, `0x8C2AB2`, `0x8C2CD3`, `0x8C2CF6`, `0x8C2DCB`, `0x8C2EA5`, `0x8C2FF1`, `0x8C337C`, `0x8C34AA`

## UNKNOWN
- None (0 UNKNOWNs — all `IAbilityObject` vtable slots `0xC347AC`, `CItemAttr` offset `+260` = `fields[7]`, `sub_5B5D09` bounce tables `0xE2FE4C..0xE2FFA4`, and `CItemMan::InitMatch` `0x89D56E` stream format are verified from `ca_unpacked.exe.i64`).
