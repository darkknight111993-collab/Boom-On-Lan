# Special & Interactive Map Tiles Hierarchy (`CSpecialTileAttrList`, `CComponentAddOnSpecialTile`, `CMapActionTileControl`, `CGOTileStatic*`, `CGOTile*`, `PinPillar` Spikes)

> **Source of truth:** `AnalizeVNClient/ca_unpacked.exe.i64` (IDA Pro `idalib-mcp`, base `0x00400000`) + decoded `Client/data/tile_info.json` + `Client/data/objecttable.json`.
> **Prerequisite:** `docs/migration/specs/map_tiles.md` (Task 04: `CTileInfo` + 6 core `CGOTile*` classes).
> **Key Inheritance Corrections (vs Task 24 summary):**
> - `CGOTileEntrance` (`0x5BF068`), `CGOTileGBB` (`0x5BF877`), and `CGOTileLap` (`0x5C0424`) all inherit **`CGOTileGround`** (`0x5C0095`), **NOT** `CGOTile` directly.
> - `CGOTileDecorator` (`0x5BEF8F`) inherits **`CGameObject`** (`0x58D298`) directly, **NOT** `CGOTile`.
> - All 4 `CGOTileStatic*` subclasses (`Button`, `Reactive`, `Lucci`, `Fishing`) inherit **`CGOTileStatic`** (`0x5C157A`).

---

## Behavior summary

1. **Special Tile Managers & Script Action:**
   - **`CSpecialTileAttrList`** (`0x4020A4`, RTTI `0xe220c8`, vtable `0xc105b0`): `IEventArgs` container holding 16-byte special-tile records `{ int row, int col, int type, int attr1 }` parsed from `<specialtile><tile pos="col,row" type="..." attr1="..."/></specialtile>` in map XML (`0x492577` -> `0x49235C` -> `0x48F299` `"%d%*c%d"` reads `(col, row)` into `(v13, v14)` and stores `v10[0] = row (v14)`, `v10[1] = col (v13)`, matching `sub_58D585` `y/40` & `sub_58D594` `x/40` via `sub_A21090`) and attached to `CPlayMap` (`0x71D09D` / `0x723F15`).
     - `type = 1` (`"rankrecord"`): finish-line / rank-record goal cell.
     - `type = 2` (`"hackingcheckarea"`): ordered anti-cheat / race checkpoint cell (`attr1` = checkpoint ID; if `attr1 <= 0` -> `-1`).
   - **`CComponentAddOnSpecialTile`** (`0x485A26`, RTTI `0xe255cc`, vtable `0xc1bdbc`, `AddOnID = 5`): attached to race/event modes (`0x44A063`, `0x7B6510`).
     - `OnInit` (`0x485319`): grabs `CSpecialTileAttrList` from `CPlayMap`, clears per-player finish flags/timers, and loads 5 BnBOlympic timer HUD sprites (`bnbolympic/Olympic_Count_Blue`, `Green`, `Yellow`, `olympic_Count_Left_Back`, `Right_Back`).
     - `OnUpdate` (`0x4858DA`): calls `UpdateRankRecord` (`0x48552E`, tracks elapsed ms while `!finished[i]`; on stepping onto `type == 1`, locks `finished[i] = 1` and sends packet `215` sub `0`) and `UpdateCheckpoints` (`0x485759`, on stepping onto `type == 2` with unvisited `checkpoint_id`, inserts into per-player set and sends packet `215` sub `1`).
     - `OnPacket` (`0x4858FE`): handles packet `578` sub `0` (`0x4849D1`: updates `player_time[slot]` for `slot <= 16`) and sub `1` (`0x485701`: guards `player <= 2` (`0..2`) to sync visited checkpoints; note original binary `0x485725..0x485751` has a `test eax,eax; jg exit; dec; cmp 0; jle` sign-check quirk — Godot port safely iterates `0..count-1`).
     - `OnRender` (`0x484A05`): on map groups `131` or `134` (Olympic / Golem Run), draws P1 (`x=119, y=533`) and P2 (`x=361, y=533`) timer backplates and digits.
   - **`CMapActionTileControl`** (`0x776DA9`, RTTI `0xe418b0`, vtable `0xc5f458`): `StageClearScript` action (`0x753CA6`) parsing `tiletype` (`"static"` -> `1`, else `-1`), `col`, `row`, `state`, and optional `repeat` (`0` default) (`0x776F14`). On execute (`0x776E2D`), packs `{u8 tiletype, u32 col, u32 row, u8 state, u8 repeat}` via `sub_97A1E2` and sends packet `125` sub-opcode `36` (`0x24`). The server broadcasts inbound sub-opcode `40` (`0x28`), unpacked by `sub_97A336` -> `sub_97A229` in `sub_7BFD01` @ `0x7c06dd..0x7c078b`: if `tiletype == 1`, looks up `CGOTileStatic*` at `(row, col)` via `sub_729293`, calls `SetState(state)` (`vtable[+92]`), and calls `sub_58D3AE(tile, repeat == 0)` (one-shot when `repeat == 0`, loop when `repeat != 0`).

2. **`CGOTileStatic` 4-Face Spike Flags (`PinPillar01..05`, `type == 1`, `b[20..23]`):**
   - Verified directly in `CPlayMap::LoadMap` (`0x7366B4..0x736828`, undefined-code region containing `call 0x72964B` at `0x7367E4`):
     - Loops `dir` from `-1` to `3`. For `type == 1` (`0x73673A`), skips `dir == -1` (static tiles have no omni spike) and for `dir == 0..3` reads `b[20 + dir]` (`movzx eax, byte ptr [ebp - 0x354 + dir]` at `0x736764..0x736786`).
     - If `b[20 + dir] != 0`, calls `CPlayMap::SetSpikeMask(this, y, x, dir, 1)` (`0x72964B` @ `0x7367E4`) for every `(y, x)` cell in the tile's `(height × width)` footprint:
       - `b[20]` (`dir == 0`) -> **Right face** (`mask |= 0x04`, hit by bomb moving Left) — `PinPillar04` (`Tile16/Pin pillar_right`)
       - `b[21]` (`dir == 1`) -> **Down face** (`mask |= 0x08`, hit by bomb moving Up) — `PinPillar02` (`Tile16/Pin pillar_down`)
       - `b[22]` (`dir == 2`) -> **Left face** (`mask |= 0x01`, hit by bomb moving Right) — `PinPillar03` (`Tile16/Pin pillar_left`)
       - `b[23]` (`dir == 3`) -> **Up face** (`mask |= 0x02`, hit by bomb moving Down) — `PinPillar05` (`Tile16/Pin pillar_up`)
       - `PinPillar01` (`Tile16/Pin pillar`): `b[20..23] = [1, 1, 1, 1]` -> `mask = 0x0F` (all 4 faces).
   - **Data note (`Tile23_Static/Temple08` & `TileSquare/*Box_*`):** `0x73673A..0x73678C` does **not** filter by `"PinPillar"` — it checks `b[20 + dir] != 0` for all `type == 1` tiles. Thus in `CA.exe`, `Tile23_Static/Temple08` (`b[20..23] = 01 00 00 00`, only Temple tile with `b[20] == 1`) genuinely receives `mask |= 0x04` (Right face spike); `TileSquare/*Box_*` have uninitialized stack bytes (`0x8c`, `0xfb`, `0xcc`, `0x44`, `0xf0`) in `b[20..23]` that are harmless in Square because bombs cannot be kicked in Square. In Godot, filtering `b[20 + dir] == 1` (or `PinPillar` guard) avoids false positives on `TileSquare/*Box_*`.

3. **Specialized `CGOTileStatic*` Factory (`CPlayMap::CreateStaticTile`, `0x72E66B`):**
   - Prefix `"Tile17_Static/"` or `"Tile22_Static/"` -> **`CGOTileStaticLucci`** (`0x752606`, `0x248` bytes):
     - Tracks `m_bLoopMode` (`this[44]`, default `1`) and `m_nReturnState` (`this[45]`).
     - `SetState` (`0x7526F2`) sets `m_bLoopMode = 1` and plays state. `SetOneShotState` (`0x75266E`) saves previous state into `m_nReturnState`, sets `m_bLoopMode = 0`, and plays `a2`.
     - `Update` (`0x7526AC`): when animation finishes (`ret == 2`), if `CTileInfo.b[24] == 1` (true on `Tile17_Static/Lucci00`) and `state == 2`, transitions to `state = 1`; else if `m_bLoopMode == 0`, reverts to `m_nReturnState`.
     - Controlled externally via `sub_752F7A` (validates state bounds `[0..state_count-1]`, chooses `SetState` if `repeat != 0` else `SetOneShotState`, optionally randomizes start frame).
   - Prefix `"Tile18_Static/RabbitStone"` or `"Tile19_Static/Coffee"` -> **`CGOTileStaticReactive`** (`0x5C1D0A`, `0xF8` bytes):
     - Tracks per-player proximity array `m_bPlayerNear[16]` (`this[44..59]`), random idle interval `m_dwIdleInterval = rand() % 66 + 200` (`0x5C1C36`, in game ticks/ms units), and `m_dwLastTime` (`this[61]`).
     - `CheckPlayerProximity` (`0x5C1C6A`): scans players `0..15`; if `abs(tile.col - p.col) <= 1 && abs(tile.row - p.row) <= 1` and `!m_bPlayerNear[i]`, sets `m_bPlayerNear[i] = 1` and returns `true` (edge-triggered entry); resets `m_bPlayerNear[i] = 0` once player leaves the 3×3 neighborhood.
     - `Update` (`0x5C1DC6`): in state `0`, if `CheckPlayerProximity()` -> switches to state `3` (react); else if `now - m_dwLastTime > m_dwIdleInterval` -> re-rolls interval and switches to state `2` (idle fidget). In states `1..3`, when animation finishes (`ret == 2`) -> returns to state `0`.
   - Prefix `"TileSquare/SquareStaticBt"` (or `"TileLobbySquare/SquareBt"` when `!sub_40176C()`) -> **`CGOTileStaticButton`** (`0x5C189F`, `0x468` bytes):
     - Square/Lobby interactive static button with embedded UI button (`this + 54`) + tooltip (`this + 232`).
     - Derives button sprite `"Square/%sBt"` or `"LobbySquare/%sBt"`. Assigns hover SFX `208` for `"SquareStaticBtFriendSearch"` and `77` for `"SquareStaticBtGamePlay"` (`0x5C1A1D` / `0x5C1A43`, played via `0x5C16C0`).
     - Proximity hover (`0x876528` / `0x4C38C5`): checks player pixel pos `(px, py)` against padded bounding box `[tile_x - 80 .. tile_x + 40*(w+2)] × [tile_y - 40*(h+2) .. tile_y + 80]`. Entering sets state `1` + plays hover SFX; leaving resets state `0`.
     - `Update` (`0x5C168E`): when `m_bInitialized != 0`, animation finishes (`ret == 2`), and `state == 1` -> transitions to state `2` (active/looping hover).
   - Exact match `"TileTransParent_Static/FishingStatic"` (`dword_E3EC5C`, `0xC01DD6`) -> **`CGOTileStaticFishing`** (`0x4529F2`, `0xB0` bytes):
     - Lightweight RTTI marker subclass of `CGOTileStatic` (no virtual overrides beyond destructor `0x452A25`); identifies fishing spots in Square/Lobby maps.
   - All other `type == 1` tiles -> **`CGOTileStatic`** (`0x5C157A`, `0xB0` bytes).

4. **Specialized `CGOTileGround*` Factory (`CPlayMap::CreateGroundTile`, `0x72E942`) & `CGOTileDecorator`:**
   - `b[40] != 0` (`Tile12_Ground/Goal_Horz1`, `Goal_Vert1`, `LapTile01..04_Horz/Vert`) -> **`CGOTileLap`** (`0x5C0424`, `0xFC` bytes, extends `CGOTileGround`):
     - `Init` (`0x5C05BF`): reads `m_nLapIndex = i16(b[42..43])` (`this[62]`). `CGOTileGround::Init` (`0x5C02AA`) sets `this[53] = b[40]` (`IsLapTile` `0x5BFBFE`).
     - Tracks per-team pass counts `m_nTeamCount[2]` (`this[59..60]`) and active team bitmask `m_nTeamMask` (`this[61]`, bit 0 = team 0, bit 1 = team 1).
     - `OnTeamPass` (`0x5C04D9`, broadcast by `CPlayMap` `0x72AE55` to all `CGOTileLap` with matching `m_nLapIndex`): sets `m_nTeamMask |= (1 << team)`, increments `m_nTeamCount[team]`. If `m_nTeamCount[team] <= 1 || m_nLapIndex != 0` -> `SetState(m_nTeamMask)` (`1..3`); else (`m_nLapIndex == 0` & count > 1) -> `SetState(m_nTeamMask + 5)` (`6..8`).
     - `OnOtherTileClear` (`0x5C0525`, broadcast `0x72AED6`): clears `1 << team` from `m_nTeamMask` and sets state `4`.
     - `OnTeamFinish` (`0x5C056E`, broadcast `0x72AF4E`): clears `1 << team`, transitions to state `9` if current state in `6..8` else state `4`, and plays SFX `125`.
     - `Update` (`0x5C049F`): when animation finishes (`ret == 2`) in state `4` or `9`, settles to `SetState(m_nTeamMask)`.
   - Prefix `"TileSquare_Ground/SquareGroundGBB"` (`SquareGroundGBB00..02`) -> **`CGOTileGBB`** (`0x5BF877`, `0xF8` bytes, extends `CGOTileGround`):
     - `Init` (`0x5BF98B`): reads `m_nChoice = i16(b[42..43])` (`this[59]`, `0/1/2` = Rock/Paper/Scissors) and sets `this[54] = 1` (`IsGBBTile` `0x5BFC05`). Registered into `CPlayMap` GBB zone table via `sub_878A05`.
     - `SetState` (`0x5BF92D`): if `new_state == 3 || new_state == 5`, plays immediately; otherwise stores `m_nQueuedState = new_state` (`this[61]`) and only applies immediately if current state is NOT `3` or `5` (prevents interrupting result animations).
     - `Update` (`0x5BF8E2`): when animation finishes (`ret == 2`), state `2` -> transitions to state `4`; states `3` or `5` -> settles to `m_nQueuedState` (`this[61]`).
   - Prefix `"TileRPG_Ground/Entrance01"` or `"TileRPG_Ground/Entrance02"` -> **`CGOTileEntrance`** (`0x5BF068`, `0xEC` bytes, extends `CGOTileGround`):
     - `Open` (`0x5BF0C6`): if current state == `0`, transitions to state `1` (open/active portal). Triggered by RPG stage component (`0x7B37E7`), which also attaches arrow indicator `"RPG/RPG_ArrowEntrance01"` to the center tile (`v18 == 1`) of each active exit rect.
   - **`CGOTileDecorator`** (`0x5BEF8F`, copy ctor `0x72BC53`, RTTI `0xe3037c`, vtable `0xc36adc`, extends **`CGameObject`**):
     - Decorative sprite overlay storing `(col, row, offset_x, offset_y, sprite_name)` (`this[36..40]`) and loading `sprite_name` via `sub_58D9BA(this, sprite_name, -1)`. Does not block movement or flame.

---

## Class / state (original class (inferred) -> Godot class)

| Original Class | RTTI / Vtable | Base Class | Target Godot File / Class | Key Fields & Methods (with addresses) |
| :--- | :--- | :--- | :--- | :--- |
| `CSpecialTileAttrList` | `0xe220c8` / `0xc105b0` | `IEventArgs` | `Client/scripts/objects/cgo_tile_special.gd` (`CSpecialTileAttrList`) | `entries: Array[Dictionary]` (`{col, row, type, attr1}`, 16B stride); `0x4020A4` ctor, `0x492577`/`0x49235C` XML parse, `0x402410` push, `0x402123` get list |
| `CComponentAddOnSpecialTile` | `0xe255cc` / `0xc1bdbc` | `IComponentAddOn` (`id=5`) | `Client/scripts/objects/cgo_tile_special.gd` (`CComponentAddOnSpecialTile`) | `attr_list`, `finished[2]`, `player_times[17]` (`this[7..23]`), `visited_checkpoints[2]` (`this+112`); `0x485A26` ctor, `0x485319` init, `0x4858DA` update (`0x48552E` goal + `0x485759` checkpoint), `0x4858FE` packet 578 (`0x4849D1`/`0x485701`), `0x484A05` HUD render |
| `CMapActionTileControl` | `0xe418b0` / `0xc5f458` | `CMapAction` (`0x7DF4EE`) | `Client/scripts/objects/cgo_tile_special.gd` (`CMapActionTileControl`) | `tile_type` (`1="static"` else `-1`), `col`, `row`, `state`, `repeat`; `0x776DA9` ctor, `0x776F14` parse XML, `0x776E2D` execute (pkt 125 sub 36) |
| `CGOTileStatic` (spikes) | `0xe24184` / `0xc3726c` | `CGOTileFixed` | `Client/scripts/objects/cgo_tile_static.gd` + `ctile_info.gd` | `spike_dir_mask: int` from `type==1` `b[20..23]` (`b[20]==1 -> 0x04`, `b[21]==1 -> 0x08`, `b[22]==1 -> 0x01`, `b[23]==1 -> 0x02`) matching `0x72964B` / `0x7299A8` |
| `CGOTileStaticButton` | `0xe24160` / `0xc37304` | `CGOTileStatic` | `Client/scripts/objects/cgo_tile_static.gd` (`CGOTileStaticButton`) | `initialized` (`this[44]`), `btn_sprite` (`this+45`), `hover_sfx_id` (`this[279]`: `208`/`77`/`-1`); `0x5C189F` ctor, `0x5C168E` update (`1->2`), `0x5C16C0` play hover SFX, `0x5C1A6C` setup, `0x876528`/`0x4C38C5` proximity hover |
| `CGOTileStaticReactive` | `0xe304d4` / `0xc37458` | `CGOTileStatic` | `Client/scripts/objects/cgo_tile_static.gd` (`CGOTileStaticReactive`) | `player_near[16]` (`this[44..59]`), `idle_interval` (`this[60]`), `last_tick` (`this[61]`); `0x5C1D0A` ctor, `0x5C1C36` roll interval (`rand()%66+200`), `0x5C1C6A` 3×3 proximity, `0x5C1DC6` update (`0->3` react / `0->2` idle / `1..3->0`) |
| `CGOTileStaticLucci` | `0xe41010` / `0xc5a904` | `CGOTileStatic` | `Client/scripts/objects/cgo_tile_static.gd` (`CGOTileStaticLucci`) | `loop_mode` (`this[44]=1`), `return_state` (`this[45]`), `is_lucci_pillar = (b[24]==1)`; `0x752606` ctor, `0x7526F2` set_state, `0x75266E` set_oneshot_state, `0x7526AC` update (`b[24]==1 && st==2 -> 1`, else `!loop -> return_state`), `0x752F7A` dispatch |
| `CGOTileStaticFishing` | `0xe242ec` / `0xc170ec` | `CGOTileStatic` | `Client/scripts/objects/cgo_tile_static.gd` (`CGOTileStaticFishing`) | Marker subclass for `"TileTransParent_Static/FishingStatic"` (`0xC01DD6`); `0x4529F2` ctor, `0x452A25` dtor |
| `CGOTileEntrance` | `0xe3039c` / `0xc36b6c` | `CGOTileGround` | `Client/scripts/objects/cgo_tile_special.gd` (`CGOTileEntrance`) | `0x5BF068` ctor, `0x5BF0C6` open (`state 0 -> 1`); factory `0x72E942` (`TileRPG_Ground/Entrance01`, `Entrance02`); RPG exit wiring `0x7B37E7` |
| `CGOTileGBB` | `0xe303d8` / `0xc36c9c` | `CGOTileGround` | `Client/scripts/objects/cgo_tile_special.gd` (`CGOTileGBB`) | `choice` (`this[59] = i16(b[42..43])`), `queued_state` (`this[61]`), `is_gbb = true` (`this[54]`); `0x5BF877` ctor, `0x5BF98B` init, `0x5BF92D` set_state, `0x5BF8E2` update (`2->4`, `3/5->queued`) |
| `CGOTileLap` | `0xe30474` / `0xc3705c` | `CGOTileGround` | `Client/scripts/objects/cgo_tile_special.gd` (`CGOTileLap`) | `team_count[2]` (`this[59..60]`), `team_mask` (`this[61]`), `lap_index` (`this[62] = i16(b[42..43])`), `is_lap = true` (`this[53]`); `0x5C0424` ctor, `0x5C05BF` init, `0x5C04D9` on_team_pass, `0x5C0525` on_other_clear, `0x5C056E` on_team_finish (SFX `125`), `0x5C049F` update (`4/9->team_mask`) |
| `CGOTileDecorator` | `0xe3037c` / `0xc36adc` | `CGameObject` | `Client/scripts/objects/cgo_tile_special.gd` (`CGOTileDecorator`) | `col`, `row`, `offset_x`, `offset_y`, `sprite_name` (`this[36..40]`); `0x5BEF8F` ctor, `0x72BC53` copy ctor |

---

## Formulas and constants (with addresses)

- **Static `PinPillar` spike mask (`CTileInfo` `type == 1`, `b[20..23]` -> `0x72964B` / `0x7299A8`):**
  ```
  spike_dir_mask = 0
  if b[20] == 1: spike_dir_mask |= 0x04  # Right face (hit by bomb moving Left,  dir == 0)
  if b[21] == 1: spike_dir_mask |= 0x08  # Down face  (hit by bomb moving Up,    dir == 1)
  if b[22] == 1: spike_dir_mask |= 0x01  # Left face  (hit by bomb moving Right, dir == 2)
  if b[23] == 1: spike_dir_mask |= 0x02  # Up face    (hit by bomb moving Down,  dir == 3)
  ```
- **Static Lucci pillar flag (`0x7526AC` @ `0x7526d1`):** `is_lucci_pillar = (type == 1 and b[24] == 1)` (`Tile17_Static/Lucci00`).
- **Ground Lap / GBB flags (`0x5C02AA` @ `0x5c0346..0x5c0350`, `0x72E942` @ `0x72e987`):**
  - `is_lap_tile = (type == 0 and b[40] != 0)` (`Tile12_Ground/Goal_*`, `LapTile01..04_*`)
  - `special_ground_param = i16_le(b[42..43])` (Lap index `1..4` on `CGOTileLap`; GBB choice `0..2` on `CGOTileGBB`; `10000` on `Tile16_Ground/PinGround01`)
- **`CGOTileStaticReactive` idle interval (`0x5C1C36`):** `rand() % 66 + 200` (range `[200..265]`).
- **`CGOTileStaticReactive` proximity (`0x5C1C6A`):** Chebyshev distance `max(abs(tile.col - p.col), abs(tile.row - p.row)) <= 1` (3×3 grid around tile).
- **`CGOTileStaticButton` hover box (`0x876528` / `0x4C38C5`):**
  - `tile_x = 40 * col`, `tile_y = 40 * (row + 1)`
  - `x in [tile_x - 80, tile_x + 40 * (w + 2)]`
  - `y in [tile_y - 40 * (h + 2), tile_y + 80]`
  - Hover SFX IDs (`0x5C1A1D` / `0x5C1A43`): `208` (`SquareStaticBtFriendSearch`), `77` (`SquareStaticBtGamePlay`), `-1` (other).
- **`CGOTileLap` finish SFX (`0x5C056E` @ `0x5c05b5`):** SFX ID `125`.
- **`CComponentAddOnSpecialTile` AddOn ID (`0x485A26` @ `0x485a39`):** `5`.
- **`CComponentAddOnSpecialTile` Olympic HUD (`0x484A05`):** Map groups `131` & `134`; P1 `(119, 533)`, P2 `(361, 533)`, backplate `y = 526`.
- **`CComponentAddOnSpecialTile` Packets:** Outbound `215` (sub `0` = rankrecord finish, sub `1` = checkpoint hit); Inbound `578` (sub `0` = sync player time `slot <= 16`, sub `1` = sync checkpoints `player <= 2`).
- **`CMapActionTileControl` Packet (`0x776E2D`):** Outbound `125` sub-opcode `36` (`0x24`).

---

## Flow / state machine

1. **Map Load (`CPlayMap` factories `0x72E66B` & `0x72E942`):**
   - For `type == 1` (`Static`): dispatch by tile name prefix/exact match (`Tile17_Static/` | `Tile22_Static/` -> `CGOTileStaticLucci`, `Tile18_Static/RabbitStone` | `Tile19_Static/Coffee` -> `CGOTileStaticReactive`, `TileSquare/SquareStaticBt` | `TileLobbySquare/SquareBt` -> `CGOTileStaticButton`, `TileTransParent_Static/FishingStatic` -> `CGOTileStaticFishing`, default -> `CGOTileStatic`). Decode `b[20..23]` (`== 1`) into `spike_dir_mask` and wire into `map_view.gd::has_spike_for_dir()`.
   - For `type == 0` (`Ground`): if `b[40] != 0` -> `CGOTileLap`; else if prefix `TileSquare_Ground/SquareGroundGBB` -> `CGOTileGBB`; else if prefix `TileRPG_Ground/Entrance01` or `Entrance02` -> `CGOTileEntrance`; else -> `CGOTileGround`.
   - `<specialtile>` XML in map scripts populates `CSpecialTileAttrList` (`0x492577` -> `0x49235C`) and attaches to `CPlayMap` for `CComponentAddOnSpecialTile`.
2. **`CGOTileStaticReactive` State Machine (`0x5C1DC6`):**
   - `0 (Idle)` --(player enters 3×3 `0x5C1C6A`)--> `3 (React)` --(anim end)--> `0 (Idle)`
   - `0 (Idle)` --(elapsed > `rand()%66+200`)--> `2 (Fidget)` --(anim end)--> `0 (Idle)`
3. **`CGOTileStaticLucci` State Machine (`0x7526AC` / `0x75266E` / `0x7526F2`):**
   - `SetState(s)` -> `loop_mode = 1`, plays `s`.
   - `SetOneShotState(s)` -> `return_state = cur_state`, `loop_mode = 0`, plays `s` --(anim end)--> `return_state`.
   - Special Lucci pillar (`b[24] == 1`): `state 2` --(anim end)--> `state 1`.
4. **`CGOTileStaticButton` State Machine (`0x5C168E` / `0x876528`):**
   - `0 (Default)` --(player enters padded box)--> `1 (HoverEnter)` + play `hover_sfx_id` --(anim end)--> `2 (HoverLoop)`
   - `1 | 2` --(player exits padded box)--> `0 (Default)`
5. **`CGOTileGBB` State Machine (`0x5BF8E2` / `0x5BF92D`):**
   - `2 (Reveal)` --(anim end)--> `4 (Hold)`
   - `3 | 5 (Win/Lose Result)` --(blocks non-3/5 `SetState` by queuing into `queued_state`, anim end)--> `queued_state`
6. **`CGOTileLap` State Machine (`0x5C049F` / `0x5C04D9` / `0x5C0525` / `0x5C056E`):**
   - `OnTeamPass(team)`: `team_mask |= (1 << team)`, `team_count[team]++`; sets state `team_mask` (`1..3`) or `team_mask + 5` (`6..8` if `lap_index == 0 && count > 1`).
   - `OnTeamFinish(team)`: clears bit, sets state `9` (from `6..8`) or `4` (otherwise) + SFX `125` --(anim end)--> `team_mask`.
   - `OnOtherTileClear(team)`: clears bit, sets state `4` --(anim end)--> `team_mask`.
7. **`CGOTileEntrance` (`0x5BF0C6`):** `0 (Closed)` --(`open()`)--> `1 (Open)`.

---

## Test vectors (code-evidence)

- **TV-ST1 (`PinPillar01..05` spike mask, `0x72964B` / `0x7299A8` + `tile_info.json` + `objecttable.json`):**
  - `Tile16_Static/PinPillar01`: `b[20..23] = [1,1,1,1]` -> `spike_dir_mask == 0x0F` (all 4 `dir` `0..3` return `true`).
  - `Tile16_Static/PinPillar02` (`Pin pillar_down`): `b[20..23] = [0,1,0,0]` -> `spike_dir_mask == 0x08` (`dir == 1` Up hits Down face -> `true`; `dir 0,2,3` -> `false`).
  - `Tile16_Static/PinPillar03` (`Pin pillar_left`): `b[20..23] = [0,0,1,0]` -> `spike_dir_mask == 0x01` (`dir == 2` Right hits Left face -> `true`; `dir 0,1,3` -> `false`).
  - `Tile16_Static/PinPillar04` (`Pin pillar_right`): `b[20..23] = [1,0,0,0]` -> `spike_dir_mask == 0x04` (`dir == 0` Left hits Right face -> `true`; `dir 1,2,3` -> `false`).
  - `Tile16_Static/PinPillar05` (`Pin pillar_up`): `b[20..23] = [0,0,0,1]` -> `spike_dir_mask == 0x02` (`dir == 3` Down hits Up face -> `true`; `dir 0,1,2` -> `false`).
  - `TileSquare/02Box_Box00` (`b[20..23] = 8c fb 12 00`): `spike_dir_mask == 0` (garbage bytes ignored because `!= 1`).
- **TV-ST2 (`CGOTileStatic*` factory & behaviors, `0x72E66B` / `0x5C168E` / `0x5C1DC6` / `0x7526AC` / `0x4529F2`):**
  - `Tile17_Static/Lucci00` (`b[24]==1`) -> `CGOTileStaticLucci`, `state=2` anim finish -> `state=1`; `set_oneshot_state(3)` from `state=0` -> anim finish restores `state=0`.
  - `Tile18_Static/RabbitStone` -> `CGOTileStaticReactive`, player enters 3×3 -> `state=3`, anim finish -> `state=0`; staying in 3×3 does not re-trigger until player exits and re-enters.
  - `TileSquare/SquareStaticBtGamePlay` -> `CGOTileStaticButton`, `hover_sfx_id == 77`, hover enter -> `state=1`, anim finish -> `state=2`, exit -> `state=0`.
  - `TileTransParent_Static/FishingStatic` -> `CGOTileStaticFishing` (`is CGOTileStatic`).
- **TV-ST3 (`CGOTileGround*` & `CGOTileDecorator`, `0x72E942` / `0x5BF0C6` / `0x5BF8E2` / `0x5C04D9` / `0x5BEF8F`):**
  - `TileRPG_Ground/Entrance01` -> `CGOTileEntrance` (`is CGOTileGround`), `open()` transitions `0 -> 1`.
  - `TileSquare_Ground/SquareGroundGBB01` -> `CGOTileGBB` (`is CGOTileGround`), `choice == 1`; `set_state(3)` then `set_state(0)` queues `0` until state `3` finishes.
  - `Tile12_Ground/LapTile02_Horz` (`b[40]==1, b[42..43]==2`) -> `CGOTileLap` (`is CGOTileGround`), `lap_index == 2`, `on_team_pass(0)` -> `team_mask == 1, state == 1`; `on_team_finish(0)` -> `team_mask == 0, state == 4` + SFX `125` -> anim finish settles to `0`.
  - `CGOTileDecorator` (`is CGameObject`, not `CGOTile`), does not block movement or flame.
- **TV-ST4 (`CSpecialTileAttrList` / `CComponentAddOnSpecialTile` / `CMapActionTileControl`, `0x49235C` / `0x48552E` / `0x485759` / `0x776F14`):**
  - `CSpecialTileAttrList` parses `type="rankrecord"` -> `1` and `type="hackingcheckarea"` -> `2` (`attr1 <= 0` -> `-1`).
  - `CComponentAddOnSpecialTile`: stepping on `type==2, attr1=1` triggers checkpoint once (deduped on repeat step); stepping on `type==1` locks `finished[i] = true` and freezes `player_times[slot]`.
  - `CMapActionTileControl`: parses `tiletype="static", col=5, row=3, state=2, repeat=1` -> `tile_type=1, col=5, row=3, state=2, repeat=1`.
- **TV-ST6 (Multi-cell `CGOTileStatic` footprints, `0x735DC9..0x735EF3` / `0x7295D8` / `0x729890` / `0x72C345` / `0x72C0DF` / `0x72C18E` / `0x5CA183`):**
  - **Footprint expansion (`0x735DC9..0x735E5F`):** In `CPlayMap::LoadMap`, when `sub_5CA167` (`tile_type == 1` Static) is true, `sub_7295D8(play_map, row_y, col_x, 1)` marks `CSecureBool` `hard_blocked[row_y][col_x] = 1` over `row_y in [anchor_y - height + 1 .. anchor_y]` and `col_x in [anchor_x .. anchor_x + width - 1]` (stride `1212 * row_y + 12 * col_x`).
  - **Per-cell `no_spring` expansion (`0x735E5F..0x735EF3`):** `sub_5CA183(&tile_info)` returns `b[12..15]` for `type == 1` (and `b[28..31]` for `type == 3`, `0` otherwise). If non-zero, `sub_7298E9(play_map, row_y, col_x)` marks `no_spring` across the exact same `(width × height)` footprint.
  - **Explosion ray blocking (`0x72C345` / `0x5B3EA2` / `0x5B4779`):** `sub_72C345` returns `14` (solid wall) and flame raycasters (`0x5B3EA2`, `0x5B4779`) abort whenever `sub_729890(play_map, col, row)` is true.
  - **Item drop / spawn blocking (`0x72C0DF` / `0x72B684` / `0x701B11 -> 0x72C18E -> 0x71FC77`):** Item drop placement (`0x701B11` via `sub_72C18E(play_map, col, row, 1, 0)`) and `sub_72C0DF` / `sub_72B684` reject any cell where `sub_729890` is true.
  - **Spring jump behavior (`0x72C18E` + `0x5CA183`):**
    - `Patrit14`: `Tile04_Static/MastTileA` (`id=1191`, `width=3, height=1, no_spring=0`) at `(6, 6)` -> hard-blocks `(6, 6), (7, 6), (8, 6)` for movement, flame rays, and item drops; `no_spring == 0` so Spring can jump **over** `(6, 6)..(8, 6)` (cannot land **on** them because `sub_72C18E` returns `1`).
    - `Cemetery05`: `Tile10_Static/Oldtree00` (`id=1644`, `width=4, height=2, no_spring=0`) at `(6, 6)` -> hard-blocks `(6..9, 5..6)` for movement, flame rays, and item drops; Spring can jump **over** any row/column of the `4×2` footprint.

---

## Functions covered (address list)
- **Multi-Cell `CGOTileStatic` Footprint & `no_spring`:** `0x735DC9..0x735EF3`, `0x7295D8`, `0x729890`, `0x7298E9`, `0x5CA183`, `0x72C345`, `0x72C421`, `0x72C0DF`, `0x72C18E`, `0x72B684`, `0x701B11`, `0x71FC77`, `0x5B3EA2`, `0x5B4779`
- `CSpecialTileAttrList`: `0x4020A4`, `0x4022BC`, `0x402123`, `0x402410`, `0x492577`, `0x49235C`, `0x724C30`
- `CComponentAddOnSpecialTile`: `0x485A26`, `0x485319`, `0x4858DA`, `0x48552E`, `0x485759`, `0x4858FE`, `0x4849D1`, `0x485701`, `0x484A05`
- `CMapActionTileControl`: `0x776DA9`, `0x776F14`, `0x776E2D`, `0x97A1E2`, `0x97A229`, `0x97A336`, `0x7BFD01` (`0x7c06dd..0x7c078b`)
- `CGOTileStatic` & Spikes: `0x5C157A`, `0x5C1611`, `0x72E66B`, `0x72964B`, `0x7299A8`, `0x7266FF`, `0x72C5BC`, `0x7366B4..0x736828` (`0x7367E4`)
- `CGOTileStaticButton`: `0x5C189F`, `0x5C1802`, `0x5C168E`, `0x5C16C0`, `0x5C16DC`, `0x5C1770`, `0x5C1A6C`, `0x876528`, `0x4C38C5`, `0x876BDE`
- `CGOTileStaticReactive`: `0x5C1D0A`, `0x5C1C36`, `0x5C1C6A`, `0x5C1DC6`
- `CGOTileStaticLucci`: `0x752606`, `0x7526AC`, `0x7526F2`, `0x75266E`, `0x752F7A`
- `CGOTileStaticFishing`: `0x4529F2`, `0xC01DD6`
- `CGOTileGround` Factory & Subclasses: `0x72E942`, `0x5C02AA`, `0x5BFBFE`, `0x5BFC05`
- `CGOTileEntrance`: `0x5BF068`, `0x5BF0C6`, `0x7B37E7`
- `CGOTileDecorator`: `0x5BEF8F`, `0x72BC53`, `0x72E4C5`
- `CGOTileGBB`: `0x5BF877`, `0x5BF8E2`, `0x5BF92D`, `0x5BF98B`, `0x72946F`, `0x878A05`
- `CGOTileLap`: `0x5C0424`, `0x5C049F`, `0x5C04D9`, `0x5C0525`, `0x5C056E`, `0x5C05BF`, `0x729414`, `0x72AE55`, `0x72AED6`, `0x72AF4E`

---

## UNKNOWN
- None (all 3 prior `UNKNOWN`s resolved with direct machine-code / Hex-Rays evidence at `0x7366B4..0x736828` and `0x7BFD01` @ `0x7c06dd..0x7c078b`).
