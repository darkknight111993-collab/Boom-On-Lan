# Task 15: Real Arena (`game_stage.tscn`) Test Launcher for 33 Active Item Types

> **Rule:** `Client/Assets/` is READ-ONLY. Never modify `Client/Assets/`. Do **NOT** add custom hotkeys (`F1..F5`/`Tab`), custom debug HUD overlays, altered movement, or custom match rules. The test scene must launch the **exact real `game_stage.tscn`** in **Arena / Classic mode (`MODE_DEFAULT = 0`)** using a pre-logged-in mock session JSON.

## Goal
Allow launching directly into a **100% authentic Arena/Classic match** (`res://scenes/game_stage.tscn`) without going through Login -> Channel -> Lobby -> Create Room, by hydrating `Session` from a dedicated JSON fixture (`Client/data/test_active_items_session.json`) and seeding the 33 active `item_type`s naturally into P1's `CGOItemBox` personal bar (`1..6`) and open map cells on a real Arena map (`Camp08` / `Village10`).

## Architecture
1. **Mock Session Fixture (`Client/data/test_active_items_session.json`):**
   - Pre-populates `Session` as if logged in and room already created in **Arena / Classic mode**:
     - `user_id`, `username`, `nickname`, `is_2p = false`
     - `selected_server_id = "srv_hn"`, `selected_channel_id = "ch_td_01"`, `active_room_id = 999`, `room_title = "Dau Truong - Test 33 Vat Pham"`
     - `game_mode = "normal"`, `selected_component_id = 0` (`CComponent.MODE_DEFAULT`)
     - `selected_map = "Camp08"` (real Arena map with breakable boxes, walls, open paths), `selected_char = "Character/C00"`, `team_color_idx = 0`
     - `bot_ai_enabled = true` (real Arena opponent + real `CGameStageController` / `CDefaultComponent` win/lose/draw & timer rules)
     - `personal_bar_items`: 6 starting personal items loaded into P1's `CGOItemBox` (keys `1..6`, matching `CUserInventoryMan` -> `CGOItemBox` match start)
     - `map_spawn_items`: all **33 active `item_type`s** (`charges > 0` from `Client/Assets/fx/Attr/ItemAttr/item_attr.json`, using `Item/ItemNeedle_Bazzi` for `type 46`) spawned naturally on open ground cells (`get_tile_kind(x, y) == 0`) of the real map via `MapView.spawn_floating_item()`.
2. **Thin Launcher Scene (`Client/scenes/test_active_items_stage.tscn` + `Client/scripts/test_active_items_stage.gd`):**
   - On `_ready()`:
     1. Reads `Client/data/test_active_items_session.json` and applies all fields to `Session`.
     2. Instantiates and adds the **real** `res://scenes/game_stage.tscn` as child (100% real 800×600 `GameStage` HUD, `ItemBox01`, `GameStageItem` `1..6`, `Timer*`, `HudPortrait0..7`, normal controls `Arrows/WASD`, `Space`, `Ctrl/E`, `1..6`, normal match rules).
     3. Waits 1 deferred frame for `MapView` inside `game_stage` to finish loading, applies `bot_ai_enabled`, loads `personal_bar_items` into P1's `CGOItemBox`, and spawns `map_spawn_items` on open ground cells.
   - **Zero** `_unhandled_key_input`, **zero** custom hotkeys, **zero** custom debug HUD overlay, **zero** rule overrides.

## Files Allowed to Edit
- `Client/data/test_active_items_session.json` (new)
- `Client/scenes/test_active_items_stage.tscn` (replace sandbox with thin `Control` launcher for `game_stage.tscn`)
- `Client/scripts/test_active_items_stage.gd` (replace custom HUD/hotkeys with JSON session hydration + real `game_stage.tscn` boot)
- `Client/tools/test_active_items_stage_headless.gd` (verify JSON fixture schema + all 33 active `item_type`s have valid `CItemAttr` records, `SpriteDB` frames, and `CGOItemBox` binding)

## Acceptance Criteria
- Running `godot --path Client res://scenes/test_active_items_stage.tscn` (or `F6` in Editor) boots straight into the **real `game_stage.tscn`** in Arena/Classic mode (`MODE_DEFAULT = 0`) with full native HUD, normal controls, real bot opponent, and real `CGameStageController` match-end rules.
- Zero custom hotkeys (`F1..F5`/`Tab`), zero debug overlays, zero altered gameplay rules.
- All 33 active `item_type`s are defined in `Client/data/test_active_items_session.json` and verified by `godot --headless --path Client -s tools/test_active_items_stage_headless.gd` (`exit=0`).
