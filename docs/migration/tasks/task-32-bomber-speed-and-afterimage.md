# Task 32: Bomber Movement Speed Unit, Speed Items & Afterimage ("Bóng mờ") Parity

## Problem Summary (Diagnosed from `ca_unpacked.exe.i64` vs `Client/`)

On-foot movement speed and speed-modifying items/buffs currently diverge from `ca_unpacked.exe.i64` in **5 concrete ways**:

1. **Wrong on-foot speed unit (`* 18.0` instead of `/ 0.03` = `* 33.3333 px/s`):**
   - In `CA.exe`, `CGOBomber::Update` (`0x5A6244` @ `0x5a64e6`) calls `CGOBomber::GetMovePixelsPerTick` (`0x595CB6`, `vtable+300`) -> `sub_59EC93(this + 1524, is_special_ground)` and passes the returned integer **directly as pixels per 30 ms tick** into `sub_59D894` -> `sub_59DA6F` (`MoveSimple`). Confirmed also in `CGOHedgehogBomber::OnStateTick` (`0x74A414`) and `sub_594E2C` (`dbl_C33EF8 = 33.333332`, `dbl_C25DE0 = 40.0`).
   - `Client/scripts/objects/cbomber_attr.gd::speed_to_pixels_per_sec()` currently multiplies by `18.0` (`speed = 5` -> `90 px/s` instead of `166.67 px/s`, **46% slower**), while `CGOShip.get_pixels_per_sec()` (`cgo_ship.gd`) already uses `float(speed) / 0.03`.
   - As a result, `Item/ItemRoller` (`+1` speed) only adds `+18 px/s` instead of `+33.33 px/s`, and `RedDevil` / `Skate` (`speed = speed_max`) feels nearly half as fast as the original game.
2. **Legacy `RedDevil` fallback mismatch (`+3` vs `= speed_max`):**
   - `CItemMan::ApplyPassiveAbility` (`0x89C202`) gives `RedDevil` (`attr_id=112`, `values=[80,0,1,4,15,0,0,1]`) ability `4` (`0x5995CD` `can_kick=true`) + ability `15` (`0x599526` `cur_speed = speed_max`).
   - `c_game_item_man.gd` applies `speed = speed_max`, but `cgo_bomber.gd::apply_item_legacy()` still sets `speed = mini(speed + 3, speed_max)`.
3. **Ginseng (`WildGinseng` / `MyriadGinseng`) cap off by `-1` on speed, bomb count, and bomb power:**
   - `sub_4ACF5A` (`0x4acf81..0x4acfdf`) initializes the Ginseng stat cap object (`CGOBomber + 9968`) to **`min(stat_max + 1, 10)`** for all three stats (speed, bomb power, bomb count).
   - `sub_4AD0AA` computes `min(cur_speed + 4, min(speed_max + 1, 10))` (no map `239` guard on speed; `sub_4AD113` / `sub_4AD0D1` skip on map `239`).
   - `cgo_bomber.gd` currently caps Ginseng at `speed_max` / `bombs_max` / `power_max` without the `+1` (capped at `10`), so a max-speed Bazzi (`speed_max=7`) stays at `7` instead of reaching `8 px/tick` (`266.67 px/s`).
4. **Wrong buff precedence & missing `SuperMan` in `get_effective_speed()` (`0x59EC93`):**
   - In `sub_59EC93`: `SuperMan` (`0x599AD5`, `144` ticks) / `CookieRoller` (`0x599AE7`, `77` ticks) / special char gauge (`0x59C703`, `char_id in {18,21,25,26}`) are evaluated **before** `Bond` (`0x599A12`, speed `2`) and return `speed_max` (or mount speed if mounted).
   - `cgo_bomber.gd::get_effective_speed()` checks `bond_ticks` first and ignores `superman_ticks` completely (also missing `superman_ticks` max-bomb/max-power in `get_effective_bomb_capacity()` / `get_effective_bomb_power()` per `0x5A021B` / `0x5A0274`).
5. **Afterimage ("Bóng mờ") speed bonus & trail state (`0x595CB6`, `0x5A2960`, `0x5A7C19`, `0x594D68`, `0x5A9322`, `0x6E1EA3`):**
   - `CGOBomber` stores `afterimage_style` (`this[2330]`, default `255` = none; slot `8` in `0x5A9322`) and `afterimage_speed_boost` (`this[2331]`, set to `1` when slot `8` has `a4 == 1`).
   - In `sub_595CB6`: if `this[2330] != 255 && this[2331] != 0 && speed >= 6`, adds **`+1 px` on 2 of every 3 ticks** (`tick % 3 != 0`, average **`+2/3 ≈ +0.667 px/tick` = `+22.22 px/s`**). Normal afterimage (`this[2331] == 0`) gives **0** speed bonus (visual 3–4 ghost trail only when `speed >= 6`).

## Expected Spec
- `docs/migration/specs/bomber_speed_and_afterimage.md` — authored by `/analyst`.

## Scope (IDA Addresses in `AnalizeVNClient/ca_unpacked.exe.i64`)
- **Speed Unit & Per-Tick Movement:**
  - `0x5A6244` (`CGOBomber::Update` @ `0x5a642d..0x5a65c8`: 18-slot trail ring buffer + `vtable+300` -> `vtable+296`)
  - `0x595CB6` (`CGOBomber::GetMovePixelsPerTick`, `vtable+300`: base speed + afterimage `+2/3 px/tick` bonus)
  - `0x59EC93` (`CGOBomber::GetStepPixelsPerTick`: `SuperMan`/`CookieRoller`/`0x59C703` > `Bond` > `Mount` > `Ginseng` > `cur_speed`)
  - `0x594E2C` (speed/tile timing reference: `dbl_C33EF8 = 33.333332`, `dbl_C25DE0 = 40.0`)
  - `0x59D894` (`CGOBomber::Move`) & `0x5A0F75` (`CGOBomber::OnStateTick`) & `0x74A414` (`CGOHedgehogBomber::OnStateTick`)
- **Speed Items & Ginseng:**
  - `0x599499` (`Item/ItemRoller` ability `3`: `speed + 1 <= speed_max`)
  - `0x599526` (`Skate` / `RedDevil` ability `15`: `cur_speed = speed_max`)
  - `0x5995CD` (`Item/ItemShoe` / `RedDevil` ability `4`: `can_kick = true`)
  - `0x599A24` / `0x599AD5` (`Item/ItemSuperMan` ability `11`: `144` ticks, max speed/bomb/power)
  - `0x5972E3` / `0x599AE7` (`Item/ItemCookieRoller`: `77` ticks, max speed)
  - `0x599A12` (`Bond` glue slow -> speed `2`)
  - `0x597134` (`Item/ItemHollow`: invisibility only, `0` speed effect)
  - `0x59C703` & `0x9752A8` (special char gauge `char_id in {18, 21, 25, 26}`)
  - `0x4ACF5A` (`CGinsengStats::Init`: `min(max + 1, 10)`), `0x4AD0AA` (speed `+4`), `0x4AD113` (power `+5`, skip map `239`), `0x4AD0D1` (bomb `+5`, skip map `239`), `0x5A021B`, `0x5A0274`
- **Afterimage ("Bóng mờ"):**
  - `0x594E1E` (`GetAfterimageStyle` `this[2330]`), `0x594E25` (`GetAfterimageSpeedFlag` `this[2331]`), `0x594D68` (`SetAfterimageSpeedFlag`), `0x594A06` (`GetTickCounter` `this[2466]`)
  - `0x5A7C19` (`SetAfterimageStyle`), `0x5A9322` (`EquipCosmeticSlot` `a3 == 8`, `a4 == 1` -> speed flag), `0x5A940C` (`ClearAfterimageSpeedFlag`), `0x6E1EA3` (`ApplyMatchAfterimageProfile`), `0x44EE7C` (category `12` cosmetic equip)
  - `0x5A2960` (`RenderAfterimageTrail`), `0x5A2788` (3–4 normal ghosts, `dword_E2E74C`), `0x5A2839` (10–12 speed ghosts, `dword_E2E768`), `0x592AC9` (`style in 4..22`)

## Files Allowed to Edit (during `/porter`)
- `Client/scripts/objects/cbomber_attr.gd` (`speed_to_pixels_per_sec()` -> `float(speed_val) / (TICK_MS / 1000.0)`)
- `Client/scripts/objects/cgo_bomber.gd` (`get_effective_speed()` precedence + `SuperMan` + `Ginseng` `min(speed_max + 1, 10)` cap, `get_effective_bomb_capacity()`/`get_effective_bomb_power()` `SuperMan` + `min(max + 1, 10)` cap, `get_move_pixels_per_tick()` with afterimage `+1` on `tick % 3 != 0`, `apply_item_legacy()` `RedDevil` -> `speed = speed_max`, afterimage state fields & trail rendering)
- `Client/tools/test_bomber_speed_and_afterimage.gd` (new headless test `TV-SP1..TV-SP7`)
- Existing tests that assert the old `* 18.0` pixel speed value (update to `speed / 0.03` if any)

## Acceptance Criteria
1. **TV-SP1 (Exact Speed Unit `speed / 0.03`):** `CBomberAttr.speed_to_pixels_per_sec(s)` equals `float(s) / 0.03` (`4 -> 133.33`, `5 -> 166.67`, `7 -> 233.33`, `8 -> 266.67`, `10 -> 333.33 px/s`), matching `CGOShip.get_pixels_per_sec()`.
2. **TV-SP2 (`ItemRoller`, `ItemShoe`, `Skate`, `RedDevil`):** `ItemRoller` adds `+1` (`+33.33 px/s`, capped at `speed_max`); `ItemShoe` sets `can_kick = true` without changing `speed`; `Skate` and `RedDevil` (both `CGameItemMan` and `apply_item_legacy`) set `speed = speed_max` (and `RedDevil` sets `can_kick = true`).
3. **TV-SP3 (Ginseng `+1` Overcap):** With `speed = 7, speed_max = 7` (Bazzi), activating Ginseng raises `get_effective_speed()` to `8` (`min(7 + 4, min(7 + 1, 10))`); with `speed_max = 10`, caps at `10`; `get_effective_bomb_capacity()` and `get_effective_bomb_power()` cap at `min(max + 1, 10)` (and skip on `current_map_id == 239`).
4. **TV-SP4 (`SuperMan`, `CookieRoller`, `Bond`, `Hollow` Precedence):** `SuperMan` (`144`t) and `CookieRoller` (`77`t) override `Bond` (`speed = 2`) and return `speed_max` (or mount speed when mounted); `SuperMan` also maximizes bomb capacity & power (`0x5A021B` / `0x5A0274`); `ItemHollow` does not change speed.
5. **TV-SP5 (Afterimage "Bóng mờ" Speed Bonus):** Normal afterimage (`style != 255, speed_boost == false`) adds `0 px/tick`; boosted afterimage (`style != 255, speed_boost == true`) adds `0 px/tick` when `speed < 6` and `+1 px/tick` on `tick % 3 != 0` (`+2 px` per 3 ticks = `+22.22 px/s`) when `speed >= 6` (`0x595CB6`).
6. **TV-SP6 (Afterimage Trail Thresholds):** Trail renders only when `style != 255 && speed >= 6`; normal mode uses `3` (`speed 6..7`) / `4` (`speed >= 8`) trail entries (`0x5A2788`), boosted mode uses `10` / `12` entries (`0x5A2839`).
7. All existing headless tests remain green.

## Golden Cases Needed (from Original Client -> `docs/migration/golden/`)
- **G-SP1 (Bazzi Baseline vs Roller vs RedDevil):** Original client recording of Bazzi crossing 10 tiles (400 px) at `speed = 5` (~2.40 s = 80 ticks) vs `speed = 7` after RedDevil (~1.71 s = 57 ticks).
- **G-SP2 (Max-Speed Bazzi + Ginseng):** Original client recording of Bazzi at `speed = 7` activating WildGinseng and crossing 10 tiles in ~1.50 s (50 ticks = `8 px/tick`).
- **G-SP3 (Speed Afterimage "Bóng mờ"):** Original client comparison of Bazzi at `speed = 7` with normal vs speed-boosted afterimage crossing 10 tiles (~1.71 s vs ~1.56 s).
