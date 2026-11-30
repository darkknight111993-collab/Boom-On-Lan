# Task 20: Waiting Room — Monster Arena / StageClear & Zzolman (`CPrepareStrategyStageClear`)

## Goal
Implement the Monster / StageClear (`ComponentID = 14`) and Zzolman (`ComponentID = 19`) waiting room strategy (`CPrepareStrategyStageClear`) on top of Task 19's `CPrepareStage` framework, wiring `CAStageMonster_1`, PvE Co-op slot/team rules, `CMapSelectStageClearStrategy`, and optional EventGolem widgets from `Client/Assets/fx/Prepare/` (READ-ONLY).

## Prerequisite
- Task 19 (`CPrepareStage` + `CPrepareStrategy` base).

## Expected Spec
- `docs/migration/specs/prepare_strategy_stage_clear.md` (+ mirror `Client/docs/migration/specs/prepare_strategy_stage_clear.md`) — to be authored by `/analyst`.

## Scope (IDA Addresses in `AnalizeVNClient/ca_unpacked.exe.i64`)
- `0x6D593C` / `0x6D596F` / `0x6D5505` (`CPrepareStrategyStageClear`, RTTI `0xe3e0d8`, vtable `0xc53e74`) — all vtable overrides of `CPrepareStrategy`
- `0x6C3C22` (`0x6c3cfc`, `0x6c3d3a`: `CAStageMonster_1` selection for `14` and `19`)
- `0xE33FB4` (`CMapSelectStageClearStrategy` vtable & map filtering / difficulty badges)
- `0xC53F08`..`0xC53F4C` (`EventGolem_Prepare_Dlg`, `EventGolem_Prepare_Count`, `EventGolem_Prepare_Bt` — verify trigger condition; wire only if active in PvE)

## Files Allowed to Edit (during `/porter`)
- `Client/scripts/prepare/c_prepare_strategy_stage_clear.gd` (new)
- `Client/scripts/prepare/c_prepare_strategy.gd` (register strategy in factory)
- `Client/scripts/prepare_stage.gd` (hook strategy overrides for PvE start rule / team hiding)
- `Client/scripts/dialog_manager.gd` (`CMapSelectStageClearStrategy` map-list hook)
- `Client/tools/test_prepare_stage_clear.gd` (new headless test `TV-PSC1..TV-PSC4`)

## Acceptance Criteria
1. **TV-PSC1:** Entering Prepare with `ComponentID = 14` or `19` instantiates `CPrepareStrategyStageClear` and renders `Prepare/CAStageMonster_1`.
2. **TV-PSC2:** PvE Co-op rule allows Host to click Start with 1+ players on the same team (no `"Phải có ít nhất 2 đội"` block that currently prevents solo/co-op Monster Arena from starting!).
3. **TV-PSC3:** Team color buttons & slot cap match `CPrepareStrategyStageClear` vtable behavior (verified against `0xc53e74`).
4. **TV-PSC4:** `select_map` filters strictly to StageClear/Monster maps (`CDynamicMapMan`) and displays StageClear metadata.
5. Headless `test_prepare_stage_clear.gd` and `test_prepare_stage_core.gd` pass.

## Golden Cases Needed
- None required if vtable `0xc53e74` coordinates/rules are fully unambiguous in IDA; optional VN Monster room screenshot for visual parity.
