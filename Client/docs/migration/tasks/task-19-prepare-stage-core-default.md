# Task 19: Waiting Room Core (`CPrepareStage`) & Default/PvP Strategy (`CPrepareStrategyDefault`)

## Goal
Refactor the waiting room out of generic `screen.gd` into `CPrepareStage` + `CPrepareStrategy` architecture matching `ca_unpacked.exe.i64`, and complete the Default/PvP waiting room (Classic, Bula, Hedgehog, Survival, Captain, Timebomb, Clover, Team-4, Ladder/Guild/Square backgrounds) plus `CMapSelectDialog` and `CModifyRoomInfoDlg` using existing sprites in `Client/Assets/fx/Prepare/` (READ-ONLY).

## Expected Spec
- `docs/migration/specs/prepare_stage_core.md` (+ mirror `Client/docs/migration/specs/prepare_stage_core.md`) — to be authored by `/analyst` before `/porter`.

## Scope (IDA Addresses in `AnalizeVNClient/ca_unpacked.exe.i64`)
- **Stage & Strategy Factory:**
  - `0x6C0E47` (`CPrepareStage::CreateStrategy` -> `this[15139]`)
  - `0x6CA170` (`CPrepareStage::InitUI`: `PRE_Img` 27 frames, `PRE_Ability` 43 frames, `PRE_SelTeam-Basic00..07`, `PRE_SelTeam-4_00..03`, `PRE_SelTeamClover_00..01`, `PRE_Bt_CheckBox`, `PRE_Bt_Selectmap`, `S_Selrandom`)
  - `0x6C36C7` (`CPrepareStage::UpdateHostAndSlotButtons`: Host `PRE_Bt_Start` ↔ Guest `PRE_Bt_Ready`, slot `PRE_Bt_Slot-Open` ↔ `PRE_Bt_Slot-Close`)
  - `0x6C3C22` (`CPrepareStage::ResolveBackground`: `CAStage_1`, `CAStageLadder_1`, `CAStageSquare_1`, `CAStageMonster_1`, `RPG/CAStagePrepare`)
  - `0x6829F9` (`ChatFilterWhole` `PRE_Tab-L` / `ChatFilterGuild` `PRE_Tab-R`), `0xC0193F` (`PRE_NewMapTooltip*`)
- **Default Strategy:**
  - `0x6D43FC` / `0x6D54B8` (`CPrepareStrategyDefault`, RTTI `0xe3de18`, vtable `0xc53ccc`)
- **Sub-Dialogs:**
  - `0x648692` (`CMapSelectDialog`, RTTI `0xe33f44`): `Dlg_PRE-SelMap_Renew`, `Dlg_PRE-SelMapBt_ListAll`, `Dlg_PRE-SelMapBt_ListAvailable`, `Dlg_PRE-SelMapBar_Renew`, `Dlg_PRE-OverMapBar_Renew`, `Dlg_PRE-Icon_BookMark_Renew`
  - `0x62FB2A` (`CModifyRoomInfoDlg`, RTTI `0xe336e0`): `Dlg_PRE-RoominfoRenew`, `Roominfo_Gametype_bt01`, `Roominfo_Gametype_bt02`, `Roominfo_Gametype_Over`, `Roominfo_Normal_bt01`, `Dlg_PRE-Roominfo_Ladder`, `Dlg_PRE-Roominfo_Mission`

## Files Allowed to Edit (during `/porter`)
- `Client/scripts/prepare/c_prepare_strategy.gd` (new base + factory `create_for_mode()`)
- `Client/scripts/prepare/c_prepare_strategy_default.gd` (new)
- `Client/scripts/prepare_stage.gd` (new, attached to `Client/scenes/prepare.tscn` or delegated cleanly from `screen.gd`)
- `Client/scenes/prepare.tscn`
- `Client/data/screens/prepare.json`
- `Client/data/dialogs.json` (`select_map`, `room_info` sections only)
- `Client/scripts/dialog_manager.gd` (`select_map`, `room_info` handlers only)
- `Client/scripts/screen.gd` (remove duplicated prepare-only logic once delegated)
- `Client/scripts/session.gd` (room slot open/close/ready/host state helpers)
- `Client/tools/test_prepare_stage_core.gd` (new headless test `TV-PR1..TV-PR6`)

## Acceptance Criteria
1. **TV-PR1 (Factory):** `CPrepareStrategy.create_for_mode(component_id, is_bonus)` maps all IDs per `0x6C0E47` (`14/19`, `15`, `16`, `17`, `18/21/25`, `32`, BonusMap, Default).
2. **TV-PR2 (Background):** `resolve_background()` returns `CAStage_1` / `CAStageMonster_1` / `CAStageLadder_1` / `CAStageSquare_1` / `RPG/CAStagePrepare` per `0x6C3C22`.
3. **TV-PR3 (Host/Guest & Slots):** Host shows `PRE_Bt_Start` and can toggle empty slots between `PRE_Bt_Slot-Open` and `PRE_Bt_Slot-Close`; Guest shows `PRE_Bt_Ready` and cannot toggle slots (`0x6C36C7`).
4. **TV-PR4 (Character Ability & Team Buttons):** `PRE_Ability` reflects active character stats from `CBomberAttr`; team picker swaps between 8-team (`Basic00..07`), 4-team (`4_00..03`), and 2-team Clover (`Clover_00..01`).
5. **TV-PR5 (Dialogs):** `select_map` uses `Dlg_PRE-SelMapBt_ListAll`/`ListAvailable` + `Dlg_PRE-SelMapBar_Renew`/`OverMapBar_Renew` + bookmark toggle; `room_info` allows host to change room title, password, and mode/team arrangement (`Roominfo_Gametype_bt01/02`, `Roominfo_Normal_bt01`).
6. **TV-PR6 (Visual & Regression):** Headless `test_prepare_stage_core.gd` + `--write-movie` screenshot check pass with 0 regressions.

## Golden Cases Needed
- Optional screenshot of original VN waiting room (Default PvP) showing `PRE_Ability` position and `PRE_Img` badge frames.
