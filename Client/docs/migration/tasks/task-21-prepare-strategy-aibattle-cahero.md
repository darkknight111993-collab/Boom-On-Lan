# Task 21: Waiting Room — AI Battle & AI Battle Season 2 / CAHero (`CPrepareStrategyAIBattle`, `CPrepareStrategyCAHero`)

## Goal
Implement the AI Battle (`ComponentID = 16`) and AI Battle Season 2 / CAHero (`ComponentID = 32`) waiting room strategies, utilizing the 35 `AIBattle_*`, `AIBattleSeason2_*`, `AlBattle_*`, and `PRE_Bt_Slot-AlBattle_Open` sprite folders in `Client/Assets/fx/Prepare/` (READ-ONLY).

## Prerequisite
- Task 19 (`CPrepareStage` + `CPrepareStrategy` base).

## Expected Spec
- `docs/migration/specs/prepare_strategy_ai_battle.md` (+ mirror `Client/docs/migration/specs/prepare_strategy_ai_battle.md`) — to be authored by `/analyst`.

## Scope (IDA Addresses in `AnalizeVNClient/ca_unpacked.exe.i64`)
- `0x6D2C1D` / `0x6D2AF4` / `0x6D5552` (`CPrepareStrategyAIBattle`, RTTI `0xe3dd28`, vtable `0xc53b8c`)
- `0x4220F1` / `0x421E27` / `0x6D56D9` (`CPrepareStrategyCAHero`, RTTI `0xe22760`, vtable `0xc125a4`)
- `0xE33FE0` (`CMapSelectAIBattleStrategy`)
- `0xC012B0` & xrefs to `AIBattle_Lev_Flag` (`0xc12568`), `PRE_Bt_Slot-AlBattle_Open` (`0xc53c0c`), `AlBattle_Lev_Bt-Up`/`Down`, `AlBattle_DlgSelecChar_L`/`R`, `AIBattle_SelChara00..03`, `AIBattle_HidChara02..03`, `AIBattleSeason2_*` (`Count`, `Gage`, `SelectOver`, `DlgSelecChar_L/R`, `SelChara_Boy01..04`, `SelChara_Girl01..04`, `HidChara_Boy01..04`, `HidChara_Girl01..04`).

## Files Allowed to Edit (during `/porter`)
- `Client/scripts/prepare/c_prepare_strategy_ai_battle.gd` (new)
- `Client/scripts/prepare/c_prepare_strategy_ca_hero.gd` (new)
- `Client/scripts/prepare/c_prepare_strategy.gd` (register `16` and `32` in factory)
- `Client/tools/test_prepare_ai_battle.gd` (new headless test `TV-PAI1..TV-PAI4`)

## Acceptance Criteria
1. **TV-PAI1:** `ComponentID = 16` loads `CPrepareStrategyAIBattle` with AI slot toggle (`PRE_Bt_Slot-AlBattle_Open`), AI difficulty up/down (`AlBattle_Lev_Bt-Up`/`Down`), and AI character selector (`AlBattle_DlgSelecChar_L`/`R`, `AIBattle_SelChara00..03`).
2. **TV-PAI2:** `ComponentID = 32` loads `CPrepareStrategyCAHero` with Season 2 widgets (`AIBattleSeason2_DlgSelecChar_L/R`, `Boy01..04`/`Girl01..04`, `AIBattleSeason2_Gage`, `AIBattleSeason2_Count`, `AIBattle_Lev_Flag`).
3. **TV-PAI3:** AI difficulty & selected AI roster persist into `Session` room slots for match start.
4. **TV-PAI4:** Headless `test_prepare_ai_battle.gd` passes with 0 regressions.

## Golden Cases Needed
- Optional screenshot of AI Battle / Season 2 waiting room for panel layout verification.

## Known UNKNOWNs (Server-Side Data Not in Static Client Assets)
- **Resolved from VNG Boom Online docs + `Assets/fx/Character/N*` portraits:** All 12 selectable AI NPCs (`20..23`: **Yêu Quái, Khỉ Đột, Tê Tê, Hồn Ma**; `28..31`: **Kelly, Pinky, Jean, Ruby**; `32..35`: **Yugi, June, Hippy, Leo**), **Mèo Ú** (`27` `N08`), **Tò Mò** (`36` `N17` / `39` `C15_NPC`), **Ông Già Noel** (`37` `N18`), and per-star starting item types (★4 Kim, ★5 Kim+Khiên, ★6 Kim+Khiên+Lò xo).
- **Remaining narrow `UNKNOWN`s:** VN names for 4 minor event/boss NPCs (`24..26` `N05..N07`, `38` `N19`) and exact historical VN `AIBattleSay_*` sentences (server-pushed `FxMessageTable` `0x8F13E6` / `stringtable.ini` `0x8B26FB`).
