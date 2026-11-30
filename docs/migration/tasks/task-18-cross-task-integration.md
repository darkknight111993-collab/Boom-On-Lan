# Task 18: Cross-Task Integration (Tasks 04, 11, 13, 14)

## Goal
Close the 3 verified cross-task integration gaps between **Task 04 (`CGOTile*`)**, **Task 11 (`CGOBomberCosmetics`)**, **Task 13 (`CMonsterComponent` / `CGOBossMon` / `CGOMonMissile`)**, and **Task 14 (`game_stage` HUD Portraits)** strictly from `docs/migration/specs/cross_task_integration_4_11_13_14.md`.

## Spec
- `docs/migration/specs/cross_task_integration_4_11_13_14.md` (+ mirror `Client/docs/migration/specs/cross_task_integration_4_11_13_14.md`) — **DONE (0 `UNKNOWN`s)**.

## Scope (IDA Addresses)
1. **Monster Arena Match-End:** `0x7B5B5D`, `0x755C72`, `0x75535F`, `0x726C5C`
2. **Monster `CGOTilePassable` & `CMonSeason2NpcMissile` Tile/Bounds/Flame Collision:** `0x778043`, `0x72C0DF`, `0x72C18E`, `0x6D8346`, `0x57AFBF`, `0x57D256`, `0x57B0EB`, `0x57BCFF`, `0x57B196`
3. **HUD Portrait `AvatarDeco` Compositing:** `0x5C9741` (`0x5c996d..0x5c9a95`, `0xC37AE8`, `0xC37AF0`)

## Files Allowed to Edit (during `/porter`)
- `Client/scripts/modes/c_monster_component.gd` (override `on_pre_match_end_survivor()` and `check_match_end()`)
- `Client/scripts/objects/cgo_mon_missile.gd` (add `get_hitbox_rect()` and bounds/tile/flame collision checks in `step_missile()`)
- `Client/scripts/map_view.gd` (wire `_monster_comp` into `_check_match_status()` + `stage_cleared`, add `CGOTilePassable` checks in `mon_blocked`, pass map bounds/tile/flame callbacks to `CGOMonMissile.step_missile()`, and overlay `AvatarDeco` frames `41`/`43` in `_update_player_portraits_hud()`)
- `Client/tools/test_cross_task_integration.gd` (new headless test covering `TV-INT1..TV-INT4`)

## Acceptance Criteria
1. **TV-INT1:** 1P Monster Arena stays active while monsters live, ends with WIN banner when all required monsters die (`stage_cleared`), and ends with LOSE when all players die or timer hits `0`.
2. **TV-INT2:** Monsters respect `CGOTilePassable.blocks_movement()` and directional `CGOTilePassable.can_traverse_step(..., 0)` (`Icewater00`, `TentBlue`).
3. **TV-INT3:** `CGOMonMissile` uses exact `0x6D8346` hitboxes and terminates on map bounds (`0x57AFBF`), `CGOTileStatic`/`CGOTileFixedBox`/`CGOTileMoveAbleBox` (`0x57B0EB`/`0x72C18E`), or active flame (`0x57B196`).
4. **TV-INT4:** `_update_player_portraits_hud()` overlays equipped `AvatarDeco` slots (`sheet_idx = 1`, `frame_idx = 41` alive / `43` dead) tinted by `team_color` on top of `Portrait`/`PortraitDie`.
5. All existing headless tests (`test_map_tiles.gd`, `test_character_cosmetics.gd`, `test_monster_arena.gd`, `test_character_roster.gd`, `test_game_stage_rules.gd`) + `test_cross_task_integration.gd` pass with 0 regressions.
