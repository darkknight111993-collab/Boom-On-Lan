# Task 28: 1P & 2P Keyboard Mapping + Login Screen 1P/2P Mode Parity

## Goal
Align the Godot 4 client's **1P and 2P keyboard mapping** (`CGameOption::MapKey` + `CGameStage` / `CGamePlayMap` input pipeline) and **Login screen 1P/2P mode UI & handoff** (`CLoginStage`) with the exact behavior of `ca_unpacked.exe.i64`, eliminating current L/R modifier collisions, wrong movement/item keys, and Login coordinate/keyboard-navigation discrepancies.

> Note: Existing `task-03-bomber-class-hierarchy.md` is already Verified; this task uses sequential ID `task-28` to avoid overlap.

## Original Addresses & Classes in Scope

### 1. Fixed 1P / 2P Key Mapping Engine (`CGameOption`, singleton `dword_E60928`)
- `0x8DCD96` (`CGameOption::MapKey`, inferred): Maps `(vk, lParam_scancode_ext, forced_mode, is_tutorial)` -> `(player_idx [0|1], action_id [0..21], is_held)`.
  - Reads local player count `1` (1P) or `2` (2P) from `sub_99AEE3(dword_E60880)` when `forced_mode == -1`.
  - Explicitly rejects `VK_NUMPAD2` (`98`), `VK_NUMPAD4` (`100`), `VK_NUMPAD6` (`102`), `VK_NUMPAD8` (`104`) (`0x8dcddf`).
  - Uses hardware scan codes (`BYTE2(lParam)`) + extended-key bit (`lParam & 0x1000000`) to distinguish Left vs Right `Shift` (`0x2A` vs `0x36`), Left vs Right `Ctrl` (`0x1D` ext=0 vs ext=1), Left vs Right `Alt` (`0x38` ext=0 vs ext=1), and layout-independent `R/D/F/V/G/Z//`.
  - Confirmed via `0x8DE633` (`CGameOption::Save`): **no custom key rebinding** exists in Boom Online VN; bindings are fixed.
- `0x8DD392` (`CGameOption::MapKeyDown`, inferred): Calls `0x8DCD96` and detects per-player double-tap on directions `0..3` within `this[862]` ms (`action_id += 17` -> `17..20`).
- `0x8DDE9D` / `0x8DDF4B` (`CGameOption::IsItemSelectorKeyHeld`, inferred): Polls held state of `action_id == 6` (`Alt` in 1P; `L-Alt`/`Z` for P1 and `R-Alt`/`/` for P2 in 2P) used by `CGOItemBox` (`0x5B8B58`) and `CGamePlayMap` (`0x6E5E05`).

### 2. Match Input Dispatch (`CGameStage` & `CGamePlayMap`)
- `0x7120F6` (`CGameStage::OnWindowMessage`): Handles `WM_KEYDOWN`/`WM_KEYUP`/`WM_SYSKEYDOWN`/`WM_SYSKEYUP` + global function keys (`F2` usernames, `F3` BGM, `F5`, `F6` SFX, `F12`, `Enter`, `ESC`).
- `0x70DA84` (`CGameStage::OnKeyEvent`): Calls `0x8DD392` (down) / `0x8DCD96` (up) -> `0x708CC8`, plus chat auto-focus on unhandled alphanumerics (`0x67D75C`).
- `0x708CC8` (`CGameStage::DispatchPlayerAction`) & `0x6E5E05` (`CGamePlayMap::OnKeyAction`):
  - `0..3` (and `17..20` double-tap): Move `Left (0)`, `Up (1)`, `Right (2)`, `Down (3)` (or move `CGOItemBox` cursor when open).
  - `4`: Place Bomb (or confirm `CGOItemBox`).
  - `5`: Use Active / Quick Item (`CGOItemBox` active slot; ignored if `vk == 229` IME).
  - `6`: Open / Hold `CGOItemBox` selector (`0x5B8997`).
  - `7..12`: Quick Personal Item Slots `0..5` (UI slots `1..6`; blocked while hold-key `0x8DDF4B` is held).
  - `13..16`: Keys `7..9`, `0`.
  - `21`: `ESC`.
- `0x58268E` (`CGOBeginnerGuide`): Key guide sprites `Game/UserBomb` `(101,152)`, `Game/UserCtrl` `(123,151)` / `Game/UserCtrl2P` `(83,151)`, `Game/UserGuide` `(102,252)` / `Game/UserGuide2P` `(83,151)`.

### 3. Login Screen 1P / 2P Mode (`CLoginStage`, RTTI `0xE474A4`)
- `0x85412F` (`Init`): Loads `LoginStage/LO_LogTable00`, `LoginStage/LO_LogTable01`, optional `Dlg_2PGuide`, defaults to 1P (`sub_85183F(this, 0)`).
- `0x851FBD` (`InitControls`): Creates `SingleMode` (`LO_Bt1P`, ID `6004`), `DualMode` (`LO_Bt2P`, ID `6005`), bottom buttons `BtFindPW` `(187,558)`, `BtNewId` `(296,558)`, `BtOk` `(405,558)`, `BtExit` `(514,558)`, and 4 edit boxes (`6000..6003`, `84×12`).
- `0x850DEA` (`UpdateLayout`) & `0x84F9AE` (`OnRender`):
  - **1P (`this[135] == 0`)**: `LO_LogTable00` `(188,411)`, `LO_Bt1P` `(194,435)` disabled, `LO_Bt2P` `(529,435)` enabled, `user_id`/`password` `(408,466)`/`(408,491)`.
  - **2P (`this[135] == 1`)**: `LO_LogTable01` `(142,411)`, `LO_Bt1P` `(149,435)` enabled, `LO_Bt2P` `(574,435)` disabled, P1 `(363,466)`/`(363,491)`, P2 `(456,466)`/`(456,491)`, optional `Dlg_2PGuide` `(169,91)`.
- `0x85183F` (`Set2PMode`) & `0x852AC9` (`OnCommand`): `6004` -> 1P, `6005` -> 2P.
- `0x85160D` (`OnLogin`): Calls `sub_99ABC2(dword_E60880, 2)` in 2P or `sub_99ABC2(dword_E60880, 1)` in 1P — directly driving `sub_8DCD96`'s 1P/2P keymap switch.
- `0x8517E0` (`OnKeyDown`) & `0x84FB0E` (`CanSubmit`): `Enter` (`13`) submits when valid; `Up` (`38`) / `Down` (`40`) cycles focus between edit fields.

## Expected Spec File
- `docs/migration/specs/input_keymap_1p_2p.md` (written by `/analyst` before `/porter` touches code)

## Files Allowed to Edit (during `/porter` + `/godot-adapter`)
- `Client/scripts/input/c_key_mapper.gd` (new: pure `RefCounted` 1P/2P key mapper matching `0x8DCD96`/`0x8DD392`/`0x8DDF4B`, using `InputEventKey.location` & `physical_keycode` for L/R Shift/Ctrl/Alt & layout-independent `R/D/F/V/G/Z//`)
- `Client/scripts/objects/cgo_bomber.gd` (add `local_player_index`, `set_local_player(local_idx, is_2p_mode)` loading `Game/SelfIndicator` / `SelfIndicator00` / `SelfIndicator01` + `StartIndicator` / `StartIndicator1P_*` / `StartIndicator2P_*`, offset `(0, -62)` standing / `(0, -87)` mounted, toggled by `F3`)
- `Client/scripts/map_view.gd` (replace ad-hoc key checks in `_physics_process` & `_unhandled_key_input` with `CKeyMapper` + shared `_get_local_player(player_idx)`, wire `set_local_player()` on spawn, fix L/R Shift/Ctrl collision, fix P2 `End`/`Delete` slot shadowing, wire `action 6` item box selector & `F2`/`F3`/`F6`)
- `Client/data/screens/login.json` (align exact `CLoginStage` coordinates from `0x851FBD`/`0x850DEA`/`0x84F9AE`)
- `Client/scripts/screen.gd` (align `_set_login_2p()` coordinates + `Enter`/`Up`/`Down` keyboard navigation from `0x8517E0` + ensure `Session.is_2p` mirrors `sub_99ABC2(1|2)`)
- `Client/tools/test_input_keymap_1p_2p.gd` (new headless unit test covering all 1P & 2P bindings, L/R modifier separation, Numpad rejection, double-tap, `SelfIndicator`/`StartIndicator` selection & offsets, and Login 1P/2P state handoff)

## Acceptance Criteria
1. **1P Mode (`Session.is_2p == false`)**:
   - Movement: Arrow keys (`Left/Up/Right/Down`) only; Numpad 2/4/6/8 rejected.
   - Bomb: `Space`. Quick Item: `Left Ctrl` or `Right Ctrl`. Item Box Selector: `Left Alt` or `Right Alt`. Personal Slots 1..6: `1..6`.
2. **2P Mode (`Session.is_2p == true`)**:
   - **P1**: Move `R` (Up), `D` (Left), `F` or `V` (Down), `G` (Right); Bomb `Left Shift` ONLY; Quick Item `Left Ctrl` ONLY; Item Box Selector `Left Alt` or `Z`; Personal Slots 1..6: `1..6`.
   - **P2**: Move Arrow keys; Bomb `Right Shift` ONLY; Quick Item `Right Ctrl` ONLY; Item Box Selector `Right Alt` or `/`; Personal Slots 1..6: `Insert` (1), `Home` (2), `PageUp` (3), `Delete` (4), `End` (5), `PageDown` (6).
   - Zero cross-player bleed: `L-Shift` never triggers P2, `R-Shift` never triggers P1, `L-Ctrl` never triggers P2, `R-Ctrl` never triggers P1, `End`/`Delete` never trigger P2 quick item instead of slots 5/4.
3. **Global Function Keys**: `F2` toggles player names, `F3` toggles BGM, `F6` toggles SFX (`0x7120F6`).
4. **Login Screen Parity**: `LO_LogTable00`/`01`, `LO_Bt1P`/`2P`, edit boxes, and bottom buttons match `0x851FBD`/`0x850DEA`/`0x84F9AE`, `Enter` submits and `Up/Down` cycles focus (`0x8517E0`), and selecting 1P/2P on Login directly switches `CKeyMapper` mode in matches.
5. Headless tests pass with 0 regressions (`test_input_keymap_1p_2p.gd` + full suite) and `--write-movie` verifies Login 1P & 2P screen layouts.

## Golden Test Cases Needed (`docs/migration/golden/input_keymap_1p_2p.md`)
- Confirm in the original VN client whether 1P mode rejects `WASD` (opens chat instead) and whether 2P mode uses `R/D/F(V)/G` + `L-Shift`/`L-Ctrl`/`L-Alt(Z)` for P1 and `Arrows` + `R-Shift`/`R-Ctrl`/`R-Alt(/)` + `Ins/Home/PgUp/Del/End/PgDn` for P2.
- Confirm double-tap threshold (`this[862]` ms in `0x8DD392`) and whether any special mode (e.g. Kart/SuperFighter) uses `action 17..20`.
