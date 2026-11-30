# Task 23: Waiting Room — RPG (`CPrepareStrategyRPG`) & Hidden Catch (`CHiddenCatchPrepareStage`)

## Goal
Implement the RPG waiting room strategy (`ComponentID = 17`, `RPG/CAStagePrepare`, `CMapSelectRPGStrategy`) and the Hidden Catch waiting room (`ComponentID = 28, 29`, `CAStageHiddenCatch`, `HC_PreLevel`) on top of Task 19's `CPrepareStage` framework.

## Prerequisite
- Task 19 (`CPrepareStage` + `CPrepareStrategy` base).

## Expected Spec
- `docs/migration/specs/prepare_strategy_rpg_hiddencatch.md` (+ mirror `Client/docs/migration/specs/prepare_strategy_rpg_hiddencatch.md`) — to be authored by `/analyst`.

## Scope (IDA Addresses in `AnalizeVNClient/ca_unpacked.exe.i64`)
- **RPG (`ComponentID = 17`):**
  - `0x6D577A` / `0x6D5726` / `0x6D55F2` (`CPrepareStrategyRPG`, RTTI `0xe3e0b4`, vtable `0xc53e04`)
  - `0x6C3D23` (`RPG/CAStagePrepare` background)
  - `0xE3400C` (`CMapSelectRPGStrategy`)
- **Hidden Catch (`ComponentID = 28, 29`):**
  - `0x474645` (`CHiddenCatchPrepareStage::InitUI`, RTTI `0xe24e84`), `0x472A79` (Host/Guest/Slots)
  - `0xE26558` (`CHiddenCatchSinglePrepareStage`)
  - `0x46B22C` (`Prepare/HC_PreLevel`), `0xC19B38` (`CAStageHiddenCatch`), `0xC19460..0xC19514` (`HC_PrepareStage_*` item/no-item, team/single, stage 1..3)

## Files Allowed to Edit (during `/porter`)
- `Client/scripts/prepare/c_prepare_strategy_rpg.gd` (new)
- `Client/scripts/prepare/c_prepare_strategy_hidden_catch.gd` (new)
- `Client/scripts/prepare/c_prepare_strategy.gd` (register `17`, `28`, `29` in factory)
- `Client/tools/test_prepare_rpg_hiddencatch.gd` (new headless test `TV-PRH1..TV-PRH3`)

## Acceptance Criteria
1. **TV-PRH1:** Mode `17` loads `CPrepareStrategyRPG`, uses `RPG/CAStagePrepare`, and filters maps via `CMapSelectRPGStrategy`.
2. **TV-PRH2:** Modes `28/29` load Hidden Catch prepare layout (`CAStageHiddenCatch`, `HC_PreLevel`, item/team/stage toggles per `0x474645`).
3. **TV-PRH3:** Headless `test_prepare_rpg_hiddencatch.gd` passes with 0 regressions.

## Golden Cases Needed
- Optional screenshots of RPG & Hidden Catch waiting rooms if UI element offsets differ from `CPrepareStage`.
