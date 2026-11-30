# Bomber Movement Speed Unit, Speed Items & Afterimage ("Bóng mờ") (`Task 32`)

> **Source of truth:** `AnalizeVNClient/ca_unpacked.exe.i64` (IDA Pro `idalib-mcp`, base `0x00400000`) + `Client/Assets/fx/Attr/BomberAttr/bomber_attr.json` + `Client/Assets/fx/Attr/ItemAttr/item_attr.json`.

## Behavior summary
1. **Unified Movement Speed Unit (`1 speed unit = 1 pixel per 30 ms tick = 33.3333 px/s`):**
   - `CGOBomber::Update` (`0x5A6244` @ `0x5a64e6`) queries `CGOBomber::GetMovePixelsPerTick(is_special_ground)` (`0x595CB6`, `vtable+300`) once per fixed `30 ms` tick and passes the returned integer `v61` directly as the pixel budget into `CGOBomber::OnStateTick` (`0x5A0F75`, `vtable+296`) -> `CGOBomber::Move` (`0x59D894`) -> `CGOBomber::MoveSimple` (`0x59DA6F` @ `0x59dae8`).
   - Confirmed identically in `CGOHedgehogBomber::OnStateTick` (`0x74A414` @ `0x74a47f..0x74a5a7`) and `sub_594E2C` (`dbl_C33EF8 = 33.333332 = 1000/30`, `dbl_C25DE0 = 40.0`).
   - On-foot bombers and mounts (`CGOShip`) share the **exact same unit**: `px/s = speed / 0.03`.
2. **Exact Effective Speed Precedence (`sub_59EC93` @ `0x59EC93`):**
   - **Priority 1 — Full-Speed Buffs (`SuperMan` `0x599AD5`, `CookieRoller` `0x599AE7`, Special-Char Gauge `0x59C703`):** Evaluated **before** `Bond` (glue)! If mounted (`sub_58D4DA(this+2104) && sub_59C555(this) >= 0`), returns mount speed (`0x597EC6` alt speed if `is_special_ground`, else `ship.speed`); otherwise returns `speed_max` (`CGOBomber + 1612`).
   - **Priority 2 — `Bond` Glue Debuff (`0x599A12`):** Returns fixed **`2` px/tick** (`66.67 px/s`).
   - **Priority 3 — Active Mount (`CGOShip`):** If mounted and `ride_count >= 0`, returns mount speed (`alt_speed` on special ground else `ship.speed`). Kart fuel/boost modifiers are then applied in `CGOBomber::Update` (`0x5a64f0..0x5a6542`).
   - **Priority 4 — Ginseng Buff (`sub_598333` -> `sub_4AD0AA`):** Returns **`min(cur_speed + 4, ginseng_speed_cap)`**, where `ginseng_speed_cap = min(speed_max + 1, 10)` (`0x4ACF5A` @ `0x4acfc9..0x4acfdf`).
   - **Priority 5 — Base Walk Speed:** Returns `cur_speed` (`CGOBomber + 1624`).
3. **Speed Items & Ginseng Overcap (`0x599499`, `0x599526`, `0x599A24`, `0x597134`, `0x4ACF5A`):**
   - **`Item/ItemRoller` (`attr_id=2`, ability `3` @ `0x599499`):** `cur_speed = min(cur_speed + 1, speed_max)` (`+1 px/tick = +33.33 px/s`).
   - **`Item/ItemShoe` (`attr_id=3`, ability `4` @ `0x5995CD`):** `can_kick = true` only (`0` speed change).
   - **`Skate` (`attr_id=113`, ability `15` @ `0x599526`):** `cur_speed = speed_max`.
   - **`RedDevil` (`attr_id=112`, `values=[80,0,1,4,15,0,0,1]`):** applies ability `4` (`can_kick = true`) + ability `15` (`cur_speed = speed_max`).
   - **`Item/ItemHollow` (`attr_id=6`, ability `7` @ `0x597134`):** invisibility for `244` ticks (`7.32 s`); **no speed change**.
   - **`Item/ItemSuperMan` (`attr_id=10`, ability `11` @ `0x599A24`):** `144` ticks (`4.32 s`), SFX `150` start / `149` end; grants `speed_max` (`0x59EC93`), `bomb_max` (`0x5A021B`), and `power_max` (`0x5A0274`).
   - **`Item/ItemWildGinseng` / `Item/ItemMyriadGinseng` (type `48` @ `0x59A1B8`, `0x4ACF5A`):**
     - Caps are **`min(stat_max + 1, 10)`** for all three stats (speed, power, bomb count).
     - Speed (`0x4AD0AA`): `min(cur_speed + 4, min(speed_max + 1, 10))` (applies on all maps).
     - Power (`0x4AD113` via `0x5A021B` / `0x4AD0D1` via `0x5A0274`): `+5` capped at `min(max + 1, 10)` (skipped when map/channel ID `sub_8E9982 == 239`).
4. **Afterimage ("Bóng mờ") System & `Item/AdvMotionBlur` Speed Bonus (`0x595CB6`, `0x5A2960`, `0x5A2136`, `0x5A7C19`, `0x594D68`, `0x5A9322`, `0x6E1EA3`, `0x80251C`, `0x894C96`, `0x9206CE`):**
   - **Two paired items:**
     - **`Item/MotionBlur` (`0xc77c38`, `category == 12`, `slot_id == 8` in `0x89A1D7` / `0x44EE7C` / `0x5A9322`):** sets `afterimage_style` (`this[2330]` @ `+0x2468`, default `255` = none; setter `0x5A7C19`).
     - **`Item/AdvMotionBlur` (`0xc6cfa8`, `shop_item_type == 20`, passive buff slot `5` in `0x894C96` @ `0x894d81`; sprite `Client/Assets/fx/Item/AdvMotionBlur`):** owning `Item/AdvMotionBlur` in `CUserItemMan` (`sub_8B3707` in `0x80251C` @ `0x8025bc` & `0x9206CE` @ `0x92074c`) automatically calls `EquipCosmetic(-1, 8, 1)` -> `sub_594D68(bomber, 1)` -> sets **`afterimage_speed_boost` (`this[2331] = 1`)**. Requires an equipped `Item/MotionBlur` (`NeedMotionBlur` @ `0xc78168` in `0x8ABDB9`; `this[2330] != 255` guard in `0x595CB6`).
   - At match start (`sub_6E1EA3`), characters with `char_id == 18 || char_id == 37` force `style = 15` (`LegendaryBlur`), and characters with `char_id > 18` default `255 -> 0`; `afterimage_speed_boost` is loaded separately from the player profile (`a3->vtable+20`).
   - **Speed bonus (`sub_595CB6` @ `0x595cd2..0x595cff`):**
     - If `afterimage_style != 255 && afterimage_speed_boost != 0 && base_speed >= 6`: adds **`+1 px` when `tick_counter % 3 != 0`** (2 out of every 3 ticks = **`+2/3 ≈ +0.667 px/tick` = `+22.22 px/s`**).
     - Normal `Item/MotionBlur` without `Item/AdvMotionBlur` (`afterimage_speed_boost == 0`) gives **`+0 px/tick`** (purely visual).
   - **Trail & Sprite Rendering (`0x5A2960` -> `0x5A2788` / `0x5A2839` -> `0x5A2136`):**
     - Uses an 18-entry position ring buffer (`this[2292..2329]`, updated every tick in `0x5A6244` @ `0x5a642d..0x5a6448`). Renders only when `style != 255 && base_speed >= 6`:
       - Normal (`this[2331] == 0`, `0x5A2788`): `3` frames (`speed 6..7`) / `4` frames (`speed >= 8`), alpha `0xE2E74C = [0, 128, 80, 60]`.
       - Boosted (`this[2331] != 0`, `0x5A2839`): `10` frames (`speed 6..7`) / `12` frames (`speed >= 8`), drawn on odd indices (`a3 % 2 == 1`), alpha `0xE2E768 = [160, 128, 96, 64, 48, 32, 24, 16, 12, 8, 4, 1]`.
     - **All `afterimage_style` (`this[2330]`) visual modes (`0x5A2136` & `0x5A7C19` & `0x4C6AD1`):**
       - `0`, `1`: Character body ghost (`sub_58DC1E` @ `0x5a277b`).
       - `2`: `MotionBlur/RainbowBlur` (`Adjust`/`Static`/base @ `0xc34668..0xc346a8`), 8-color palette `0xE62624`, cycle `(idx + tick/4) % 8` (`char_id >= 19` falls back to `0` @ `0x5a240f`).
       - `3`: `MotionBlur/StripeBlur` (`Adjust`/`Static`/base @ `0xc34618..0xc34650`), 6-level gray palette `0xE6260C`, cycle `(idx + tick/2) % 6` (`char_id >= 19` falls back to `0`).
       - `4..22` (`sub_592AC9`, 19 styles in `0x5A7C19`): draws character ghost **plus** 12 directional `ObjectTable` sprites `MotionBlur/<Name>Blur00..11` (`00..03` tier 1, `04..07` tier 2 for `speed>=8` or `AdvMotionBlur`, `08..11` tier 3 for `speed>=8 && AdvMotionBlur`; dir offsets `dx=[-24,-32,-116,-32]`, `dy=[-44,-31,-44,-126]`, `dy-=25` mounted):
         `4=ShinyBlur`, `5=HeartBlur`, `6=CloverBlur`, `7=StarBlur`, `8=BigStarBlur`, `9=RoseBlur`, `10=FireBlur`, `11=SnowBlur`, `12=FortuneStarBlur`, `13=FireKingBlur`, `14=BublefishBlur`, `15=LegendaryBlur`, `16=DarkDustBlur`, `17=BubbleBlur`, `18=BinggleBlur`, `19=MaridBubbleBlur`, `20=BazziBubbleBlur`, `21=UniBubbleBlur`, `22=GalagaBlur`.
       - `> 100` (`0x5A04A4` -> `0x5A0413` -> `0x4C6AD1`): ground trail `"MotionBlur/FloorEffect%d_%d"` (`0xc23218`).

## Class / state (original class -> Godot class)

### 1. `CBomberAttr` (`0xe5471c`) -> `Client/scripts/objects/cbomber_attr.gd`
- `const TICK_MS := 30.0` (`0x594E2C` `dbl_C33EF8 = 33.333332`)
- `speed_to_pixels_per_sec(speed_val: int) -> float`: returns `float(speed_val) / (TICK_MS / 1000.0)` (`float(speed_val) * 33.333333...`).

### 2. `CGOBomber` (`0xe22590`, vtable `0xc349ec`) -> `Client/scripts/objects/cgo_bomber.gd`
- **Original fields (byte offsets from `CGOBomber*`):**
  - `+1612` (`this[403]`): `speed_max` (encrypted int, read in `0x59EC93` @ `this+88`, `0x599499` / `0x599526` @ `this+20`)
  - `+1624` (`this[406]`): `cur_speed` (encrypted int, read in `0x59EC93` @ `this+100`, mutated in `0x599499` / `0x599526` @ `this+23`)
  - `+1780` (`1532 + 62*4`): `hollow_ticks` (`244` in `0x597134`, no speed effect)
  - `+1804` (`this[451]`): `bond_ticks` (`sub_599A12`, forces speed `2`)
  - `+1964` (`1532 + 108*4`): `superman_ticks` (`144` in `0x599A24`, checked by `0x599AD5`)
  - `+1976` (`1532 + 110*4` + 4): `cookie_roller_ticks` (`77` in `0x5972E3`, checked by `0x599AE7`)
  - `+9168..+9315` (`this[2292..2329]`): `18 × (x, y)` afterimage trail ring buffer + write index (`this[2329]`)
  - `+9320` (`this[2330]`, `+0x2468`): `afterimage_style: int = 255` (`0x594E1E` / `0x5A7C19`)
  - `+9324` (`this[2331]`, `+0x246C`): `afterimage_speed_boost: bool = false` (`0x594E25` / `0x594D68`)
  - `+9864` (`this[2466]`): `move_tick_counter: int` (`0x594A06`, used for `% 3 != 0`)
  - `+9968` (`this[2492]`): embedded `CGinsengStats` (`0x4ACF20` / `0x4ACF5A`: `+0` speed cap, `+12` power cap, `+24` bomb cap)
- **Godot methods to align:**
  - `get_effective_speed(on_special_tile: bool = false) -> int` (`0x59EC93`)
  - `get_move_pixels_per_tick(on_special_tile: bool = false) -> int` (`0x595CB6`: adds `1` when `afterimage_style != 255 and afterimage_speed_boost and base >= 6 and (move_tick_counter % 3) != 0`)
  - `get_effective_bomb_capacity() -> int` (`0x5A021B` + `0x4AD113`: `SuperMan` -> `bombs_max`; Ginseng -> `mini(cap + 5, mini(bombs_max + 1, 10))` except map `239`)
  - `get_effective_bomb_power() -> int` (`0x5A0274` + `0x4AD0D1`: `SuperMan` -> `power_max`; Ginseng -> `mini(power + 5, mini(power_max + 1, 10))` except map `239`)

## Formulas and constants (with addresses)
- **Tick rate & speed unit (`0x594E2C`, `0x5A6244`, `0x59DA6F`, `0x74A414`):**
  - `TICK_SEC = 0.03` (`1000 / 30 = 33.333332` ticks/s, `dbl_C33EF8 @ 0xC33EF8`)
  - `CELL_SIZE = 40.0` (`dbl_C25DE0 @ 0xC25DE0`)
  - `pixels_per_second = float(speed_px_per_tick) / 0.03`
- **Ginseng overcap (`0x4ACF5A`, `0x4AD0AA`, `0x4AD113`, `0x4AD0D1`):**
  - `ginseng_speed_cap = min(speed_max + 1, 10)` (`0x4acfc9..0x4acfdf`)
  - `ginseng_power_cap = min(power_max + 1, 10)` (`0x4acfa5..0x4acfbc`)
  - `ginseng_bomb_cap = min(bomb_max + 1, 10)` (`0x4acf81..0x4acf98`)
  - `ginseng_speed = min(cur_speed + 4, ginseng_speed_cap)` (`0x4ad0be`)
  - `ginseng_power = min(cur_power + 5, ginseng_power_cap)` (skip if `map_id == 239`, `0x4ad129`)
  - `ginseng_bomb = min(cur_bomb + 5, ginseng_bomb_cap)` (skip if `map_id == 239`, `0x4ad0e7`)
- **Afterimage ("Bóng mờ") speed bonus (`0x595CB6` @ `0x595cd2..0x595cff`):**
  - `bonus_px = 1 if (afterimage_style != 255 and afterimage_speed_boost and base_speed >= 6 and (tick % 3 != 0)) else 0`
  - Average effective rate over 3 ticks: `base_speed + 2/3 px/tick` = `(base_speed + 0.6667) / 0.03 px/s` (`+22.22 px/s`).
- **Afterimage trail tables (`0x5A2960`, `0x5A2788`, `0x5A2839`, `0x592AC9`):**
  - Trail length: normal = `3` (`speed 6..7`) / `4` (`speed >= 8`); boosted = `10` (`speed 6..7`) / `12` (`speed >= 8`).
  - Normal alpha table (`0xE2E74C`): `[0, 128, 80, 60]`.
  - Boosted alpha table (`0xE2E768`): `[160, 128, 96, 64, 48, 32, 24, 16, 12, 8, 4, 1]` (rendered when `a3 % 2 == 1`).
  - `sub_592AC9(style)`: returns `true` iff `4 <= style <= 22` (sprite-backed afterimage styles).
- **Special-char gauge IDs (`0x9752A8` via `0x59C703`):** `char_id in {18, 21, 25, 26}`.

## Flow / state machine
1. **Per-tick movement (`0x5A6244`):**
   - Push current `(x, y)` into 18-slot trail ring buffer (`this[2292..2329]`).
   - Query `is_special_ground = sub_5BFDFE(ground_tile)`.
   - Compute `v61 = GetMovePixelsPerTick(is_special_ground)` (`0x595CB6`):
     - `base = GetStepPixelsPerTick(is_special_ground)` (`0x59EC93`).
     - If `afterimage_style != 255 && afterimage_speed_boost && base >= 6 && (tick % 3 != 0)`: `v61 = base + 1`, else `base`.
   - If riding Kart (`sub_599C5D`): apply fuel curve (`< 240` -> `/2`, `== 0` -> `2`) and boost (`* 2`).
   - Pass `&v61` to `OnStateTick` (`0x5A0F75`) -> `Move` (`0x59D894`) -> `MoveSimple` (`0x59DA6F`).
2. **Cosmetic slot 8 equip (`0x44EE7C` -> `0x5A9322`):**
   - Category `12`, `slot_id == 8`: if `variant_id == 1` -> `SetAfterimageSpeedFlag(1)` (`0x594D68`); else -> `SetAfterimageStyle(variant_id)` (`0x5A7C19`).

## Test vectors (code-evidence)
- **TV-SP1 (Speed Unit, `0x594E2C` / `0x5A6244` / `0x74A414`):** `speed_to_pixels_per_sec(5) == 5.0 / 0.03` (`166.6667`), `speed_to_pixels_per_sec(7) == 7.0 / 0.03` (`233.3333`), `speed_to_pixels_per_sec(10) == 10.0 / 0.03` (`333.3333`).
- **TV-SP2 (Roller / Shoe / Skate / RedDevil, `0x599499` / `0x5995CD` / `0x599526`):** Bazzi (`speed=5, speed_max=7`): `ItemRoller` -> `6`; `ItemShoe` -> `speed` stays `6`, `can_kick == true`; `RedDevil` (both `CGameItemMan` and `apply_item_legacy`) -> `speed == 7`, `can_kick == true`; `Skate` -> `speed == 7`.
- **TV-SP3 (Ginseng Overcap, `0x4ACF5A` / `0x4AD0AA` / `0x4AD113` / `0x4AD0D1`):** Bazzi (`speed=7, speed_max=7, power_cur=7, power_max=7, bombs_cur=10, bombs_max=10`) with `ginseng_ticks > 0` -> `get_effective_speed() == 8` (`min(7+4, min(7+1, 10))`), `get_effective_bomb_power() == 8`, `get_effective_bomb_capacity() == 10` (capped at `10`); on `current_map_id == 239`, speed still returns `8` while bomb/power return base values.
- **TV-SP4 (Precedence: `SuperMan` / `CookieRoller` > `Bond`, `0x59EC93` / `0x5A021B` / `0x5A0274`):** Bazzi (`speed=5, speed_max=7`) with `bond_ticks=100` -> `2`; adding `superman_ticks=144` or `cookie_roller_ticks=77` -> `7` (overrides `Bond`); `superman_ticks > 0` also returns `bombs_max` and `power_max`; `hollow_ticks=244` leaves speed unchanged (`5`).
- **TV-SP5 (Afterimage "Bóng mờ" Speed Bonus, `0x595CB6`):**
  - `style=255, speed_boost=true, speed=7` -> `bonus = 0` (`7 px/tick`).
  - `style=4, speed_boost=false, speed=7` -> `bonus = 0` (`7 px/tick`).
  - `style=4, speed_boost=true, speed=5` -> `bonus = 0` (`5 px/tick`, below threshold `6`).
  - `style=4, speed_boost=true, speed=7`: over ticks `0, 1, 2` -> returns `7, 8, 8` px (total `23 px` / 3 ticks = `7.6667 px/tick` = `255.56 px/s`).
- **TV-SP6 (Afterimage Trail Lengths, `0x5A2960` / `0x5A2788` / `0x5A2839`):** `speed=5` -> `0` trail; `style=4, speed_boost=false` -> `3` (`speed 6..7`), `4` (`speed >= 8`); `style=4, speed_boost=true` -> `10` (`speed 6..7`), `12` (`speed >= 8`).
- **TV-SP7 (Match-Start Default Style, `0x6E1EA3`):** `char_id=18` or `37` -> `style=15`; `char_id=20` with `style=255` -> `style=0`; `char_id=0` with `style=255` -> `style=255`.

## Functions covered (address list)
- `0x5A6244`, `0x595CB6`, `0x59EC93`, `0x594E2C`, `0x59D894`, `0x59DA6F`, `0x5A0F75`, `0x74A414`
- `0x599499`, `0x599526`, `0x5995CD`, `0x599A12`, `0x599A24`, `0x599AD5`, `0x599AE7`, `0x597134`, `0x5972E3`, `0x597EC6`, `0x59C555`, `0x59C703`, `0x9752A8`
- `0x4ACF5A`, `0x4AD0AA`, `0x4AD113`, `0x4AD0D1`, `0x59A1B8`, `0x59F515`, `0x5A021B`, `0x5A0274`
- `0x594A06`, `0x594D68`, `0x594E1E`, `0x594E25`, `0x592AC9`, `0x5A7C19`, `0x5A9322`, `0x5A940C`, `0x59B9E1`, `0x44EE7C`, `0x6E1EA3`, `0x5A2960`, `0x5A2788`, `0x5A2839`, `0x5A2136`, `0x5A04A4`, `0x5A0413`, `0x4C6AD1`, `0x80251C`, `0x894C96`, `0x89A1D7`, `0x9206CE`

## UNKNOWN
- `sub_5A0F75` case `20..23` (`JUMPOUT(0x131E656)`) and `sub_598333` (`JUMPOUT(0x131DF8E)`): VMProtected stubs in `ca_unpacked.exe.i64`; movement speed unit is independently proven by `0x595CB6` + `0x5A6244` + `0x59D894` + `0x74A414` + `0x594E2C`, and Ginseng active-state behavior is proven by `0x59A1B8` + `0x4ACF5A` + `0x4AD0AA..0x4AD113`.
- Numeric server-side Shop DB row IDs for `Item/AdvMotionBlur` and each `Item/MotionBlur` style: server-pushed catalog is not embedded in `ca_unpacked.exe.i64`, though client item codes (`"Item/AdvMotionBlur"`, `"Item/MotionBlur"`), `shop_item_type == 20`, buff slot `5`, cosmetic `category == 12 / slot == 8`, and all 23 style IDs (`0..22` + `>100`) are 100% verified.
- `sub_97DD2C` in `0x4ACF5A` (per-channel/event override of Ginseng caps): deferred unless event-channel rules are ported (`UNKNOWN`, non-blocking for offline classic/monster modes).
