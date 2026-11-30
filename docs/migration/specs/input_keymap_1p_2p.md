# Input Key Mapping (1P / 2P), Login 1P/2P Mode & Local Player Indicators

## Behavior summary
1. **Login 1P / 2P Mode (`CLoginStage` -> `CUserMan`)**:
   - The Login screen (`CLoginStage`, RTTI `0xE474A4`) provides two mode tabs (`LO_Bt1P` ID `6004`, `LO_Bt2P` ID `6005`) defaulting to 1P (`0x85412F` -> `0x85183F(0)`).
   - Submitting login (`0x85160D`) stores `local_player_count = 1` (1P) or `2` (2P) in the account singleton `dword_E60880` (`sub_99ABC2`).
   - Keyboard navigation on Login (`0x8517E0`): `Enter` (`13`) submits if `CanSubmit()` (`0x84FB0E`) passes; `Up` (`38`) / `Down` (`40`) cycles focus between edit fields.
2. **Fixed 1P / 2P Keyboard Mapping (`CConfig::MapKey` `0x8DCD96` + `MapKeyDown` `0x8DD392`)**:
   - Boom Online VN has **no custom key rebinding** (`CConfig::Save` `0x8DE633` persists audio/UI flags only).
   - `0x8DCD96` reads `local_player_count` (`1` vs `2`) from `sub_99AEE3(dword_E60880)` and maps `(vk, scan_code, extended_bit)` -> `(player_idx [0|1], action_id [0..21])`.
   - `VK_NUMPAD2/4/6/8` (`98, 100, 102, 104`) are explicitly rejected (`0x8dcddf`).
   - Hardware scan codes + extended bit strictly separate Left vs Right `Shift` (`0x2A` vs `0x36`), Left vs Right `Ctrl` (`0x1D` ext=0 vs 1), and Left vs Right `Alt` (`0x38` ext=0 vs 1), eliminating cross-player input bleed in 2P mode.
   - `0x8DD392` detects per-player double-tap on directions `0..3` within `6` ticks (`180 ms` at 30 ms/tick, `CConfig + 3448` @ `0x8e0cb5`) and emits `action_id + 17` (`17..20`).
   - `CGameStage::OnWindowMessage` (`0x7120F6`) handles global function keys: `F2` (`ShowId`), `F3` (`SelfIndicator`), `F6` (`ShowChatBalloon`), `Enter` (chat / ItemBox confirm), `ESC` (close ItemBox / exit prompt).
3. **Shared Player Manager & 1P/2P Indicators (`CGamePlayMap` + `CGOBomber`)**:
   - **Shared manager**: `CGamePlayMap` maps `local_player_idx` (`0` = P1, `1` = P2) -> room slot (`sub_8E9A6B(dword_E60884, local_idx)`) -> `CGOGameBomber*` (`sub_6E5C77` -> `sub_6E5C2B`). All gameplay actions dispatch uniformly through `CGamePlayMap::OnKeyAction` (`0x6E5E05`) onto the resolved bomber—no duplicated 1P/2P gameplay logic.
   - **Local player indicators owned by `CGOBomber`** (`sub_597F30` `SetLocalPlayer`):
     - Each `CGOBomber` stores `m_nLocalPlayerIndex` (`this + 394`: `-1` for remote/AI, `0` for P1, `1` for P2), an animated `SelfIndicator` (`this + 658`), and a `StartIndicator` (`this[656]` team-tinted + `this[657]` static label).
     - **1P mode**: `Game/SelfIndicator` (arrow following player) + `Game/StartIndicator` (team-tinted start marker).
     - **2P mode**: P1 gets `Game/SelfIndicator00` (arrow + `1P`) + `Game/StartIndicator1P_LayerAdjust` (team-tinted) & `Game/StartIndicator1P_LayerStatic`; P2 gets `Game/SelfIndicator01` (arrow + `2P`) + `Game/StartIndicator2P_LayerAdjust` (team-tinted) & `Game/StartIndicator2P_LayerStatic`.
     - **Visibility & Mutual Exclusion with Player Name (`0x5A700B` @ `0x5a7405..0x5a7540`):**
       - At `0x5a7405`, `CGOBomber::Render` **hides `this[1568]` (player ID/name label)** first.
       - **Branch 1 (`m_nLocalPlayerIndex >= 0` AND `CConfig::SelfIndicator != 0`, `0x5a7421`):** Draws `StartIndicator` during start countdown and `SelfIndicator` continuously after match start. **Does NOT draw `this[1568]` (player name text) on the local player!**
       - **Branch 2 (`else if sub_5999F5(this) || CConfig::ShowId != 0`, `0x5a74eb`):** Only for **remote/AI players** (or local player when `SelfIndicator` is toggled OFF via `F3`), shows `this[1568]` (player ID/name) when `ShowId` (`F2`) is ON and the bomber is not hidden by `Hollow` (`sub_5995F6`, except teammates).

---

## Class / state

| Original class (inferred / RTTI) | Key fields & methods (addresses) | Target Godot class / file |
| :--- | :--- | :--- |
| `CConfig` (`.?AVCConfig@@`, singleton `dword_E60928`) | `this[24]` (`+96`): `SelfIndicator` (default `1`, `0x8dfcbb`, getter `0x8DE23E`); `this[27]` (`+108`): `ShowId` (default `1`, `0x8dfcc4`, getter `0x8DE246`); `this[33]` (`+132`): `ShowChatBalloon` (default `1`, `0x8dfcff`, getter `0x8DE256`); `this[856..861]`: per-player `[0..1]` last action/tick/lParam; `this[862]` (`+3448`): double-tap threshold = `6` ticks (`0x8e0cb5`). Methods: `0x8E0A66` (ctor), `0x8DFC79` (Load), `0x8DE633` (Save), `0x8DCD96` (`MapKey`), `0x8DD392` (`MapKeyDown`), `0x8DDE9D`/`0x8DDF4B` (`IsItemSelectorKeyHeld`). | `Client/scripts/input/c_key_mapper.gd` (`class_name CKeyMapper extends RefCounted`) + `Session` flags (`show_self_indicator`, `show_player_names`, `show_chat_balloon`) |
| `CGameStage` (`.?AVCGameStage@@`, `dword_E60924`) | `this + 19124`: cached `local_player_count` (`0x70cf75`); `this[5407]`: `CGamePlayMap*` (`0x6FFFDB`). Methods: `0x7120F6` (`OnWindowMessage`), `0x70DA84` (`OnKeyEvent`), `0x708CC8` (`DispatchPlayerAction`). | `Client/scripts/map_view.gd` |
| `CGamePlayMap` (`.?AVCGamePlayMap@@`) | `this[6]`: bomber array (`0x6E5C2B`); `0x6E5C77` (`GetLocalBomber(local_idx)` via `0x8E9A6B`); `0x6E5D7D` (`CanControlLocalBomber`); `0x6E5E05` (`OnKeyAction(vk, action_id, repeat, player_idx, is_replay)`). | `Client/scripts/map_view.gd` (`_get_local_player(player_idx)`) |
| `CGOBomber` (`.?AVCGOBomber@@`) | `this + 394` (`+0x628`): `m_nLocalPlayerIndex` (`-1`, `0`, `1`); `this[655]` (`+0xA3C`): `CGOItemBox*`; `this[656]` (`+0xA40`): `StartIndicator` adjust sprite (team-tinted); `this[657]` (`+0xA44`): `StartIndicator` static sprite (`1P`/`2P`); `this + 658` (`+0xA48`): `SelfIndicator` animated `CGameObject`. Methods: `0x597F30` (`SetLocalPlayer`), `0x59EA9D` (`SyncAttachmentsPos`), `0x5A700B` (`Render`), `0x595E9D` (`RenderStartIndicator`), `0x594E58` (`RenderSelfIndicator`). | `Client/scripts/objects/cgo_bomber.gd` (`local_player_index`, `set_local_player()`, `_self_indicator_node`, `_start_indicator_adjust`, `_start_indicator_static`) |
| `CLoginStage` (`.?AVCLoginStage@@`, RTTI `0xE474A4`) | `this[135]` (`+540`): `m_bIs2P` (`0` or `1`); `this[136]` (`+544`): `LO_LogTable00`; `this[137]` (`+548`): `LO_LogTable01`; `this[2016]` (`+8064`): `Dlg_2PGuide`. Methods: `0x85412F` (`Init`), `0x851FBD` (`InitControls`), `0x850DEA` (`UpdateLayout`), `0x84F9AE` (`OnRender`), `0x85183F` (`Set2PMode`), `0x852AC9` (`OnCommand`), `0x85160D` (`OnLogin` -> `0x99ABC2`), `0x8517E0` (`OnKeyDown`), `0x84FB0E` (`CanSubmit`). | `Client/data/screens/login.json` + `Client/scripts/screen.gd` |
| `CGOBeginnerGuide` (`.?AVCGOBeginnerGuide@@`) | `0x58268E` (ctor): `case 0` `Game/UserBomb` `(101,152)`; `case 1` `Game/UserCtrl` `(123,151)` (1P) / `Game/UserCtrl2P` `(83,151)` (2P); `case 2` `Game/UserGuide` `(102,252)` (1P) / `Game/UserGuide2P` `(83,151)` (2P). | Optional HUD overlay in `Client/scripts/map_view.gd` |

---

## Formulas and constants

### 1. Action ID Enum (`0x8DCD96`, `0x8DD392`, `0x6E5E05`)
| Action ID | Meaning | Evidence |
| :--- | :--- | :--- |
| `0` | Move Left (`x - 1`) | `0x5B7676` (`0x5b76b1`), `0x6E5E05` |
| `1` | Move Up (`y - 1`) | `0x5B7676` (`0x5b76a2`), `0x6E5E05` |
| `2` | Move Right (`x + 1`) | `0x5B7676` (`0x5b7699`), `0x6E5E05` |
| `3` | Move Down (`y + 1`) | `0x5B7676` (`0x5b7690`), `0x6E5E05` |
| `4` | Place Bomb (or confirm `CGOItemBox` if open) | `0x6E5E05` (`0x6e5ef5..0x6e5f27`) |
| `5` | Use Active / Quick Item (or confirm `CGOItemBox`; ignored if `vk == 229` IME) | `0x6E5E05` (`0x6e5f36..0x6e5f99`) |
| `6` | Open / Hold `CGOItemBox` Selector (`sub_5B8997`) | `0x6E5E05` (`0x6e5fac`), `0x8DDF4B`, `0x5B8B58` |
| `7..12` | Personal Item Slots `0..5` (UI slots `1..6`, calls `sub_5B8A4E(box, action - 7)` if selector key NOT held) | `0x6E5E05` (`0x6e5fc0..0x6e5fd0`) |
| `13..16` | Number keys `'7'..'9'`, `'0'` (no-op in `CGamePlayMap`, consumed) | `0x8DCD96`, `0x6E5E05` |
| `17..20` | Double-tap direction `0..3` (`action + 17` when `tick - last_tick < 6` ticks = `180 ms`, non-repeat keydown) | `0x8DD392` (`0x8dd401..0x8dd42c`), `0x8E0A66` (`0x8e0cb5`) |
| `21` | `ESC` (`VK_ESCAPE = 27`, `player = 0`) | `0x8DCD96` (`0x8dce4e`) |

### 2. Complete Key Binding Table (`0x8DCD96`, normal match `a7 == 0`)

**Rejected in all modes (`0x8dcddf`)**: `VK_NUMPAD2` (`98`), `VK_NUMPAD4` (`100`), `VK_NUMPAD6` (`102`), `VK_NUMPAD8` (`104`).

#### 1P Mode (`local_player_count == 1`) — all actions target `player_idx = 0`:
| Action | Windows VK / Scan Code (`0x8DCD96`) | Godot `InputEventKey` match |
| :--- | :--- | :--- |
| Left (`0`) | `VK_LEFT` (`37`) / scan `75` | `KEY_LEFT` |
| Up (`1`) | `VK_UP` (`38`) / scan `72` | `KEY_UP` |
| Right (`2`) | `VK_RIGHT` (`39`) / scan `77` | `KEY_RIGHT` |
| Down (`3`) | `VK_DOWN` (`40`) / scan `80` | `KEY_DOWN` |
| Place Bomb (`4`) | `VK_SPACE` (`32`) / scan `57` | `KEY_SPACE` |
| Use Quick Item (`5`) | scan `0x1D` (`29`, Left OR Right Ctrl) | `KEY_CTRL` (any location) |
| Item Box Selector (`6`) | scan `0x38` (`56`, Left OR Right Alt); held poll `VK_MENU` (`18`) (`0x8ddf63`) | `KEY_ALT` (any location) |
| Personal Slots 1..6 (`7..12`) | `'1'..'6'` (`0x31..0x36`) / scan `2..7` | `KEY_1..KEY_6` |
| Keys 7..9, 0 (`13..16`) | `'7'..'9'` (`0x37..0x39`), `'0'` (`0x30`) / scan `8..11` | `KEY_7..KEY_9`, `KEY_0` |
| ESC (`21`) | `VK_ESCAPE` (`27`) | `KEY_ESCAPE` |

*(Note: When `a7 == 1` minigame/tutorial popup is active, `VK_RETURN` (`13`) and `VK_SHIFT` (`16`) also map to `action 4`, Ctrl maps to `action 4`, and Alt maps to `action 4`.)*

#### 2P Mode (`local_player_count == 2`):
| Action | Player 1 (`player_idx = 0`) — Original (`0x8DCD96`) | Player 1 — Godot | Player 2 (`player_idx = 1`) — Original (`0x8DCD96`) | Player 2 — Godot |
| :--- | :--- | :--- | :--- | :--- |
| Left (`0`) | scan `0x20` (`32`, `'D'`) | `physical_keycode == KEY_D` | `VK_LEFT` (`37`) / scan `75` | `KEY_LEFT` |
| Up (`1`) | scan `0x13` (`19`, `'R'`) | `physical_keycode == KEY_R` | `VK_UP` (`38`) / scan `72` | `KEY_UP` |
| Right (`2`) | scan `0x22` (`34`, `'G'`) | `physical_keycode == KEY_G` | `VK_RIGHT` (`39`) / scan `77` | `KEY_RIGHT` |
| Down (`3`) | scan `0x21` (`33`, `'F'`) OR scan `0x2F` (`47`, `'V'`) | `physical_keycode in [KEY_F, KEY_V]` | `VK_DOWN` (`40`) / scan `80` | `KEY_DOWN` |
| Place Bomb (`4`) | scan `0x2A` (`42`, **Left Shift**) | `KEY_SHIFT` + `KEY_LOCATION_LEFT` | scan `0x36` (`54`, **Right Shift**) | `KEY_SHIFT` + `KEY_LOCATION_RIGHT` |
| Use Quick Item (`5`) | scan `0x1D` (`29`) & `ext == 0` (**Left Ctrl**) | `KEY_CTRL` + `KEY_LOCATION_LEFT` | scan `0x1D` (`29`) & `ext != 0` (**Right Ctrl**) | `KEY_CTRL` + `KEY_LOCATION_RIGHT` |
| Item Box Selector (`6`) | scan `0x38` (`56`) & `ext == 0` (**Left Alt**) OR in-game scan `0x2C` (`44`, **`Z`**) (`0x8dd0b3`, `0x8ddfc6`) | `KEY_ALT` (`LEFT`) or `physical_keycode == KEY_Z` | scan `0x38` (`56`) & `ext != 0` (**Right Alt**) OR in-game scan `0x35` (`53`, **`/`**) (`0x8dd12b`, `0x8ddf9e`) | `KEY_ALT` (`RIGHT`) or `physical_keycode == KEY_SLASH` |
| Slot 1 (`7`) | `'1'` (`0x31`) / scan `2` | `KEY_1` | `VK_INSERT` (`45`) | `KEY_INSERT` |
| Slot 2 (`8`) | `'2'` (`0x32`) / scan `3` | `KEY_2` | `VK_HOME` (`36`) | `KEY_HOME` |
| Slot 3 (`9`) | `'3'` (`0x33`) / scan `4` | `KEY_3` | `VK_PRIOR` (`33`) | `KEY_PAGEUP` |
| Slot 4 (`10`) | `'4'` (`0x34`) / scan `5` | `KEY_4` | `VK_DELETE` (`46`) | `KEY_DELETE` |
| Slot 5 (`11`) | `'5'` (`0x35`) / scan `6` | `KEY_5` | `VK_END` (`35`) | `KEY_END` |
| Slot 6 (`12`) | `'6'` (`0x36`) / scan `7` | `KEY_6` | `VK_NEXT` (`34`) | `KEY_PAGEDOWN` |

### 3. Global Function Keys (`CGameStage::OnWindowMessage` `0x7120F6`)
| Key | VK | Effect |
| :--- | :--- | :--- |
| `F2` | `0x71` (`113`) | Toggle `CConfig::ShowId` (`0x8DE246` / `0x8DD75A`) + chat notice `TurnOnUserName`/`TurnOffUserName` |
| `F3` | `0x72` (`114`) | Toggle `CConfig::SelfIndicator` (`0x8DE23E` / `0x8DD74E`) — toggles local player `SelfIndicator` / `StartIndicator` |
| `F5` | `0x74` (`116`) | Consumed in `CGameStage` (`0x7123c1`); Start/Ready in `CPrepareStage` (`0x6CCC2E` -> `0x6CBDEF`) |
| `F6` | `0x75` (`117`) | Toggle `CConfig::ShowChatBalloon` (`0x8DE256` / `0x8DD772`) |
| `Enter` | `0x0D` (`13`) | If any local player's `CGOItemBox` popup is open -> confirm (`0x5B87B1`), else pass to chat (`0x680BBB`) |
| `ESC` | `0x1B` (`27`) | On key up: close any open `CGOItemBox` (`0x5B763E`), then forward to `0x70DA84` |

### 4. Local Player Indicator Positions & Sprites (`0x597F30`, `0x59EA9D`, `0x595E9D`, `0x5A700B`)
- **Sprite rendering rule (`sub_A26F80` / `CRenderD3D9`, applies to BOTH indicators):**
  - `Sprite2D.centered = false` (top-left drawing), **`draw_pos = anchor_pos - frame.offset`**.
  - Ignoring `frame.offset` or setting `centered = true` causes both vertical/horizontal misalignment (arrow covers the player's face/torso and shifts 2P `"1P"`/`"2P"` label off-center) and removes the built-in bounce encoded in `frame.offset.y`.
- **`SelfIndicator` (`this + 658`)**:
  - 1P: `Game/SelfIndicator` (9 frames, `size = 15×21`, `offset = [7, 36..34]`)
  - 2P P1: `Game/SelfIndicator00` (9 frames, arrow + `1P`)
  - 2P P2: `Game/SelfIndicator01` (9 frames, arrow + `2P`)
  - Anchor (`0x59EA9D` @ `0x59eaf0..0x59eb1c`):
    - `base_y = bomber_y - (25 if riding_ship else 0)`
    - **`anchor = (bomber_x + 20, base_y - 62)`** -> in `CGOBomber` local space: **`sp_indicator.position = Vector2(20, -62 or -87) - self_f.offset`** (`centered = false`).
- **`StartIndicator` (`this[656]` + `this[657]`)**:
  - 1P: `Game/StartIndicator` (8 frames, team-tinted, `size = 56×56`, `offset = [8, 72]` oscillating `66..79`)
  - 2P P1: `Game/StartIndicator1P_LayerAdjust` (8 frames, team-tinted, `offset = [8, 72..79]`) + `Game/StartIndicator1P_LayerStatic` (8 frames, static `1P`, `size = 23×16`, `offset = [-10, 49..56]`)
  - 2P P2: `Game/StartIndicator2P_LayerAdjust` (8 frames, team-tinted) + `Game/StartIndicator2P_LayerStatic` (8 frames, static `2P`)
  - Anchor (`0x595E9D` @ `0x595ec0..0x595eed`, in **map-local coordinates** where `bomber_local = position - map_origin` and `row 0` has `bomber_local.y = 39`):
    - `anchor_local_x = bomber_local.x + 0` (NOT `+20`: `0 - offset.x (8) = -8`, centering the `56px` arrow at `x = +20`, exact tile center)
    - `anchor_local_y = max(bomber_local.y - 50, 19)` (`0x595ee5..0x595eed`; at `row = 0`, `39 - 50 = -11` clamps to `19`, so `sy = 19 - 39 = -20`)
    - In `CGOBomber` local space: **`sp_indicator.position = Vector2(0, anchor_local_y - bomber_local.y) - adj_f.offset`** and **`sp_indicator_static.position = Vector2(0, anchor_local_y - bomber_local.y) - st_f.offset`** (`centered = false`).
    - Animation frame (`0x595f00..0x595f12`): `frame_idx = (stage_elapsed_ms / 60) % frame_count` (`60 ms` = `2` ticks @ 30 ms/tick).
  - Shown during start countdown (`!sub_6E2015 && sub_6E2031`); replaced by `SelfIndicator` once match starts (`0x5a742e..0x5a74d2`).

### 5. Login Screen Exact Coordinates (`0x851FBD`, `0x850DEA`, `0x84F9AE`)
| Element | Control ID | 1P Mode (`this[135]==0`) | 2P Mode (`this[135]==1`) | Size / Notes |
| :--- | :--- | :--- | :--- | :--- |
| Table BG | — | `LO_LogTable00` `(188, 411)` | `LO_LogTable01` `(142, 411)` | `0x84f9ef`, `0x84fa07` |
| `LO_Bt1P` | `6004` | `(194, 435)` (`disabled`) | `(149, 435)` (`enabled`) | `0x85119b`, `0x850f95` |
| `LO_Bt2P` | `6005` | `(529, 435)` (`enabled`) | `(574, 435)` (`disabled`) | `0x8511ac`, `0x850fa6` |
| P1 ID / PW | `6000` / `6002` | `(408, 466)` / `(408, 491)` | `(363, 466)` / `(363, 491)` | `84×12` (`0x8523c6`, `0x850f32`) |
| P2 ID / PW | `6001` / `6003` | hidden | `(456, 466)` / `(456, 491)` | `84×12` (`0x8524dd`, `0x850f67`) |
| Bottom btns | `1005/1001/1002/1003` | `x = 187, 296, 405, 514`, `y = 558` | same | `LO_BtLogPW/NewId/Ok/Exit` (`0x85210e..0x852300`) |
| `Dlg_2PGuide` | — | hidden | `(169, 91)` (if asset present) | `0x84f9d5` (absent in VN assets) |

---

## Flow / state machine

```text
[CLoginStage]
  LO_Bt1P (6004) / LO_Bt2P (6005) -> Set2PMode(0|1) (0x85183F) -> UpdateLayout (0x850DEA)
  Enter (0x8517E0) or BtOk (1002) -> OnLogin (0x85160D) -> sub_99ABC2(1|2) [Session.is_2p]
        │
        ▼
[CGameStage / CGamePlayMap Spawn]
  For each local_idx in 0..(local_player_count - 1):
    bomber = GetLocalBomber(local_idx) (0x6E5C77)
    bomber.SetLocalPlayer(local_idx, item_box, "Game/SelfIndicator") (0x597F30)
      ├─ 1P: SelfIndicator + StartIndicator
      └─ 2P: SelfIndicator00/01 + StartIndicator1P/2P (Adjust + Static)
        │
        ▼
[Match Loop — Key Input (0x7120F6 -> 0x70DA84)]
  ├─ F2 -> toggle ShowId | F3 -> toggle SelfIndicator | F6 -> toggle ShowChatBalloon
  ├─ KeyDown -> CConfig::MapKeyDown (0x8DD392 -> 0x8DCD96) -> (player_idx, action_id)
  │    └─ double-tap dir (0..3) within 6 ticks -> action_id + 17 (17..20)
  ├─ KeyUp   -> CConfig::MapKey (0x8DCD96) -> (player_idx, action_id)
  └─ CGameStage::DispatchPlayerAction (0x708CC8) -> CGamePlayMap::OnKeyAction (0x6E5E05)
       └─ bomber = GetLocalBomber(player_idx) -> execute action 0..12
```

---

## Test vectors

| ID | Input | Expected Output | Source |
| :--- | :--- | :--- | :--- |
| `TV-KM1` | 1P mode (`is_2p=false`): `KEY_LEFT/UP/RIGHT/DOWN`, `KEY_SPACE`, `KEY_CTRL` (L or R), `KEY_ALT` (L or R), `KEY_1..6` | All map to `player_idx = 0` with `action = 0..3, 4, 5, 6, 7..12`; `KEY_W/A/S/D` and `KEY_KP_2/4/6/8` return unmapped (`null`) | code-evidence (`0x8DCD96`) |
| `TV-KM2` | 2P mode (`is_2p=true`) P1: `KEY_D/R/G/F/V`, `KEY_SHIFT (LEFT)`, `KEY_CTRL (LEFT)`, `KEY_ALT (LEFT)`, `KEY_Z`, `KEY_1..6` | All map to `player_idx = 0` with `action = 0, 1, 2, 3, 3, 4, 5, 6, 6, 7..12`; `KEY_SPACE` and `KEY_W/A/S` return unmapped | code-evidence (`0x8DCD96`) |
| `TV-KM3` | 2P mode (`is_2p=true`) P2: `KEY_LEFT/UP/RIGHT/DOWN`, `KEY_SHIFT (RIGHT)`, `KEY_CTRL (RIGHT)`, `KEY_ALT (RIGHT)`, `KEY_SLASH`, `KEY_INSERT/HOME/PAGEUP/DELETE/END/PAGEDOWN` | All map to `player_idx = 1` with `action = 0..3, 4, 5, 6, 6, 7..12`; **zero** bleed into P1 (`L-Shift` never fires P2, `R-Shift` never fires P1, `End`/`Delete` fire slots `4`/`3` not quick item) | code-evidence (`0x8DCD96`) |
| `TV-KM4` | Double-tap `KEY_RIGHT` in 1P at `tick = 10` and `tick = 15` (`delta = 5 < 6`), then again at `tick = 22` (`delta = 7 >= 6`) | Tick 10 -> `action = 2`; Tick 15 -> `action = 19` (`2 + 17`); Tick 22 -> `action = 2` | code-evidence (`0x8DD392`, `0x8E0A66`) |
| `TV-KM5` | `CGOBomber.set_local_player(0, false)` vs `(0, true)` vs `(1, true)` + `F3` toggle | 1P loads `Game/SelfIndicator` + `Game/StartIndicator`; 2P P1 loads `SelfIndicator00` + `StartIndicator1P_*`; 2P P2 loads `SelfIndicator01` + `StartIndicator2P_*`; offset `(0, -62)` standing / `(0, -87)` mounted; `F3` hides/shows indicator | code-evidence (`0x597F30`, `0x59EA9D`, `0x5A700B`, `0x7120F6`) |
| `TV-KM6` | `CLoginStage` 1P -> 2P toggle & submit | 1P table `(188,411)`, Bt1P `(194,435)` disabled, Bt2P `(529,435)` enabled; 2P table `(142,411)`, Bt1P `(149,435)` enabled, Bt2P `(574,435)` disabled; `Session.is_2p` mirrors mode and switches `CKeyMapper` | code-evidence (`0x850DEA`, `0x84F9AE`, `0x85160D`) |

---

## Functions covered
- `0x8DCD96` (`CConfig::MapKey`)
- `0x8DD392` (`CConfig::MapKeyDown`)
- `0x8DDE9D` (`CConfig::GetAsyncKeyStateWrapper`)
- `0x8DDF4B` (`CConfig::IsItemSelectorKeyHeld`)
- `0x8E0A66` (`CConfig::CConfig`), `0x8DFC79` (`CConfig::Load`), `0x8DE633` (`CConfig::Save`)
- `0x8DE23E` (`GetSelfIndicator`), `0x8DE246` (`GetShowId`), `0x8DE256` (`GetShowChatBalloon`)
- `0x7120F6` (`CGameStage::OnWindowMessage`), `0x70DA84` (`CGameStage::OnKeyEvent`), `0x708CC8` (`CGameStage::DispatchPlayerAction`)
- `0x6E5C2B` (`CGamePlayMap::GetBomberBySlot`), `0x6E5C77` (`CGamePlayMap::GetLocalBomber`), `0x6E5D7D` (`CGamePlayMap::CanControlLocalBomber`), `0x6E5E05` (`CGamePlayMap::OnKeyAction`)
- `0x597F30` (`CGOBomber::SetLocalPlayer`), `0x59EA9D` (`CGOBomber::SyncAttachmentsPos`), `0x5A700B` (`CGOBomber::Render`), `0x595E9D` (`CGOBomber::RenderStartIndicator`), `0x594E58` (`CGOBomber::RenderSelfIndicator`)
- `0x58268E` (`CGOBeginnerGuide::CGOBeginnerGuide`)
- `0x85412F` (`CLoginStage::Init`), `0x851FBD` (`CLoginStage::InitControls`), `0x850DEA` (`CLoginStage::UpdateLayout`), `0x84F9AE` (`CLoginStage::OnRender`), `0x85183F` (`CLoginStage::Set2PMode`), `0x852AC9` (`CLoginStage::OnCommand`), `0x85160D` (`CLoginStage::OnLogin`), `0x8517E0` (`CLoginStage::OnKeyDown`), `0x84FB0E` (`CLoginStage::CanSubmit`), `0x99ABC2` / `0x99AEE3` (`CUserMan` local player count)

---

## UNKNOWN
- None (0 `UNKNOWN`s). All key bindings, scan codes, double-tap threshold (`6` ticks), global function keys (`F2`/`F3`/`F6`), `SelfIndicator`/`StartIndicator` sprites & exact offsets, and `CLoginStage` coordinates are verified directly from `ca_unpacked.exe.i64`.
