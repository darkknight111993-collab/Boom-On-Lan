# Task 25 Spec: Prepare → GameStage Per-Mode Roster, Spawn & AI Handoff

- **Source binary:** `AnalizeVNClient/ca_unpacked.exe.i64`
- **Task:** `docs/migration/tasks/task-25-prepare-to-gamestage-spawn.md`
- **Prerequisites:** `docs/migration/specs/game_stage_rules.md`, `docs/migration/specs/prepare_stage_core.md`, `docs/migration/specs/prepare_strategy_ai_battle.md`, `docs/migration/specs/monster_arena_npcs.md`

---

## Behavior summary

1. **Match Context Initialization (`CGameStage::InitGameContext` @ `0x718AC8`):**
   - Resolves mode-specific `bomber_type` via `vtable[+632]` (`0x718b36`) and creates `N = sub_6E3D75(ctx)` bombers (`1..8` active room slots) via `CGameContext::MakeBombers` (`0x6EB9A9` -> `sub_576FCD` factory: `1 = CGOGameBomber`, `3 = CGOHedgehogBomber`, `11 = CGOAIBattleBomber` @ `0x78727A`, etc.) and binds each to slot `i` (`sub_6E5AC2`).
   - Resolves effective `ComponentID` (`CGameStage::SetupComponents` @ `0x70D493` -> `0x70C092`): starts from room mode (`sub_8E78DB`), then applies map `group_id` overrides (`109 -> 18`, `112 -> 21`, `123 -> 26`, `137 -> 27`, `114 -> 23`, `118 / 95 / sub_988BAD -> 14`, `96 -> 20`, `sub_988CCC -> 22`).
   - Allocates HUD (`sub_6F987B` @ `0x718c38`) sized to `player_count` (`this + 4781`), binding spawned bombers `0..N-1` directly to HUD portrait slots `0..7`.
2. **Per-Slot Roster & Spawn Placement (`0x715C3A` -> `CGameContext::SpawnAllBombers` @ `0x6EC1DA` -> `SpawnBomberAtSlot` @ `0x6EB788`):**
   - Loops `i = 0 .. N-1` over **only occupied room slots** (never hardcoding a 2-player fallback or injecting an unconfigured `Bot Bazzi` in solo PvE).
   - Resolves `(col, row)` via `CPlayMap::GetSpawnPos(spawn_idx[i])` (`0x7223A1`, from `map.json["spawns"]`, clamping invalid index to `(0, 0)`).
   - Reads per-slot `char_id` (`room_info->vtable[+52]`), `team_id` (`room_info->vtable[+24]`), nameplate, and equips cosmetics/items/mounts (`sub_6E1E44..sub_6EB1F3`).
   - **StageClear AI-char guard (`0x6eb81c`):** on group `95` (`StageClear`), if `char_id` is in `20..39` (`N01..N19`), deactivates that slot (`sub_592ADE(bomber, 0)`) so AI bots do not spawn into StageClear co-op.
3. **Match Timer Initialization (`CGameStage::OnGameStart` @ `0x70A647`):**
   - `match_duration_ms = this[4934] * 1000`, `hurry_up_ms = this[4935] * 1000` (`0x70a6bc..0x70a6d6`).
   - On Monster/StageClear maps, offline Godot reads `CStageClearScript.options["play_time_ms"]` (e.g., `120000` ms on `MonBig01`, `360000` ms on Season 2 Boss maps); Classic PvP defaults to `180` s (`hurry_up = 60` s).
4. **AI Battle / CAHero Component & Bot Brain (`CAIBattleComponent` @ `0x785845`, `CComponentAddOnAI` @ `0x7CADEE`, `CAIPlayer::Update` @ `0x7929E9`):**
   - `CAIBattleComponent` (`0x785845`) creates `CGridMan` (`0x799BB2`), `CAIBattleBalancer` (`0x7920B4`), and attaches `CComponentAddOnRevival` (`0x7C0C5D`, ID `6`).
   - **AI Startup Delay (`0x78499e`):** `if (++this[16] < 0x4C)` (`76` ticks × `30 ms` = `2.28 s`), keeping AI bots frozen during the "Game Start" banner before thinking/moving.
   - **Action Bitmask (`CAIPlayer::Update` @ `0x7929E9`):** goal tree writes `v14`:
     - `v14 & 0xF` in `1..4`: move direction `(v14 & 0xF) - 1` (`0=Left, 1=Up, 2=Right, 3=Down`)
     - `v14 & 0x10`: place bomb (gated by cooldown timer `this+72`)
     - `v14 & 0x20`: use active item (`vtable+116`)
     - `v14 & 0x1000`: stop/idle; `v14 & 0x2000`: freeze/wait.
   - **All-Humans-Dead Event (`0x7849cb..0x784a5d`):** when `alive_humans == 0`, sends event `6` (taunt/victory) to surviving AI players.
   - **Mode `16` / `32` Slot Semantics:** slots `0..3` are Human players (player team), slots `4..7` are AI bots (`Character/N01..N19`, `ai_level`, `ai_char_id`, opposing AI team).

---

## Class / state

### 1. `CGameStage` / `CGameContext` Spawn Handoff -> `Client/scripts/map_view.gd` (`_spawn_players`, `_create_player`)
- Reads `Session.selected_component_id`, `Session.is_2p`, `Session.room_slot_cosmetics[0..7]`, `Session.room_slot_locked[0..7]`.
- Per-mode spawn table:
  - **Mode `14` / `19` / `22` (Monster / StageClear / Season 2):** spawns Player 1 (`slot 0`), Player 2 (if `Session.is_2p`), and any occupied non-bot/co-op slots `2..3` (max 4 slots, **no** phantom `Bot Bazzi`); uses `CStageClearScript.options["play_time_ms"]` for match timer.
  - **Mode `16` / `32` (AI Battle / CAHero):** spawns Human slots `0..3` (Player 1 + P2 if `is_2p` + occupied `2..3`) on the player team, and occupied AI slots `4..7` (`Character/N01..N19`, `ai_char_id`, `ai_level`) as AI bots on the opposing team with `CComponentAddOnAI` difficulty config.
  - **Classic / Default PvP (all other modes):** spawns Player 1 (`slot 0`), Player 2 (if `Session.is_2p`), and every occupied slot in `Session.room_slot_cosmetics[2..7]` with exact `char`, `nick`, `team_color_idx`, `cosmetics`, and `is_bot`. (If offline 1P starts Classic with all slots `2..7` empty, keeps optional 1 fallback bot ONLY when `spawn_p2_enabled` and no other slots are occupied, so quick-play/legacy tests stay intact.)

### 2. `CComponentAddOnAI` (`0xe43008`, ctor `0x7CADEE`, ID `1`) -> `Client/scripts/modes/c_component_addon_ai.gd` (`extends RefCounted`)
- Constants: `AI_STARTUP_DELAY_TICKS := 76` (`0x4C` @ `0x78499e`), `ACTION_MOVE_MASK := 0x0F`, `ACTION_BOMB := 0x10`, `ACTION_ITEM := 0x20`, `ACTION_STOP := 0x1000`, `ACTION_WAIT := 0x2000` (`0x7929E9`).
- Maps `ai_level` (`0..6`, rank index `0..5` via `CPrepareStrategyAIBattle.level_to_rank_index`) to bot behavior parameters (`think_interval_sec`, `bomb_cooldown_sec`, `aggression`, `dodge_skill`).

---

## Formulas and constants

- **AI Startup Delay (`0x78499e`):** `76` ticks (`0x4C`) × `30 ms` = `2.28 s`.
- **Match Duration (`0x70a6bc`):** `match_duration_ms = play_time_sec * 1000`; Monster maps read `CStageClearScript.options["play_time_ms"]`.
- **Spawn Lookup (`0x7223A1`):** `spawns[spawn_idx]` if `0 <= spawn_idx < spawns.size()` else `(0, 0)`.
- **StageClear AI-char exclusion (`0x6eb81c`):** `group_id == 95 && (char_id - 20) <= 19` -> skip spawn.
- **Exact `CAIBattleAbility::InitForLevel(level)` Table (`0x7883DA`, ramp formula `0x78916d..0x7891c1`):**
  - Ramp formula for any triple `(start, end, ramp_sec)`:
    `t = min(1.0, (30.0 * tick_count) / (1000.0 * ramp_sec))`, `value = start - (start - end) * t`.
  - Per-level exact entries (ordered by `LEVEL_ORDER_STANDARD = [0, 1, 6, 2, 3, 4, 5]`):
    - **Level `0`:** flags `{0,1,2,3}`, `ID 5=(4,1,200)`, `ID 6=(5,7,30)`, `ID 7=(5,7,2000)`, `ID 8=(30,10,2000)`
    - **Level `1`:** flags `{0,1,2,3,4}`, `ID 5=(10,3,60)`, `ID 6=(5,3,30)`, `ID 7=(5,4,1000)`, `ID 8=(30,10,1000)`
    - **Level `6`:** flags `{3,4}`, `ID 5=(11,5,60)`, `ID 6=(5,2,30)`, `ID 7=(4,3,800)`, `ID 8=(30,10,1000)`, `ID 10=20`, `ID 11=(0,1,-1)`
    - **Level `2`:** flags `{4}`, `ID 5=(12,8,60)`, `ID 6=(3,0,30)`, `ID 7=(3,2,500)`, `ID 10=50`, `ID 11=(0,1,-1)`
    - **Level `3`:** flags `{4}`, `ID 7=(2,1,100)`, `ID 9=50`, `ID 10=85`, `ID 11=(1,-1,-1)`
    - **Level `4` / `5`:** flags `{4}`, `ID 9=100`, `ID 10=100`, `ID 11=(1,-1,-1)` (0 artificial delay!)

---

## Flow / state machine

```text
PrepareStage (Start) -> Session snapshot (component_id, map, is_2p, room_slot_cosmetics[0..7])
  └── map_view.gd::_spawn_players(m)
        ├── Resolve effective mode (0x70C092) & spawn list (0x7223A1)
        ├── Slot 0: Player 1 (Session.selected_char, team_color_idx, cosmetics, mount)
        ├── Slot 1: Player 2 if Session.is_2p (else only fallback bot in PvP when slots 2..7 empty)
        ├── Slots 2..7: Spawn every occupied Session.room_slot_cosmetics[slot_i]
        │     ├── Mode 14/19: cap slots 0..3, skip AI-only chars 20..39 on group 95, no phantom bot
        │     └── Mode 16/32: slots 4..7 attach CComponentAddOnAI(ai_level) + 76-tick start delay
        ├── _spawn_monsters(m) -> if StageClearScript has play_time_ms > 0, override match timer
        └── Bind HUD portraits 0..7 to _players[0..N-1]
```

---

## Test vectors

| ID | Input | Expected Output | Source |
| :--- | :--- | :--- | :--- |
| `TV-SP1` | Classic (Mode `0`) with P1 + 3 configured bots in slots `2, 3, 5` | Spawns 4 players with exact `char`, `nick`, `team_color_idx`, `is_bot` (0 phantom `Bot Bazzi`) | Code-evidence (`0x6EB9A9`, `0x6EB788`) |
| `TV-SP2` | Monster/StageClear (Mode `14`, `MonBig01`) 1P solo | Spawns ONLY Player 1 + `BossTurtle` (0 `Bot Bazzi`); match timer == `120s` (`play_time_ms = 120000`) | Code-evidence (`0x70A647`, `0x6EB788`) |
| `TV-SP3` | AI Battle (Mode `16`) / CAHero (Mode `32`) with P1 + AI bots in slots `4, 5` (`ai_level = 0, 6`, `N01, N02`) | Spawns 3 bombers: P1 (human) + 2 AI bots (`N01`, `N02`) on opposing team with `ai_level` & `76`-tick startup delay | Code-evidence (`0x785845`, `0x784954`) |
| `TV-SP4` | `CGameStage::SetupComponents` (`0x70C092`) `group_id` overrides | `109->18`, `112->21`, `123->26`, `137->27`, `114->23`, `118/95->14`, `96->20` | Code-evidence (`0x70C092`) |
| `TV-SP5` | `CComponentAddOnAI` level scaling (`ai_level` in `[0, 1, 6, 2, 3, 4]`) | Monotonically faster `think_interval_sec` & shorter `bomb_cooldown_sec` along rank index `0..5` | Code-evidence (`0x7929E9`, `0x96F2AC`) |

---

## Functions covered

- `0x718AC8` (`CGameStage::InitGameContext`), `0x70A647` (`CGameStage::OnGameStart`), `0x70D493` / `0x70C092` (`CGameStage::SetupComponents`), `0x715C3A` (`CGameStage::SpawnPlayers`)
- `0x6EB9A9` (`CGameContext::MakeBombers`), `0x6EC1DA` (`CGameContext::SpawnAllBombers`), `0x6EB788` (`CGameContext::SpawnBomberAtSlot`), `0x6E5AC2` (`CGameContext::SetBomber`), `0x6E3D75` (`GetActiveSlotCount`), `0x7223A1` (`CPlayMap::GetSpawnPos`), `0x576FCD` (`CreateBomberForMode`)
- `0x785845` (`CAIBattleComponent`), `0x784954` (`CAIBattleComponent::Update` — `0x4C` startup delay & all-humans-dead event `6`), `0x78727A` (`CGOAIBattleBomber`), `0x7CADEE` (`CComponentAddOnAI` ID `1`), `0x7C0C5D` (`CComponentAddOnRevival` ID `6`), `0x7929E9` (`CAIPlayer::Update`), `0x7927C6` (`CAIPlayer::UpdateEvent`), `0x791E40` / `0x791CBC` (`CAIBattleBalancer`), `0x7883DA` (`CAIBattleAbility::InitForLevel`), `0x788366` / `0x78839F` / `0x789105` (ability ramp evaluation)

---

## UNKNOWN

None — `UNKNOWN-1` (`CAIBattleAbility` level `0..6` table) is fully resolved from `0x7883DA` (`CAIBattleAbility::InitForLevel`) and `0x789105` (linear time-ramp formula).
