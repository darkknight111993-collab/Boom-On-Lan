# Active Items VFX, Character Animations, Projectiles & SFX (`Task 17`)

> **Source of truth:** `AnalizeVNClient/ca_unpacked.exe.i64` (IDA Pro `idalib-mcp`, base `0x00400000`) + `Client/data/objecttable.json` + `Client/Assets/fx/Item/*` + `Client/Assets/fx/Wave/*`.

## Behavior summary
1. **Shield (`type 29/53/54`) & TeamShield (`type 51`, `0x5A585E`, `0x5A0D6F..0x5A0E17`):**
   - `CGOBomber` owns 4 real animated `Sprite2D` ring overlays loaded from `ObjectTable` (each has **8 frames `[0..7]` at 1 tick = 30ms per frame**, looping):
     - `"Item/ShieldOn"` (`this + 2776`, `0xc34700`) and `"Item/ShieldFlash"` (`this + 2920`, `0xc346ec`) for personal shield (`2000ms = 67` ticks).
     - `"Item/TeamShieldOn"` (`this + 3064`, `0xc346d8`) and `"Item/TeamShieldFlash"` (`this + 3208`, `0xc346c0`) for team shield (`5000ms = 166` ticks).
   - **Exact render & switch (`0x5A7919..0x5A7AF6`):**
     - Rendered at bomber `(x, y)` (shifted **`y -= 25`** when riding a mount @ `0x5a793d`) with alpha **`191 / 255 = 0.749`** (`0x5a79b7`, `0x5a7986`).
     - Switch threshold is **`param1` from `item_attr.json`** (`1000ms = 33` ticks for `Shield`, `this[1800]` / `this[1806]`): while `remaining > flash_ticks`, render `*On` and advance ping-pong counter **`+1`/tick**; when `remaining <= flash_ticks`, render `*Flash` and advance **`+3`/tick** (3× faster!).
     - Ping-pong frame across 8 frames (`0x5a7aa0..0x5a7ac4`): `frame = ((8 - (anim % 8)) % 8) if ((anim / 8) % 2 == 1) else (anim % 8)`.
     - Play `"Itm_ShieldFlash"` once when entering flash phase; play `"Itm_ShieldProtect"` when absorbing a flame hit.
2. **Dart (`type 21`, `0x599ECE` -> `0x57EC06`):**
   - **Character animation:** trigger `STATE_THROW_BASE + ot_dir` (`16..19`, 6 ticks, returns to `STATE_STOP_BASE + ot_dir` via `0x5A0F75`).
   - **Exact SFX:** `"Itm_ThrowDart"` (`SFX 160` @ `0xE35674`), NOT `"Wave/Dart"`.
   - **Exact spawn & `Item/ThrownDart` orientation (`0x599f8d..0x599f9d`, `0x57ec39..0x57ec4a`, `objecttable.json`):**
     - Spawn at bomber cell center `(40 * gx + 20, 40 * (gy + 1) - 20)` + `map_origin`, rendered at `z_index = 40 + cell.y` (above tiles and bombers).
     - `ObjectTable` states for `Item/ThrownDart` are `0=Left, 1=Up, 2=Right, 3=Down` → mapping from `CGOBomber.dir` (`0=D, 1=U, 2=L, 3=R`) is **`DIR_FRAMES = [3, 1, 0, 2]`** (matching `BOMBER_DIR_TO_OT_DIR`), fixing the swapped Left/Right bug (`[3, 1, 2, 0]`).
     - Must initialize sprite frame **in `_ready()`** (after `sprite_node` is created) as well as in `setup()`.
   - **Exact collision (`0x599ECE` @ `0x599fa2..0x59a002` + `0x57EC6C`):** raycast at fire time across full map bounds (`_cols × _rows`) stopping on map boundary, **first active bomb** (detonates on arrival, delay `1200 * dist / 1000` ms), or **solid wall/box** (`get_tile_kind(col, row) in [1, 2]`). `CGODart::Update` (`0x57EC6C`) is pure 30px/tick visual flight (`traveled + 30 > max_dist` -> expire); does NOT directly rescue/pop trapped bombers or hit monsters.
3. **Spring (`type 26`, `0x59A458` -> `0x598B26` -> `0x598840`):**
   - **Pre-use guards (`0x59A458` + `0x59D510`):**
     - Blocked while mounted (`sub_58D4DA(this + 142)`), dead/in-bubble, already jumping (`states 31..34`), sliding (`27..30`), throwing (`16..19`), drilling (`35..38`), or any locked state (`sub_59D510`).
     - Blocked if starting cell `(row, col)` has **`no_spring` flag** (`sub_72985E` @ `0x59a508`), or if standing inside a `CGOTilePassable` whose exit in facing `ot_dir` (`0=L, 1=U, 2=R, 3=D` @ `0xC7B88C`) is blocked (`!sub_5C1027` @ `0x59a522`).
   - **Tile & obstacle scan (`0x59a52f..0x59a5cc`, `0x5CA183`, `0x5CA167`, `0x72C18E`):**
     - Steps forward cell-by-cell in facing `ot_dir` (`jumped = 0`):
       - **Hard abort (`return 0`):** out of map bounds (`!sub_726BBD`) OR cell has **`no_spring` (`sub_72985E`)**, populated at `CPlayMap::LoadMap` (`0x735EBD` -> `0x7298E9`) from `sub_5CA183(CTileInfo)`:
         - `type 1` (`CGOTileStatic`): `b[12..15] != 0` (**161 tiles** in `TileInfoList/data.xml`, e.g. `Rock10`, `CenterStatic00..03`, `Z_Candlelight`, `Z_Fork` -> **cannot jump**; remaining **1,517** Static tiles have `b[12..15] == 0` -> **jumpable**).
         - `type 3` (`CGOTilePassable`): `b[28..31] != 0` (**2 tiles**: `Tile10_Passable/BasicBlock_pass00`, `BasicBlock_pass01` -> **cannot jump**).
         - `type 0` (`Ground`), `type 2` (`FixedBox`), `type 4` (`MoveAbleBox`/`Deco`): always `0` (jumpable).
       - **Jumpable obstacle (`++jumped`, continue if `<= 3`):**
         - `sub_72C18E(map, row, col, 1, 0)`: `sub_729890` (Static wall, Box, or `Ground` with `is_special_ground != 0` `b[24]` via `0x5CA167`), OR active Bomb (`sub_7297EE` @ `0x98A020`), OR blocking NPC/entity (`sub_729826` @ `0x9C5C78`);
         - OR `CGOTileFixedBox` (`0x7292F3`) / `CGOTileMoveAbleBox` (`0x71FBFD`);
         - OR `CGOTilePassable` (`0x7293B4`) whose entry from facing `ot_dir` is blocked (`!sub_5C0EE2`).
       - **Valid landing cell (first non-obstacle cell):** requires `1 <= jumped <= 3` and `jumped <= avail_charges`; in 2P local split-scroll mode (`sub_99AEE3 == 2 && sub_71FDC2`), also checks `sub_72906D` camera tether bounds. Consumes `jumped` charges.
   - **Character animation & integer parabolic leap (`0x598B26` -> `0x598840`):**
     - Enters **`STATE_SLIDE_JUMP_HOLD_BASE + ot_dir` (`31..34`)** at `0x598b6a` (`SetState(ot_dir + 31, 2097)`); immune to monster touch damage while in `31..34` (`0x592F29`); returns to `STATE_STOP_BASE + ot_dir` (`state - 19` @ `0x598b1b`) on landing.
     - **Init (`0x598B26`):** `D = max(|40*target_col - x0|, |40*target_row + 39 - y0|)`; `T = (D + 6) / 7 - 1 + (2 if ot_dir == 1 else 0)`; `H = 5 * (jumped + (7 if ot_dir == 1 else 6))`; `denom = max(1, (T * T) / H)`; `peak = (T * T) / denom`.
     - **Per-tick 30ms update (`0x598840`):** strips previous `dy = min(0, T*T / denom - peak)` to recover ground `(gx, gy)`, steps primary axis **`7 px/tick`** toward `(40*target_col, 40*target_row + 39)` (linearly interpolating secondary axis), decrements **`T -= 2`** (symmetric `+T0 -> 0 -> -T0`), and applies `new_dy = min(0, T*T / denom - peak)` to `pos.y`. Bomber's cell tracks ground `(gx, gy)` rather than snapping to target cell on tick 0.
   - **Exact SFX:** `"Itm_Spring"` (`SFX 147`, or `200` when `a4 != 0` @ `0x59a65a`).
4. **Drill (`type 27`, `0x59A700`):**
   - **Character animation:** enters **`STATE_DRILL_BASE + ot_dir` (`35..38`)** (`0x5A0F75` automatically returns to `STATE_STOP_BASE + ot_dir` on finish), locks movement for the drill anim duration (`drill_ticks = 12` ticks), breaks the adjacent destructible block, and plays `"Itm_Drill"` (`SFX 44`).
5. **Sensor (`type 30`, `0x59C5F7` / `0x7264DE` / `0x734345`):**
   - Active for `30000ms = 1000` ticks (`sensor_ticks`), warning flash last `param1 = 5000ms` (`166` ticks).
   - While `sensor_ticks > 0`, `map_view.gd` draws **`"Game/Sensor"`** (`0xc56d04` @ `0x734345`, decoded in `Client/Assets/fx/Game/Sensor`) on every cell reachable by active bombs' 4-way blast rays (respecting walls, boxes, and directional passable tiles). Clears sprites when bombs explode or `sensor_ticks == 0`.
6. **Ground Traps (`type 11`, `0x59AA2B` / `0x89B623`) & Bubble Items (`22/23/45/46`):**
   - **Exact SFX from `Client/Assets/fx/Wave/`:**
     - Place traps: `Banana` -> `"Itm_PutBanana"`, `Bond` -> `"Itm_PutBond"`, `Mine` -> `"Itm_PutTrap"`, `Pushpin` -> `"Itm_PutTrap"`.
     - Trigger traps: `Banana` -> `"Itm_UseBanana"` (bomber enters `STATE_SLIDE_JUMP_BASE + ot_dir` `27..30`), `Bond` -> `"Itm_UseBond"`, `Mine` -> `"Itm_UseTrap"`.
     - Bubble rescue: `Needle` (`23`) -> `"Itm_Niddle"` + `STATE_RELEASE` (`26`), `SJNeedle1..7` (`46`) -> `"Itm_SJNeedle%d"`, `CokeNeedle` -> `"Itm_CokeNeedle"`, `CpNiddle` (`45`) -> `"Itm_CoupleNiddle"` + `STATE_RELEASE` (`26`), `Oxygen` (`22`) -> `"Cha_Release"`.
7. **Speed/Mount Active Buffs (`CookieRoller` `34`, `MountUpgrade` `12`, `Motor` `13`):**
   - `CookieRoller` (`0x5972E3`, `77` ticks, SFX `"Itm_CookieRoller"`): grants max-speed boost (`speed_max` or `maxi(speed + 2, speed_max)`, capped at `10`, per `0x59EC93` `speed_max` override branch).
   - `MountUpgrade` (`12`, `0x59ADD8`, SFX `"Itm_UseCan"` / `"Itm_UseSpanner"`) & `Motor` (`13`, `0x59AEA1`, SFX `"Itm_UseMotor"`): `mount_upgrade_lock_ticks = 33` ticks locks movement input while flashing the upgraded mount.
8. **WildGinseng / MyriadGinseng (`type 48`, `0x593EAE` -> `0x59A1B8` -> `0x59F515`):**
   - **Works in Classic Arena** (blocked if `in_bubble` or `ginseng_ticks > 0`).
   - Stat buffs: **`+4` speed** (`mini(speed + 4, speed_max)`, `0x59EC93` -> `0x4AD0AA`), **`+5` bomb capacity** (`mini(bombs_cur + 5, bombs_max)`, `0x5A021B` -> `0x4AD113`), **`+5` bomb power** (`mini(power_cur + 5, power_max)`, `0x5A0274` -> `0x4AD0D1`).
   - 3-phase sprite overlay (`0x5745C3` / `0x5A787B`, `y -= 25` when mounted): `"Item/GinsengEffectStart"` (8f) -> `"Item/GinsengEffectOn"` (8f loop) -> `"Item/GinsengEffectOff"` (8f).
   - Exact SFX: `"Itm_Ginseng_Start"` (`224` on foot) / `"Itm_Ginseng_Start_Sp"` (`225` on mount) and `"Itm_Ginseng_End"` on expiry.
   - User-confirmed durations (VMProtected tail `0x131E0B5`): `WildGinseng` (`param2=0`) = **`10s` (`333` ticks)**, `MyriadGinseng` (`param2=1`) = **`15s` (`500` ticks)** @ 30ms.

## Class / state (original class -> Godot class)
- **`CGOBomber` (`Client/scripts/objects/cgo_bomber.gd`):**
  - Shield ring child `Sprite2D` (`sp_shield_ring`, `z_index` above body/cosmetics) + `shield_is_team: bool` + `shield_anim_tick: int` + `shield_flash_sfx_played: bool`.
  - Spring leap state: `spring_ticks: int`, `spring_total_ticks: int`, `spring_start_pos: Vector2`, `spring_target_pos: Vector2`, `spring_target_cell: Vector2i`, `spring_peak_height: float` (`is_spring_jumping: bool`).
  - Drill anim lock: `drill_ticks: int` (plays `STATE_DRILL_BASE + ot_dir`).
  - `get_effective_speed()`: includes `cookie_roller_ticks > 0` speed boost.
  - `can_move()`: returns `false` while `spring_ticks > 0` or `drill_ticks > 0` or `mount_upgrade_lock_ticks > 0`.
- **`CGODart` (`Client/scripts/objects/cgo_dart.gd`):**
  - `DIR_FRAMES = [3, 1, 0, 2]` (`0=D->3, 1=U->1, 2=L->0, 3=R->2`, verified from `ObjectTable` `Item/ThrownDart`).
  - `tile_blocked_callback: Callable` (`func(cell: Vector2i) -> bool`) to stop on walls/boxes.
  - `z_index = 40 + cell.y` so dart always renders above ground/walls/bombers.
- **`MapView` (`Client/scripts/map_view.gd`):**
  - `_fire_dart(p)`: plays `"Itm_ThrowDart"`, triggers `p.trigger_throw_anim()`, wires `dart.tile_blocked_callback` to `get_tile_kind(c.x, c.y) in [1, 2]`.
  - `_step_sensor_overlay()`: renders/clears red semi-transparent blast-zone preview `ColorRect`/tiles while any player has `sensor_ticks > 0`.
  - `_try_place_specific_ground_trap()` & ground trap triggers: play exact `Itm_Put*` / `Itm_Use*` SFX.

## Formulas and constants (with addresses)
- `SHIELD_RING_FRAMES = 8` @ `1` tick/frame (`30ms`) — `ObjectTable` (`Item/ShieldOn`, `Item/ShieldFlash`, `Item/TeamShieldOn`, `Item/TeamShieldFlash`).
- `THROWN_DART_DIR_FRAMES = [3, 1, 0, 2]` — `ObjectTable` `Item/ThrownDart` (`0=Left, 1=Up, 2=Right, 3=Down`) + `0x57ec4a`.
- `DART_SFX = "Itm_ThrowDart"` (`SFX 160` @ `0xE35674`).
- `SPRING_STATE_BASE = 31` (`STATE_SLIDE_JUMP_HOLD_BASE + ot_dir`, `0x598b6a`), `total_ticks = (dist_px + 6) / 7 - 1 (+2 if Up)` (`0x598bb2`, `0x598c05`), `peak_height = 5 * (jump_cells + (7 if Up else 6))` (`0x598be5`, `0x598c3a`).
- `DRILL_STATE_BASE = 35` (`STATE_DRILL_BASE + ot_dir`, `0x5A0F75`), SFX `"Itm_Drill"` (`44` @ `0x59a816`).
- `COOKIE_ROLLER_TICKS = 77` (`0x5972ee`), SFX `"Itm_CookieRoller"` (`32` @ `0x5972ff`).
- `MOUNT_UPGRADE_LOCK_TICKS = 33` (`0x59ADD8` / `0x59AEA1`).

## Test vectors (code-evidence)
- **TV-V1 (`Shield` & `TeamShield` sprite rings, `0x5A0D6F..0x5A0E17`):** activating `Shield` sets `shield_ticks == 67`, `shield_is_team == false`, and `get_shield_sprite_name()` returns `"Item/ShieldOn"` then `"Item/ShieldFlash"` when `shield_ticks <= 25`; activating `TeamShield` sets `shield_ticks == 166`, `shield_is_team == true`, and returns `"Item/TeamShieldOn"` -> `"Item/TeamShieldFlash"`.
- **TV-V2 (`CGODart` direction frames & wall stop, `0x57EC06` / `0x599ECE`):** `DIR_FRAMES == [3, 1, 0, 2]` (Down=3, Up=1, Left=0, Right=2); firing Right into a wall at `(2, 1)` expires `CGODart` upon hitting the wall; bomber enters `STATE_THROW_BASE + ot_dir`.
- **TV-V3 (`Spring` parabolic leap, `0x59A458` / `0x598B26` / `0x598840` / `0x5CA183`):**
  - **TV-V3a (Jumpable obstacles & 7px/tick integer parabola):** `try_use_spring()` over 2 jumpable walls (or 1 wall + 1 active bomb) consumes `2` charges, enters `STATE_SLIDE_JUMP_HOLD_BASE + ot_dir` (`31..34`), steps `7 px/tick` with `T -= 2` and `dy = min(0, T*T / denom - peak)`, does NOT snap `cell` to target on tick 0, and lands cleanly at target cell returning to `STATE_STOP_BASE + ot_dir`.
  - **TV-V3b (`no_spring` tile rejection, `0x5CA183` / `0x72985E`):** `CTileInfo.no_spring` is `true` for `Tile07_Static/Rock10` (161 Static tiles with `b[12..15] != 0`) and `Tile10_Passable/BasicBlock_pass00` (`b[28..31] != 0`), and `false` for `Tile00_Static/HouseBlue`; attempting to jump over or onto a `no_spring` tile returns `0` and consumes `0` charges.
  - **TV-V3c (`CGOTilePassable` directional & bomb obstacle rules, `0x5C1027` / `0x5C0EE2` / `0x72C18E`):** standing in a one-way `Passable` blocking exit in facing dir aborts (`return 0`); encountering a `Passable` blocking entry or an active bomb counts as `+1` jumped obstacle rather than a landing cell.
- **TV-V4 (`Drill` animation & lock, `0x59A700`):** `try_use_drill()` sets `cur_state_idx == STATE_DRILL_BASE + ot_dir` and `drill_ticks > 0`, breaking the adjacent box.
- **TV-V5 (`CookieRoller` speed & `MountUpgrade` lock, `0x5972E3` / `0x59ADD8`):** `cookie_roller_ticks > 0` increases `get_effective_speed()` to `speed_max`; `mount_upgrade_lock_ticks == 33` blocks movement until expired.

## Functions covered (address list)
- `0x599ECE`, `0x57EC06`, `0x59A458`, `0x598B26`, `0x598840`, `0x59D510`, `0x5CA183`, `0x5CA167`, `0x5C1027`, `0x5C0EE2`, `0x72985E`, `0x729890`, `0x7297EE`, `0x729826`, `0x72C18E`, `0x72906D`, `0x59A700`, `0x5972E3`, `0x59EC93`, `0x599AD5`, `0x599AE7`, `0x59C703`, `0x59AA2B`, `0x5A09AB`, `0x5A700B`

## UNKNOWN
- None (all `Shield`/`TeamShield` thresholds, alpha `191/255`, ping-pong speeds `+1`/`+3`, and `Sensor` sprite `"Game/Sensor"` resolved directly from `0x5A7919..0x5A7AF6` & `0x734345`).
