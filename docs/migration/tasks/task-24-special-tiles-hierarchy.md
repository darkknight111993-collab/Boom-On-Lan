# Task 24: Special & Interactive Map Tiles (`CComponentAddOnSpecialTile`, `CGOTileStatic*`, `CGOTileEntrance` / `GBB` / `Lap` & `PinPillar` Spikes)

## Goal
Clarify and port the full Special & Interactive Tile class hierarchy from `CA.exe` (`CSpecialTileAttrList`, `CComponentAddOnSpecialTile`, `CMapActionTileControl`, and the 8 specialized `CGOTile*` subclasses), plus wire `CGOTileStatic` 4-face spike flags (`b[20..23]` on `PinPillar01..05`) into `has_spike_for_dir()`.

## Prerequisite
- Task 04 (`CTileInfo` + 6 core `CGOTile*` classes — already ported).

## Expected Spec
- `docs/migration/specs/special_tiles_hierarchy.md` (+ mirror `Client/docs/migration/specs/special_tiles_hierarchy.md`) — to be authored by `/analyst`.

## Scope (IDA Addresses in `AnalizeVNClient/ca_unpacked.exe.i64`)
- **Special Tile Managers & AddOn:**
  - `CSpecialTileAttrList` (RTTI `0xe220d0`)
  - `CComponentAddOnSpecialTile` (RTTI `0xe255d4`)
  - `CMapActionTileControl` (RTTI `0xe418b8`)
- **Specialized `CGOTileStatic*` Subclasses:**
  - `CGOTileStaticButton` (RTTI `0xe24168`) — switch/button tile
  - `CGOTileStaticReactive` (RTTI `0xe304dc`) — reactive static tile
  - `CGOTileStaticLucci` (RTTI `0xe41018`) — Lucci drop pillar
  - `CGOTileStaticFishing` (RTTI `0xe242f4`) — fishing spot tile
  - `CGOTileStatic` spike faces (`PinPillar01..05`, `type = 1`, `b[20..23]`)
- **Specialized `CGOTile*` Mode/Map Subclasses:**
  - `CGOTileEntrance` (RTTI `0xe303a4`) — warp/entrance portal
  - `CGOTileDecorator` (RTTI `0xe30384`) — decorative tile layer
  - `CGOTileGBB` (RTTI `0xe303e0`) — Rock-Paper-Scissors (Gawi-Bawi-Bo) tile
  - `CGOTileLap` (RTTI `0xe3047c`) — Kart lap/finish line tile

## Files Allowed to Edit (during `/porter`)
- `Client/scripts/objects/ctile_info.gd` (decode `type == 1` static spike bytes `b[20..23]` + special tile attributes)
- `Client/scripts/objects/cgo_tile_static.gd` (`spike_dir_mask` + `StaticButton` / `StaticReactive` / `StaticLucci` / `StaticFishing` subclasses)
- `Client/scripts/objects/cgo_tile_special.gd` (new: `CGOTileEntrance`, `CGOTileDecorator`, `CGOTileGBB`, `CGOTileLap`, `CSpecialTileAttrList`, `CMapActionTileControl`)
- `Client/scripts/map_view.gd` (wire `CGOTileStatic` spikes into `has_spike_for_dir()` + special tile dispatch)
- `Client/tools/test_special_tiles.gd` (new headless test `TV-ST1..TV-ST5`)

## Acceptance Criteria
1. **TV-ST1:** `CGOTileStatic` decodes `b[20..23]` on `Tile16_Static/PinPillar01..05`; kicking a bomb into a spiked face detonates immediately, while non-spiked faces only stop the bomb.
2. **TV-ST2:** `CGOTileStaticButton`, `CGOTileStaticReactive`, `CGOTileStaticLucci`, and `CGOTileStaticFishing` inherit `CGOTileStatic` and implement their exact trigger/state behaviors from spec.
3. **TV-ST3:** `CGOTileEntrance`, `CGOTileDecorator`, `CGOTileGBB`, and `CGOTileLap` inherit `CGOTile` and match spec state/collision rules.
4. **TV-ST4:** `CComponentAddOnSpecialTile` / `CSpecialTileAttrList` / `CMapActionTileControl` load and dispatch special tile interactions cleanly without regressing Task 04 (`test_map_tiles.gd`).
5. **TV-ST5:** Headless `test_special_tiles.gd` and `test_map_tiles.gd` pass with 0 regressions.

## Golden Cases Needed
- Optional: original client clip kicking a bomb against `PinPillar01..05` (all 4 faces) and stepping on `CGOTileEntrance` / `CGOTileStaticButton`.
