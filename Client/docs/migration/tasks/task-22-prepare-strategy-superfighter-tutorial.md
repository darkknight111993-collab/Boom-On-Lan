# Task 22: Waiting Room — SuperFighter, Tutorial/Practice & BonusMap Strategies

## Goal
Implement the remaining specialized `CPrepareStage` strategies:
1. `CPrepareStrategySuperFighter` (`ComponentID = 18, 21, 25`) — using `PRE_SelChar_SFS`, `SF_CharacterFullPower`, `SFL_tooltip`, `SFL_tooltip_CharSel`.
2. `CPrepareStrategyTutorial` (`ComponentID = 15`) — using `PraticePrepare/Practice_Title`, `Lev_Bt-Up`, `Lev_Bt-Down`.
3. `CPrepareStrategyBonusMap` (`sub_8E7F2E == 1`) — using `BonusPrepare/Practice_Title_Bonus`.

## Prerequisite
- Task 19 (`CPrepareStage` + `CPrepareStrategy` base).

## Expected Spec
- `docs/migration/specs/prepare_strategy_sf_tutorial_bonus.md` (+ mirror `Client/docs/migration/specs/prepare_strategy_sf_tutorial_bonus.md`) — to be authored by `/analyst`.

## Scope (IDA Addresses in `AnalizeVNClient/ca_unpacked.exe.i64`)
- `0x6D6081` / `0x6D60B1` / `0x6D563F` (`CPrepareStrategySuperFighter`, RTTI `0xe3e104`, vtable `0xc53f74`) + `0x6BEBCA` (`PRE_SelChar_SFS`) + `0xC53FF4` (`SF_CharacterFullPower`)
- `0x6D61BF` / `0x6D6242` / `0x6D55A2` (`CPrepareStrategyTutorial`, RTTI `0xe3e15c`, vtable `0xc5401c`) + `0x6D6A76` (`PraticePrepare/Practice_Title`)
- `0x4EB401` / `0x4EB267` / `0x6D568C` (`CPrepareStrategyBonusMap`, RTTI `0xe27b08`, vtable `0xc2579c`) + `0xC25844` (`BonusPrepare/Practice_Title_Bonus`)

## Files Allowed to Edit (during `/porter`)
- `Client/scripts/prepare/c_prepare_strategy_super_fighter.gd` (new)
- `Client/scripts/prepare/c_prepare_strategy_tutorial.gd` (new)
- `Client/scripts/prepare/c_prepare_strategy_bonus_map.gd` (new)
- `Client/scripts/prepare/c_prepare_strategy.gd` (register `18/21/25`, `15`, BonusMap in factory)
- `Client/tools/test_prepare_sf_tutorial_bonus.gd` (new headless test `TV-PSF1..TV-PSF3`)

## Acceptance Criteria
1. **TV-PSF1:** Modes `18/21/25` render `PRE_SelChar_SFS` character selector, `SF_CharacterFullPower` indicator, and `SFL_tooltip`/`SFL_tooltip_CharSel` tooltips.
2. **TV-PSF2:** Mode `15` loads `CPrepareStrategyTutorial`, disables map-change button (`0x6c384d`), and renders `PraticePrepare/Practice_Title` + level up/down controls.
3. **TV-PSF3:** BonusMap flag (`sub_8E7F2E == 1`) loads `CPrepareStrategyBonusMap` and displays `BonusPrepare/Practice_Title_Bonus`.
4. Headless `test_prepare_sf_tutorial_bonus.gd` passes with 0 regressions.

## Golden Cases Needed
- None required unless `0xc53f74` / `0xc5401c` / `0xc2579c` contain ambiguous layout constants.
