# Object Animation Template Library (`CGameObjectTemplateLib`)

> **Source of truth:** `AnalizeVNClient/ca_unpacked.exe.i64` (IDA Pro `idalib-mcp`, base `0x00400000`) + decoded `Client/Assets/fx/ObjectTable/ObjectTable/objecttable.json` & `Client/Assets/fx/ObjectTable/NameTable/data.xml`.

## Behavior summary
1. **`CGameObjectTemplateLib`** (`TSingleton<CGameObjectTemplateLib>`, RTTI `0xe30524` / `0xe30604`) is the **single central repository** for all `ObjectTable` animation templates (Bombers, Monsters/Bosses, Bombs, Flames, Map Tiles, Items, FX).
2. **`LoadODTHeader` (`0x5C689C`)** opens `"ObjectTable/ObjectTable"` **once** at startup, validates each entry name length `< 0x80` (`128`), and populates the sequential name/offset table (`this[62]` count, `this+63` names, `this+67` offsets, `this+75` file buffer).
3. **`LoadNameTable` (`0x5C7010`)** opens `"ObjectTable/NameTable"` XML (`<NameTable><ScriptObjectTemplateNames><Desc name="..."/></ScriptObjectTemplateNames></NameTable>`), normalizes keys to lowercase (`sub_9917EF`), and stores the scriptable object template map at `this+79`.
4. **`GetTemplate` (`0x5C8694`)** looks up a template by name (with optional numeric suffix via `sub_5C59D6` when `a4 != -1`) in the shared cache (`this+96`), and on cache miss parses `CGameObjectTemplate` (`0xe30348`) from the preloaded ODT buffer and inserts it into the cache (`boost::shared_ptr<CGameObjectTemplate>` @ `0xe305a0`).
5. **`CreateTemplateBomber` (`0x5C8CCA`)** resolves and caches bomber templates (deduplicating by 13-slot cosmetic array `13 * 28 = 364` bytes + variant/tint `a5` @ `0x5c8dff` and `0x5c8f67`), delegating base animation state frames to `ObjectTable` entries (`Character/<prefix>_<variant>`).
6. **`GetObjectNoFromObjName` (`0x5C6D04`)** and **`GetObjName` (`0x5C5965`)** provide bidirectional `name <-> object_id` lookup backed by the single preloaded ODT table (with lowercase caching at `this+80`).
7. **`CGameObject::UpdateAnim` (`0x58DF45`)** advances animation ticks by calling the active `CGameObjectTemplate` vtable slot `+20` (`*v2 + 20`), meaning every `CGameObject` subclass shares one template source.

## Class / state (original class -> Godot class)

### `CGameObjectTemplateLib` (`0xe30604`) -> `Client/scripts/object_table.gd` (`class_name CGameObjectTemplateLib extends RefCounted`)
- Pure static cache (no `project.godot` autoload required; works identically in headless `--script` tests and runtime, matching `CBomberAttr` / `CTileInfo` / `CItemAttr` / `SoundTable`).
- Constants:
  - `const OBJECTTABLE_PATH := "res://Assets/fx/ObjectTable/ObjectTable/objecttable.json"`
  - `const NAMETABLE_PATH := "res://Assets/fx/ObjectTable/NameTable/data.xml"`
- Static fields:
  - `_loaded: bool = false`
  - `_load_count: int = 0` (test assertion: must remain `1` across all callers)
  - `_by_id: Dictionary = {}` (`int id -> Dictionary entry` from `objecttable.json`)
  - `_by_name: Dictionary = {}` (`String exact_name -> Dictionary entry`)
  - `_by_name_lower: Dictionary = {}` (`String lower_name -> Dictionary entry`)
  - `_nametable_loaded: bool = false`
  - `_nametable_names: Array[String] = []`
- Static methods:
  - `ensure_loaded() -> void` (`0x5C689C`): parses `OBJECTTABLE_PATH` at most once; populates `_by_id`, `_by_name`, `_by_name_lower`; increments `_load_count`.
  - `get_load_count() -> int`: returns `_load_count`.
  - `get_all_by_id() -> Dictionary`: ensures loaded and returns `_by_id`.
  - `get_by_id(obj_id: int) -> Dictionary` (`0x5C5965` backing): returns entry dict or `{}`.
  - `get_obj_name(obj_id: int) -> String` (`0x5C5965`): returns `str(entry.get("name", ""))`.
  - `get_id_by_name(obj_name: String) -> int` (`0x5C6D04`): case-insensitive lookup via `_by_name_lower`, returns `int(entry.get("id", -1))` or `-1`.
  - `get_by_name(obj_name: String) -> Dictionary` (`0x5C8694`): exact lookup in `_by_name`, fallback to `_by_name_lower` (normalizing `\` -> `/`).
  - `get_states(obj_name: String) -> Array` (`0x5C8694`): returns `states` `Array` of `get_by_name(obj_name)` (or `[]`).
  - `get_bomber_states(char_id_or_code: Variant, variant: String = "A") -> Array` (`0x5C8CCA`):
    - If `char_id_or_code` is `int` (or whole `float`), resolves `CBomberAttr.get_attr(int(char_id_or_code)).short_name`.
    - Otherwise strips leading `"Character/"` prefix from `str(char_id_or_code)`.
    - Normalizes `variant` to uppercase (default `"A"`).
    - Lookup order: `"Character/%s_%s"`, `"Character/%s_A"`, `"Character/%s"`, `"Character/C00_A"`.
  - `get_nametable_names() -> Array[String]` (`0x5C7010`): parses `NAMETABLE_PATH` once (`<Desc name="..."/>`) and returns `_nametable_names`.

### Consumer Refactors
- **`CGOBomberBase`** (`Client/scripts/objects/cgo_bomber_base.gd`):
  - Remove `OBJECTTABLE_PATH`, `_ot_char_cache`, `_ot_loaded`, `_ensure_ot_loaded()`.
  - `get_char_states(char_id_or_code: Variant, variant: String = "A") -> Array` delegates to `CGameObjectTemplateLib.get_bomber_states(char_id_or_code, variant)`.
  - `load_bomber_states(char_id_or_code: Variant, variant: String = "A") -> void` accepts both `int` `char_id` and `String` `char_code`.
- **`CGOBossMon`** (`Client/scripts/objects/cgo_boss_mon.gd`):
  - Remove `OBJECTTABLE_PATH`, `NAMETABLE_PATH`, `_mon_ot_cache`, `_mon_ot_loaded`, `_nametable_names`, `_ensure_mon_ot_loaded()`.
  - `get_nametable_names()` delegates to `CGameObjectTemplateLib.get_nametable_names()`.
  - `get_monster_ot_states(image_name: String)` delegates to `CGameObjectTemplateLib.get_states(image_name)`.
- **`CGOExplosion`** (`Client/scripts/objects/cgo_explosion.gd`):
  - Remove `OBJECT_TABLE_PATH` and direct `JSON.parse_string()` call; fetch `_flame_groups = CGameObjectTemplateLib.get_states(FLAME_TEMPLATE_NAME)`.
- **`MapView`** (`Client/scripts/map_view.gd`):
  - Remove `OBJECTTABLE_PATH` and lines 202–203 JSON parse; assign `_table = CGameObjectTemplateLib.get_all_by_id()`.
  - Remove legacy `res://data/bomber_attr.json` read (lines 208–211) and `_bomber_attrs` dict; pass `{}` at line 1436/1454 so `CGOBomber.setup()` uses `CBomberAttr.get_attr(char_code)` (which loads `Client/Assets/fx/Attr/BomberAttr/bomber_attr.json`) as the single source of truth.

## Formulas and constants (with addresses)
- Max ODT entry name length: `< 0x80` (`128` bytes) — `0x5C689C` @ `0x5c69bb`
- Cosmetic slot deduplication count in `CreateTemplateBomber`: `13` slots × `28` bytes (`std::string`) = `364` bytes — `0x5C8CCA` @ `0x5c8dff`, `0x5c8f67`
- `Tile` prefix length check (`strncmp(name, "Tile", 4)`): `4` — `0x5C8694` @ `0x5c88e3`, `0x5C8CCA` @ `0x5c9099`

## Flow / state machine
1. First caller (any of `MapView`, `CGOBomberBase`, `CGOBossMon`, `CGOExplosion`) calls any `CGameObjectTemplateLib` method -> `ensure_loaded()` parses `objecttable.json` once (`_load_count = 1`) and indexes `_by_id`, `_by_name`, `_by_name_lower`.
2. Subsequent callers hit in-memory dictionaries in O(1) without re-reading disk or re-parsing JSON.
3. Monster arena / NameTable callers trigger `get_nametable_names()` -> parses `NameTable/data.xml` once and caches `_nametable_names`.

## Test vectors (code-evidence)
- **TV-OTL1 (Single-parse guarantee, `0x5C689C`):** Calling `get_by_id(4)`, `get_states("Flame/Flame")`, `get_bomber_states(0)`, and `get_bomber_states("C01")` leaves `CGameObjectTemplateLib.get_load_count() == 1`.
- **TV-OTL2 (Bidirectional `id <-> name`, `0x5C5965` / `0x5C6D04`):** `get_obj_name(4) == "Bomb/BasicBomb"` and `get_id_by_name("Bomb/BasicBomb") == 4` and `get_id_by_name("bomb/basicbomb") == 4`.
- **TV-OTL3 (Bomber lookup by `int` ID and `String` code, `0x5C8CCA`):** `get_bomber_states(0)` (Bazzi / `C00`) and `get_bomber_states("C00")` return identical 90-state arrays; `CGOBomberBase.load_bomber_states(0)` loads 90 states cleanly.
- **TV-OTL4 (Flame & Monster templates, `0x5C8694` / `0x5C7010`):** `get_states("Flame/Flame")` is non-empty; `get_nametable_names()` is non-empty and case-insensitive `get_states()` resolves Monster entries.

## Functions covered (address list)
- `0x5C689C` (`CGameObjectTemplateLib::LoadODTHeader`)
- `0x5C7010` (`CGameObjectTemplateLib::LoadNameTable`)
- `0x5C8694` (`CGameObjectTemplateLib::GetTemplate`)
- `0x5C8CCA` (`CGameObjectTemplateLib::CreateTemplateBomber`)
- `0x5C6D04` (`CGameObjectTemplateLib::GetObjectNoFromObjName`)
- `0x5C5965` (`CGameObjectTemplateLib::GetObjName`)
- `0x58DF45` (`CGameObject::UpdateAnim`, reference)

## UNKNOWN
- None.
