# Task 17: Active Items VFX, Animations, Projectiles & Polish (`CGOBomber` / `CGODart` / `MapView`)

## Goal
Bring all Arena-usable active items (from the 33 active `item_type`s in `CItemMan::UseItem` @ `0x89BDEA`) from minimal stat/flag logic to full `CA.exe` visual, audio, projectile, and animation parity using the existing decoded assets in `Client/Assets/fx/Item/*` and `Client/Assets/fx/Wave/*`.

## Original Addresses & Assets in Scope
- **Shield (`type 29/53/54`) & TeamShield (`type 51`, `0x5A585E`, `0x5A09AB`):**
  - Exact sprites in `sub_5A09AB`: `"Item/ShieldOn"` (`0xc34700`), `"Item/ShieldFlash"` (`0xc346ec`), `"Item/TeamShieldOn"` (`0xc346d8`), `"Item/TeamShieldFlash"` (`0xc346c0`).
  - Replace `modulate` color-tint hack with animated `Sprite2D` ring overlay on `CGOBomber` (solid `*On` -> blinking `*Flash` in final ticks).
- **Dart (`type 21`, `0x599ECE`, `CGODart` `0x4394D5`/`0x43D4D0`/`0x43D544`):**
  - Fix wrong SFX `"Wave/Dart"` -> `"Itm_ThrowDart"` (`SFX 160` @ `0xE35674`).
  - Fix `CGODart` spawn anchor (from bomber center in facing direction), `z_index` above tiles/bombers, exact 4-dir `Item/ThrownDart` frame mapping (`L/U/R/D`), bomber throw animation (`STATE_THROW_BASE + ot_dir`, `16..19`), and wall/box collision in `map_view.gd` so darts stop on solid walls/boxes and detonate bombs / pop trapped bombers.
- **Spring (`type 26`, `0x59A458`):**
  - Replace instant `set_cell(cx, cy)` teleport with parabolic jump arc animation (`sin(pi * t)` vertical offset, locked input during jump) + `Itm_Spring` SFX.
- **Drill (`type 27`, `0x59A700`):**
  - Trigger `STATE_DRILL_BASE + ot_dir` (`35..38`) animation on `CGOBomber` when drilling an adjacent breakable block + `Itm_Drill` SFX.
- **Sensor (`type 30`, `0x59C5F7` / `0x7264DE` / `0x734345`):**
  - Render blast-zone danger overlay tiles on the playfield for all active bombs while `sensor_ticks > 0` (`30000ms = 1000` ticks).
- **Ground Traps (`type 11`: Banana/Bond/Mine/Pushpin, `0x59AA2B` / `0x89B623`) & Bubble Items (`Needle` `23/46`, `Oxygen` `22`, `CpNiddle` `45`):**
  - Audit and wire exact per-item SFX from `Client/Assets/fx/Wave/` (e.g. `Itm_PutBanana`, `Itm_PutBond`, `Itm_PutTrap`, `Itm_PutPushpin`, `Cha_Release`, `Itm_CoupleNiddle`, `SJNeedle` SFX).
  - Verify `STATE_RELEASE` (`26`) playback on Needle/Oxygen/CpNiddle rescue.
- **Speed/Mount Active Buffs (`CookieRoller` `34` `0x5972E3`, `Nitro` `31` `0x59BAF6`, `Fuel` `32` `0x59BA8A`, `Can`/`Spanner` `12` `0x59ADD8`, `Motor` `13` `0x59AEA1`):**
  - Wire `cookie_roller_ticks > 0` speed bonus into `CGOBomber.get_effective_speed()`.
  - Enforce `mount_upgrade_lock_ticks` (`33` ticks) movement lock during mount upgrade.

## Expected Spec File
- `docs/migration/specs/active_items_vfx_mechanics.md` (written by `/analyst` before `/porter` edits code; verify every frame index, tick duration, SFX name, and render anchor in `ca_unpacked.exe.i64` & `Client/Assets/fx/`).

## Files Allowed to Edit (during `/porter`)
- `Client/scripts/objects/cgo_bomber.gd`
- `Client/scripts/objects/cgo_dart.gd`
- `Client/scripts/map_view.gd`
- `Client/tools/test_item_box_manager.gd`
- `Client/tools/test_all_game_objects.gd`
- `docs/migration/specs/active_items_vfx_mechanics.md` (+ mirror in `Client/docs/migration/specs/`)
- `docs/migration/parity_matrix.md` (+ mirror in `Client/docs/migration/parity_matrix.md`)

## Acceptance Criteria
1. **Shield & TeamShield:** Activating `Shield` renders `Item/ShieldOn` -> `Item/ShieldFlash` sprite ring around bomber; `TeamShield` renders `Item/TeamShieldOn` -> `Item/TeamShieldFlash` on self & teammates; hides automatically when `shield_ticks == 0`.
2. **Dart:** Pressing `Ctrl` (or `3`) with Dart plays `Itm_ThrowDart`, triggers `STATE_THROW_BASE`, launches visible `Item/ThrownDart` from bomber in facing direction (`z_index` above tiles/players), stops on walls/boxes, detonates bombs, and pops/rescues trapped bombers.
3. **Spring:** Jumping over `1..3` blocked cells plays a smooth parabolic jump arc rather than instant teleporting, while still consuming `jump_dist` charges.
4. **Drill:** Breaking an adjacent box plays `STATE_DRILL_BASE + ot_dir` (`35..38`).
5. **Sensor:** While `sensor_ticks > 0`, active bomb blast rays are visually highlighted on the map and cleared when bombs explode or `sensor_ticks == 0`.
6. **CookieRoller & MountUpgrade:** `cookie_roller_ticks > 0` measurably boosts effective movement speed; `mount_upgrade_lock_ticks > 0` locks movement for 33 ticks.
7. All headless tests pass (`test_item_box_manager.gd`, `test_all_game_objects.gd`, `test_active_items_stage_headless.gd`, `test_bomber_hierarchy.gd`, `test_active_items_stage.tscn --quit-after 10`) with 0 `SCRIPT ERROR`.

## Golden Test Cases Needed (`docs/migration/golden/active_items_vfx.md`)
- Record in original `CA.exe`:
  1. `Shield` (`2000ms`) & `TeamShield` (`5000ms`): exact frame tick when `*On` switches to `*Flash`.
  2. `Dart`: exact facing-direction sprite orientation (Down/Up/Left/Right) and hit behavior on wall vs bomb vs trapped player.
  3. `Spring`: approximate leap duration (frames) and peak arc height over 1 vs 3 blocks.
  4. `HollowBomb`: owner-side visibility/alpha vs opponent visibility.
