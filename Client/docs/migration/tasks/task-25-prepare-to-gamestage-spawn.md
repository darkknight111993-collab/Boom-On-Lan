# Task 25: Prepare → GameStage Per-Mode Roster, Spawn & AI Handoff (`CGameStage::InitPlayers`, `CComponentAddOnAI`)

## Goal
Replace the hardcoded 2-player spawn in `map_view.gd::_spawn_players()` with exact per-mode roster, team, spawn-point, match-timer, and AI-level handoff from `Prepare` (`Session.room_slot_cosmetics[0..7]`) into `GameStage` (`CGameStage` / `CComponent`), matching `CA.exe` behavior across Classic/PvP, Monster/StageClear, AI Battle / CAHero (`16`/`32`), and LAN/offline matches.

## Prerequisite
- Task 16 (`CGameStageController`), Task 19–21 (`CPrepareStage` + `StageClear` + `AIBattle`/`CAHero`), Task 13 (`CMonsterComponent`).

## Expected Spec
- `docs/migration/specs/prepare_to_gamestage_spawn.md` (+ mirror `Client/docs/migration/specs/prepare_to_gamestage_spawn.md`) — to be authored by `/analyst`.

## Scope (IDA Addresses in `AnalizeVNClient/ca_unpacked.exe.i64`)
- `CGameStage` player/slot initialization & spawn point assignment (per `team_arrange`: Free / 4-Team / Auto-Team, and per `ComponentID`).
- `CAIBattleComponent` (`0x785845`) & `CComponentAddOnAI` (`0xe43008`) — AI bot spawning for slots `4..7` (`Character/N01..N19`), `ai_level` (`0..6`) behavior parameters, and Human (`0..3`) vs AI (`4..7`) team assignment.
- `CStageClearComponent` (`0xe3e894`) / `CMonsterComponent` (`0xe412e4`) — 1P–4P Co-op spawn (no forced enemy `Bot Bazzi` in solo PvE), `playTime` (`CStageClearScript.options["play_time_ms"]`) timer override.
- `CGameStage` HUD portrait binding (`0..7` slots synced to spawned `_players`).

## Files Allowed to Edit (during `/porter`)
- `Client/scripts/map_view.gd` (`_spawn_players`, `_create_player`, HUD portrait binding, `play_time_ms` match timer)
- `Client/scripts/modes/c_component_addon_ai.gd` (new: `CComponentAddOnAI` difficulty/level table for Mode `16`/`32` bots)
- `Client/scripts/session.gd` (if needed: `user2_char` or room slot snapshot helper)
- `Client/tools/test_prepare_to_gamestage_spawn.gd` (new headless test `TV-SP1..TV-SP5`)

## Acceptance Criteria
1. **TV-SP1 (Classic/PvP 8-slot):** Spawns Player 1 + P2 (if `is_2p`) + every occupied slot in `Session.room_slot_cosmetics[2..7]` with exact `char`, `nick`, `team_color_idx`, `cosmetics`, and `is_bot` (0 phantom bots when slots are empty/locked).
2. **TV-SP2 (Monster/StageClear `14`/`19`):** 1P solo spawns ONLY Player 1 + `script_xml` monsters/bosses (no forced `Bot Bazzi`), and sets match duration from `CStageClearScript.options["play_time_ms"]` (e.g. `120s` on `MonBig01`).
3. **TV-SP3 (AI Battle / CAHero `16`/`32`):** Spawns human slots `0..3` on the player team and configured AI slots `4..7` (`Character/N01..N19`, `ai_level`, `ai_char_id`) on the AI team(s) with `CComponentAddOnAI` difficulty applied.
4. **TV-SP4 (HUD Portraits):** All spawned players/bots (`1..8`) bind accurately to the right-side HUD portrait slots `0..7` with team color & alive/dead state.
5. **TV-SP5:** Headless `test_prepare_to_gamestage_spawn.gd` + `test_cross_task_integration.gd` + `test_game_stage_rules.gd` pass with 0 regressions.

## Golden Cases Needed
- Optional: original client spawn layout & team colors for 1P+4AI in Mode 16 (`AIBattle`) and 1P solo in `MonBig01`.
