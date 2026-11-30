# Full Character Roster (`CBomberAttr` 41 Characters, `_A/_B/_C` Variants & Static-Only Rules)

> **Source of truth:** `AnalizeVNClient/ca_unpacked.exe.i64` (`0x97124a` `CBomberAttr::Load`, `0x5c9741` character sprite/layer loader) + decoded `Client/Assets/fx/Attr/BomberAttr/bomber_attr.json` (41 entries from `fx/Attr/BomberAttr`, mask `0x622E2740`) + `Client/data/objecttable.json` (173 `Character/*` entries).

## Behavior summary
1. **`CBomberAttr::Load` (`0x97124a`)** initializes **43 character slots** (`IDs 0..42`) from `Attr/BomberAttr` (`Client/Assets/fx/Attr/BomberAttr/bomber_attr.json`, 41 populated entries):
   - **`type = 0` (8 Free Base Characters, IDs `0..7`):** `C00`, `C01`, `C03`, `C05`, `C04`, `C06`, `C02`, `C07`.
   - **`type = 5` (2 Luxury Playable Characters, IDs `8..9`):**
     - `C08` (id `8`): `speed 6..10`, `bombs 2..9`, `power 1..7`, `extra [10, 100, 7]`
     - `C09` (id `9`): `speed 5..10`, `bombs 3..9`, `power 1..7`, `extra [9, 100, 7]`
     - *(Note: `Client/data/bomber_attr.json` previously had `C14`/`C15` stats pasted into `C08`/`C09` by mistake!)*
   - **`type = 2` (6 Shop/Special Playable Characters, IDs `10..15`):**
     - `C10` (id `10`): `speed 5..9`, `bombs 2..9`, `power 1..7`
     - `C11` (id `11`): `speed 5..9`, `bombs 2..8`, `power 1..9`
     - `C12` (id `12`): `speed 5..8`, `bombs 2..6`, `power 2..7`
     - `C13` (id `13`): `speed 6..10`, `bombs 2..8`, `power 1..8`
     - `C17` (id `14`): `speed 5..10`, `bombs 3..9`, `power 1..7`
     - `C18` (id `15`): `speed 6..10`, `bombs 2..9`, `power 2..8`
   - **`type = 1` (3 Hidden / Random-Rare Playable Characters, IDs `16..18`):**
     - `C14` (id `16`, Lodumani): `speed 6..9`, `bombs 3..9`, `power 3..7`
     - `C15` (id `17`, Santa): `speed 5..9`, `bombs 2..9`, `power 2..8`
     - `C16` (id `18`): `speed 5..9`, `bombs 2..9`, `power 2..8` (sets special flag `v63 = 1` at `0x5c9cd6`, has `C16-AttackLayer*`)
   - **`type = 3` (20 AI / NPC Bombers, IDs `20..39`):** `N01..N19` (IDs `20..38`) + `C15` NPC variant (ID `39`).
   - **`type = 4` (1 Zombie, ID `41`):** `Z01` (`speed 4..9`, `bombs 1..9`, `power 3..7`).
   - **`type = 6` (1 Boss Player, ID `42`):** `B01` (`speed 4..9`, `bombs 1..9`, `power 3..7`).
2. **Static-Only Render Rule (`0x5c9b5a..0x5c9d9c`):**
   - `Character/Z01`, `Character/N07`, `Character/N08`, `Character/N18`, `Character/B01`, and `Character/N19` bypass team-color `LayerAdjust` tinting and render `LayerStatic` only (`LABEL_94` -> `sub_A28F30`).
   - All other `C00..C18` and `N01..N06, N09..N17` render standard `LayerAdjust` (team-tinted) + `LayerStatic`.
3. **3-Part Composite Body Layers `_A` / `_B` / `_C` (`sub_58ED4D` @ `0x58ED4D` + visual check of `C02-Blink_A/B/C`):**
   - `_A`, `_B`, `_C` are **NOT** selectable skin variants — they are **3 simultaneous composite body layers** formatted together in `sub_58ED4D`:
     - `this + 120` = `"%s_A"` (`0x58edb7`): **Head / Face** (always drawn).
     - `this + 134` = `"%s_B"` (`0x58edd6`): **Body / Clothes** (drawn together with `_A`; hidden when a Cloth/Suit `AvatarDeco` replaces body).
     - `this + 148` = `"%s_C"` (`0x58edf1`): **Hat / Hood / Hair** (drawn together with `_A` + `_B`; hidden when a Hat/Hair `AvatarDeco` replaces headwear).
   - **10 split-part characters** require compositing `_B` + `_A` + `_C` together: `C02`, `C06`, `C08`, `C09`, `C10`, `C11`, `C12`, `C13`, `C17`, `C18`. Rendering only `_A` causes a floating head with missing body/hat!
4. **Exact Character Name Keys (`sub_652D7E` @ `0x652D82..0x653095` & `sub_970B60` @ `0x970B60`):**
   - `ID 0 (C00)` = `Dao` (Đầu Đinh / Dao), `ID 1 (C01)` = `Dizini` (Mật Ngọt), `ID 2 (C03)` = `Mos` (Thịt Mỡ / Mos), `ID 3 (C05)` = `Ethi` (Mọt Sách), `ID 4 (C04)` = `Marid` (Bé Bỏng), `ID 5 (C06)` = `Bazzi` (Nhanh Nhẩu), `ID 6 (C02)` = `Uni` (Mắt Xanh / Uni), `ID 7 (C07)` = `Kephi` (Khò Khò).
   - `ID 8 (C08)` = `Sue` (Thiên Sứ), `ID 9 (C09)` = `Hoou` (Tí Điệu).
   - `ID 10 (C10)` = **`LuxuryMarid`** (Bé Bỏng Cao Cấp), `ID 11 (C11)` = **`LuxuryKephi`** (Khò Khò Cao Cấp), `ID 12 (C12)` = **`SuperUni`** (Siêu Uni), `ID 13 (C13)` = **`LuxuryDao`** (Đầu Đinh Cao Cấp), `ID 14 (C17)` = **`SuperBazzi`** (Siêu Nhanh Nhẩu), `ID 15 (C18)` = **`SuperSue`** (Siêu Thiên Sứ).
   - `ID 16 (C14)` = `Lodumani` (Hải Tặc), `ID 17 (C15)` = `Santa` (Ông Già Noel), `ID 18 (C16)` = Hidden Event Character (`0x5c9cd6`).

## Class / state (original class -> Godot class)
- `CBomberAttr` (`0xe5471c`, `sub_97124A`) -> `Client/data/bomber_attr.json` (synced from `fx/Attr/BomberAttr/bomber_attr.json`, all 41 entries) + `Client/scripts/bomber_attr.gd`.
- `CGOBomber` sprite loader (`sub_5C9741`) -> `Client/scripts/objects/cgo_bomber.gd` (`char_variant: String = "A"`, `is_static_only_character(prefix) -> bool`).
- Shop / Prepare / Bot pool -> `Client/data/shop_catalog.json` (all 19 playable `C00..C18`), `Client/scripts/session.gd` (Random pool incl. `C16`, Bot pool using `N01..N19`), `Client/scripts/screen.gd` (Prepare slot preview with `_A/_B/_C` & Static-only support).

## Formulas and constants (with addresses)
- **`bombs_max` cap (`0x9714c5`):** `if bombs_max > 10: bombs_max = 10`.
- **Category start IDs (`0x971541..0x9715ba`):** Luxury (`type=5`) starts at `8`; Shop (`type=2`) starts at `10`; Rare (`type=1`) starts at `16`; NPC (`type=3`) starts at `20`.
- **Static-only set (`0x5c9b5a..0x5c9d9c`):** `{"Z01", "N07", "N08", "N18", "B01", "N19"}`.

## Test vectors (code-evidence)
- **TV-CR1 (`0x97124a`):** `bomber_attr.json` contains all 41 entries (`C00..C18`, `N01..N19`, `Z01`, `B01`) with exact `fx/Attr/BomberAttr` stats (`C08`: speed `6..10`, bombs `2..9`, power `1..7`; `C11`: speed `5..9`, bombs `2..8`, power `1..9`; `C18`: speed `6..10`, bombs `2..9`, power `2..8`; `bombs_max <= 10`).
- **TV-CR2 (`0x5c9b5a..0x5c9d9c`):** `is_static_only_character()` returns `true` for `Z01, N07, N08, N18, B01, N19` and `false` for `C00..C18` and `N01..N06`.
- **TV-CR3 (`objecttable.json`):** `CGOBomber.load_bomber_states("C11", "B")` and `load_bomber_states("C18", "C")` load valid walk/blink/die states, and fallback cleanly to `"A"` for characters without `_B`/`_C` (e.g. `C00`).
- **TV-CR4 (Shop & Bots):** All 19 playable `C00..C18` exist in `shop_catalog.json` and can be equipped; bot spawner can select from `N01..N19`.

## Character State Sprite Resolution Matrix (`Client/Assets/fx/Character/` — 47 action groups)

| Group | Real folder pattern in `Client/Assets/fx/Character/` | Current `SpriteDB.get_character_frame()` status | Required fix / wiring |
| :--- | :--- | :--- | :--- |
| **Core 11 states** (`Walk*`, `Ride*`, `Start`, `Blink`, `Hurrah`, `Throw`, `Dril`, `SlideJump`, `SlideRide`, `Die`, `Faint`) | `<prefix>-<action>_[B/C/A]Layer(Adjust/Static)` (and `<prefix>-Die/FaintLayer*`) | **Working** for `C00..C18`, `N01..N19` | Keep; `hide_body`/`hide_hat` supported |
| **`Ghost` & `GhostInOut`** (76 + 76 folders) | `<prefix>-GhostLayer(Adjust/Static)`, `<prefix>-GhostInOutLayer(Adjust/Static)` (**no `_A/_B/_C`**) | **Broken** — falls back to `WalkDown` (`sprite_db.gd:198` only handles `Die`/`Faint`) | Add `Ghost`, `GhostInOut`, `Attack`, `Flag`, `Locking` to no-`_A/_B/_C` path check (or try `<prefix>-<action>Layer*` whenever `_A` is missing) |
| **Shared `Snow*` states** (`SnowDying`, `SnowHit03`, `SnowSpinDown/Left/Right/Up` — 12 folders) | `Character/<action>_ALayer(Adjust/Static)` (**shared, no `<prefix>-`**) | **Broken** — prepends `<prefix>-` so falls back to `WalkDown` | When `action.begins_with("Snow")`, resolve `Character/<action>_ALayerAdjust/Static` directly |
| **`B01` (IamBoss) special actions** | `B01-BlinkLayerStatic` (no `_A`), `B01-WalkingDown/Left/Right/Up_ALayerStatic`, `B01-LockingLayer*`, `B01-AttackB_*LayerStatic`, `B01-BeforeAttackBLayerStatic`, `B01-Jump_*_ALayerStatic`, `B01-HurrahWin_ALayerStatic` | **Partial** — `Blink` (no `_A`) & `Walk*` vs `Walking*` mismatch | Support no-`_A` fallback (`<prefix>-<action>Layer*`) and `Walk*` -> `Walking*` fallback for `B01` |
| **HUD Portraits** (`Portrait` & `PortraitDie` — 89 + 89 folders) | `<prefix>-Portrait_ALayerStatic` (+ `_CLayer*`), `<prefix>-PortraitDie_ALayerStatic` | **Not wired** in `game_stage` right-side 8-slot player list | Wire `Portrait` (alive) / `PortraitDie` (dead) into `game_stage` HUD player slots |
| **Mode / Character-specific** | `C16-AttackLayer*`, `C12-FlagLayer*`, `Z01-Stone_ALayerStatic`, `bula`/`bula_ani`, `remain_aft01..04` | **Not wired** yet | Covered once `Attack`/`Flag`/`Stone` resolve cleanly in `SpriteDB`; `bula` & `remain_aft` deferred to Bula/Speed-trail tasks |

### Detailed Frame Tables for `Character/B01_A` & `Character/Bula` (`objecttable.json`)
- **`Character/B01_A` (`id=54`, 90 states — shares `CGOBomberBase` state indices):**
  - `00 Blink`: `B01-Blink_A` (`5×5t`); `01 Die`: `B01-Die` (`16×5t`); `02 Faint`: `B01-Faint` (`[0,4],[1,4],[3,4],[4,4]`); `03 Hurrah`: `B01-Hurrah_A` (`2×6t`).
  - `12..15 Stop` / `20..23 Walk`: `B01-WalkingLeft/Up/Right/Down_A` (`5×3t`); `25 Locked In`: `B01-Locking` (`35×5t`).
  - `31..34 Jump`: `B01-Jump_Left/Up/Right/Down_A` (`[0,2],[1,2],[2,12/8],[3,4],[4,4],[5,4]`).
  - `76..79 BeforeAttack`: `B01-BeforeAttackB_A` (`8×4t`); `82..85 RollAttack`: `B01-AttackB_Left/Up/Right/Down_A` (`[0,5],[1,4],[2,3],[3,4],[4,4]`).
  - `80..81 Snow Locked In`: shared `Character/SnowHit03_A` (`4×4t`) & `Character/SnowDying_A` (`8` frames, last `-1` hold).
  - `B01_Display_A`: `B01-BlinkDisplay_A` (`9` frames); `B01_Portrait_A`: `Default` (`B01-Portrait_A`, `7` frames, `[0,160]` blink hold) & `Die` (`B01-PortraitDie_A`, `10` frames).
- **`Character/Bula` (3 states, Bula mode):**
  - `[0] 00 Empty`: `Character/bula_ani` (`[[5, 1]]`); `[1] 01 Edible`: `Character/bula_ani` (`[[0, 1]]`); `[2] 02 Eaten`: `Character/bula_ani` (`[[0,3],[1,2],[2,4],[3,2],[4,2],[5,1]]`).

## Functions covered (address list)
- `0x97124a` (`CBomberAttr::Load` — 43-slot `Attr/BomberAttr` binary table loader)
- `0x5c9741` (`CGOBomber` character layer & static-only / `C16` flag loader)
- `0x58ed4d` (`CGOBomber` 3-part composite `_A`/`_B`/`_C` layer formatter)
- `0x652d7e` (Character ID `0..17` -> canonical name & `Etc/SelChara*` icon table)
- `0x970b60` (Luxury/Super character ID `8..15` -> base character ID map)

## UNKNOWN
- None (all 41 character stats, IDs, types, static-only flags, and `_A/_B/_C` sprite sets are verified from `0x97124a`, `0x5c9741`, `fx/Attr/BomberAttr/bomber_attr.json`, and `objecttable.json`).
