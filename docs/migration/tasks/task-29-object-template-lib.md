# Task 29: Unified `CGameObjectTemplateLib` (`objecttable.json`) & `CBomberAttr` Cleanup

## Goal
Replace the 4 independent `JSON.parse_string()` parses of `Client/Assets/fx/ObjectTable/ObjectTable/objecttable.json` (`4.42 MB`) with a single shared `CGameObjectTemplateLib` static cache (`Client/scripts/object_table.gd`) matching `ca_unpacked.exe.i64`, allow `CGOBomberBase.load_bomber_states()` to accept `char_id: int` directly, remove the legacy `res://data/bomber_attr.json` read in `map_view.gd`, and sync the stale path in `docs/migration/specs/bomber_hierarchy.md`.

## Original Addresses & Classes in Scope
- **`CGameObjectTemplateLib`** (`TSingleton<CGameObjectTemplateLib>` @ `0xe30524`, RTTI `.?AVCGameObjectTemplateLib@@` @ `0xe30604`):
  - `0x5C689C` (`LoadODTHeader` — opens `"ObjectTable/ObjectTable"` once, builds name + offset table)
  - `0x5C7010` (`LoadNameTable` — opens `"ObjectTable/NameTable"` XML `ScriptObjectTemplateNames`)
  - `0x5C8694` (`GetTemplate` — cached lookup in `this+96`, lazy-loads `CGameObjectTemplate` `0xe30348`)
  - `0x5C8CCA` (`CreateTemplateBomber` — Bomber character template resolution)
  - `0x5C6D04` (`GetObjectNoFromObjName` — name -> object ID lookup)
  - `0x5C5965` (`GetObjName` — object ID -> name lookup)
- **`CGameObject::UpdateAnim`** (`0x58DF45` — reference only: delegates to active `CGameObjectTemplate` states)

## Expected Spec File
- `docs/migration/specs/object_template_lib.md` (short spec by `/analyst` covering `0x5C689C`, `0x5C7010`, `0x5C8694`, `0x5C8CCA`, `0x5C6D04`, `0x5C5965`, plus fixing stale `Client/data/objecttable.json` path in `docs/migration/specs/bomber_hierarchy.md`)

## Files Allowed to Edit (during `/porter` + `/godot-adapter`)
- `Client/scripts/object_table.gd` (new: `class_name CGameObjectTemplateLib extends RefCounted` static singleton cache; parses `res://Assets/fx/ObjectTable/ObjectTable/objecttable.json` and `res://Assets/fx/ObjectTable/NameTable/data.xml` at most once)
- `Client/scripts/objects/cgo_bomber_base.gd` (remove `_ensure_ot_loaded`/`_ot_char_cache`, delegate to `CGameObjectTemplateLib.get_bomber_states()`, accept `int` `char_id` or `String` `char_code` in `load_bomber_states()`)
- `Client/scripts/objects/cgo_boss_mon.gd` (remove `_ensure_mon_ot_loaded`/`_mon_ot_cache`, delegate to `CGameObjectTemplateLib.get_states()` & `get_nametable_names()`)
- `Client/scripts/objects/cgo_explosion.gd` (remove `JSON.parse_string(OBJECT_TABLE_PATH)`, delegate to `CGameObjectTemplateLib.get_states(FLAME_TEMPLATE_NAME)`)
- `Client/scripts/map_view.gd` (replace lines 197–203 `objecttable.json` parse with `CGameObjectTemplateLib`; replace lines 208–211 & 1436 `res://data/bomber_attr.json` + `_bomber_attrs` with `CBomberAttr.get_attr()`)
- `docs/migration/specs/bomber_hierarchy.md` (fix line 50 stale path `Client/data/objecttable.json` -> `Client/Assets/fx/ObjectTable/ObjectTable/objecttable.json`)
- `Client/tools/test_object_template_lib.gd` (new headless unit test)

## Acceptance Criteria
1. `objecttable.json` is parsed **at most once** per process across Bomber, Monster/Boss, Explosion/Flame, and MapView (`CGameObjectTemplateLib.get_load_count() == 1`).
2. `CGameObjectTemplateLib.get_bomber_states(key, variant)` and `CGOBomberBase.load_bomber_states(key, variant)` work with both `int` `char_id` (e.g. `0`, `1` via `CBomberAttr`) and `String` (`"C00"`, `"Character/C00"`).
3. Zero remaining direct `JSON.parse_string` calls on `objecttable.json` outside `Client/scripts/object_table.gd`, and zero reads of `res://data/bomber_attr.json` in `map_view.gd`.
4. All headless tests pass with 0 regressions:
   - `godot --headless --path Client --script res://tools/test_object_template_lib.gd`
   - `godot --headless --path Client --script res://tools/test_bomber_hierarchy.gd`
   - `godot --headless --path Client --script res://tools/test_bomb_objects.gd`
   - `godot --headless --path Client --script res://tools/test_airship_logic.gd`
   - `godot --headless --path Client --script res://tools/test_monster_arena.gd` (if present)

## Golden Test Cases Needed
- None (pure structural/cache refactor; existing `TV-B1..TV-B11`, `test_bomb_objects.gd`, and Monster tests cover exact runtime behavior).
