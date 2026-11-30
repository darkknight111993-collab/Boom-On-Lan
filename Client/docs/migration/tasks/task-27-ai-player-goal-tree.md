# Task 27: AI Player Goal-Tree Brain & Battle Component (`CAIPlayer`, `CGridMan`, `CAIGoal*`, `CAIBattleComponent`, `CAIMonsterAdapter`)

## Goal
Replace the heuristic `_update_bot()` in `map_view.gd` with the pure, headless-testable Crazy Arcade AI Goal-Tree architecture (`CAIPlayer` / `CAIBattlePlayer`, `CGridMan`, `CAIBattleBalancer`, `CAIGoalThink` + 5 `CAIGoal*Evaluator` + 14 `CAIGoal*` leaf/composite goals, `CAIBattleComponent`, and `CAIMonsterAdapter`), wiring it cleanly into both AI Battle (`ComponentID = 16`), CAHero (`ComponentID = 32`), and any Monster/NPC adapter path used by `CA.exe`.

## Prerequisite
- Task 13 (`CMonsterComponent` + `CPatternHandler*` — Verified).
- Task 21 (`CPrepareStrategyAIBattle` / `CPrepareStrategyCAHero` — Verified).
- Task 25 (`CComponentAddOnAI` + `CAIBattleAbility` level `0..6` table + Prepare → GameStage spawn — Verified).

## Expected Spec
- `docs/migration/specs/ai_player_goal_tree.md` (+ mirror `Client/docs/migration/specs/ai_player_goal_tree.md`) — to be authored by `/analyst`.

## Scope (IDA Addresses in `AnalizeVNClient/ca_unpacked.exe.i64`)
- **Mode Component & Adapters:**
  - `CAIBattleComponent` (RTTI `0xe25ab8`, ctor `0x785845`, `Update` `0x784954`)
  - `CAIBattleBalancer` (RTTI `0xe41cf8`, `0x7920B4`, `0x791E40`, `0x791CBC`)
  - `CAIMonsterAdapter` (RTTI `0xe41304`) — verify whether Monster Arena / AI Battle share goal-tree adapters
  - `CComponentAddOnRevival` (RTTI `0xe23f20`, ctor `0x7C0C5D`, ID `6`)
- **Core AI Player & Grid:**
  - `CAIPlayer` (RTTI `0xe422a4`, `Update` `0x7929E9`, `UpdateEvent` `0x7927C6`)
  - `CAIBattlePlayer` (RTTI `0xe41ebc`)
  - `CGridMan` (RTTI `0xe422bc`, ctor `0x799BB2`) — danger/walkability/escape grid
- **Goal-Tree Hierarchy (`CAIGoal` `0xe41efc` → `CAIGoalComposite` `0xe41f14`):**
  - Root: `CAIGoalThink` (`0xe421e8`)
  - Evaluators (`CAIGoalEvaluator` `0xe41fb0`): `BlockBreak` (`0xe41fd0`), `Fight` (`0xe41ffc`), `MoveAside` (`0xe42020`), `PushBlock` (`0xe42048`), `GetItem` (`0xe42070`)
  - Goals: `AvoidStalker` (`0xe41f34`), `BlockBreak` (`0xe41f58`), `Bomb` (`0xe41f78`), `Escape` (`0xe41f94`), `Fight` (`0xe42098`), `GetItem` (`0xe420b4`), `Move` (`0xe420d4`), `MoveAside` (`0xe420f0`), `MoveOneDir` (`0xe42110`), `Provocation` (`0xe42130`), `PushBlock` (`0xe42154`), `Save` (`0xe42174`), `Stupid` (`0xe42190`), `Wait` (`0xe42204`)

## Files Allowed to Edit (during `/porter`)
- `Client/scripts/ai/c_grid_man.gd` (new: `CGridMan` pure danger/path grid)
- `Client/scripts/ai/c_ai_goal.gd` (new: `CAIGoal`, `CAIGoalComposite`, `CAIGoalThink`, 5 evaluators, 14 goals)
- `Client/scripts/ai/c_ai_player.gd` (new: `CAIPlayer`, `CAIBattlePlayer`, `CAIBattleBalancer`, `CAIMonsterAdapter`)
- `Client/scripts/modes/c_ai_battle_component.gd` (new: `CAIBattleComponent` extending `CComponent`, registering modes `16` & `32`)
- `Client/scripts/modes/c_component.gd` (register `CAIBattleComponent`)
- `Client/scripts/map_view.gd` (delegate `_update_bot()` to `CAIPlayer.update()` action bitmask `0x7929E9`)
- `Client/tools/test_ai_player_goal_tree.gd` (new headless test `TV-AI1..TV-AI6`)

## Acceptance Criteria
1. **TV-AI1:** `CGridMan` computes exact danger, safe-escape, and walkable cells without touching the scene tree.
2. **TV-AI2:** `CAIGoalThink` evaluates all 5 `CAIGoal*Evaluator` priorities and dispatches `Escape`, `Save`, `Fight`, `BlockBreak`, `PushBlock`, `GetItem`, `AvoidStalker`, `Provocation`, `Stupid`, `Wait` deterministically.
3. **TV-AI3:** `CAIPlayer.update()` emits exact `0x7929E9` action bitmasks (`0x0F` move dir, `0x10` bomb, `0x20` item, `0x1000` stop, `0x2000` wait) gated by `CAIBattleAbility` (`0x7883DA`) & `CAIBattleBalancer`.
4. **TV-AI4:** `CAIMonsterAdapter` behavior matches IDA evidence (wired if active in `CA.exe`, or documented if unused/specialized).
5. **TV-AI5:** `map_view.gd::_update_bot()` delegates cleanly to `CAIPlayer` with 0 regressions across `test_prepare_to_gamestage_spawn.gd` and `test_monster_arena.gd`.
6. **TV-AI6:** Headless `test_ai_player_goal_tree.gd` passes cleanly.

## Golden Cases Needed
- Record 1 short AI Battle (Lv 0 vs Lv 5) clip in `ca.exe` showing: (1) 2.28s start freeze, (2) Lv 0 `CAIGoalStupid` / hesitation vs Lv 5 instant escape + needle/shield/spring, (3) Idol `CAIGoalAvoidStalker` retreat when Stalker appears.
