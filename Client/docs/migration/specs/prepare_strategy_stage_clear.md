# Task 20 Spec: Waiting Room — Monster / StageClear & Zzolman (`CPrepareStrategyStageClear` & `CMapSelectStageClearStrategy`)

- **Source binary:** `AnalizeVNClient/ca_unpacked.exe.i64`
- **Task:** `docs/migration/tasks/task-20-prepare-strategy-monster-stageclear.md`
- **Prerequisite:** `docs/migration/specs/prepare_stage_core.md`
- **Assets (READ-ONLY):** `Client/Assets/fx/Prepare/CAStageMonster_1`, `Client/Assets/fx/Prepare/EventGolem_Prepare_*`, `Client/Assets/fx/Antarctic/Antarctic_Prepare_*`

---

## Behavior summary

When a room's `ComponentID` is `14` (`MODE_STAGE_CLEAR` / Monster Arena) or `19` (`MODE_ZZOLMAN`), `CPrepareStage::CreateStrategy` (`0x6C0E47`) instantiates `CPrepareStrategyStageClear` (`0xe3e0d8`) via `sub_6D5505`:

1. **Background (`0x6C3C22`):** `CPrepareStage::ResolveBackground` selects `Prepare/CAStageMonster_1` for `mode == 14` (`0x6c3cfc`) and `mode == 19` (`0x6c3d3a`).
2. **Start Validation (`0x6C869F` -> `0x6C0990` -> `0x6BE6A9` -> `0x988F2D`):**
   - `CPrepareStage::ValidateCanStart` (`0x6C0990`) counts active players (`v6`) and distinct teams (`v32`), then calls `CPrepareStage::vtable[+620]` (`0x6BE6A9`) -> `sub_988F2D(&min_players, &min_teams, group_id, mode_id, team_arrange)`.
   - Default is `min_players = 2, min_teams = 2`.
   - For `mode_id` in **`{14, 16, 17, 19, 22, 32, 33}`** (or `group_id` in `{96, 107, 116, 118, 121, 124, 127, 129, 131, 132, 134, 136}`), `sub_988F2D` sets **`min_players = 1, min_teams = 1`** (1P solo & Co-op same-team start allowed).
   - For `group_id` in `{137, 243}`: `min_players = 2, min_teams = 1`.
   - When `team_arrange == 2` (Auto-Team): `min_teams = 1, min_players = max(min_players, 2)` (`0x988fe5`).
3. **Event Map Shortcut Widget (784B class: `0x6900E0`, `0x690516`, `0x690155`):**
   - Triggered by `CPrepareStrategyStageClear::OnEventMapInfo` (`0x6D5B3A`) based on `group_id = sub_6DC339(CDynamicMapMan, event_map_id)`:
     - **`group_id` in `{131, 134, 247}`** -> EventGolem widget (`Prepare/EventGolem_Prepare_Dlg`, `EventGolem_Prepare_Count`, `EventGolem_Prepare_Bt`, button ID `3900`) at `(465, 255)`.
     - **`group_id == 244`** -> Antarctic widget (`Antarctic/Antarctic_Prepare_Dlg_01`, `Result_Time_Number`, `Antarctic_Prepare_Bt`, button ID `3901`) at `(465, 255)`.
     - Any other `group_id` -> clears widget (`sub_6C18C9`).
   - `sub_690155` (`RefreshState`) enables/disables `MapShortcutButton` (`a3 = is_unlocked && is_host`), sets `GlobalUI/Glob_ToolTip` (cyan `RGB(0,255,255)` text / `RGB(0,55,119)` outline), and queries `CUserInventoryMan` (`dword_E6081C`) for required ticket item ID `a11` to display the player's **remaining ticket count** (`this[12]`) as a 3-digit counter.
   - Clicking `3900` invokes `sub_6D5834` -> `sub_6C3557` to switch to the event map (if `group_id == 247` and `local_players >= 2`, `sub_6C3557` @ `0x6c35ea` blocks with `"2PCannotEnterGolemRun"`).
   - Clicking `3901` when `current_map == event_map_id` invokes `sub_6CBDEF` (`0x6cbdf8`), which **triggers a click on Start/Ready (`0xDAC` = `3500`)** if enabled! Otherwise calls `sub_6D5834` to select the Antarctic map.
4. **Map Slot Count (`0x6BF02F`):** Updates room slot count `this[14047]` from `CDynamicMapMan::GetMapSlotCount` (`sub_6DD1F6`) and `group_id` `this[14050]`.
5. **`CMapSelectStageClearStrategy` (`0xe33fb4`, vtable `0xc47fcc`):**
   - `0x64B1CA` / `0x64B219`: saves/restores `CDynamicMapMan` filters when viewing Clear-Map ranking (`sub_64B0D1 == 0`, sets `mode_filter = 4`).
   - `0x64C1B9`: formats per-map clear time from `this + 28` (`"-"` if uncleared).
   - `0x64B25D` (`vtable[4]`): 6-instruction wrapper calling `sub_6DBD72(CDynamicMapMan*)`, which refreshes the sort/visibility key (`sub_988D48(entry[18])`) on every 48-byte entry in `CDynamicMapMan::this[6038]`.

---

## Class / state

### 1. `CPrepareStrategyStageClear` (`.?AVCPrepareStrategyStageClear@@` @ `0xe3e0d8`, vtable `0xc53e74`) -> `Client/scripts/prepare/c_prepare_strategy_stage_clear.gd`

| Offset | Type | Inferred Name | Evidence |
| :--- | :--- | :--- | :--- |
| `+0x00` (`this[0]`) | `void*` | `vftable` (`0xc53e74`) | `0x6D5957` in ctor `0x6D593C` |
| `+0x0C` (`this[3]`) | `CPrepareStage*` | `m_pPrepareStage` | Zeroed in `0x6D595D`; set by `sub_6D5802` (`vtable[3]`) |
| `+0x10` (`this[4]`) | `EventMapInfo*` | `m_pEventMapInfo` (100B) | Zeroed in `0x6D5960`; copied (`sub_46BBA0`) in `0x6D5B6E..0x6D5B7F` |

### 2. Event Map Shortcut Widget (784B struct, ctor `0x6900E0`, `Init` `0x690516`, `RefreshState` `0x690155`)

| Offset | Type | Inferred Name | Evidence |
| :--- | :--- | :--- | :--- |
| `+0x00` (`this[0]`) | `Sprite*` | `m_bgSprite` | Loaded from `a2` in `0x690561` |
| `+0x04..+0x08` (`this[1..2]`) | `int, int` | `m_bgX, m_bgY` | `(465, 255)` in `0x690568..0x690574` |
| `+0x0C` (`this[3]`) | `int` | `m_showItemIcon` | `a4` (`0` for Golem/Antarctic) in `0x69057a` |
| `+0x10` (`this[4]`) | `Sprite*` | `m_itemIconSprite` | Loaded in `0x690259` when `this[3] != 0` |
| `+0x1C` (`this[7]`) | `Sprite*` | `m_countDigitSprite` | Loaded from `a5` in `0x69059d` |
| `+0x20..+0x24` (`this[8..9]`) | `int, int` | `m_countX, m_countY` | `0x6905a5..0x6905ab` |
| `+0x28..+0x2C` (`this[10..11]`) | `int, int` | `m_maxDigits, m_digitSpacing` | `3, 3` in `0x6905b1..0x6905bd` |
| `+0x30` (`this[12]`) | `int` | `m_ticketCount` | Owned count of ticket item `a11` from `CUserInventoryMan` (`0x69026a..0x69028c`) |
| `+0x34..+0x2F8` (`this[13..190]`) | `CButton` (712B) | `m_shortcutBtn` (`"MapShortcutButton"`) | `0x69061b..0x690672`: SFX `23`, priority `98`, ID `3900`/`3901` |
| `+0x2FC` (`this[191]`) | `int` | `m_tooltipAlpha` | `100` when tooltip active, `0` when cleared (`0x69020f`, `0x6901a4`) |
| `+0x30C` (`this[195]`) | `int` | `m_durationTicks` | `a15 == -1 ? -1 : a15 / 30` (30ms tick conversion @ `0x690698..0x6906a5`) |

### 3. `CMapSelectStageClearStrategy` (`.?AVCMapSelectStageClearStrategy@@` @ `0xe33fb4`, vtable `0xc47fcc`) -> `Client/scripts/dialog_manager.gd`

| Offset | Type | Inferred Name | Evidence |
| :--- | :--- | :--- | :--- |
| `+0x14` (`this[5]`) | `int` | `m_savedModeFilter` | `0x64B1EF` / `0x64B24B` |
| `+0x18` (`this[6]`) | `int` | `m_savedGroupFilter` | `0x64B1FB` / `0x64B241` |
| `+0x1C` (`this + 28`) | `std::map<string, ClearRec>` | `m_clearRecords` | `0x64C1E2`, end sentinel `this + 32` (`0x64C1EF`) |

---

## Formulas and constants

- **Strategy dispatch (`0x6C0E47`):** `ComponentID == 14` (`0x6c0efc`) or `19` (`0x6c0f20`) -> `CPrepareStrategyStageClear`
- **Background (`0x6C3C22`):** `mode == 14` or `19` -> `"Prepare/CAStageMonster_1"` (`0xc532b4`)
- **Min Players / Min Teams (`0x988F2D` + `0x988AA8`):**
  - Default: `(min_players = 2, min_teams = 2)`
  - `mode_id` in `{14, 16, 17, 19, 22, 32, 33}` or `group_id` in `89..98` (`sub_988AA8`) or `{107, 116, 118, 121, 124, 127, 129, 131, 132, 134, 136}` -> `(1, 1)`
  - `group_id` in `{137, 243}` -> `(2, 1)`
  - `team_arrange == 2` -> `(max(min_players, 2), 1)`
- **EventGolem Widget (`0x6D5B3A`):** `group_id` in `{131, 134, 247}`, origin `(465, 255)`, BG `Prepare/EventGolem_Prepare_Dlg`, Count `Prepare/EventGolem_Prepare_Count` @ `(+98, +33)` (3 digits, spacing 3), Button `Prepare/EventGolem_Prepare_Bt` @ `(+179, +26)` (ID `3900`). **2P Guard (`0x6c35ea`):** `group_id == 247 && local_players >= 2` -> `"2PCannotEnterGolemRun"`.
- **Antarctic Widget (`0x6D5B3A`):** `group_id == 244`, origin `(465, 255)`, BG `Antarctic/Antarctic_Prepare_Dlg_01`, Count `Antarctic/Result_Time_Number` @ `(+88, +33)` (3 digits, spacing 3), Button `Antarctic/Antarctic_Prepare_Bt` @ `(+156, +21)` (ID `3901`). Clicking `3901` when already on Antarctic map calls `sub_6CBDEF` -> clicks Start/Ready (`0xDAC` = `3500`).
- **Event Widget Tooltip (`0x690155`):** `GlobalUI/Glob_ToolTip`, text `RGB(0, 255, 255)`, outline `RGB(0, 55, 119)`, duration ticks `ms / 30` (`0x69069e`).
- **Clear-Map fallback text (`0x64C1B9`):** `"-"` (`0xc236e8`).

---

## Flow / state machine

```text
Enter Prepare Room (ComponentID = 14 or 19)
  ├── 0x6C0E47 -> CreateStrategy -> CPrepareStrategyStageClear (0x6D5505 -> 0x6D593C)
  ├── 0x6C3C22 -> ResolveBackground -> "Prepare/CAStageMonster_1"
  ├── 0x6BF02F -> OnMapSelected -> slot_count = GetMapSlotCount(map_id)
  ├── Click Start (3500) -> 0x6C93B0 -> 0x6C869F -> 0x6C0990 -> 0x6BE6A9 -> 0x988F2D
  │     └── mode 14/19 -> min_players = 1, min_teams = 1 (solo & co-op pass!)
  └── [Event Packet] -> 0x6D5B3A OnEventMapInfo(info)
        ├── group_id in {131, 134, 247} -> EventGolem widget @ (465,255), btn 3900
        ├── group_id == 244             -> Antarctic widget  @ (465,255), btn 3901
        └── else                        -> Hide widget (0x6C18C9)
        └── 0x6D59A4 -> 0x690155 RefreshState(unlocked, unlocked && is_host, tooltip, ticket_item_id)
              ├── Click 3900 -> 0x6D58EA -> 0x6D5834 -> 0x6C3557 (2P GolemRun guard @ 0x6c35ea)
              └── Click 3901 -> if current_map == event_map -> 0x6CBDEF -> click Start (3500)
                                else -> 0x6D5834 -> 0x6C3557
```

---

## Test vectors

| ID | Input | Expected Output | Source |
| :--- | :--- | :--- | :--- |
| `TV-PSC1` | `create_for_mode(14)` & `create_for_mode(19)` | Returns `CPrepareStrategyStageClear`; `get_background_sprite()` == `"Prepare/CAStageMonster_1"` | Code-evidence (`0x6C0E47`, `0x6C3C22`) |
| `TV-PSC2` | `get_min_players_and_teams(group_id, mode_id, arrange)` (`0x988F2D`) | Mode `14/19` -> `(1, 1)`; Mode `0` Free -> `(2, 2)`; Mode `0` Auto (`2`) -> `(2, 1)`; `group_id` `137/243` -> `(2, 1)` | Code-evidence (`0x988F2D`) |
| `TV-PSC3` | `StageClear.validate_start([0], true, true)` & `([0,0,0], true, true)` | `ok == true` (1P solo & Co-op same-team start allowed) | Code-evidence (`0x6C0990`, `0x988F2D`) |
| `TV-PSC4` | `resolve_event_widget(group_id)` for `131/134/247`, `244`, `109` | `131/134/247` -> `EventGolem` `(465,255)` btn `3900`; `244` -> `Antarctic` `(465,255)` btn `3901`; `109` -> `none` | Code-evidence (`0x6D5B3A`) |
| `TV-PSC5` | `can_select_event_map(group_id=247, local_players=2)` | Blocked with `"2PCannotEnterGolemRun"` | Code-evidence (`0x6C3557` @ `0x6c35ea`) |
| `TV-PSC6` | `CMapSelectStageClearStrategy::GetClearTimeText` for uncleared map | `"-"` | Code-evidence (`0x64C1B9`) |

---

## Functions covered

- `0x6C0E47` (`CPrepareStage::CreateStrategy` — cases `14` & `19`)
- `0x6C3C22` (`CPrepareStage::ResolveBackground` — `CAStageMonster_1`)
- `0x6BF02F` (`CPrepareStage::OnMapSelected`)
- `0x6CB7B6` (`CPrepareStage::OnCommand`), `0x6C93B0` (`OnClickReadyStart`), `0x6C869F` (`TryStartGame`), `0x6C0990` (`ValidateCanStart`), `0x6BE6A9` (`vtable[+620]`), `0x988F2D` (`GetMinStartPlayersAndTeams`)
- `0x6C3557` (`CPrepareStage::RequestSelectMap` — `2PCannotEnterGolemRun` guard)
- `0x6CBDEF` (`CPrepareStage::TriggerStartReadyButton` — clicks `0xDAC` / `3500`)
- `0x6D5505` (`CreatePrepareStrategyStageClear`), `0x6D593C` (ctor), `0x6D596F` (dtor), `0x6D5802` (`SetPrepareStage`), `0x6D580F..0x6D582A` (stubs), `0x6D5834` (`TrySelectEventMap`), `0x6D58EA` (`OnCommand`), `0x6D59A4` (`RefreshEventWidget`), `0x6D5B3A` (`OnEventMapInfo`)
- `0x6900E0` (Event Widget ctor), `0x690516` (Event Widget `Init`), `0x690155` (Event Widget `RefreshState`)
- `0x64B1CA` (`CMapSelectStageClearStrategy::OnOpen`), `0x64B219` (`OnClose`), `0x64C1B9` (`GetClearTimeText`), `0x64B25D` -> `0x6DBD72` (`RefreshMapSortKeys`)

---

## UNKNOWN

None — all previously listed `UNKNOWN`s (`UNKNOWN-1`, `UNKNOWN-2`, `UNKNOWN-3`) and the 784-byte Event Widget internals (`0x690516`, `0x690155`) are fully resolved with IDA pseudocode/disassembly evidence.
