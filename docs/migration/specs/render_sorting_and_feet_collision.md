# Render Depth-Sorting (`CPlayMap::Render`) & 40×40 Feet-Rect Movement Collision

## Behavior summary
In the original client (`ca_unpacked.exe.i64`), all map entities (tiles, items, flames, bombs, monsters/NPCs, and bombers) share a unified pixel coordinate system where an entity's anchor `(x, y)` is the **bottom-left corner of its 40×40 tile footprint** (`x = col * 40`, `y = row * 40 + 39`).

1. **Movement & Collision (`CGOBomber` & `CMovable`):**
   - Both bombers (`CGOBomber::GetFeetRect` `0x594B68`, `CGOBomber::MoveSimple` `0x59DA6F`) and monsters (`CMovable::MoveSimple` `0x95199B`) collide against walls, boxes, and passable directional barriers using a **full 40×40 `rectFeet` (`[x, x+39] × [y-39, y]`)**, clamping **flush** to the adjacent tile boundary (`40*c`, `40*c+39`, `40*r`, `40*r+39`) with **0 px penetration**.
   - **Only bombs** (`CGOBomber::MoveSimple` Phase 2, `0x59dfa2..0x59e164` -> `sub_6E7FF1`) use an inset `+15 px` inner rect (`[x+15, x+24] × [y-24, y-15]`), allowing 15 px forgiveness around/off bombs (`40*c - 15` / `40*c + 54`) without letting the bomber clip into walls or boxes.
   - When blocked along one axis, both bombers (`0x5931E3` / `0x5933A6`) and monsters (`0x951E9F` / `0x951F8C`) apply exact asymmetric corner-assist sliding around half-blocked corridors.

2. **Row-by-Row Depth Sorting (`CPlayMap::Render` `0x72C756`):**
   - **Pass 1:** Ground tiles (`CGOTileGround`) + `draw_under_player` passables (`CGOTilePassable` with `b[20] != 0`).
   - **Pass 2:** **All shadows** (`vtable+64` for tiles, items, and dynamic objects via `0x7222CA`) drawn strictly above ground and strictly below all standing objects.
   - **Pass 3 (per row `r`, pixel band `40*r <= GetY(obj) <= 40*r + 39`):** Drawn in strict sub-layer order:
     1. Object Tile (`CGOTileStatic`, `CGOTileFixedBox`, non-under `CGOTilePassable`)
     2. Ground Item (`CGOItem`, half alpha if an object tile occupies the same cell)
     3. Explosion / Flame
     4. Bomb (`CGOBomb`)
     5. Bucket 0 (`this+8`, `sub_722071`): Monsters/NPCs (`sub_72ED16`, `vtable+168 == 10010`) & sliding `CGOTileMoveAbleBox`, sorted ascending by `GetY(obj) + GetSortYOffset(obj)` (`0x71FAFF`)
     6. Bucket 1 (`this+508`, `sub_722047`): Bombers (`CGOBomber`), sorted ascending by `GetY(obj) + GetSortYOffset(obj)` (`0x71FAFF`)
     7. Bucket 2 (`this+708`, `sub_722098`): Foreground dynamic effects on row `r`, sorted ascending by `GetY(obj) + GetSortYOffset(obj)`
   - **Pass 4 (`List 3`, `this[1216]`):** Airborne/elevated objects (flying mounts / `can_pass_box()`, spring-leaping bombers, thrown bombs, airborne NPCs `vtable+168 == 10012`) drawn **after all map rows**, sorted by `row * cols + col`.

---

## Class / state (original class -> Godot class)

| Original Class (IDA) | Godot Class (`Client/scripts/`) | Key Fields / Methods (with Addresses) |
| :--- | :--- | :--- |
| `CGameObject` (`0x58D298`, vtable `0xC1118C`) | `CGameObject` (`objects/c_game_object.gd`) | `this+76` (`GetX` `0x58D56D`), `this+88` (`GetY` `0x58D575`), `this+100` (`GetSortYOffset` `0x58D57D`, init `0`), `GetRow` (`0x58D585`: `GetY / 40`), `GetCol` (`0x58D594`: `GetX / 40`), `Render` (`0x58DA94`) |
| `CPlayMap` (`0xC56D3C`) / `CGamePlayMap` (`0xC546EC`) | `MapView` (`map_view.gd`) | `Render` (`0x72C756` / `0x6F5728`), `RenderDynamicShadows` (`0x7222CA`), `CollectRenderBuckets` (`0x7330C3`), `CollectNpcBucket` (`0x72ED16`), `InsertSortedByY` (`0x71FAFF`), Bucket 0 (`this+8`, `this[1212]`, `0x722071`), Bucket 1 (`this+508`, `this[1213]`, `0x722047`), Bucket 2 (`this+708`, `this[1214]`, `0x722098`), List 3 (`this[1216]`) |
| `CGOBomber` (`0x5A3F7D`, vtable `0xC349EC`) | `CGOBomber` (`objects/cgo_bomber.gd`) | `GetFeetRect` (`0x594B68`), `MoveSimple` (`0x59DA6F`, `vtable+580`), `IsMovableGrid` (`0x598646`), `CornerAssistVertical` (`0x5931E3`), `CornerAssistHorizontal` (`0x5933A6`), `GetMoveDir` (`0x592FC6`, `vtable+240`), `GetShip` (`0x594C9B`, `this+2104`), `Render` (`0x5A700B`) |
| `CMovable` (`0x95191B`) / `CGONpcBasicMon` / `CGONpcBossMon` | `CGONpcBasicMon` (`objects/cgo_npc_basic_mon.gd`) & `CGOBossMon` (`objects/cgo_boss_mon.gd`) | `CMovable::MoveSimple` (`0x95199B`), `CMovable::SlideVertical` (`0x951E9F`), `CMovable::SlideHorizontal` (`0x951F8C`), `CGONpcBasicMon::Move` (`0x75CD28`), `CGONpcObject::Move` (`0x5BA356`), `CGONpcBossMon::Render` (`0x75FC4B`) |
| `CGOBomb` (`0x58F806`) | `CGOBomb` (`objects/cgo_bomb.gd`) | Active bomb lookup `0x6E7FF1` (`0x6E4DD7` + `0x6E6C03` -> `0x6E31FA`); row `z_index` updates on `SLIDING` / `TANK_SHOT`, airborne on `THROWN` |

---

## Formulas and constants (with addresses)

### 1. Coordinate & Feet-Rect Constants (`0x594B68`, `0x59DA6F`, `0x95199B`)
- Cell size: `CELL = 40` px.
- Entity local pixel anchor relative to `map_origin`:
  - `local_x = position.x - map_origin.x` (`GetX` `0x58D56D`)
  - `local_y = position.y - map_origin.y` (`GetY` `0x58D575`, at cell `(col, row)` anchor = `(40*col, 40*row + 39)`)
- **Full Feet Rect (`rectFeet`, `0x594B68` & `0x95199B` @ `0x9519e4..0x9519f1`):**
  - `left = x`, `top = y - 39`, `width = 40`, `height = 40` (inclusive bounds `[x .. x+39] × [y-39 .. y]`).
  - Current occupied cell span (`0x59db33..0x59db6c` & `0x951ae8..0x951b09`):
    - `col0 = floor(x / 40)`, `col1 = floor((x + 39) / 40)`
    - `row0 = floor((y - 39) / 40)`, `row1 = floor(y / 40)`
- **Direction Vectors (`dword_C7B88C` / `dword_C7B890` @ `0xC7B88C`):**
  - `0 (Left) = (-1, 0)`, `1 (Up) = (0, -1)`, `2 (Right) = (+1, 0)`, `3 (Down) = (0, +1)`

### 2. Bomber 2-Phase Movement Clamp (`CGOBomber::MoveSimple`, `0x59DA6F`)
Given current `rectFeet = [x, y-39, x+39, y]` and step `nLen > 0` in direction `dir`:
1. **Expand `rectFeet` by `nLen` in `dir`**, then clamp to map bounds `[0, 0, 40*cols - 1, 40*rows - 1]` (`0x59dafd..0x59db1d`).
2. **Phase 1 — Solid Tiles / Boxes / Walls / Passables (`0x59dd23..0x59df9c`):**
   - Check leading edge cell(s) of the expanded `40×40` rect (`v63..v66`) via `IsMovableGrid` (`0x598646` / `CPlayMap::IsCellBlocked` `0x72C18E`, which skips boxes & bombs when `can_pass_box() == true`) and passable exit/entry (`0x5C1027` / `0x5C0F18`).
   - If blocked, clamp leading edge **flush** to the current cell boundary (`0x59deb4..0x59def8`):
     - `Left (0)`: `new_left = 40 * col0` (so `new_x = 40 * col0`)
     - `Up (1)`: `new_top = 40 * row0` (so `new_y = 40 * row0 + 39`)
     - `Right (2)`: `new_right = 40 * col1 + 39` (so `new_x = 40 * col1`)
     - `Down (3)`: `new_bottom = 40 * row1 + 39` (so `new_y = 40 * row1 + 39`)
3. **Phase 2 — Bombs (`0x59dfa2..0x59e164`, skipped if `can_pass_box()` / flying):**
   - Compute inset `+15 px` inner rect on both current and expanded rects:
     - Current inner cells: `c0 = (x + 15) / 40`, `r0 = (y - 24) / 40`, `c1 = (x + 24) / 40`, `r1 = (y - 15) / 40`.
     - Expanded inner cells: `ec0 = (rect.left + 15) / 40`, `er0 = (rect.top + 15) / 40`, `ec1 = (rect.right - 15) / 40`, `er1 = (rect.bottom - 15) / 40`.
   - Only when the leading inner cell changes (`*v54 != *v56`, meaning the bomber is **entering** a new bomb cell rather than already overlapping it!), query `sub_6E7FF1(row, col)` (active bomb at cell).
   - If a bomb is present, clamp the expanded rect edge with 15 px forgiveness (`0x59e0d6..0x59e11a`):
     - `Left (0)`: `rect.left = 40 * c0 - 15`
     - `Up (1)`: `rect.top = 40 * r0 - 15`
     - `Right (2)`: `rect.right = 40 * c1 + 54` (`40 * c1 + 39 + 15`)
     - `Down (3)`: `rect.bottom = 40 * r1 + 54` (`40 * r1 + 39 + 15`)
4. **Apply final clamped distance** `moved = (rect.width + rect.height) - 80` (`0x59e191..0x59e1ff`).

### 3. Exact Corner-Assist Thresholds (`0x5931E3`, `0x5933A6`, `0x951E9F`, `0x951F8C`)
- **Blocking predicate (`0x59328d..0x593312` & `0x59344e..0x5934d1`):** Both `b0` and `b1` call `CPlayMap::IsCellBlocked` (`0x72C18E`, `a4 = !can_pass_box`) OR `!CGOTilePassable::CanEnter` (`0x5C0EE2`). Crucially, `0x72C18E` checks **both solid tiles AND active bombs** (when `!can_pass_box`), so corner-assist slides smoothly around **both walls/boxes and bomb corners**.
- **Unified target column/row for both Phase 1 (tiles) and Phase 2 (`+15px` bombs):**
  - Left (`0`): `next_col = floor((x + 15) / 40) - 1`
  - Right (`2`): `next_col = floor((x + 24) / 40) + 1`
  - Up (`1`): `next_row = floor((y - 24) / 40) - 1`
  - Down (`3`): `next_row = floor((y - 15) / 40) + 1`
- **Horizontal move blocked → Vertical slide (`0x5931E3` / `0x951E9F`):**
  - `top = y - 39`, `r0 = floor(top / 40)`, `r1 = floor(y / 40)`.
  - Check `next_col` at `r0` (`b0`) and `r1` (`b1`) using the full tile+bomb predicate above.
  - If `!b0 && (b1 || r0 != r1)` and `top + 30 < 40 * r1 + 14` (i.e. `y - 9 < 40 * r1 + 14`): slide **Up (`dir=1`)** by `min(top % 40, step)`.
  - Else if `!b1` and `top + 30 >= 40 * r0 + 26` (i.e. `y - 9 >= 40 * r0 + 26`): slide **Down (`dir=3`)** by `min(40 * r1 - top, step)`.
- **Vertical move blocked → Horizontal slide (`0x5933A6` / `0x951F8C`):**
  - `c0 = floor(x / 40)`, `c1 = floor((x + 39) / 40)`.
  - Check `next_row` at `c0` (`b0`) and `c1` (`b1`) using the full tile+bomb predicate above.
  - If `!b0 && (b1 || c0 != c1)` and `x + 20 < 40 * c1 + 14`: slide **Left (`dir=0`)** by `min(x % 40, step)`.
  - Else if `!b1` and `x + 20 >= 40 * c0 + 26`: slide **Right (`dir=2`)** by `min(40 * c1 - x, step)`.

### 4. Canonical Godot `z_index` Mapping (1:1 with `CPlayMap::Render` `0x72C756`)
All map `z_index` values fit inside Godot's `[-4096, 4096]` range even for 30-row maps:

| Pass (`0x72C756`) | Layer / Entity | Godot `z_index` Formula | Notes |
| :--- | :--- | :--- | :--- |
| Pass 1 | `CGOTileGround` | `0` | Ground base |
| Pass 1 | `CGOTilePassable` (`draw_under_player` `b[20] != 0`) | `1` | Strictly over ground, under shadows/objects |
| Pass 2 | All Shadows (bomber, item, monster) | `2` (`z_as_relative = false`) | Matches `0x72c9c4..0x72caaa` + `0x7222CA` |
| Pass 3 | Row `r` (`r = clampi(int(floor(local_y / 40.0)), 0, 30)`) | `row_base = 10 + r * 100` | Row band `40*r <= GetY <= 40*r + 39` (`0x72ccf9..0x72cd84`) |
| Pass 3.1 | Object Tile (`Static`, `FixedBox`, non-under `Passable`, `Decorator`) | `row_base + 0` | `0x72cbc0..0x72cbe0` |
| Pass 3.2 | Ground Item (`CGOItem`) | `row_base + 5` | `0x72cc09..0x72cc3b` |
| Pass 3.3 | Explosion / Flame (`CGOExplosion`) | `row_base + 10` | `0x72cc6b` |
| Pass 3.4 | Bomb (`CGOBomb` IDLE / SLIDING / TANK_SHOT) | `row_base + 15` | `0x72cc95` (recomputed on row change) |
| Pass 3.5 | Bucket 0: Monster (`CGONpcBasicMon` / `CGOBossMon`) & sliding `CGOTileMoveAbleBox` | `row_base + 20 + sub_y` (`20..59`) | `sub_y = clampi(int(floor(local_y + sort_y_offset)) - r * 40, 0, 39)` (`0x71FAFF`) |
| Pass 3.6 | Bucket 1: Bomber (`CGOBomber` / `CGOGameBomber`) | `row_base + 60 + sub_y` (`60..99`) | `sub_y = clampi(int(floor(local_y + sort_y_offset)) - r * 40, 0, 39)` (`0x71FAFF`) |
| Pass 4 | Airborne (`List 3`, `this[1216]`): flying mount (`can_pass_box()`), mounted facing Up (`go_ship.is_valid() && dir == 1`, `0x733161`), spring leap (`spring_ticks > 0`), thrown bomb (`State.THROWN`) | `3200 + clampi(r * 20 + col, 0, 500)` | Strictly above all map rows (`0x72cf1f..0x72cf9f`) |
| UI / Overlay | Monster HP bar, Self/Start indicators, nameplates, say bubbles, banners, skill HUD | `3800..3950` (`z_as_relative = false`) | Never occluded by high-row tiles |

> **Critical decoupling:** `CGOBomber.cell` (`get_bomb_placement_cell()` = `((x+20)/40, (y-15)/40)`, `0x449C1D`) remains used for **bomb placement and grid logic**, while **render row `r`** MUST be computed from `floor(local_y / 40.0)` (`0x72cd6c..0x72cd84`).

---

## Flow / state machine

```text
Bomber Move Tick:
  1. Compute step = speed_px * delta
  2. Call MapView.move_bomber_feet(pos, dir, step, who_id):
       - Phase 1: expand 40x40 rectFeet [x, y-39, x+39, y] -> clamp to map bounds
                  check leading tile(s) via is_tile_solid_for_bomber() & passable exit/entry
                  if blocked -> clamp flush to 40*c / 40*c+39 / 40*r / 40*r+39
       - Phase 2: if !can_pass_box():
                  check leading inset +15px cell(s) [x+15..x+24] x [y-24..y-15]
                  if entering a new cell with active bomb -> clamp to 40*c-15 / 40*c+54
  3. If moved == 0: run exact CornerAssist (0x5931E3 vertical / 0x5933A6 horizontal)
  4. Update cell (0x449C1D for bomb/item/trap logic) & update z_index (Pass 3.6 or Pass 4 if airborne)

Monster Move Tick:
  1. Call CMovable 40x40 MoveSimple flush clamp against mon_blocked (0x95199B)
  2. Update cell & update z_index = 10 + floor(local_y / 40) * 100 + 20 + sub_y (Bucket 0)
  3. Keep shadow at z_index = 2 (z_as_relative = false) and HP bar at z_index = 3820 (z_as_relative = false)
```

---

## Test vectors

| ID | Input | Expected Output | Source |
| :--- | :--- | :--- | :--- |
| **TV-RS1** | Bomber at `(col=2, row=2)` anchor `(80, 119)`, solid wall at `(3, 2)`, move Right by `10 px` | Clamped flush at `local_x = 80` (`0 px` penetration into `(3, 2)`). Same flush clamp for Left (`40*col`), Up (`40*row + 39`), Down (`40*row + 39`). | Code-evidence (`0x594B68`, `0x59DA6F`) |
| **TV-RS2** | Bomber at `(2, 2)` anchor `(80, 119)`, active bomb at `(3, 2)`, move Right by `20 px` | Allowed up to `local_x = 80 + 15 = 95` (`rect.right = 40*2 + 54 = 134`), NOT blocked at `80`, and stepping off a bomb already overlapped is unrestricted. | Code-evidence (`0x59DA6F` `0x59dfa2..0x59e164`) |
| **TV-RS3** | Bomber moving Right toward `(3, 2)` blocked & `(3, 1)` open with `local_y = 40*2 + 20 = 100` (`top = 61`, `top+30 = 91 < 40*2+14 = 94`) | Slides **Up** toward row `1` (`0x5931E3`). With `local_y = 40*2 + 25 = 105` (`top+30 = 96 >= 94`), does not slide Up. | Code-evidence (`0x5931E3`, `0x5933A6`) |
| **TV-RS4** | Row `r = 5`: Ground, UnderPassable, Shadow, Wall(`r=5`), Item(`r=5`), Flame(`r=5`), Bomb(`r=5`), Monster(`r=5, sub_y=39`), Bomber(`r=5, sub_y=39`), Wall(`r=6`), Airborne Bomber | Strict monotonic `z_index`: `0 < 1 < 2 < 510 < 515 < 520 < 525 < 569 < 609 < 610 < 3200+`. Zero collisions across rows. | Code-evidence (`0x72C756`, `0x71FAFF`) |
| **TV-RS5** | Bomber at `local_y = 205` (row `5`, `sub_y = 5`) vs `cell.y = floor((205-15)/40) = 4` | Render `z_index` uses `r = floor(205 / 40) = 5` (`575`, in front of row 5 wall `510` and behind row 6 wall `610`), NOT `cell.y = 4`. | Code-evidence (`0x72C756` `0x72cd6c..0x72cd84`) |
| **TV-RS6** | Monster (`CGONpcBasicMon` / `CGOBossMon`) moves from row `4` to row `6` past a wall at row `5` | `z_index` transitions `469 -> 569 -> 669` (behind row 5 wall when at row 4, in front of row 5 wall when at row 6); HP bar stays at `z_index >= 3800`; flush clamp prevents clipping into blocked cells. | Code-evidence (`0x72ED16`, `0x722071`, `0x95199B`) |
| **TV-RS8** | Bomber at bomb-edge `local_pos = (95, 100)` moving Right into active bomb at `(3, 2)` with `(3, 1)` open | `next_col = floor((95+24)/40) + 1 = 3`; `(3, 2)` is bomb-blocked (`b1=true`), `(3, 1)` is open (`b0=false`), `top+30 = 91 < 94` → slides **Up** around the bomb corner. | Code-evidence (`0x5931E3` `0x5932c4`, `0x72C18E`) |

---

## Functions covered (address list)
- `0x58D298` (`CGameObject::CGameObject`)
- `0x58D56D` (`CGameObject::GetX`)
- `0x58D575` (`CGameObject::GetY`)
- `0x58D57D` (`CGameObject::GetSortYOffset`)
- `0x58D585` (`CGameObject::GetRow`)
- `0x58DA94` (`CGameObject::Render`)
- `0x592FC6` (`CGOBomber::GetMoveDir`)
- `0x5931E3` (`CGOBomber::CornerAssistVertical`)
- `0x5933A6` (`CGOBomber::CornerAssistHorizontal`)
- `0x594B68` (`CGOBomber::GetFeetRect`)
- `0x594C9B` (`CGOBomber::GetShip`)
- `0x598646` (`CGOBomber::IsMovableGrid`)
- `0x59DA6F` (`CGOBomber::MoveSimple`)
- `0x5A700B` (`CGOBomber::Render`)
- `0x5BA356` (`CGONpcObject::Move`)
- `0x5C0C2E` (`CGOTileMoveAbleBox::Render`)
- `0x6E31FA` / `0x6E4DD7` / `0x6E6C03` / `0x6E7FF1` (Active bomb cell query)
- `0x6F5728` (`CGamePlayMap::Render`)
- `0x71FAFF` (`CPlayMap::InsertSortedByY`)
- `0x722047` / `0x722071` / `0x722098` / `0x7220C2` (Bucket insertion helpers)
- `0x7222CA` (`CPlayMap::RenderDynamicShadows`)
- `0x72C0DF` (`CPlayMap::IsBlocked`)
- `0x72C18E` (`CPlayMap::IsCellBlocked`)
- `0x72C756` (`CPlayMap::Render`)
- `0x72ED16` (`CPlayMap::CollectNpcBucket`)
- `0x7330C3` (`CPlayMap::CollectRenderBuckets`)
- `0x75CD28` (`CGONpcBasicMon::Move`)
- `0x75FC4B` (`CGONpcBossMon::Render`)
- `0x95199B` (`CMovable::MoveSimple`)
- `0x951E9F` (`CMovable::SlideVertical`)
- `0x951F8C` (`CMovable::SlideHorizontal`)

---

## UNKNOWN
None. All collision bounds, bomb-inset forgiveness constants, corner-assist thresholds, and `CPlayMap::Render` bucket/row sorting rules are fully verified from `ca_unpacked.exe.i64`.
