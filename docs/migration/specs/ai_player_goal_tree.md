# AI Player Goal-Tree Brain & Battle Component (`CAIPlayer`, `CGridMan`, `CAIGoal*`, `CAIBattleComponent`, `CAIMonsterAdapter`)

> **Source of truth:** `AnalizeVNClient/ca_unpacked.exe.i64` (IDA Pro `idalib-mcp`, base `0x00400000`).
> **Prerequisites:** `docs/migration/specs/prepare_to_gamestage_spawn.md` (Task 25: `CAIBattleAbility` level `0..6` table @ `0x7883DA`), `docs/migration/specs/monster_arena_npcs.md` (Task 13).

---

## Behavior summary

1. **Two Distinct AI Bridges (`CAIBattleComponent` vs `CAIMonsterAdapter`):**
   - **`CAIBattleComponent`** (`0x785845`, RTTI `0xe25ab8`, vtable `0xc5ff9c`): owns `CGridMan` (`0x799BB2`, 76B), `CAIBattleBalancer` (`0x7920B4`, 16B), `CComponentAddOnRevival` (`0x7C0C5D`, ID `6`), and the list of `CAIBattlePlayer` (`0xe41ebc`, ctor `0x786401`) instances for Mode `16` / `32` AI bots.
     - `Update` (`0x784954`): freezes AI during the first `76` ticks (`0x4C` × `30 ms` = `2.28 s`). Once active, ticks all `CAIBattlePlayer`s (`0x786118`), checks if `alive_humans == 0` (sends Event `6` via `0x786125`), flushes bomb placements (`0x7860CC`), and updates `CAIBattleBalancer` (`0x791E40`).
   - **`CAIMonsterAdapter`** (`0x757552`, RTTI `0xe41304`, vtable `0xc5ade8`, called from `0x7BE8B4`): bridges Monster Arena NPCs to **`CAIPlayer`** (`0x79267E`, 96B), gated strictly by **`sub_7BD3D0(npc_type)` = `npc_type >= 29 && npc_type <= 30`** (`CGONpcCaptainBomber` / bomber-style NPCs). All other 46 Monster `NpcType`s use `CPatternHandler*` (Task 13).

2. **`CGridMan` (`0x799BB2`, RTTI `0xe422bc`, vtable `0xc61288`):**
   - Pure grid model tracking walkable tiles, boxes, items, and active bombs (`sub_79A241` adds bomb + propagates blast danger timeline and increments generation counter `this[5]`).
   - **`IsCellInDanger` (`0x798FFE` -> `0x798E02`):** intersects the bomber's pixel AABB against up to 4 overlapping `40×40` cells, sums intersection area with every unsafe cell (`!sub_794CB3`), and flags danger ONLY when **`unsafe_overlap_area >= 2 * w * h / 3`** (≥ 2/3 of hitbox area).

3. **`CAIPlayer` (`0x7929E9`, RTTI `0xe422a4`) & Event Dispatcher (`0x7927C6`):**
   - `Update` (`0x7929E9`): skips if dead/inactive/frozen; runs `UpdateEvent` (`0x7927C6`), then calls `CAIGoalThink::Process(&action_mask)` (`vtable[+12]` = `0x790E77`).
   - **Action bitmask (`v14` @ `0x792a4d..0x792b4a`):**
     - `v14 & 0x2000`: wait/freeze (suppresses all actions)
     - `v14 & 0x0F` in `1..4`: move in direction `(v14 & 0x0F) - 1` (`0=L, 1=U, 2=R, 3=D`)
     - `v14 & 0x1000` (when move == 0): explicit stop
     - `v14 & 0x10`: place bomb (gated by bomb cooldown timer `this+72` & `this+60`)
     - `v14 & 0x20`: use active item (`vtable[+116]`)
   - **`UpdateEvent` (`0x7927C6` -> `CAIGoalThink::HandleMessage` `0x790C15`):**
     - **Event `1` (`OnEventDanger`, `0x78F854`):** `IsCellInDanger` (`0x792238`) triggers `CAIGoalEscape` (`0x78B642`, goal ID `5`) pushed to front (unless `EventManyBombs` `sub_789105` blocks it).
     - **Event `3` (`0x790733`):** every `> 33` ticks (`0x21`, ~1 s), checks path validity (`0x79AC4A`); if blocked, re-arbitrates.
     - **Event `4` (`EventManyBombs`, `0x7907AF`):** when `sub_789105` fires and Ability `5` is enabled (low levels), clears stack and pushes `CAIGoalStupid` (`0x78F22E`, goal ID `9`).
     - **Event `5` (`0x78F3D1`):** when Ability `12` is enabled (Special Event NPCs) and `rand() % 100 < ab[12].start`, pushes `CAIGoalProvocation` (`0x78EB5D`, goal ID `16`, duration `ab[12].ramp / 30` ticks).
     - **Event `6` (`0x790829`):** all humans dead -> overrides `CAIBattleAbility` to easy/stupid parameters (`ID 5=(4,1,200)`, `ID 6=(7,7,1)`, `ID 7=(5,7,2000)`, `ID 8=(90,10,2000)`, `ID 11=0`) and pushes `CAIGoalStupid` (`0x78F22E`).
     - **Event `7` (`0x790932`) / Event `8` (`0x7909AC`):** Stalker/Santa appear -> clears stack, searches escape path (mode `9`), pushes `CAIGoalAvoidStalker` (`0x78B0B9`); on end -> clears stack and pushes `CAIGoalMoveAside` (`0x78E993`).

4. **`CAIGoalThink` (`0x791166`, `0x790E77`, `0x7903CB`) & 5 Evaluators:**
   - **Per-tick survival checks inside `CAIGoalThink::Process` (`0x790E77`):**
     - `sub_790CB5`: if not shielded, Ability flag `4` enabled, and `CGridMan::IsCellInDanger` -> auto-use `"Item/Shield"`.
     - `sub_790D50`: if trapped in bubble, Ability flag `4` enabled, and (enemy within 3 tiles `0x79AA0D` OR bubble remaining ticks < threshold) -> auto-use `"Item/ItemNiddle"`.
     - `sub_78F3A5`: checks teammate rescue (`CAIGoalSave`, `0x78EE20`).
   - **Arbitration (`CAIGoalThink::AddNextSubgoal`, `0x7903CB`):** when no active subgoal remains, scores all registered evaluators (`vtable[+8]`), picks the highest positive score:
     - `CAIGoalFightEvaluator` (`0x78CD7D`, ID `2`, skipped if `sub_6E2000 == 1`): `0` if at bomb cap or no enemy path; else `rand(25..45)` with Ability flag `0`, else `rand(35..55)` -> `CAIGoalFight` (`0x78DB22`).
     - `CAIGoalGetItemEvaluator` (`0x78D754`, ID `3`, skipped in Tutorial `a6 == 15`): ignores item types `{7, 8, 11}`; `rand(30..50)` for priority items (when Ability flag `2` absent), else `rand(20..40)` for any edible item -> `CAIGoalGetItem` (`0x78DE14`).
     - `CAIGoalBlockBreakEvaluator` (`0x78CCB9`, ID `4`): `0` if at bomb cap or no box path; `rand(20..40)` if path len `<= 5`, else `rand(10..30)` -> `CAIGoalBlockBreak` (`0x78B272`).
     - `CAIGoalMoveAsideEvaluator` (`0x78CE49`, ID `7`): `rand(5..30)` with Ability flag `1`, else `rand(5..15)` -> `CAIGoalMoveAside` (`0x78E993`), OR if consecutive move-aside count `>= limit` (`6` if `sub_96EFBA(char_id, 1)` else `3`) and cell safe for `5` ticks (`0x799565`), pushes `CAIGoalWait` (`0x7916D4`, duration `(rand() % 800 + 100) / 30` ticks, ID `13`).
     - `CAIGoalPushBlockEvaluator` (`0x78CED8`, ID `8`): `rand(1..10)` if pushable box path found -> `CAIGoalPushBlock` (`0x78ED6F`).

---

## Class / state (original class (inferred) -> Godot class)

| Original Class | RTTI / Vtable | Target Godot File / Class | Key Fields & Methods (with addresses) |
| :--- | :--- | :--- | :--- |
| `CGridMan` | `0xe422bc` / `0xc61288` | `Client/scripts/ai/c_grid_man.gd` (`CGridMan`) | `cols`, `rows`, `danger_grid`, `bomb_gen`; `0x799BB2` ctor, `0x79A241` add_bomb, `0x798FFE`/`0x798E02` `is_hitbox_in_danger` (≥ 2/3 overlap), `0x79AC4A` path check |
| `CAIGoal` / `CAIGoalComposite` | `0xe41efc` / `0xe41f14` | `Client/scripts/ai/c_ai_goal.gd` (`CAIGoal`, `CAIGoalComposite`) | `goal_id`, `status` (`0=inactive, 1=active, 2=completed, 3=failed`), `subgoals: Array[CAIGoal]`; `0x789C68` ctor, `0x789CE3` process_subgoals, `0x789A2C` add_subgoal, `0x789A3F` push_front |
| `CAIGoalEvaluator` (5 subclasses) | `0xe41fb0..0xe42070` | `Client/scripts/ai/c_ai_goal.gd` | `Fight` (`0x78CD7D`, ID `2`), `GetItem` (`0x78D754`, ID `3`, skips `{7,8,11}`), `BlockBreak` (`0x78CCB9`, ID `4`), `MoveAside` (`0x78CE49`, ID `7`), `PushBlock` (`0x78CED8`, ID `8`) |
| `CAIGoalThink` | `0xe421e8` / `0xc60fc8` | `Client/scripts/ai/c_ai_goal.gd` (`CAIGoalThink`) | `evaluators`, `move_aside_streak`, `move_aside_limit` (`3` or `6`); `0x791166` ctor, `0x790E77` process (+ Shield `0x790CB5` & Needle `0x790D50`), `0x7903CB` arbitrate, `0x790C15` handle_message (`1..8`), `0x7913BB` search_path |
| 14 `CAIGoal*` leaf/composite goals | `0xe41f34..0xe42204` | `Client/scripts/ai/c_ai_goal.gd` | `Fight` (`0x78DB22`/`0x78DA1C`, ID `2`), `GetItem` (`0x78DE14`/`0x78DCC5`, ID `3`), `BlockBreak` (`0x78B272`/`0x78B179`, ID `4`), `Escape` (`0x78B642`/`0x78B95F`, ID `5`), `Save` (`0x78EE20`/`0x78EF70`, ID `6`), `MoveAside` (`0x78E993`/`0x78E8B4`, ID `7`), `PushBlock` (`0x78ED6F`/`0x78ECF3`/`0x78EC92`, ID `8`), `Stupid` (`0x78F22E`/`0x78F146`, ID `9`), `AvoidStalker` (`0x78B0B9`/`0x78A14D`, ID `10`), `Wait` (`0x7916D4`/`0x79176A`, ID `13`), `Provocation` (`0x78EB5D`/`0x78EBD9`/`0x78EBF3`, ID `16`), `Bomb` (`0x78B43B`), `Move` (`0x78E5BC`), `MoveOneDir` (`0x78EAA9`) |
| `CAIPlayer` / `CAIBattlePlayer` | `0xe422a4` / `0xe41ebc` | `Client/scripts/ai/c_ai_player.gd` (`CAIPlayer`, `CAIBattlePlayer`) | `grid_man`, `think: CAIGoalThink`, `ai_level`, `bomb_ready_tick`, `path_check_tick`; `0x7929E9` update (returns action bitmask), `0x7927C6` update_event |
| `CAIBattleBalancer` | `0xe41cf8` | `Client/scripts/ai/c_ai_player.gd` (`CAIBattleBalancer`) | `0x7920B4` ctor, `0x791E40` update, `0x791CBC` per-player balance check (goals `4` & `7`) |
| `CAIMonsterAdapter` | `0xe41304` / `0xc5ade8` | `Client/scripts/ai/c_ai_player.gd` (`CAIMonsterAdapter`) | `0x757552` ctor, `0x7BE8B4` attach to `CGONpcObject` when `npc_type in [29, 30]` (`0x7BD3D0`) |
| `CAIBattleComponent` | `0xe25ab8` / `0xc5ff9c` | `Client/scripts/modes/c_ai_battle_component.gd` (`CAIBattleComponent`) | `extends CComponent` (modes `16`, `32`); owns `CGridMan`, `CAIBattleBalancer`, `ai_players`, `startup_ticks` (`0x4C` = 76), `all_humans_dead`; `0x785845` ctor, `0x784954` update |

---

## Formulas and constants (with addresses)

- **Startup freeze (`0x78499e`):** `76` ticks (`0x4C`) × `30 ms` = `2.28 s`.
- **Hitbox danger overlap (`0x798E02` @ `0x798fb5`):** `unsafe_area >= 2 * w * h / 3`.
- **Path re-check interval (`0x7927C6` @ `0x792834`):** `> 33` ticks (`0x21`, ~1.0 s).
- **Move-aside streak cap (`0x791166` @ `0x791382`, `0x7903CB` @ `0x790552`):** `6` if `sub_96EFBA(char_id, 1)` else `3`; Wait duration `(rand() % 800 + 100) / 30` ticks (`3..30` ticks).
- **GetItem excluded types (`0x78D45B`):** `{7, 8, 11}`.
- **Auto-Needle enemy proximity (`0x790D50` @ `0x790dbd`):** `<= 3` tiles.
- **Monster AI adapter filter (`0x7BD3D0`):** `npc_type >= 29 && npc_type <= 30`.
- **Action bitmask (`0x7929E9`):** `0x0F` move (`1..4 -> dir 0..3`), `0x10` bomb, `0x20` item, `0x1000` stop, `0x2000` wait.
- **Evaluator desirability ranges:** Fight `25..45` (flag 0) / `35..55`; GetItem `30..50` (priority) / `20..40`; BlockBreak `20..40` (len `<= 5`) / `10..30`; MoveAside `5..30` (flag 1) / `5..15`; PushBlock `1..10`.
- **Space-time cell safety (`CGridCell::IsSafe`, `0x794CB3` -> `0x793E62`):**
  - Active flame (`flame_start_tick != 0`): unsafe if `enter_tick < flame_start_tick + 26` (penalty `5 * (flame_start_tick - enter_tick + 26)`).
  - Bomb blast (`bomb_place_tick != 0`): unsafe if `exit_tick > bomb_place_tick + 40` (penalty `exit_tick - bomb_place_tick - 40`); bots may traverse a fresh bomb's ray while `exit_tick <= bomb_place_tick + 40`.
  - Solid/box tile (`kind == 2`): unsafe (penalty `1000`).
- **`CAIGoalMove` pixel arrival & 3-tick direction hysteresis (`0x78E2B3`, `0x788924`):**
  - Stuck timeout (`0x78e2dc`): abort (`return 0`) if `now_tick - last_waypoint_tick > 66` (`0x42` ticks = `1.98s`).
  - Arrival box (`0x78e45e..0x78e4a2`): `34×34 px` (`±17px`) on straight waypoints; **`14×14 px` (`±7px`)** at turns (`0x78DF45`), final exact-stop waypoint, or push-block mode.
  - Direction hysteresis (`0x788924`): keep previous direction `*a3` for up to `3` ticks (`*a4 < 3`) if still moving toward target pixel `a2`, else pick axis with larger `|delta|`.
- **Opportunistic mid-move bomb (`0x788EE0`):** gated by Ability `11` (`(ab11.mask & mode_bit) != 0`, `GetItem=1`, `Fight=2`, `MoveAside=4`), `remaining_bombs >= min_bombs` (`Fight=2`, `GetItem=1`, `MoveAside=1`), safe escape (`0x79942D`), 4-way intersection (`open_neighbors == 4`, `0x795781`) when `ab11.start != 0` (Lv 3..5), and `rand() % 100 < 50`.
- **Search timing jitter (`0x7900A8` + `0x78FE89` `"Threat Surrounded"`):** adds `±v8` ticks to `now_tick` before `SearchPath` (`0x7913BB`):
  - Ability `7` (`0x7900bf`): if enemy nearby, `v18 = ab7.delay_ms / 30`.
  - Ability `8` (`0x78FE89`, Lv0/1/6 only): if `safe_cnt + unsafe_cnt > 9`, `100 * safe_cnt < ab8.pct * (safe_cnt + unsafe_cnt)` (`< 30%` safe), and enemy within `ab8.dist` (`10` tiles, `0x78ff47`), adds `ab8.delay_ms / 30` (`66t` Lv0, `33t` Lv1/6). Randomly signed `+/-` (`0x790171`).

---

## Flow / state machine

```text
CAIBattleComponent::Update (0x784954)
 ├── if ++startup_ticks < 76: return (freeze)
 ├── for each CAIBattlePlayer -> CAIPlayer::Update (0x7929E9)
 │    ├── UpdateEvent (0x7927C6)
 │    │    ├── CGridMan::IsCellInDanger (>= 2/3 hitbox) -> Event 1 (CAIGoalEscape, front)
 │    │    ├── every > 33 ticks: path blocked -> Event 3 (re-arbitrate)
 │    │    ├── EventManyBombs (0x789105) -> Event 4 (CAIGoalStupid, low levels)
 │    │    └── Event 5 (Special NPC Provocation)
 │    ├── CAIGoalThink::Process (0x790E77)
 │    │    ├── if no active subgoal -> AddNextSubgoal (0x7903CB: score 5 Evaluators)
 │    │    ├── Process active subgoal -> emits action_mask (v14)
 │    │    ├── Auto-Shield (0x790CB5) if Ability 4 & in danger
 │    │    ├── Auto-Needle (0x790D50) if Ability 4 & trapped & (enemy<=3t or low timer)
 │    │    └── Check Save teammate (0x78F3A5)
 │    └── Apply action_mask: 0x2000 wait | 0x0F move | 0x1000 stop | 0x10 bomb | 0x20 item
 ├── if alive_humans == 0 -> Event 6 (nerf abilities + CAIGoalStupid)
 └── CAIBattleBalancer::Update (0x791E40)
```

---

## Test vectors (code-evidence)

- **TV-AI1 (`CGridMan::is_hitbox_in_danger`, `0x798E02`):**
  - Bomber hitbox `30×30` (area `900`) overlapping 1 unsafe cell by `600` px² (`>= 600` = 2/3) -> returns `true`; overlapping by `599` px² -> returns `false`.
- **TV-AI2 (`CAIGoalThink` 5 evaluators & arbitration, `0x7903CB`, `0x78CD7D..0x78D754`):**
  - With bombs at cap (`bombs_placed == bombs_cap`), `Fight` and `BlockBreak` both return `0`, so `GetItem` / `MoveAside` / `PushBlock` wins.
  - `GetItem` ignores item types `{7, 8, 11}`.
  - After `move_aside_limit` (`3`) consecutive `MoveAside` goals on a safe cell, `CAIGoalThink` pushes `CAIGoalWait` (ID `13`, `3..30` ticks).
- **TV-AI3 (`CAIPlayer::update` action bitmask & events, `0x7929E9`, `0x7927C6`, `0x790C15`):**
  - Standing in danger emits Event `1` -> pushes `CAIGoalEscape` (ID `5`) to front and outputs move direction `1..4` (`dir + 1`) toward nearest safe cell.
  - Event `7` (Stalker appear) clears stack and pushes `CAIGoalAvoidStalker` (never emits `0x10` bomb bit); Event `8` clears it and pushes `CAIGoalMoveAside`.
  - Event `6` (all humans dead) pushes `CAIGoalStupid` (ID `9`).
- **TV-AI4 (`CAIGoalThink` Auto-Shield & Auto-Needle, `0x790CB5`, `0x790D50`):**
  - Lv 3..5 bot (Ability flag `4`) in danger with Shield -> requests `"Item/Shield"`; trapped in bubble with enemy `<= 3` tiles away and Needle -> requests `"Item/ItemNiddle"`.
- **TV-AI5 (`CAIMonsterAdapter`, `0x757552`, `0x7BE8B4`, `0x7BD3D0`):**
  - `CAIMonsterAdapter.supports_npc_type(29) == true`, `supports_npc_type(30) == true`, `supports_npc_type(1) == false`, `supports_npc_type(31) == false`.
- **TV-AI6 (`CAIBattleComponent`, `0x785845`, `0x784954`):**
  - Ticks `1..75` keep AI frozen (`0x4C`); tick `76` enables AI updates; when `alive_humans == 0`, broadcasts Event `6` once (`all_humans_dead_sent = true`).

---

## Functions covered (address list)
- `CAIBattleComponent`: `0x785845`, `0x784954`
- `CAIPlayer` / `CAIBattlePlayer`: `0x7929E9`, `0x7927C6`, `0x792238`, `0x79222C`, `0x79267E`, `0x786095`, `0x786401`
- `CAIBattleBalancer`: `0x7920B4`, `0x791E40`, `0x791CBC`, `0x791959` (10s `0x2710` ms stuck-bot watchdog; `0x791B4E`/`0x791B72` stripped debug hooks)
- `CAIMonsterAdapter`: `0x757552`, `0x7BE8B4`, `0x7BD3D0`
- `CGridMan`: `0x799BB2`, `0x79A241`, `0x798FFE`, `0x798E02`, `0x79AC4A`
- `CAIGoalThink`: `0x791166`, `0x790E77`, `0x7903CB`, `0x790C15`, `0x7913BB`, `0x790CB5`, `0x790D50`, `0x78F854`, `0x7907AF`, `0x78F3D1`, `0x790829`, `0x790932`, `0x7909AC`
- `CAIGoal*Evaluator`: `0x78CDF7`/`0x78CE49` (`MoveAside`), `0x78CD2B`/`0x78CD7D` (`Fight`), `0x78CC67`/`0x78CCB9` (`BlockBreak`), `0x78D45B`/`0x78D754` (`GetItem`), `0x78CE86`/`0x78CED8` (`PushBlock`)
- `CAIGoal*` leaf/composite goals (all 14 `Process` bodies verified):
  - `AvoidStalker` (`0x78B0B9` ctor ID `10`, `0x78A14D` Process -> `ProcessSubgoals`)
  - `BlockBreak` (`0x78B272` ctor ID `4`, `0x78B179` Process -> `ProcessSubgoals`)
  - `Bomb` (`0x78B43B` Process: checks `placed < cap` & `0x78B3E6` safe-place -> `*a2 |= 0x10`, sets `status = 3`)
  - `Escape` (`0x78B642` ctor ID `5`, `0x78B95F` Process: Ability `6` hesitation `0x78B6AD` clears `*a2 &= ~0x0F`; on `status == 2` re-checks danger `0x78B82C` and loops if still unsafe)
  - `Fight` (`0x78DB22` ctor ID `2`, `0x78DA1C` Process -> `ProcessSubgoals` + opportunistic mid-move bomb `0x78D9AA` -> `0x788EE0(2, 2, 50)`)
  - `GetItem` (`0x78DE14` ctor ID `3`, `0x78DCC5` Process -> `0x78DC20` item-gone check + `ProcessSubgoals` + opportunistic bomb `0x78DC57` -> `0x788EE0(1, 1, 50)`)
  - `Move` (`0x78E5BC` Process: pops reached cells, emits `dir + 1` via `0x788924`, returns `3` on path exhausted / `2` on blocked)
  - `MoveAside` (`0x78E993` ctor ID `7`, `0x78E8B4` Process -> `ProcessSubgoals` + opportunistic bomb `0x78E842` -> `0x788EE0(1, 4, 50)`)
  - `MoveOneDir` (`0x78EAA9` Process: `*a2 |= (dir + 1) | 0x2000`)
  - `Provocation` (`0x78EB5D`/`0x78EBD9`/`0x78EBF3`, ID `16`: holds `ACTION_STOP = 0x1000` for `duration_ticks`, then returns `3`)
  - `PushBlock` (`0x78ED6F`/`0x78ECF3`/`0x78EC92`, ID `8`: spawns `CAIGoalMove` `0x78E6CD` mode `7` and delegates to `ProcessSubgoals`)
  - `Save` (`0x78EE20` ctor ID `6`, `0x78EF70` Process -> `ProcessSubgoals`, re-checks target still in bubble `0x78EE9C` on completion)
  - `Stupid` (`0x78F22E` ctor ID `9`, `0x78F146` Process -> `ProcessSubgoals`)
  - `Wait` (`0x7916D4` ctor ID `13`, `0x79176A` Process: leaves `*a2` untouched `0` while `now <= start + duration`, then sets `status = 3`)

---

## UNKNOWN
- None (all prior `UNKNOWN`s resolved from `0x791959`, `0x78ECF3`/`0x78EC92`, and `0x78EBD9`/`0x78EBF3`).
