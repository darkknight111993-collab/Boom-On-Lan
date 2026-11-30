# Task 14: Character State Sprite Resolution (`Ghost`, `Snow*`, `B01`, `C16-Attack`, `Z01-Stone`) & `game_stage` HUD Portraits

## Scope & Spec
- Spec: `docs/migration/specs/character_roster.md` (section **Character State Sprite Resolution Matrix**).
- Read-only assets: `Client/Assets/fx/Character/` (47 action groups, 2,186 folders).

## Files Allowed to Edit
- `Client/scripts/sprite_db.gd` (`get_character_frame`)
- `Client/scripts/map_view.gd` / `Client/scripts/screen.gd` (`game_stage` right-side HUD `Portrait` / `PortraitDie` rendering)
- `Client/tools/test_character_roster.gd` (add `TV-CR6` covering `Ghost`, `GhostInOut`, `SnowDying`, `SnowSpinDown`, `B01-WalkingDown`, `C16-Attack`, `Z01-Stone`, `Portrait` / `PortraitDie`)
- `docs/migration/parity_matrix.md` (+ `Client/docs/migration/parity_matrix.md`)

## Acceptance Criteria
1. `SpriteDB.get_character_frame()` resolves non-`_A/_B/_C` actions (`Ghost`, `GhostInOut`, `Attack`, `Flag`, `Locking`, `B01-Blink`, `B01-AttackB_*`) directly from `Client/Assets/fx/Character/` without falling back to `WalkDown`.
2. `SpriteDB.get_character_frame()` resolves shared `Snow*` actions (`SnowDying`, `SnowHit03`, `SnowSpinDown/Left/Right/Up`) from `Character/<action>_ALayerAdjust/Static` without prepending `<prefix>-`.
3. `B01` resolves `Walk*` -> `Walking*` cleanly.
4. `game_stage` HUD player list displays each player's `Portrait` (alive) and switches to `PortraitDie` (dead) using `Client/Assets/fx/Character/<prefix>-Portrait*`.
5. Headless tests (`test_character_roster.gd` `TV-CR1..TV-CR6`) and `scenes/game_stage.tscn` smoke test pass with 0 script errors.
