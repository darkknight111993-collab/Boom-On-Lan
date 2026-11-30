# Cross-Task Integration: Map Tiles (Task 04), Cosmetics (Task 11), Monster Arena (Task 13), & Character States/HUD (Task 14)

> **Source of truth:** `AnalizeVNClient/ca_unpacked.exe.i64` (IDA Pro `idalib-mcp`, base `0x00400000`).
> **Purpose:** Closes the 3 verified integration gaps connecting Tasks 04, 11, 13, and 14 into a single coherent gameplay loop inside `map_view.gd`, `c_monster_component.gd`, `cgo_mon_missile.gd`, and `c_pattern_handler.gd`.

## Behavior summary
1. **Gap 1 — Monster Arena / StageClear Match-End Rules (`Task 13 <-> CGameStageController`):**
   - `CMonsterComponent::OnPreMatchEndSurvivor` (`0x7B5B5D`, `vtable[+100]` at `0xC64EF8` & `CStageClearComponent` `0xC5ACD0`) returns `1` (`true`), suppressing Classic PvP's `alive_teams <= 1` survivor finish in `CGameStage::NotifySurvivorMatchEnd` (`0x709969`).
   - `CStageClearComponent::Update` (`0x755C72`) calls `sub_75535F` -> `sub_726C5C`: sets stage-cleared flag (`this[20] = 1`) when all required script monsters/bosses are defeated.
   - Therefore, in Monster Arena / StageClear / Boss / Season 2 modes:
     - **Win:** `is_stage_cleared == true` (all required monsters/bosses dead) -> `win_team = local_team (0)`, triggers WIN banner + post-match survivor cheer/auto-rescue.
     - **Loss:** all players dead (`alive_players == 0`) OR `remaining_ms <= 0` -> `win_team = -1`, triggers LOSE banner.
     - **Continue:** 1P PvE match does NOT end early just because `alive_teams.size() == 1`.
2. **Gap 2 — Monster AI & Missile Tile Collisions (`Task 04 <-> Task 13`):**
   - **Monster `CGOTilePassable` traversal (`sub_778043` @ `0x778043` -> `sub_72C0DF` @ `0x72C0DF`):**
     - Before checking static walls/boxes/bombs (`sub_72C0DF`), `CPatternHandler` calls `sub_7293B4` (`_passable_tiles`) on `from_cell` (`sub_5C1027` exit check) and `to_cell` (`sub_5C0EE2` entry check). If either directional passable check fails (e.g. `TentBlue` side wall or blocking `CGOTilePassable` like `Icewater00`), the step is blocked (`return 1`).
   - **`CMonSeason2NpcMissile` (`0x57CBC8`, vtable `0xC2FF40`) bounds, tile, & flame collision (`0x57D62A` -> `0x57AFBF`, `0x57D256` -> `0x57B0EB` / `0x57BCFF` / `0x57B196`):**
     - **Map bounds (`0x57AFBF`):** missile is destroyed when center `(cx, cy)` leaves `[0, 40 * cols] x [0, 40 * rows + 39]`.
     - **Tile collision (`0x57B0EB` -> `0x72C18E(play_map, row, col, 1, 1)`):** iterates grid cells overlapped by the missile AABB (`this + 20`); collides and explodes (`sub_57CCDD(this, 0)`) on any cell blocked by `sub_729890` (solid), `sub_93059C` (static wall, `type == 1`), or `sub_72C076` (fixed/movable box, `type == 2`).
     - **Bomber collision (`0x57BCFF`):** checks missile AABB against alive bombers (`sub_5A02DF`).
     - **Flame collision (`0x57B196`):** checks missile cell against active explosion (`sub_7297BE` -> `sub_5ACC58`); destroys missile (`sub_57CCDD(this, 1)`) on flame contact.
     - **Per-type AABB hitboxes (`0x6D8346` -> `sub_57A39F(ox, oy, w, h)`):**
       - `missiletype 0..1`: `(9, 5, 17, 17)`
       - `missiletype 2`: `(10, -5, 20, 10)`
       - `missiletype 3..4`: `(10, -42, 35, 35)`
       - `missiletype 5`: `(8, 6, 8, 8)`
       - `missiletype 6`: `(-2, -50, 35, 35)`
3. **Gap 3 — `game_stage` HUD Portrait `AvatarDeco` Compositing (`Task 11 <-> Task 14`):**
   - `CGOTAvatar::ComposeFrames` (`0x5C9741` @ `0x5c996d..0x5c9a95`): when sprite name matches `"Portrait"`, selects `dword_C37AE8` (layer `2` -> sheet `_1LayerAdjust` + `_1LayerStatic`) and `dword_C37AF0` (`[41, 43]`: frame `41` for alive `Portrait`, frame `43` for dead `PortraitDie`), compositing every equipped `AvatarDeco` slot on top of the base portrait (`sub_8D9F9C`), with `LayerAdjust` tinted by `team_color`.

## Class / state (original class -> Godot class)
1. **`CMonsterComponent` (`0xe412e4`) & `CStageClearComponent` (`0xe3e894`) -> `Client/scripts/modes/c_monster_component.gd`**
   - Override `on_pre_match_end_survivor(_bomber: Node) -> bool`: return `true` (`0x7B5B5D`).
   - Override `check_match_end(players: Array, remaining_ms: int) -> Dictionary`:
     - If `is_stage_cleared`: return `{"ended": true, "win_team": first_player_team, "reason": "stage_clear"}`.
     - If no player is `alive`: return `{"ended": true, "win_team": -1, "reason": "all_players_dead"}`.
     - If `remaining_ms <= 0`: return `{"ended": true, "win_team": -1, "reason": "time_over"}`.
     - Otherwise: return `{"ended": false, "win_team": -1, "reason": ""}`.
2. **`CPlayMap` + `CPatternHandler` (`0x778043`, `0x72C0DF`) -> `Client/scripts/map_view.gd` & `c_pattern_handler.gd`**
   - Pass directional/passable-aware check `(from_c, to_c, dir_idx)` or check `CGOTilePassable.blocks_movement()` + `CGOTilePassable.can_traverse_step(_passable_tiles.get(from_c), _passable_tiles.get(to_c), dir_idx, 0)` inside `mon_blocked`.
3. **`CMonSeason2NpcMissile` (`0x57CBC8`, `0x57D62A`) -> `Client/scripts/objects/cgo_mon_missile.gd`**
   - Add `get_hitbox_rect() -> Rect2` using exact `0x6D8346` `(ox, oy, w, h)` per `missile_type`.
   - Extend `step_missile(delta, players, map_bounds_px, tile_blocked_cb, flame_check_cb)` to terminate on out-of-bounds (`0x57AFBF`), solid/box tile hit (`0x57B0EB`/`0x72C18E`), or flame hit (`0x57B196`).
4. **`CGOTAvatar::ComposeFrames` Portrait path (`0x5C9741` @ `0x5c996d`, `0xC37AE8`/`0xC37AF0`) -> `Client/scripts/map_view.gd` (`_update_player_portraits_hud`)**
   - Render equipped `pl.cosmetics.get_active_slots()` over `HudPortrait<i >` using `CGOBomberCosmetics.PORTRAIT_START_FRAMES[0 if pl.alive else 1]` (`41` / `43`) on sheet `1` (`_1LayerAdjust` modulated by `pl.team_color` + `_1LayerStatic`).

## Formulas and constants (with addresses)
- `CMonsterComponent::OnPreMatchEndSurvivor` (`0x7B5B5D`): `return 1`
- `CMonSeason2NpcMissile` map bounds (`0x57AFBF`): `0 <= cx <= 40 * cols && 0 <= cy <= 40 * rows + 39`
- `CMonSeason2NpcMissile` tile collision args (`0x57B0EB` -> `0x72C18E`): `a4 = 1, a5 = 1` (checks `sub_729890` solid + `sub_93059C` static + `sub_72C076` box)
- `CMonSeason2NpcMissile` hitbox table (`0x6D8346`): `0..1 -> (9,5,17,17)`, `2 -> (10,-5,20,10)`, `3..4 -> (10,-42,35,35)`, `5 -> (8,6,8,8)`, `6 -> (-2,-50,35,35)`
- `AvatarDeco` HUD Portrait lookup (`0x5C9741` @ `0x5c9978`): `layer = 2` (sheet `_1`), `start_frame = 41` (alive `Portrait`), `43` (dead `PortraitDie`)

## Flow / state machine
1. **Monster Arena Match Lifecycle:**
   - `map_view.gd::_spawn_monsters()` creates/reuses `_monster_comp` -> connects `stage_cleared` -> `_check_match_status()` passes `_monster_comp` (when active) to `_stage_ctrl.evaluate_match_end()` -> 1P PvE runs until all monsters die (`WIN` + `apply_post_match_bomber_states`), all players die (`LOSE`), or timer reaches `0` (`LOSE`).
2. **Monster & Missile Tile Interaction:**
   - Every AI step evaluates `CGOTilePassable.can_traverse_step(from_c, to_c, dir_idx, 0)` before `CGOTileStatic`/`CGOTileFixedBox`/`CGOTileMoveAbleBox` checks.
   - Every missile tick checks bounds -> `CGOTileStatic`/`CGOTileFixedBox`/`CGOTileMoveAbleBox` -> alive bombers -> active flames.
3. **HUD Portrait Rendering:**
   - `_update_player_portraits_hud()` updates base `Portrait`/`PortraitDie` texture and syncs `AvatarDeco` overlay `TextureRect`s (`sheet_idx = 1`, `frame_idx = 41` if `pl.alive` else `43`).

## Test vectors (code-evidence)
- **TV-INT1 (`CMonsterComponent.check_match_end`, `0x7B5B5D` / `0x75535F`):** 1P alive + 1 monster alive -> `ended == false`; all monsters killed (`is_stage_cleared == true`) -> `ended == true, win_team == 0, reason == "stage_clear"`; all players dead -> `ended == true, win_team == -1, reason == "all_players_dead"`; `remaining_ms == 0` -> `ended == true, win_team == -1, reason == "time_over"`.
- **TV-INT2 (`CPatternHandler` + `CGOTilePassable`, `0x778043`):** monster attempting to enter a blocking `CGOTilePassable` (`Icewater00`) or cross a blocked side of `TentBlue` is rejected, while entering an open side succeeds.
- **TV-INT3 (`CGOMonMissile` tile/bounds/flame collision, `0x57AFBF` / `0x57B0EB` / `0x57B196` / `0x6D8346`):** missile hits `CGOTileStatic` or `CGOTileFixedBox` -> deactivates (`returns false`); missile enters active flame cell -> deactivates; missile leaves `[0..40*cols, 0..40*rows+39]` -> deactivates; `get_hitbox_rect()` matches `0x6D8346` table for types `0..6`.
- **TV-INT4 (HUD Portrait `AvatarDeco`, `0x5C9741` @ `0x5c9978`):** alive bomber with equipped hat resolves `sheet_idx = 1, frame_idx = 41`; dead bomber (`alive == false`) switches to `PortraitDie` + `sheet_idx = 1, frame_idx = 43`.

## Functions covered (address list)
- `0x7B5B5D`, `0x755F54`, `0x755C72`, `0x75535F`, `0x726C5C`, `0x7B6510`, `0x7B5D5B`
- `0x778043`, `0x72C0DF`, `0x729890`, `0x729B30`, `0x72C076`, `0x729826`, `0x72C18E`
- `0x76F478`, `0x76F6AC`, `0x76F803`, `0x6D8346`, `0x57CBC8`, `0x57D62A`, `0x57AFBF`, `0x57D256`, `0x57B0EB`, `0x57BCFF`, `0x57B196`
- `0x5C9741` (`0x5c996d..0x5c9a95`, `0xC37AE8`, `0xC37AF0`)

## UNKNOWN
- None (all 3 cross-task integration seams are verified against `ca_unpacked.exe.i64`).
