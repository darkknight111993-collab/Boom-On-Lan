# Task 21 Spec: Waiting Room — AI Battle (`CPrepareStrategyAIBattle`) & CAHero (`CPrepareStrategyCAHero`)

- **Source binary:** `AnalizeVNClient/ca_unpacked.exe.i64`
- **Task:** `docs/migration/tasks/task-21-prepare-strategy-aibattle-cahero.md`
- **Prerequisite:** `docs/migration/specs/prepare_stage_core.md`
- **Assets (READ-ONLY):** 35 folders in `Client/Assets/fx/Prepare/`: `AIBattle_*`, `AIBattleSeason2_*`, `AlBattle_*`, `PRE_Bt_Slot-AlBattle_Open`

---

## Behavior summary

1. **Activation (`0x6C0E47`):**
   - `ComponentID == 16` (`MODE_AI_BATTLE`) -> `sub_6D5552` -> `CPrepareStrategyAIBattle` (`0xe3dd28`, vtable `0xc53b8c`, ctor `0x6D2C1D`).
   - `ComponentID == 32` (`MODE_AI_BATTLE2`) -> `sub_6D56D9` -> `CPrepareStrategyCAHero` (`0xe22760`, vtable `0xc125a4`, ctor `0x4220F1`).
   - Both modes return `(min_players = 1, min_teams = 1)` from `sub_988F2D` (`0x988fc4`), allowing 1P solo + AI bots to start immediately.
2. **AI Battle Slot Layout & Open/Close Lock Rules (`CPrepareStrategyAIBattle`, `0x6D3C11`, `0x6D37D7`, `0x6D3571`):**
   - Top row (`slots 0..3`): Human player slots.
   - Bottom row (`slots 4..7`, base coords `dword_E3DD68` = `(27,239)`, `(133,239)`, `(239,239)`, `(345,239)`): AI bot slots, each paired vertically with top-row human slot `slot - 4`.
   - **Slot Open/Close & Add/Remove NPC (`0x6C36C7`, `0x6D37D7`, `0x6D3571`):**
     - Host-only left-click on slot button `ID 3404..3407` (`Prepare/PRE_Bt_Slot-AlBattle_Open` when closed -> adds AI NPC; `Prepare/PRE_Bt_Slot-Close` when AI present -> removes AI NPC & closes slot).
     - **Cannot close (`0x6D3609..0x6D367D`):** if slot `s` (`4..7`) has an AI, AND paired top slot `s - 4` has a human player, AND `HumanCount == AICount` (`sub_8EAAA2 == sub_8E9DB2`), closing is blocked with notice **`"AIBattleCannotCloseSlot"`** (so `AICount` can never drop below `HumanCount`, minimum 1 AI for 1 human at slot 0 -> slot 4).
     - **Cannot open (`0x6D371B..0x6D3729`):** if `room_team_arrange == 1` (`sub_8E75EA == 1`), opening an additional closed AI slot is blocked with notice **`"AIBattleCannotOpenSlot"`**.
     - **No right-click context menu:** all AI slot interactions (`3404..3407`, `3904..3907`, `4004..4007`, `4104..4107`, `5000..5001+`) are left-click button commands (`0x6D3B53`); AI slots have no `CUserInfo` (`sub_8E99A3 == NULL`), so human player-card menus do not open on `4..7`.
   - Per AI slot (`4..7`), creates 3 Host-only controls (enabled iff `is_host && slot_has_ai`):
     - **Level UP** (`ID 4004..4007`): `Prepare/AlBattle_Lev_Bt-Up` at `(89 + 106*col, 261)`.
     - **Level DOWN** (`ID 4104..4107`): `Prepare/AlBattle_Lev_Bt-Down` at `(89 + 106*col, 317)` (`y + 56`).
     - **AI Char Picker** (`ID 3904..3907`): `Prepare/AlBattle_BtSelecCharDown` at `(slot_x + 2, slot_y + 122)` (`(29 + 106*col, 361)`).
   - Difficulty flag sprite (`this[4297]`): `Prepare/AIBattle_Lev_Flag` (`0xc12568`).
3. **AI Difficulty Level Up/Down (`0x6D3B53` -> `0x6D380E`, `0x96FB24` / `0x96FB9D`, `0x96F2AC` / `0x96F334`):**
   - Valid AI character IDs: **`20..39`** (`(char_id - 20) <= 19`, matching `Character/N01..N19`).
   - **Exact level progression table (`0x96F2AC` / `0x96F334`):**
     - Standard client (`!sub_40176C()`): ordered levels **`[0, 1, 6, 2, 3, 4, 5]`** (`sub_96F334` selectable index `0..5` -> `[0, 1, 6, 2, 3, 4]`; note level `6` sits between `1` and `2`!).
     - Alternate (`sub_40176C()`): ordered levels **`[0, 1, 2, 3, 4, 5]`** (index `0..4`).
   - `sub_96FB24` (`GetNextLevel`) & `sub_96FB9D` (`GetPrevLevel`) step along that ordered table within `[min_level, max_level]`, skipping disabled levels (`v8[4*level + 8] == 0`).
   - If level cannot advance (`v7 == v6 && a4 == 1`), shows notice `"AIBattle_CannotOpenNextLevel"` (`0xc53c30`); otherwise sends packet `93`.
   - `sub_97031B` (`GetUnlockedChars`): loops `char_id = 20..39`, unlocks when `enabled && required_wins <= player_wins`.
4. **`CMapSelectAIBattleStrategy` (`0xe33fe0`, vtable `0xc47ff0`):**
   - `0x64B646` (`OnOpen`): in MyInfo ranking mode (`sub_64B0D1 == 0`), saves `CDynamicMapMan` filters and sets **`mode_filter = 5`** (`sub_6DBB1C(a2, 5)`).
   - `0x64B26C` (`OnClose`): restores saved filters and rebuilds map list (`sub_6E06A0`).
   - `0x64C3A3` (`GetRecordText`): looks up per-map record in `this + 28`; returns `"-"` if uncleared, else formats via `sub_989150(out, 1, entry[10])`.
4. **AI Character Select Popup (`0x6D33C9` -> `0x6BBD02`, `0x6BB9D1`):**
   - Clicking `3904..3907` opens the embedded popup (`this + 4300` dwords, close ID `5000`, char buttons `5001+`).
   - **Left vs Right alignment (`v7 = (slot < 7)`):** slots `4, 5, 6` use `*_DlgSelecChar_L`; slot `7` uses `*_DlgSelecChar_R`.
   - **Season 1 (`sub_96F076 == 0`):** anchor `(slot_x - 1, slot_y + 120)` -> `AlBattle_DlgSelecChar_L`/`R`, `AlBattle_BtSelecCharUp`, `AIBattle_SelChara00..03`, `AIBattle_HidChara02..03`.
   - **Season 2 (`sub_96F076 == 1`):** anchor `(slot_x - 1, slot_y + 99)` -> `AIBattleSeason2_DlgSelecChar_L`/`R`, `AlBattle_BtSelecCharUp_Season2`, `AIBattleSeason2_SelChara_Boy01..04` / `Girl01..04`, `AIBattleSeason2_HidChara_Boy01..04` / `Girl01..04`, `AIBattleSeason2_Gage` (`this[1816]`), `AIBattleSeason2_Count` (`this[1818]`), `AIBattleSeason2_SelectOver`, `Etc/Lock_Small_Blue` (`this[1821]`).
5. **CAHero Strategy (`CPrepareStrategyCAHero`, `ComponentID = 32`, `0x4226D3`, `0x421A73`):**
   - Configures AI hero slots across `0..7` via `sub_422148`, loads `Prepare/AIBattle_Lev_Flag` (`this[25]`), and initializes 20 random hero-taunt timers (`10000..30000` ms @ `0x422732`).

---

## Class / state

### 1. `CPrepareStrategyAIBattle` (`0xe3dd28`, vtable `0xc53b8c`, ctor `0x6D2C1D`) -> `Client/scripts/prepare/c_prepare_strategy_ai_battle.gd`

| Offset | Type | Inferred Name | Evidence |
| :--- | :--- | :--- | :--- |
| `this[3]` | `CPrepareStage*` | `m_pPrepareStage` | `0x6D2C45`, `0x6D3C5A` |
| `this[4]` | `CPrepareSlot*` | `m_pSlotArray` (stride `4232` B) | `0x6D2C48`, `0x6D387C` |
| `this[25..1448]` | `CButton[8]` | `m_btnLevUp` (`ID 4004..4007`) | `0x6D2C5B`, `0x6D3E0F` |
| `this[1449..2872]` | `CButton[8]` | `m_btnLevDown` (`ID 4104..4107`) | `0x6D2C74`, `0x6D3E22` |
| `this[2873..4296]` | `CButton[8]` | `m_btnSelChar` (`ID 3904..3907`) | `0x6D2C8D`, `0x6D3E39` |
| `this[4297]` | `Sprite*` | `m_levFlagSprite` (`AIBattle_Lev_Flag`) | `0x6D3EEF` |
| `this[4298]` | `int` | `m_pendingNetChange` | `0x6D381F`, `0x6D39B3` |
| `this[4299]` | `int` | `m_openPopupSlot` (`-1` if closed) | `0x6D2C96`, `0x6D3495` |
| `this[4300..12594]` | `CAIBattleCharSelPanel` | `m_charSelPanel` | `0x6D2CB1` (`sub_6BB5ED`), `0x6BB9D1` |
| `this[12596]` | `int` | `m_aiSeason` (`sub_96F0BB`) | `0x6D2CCB`, `0x6D3418` |

### 2. `CPrepareStrategyCAHero` (`0xe22760`, vtable `0xc125a4`, ctor `0x4220F1`) -> `Client/scripts/prepare/c_prepare_strategy_ca_hero.gd`

| Offset | Type | Inferred Name | Evidence |
| :--- | :--- | :--- | :--- |
| `this[3]` | `CPrepareStage*` | `m_pPrepareStage` | `0x4226E6` |
| `this[4]` | `CPrepareSlot*` | `m_pSlotArray` | `0x4226DD` |
| `this[5..24]` | `int[20]` | `m_tauntTimersMs` (`10000..30000`) | `0x42272E..0x422746` |
| `this[25]` | `Sprite*` | `m_levFlagSprite` (`AIBattle_Lev_Flag`) | `0x421A8C` |

---

## Formulas and constants

- **AI Slot bases (`dword_E3DD68`, slots `4..7`, `col = slot - 4`):** `x = 27 + 106 * col`, `y = 239`.
- **`AlBattle_BtSelecCharDown` (`ID 3904..3907`):** `(29 + 106 * col, 361)`.
- **`AlBattle_Lev_Bt-Up` (`ID 4004..4007`, `dword_E3DDA8`):** `(89 + 106 * col, 261)`.
- **`AlBattle_Lev_Bt-Down` (`ID 4104..4107`):** `(89 + 106 * col, 317)` (`y + 56`).
- **AI Char Select Popup Anchor (`0x6D3440..0x6D3463`):**
  - Left (`slot < 7`) vs Right (`slot == 7`)
  - Season 1: `(slot_x - 1, slot_y + 120)`
  - Season 2: `(slot_x - 1, slot_y + 99)`
- **Closed AI Slot Sprite (`0x6D37D7`):** `slot` in `4..7` -> `"Prepare/PRE_Bt_Slot-AlBattle_Open"`.
- **Start Requirement (`0x988F2D`):** Mode `16` and Mode `32` -> `(min_players = 1, min_teams = 1)`.
- **CAHero Taunt Timer (`0x422732`):** `rand() % 20000 + 10000` ms.

---

## Flow / state machine

```text
Enter Prepare (Mode 16 = AIBattle / Mode 32 = CAHero)
  ├── 0x6C0E47 -> CreateStrategy -> AIBattle (0x6D2C1D) or CAHero (0x4220F1)
  ├── 0x6D37D7 -> Slots 4..7 closed button uses Prepare/PRE_Bt_Slot-AlBattle_Open
  ├── 0x6D3C11 -> Spawn per-AI-slot controls (4..7): Lev-Up (4004..4007), Lev-Down (4104..4107), CharSel (3904..3907)
  ├── Click Lev-Up / Down -> 0x6D3B53 -> 0x6D380E -> NextLevel/PrevLevel (else "AIBattle_CannotOpenNextLevel")
  └── Click CharSel (3904..3907) -> 0x6D33C9 -> Open Season 1 or Season 2 Popup (Left for 4..6, Right for 7)
        └── Click Char (5001+) -> 0x6D2A20 -> Update AI slot character -> Close (5000)
```

---

## Test vectors

| ID | Input | Expected Output | Source |
| :--- | :--- | :--- | :--- |
| `TV-PAI1` | `create_for_mode(16)` & `create_for_mode(32)` | `CPrepareStrategyAIBattle` (`ai_battle`) & `CPrepareStrategyCAHero` (`ca_hero`); both allow 1P solo start `(1, 1)` | Code-evidence (`0x6C0E47`, `0x988F2D`) |
| `TV-PAI2` | `AIBattle.get_slot_toggle_sprite(closed=true, slot=4..7)` vs `slot=2..3` | `slot 4..7` -> `"Prepare/PRE_Bt_Slot-AlBattle_Open"`; `slot 2..3` -> `"Prepare/PRE_Bt_Slot-Open"` | Code-evidence (`0x6D37D7`) |
| `TV-PAI3` | `AIBattle.get_ai_slot_controls_layout(slot=4..7)` | `lev_up = (89+106*col, 261)`, `lev_down = (89+106*col, 317)`, `char_sel = (29+106*col, 361)` | Code-evidence (`0x6D3C11`, `0xE3DD68`, `0xE3DDA8`) |
| `TV-PAI4` | `AIBattle.get_popup_layout(slot, season)` for `slot=4, 7` & `season=1, 2` | `slot 4` -> `*_L`, `slot 7` -> `*_R`; Season 1 `y = 239+120`, Season 2 `y = 239+99` | Code-evidence (`0x6D33C9`) |
| `TV-PAI5` | `AIBattle.step_ai_level(cur, delta, max_unlocked)` | Clamps to `[1, max_unlocked]`; returns `"AIBattle_CannotOpenNextLevel"` when trying to exceed `max_unlocked` | Code-evidence (`0x6D380E`) |

---

## Functions covered

- `0x6C0E47` (`CPrepareStage::CreateStrategy` — cases `16` & `32`)
- `0x6D5552` (`CreatePrepareStrategyAIBattle`), `0x6D2C1D` (ctor), `0x6D3C11` (`InitControls`), `0x6D3B53` (`OnCommand`), `0x6D37D7` (`GetSlotButtonSprite`), `0x6D380E` (`ChangeAILevel`), `0x6D33C9` (`OpenCharSelectPopup`)
- `0x96F2AC` (`LevelToRankIndex`), `0x96F334` (`RankIndexToLevel`), `0x96FB24` (`GetNextLevel`), `0x96FB9D` (`GetPrevLevel`), `0x97031B` (`GetUnlockedChars`)
- `0x6BB9D1` (`CAIBattleCharSelPanel::Init` — `AIBattleSeason2_Gage` / `AIBattleSeason2_Count` / `Etc/Lock_Small_Blue`)
- `0x64B646` / `0x64B26C` / `0x64C3A3` (`CMapSelectAIBattleStrategy`)
- `0x6D56D9` (`CreatePrepareStrategyCAHero`), `0x4220F1` (ctor), `0x4226D3` (`InitUI`), `0x421A73` (`LoadLevFlag`)
- `0x970241` / `0x96F4AE` (`CAIBattleUtil` 4-group NPC roster & point thresholds), `0x970EBC` (`IsSpecialEventAINpc`), `0x788816` (Ability ID `12` override for Stalker/Event NPCs)
- `0x67AE85` / `0x67AC59` / `0x67AD60` / `0x67AD7A` / `0x67ADBB` / `0x67AD3E` (`CAIBattleClientUtil` default bomb skins, slot BG, slot-6 avatar deco per group/NPC)
- `0x6D2FC9` (AI slot equip + server event costume list `this[12597]`), `0x6E1E44` / `0x6E1EA3` / `0x6E3A23` / `0x6E3AC4` (spawn-time cosmetics/color/bomb/items), `0x786860` (`AIBattleStartGirl`/`Boy`/`Stalker`), `0x64DCB7` (Result dialog `event_npc_type`: `1=Stalker, 2=Santa`), `0xBFF746` (`AIBattleSay_*` item & event chat keys)
- `0x785BB2` (`CComponentAddOnAI::OnGameStart` reserved event slot `0x8E7A95`/`0x8E7AA4` -> `0x6E1F0C`), `0x78393D` -> `0x78337A` (`OnStalkerOrSantaAppear`: `Game/StokerImg` / `Game/SantaImg`, SFX `443`, `0x59C894` Idol invincibility, `0x786125` goal msg `7`), `0x782EC3` (`OnStalkerOrSantaEnd`: goal msg `8`, clear invincibility), `0x597652` / `0x59C86D` (`m_bIsEventNpc`), `0x59C878` / `0x5C2141` (`m_bAvoidStalkerInvincible`), `0x790C15` / `0x790932` / `0x78B0B9` / `0x78AC90` / `0x78EA44` (`CAIGoalAvoidStalker` + `CAIGoalMoveOneDir`), `0x70AF9C` / `0x7841A0` / `0x78433E` / `0x5898BB` (`Item/AIBattleEventReward` & `Item/AIBattleE_RewardEffect`)

---

## Mode 16 NPC Roster, Default Gear & Event Replacement (`0x96F4AE`, `0x67AE85`, `0x970EBC`)

### 1. Complete 20-NPC Table (`char_id 20..39`, `bomber_attr.json` + `0x96F4AE` + `0x67AE85` + `0x786860`)

| `char_id` | Asset | VN Name (VNG) | Role / Group | Unlock Pts (`0x96F4AE`) | Default Bomb Skin (`0x67AE85`/`0x67AC59`) | Slot-6 Deco (`0x67AC59`) | Intro Effect (`0x786860`) | Special Client & Historical Rules |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| `20` | `Character/N01` | **Yêu Quái** (*좀깡*) | **Season 1** (`group 0/1`, ★1–★2, `Lv 0..1`) | `0` | `40` (`Bomb40`) | `0` | None | Slot BG `14` (`0x67AD3E`); no items |
| `21` | `Character/N02` | **Khỉ Đột** (*고릴*) | **Season 1** (`group 0/1`, ★1–★3, `Lv 0..6`) | `0` | `40` (`Bomb40`) | `0` | None | Starts 1 bomb, wider flame (`bomber_attr`: `[3,5,8,1,9,2,9]`) |
| `22` | `Character/N03` | **Tê Tê** (*콩콩*) | **Season 1** (`group 0/1`, ★2–★4, `Lv 1..2`) | `500` / `1500` | `40` (`Bomb40`) | `0` | None | ★4 (`ai_level=2`) starts with **Kim** (`Needle`) |
| `23` | `Character/N04` | **Hồn Ma** (*고스트*) | **Season 1** (`group 0/1`, ★3–★5, `Lv 6..3`) | `1000` / `2500` | `40` (`Bomb40`) | `0` | None | ★5 (`ai_level=3`) starts with **Kim + Khiên** |
| `24` | `Character/N05` | `UNKNOWN` (King Ghost: purple ghost w/ gold crown & cape) | **Event / Special S1** (`0x970EBC`) | Event-only | `40` (`Bomb40`) | `0` | None | Ability ID `12 = (1,-1,800)` (`0x788816`); stats `[spd 6..9, b 3..9, p 3..7]` |
| `25` | `Character/N06` | `UNKNOWN` (Xmas Ghost: purple ghost w/ Santa hat & Rudolph nose) | **Event / Special S1** (`0x970EBC`) | Event-only | `40` (`Bomb40`) | `0` | None | Ability ID `12`; stats `[spd 6..9, b 3..9, p 3..7]` |
| `26` | `Character/N07` | `UNKNOWN` (Blue/silver mecha knight helmet) | **Event / Special S1** (`0x970EBC`) | Event-only | `45` (`Bomb45`) | `0` | None | Ability ID `12`; skips all 9 cosmetics (`0x6E1E5A`); max stats `[7..10, 3..10, 3..10]` |
| `27` | `Character/N08` | **Mèo Ú** (black cat w/ blue bow) | **Event: Mèo Ú** (08/2010, `0x970EBC`) | Event-only (room ≥ 4 members) | `40` | `0` | None | Ability ID `12`; drops event gift bag |
| `28` | `Character/N09` | **Kelly** (*튜토*) | **Season 2 Hotgirl** (`group 2`, ★1, `Lv 0`) | `0` | `55` (`Bomb55`) | `101` | `AIBattle/Effect_Start_Girl` (10f) | Slot BG `8`; Hurrah `AIBattle/Effect_Hurrah_Girl` (8f) |
| `29` | `Character/N10` | **Pinky** (*핑키*) | **Season 2 Hotgirl** (`group 2`, ★1–★2, `Lv 0..1`) | `30` | `55` (`Bomb55`) | `101` | `AIBattle/Effect_Start_Girl` (10f) | Picks up & uses map items |
| `30` | `Character/N11` | **Jean** (*진*) | **Season 2 Hotgirl** (`group 2`, ★1–★3, `Lv 0..6`) | `230` | `55` (`Bomb55`) | `101` | `AIBattle/Effect_Start_Girl` (10f) | Top Girls leader |
| `31` | `Character/N12` | **Ruby** (*레이나*) | **Season 2 Hotgirl** (`group 2`, ★2–★4, `Lv 1..2`) | `730` | `55` (`Bomb55`) | `101` | `AIBattle/Effect_Start_Girl` (10f) | ★4 (`ai_level=2`) starts with **Kim** |
| `32` | `Character/N13` | **Yugi** (*샤이*) | **Season 2 Hotboy** (`group 3`, ★1–★3, `Lv 0..6`) | `0` | `55` (`Bomb55`) | `102` | `AIBattle/Effect_Start_Boy` (8f) | Slot BG `8`; Hurrah `AIBattle/Effect_Hurrah_Boy` (8f) |
| `33` | `Character/N14` | **June** (*준*) | **Season 2 Hotboy** (`group 3`, ★2–★4, `Lv 1..2`) | `400` | `55` (`Bomb55`) | `102` | `AIBattle/Effect_Start_Boy` (8f) | ★4 (`ai_level=2`) starts with **Kim** |
| `34` | `Character/N15` | **Hippy** (*인디*) | **Season 2 Hotboy** (`group 3`, ★3–★5, `Lv 6..3`) | `1000` | `55` (`Bomb55`) | `102` | `AIBattle/Effect_Start_Boy` (8f) | ★5 (`ai_level=3`) starts with **Kim + Khiên** |
| `35` | `Character/N16` | **Leo** (*쿤*) | **Season 2 Hotboy** (`group 3`, ★4–★6, `Lv 2..4`) | `2000` | `55` (`Bomb55`) | `102` | `AIBattle/Effect_Start_Boy` (8f) | ★6 (`ai_level=4`) starts with **Kim + Khiên + Lò xo** |
| `36` | `Character/N17` | **Tò Mò** (*스토커* / Stalker) | **Mid-Match Event 1: Stalker** (`0x78337A`, `0x64DCB7`) | Event-only (~`02:43` left) | `0` (`Bomb00`) | `0` | `AIBattle/Effect_Start_Stalker` (16f) | Banner `Game/StokerImg` at `(437,386)` `"KÌA! TÒ MÒ! BẮT LẤY"`; Idols retreat + invincible (`0x59C894`); Ability ID `12` |
| `37` | `Character/N18` | `UNKNOWN` (Spiky-black-hair red-eyed gold-armor warrior) | **Event / Special Boss** (`0x970EBC`) | Event-only | `79` (`Bomb79`) | `0` | None | Only `N*` w/ `AttackLayer*`; skips hat slot `0` (`0x6E1E6F`); forced color `15` (`0x6E1EC7`); Ability ID `12` |
| `38` | `Character/N19` | `UNKNOWN` (**Empty placeholder** — 0 PNG frames) | **Unused / Reserved Boss Slot** | Unused | `0` | `0` | None | Skips all 9 cosmetics (`0x6E1E5A`); max stats `[7..10, 3..10, 3..10]` |
| `39` | `Character/C15` | **Ông Già Noel** (Santa Claus) | **Mid-Match Event 2: Santa** (`0x78337A`, `0x64DCB7`) | Event-only | `0` (`Bomb00`) | `0` | `AIBattle/Effect_Start_Stalker` (16f) | Banner `Game/SantaImg` at `(429,382)` `"Bing bong!! Giáng sinh vui vẽ!"`; Idols retreat + invincible (`0x59C894`); Ability ID `12` |

### 2. Mid-Match Stalker / Santa Invasion Mechanics (`0x785BB2`, `0x78393D`, `0x78337A`, `0x782EC3`, `0x78B0B9`)
- **Hidden Pre-Spawn (`0x785BB2`):** At match start, if `sub_8E7A95()` (event NPC scheduled), `CGameStage` stores the reserved event slot (`sub_8E7AA4()`) via `sub_6E1F0C(stage, slot)`.
- **Mid-Match Trigger (`0x78393D` -> `0x78337A`):** Server triggers vtable `0xc5fff8` (`sub_78393D(slot, 1)`) mid-match (historically around `02:43` remaining on VNG server):
  1. Sets `m_bIsEventNpc = 1` on the event bot (`sub_597652`, `this+1928`).
  2. Resolves `event_type` from `char_id`: `36` (`N17` Tò Mò) -> `1`; `39` (`C15` Ông Già Noel) -> `2`.
  3. Loops all other non-event AI bots (`!sub_59C86D`):
     - **`sub_59C894(bot, 1)`**: sets `m_bAvoidStalkerInvincible = 1` (`this+1940`, checked by `sub_59C878` at `0x5C2282` & `0x717070`) — Idols cannot be hit/trapped by bombs.
     - **`sub_786660(bot, event_type)`**: stores `event_type` (`1` or `2`) in `bot[3169]`.
     - **`sub_786125(bot_ai, 7, 0)`**: sends goal message `7` (`0x790C15` -> `0x790932`) -> **`CAIGoalAvoidStalker`** (`0x78B0B9`, goal `10`) -> activates `CAIGoalMove` (`0x78E6CD`, mode `9` retreat to corner) + `CAIGoalMoveOneDir` (`0x78EA44`, goal `11`, stand facing one direction).
     - **`sub_786B27(bot, event_type + 11)`**: triggers Idol say bubble `12` (`AIBattleSay_StalkerIn`) or `13` (`AIBattleSay_SantaIn`).
     - **`sub_7860F4(event_bot, other_bot)`**: excludes Idols from Event NPC target list.
  4. Spawns full-color cut-in banner (`sub_58318C` + `sub_58BD76`, frames `[6, 66]` = 2.0s) and plays SFX `443` (`Wave/Cha_AppearStalker`):
     - `event_type == 1`: **`Game/StokerImg`** at **`(437, 386)`** (`"KÌA! TÒ MÒ! BẮT LẤY"`).
     - `event_type == 2`: **`Game/SantaImg`** at **`(429, 382)`** (`"Bing bong!! Giáng sinh vui vẽ!"`).
- **End / Cleanup (`0x782EC3`):** Clears `sub_59C894(bot, 0)` and sends goal message `8` (`CAIGoalMoveAside`, `0x7909AC` -> `0x78E993`) to resume normal AI if match continues.
- **Reward Box & Pickup (`0x70AF9C`, `0x7841A0`, `0x78433E`, `0x5898BB`):**
  - Packet `168` (`0x70AF9C`, `"Request EventNpc RewardBox place"`) places `Item/AIBattleEventReward`.
  - Packets `348` (`0x7841A0`) / `349` (`0x78433E`) trigger **`Item/AIBattleE_RewardEffect`** (`0x5898BB` cases `1, 4, 7, 9`) + SFX `197` (`Wave/Ui_AIBattleReward`).

### 3. Per-Level AI Gear & Event Replacement Architecture
- **Active items (`Needle`, `Shield`, `Spring`):** Confirmed by `AIBattleSay_AIUseItemNeedle/Shield/Spring` (`0xBFF870..0xBFF8D9`) and VNG Boom Online rules:
  - ★1–★3 (`ai_level 0, 1, 6`): none (`needle=0, shield=0, spring=0`)
  - ★4 (`ai_level 2` — Tê Tê, Ruby, June): **Kim** (`needle >= 1`)
  - ★5 (`ai_level 3` — Hồn Ma, Hippy): **Kim + Khiên** (`needle >= 1, shield >= 1`)
  - ★6 (`ai_level 4/5` — Leo): **Kim + Khiên + Lò xo** (`needle >= 2, shield >= 1, spring >= 2`)
- **Offline/LAN Godot config (`Client/data/ai_battle_events.json`):** User-editable JSON holding `level_loadouts`, `npc_defaults` (including VN `name` per `char_id`), `events[]`, and `say_lines`.

---

## UNKNOWN

- **VN names for 4 minor event/boss NPCs** (`N05` `24` King Ghost, `N06` `25` Xmas Ghost, `N07` `26` Mecha Knight, `N18` `37` Gold-Armor Warrior; note `N19` `38` is an empty 0-frame placeholder in this client build) and **exact original VN sentences for `AIBattleSay_*`** (`FxMessageTable` @ `0x8F13E6` / `stringtable.ini` @ `0x8B26FB`, server-pushed at login). All 12 main selectable NPCs + **Mèo Ú** (`27`), **Tò Mò** (`36`), and **Ông Già Noel** (`39`) are verified.
- **Exact server-side numeric item quantities** at ★4/★5/★6 (item *types* are resolved: ★4 Kim, ★5 Kim+Khiên, ★6 Kim+Khiên+Lò xo) and **exact server `%` roll chance / exact millisecond trigger window** for mid-match Tò Mò / Santa invasion (historically ~`02:43` remaining) — configurable via `Client/data/ai_battle_events.json`.
