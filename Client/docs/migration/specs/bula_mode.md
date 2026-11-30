# Bula Mode (`CBulaComponent`, `CGOBula`, `CGOInnerSoul`, `CGOOuterSoul`)

> **Source of truth:** `AnalizeVNClient/ca_unpacked.exe.i64` (`0x742F22` `CBulaComponent`, vtable `0xc57c54`, `0x743362`, `0x74368C`, `0x74398E`, `0x743AF8`, `0x744174`, `0x74431A`, `0x7444E3`, `0x745804`, `0x746906..0x746955`, `0x7479A1`) + `Client/data/objecttable.json` (`Character/Bula`).

## Behavior summary
1. **Mode ID & Respawn Rule (`0x742F22`, `0x74368C`, `0x744174`):**
   - `CBulaComponent` (`MODE_BULA = 2`, `sub_73D1FF(this, 2)`).
   - Eliminated players respawn after **`4,000 ms`** (`0x742FA5`) or **`6,000 ms`** (`0x742F9E`, when `sub_8DADA3()` is true), managed by respawn queue `this + 47158` (`sub_6D73FA` / `sub_6D7542`).
2. **3×2 Sub-Tile Bula Collectible Grid (`sub_743362` @ `0x743362`):**
   - Overlays a fine sub-grid (`3` sub-cols × `2` sub-rows per `40×40` map tile, max `45×26`, stride `160 B` per `CGOBula`, `7,200 B` per row) of `CGOBula` entities (`Character/Bula` `0x746955`, `Game/Bula` `0x746932`).
   - Sub-grid coordinates from bomber pixel `(px, py)`:
     - `sub_col = (px / 40) * 3 + ((px % 40) / 13) + 1` (`0x7433bd..0x7433e8`)
     - `sub_row = ((py - 34) / 20) + 1` (`0x7433cf..0x7433e7`)
   - Walking over an edible `CGOBula` (`sub_7469CF`) eats it (`sub_744C53`), plays `Character/Bula` state `02 Eaten` -> `00 Empty`, increments `team_score[team]` (`v1[team + 86]`), decrements `remaining_bula` (`v1[84]`), and plays `Wave/Obj_BulaTookHouse`.
3. **2 Patrol Hazards (`0x743AF8`, `0x74398E`, `0x7479A1`):**
   - **`CGOInnerSoul` (Mummy, sync type `1`, `Npc_BulaMummyCreate/Die`):** scales speed tier with `eaten_ratio + hurry_up`; when tier `>= 4`, plays `Wave/Ntc_BulaGhostWarning` (SFX `27`, `0x743d7d`). Touching an alive bomber traps/kills (`sub_71538D`).
   - **`CGOOuterSoul` (Bat, sync type `2`, `Game/BulaBat` @ `0x7479A1`, speed `70`, `Npc_BulaBatCreate/Die`):** follows map patrol paths (`sub_884EDC`). Touching an alive bomber traps/kills (`0x743c76`).
   - Both hazards are destroyed by water flames (`sub_74398E` -> `sub_74348E` -> `sub_88695D`).
4. **Mathematical Uncatchable-Lead & Win Rule (`sub_745804` @ `0x745804`, `0x7444E3`):**
   - Computes `best_score = max(team_score[t])` across active teams (`0..12`).
   - If `remaining_bula + team_score[t] < best_score` (`0x74591b`), team `t` is mathematically eliminated (`sub_742C62(..., 1)`).
   - Match ends when `remaining_bula == 0`, only one un-eliminated team remains, or timer expires (`this[47299] = 1` hurry-up -> `sub_7444E3` -> `sub_745ACC`).

## Class / state (original class -> Godot class)
- `CBulaComponent` (`0xe4084c`, vtable `0xc57c54`) -> `Client/scripts/modes/c_bula_component.gd` (`extends CComponent`, `MODE_BULA = 2`).
- `CGOBula` (`0xe40928`) -> lightweight sub-grid cell state (`0 = Empty`, `1 = Edible`, `2 = Eaten`) using `Character/bula_ani` frames.
- `CGOInnerSoul` (`0xe40894`) & `CGOOuterSoul` (`0xe408b0`) -> Mummy & Bat patrol hazards (reusable with `CGONpcBasicMon` / `Game/BulaBat`).

## Formulas and constants (with addresses)
- **Respawn delay (`0x742F9E`, `0x742FA5`):** `4000 ms` default, `6000 ms` alternate.
- **Sub-grid index (`0x7433bd..0x7433e8`):** `sub_col = (px / 40) * 3 + ((px % 40) / 13) + 1`, `sub_row = ((py - 34) / 20) + 1`.
- **Ghost warning threshold (`0x743d62`):** `speed_tier >= 4` triggers SFX `27` (`Ntc_BulaGhostWarning`).
- **Bat base speed (`0x747aa8`):** `70`.
- **Uncatchable lead (`0x74591b`):** `remaining_bula + team_score[t] < max_team_score`.

## Test vectors (code-evidence)
- **TV-BU1 (`0x743362`):** Bomber at `(px=53, py=54)` maps to `sub_col = 1*3 + (13/13) + 1 = 5`, `sub_row = ((54-34)/20) + 1 = 2`.
- **TV-BU2 (`0x744174` / `0x74368C`):** Eating an edible Bula decrements `remaining_bula` by 1 and increments `team_score[team]` by 1; dead bomber queues respawn for `4000 ms`.
- **TV-BU3 (`0x745804`):** With `team_score = {0: 10, 1: 4}` and `remaining_bula = 5`, team 1 has `5 + 4 = 9 < 10` -> flagged uncatchable (`eliminated = true`).

## Functions covered (address list)
- `0x742f22` (`CBulaComponent::CBulaComponent`), `0x743048`, `0x743362` (sub-grid eat), `0x74368c` (player died -> respawn queue), `0x74398e` (flame vs souls), `0x743af8` (soul speed/warning + bomber collision), `0x744174` (`OnTick`), `0x74431a` (match start / team register), `0x7444e3` (match end), `0x745804` (uncatchable lead check), `0x746906`/`0x746932`/`0x746955` (`CGOBula`), `0x7479a1` (`CGOOuterSoul` / `Game/BulaBat`).

## UNKNOWN
- Exact `sub_8DADA3()` condition that switches respawn time from `4000 ms` to `6000 ms` (likely map size / player count / special mode flag).
