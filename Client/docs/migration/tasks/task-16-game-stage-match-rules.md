# Task 16: Extract `CGameStage` Match Lifecycle & `CDefaultComponent` Match-End Rules

## Goal
Extract match lifecycle (timer, Hurry-Up, 10..4s countdown, 4s flash) and team-based match-end rules (`alive_teams <= 1`, time-over Draw, winner auto-rescue from bubble, mount dismount, input lock, cheer) out of `Client/scripts/map_view.gd` into pure, headless-testable `CGameStageController` + `CComponent` / `CDefaultComponent`, matching `ca_unpacked.exe.i64` (`0x70B57D`, `0x709969`, `0x71E5B5`, `0x7190C6`).

## Addresses / Functions in Scope
- `0x70A647` (`CGameStage::OnGameStart` timer setup)
- `0x70B57D` (`CGameStage::CheckMatchEndAndFinish` — team survivor counting `alive_teams <= 1`)
- `0x709969` (`CGameStage::NotifySurvivorMatchEnd` — `CComponent` override + input lock + bubble auto-rescue)
- `0x71E5B5` (`CGameTimer::Update` — Hurry-Up trigger, `<= 4000ms` flash, 10..5s SFX `165`, 4s SFX `256`)
- `0x7190C6` (`CGameStage::OnGameResultShow` — dismount mounts + Win/Lose/Draw result)
- `0x7DF28E` (`CDefaultComponent`)

## Expected Spec File
- `docs/migration/specs/game_stage_rules.md` (+ mirror `Client/docs/migration/specs/game_stage_rules.md`)

## Files Allowed to Edit
- `Client/scripts/modes/c_game_stage_controller.gd` (new, `extends RefCounted`)
- `Client/scripts/modes/c_component.gd` (add `check_match_end`, `on_pre_match_end_survivor`)
- `Client/scripts/modes/c_default_component.gd` (implement team-based `check_match_end`)
- `Client/scripts/map_view.gd` (delegate `_check_match_status` & match timer to `CGameStageController`)
- `Client/tools/test_game_stage_rules.gd` (new, `TV-GS1..TV-GS5`)
- `docs/migration/parity_matrix.md` (+ mirror)

## Acceptance Criteria
- `CGameStageController` and `CDefaultComponent.check_match_end()` work for 2P, 4P, 8P, FFA, and team matches (no hardcoded 2P checks).
- Surviving winners trapped in bubble are auto-rescued and mounted winners are dismounted before `cheer()`.
- Hurry-Up, 4s digit flash, and 10..4s countdown SFX fire at exact `0x71E5B5` thresholds.
- Headless tests `godot --headless --path Client -s tools/test_game_stage_rules.gd` pass (`TV-GS1..TV-GS5`, `exit=0`).
