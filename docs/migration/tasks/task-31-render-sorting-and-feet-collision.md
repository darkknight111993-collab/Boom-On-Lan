# Task 31: Render Depth-Sorting (`CPlayMap::Render`) & 40×40 Feet-Rect Movement Collision

## Problem Summary (Diagnosed from `ca_unpacked.exe.i64` vs `Client/`)

Players (`CGOBomber`) and monsters (`CGONpcBasicMon` / `CGOBossMon`) currently misalign with map objects and draw on top of (or underneath) walls, boxes, bombs, and bushes due to **4 concrete mismatches** against `ca_unpacked.exe.i64`:

1. **22×22 bomber hitbox (`r = 11`) instead of 40×40 `rectFeet` (`[x, x+39] × [y-39, y]`):**
   - `Client/scripts/map_view.gd::_can_player_fit()` checks a `22×22` box around `anchor_pos + (20, -19.5)`, allowing the bomber to walk **9 pixels deep** into every adjacent solid wall/box on all 4 sides, visually clipping into objects above/below/beside it.
   - In `CA.exe`, `CGOBomber::GetFeetRect` (`0x594B68`) and `CGOBomber::MoveSimple` (`0x59DA6F`) clamp **strictly flush** using the full **40×40** `rectFeet` against walls/boxes/passables (`40*col`, `40*col+39`, `40*row`, `40*row+39`), and use the inset **+15px** box (`[x+15, x+24] × [y-24, y-15]`) **only** for bombs (`sub_6E7FF1` @ `0x59dfa2..0x59e164`).
2. **Monsters (`CGONpcBasicMon` / `CGOBossMon`) never set `z_index`:**
   - Monsters remain at `z_index = 0`, so they draw **behind** all object tiles (`z_index = 2 + y`), bombs (`1 + y`), items (`1 + y`), and bombers (`2 + cell.y`), while their HP bar (`z_index = 20`) floats detached above.
   - Monster movement in `cgo_npc_basic_mon.gd` does not use `CMovable::MoveSimple` (`0x95199B`) 40×40 `rectFeet` flush clamping.
3. **Broken `z_index` numbering & row assignment:**
   - `cgo_bomber.gd` sets `z_index = 2 + cell.y` where `cell.y = floor((local_y - 15) / 40)` (bomb-placement cell, `sub_449C1D`) instead of `floor(local_y / 40)` (`40*row <= GetY(obj) <= 40*row + 39` in `CPlayMap::Render` `0x72C756`).
   - Adjacent rows collide on the **same** `z_index` integer: `tile(row-1) = 2 + (row-1) == row + 1 == bomb(row) == item(row) == bomber(row-1)`!
   - No per-row sub-layer ordering (`ObjectTile < Item < Flame < Bomb < Bucket0(NPC/MovableBox) < Bucket1(Bomber) < Bucket2(FG)`), no continuous Y-sort (`GetY + GetSortYOffset`, `0x71FAFF`) among entities in the same row, sliding/tank-shot bombs (`cgo_bomb.gd`) never update `z_index` when changing rows, and flying/jumping bombers (`List 3`, `this[1216]`) never elevate above all map rows.
4. **Corner-assist mismatch:**
   - `cgo_bomber.gd` uses symmetric `1.5 < abs(offset) < 19.0` sliding; `CA.exe` uses exact asymmetric thresholds in `0x5931E3` (vertical: `(y-39)+30 < 40*r1+14` / `>= 40*r0+26`) and `0x5933A6` (horizontal: `x+20 < 40*c1+14` / `>= 40*c0+26`), mirrored in `CMovable` (`0x951E9F` / `0x951F8C`).

## Expected Spec
- `docs/migration/specs/render_sorting_and_feet_collision.md` (+ mirror `Client/docs/migration/specs/render_sorting_and_feet_collision.md`) — to be authored by `/analyst`.

## Scope (IDA Addresses in `AnalizeVNClient/ca_unpacked.exe.i64`)
- **Render Pipeline & Z-Order:**
  - `0x72C756` (`CPlayMap::Render`, vtable `0xC56D3C[8]`) & `0x6F5728` (`CGamePlayMap::Render`)
  - `0x7222CA` (`CPlayMap::RenderDynamicShadows`, `vtable+36`)
  - `0x7330C3` (`CPlayMap::CollectRenderBuckets`) & `0x72ED16` (NPC/Monster bucket collection)
  - `0x722047` (Bucket 1: `this+508` Bombers), `0x722071` (Bucket 0: `this+8` NPCs/MovableBox), `0x722098` (Bucket 2: `this+708` Foreground), `0x7220C2`
  - `0x71FAFF` (`CPlayMap::InsertSortedByY` using `0x58D575` `GetY` + `0x58D57D` `GetSortYOffset` @ `this+100`)
  - `0x5A700B` (`CGOBomber::Render`) & `0x75FC4B` (`CGONpcBossMon::Render`) & `0x5C0C2E` (`CGOTileMoveAbleBox::Render`)
- **Movement & Feet-Rect Collision:**
  - `0x594B68` (`CGOBomber::GetFeetRect` -> `{ x, y - 39, 40, 40 }`)
  - `0x59DA6F` (`CGOBomber::MoveSimple`, vtable `0xC349EC+580`: Phase 1 `40×40` tiles/boxes/passables + Phase 2 `+15` inset bombs `sub_6E7FF1`)
  - `0x5931E3` (`CGOBomber::CornerAssistVertical`) & `0x5933A6` (`CGOBomber::CornerAssistHorizontal`)
  - `0x95199B` (`CMovable::MoveSimple`), `0x951E9F` (`CMovable::SlideVertical`), `0x951F8C` (`CMovable::SlideHorizontal`)
  - `0x75CD28` (`CGONpcBasicMon::Move`) & `0x5BA356` (`CGONpcObject::Move`)

## Files Allowed to Edit (during `/porter`)
- `Client/scripts/map_view.gd` (canonical per-row sub-layer `z_index` formula, shadow pass separation if needed, airborne elevation, 2-phase `40×40` tile + `+15` bomb collision check)
- `Client/scripts/objects/cgo_bomber.gd` (feet-rect move clamping, exact corner-assist thresholds `0x5931E3`/`0x5933A6`, `z_index` from `local_y` / airborne flag, `cell` kept decoupled for bomb placement)
- `Client/scripts/objects/cgo_npc_basic_mon.gd` (dynamic `z_index` from `local_y` in Bucket 0 + `CMovable::MoveSimple` `40×40` flush clamping)
- `Client/scripts/objects/cgo_boss_mon.gd` (`z_index` sync + HP bar relative/overlay `z_index` + multi-tile anchor verification)
- `Client/scripts/objects/cgo_bomb.gd` (update `z_index` on row change during `SLIDING` / `TANK_SHOT` + `THROWN` airborne layer)
- `Client/scripts/objects/cgo_item.gd` (ensure `z_index` matches row Item sub-layer & shadow pass)
- `Client/tools/test_render_sorting_and_feet_collision.gd` (new headless test `TV-RS1..TV-RS6`)

## Acceptance Criteria
1. **TV-RS1 (40×40 Flush Tile Collision):** Moving a bomber into a solid wall/box from all 4 directions (`L/U/R/D`) clamps flush at `40*col` / `40*row + 39` with **0 px** penetration into the blocked cell (`0x59DA6F` Phase 1).
2. **TV-RS2 (+15px Bomb Forgiveness):** Moving a bomber next to or off a bomb uses the exact `[x+15, x+24] × [y-24, y-15]` inner rect (`0x59DA6F` Phase 2, `0x59dfa2..0x59e164`) without affecting wall/box flush clamping.
3. **TV-RS3 (Exact Corner Assist):** Bomber corner-sliding against a half-blocked corridor matches `0x5931E3` (vertical `y-9 < 40*r1+14` / `>= 40*r0+26`) and `0x5933A6` (horizontal `x+20 < 40*c1+14` / `>= 40*c0+26`).
4. **TV-RS4 (Strict Row & Sub-Layer Z-Order):** For any row `r`, `z_index` strictly satisfies:
   `ground / draw_under_player < shadows < row(r) ObjectTile < row(r) Item < row(r) Flame < row(r) Bomb < row(r) Bucket0(Monster/MovableBox) < row(r) Bucket1(Bomber) < row(r) Bucket2 < row(r+1) ObjectTile < ... < Airborne(Flying/Spring/ThrownBomb)`.
   No `z_index` collision between adjacent rows (`row r` vs `row r-1`).
5. **TV-RS5 (Monster Z-Sort & Movement):** `CGONpcBasicMon` and `CGOBossMon` dynamically update `z_index` from `local_y` (`floor(local_y / 40)` + sub-row Y tie-break), draw in front of row `r-1` walls and behind row `r+1` walls, and clamp flush against blocked cells (`0x95199B`).
6. **TV-RS6 (Visual Parity):** Headless `--write-movie` capture on a classic map + a Monster Arena map shows bombers and monsters standing flush against walls/boxes with correct front/back occlusion (no sprite clipping over objects below them, monsters not hidden behind tiles above them).
7. All existing headless tests remain green.

## Golden Cases Needed (from Original Client -> `docs/migration/golden/`)
- **G-RS1 (Wall/Box Flush Occlusion):** Original client screenshot/recording of Bazzi standing directly above (row `r-1`) and directly below (row `r+1`) a tall wall/box, plus walking left/right flush against a box.
- **G-RS2 (Monster & Boss Depth Sorting):** Original client screenshot of `SM01` and `BM00` walking behind and in front of walls/boxes and passing a bomber on the same row.
- **G-RS3 (Airship / Spring Over Boxes):** Original client screenshot of a bomber on `Ship/Airship` flying over a breakable box (verifying `List 3` airborne draw order above all rows).
