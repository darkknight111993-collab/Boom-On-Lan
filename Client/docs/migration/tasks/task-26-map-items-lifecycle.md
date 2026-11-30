# Task 26: Map Items Lifecycle & Central Match Item Manager (`CGOItem`, `CPlayMap` Item Grid, `CItemMan` / `CGameItemMan` Runtime Slots & Passive Ability Dispatch)

## Goal
Unify all on-map item storage, lifecycle, pickup, expiration, and death-drop rules under the original `CA.exe` 4-layer architecture (`CItemAttr` -> `CPlayMap` grid of `CGOItem` -> `CItemMan`/`CGameItemMan` 1000-slot runtime manager -> `CGOItemBox`), replacing the ad-hoc `_floating_items: Array[Dictionary]` in `map_view.gd` and manual string matching in `cgo_bomber.gd`.

Covers all map items: passive pickups (e.g., `Item/ItemBomb` bóng nước, `RedDevil` mặt quỷ đỏ, `Item/ItemGreenDevil`, `Item/ItemRoller`, `Fluid`), mounts (`type 2`), active pickups routed to `CGOItemBox` (e.g., `RemoteBomb` boom hẹn giờ/điều khiển, `Item/ItemTrap` bẫy chuột, `Banana`, `Bond`, `Needle`, `Shield`), and special death/airplane drops.

## Prerequisite
- Task 01 (`CItemAttr` + `CGOShip` — ported).
- Task 04 (`CGOTileFixedBox`, `CGOTileGround` — ported).
- Task 09 (`CGOItemBox` + initial `CGameItemMan` ground traps — verified).

## Expected Spec
- `docs/migration/specs/map_items_lifecycle.md` (+ mirror `Client/docs/migration/specs/map_items_lifecycle.md`) — authored by `/analyst`.

## Scope (IDA Addresses in `AnalizeVNClient/ca_unpacked.exe.i64`)
- **`CGOItem` Entity & Visual Lifecycle (RTTI `.?AVCGOItem@@` @ `0xe2ffac`, vtable `0xc35f64`):**
  - `0x5B6003` (`CGOItem::CGOItem`), `0x5B60E7` (`CGOItem::~CGOItem`)
  - `0x5B6578` (`CGOItem::Init`) -> `0x5B5C2A` (`CGOItem::Setup`), `0x5B6436` (`CGOItem::LoadSprite`)
  - `0x5B617B` (`CGOItem::CanReplace`, protects `attr_id == 209`), `0x5B589E` (`CGOItem::IsPickupable`: `state != -1 && !is_parachuting`)
  - `0x5B6282` (`CGOItem::Update`: spawn delay -> SFX `69`, `5`-tick box pop-out / `15`-tick flight arc, `30%` idle sparkle state `1`)
  - `0x5B61F3` / `0x5B61D3` (`CGOItem::UpdateLifetime` / `IsExpired`: fade/blink alpha `255 -> 170 -> 170/50`)
  - `0x5B5940` (`CGOItem::Render`: parabolic arc `4 * (70 * (t - dur/2)^2 / dur^2) - 40` + alpha)
  - `0x5B5D09` (`CGOItem::UpdateParachuteDrop` via `0x728FC7` / `0x5B58C4`)
- **`CPlayMap` Item Grid & Drop Hooks (RTTI `.?AVCPlayMap@@` @ `0xe24cbc`):**
  - `0x734272` (`CPlayMap::CPlayMap`: embedded `CGOItem[101×101]` @ `+0x5CD910`, `324B` each)
  - `0x71F9C2` (`CPlayMap::GetItem(row, col)`)
  - `0x728F9E` -> `0x725E7F` (`CPlayMap::CreateItem`: registers in `CItemMan` + initializes `CGOItem`)
  - `0x71FC77` (`CPlayMap::DropItemFromBomber`: re-activates `CItemMan` slot, `10`-tick delay, `15`-tick flight)
  - `0x5BF711` (`CGOTileFixedBox::OnHit`: reveals hidden box item with `spawn_delay = break_anim_ticks`, `5`-tick pop-out)
- **`CItemMan` / `CGameItemMan` Runtime Manager (RTTI `0xe48008` / `0xe47fec`):**
  - `0x89DB3A` (`CItemMan::CItemMan`: 1000-slot runtime table `this[11 + 5*uid]`, `1000`-entry pool `0x89D49F`/`0x89BA9A`, `0x8000` drop table `0x8C2EA5`/`0x8C2DCB`)
  - `0x89D56E` (`CItemMan::InitMatch`), `0x89AE38` (`CreateItemMan` factory in `CGameContext::Init` @ `0x6ED78A`)
  - `0x89AF2C` / `0x89AF70` / `0x89B56A` / `0x89B014` (slot attr/active/pos/claim mutators)
  - `0x89D093` (`CItemMan::OnEatItem`: `charges != 0` -> `CGOItemBox` active slot; `charges == 0` -> `0x89CAC8`)
  - `0x89CAC8` (`CItemMan::EatItem`) -> `0x89C202` (`ApplyPassiveAbility`, all passive cases `1..28, 99` including `Item/ItemBomb` & `RedDevil`) & `0x89B587` (`BlackDevil` `type=3`, SFX `196`, `6000ms`)
  - `0x89C7B1` (`CItemMan::CollectDeathDropItems`: collects eaten slots for dead bomber, shuffles, filters `*(attr+260) == 0`, rolls `% < drop_pct`)
  - `0x89C8C2` (`CItemMan::PopSingleHitDropItem`: hit/steal drop prioritizing `attr_id 3/4` then `<= 2`, SFX `60`)
- **Bomber Pickup Entry Point:**
  - `0x59C2B2` (`CGOBomber::CheckCellTrapAndItem`: ground trap check -> `CGOItem::IsPickupable` -> `IEatObject` pickup)

## Files Allowed to Edit (during `/porter`)
- `Client/scripts/objects/cgo_item.gd` (pure state/lifecycle fields & tick methods matching `0x5B5C2A`, `0x5B61F3`, `0x5B6282`, `0x5B589E`, `0x5B5940`)
- `Client/scripts/objects/c_game_item_man.gd` (expand `CGameItemMan` with 1000-slot runtime table, `register_map_item`, `on_eat_item`, `apply_passive_ability`, `collect_death_drops`, `pop_hit_drop`, and `CGOItem` grid lifecycle coordinator)
- `Client/scripts/objects/citem_attr.gd` (expose `is_undroppable` / `charges` / `item_type` / `params` helpers if missing)
- `Client/scripts/objects/cgo_bomber.gd` (delegate `apply_item` / passive ability dispatch to `CGameItemMan` + `CGOItemBox`)
- `Client/scripts/map_view.gd` (replace raw `_floating_items` dicts with `CGameItemMan` + `CGOItem` instances; wire box-break pop-out, bomber death drop, flame incinerate, and `IsPickupable` guard)
- `Client/tools/test_map_items_lifecycle.gd` (new headless test `TV-MI1..TV-MI7`)

## Acceptance Criteria
1. **TV-MI1 (Spawn & Pop-Out Pickup Guard):** Spawning a `CGOItem` from a broken box (`arc_duration = 5` ticks) or bomber drop (`delay = 10`, `arc_duration = 15` ticks) blocks pickup (`is_pickupable() == false`) until state transitions from `-1` to `0`.
2. **TV-MI2 (Finite Lifetime Fade/Blink Curve):** `CGOItem` lifetime alpha follows exact thresholds: `> 166` ticks -> `255`, `67..166` -> `170`, `1..66` -> `170` when `(ticks & 3) < 2` else `50`, `0` -> expired/removed.
3. **TV-MI3 (1000-Slot `CItemMan` Ownership & Death Drop):** Items registered via `CGameItemMan` (`uid 0..999`) track `is_active`, `owner_id`, `attr_id`, `(col, row)`; claiming sets `is_active = 0` & `owner_id = player_id`; `collect_death_drops(player_id, 100)` returns all droppable eaten items and resets `owner_id = -1`.
4. **TV-MI4 (Hit-Drop Priority `0x89C8C2`):** `pop_hit_drop(player_id, prefer_high=true)` prioritizes `attr_id` `3`/`4` over `0..2` and resets slot ownership.
5. **TV-MI5 (4 Representative Items End-to-End):**
   - `Item/ItemBomb` (`type 1, p0=1`) increments bomb count via `ApplyPassiveAbility`.
   - `RedDevil` (`type 1, params=[4,3,3,3,1]`) applies all non-zero passive abilities in order.
   - `RemoteBomb` (`type 28, charges=3`) routes into `CGOItemBox` (`charges > 0`) and dispatches through `CGameItemMan`.
   - `Item/ItemTrap` (`type 11, p0=2, charges=2`) routes into `CGOItemBox` and places a `TRAP_MINE` on `CGOTileGround`.
6. **TV-MI6 (`CanReplace` Guard `0x5B617B`):** Active special item `attr_id == 209` is not overwritten by a new spawn on the same cell.
7. **TV-MI7 (Zero Regressions):** Headless `test_map_items_lifecycle.gd`, `test_item_box_manager.gd`, `test_map_tiles.gd`, and `test_airship_logic.gd` all pass.

## Golden Cases Needed
- Optional: original client clip of breaking a box with `Item/ItemBomb` or `RedDevil` (observing pop-out arc + SFX `69`), and a player dying to confirm parabolic death-drop flight (`15` ticks) and 5-second fade/2-second blink before disappearing.
