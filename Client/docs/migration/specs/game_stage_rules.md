# Game Stage Match Lifecycle & Match-End Rules (`CGameStage` + `CComponent` + `CDefaultComponent`)

> **Source of truth:** `AnalizeVNClient/ca_unpacked.exe.i64` (IDA Pro `idalib-mcp`, base `0x00400000`).
> **Rule:** Match lifecycle (timer, hurry-up, countdown SFX, team-survivor match-end check, post-match input lock / auto-rescue / dismount / cheer, and result display) is owned by `CGameStage` (`0xe2534c`) and delegated per mode to `CComponent` (`0xe239a8`) / `CDefaultComponent` (`0xe23988`) — NOT hardcoded 2P checks inside `CPlayMap` (`map_view.gd`).

## Behavior summary
1. **Match timer & Hurry-Up (`0x70A647`, `0x71E5B5`, `0x703F52`):**
   - `CGameStage::OnGameStart` (`0x70A647`) initializes `total_ms` (`this[4934] = sec * 1000`), `hurry_up_ms` (`this[4935] = sec * 1000`), and `elapsed_ms = 0` (`this[4936]`).
   - `CGameTimer::Update` (`0x71E5B5`):
     - When `remaining_ms < hurry_up_ms`: triggers `Game/HurryUp` banner (`0x586D6B`, SFX `64`) once (`this[97] = 1`).
     - When `remaining_ms <= 4000ms` (`0xFA0`): starts flashing timer digits (`0x5816EF`).
     - Countdown ticks for `10..1` seconds (`remaining_ms / 1000` in `1..10`): plays tick SFX `165` once per second for `10..5`s, and final countdown SFX `256` at `4`s.
   - `CGameStage::OnSuddenDeathHurryUp` (`0x703F52`, packet `159` in `0x71B631`): calls `sub_59F43A(bomber, 1, 30000)` on all bombers, spawns `Game/HurryUp` (`474`), and switches BGM to track `40`.
2. **Team-based Match-End Detection (`0x70B57D`):**
   - While match is running (`!is_match_over`, `sub_6E2007 == 0`) and not a single-player/exempt map:
     - Counts alive bombers grouped by `team_id` (`bomber + 156`, up to 12 teams).
     - **Classic win/draw trigger (`0x70B7C2`):** `alive_teams_count <= 1` (works identically for 2P, 4P, 8P, FFA, 2v2, 4v4) OR `remaining_ms <= 0` (time over -> Draw unless mode overrides).
     - Calls `CGameStage::NotifySurvivorMatchEnd` (`0x709969`) on surviving bombers.
3. **Mode Component Override & Survivor Handling (`0x709969`):**
   - First iterates `CGameStage::this[5413]` (`std::list<CComponent*>`), calling `component->vtable[+100](bomber)` (`on_pre_match_end_survivor`). If any component returns `true`, it takes ownership of match-end.
   - Default Classic fallback (`0x7099a5..0x709a2b`):
     - Locks player input (`this[4784]->vtable[+12](1)`).
     - If surviving bomber is trapped in a bubble (`vtable[+152]`), **auto-rescues** them (`vtable[+284](0, 0)`) so the winner never pops after winning.
     - Sends match-end event (`15`).
4. **Post-Match Sequence (`0x70B57D`, `0x7190C6`, `0x719C5D`, `0x6FCC69`, `0x708FFE`):**
   - Per-player end delay timer counts down -> locks input -> dismounts mounted bombers (`vtable[+220]` -> `vtable[+260]`) -> plays `Cheer` (`vtable[+272]`).
   - Displays Win / Lose / Draw banner (`0x7190C6`) and `CGOGameResultNew` scoreboard (`0x6FCC69`: `33` ticks delay -> ease-in slide `2 * (30 - (tick - 33))` -> auto-close when `30 * tick > display_ms`), then transitions back to room/lobby (`0x708FFE`).

## Class / state (original class -> Godot class)

### 1. `CComponent` (`0xe239a8`, vtable `0xc57154`) & `CDefaultComponent` (`0xe23988`, ctor `0x7DF28E`, vtable `0xc6afec`) -> `Client/scripts/modes/c_component.gd` & `c_default_component.gd`
- Virtual hooks:
  - `check_match_end(players: Array, remaining_ms: int) -> Dictionary`: returns `{"ended": bool, "result": String ("win"|"lose"|"draw"|""), "win_team": int, "reason": String ("elimination"|"time_over"|"")}`.
  - `on_pre_match_end_survivor(bomber: Node) -> bool` (`vtable[+100]` in `0x709969`): return `true` to override default survivor auto-rescue / cheer.
  - `CDefaultComponent` implements exact `0x70B57D` team counting (`alive_teams <= 1` -> winner is the sole surviving `team_id`, or `draw` if `0` alive teams or `remaining_ms <= 0`).

### 2. `CGameStage` (`0xe2534c`, vtable `0xc5556c`) -> `Client/scripts/modes/c_game_stage_controller.gd` (`extends RefCounted`)
- Pure headless-testable match lifecycle controller extracted from `map_view.gd`:
  - Fields: `total_ms: int`, `hurry_up_ms: int`, `elapsed_ms: int`, `hurry_up_triggered: bool`, `last_countdown_sec: int`, `match_over: bool`, `input_locked: bool`, `win_team: int`, `match_result: String`.
  - Methods:
    - `start_match(total_sec: int = 180, hurry_up_sec: int = 60) -> void` (`0x70A647`)
    - `step_timer(dt_ms: int) -> Dictionary` (`0x71E5B5`: returns `{hurry_up_now: bool, flash_digits: bool, countdown_sfx: int}`)
    - `evaluate_match_end(component: CComponent, players: Array, local_team_id: int, is_sandbox: bool = false) -> Dictionary` (`0x70B57D` + `0x709969`)
    - `apply_post_match_bomber_states(players: Array, win_team: int) -> void` (`0x709969` + `0x7190C6`: auto-rescue trapped winners, dismount mounts, cheer winners, lock input)

## Formulas and constants (with addresses)
- `TICK_MS = 30` (`0x6FCC69`: `30 * tick > display_ms`)
- `HURRY_UP_FLASH_MS = 4000` (`0xFA0` @ `0x71e640`)
- `COUNTDOWN_TICK_RANGE = 1..10` seconds (`a2 / 1000 - 1 <= 9` @ `0x71e69e`): `10..4s` -> SFX `165` (`Wave/Ntc_TimerGo`), `4s -> 3s` transition -> SFX `256` (`Wave/UI_MissionGameOverCount`)
- `HURRY_UP_SFX = 64` (`0x71e61a`), `SUDDEN_DEATH_BGM = 40` (`0x704002`), `SUDDEN_DEATH_DURATION_MS = 30000` (`0x703f93`)
- `RESULT_SLIDE_DELAY_TICKS = 33` (`0x21` @ `0x6fcc93`), slide step `max(1, 2 * (30 - (tick - 33)))` (`0x6fccce`)
- `MAX_TEAMS = 12` (`0x30` bytes = 12 ints zeroed in `0x70b6fb`)

## Flow / state machine
1. `start_match()` -> `match_over = false`, `input_locked = false`, `elapsed_ms = 0`, `hurry_up_triggered = false`.
2. Every tick: `step_timer(30)` -> emits `hurry_up_now` when `remaining_ms < hurry_up_ms`, `flash_digits` when `<= 4000ms`, `countdown_sfx` (`165` at 10..5s, `256` at 4s).
3. Every tick: `evaluate_match_end()` -> delegates to `component.check_match_end(players, remaining_ms)` -> on `ended == true`, locks input, auto-rescues trapped winning survivors (`0x709969`), dismounts mounts (`0x7190C6`), cheers alive winners, and returns `win`/`lose`/`draw` relative to `local_team_id`.

## Test vectors (code-evidence)
- **TV-GS1 (Classic 2v2 team elimination, `0x70B57D`):** 4 players (2 on team 0, 2 on team 1); killing 1 player on team 1 does NOT end match (`alive_teams == 2`); killing 2nd player on team 1 ends match (`alive_teams == 1`, `win_team = 0`, `result = "win"` for team 0).
- **TV-GS2 (0 alive teams / Time Over -> Draw, `0x70B7C2`):** all players dead (`alive_teams == 0`) OR `remaining_ms <= 0` with `alive_teams >= 2` -> `ended = true`, `result = "draw"`, `win_team = -1`.
- **TV-GS3 (Winner auto-rescue from bubble & mount dismount, `0x709969` / `0x7190C6`):** winning survivor is trapped in bubble (`in_bubble == true`) or mounted -> `apply_post_match_bomber_states` rescues bubble, dismounts mount, plays `cheer()`, and locks input.
- **TV-GS4 (Hurry-Up, 4s flash & 10..4s countdown SFX, `0x71E5B5`):** `total = 180s, hurry_up = 60s` -> crossing `59.97s` fires `hurry_up_now = true` once; crossing `10s..5s` emits SFX `165` once/sec; crossing `4s` emits `flash_digits = true` & SFX `256`.
- **TV-GS5 (Mode component override, `0x709969`):** custom `CComponent` overriding `check_match_end()` controls win/lose independently of Classic team count.

## Functions covered (address list)
- `0x70A647`, `0x70B57D`, `0x709969`, `0x703F52`, `0x704EA8`, `0x708FFE`, `0x7190C6`, `0x719C5D`, `0x71B631`, `0x71E5B5`, `0x6FCC69`, `0x73C60A`, `0x73C764`, `0x73C8E6`, `0x7DF1F2`, `0x7DF28E`, `0x7BF16D`

## UNKNOWN
- `sub_7190C6` lines 151..533 (extended reward/quest/HordeEvent UI layout for `CGOGameResultNew`): deferred to Result Scoreboard UI wave (`UNKNOWN`, non-blocking for match-end rule extraction).
- `sub_6DD49B` (per-map flag exempting certain bonus/tutorial maps from `alive_teams <= 1` elimination in `0x70b6e2`): `UNKNOWN` (mapped to `is_sandbox` / test-mode flag in offline Godot).
