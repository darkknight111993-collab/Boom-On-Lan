# Monster Arena / StageClear NPCs, Script Engine & AI (`CMonsterComponent`, `CStageClearComponent`, `CGONpc*`, `CPatternHandler*`)

> **Source of truth:** `AnalizeVNClient/ca_unpacked.exe.i64` (IDA Pro `idalib-mcp`, base `0x00400000`) + 444 maps containing `<StageClearScript>` in `Client/Assets/fx/Map/*/map.json` + 780 sprite folders in `Client/Assets/fx/Monster/`.
> **Key discovery:** All 48 Crazy Arcade monster & boss types share a single data-driven **`StageClearScript` XML state machine** (`<InitInfo>`, `<TriggerTable>`, `<ActionList>`, `<Action>`) paired with **6 concrete `CPatternHandler*` AI movement classes** (`0x774171` / `0x7A78DA`).

## Behavior summary
1. **Master Monster Type Registry (`sub_C0789B` @ `0xC0789B`):** Registers 48 `<InitInfo type="...">` strings to integer `NpcType` IDs (`2..51`), covering all Classic, StageClear, Boss, and Season 2 monsters (`basicmon=5`, `icemon=6`, `eggmon=7`, `pudadakmon=8`, `bossmon1=4`, `bossmon2=9`, `smallrobot/bossrobot=13`, `bombmissile=15`, `wrigglemon=17`, `starfishmon=20`, `bossturtle=21`, `bluemon=23`, `bossgolem=24`, `bossgolem2=25`, `minigolem=27`, `pebblegolem=29`, `zzolman=30`, `largegourd=32`, `largepoopoo=33`, `lodumanimon=35`, `mon2ndkuo..mon2ndsandking=36..44`, `bouncemon=45`, `sharkmon=46`, `goldenbonusmon=47`, `snowbear=48`, `pebblesnow=50`).
2. **XML Script Parser (`sub_49C43B` @ `0x49C43B`, `sub_49908A` @ `0x49908A`, `sub_497A42` @ `0x497A42`):**
   - Each map's `map.json["script_xml"]` contains `<mapscriptoption>` (`playTime`, `bgm`, `clearbonus01..04`) and `<StageClearScript><ScriptObjects><ScriptObject>` blocks.
   - Each `<ScriptObject>` has:
     - `<InitInfo>`: `type`, `image`, `pos="x,y"`, `fromStart`, `class`, `boss`, `life="max=20,anger=7,gagebar=1"`, `CollisionSize`, `CollisionAttr="user=1,bomb=1,flames=1"`, `passType="Box=0,static=1,bomb=0"`, `lucci`.
     - `<TriggerTable><Time until="ms"><Trigger type="..." ActionList="id"/></Time></TriggerTable>`: maps 29 event triggers (`sub_497A42`: `default=0`, `selflocked=1`, `locked=2`, `bomberlocked=3`, `selfdie=4`, `die=5`, `bomberdie=6`, `bosslocked=7`, `bossdamaged=8`, `bossanger=9`, `monhpchanged=10`, `failaction=11`, `selfreleased=12`, `released=13`, `bomberreleased=14`, `selfdamaged=15`, `damaged=16`, `bomberdamaged=17`, `firstmondie=18`, `lastmonleft=19`, `createdefault=20`, `combine=21`, `transform=22`, `bossin=23`, `approach=24`, `appear=25`, `classalldie=26`, `puzzlebox=27`, `itemmeetthecondition=28`) to `<ActionList>` IDs.
     - `<ActionList name="id" next="next_id">`: ordered sequence of `<Action name="...">` commands (`sub_49908A`: `none=0`, `move=1`, `wait=4`, `turn=6`, `setstate=7`, `attack=8`, `pattern=9`, `createobj=10`, `playanim=11`, `orderscript=12`, `settriggeroption=13`, `destroystaticbox=14`, `changebgm=15`, `ai=16`, plus script aliases `appear`, `disappear`, `transfer`, `say`, `suicide`, `destroybox`, `destroypassable`).
3. **6 Unified `CPatternHandler*` AI Movement Behaviors (`sub_7748EF` @ `0x7748EF` -> `sub_774171` @ `0x774171`; Season 2 `sub_7A6DE2` -> `sub_7A78DA`):**
   - `<action name="pattern" func="line|free" event="none|chase|avoid|defense|monchase" duration="min~max" wait="ms" think="0|1" userdist="..." defenserange="..."/>`
   - **Base movement (`func`):**
     - `1` = `CPatternHandlerLine` (`0x778F21` / `Execute` `0x778FB9`): walks straight until next tile in current dir (`0=Up, 1=Left, 2=Down, 3=Right`) is blocked (`sub_778043`), then picks a new open direction (`sub_77818C`).
     - `2` = `CPatternHandlerFree` (`0x778CE4` / `Execute` `0x778D84`): walks until blocked OR until the count of open 4-way neighbors (`v8`) changes (entering a junction/intersection), then picks a new open direction (`sub_77818C`).
   - **Event override (`event`):**
     - `3` = `CPatternHandlerChase` (`0x7786B8` / `Execute` `0x778849`): scans alive players; if on same cell and pixel delta `> 10 px`, turns directly toward player; otherwise steers toward nearest player within `userdist` (`sub_77872C`).
     - `4` = `CPatternHandlerAvoid` (`0x7782A8` / `Execute` `0x778592`): collects all alive, non-trapped players' cells, scores all 4 neighbor directions (`sub_778365`), and picks the direction maximizing distance away from players (`sub_7784A8`).
     - `5` = `CPatternHandlerDefense` (`0x778A11` / `Execute` `0x778BB5`): keeps moving if next cell stays inside `defenserange` rect (`sub_778AE4`); otherwise picks randomly among all directions that remain inside `defenserange`.
     - `6` = `CPatternHandlerMonChase` (`0x7790CD` / `Execute` `0x77925E`): same as `Chase` but targets other alive `CGONpcBasicMon` instances (excluding self ID).

## Class / state (original class -> Godot class)

### 1. `CStageClearScript` (`sub_49C43B`, `sub_49908A`, `sub_497A42`) -> `Client/scripts/modes/c_stage_clear_script.gd` (`extends RefCounted`)
- Parses `map.json["script_xml"]` into:
  - `options: Dictionary` (`play_time_ms`, `bgm`, `clear_bonuses`)
  - `objects: Array[Dictionary]` (each with `init_info`, `triggers`, `action_lists`)
- Helper `parse_life_attr("max=20,anger=7,gagebar=1") -> Dictionary` (`max_hp`, `anger_hp`, `show_gagebar`)
- Helper `parse_pass_type("Box=0,static=1,bomb=0") -> Dictionary` (`pass_box`, `pass_static`, `pass_bomb`)
- Helper `parse_duration_range("2000~4000") -> Vector2i` (`0x774989` `"%u~%u"`)

### 2. `CPatternHandler` (`0x774171` / `0x7782A8..0x77925E`) -> `Client/scripts/objects/c_pattern_handler.gd` (`extends RefCounted`)
- Implements all 6 exact decision algorithms: `step_line()`, `step_free()`, `step_chase()`, `step_avoid()`, `step_defense()`, `step_mon_chase()`.
- Grid direction convention in `0x778FB9` / `0x778D84`: `0 = Up (0,-1)`, `1 = Left (-1,0)`, `2 = Down (0,+1)`, `3 = Right (+1,0)` (mapped to `CGOBomber` dir `0=D,1=U,2=L,3=R`).

### 3. `CMonsterComponent` (`0xe412e4`) & `CStageClearComponent` (`0xe3e894`) -> `Client/scripts/modes/c_monster_component.gd` (`extends CComponent`)
- Reads `CStageClearScript` on map load, spawns all `fromStart="1"` monsters/bosses automatically (replacing the disabled `spawn_monsters_enabled := false` flag for Monster/StageClear maps).
- Dispatches global triggers (`firstmondie`, `lastmonleft`, `classalldie`, `bossanger`, `bossdamaged`, `bomberdie`, `bomberlocked`) and evaluates stage-clear win condition when all required monsters/bosses are dead.

### 4. `CGONpcMonster` (`CGONpcBasicMon` `0xe23fdc`, `CGONpcAttackMon` `0xe23fbc`, `CGONpcBossMon` `BM00..BM08`) -> `Client/scripts/objects/cgo_npc_basic_mon.gd` + `cgo_boss_mon.gd`
- Executes `<ActionList>` (`wait`, `setstate`, `pattern`, `move`, `attack`, `createobj`, `appear`/`disappear`, `transfer`, `say`, `playanim`, `suicide`).
- Multi-HP Boss support (`max_hp`, `anger_hp` triggering `bossanger`, optional HP bar `BM00_gagebar`, multi-tile `CollisionSize` & `firePos` bomb/missile attacks).

## Formulas and constants (with addresses)
- **Pattern duration range (`0x774989`):** `sscanf(str, "%u~%u", &min_ms, &max_ms)`; if only 1 number is present, `max_ms = min_ms`.
- **Default AI config (`0x774c03..0x774c31`):** `v26 = [0, 10, 12, 2, 11, 1, think]` (default `think = 1`).
- **Same-cell chase pixel deadzone (`0x778936`, `0x7793ca`):** `abs(mon_px - target_px) > 10` before steering horizontally/vertically on the same tile.
- **Boss anger threshold (`<InitInfo life="max=20,anger=7,gagebar=1"/>`):** triggers `bossanger (9)` when `hp <= anger_hp`.

## `passType` & Tile Collision Semantics (`0x49A760` -> `0x75EF83` -> `0x9518FB` -> `0x72C0DF`)
- **Critical semantics (`1` = BLOCKED, `0` = CAN PASS THROUGH):**
  - `StageClearScriptParser::_parseInitInfo` (`0x49A760` @ `0x49af34..0x49b008`) parses `passType` (`box`, `static`, `bomb`) via `sub_499695` -> `sub_490B30` (`"1"`/`"true"` -> `1`, `"0"`/`"false"` -> `0`) into `a2[55..57]`.
  - `CGONpcBasicMon::Init` (`0x75EF83` @ `0x75efaa`) calls `CMovable::SetPassType` (`0x9518FB`), copying `a3[55..58]` **directly without inversion** into `CMovable::m_passFlags[0..3]`.
  - `CMovable` default ctor (`0x95191B`) initializes `m_passFlags[0..3] = [1, 1, 1, 1]` (blocked by everything when `passType` is omitted).
  - `CPlayMap::IsBlocked` (`sub_72C0DF`, called by `CPatternHandler` `0x778043` and `CMovable::MoveSimple` `0x95199B`):
    - Out of bounds (`!sub_726BBD`) or always-solid boundary (`sub_729890`) -> always `1` (blocked).
    - `m_passFlags[0]` (`box == 1`) && (`sub_72C076` || `sub_729826`) -> **blocked by breakable/movable boxes**.
    - `m_passFlags[1]` (`static == 1`) && `sub_729B30` -> **blocked by static walls**.
    - `m_passFlags[2]` (`bomb == 1`) && (`sub_71F9DF` || `sub_725941`) -> **blocked by bombs**.
    - `m_passFlags[3]` && `sub_726B52` -> blocked by 4th layer (water/flame).
  - Real map examples: `MonGolem01` `SmallGolem` has `passType="box=1,static=1,bomb=1"` (blocked by all 3); `MonBig01` `BossTurtle` has `passType="Box=0,static=1,bomb=0"` (blocked by static walls, passes through boxes and bombs).
- **`CGOTilePassable` (`sub_778043` / `sub_95199B`):** `CPatternHandler` (`0x778043`) checks exit (`sub_5C1027`) and entry (`sub_5C0EE2`) before `sub_72C0DF`; `CMovable::MoveSimple` (`0x951c3a`) gates the exit check on `m_passFlags[0] != 0`.
- **`movableArea` (`sub_75CC11` / `sub_75C441`):** Optional bounding rect (`a2[70..75]`, relative to spawn pos unless `absolutePos != 0`) enforced during movement when `force != 0`.

## Test vectors (code-evidence)
- **TV-MN1 (`CStageClearScript` XML parse, `0x49C43B`/`0x49908A`/`0x497A42`):** parsing `MonBig01/map.json["script_xml"]` extracts `BossTurtle` at `(3,5)` with `max_hp=20, anger_hp=7, gagebar=1`, trigger `Default->1`, `SelfLocked->101`, `BossAnger->109`, and `ActionList "1"` containing `wait(2000)`, `SetState(speed=4)`, `pattern(func=free, duration=3000)`, `CreateObj(class=101)`.
- **TV-MN2 (`CPatternHandlerLine` `0x778FB9`):** keeps moving straight when next cell is walkable; picks a new open direction when blocked.
- **TV-MN3 (`CPatternHandlerFree` `0x778D84`):** turns when blocked AND re-evaluates direction when open-neighbor count `v8` changes at a junction.
- **TV-MN4 (`CPatternHandlerChase` `0x778849` & `Avoid` `0x778592`):** `Chase` steers toward player within `userdist` (and uses `>10px` deadzone on same tile); `Avoid` picks the neighbor maximizing distance from alive players.
- **TV-MN5 (`CPatternHandlerDefense` `0x778BB5`):** stays inside `defenserange` rect and rebounds randomly when approaching the boundary.
- **TV-MN6 (`CMonsterComponent` trigger & win flow):** damaging a Boss from `hp=8` to `hp=7` (`<= anger_hp`) fires `bossanger`; killing all required monsters triggers stage clear.
- **TV-MN14 (`passType` block semantics `0x49A760`/`0x9518FB`/`0x72C0DF`):** `passType="box=1,static=1,bomb=1"` (`SmallGolem`) is blocked by box, static wall, and bomb; `passType="Box=0,static=1,bomb=0"` (`BossTurtle`) is blocked by static wall but passes through box and bomb; omitted `passType` defaults to `[1, 1, 1, 1]` (blocked by all).
- **TV-MN15 (`ObjectTable` monster coverage & `<Wait/>` shorthand):** `MonInfo_*` (`44/44`) and all `StageClearScript` monster `image="..."` (`59/59`) + all 40 `Monster2nd/*` entries resolve in `ObjectTable/ObjectTable/objecttable.json`; `MonAction_00_MonGolem_00/data.xml` `<Wait time="1000"/>` parses identically to `<Action name="wait" time="1000"/>`.
- **TV-MN16 (`CSkillTableMan` & `CSkillTable` lookup `0x9C7188`/`0x9C4419`/`0x9C4399`/`0x9C44A8`):** Loading `RPG/SkillTable/data.xml`, `DirectBomb` (`Type=0`) at `player_level=10` returns 1-based rank `3` (`Level=7 <= 10 < 13`), `GetRequiredLevelForRank(0, 3) == 7`, `GetPropertyValue(0, 0 /*Len*/, 3) == 4`, `GetPropertyValue(0, 1 /*Damage*/, 3) == 460`, `GetPropertyValue(0, 2 /*Cooltime*/, 3) == 7000`; `CrossBomb` (`Type=1`) at `player_level=10` returns rank `0` (`< 19`).
- **TV-MN17 (Monster vs Bomber & Kicked Bomb collision `0x954148`/`0x953675`/`0x5AF0BD`/`0x58F806`/`0x71C8AD`/`0x59164B`):** A kicked/sliding bomb crossing a monster with `CollisionAttr.bomb=1` (e.g. `MonGolem`, `MonOcto`, `MonSeal`, default `1`) stops (`sub_5913AF`) and explodes immediately (`sub_59164B` -> `sub_7324C0`), whereas `CollisionAttr.bomb=0` (e.g. `MonGhost`, `SM_Egg`, inactive `Game/MonRobot`) does NOT trigger detonation; monster with `CollisionAttr.user=0` deals no touch damage; monster with `CollisionAttr.user=1` touching an unshielded player in StageClear/Monster mode calls `pop_kill()` (instant death, even when mounted), while personal `shield_ticks > 0 && !shield_is_team` (`sub_5A5423`), `rescue_invuln_ticks > 0` (`sub_596CE4`), `spring_ticks > 0` (states `31..34`, `sub_592F29`), or `is_bot` (`sub_59C61B` `m_fAiSlot`) skips lethal touch.
- **TV-MN18 (Monster SFX Table & Full `ObjectTable` State Machine `0x75B984`/`0x75B67E`/`0x75AE75`..`0x7D92C9`):** Each monster family resolves its exact `SoundTable` wave IDs (e.g. `BossTurtle` Die=`235`, Move=`230`, Damage=`231`, Anger=`233`, BeforeAttack=`237`, LockIn=`234`, Hurrah=`236`; `BigMonster` Die=`92`, Move=`95`, Damage=`91`, Anger=`90`; `BossMon_SandKing` Die=`402`, Move=`406`, Anger=`397`, Attack=`399`, Attack2=`400`); `CGOBossMon` plays all `ObjectTable` states (`Start/In`, `Walk`, `Stop/Blink`, `BeforeAttack`/`Attack`, `BeforeAttack2`/`Attack2`, `AfterAttack`, `Damage`, `Anger`, `LockIn`/`Locked`/`Thaw`, `Hurrah`, `Disappear/Out`, `Die`) at fixed `30ms/tick` (`pair[1] * 0.03s`) and lets `Die` run to its full `ObjectTable` duration instead of hard-cutting at `0.7s`.

## Monster Sound Table & Full `ObjectTable` State Machine (`0x75B984`, `0x75B67E`, `0x75CCCF`, `0x75DC0B`)
- **State Machine (`0x75B67E` / `0x75B984`, IDs `0..33`, `30ms/tick` fixed `ObjectTable` frames):**
  - `0` (`Start`/`In`), `1` (`Die`/`Out`), `2..5` (`Walk L/U/R/D`), `6..9` (`Stop L/U/R/D`), `10` (`Blink`), `11..14` (`BeforeAttack L/U/R/D` -> auto `15..18 Attack` -> `6..9 Stop`), `19..22` (`BeforeAttack2 L/U/R/D` -> auto `23..26 Attack2` -> `6..9 Stop`), `27..30` (`Damage L/U/R/D` -> `10 Blink`), `31` (`Anger` -> `10 Blink`), `32` (`LockIn` / `Locking` / `Locked1..2` / `Thaw` / `LockedOut`), `33` (`Hurrah`).
  - All 11 `playAnim anitype` values across `Map/*/map.json` & `MonAction_*`: `beforeattack`, `attack`, `attack2`, `beforeattack2`, `angry`, `afterattack`, `beforeattack3`, `attack3`, `bossdisappear`, `bossappear`, `damaged`.
  - `Die` runs to full `ObjectTable` duration (`sum(frames[i][1]) * 0.03s`), not hard-capped at `0.7s`.
- **SFX Dispatch (`CGONpcBasicMon::SetState` `0x75CCCF`, `Die` `0x75DC0B`, `CGONpcAttackMon::SetState` `0x75B984`, `StartMoveSound` `0x75B93A`):**
  - Slots: `Die = this[179]`, `Damage = this[181]`, `Move = this[350]` (looped while walking), `Anger = this[351]`, `Attack = this[352]`, `Attack2 = this[353]`, `BeforeAttack = this[354]`, `BeforeAttack2 = this[355]`, `LockIn = this[356]`, `Hurrah = this[357]`.
  - **Verified `InitSounds()` (`vtable[+432]`) table (`Client/Assets/fx/SoundTable/sound_table.json`):**
    - `BigMonster` (Octopus, `0x75AE75` `this[375]=1`): Die=`92`, Move=`95`, Damage=`91`, Anger=`90`, LockIn=`94`, Hurrah=`93`.
    - `BossMon2` (Penguin, `0x75AE75` `this[375]=0`): Die=`106`, Move=`109`, Damage=`105`, Anger=`103`, BeforeAttack=`96`, BeforeAttack2=`104`, LockIn=`108`, Hurrah=`107`.
    - `SealMon` (`0x765FF2`): Die=`85`, Move=`88`, Damage=`84`, Anger=`82`, LockIn=`87`, Hurrah=`86`, Roll=`89`, Bomb=`83`.
    - `BossRobot` (`0x765B12` `this[378]=1`): Die=`187`, Move=`190`, Damage=`186`, Anger=`185`, BeforeAttack=`191`, BeforeAttack2=`192`, Missile=`193`, LockIn=`189`, Hurrah=`188`.
    - `SmallRobot` (`0x765B12` `this[378]=0`, `0x76643F`): Die=`177`, Move=`180`, Damage=`181`, BeforeAttack=`182`, Hurrah=`183`.
    - `BossTurtle` (`0x76895F`): Die=`235`, Move=`230`, Damage=`231`, Anger=`233`, BeforeAttack=`237`, Roll=`238`, RollEnd=`239`, LockIn=`234`, Hurrah=`236`.
    - `BossGolem` (`0x7631D8`) / `MiniGolem` (`0x7648F4`): Die=`278` / `286`, BeforeAttack=`283`.
    - `LargeGourd` (`0x7641FF`): Die=`314`, Damage=`313`. `LargePooPoo` (`0x764376`): Die=`327`. `Zzolman` (`0x7690A5`): Die=`329`.
    - Small monsters (`0x7635E4`/`0x765737`/`0x7606E9`/`0x76698D`): Penguin Die=`65`, Seal Die=`79`, Turtle/Bounce/StarFish Die=`226`.
    - Season 2 `BossMon_Fire` (`0x7D8D33`): Die=`351`, Move=`345`, Damage=`348`, Anger=`350`, BeforeAttack=`346`, Hurrah=`349`, Show=`352`, Hide=`353`.
    - Season 2 `BossMon_SandKing` (`0x7D92C9`): Die=`402`, Move=`406`, Anger=`397`, Attack=`399`, Attack2=`400`, BeforeAttack=`401`, Hurrah=`404`, Appear=`398`, Disappear=`403`.
    - Season 2 small monsters (`SoundTable/sound_table.json` wave IDs): `Mon_Kuo` (Gen=`360`, Die=`361`, Attack=`362`), `Mon_RKuo` (Gen=`363`, Die=`364`, Attack=`365`), `Mon_MKuo` (Gen=`366`, Die=`367`, Attack=`368`), `Mon_Riguner` (Gen=`369`, Die=`370`, Attack=`371`), `Mon_SFlower` (Gen=`372`, Die=`373`, Attack=`374`), `Mon_Monkey` (Attack=`390`, Die=`391`, Gen=`392`), `Mon_Sancho` (Attack=`393`, Die=`394`, Gen=`395`, LockIn=`396`), plus common `HitMonster`=`356` / `HitPlayer`=`357` (`0x7d7248`).
  - **Godot AudioManager API:** `AudioManager.play_sfx_id(id)` (one-shot), `AudioManager.play_loop_sfx_id(key, id)` & `AudioManager.stop_loop_sfx(key)` (`Client/scripts/audio_manager.gd:101-190`) already support keyed loop SFX for `Move` (`this[350]`).

## Monster vs Bomb & Monster vs Bomber Collision (`0x5913AF`, `0x59164B`, `0x58F806`, `0x729009`, `0x71C8AD`, `0x5B90E6`, `0x954148`, `0x953675`, `0x5AF0BD`, `0x7D737F`, `0x7AF8E3`)
- **Bomb (stationary or kicked/sliding) vs monster (`sub_5913AF` / `sub_59164B` -> `sub_58F806` -> `sub_729009` -> `sub_71C8AD` -> `sub_5B90E6` `case 8`):**
  - Initial kick path calculation (`sub_702DE4` -> `sub_72EE99` -> `sub_728E14` -> `sub_725A49`) does not stop on monsters; however, **while a kicked bomb slides across each tile** (`sub_5913AF` @ `0x591470`/`0x59153c`) AND **on every tick of any bomb (stationary or sliding)** (`sub_59164B` @ `0x5916f3`), `CGOBomb` calls `sub_58F806(bomb, row, col)` which checks `sub_729A24` (spike/flame) || `sub_729009` (monsters) || `sub_7299A8` (1-way spike).
  - `sub_729009` -> `sub_71C8AD` iterates all `CGONpcObject` instances and queries `vtable[+48](8, 0, &bomb_attr)` (`sub_5B90E6` `case 8` -> `this[143]` = `CGONpcObject + 0x23C` = **`CollisionAttr.bomb`**, **default `1`** in `sub_5B9646` @ `0x5b9733`).
  - If **`CollisionAttr.bomb != 0`** and the monster's collision rect (`case 7`, `vtable[+228]`) intersects the bomb's `40×40` tile, `sub_58F806` returns `1`: `sub_5913AF` snaps/stops a sliding bomb on that tile, and `sub_59164B` (`0x591713` -> `0x59180a`) calls `sub_7324C0(map, bomb, 0)` = **instant detonation** (so both kicking a bomb into a `bomb=1` monster AND a `passType.bomb=0, CollisionAttr.bomb=1` boss/monster walking onto a stationary bomb detonate it immediately).
  - If **`CollisionAttr.bomb == 0`** (e.g. `MonGhost_00`, `SM_Egg_00`, `MonEvent_00`, `MonHidden_09`, or inactive `Game/MonRobot` at `0x765f0f`), neither stationary nor kicked bombs detonate on that monster.
- **Monster walking through bombs (`sub_72C0DF`):** Controlled solely by `passType.bomb` (`m_passFlags[2]`: `1` = blocked by bombs, `0` = passes through bombs; default `1`).
- **Monster touching player (`sub_954148` -> `sub_953675` -> `sub_953184` -> `sub_953205` -> `sub_73EF0A` -> `CGOBomber::vtable[+488]`):**
  - Gated by `CollisionAttr.user != 0` (`sub_5B8F5F[0]` @ `0x9541a2`).
  - `sub_953675` (`0x9536b6`..`0x9536e0`) skips a bomber when any of the following holds:
    - `!vtable[+232](bomber)` (not alive),
    - `sub_59C61B(bomber) != 0` (`CSafeInt` at `this + 1588` = `m_fAiSlot` / AI bot slot, verified in `CGOBomber::DumpDebugInfo` `0x59FA89` @ `0x59fad8`–`0x59fae0`),
    - `sub_596CE4(bomber) != 0` (`sub_595B7E(this) > 0 && this[469] > 0`: invulnerability timer `this + 9956` via `sub_598328` AND blink timer `this[469]` / `sub_593AEC`, both set on rescue `sub_59E856` @ `0x59e8d9`–`0x59e8fa` or `sub_594E8A` and decremented per tick in `sub_5A6244` @ `0x5a6aea`–`0x5a6b02`),
    - `vtable[381][+132](bomber + 1524, -1) != 0` (`sub_592F29` @ `0xC34834+132`: `vtable[+532](bomber)` (`sub_595199`, `0` on base `CGOBomber`) || `state in 31..34` (`STATE_SLIDE_JUMP_HOLD_BASE..+3` = airborne spring leap `spring_ticks > 0`)).
  - `sub_953184` evaluates active `CNpcCollideStrategy` overrides before calling `sub_953205` -> `sub_73EF0A` -> `CGOBomber::vtable[+488]`.
  - **Damage outcome by mode (`CGOBomber::vtable[+488]`):**
    - **StageClear / Monster (`CGOStageClearBomber` / `CGOMonGameBomber`, `sub_5AF0BD`):** checks personal Shield `sub_5A5423()` (`0x5af0c0`, type `1` via `sub_5A3EC0(1)`; does **not** check `TeamShield` `sub_5A54B9()` type `2`), then `vtable[+364]` (`sub_5B057D`: event shield `sub_5B0493`, couple auto-save `vtable[+360]`, auto-shield item type 12 `sub_5B8419`). If unprotected, calls `sub_71538D(stage, player_id, 1)` = **instant death (`pop_kill`), NOT bubble trap, bypassing mounts**.
    - **Monster Season 2 (`CGOMonSeason2Bomber`, `sub_7D737F`):** knockback + `-1 HP`, calling `sub_71538D` when `HP <= 0`.
    - **RPG (`CGORPGBomber`, `sub_7AF8E3`):** subtracts `mon.damage` (`sub_75DF90`) from player HP.

## Special `CNpcCollideStrategy` Overrides (`0xC576DC..0xC5795C`)
All 19 `CNpcCollideStrategy` vtables sit contiguously at `0xC576DC..0xC5795C` (7 virtuals each: `[0]` dtor, `[1..2]` base hooks, `[3]` bomber/hitbox skip check, `[4]` bomb/secondary check, `[5]` projectile/state flag, `[6]` monster-vs-monster hook):
- **`CIceMonCollider` (`0xC5773C`, `0x73FB58`):** skips collision (`*out=1, return 0`) when `GetState()` (`vtable+88`) is in `{19, 22, 23}` (frozen/shell states) or `!sub_763E13(mon, cur_time)`.
- **`CStarFishMonCollider` (`0xC577BC`, `0x73FE6B` / `0x73F353`):** skips collision in kick/spin states `{18, 19, 20, 21}` or `!sub_767DD6(mon, cur_time)`; `[5]` (`0x73F353`) reports kicked-slide flag via `sub_766981`.
- **`CSnowBearMonCollider` (`0xC577FC`, `0x73F431`):** returns `0` when `GetState() <= 36`; delegates to `vtable+424` when `GetState() > 36` (charge/snowball state).
- **`CBounceMonCollider` (`0xC5781C`, `0x7400F6` / `0x73F4B2`):** skips collision while airborne/bouncing in states `{14, 15, 16, 17}` or `!sub_761AA8(mon, cur_time)`; `[5]` (`0x73F4B2`) reports bounce state via `sub_7606DD`.
- **`CLargePooPooCollider` (`0xC5785C`, `0x73F595`..`0x73F5D5`):** `[3]` (`0x73F595`) unconditionally skips standard bomber bump (`*out=1, return 0`), routing hits through custom boss handlers.
- **`CMiniGolemCollider` (`0xC5787C`, `0x73F66F`):** skips standard collision when `NpcType == 26` (`sub_8886E2(mon) == 26`, rolling variant) and `!sub_8DAF28()`.

## Functions covered (address list)
- `0xC0789B` (48-entry `NpcType` string->int registry)
- `0x49C43B`, `0x49908A`, `0x497A42` (`StageClearScript` parser, Action ID table, Trigger ID table)
- `0x7748EF`, `0x774171`, `0x7A6DE2`, `0x7A78DA` (Classic & Season 2 `CPatternHandler` factories)
- `0x777E37`, `0x778F21`, `0x778FB9`, `0x778CE4`, `0x778D84`, `0x7786B8`, `0x778849`, `0x7782A8`, `0x778592`, `0x778A11`, `0x778BB5`, `0x7790CD`, `0x77925E` (all 6 `CPatternHandler*` AI classes)
- `0x73FB58`, `0x73FE6B`, `0x73F353`, `0x73F431`, `0x7400F6`, `0x73F4B2`, `0x73F595`, `0x73F66F` (all 6 specialized `CNpcCollideStrategy` overrides @ `0xC576DC..0xC5795C`)
- `0x49A760`, `0x499695`, `0x75EF83`, `0x95191B`, `0x9518FB`, `0x95199B`, `0x778043`, `0x72C0DF`, `0x75CC11`, `0x75C441` (`passType` 1=blocked / 0=passable parsing, `CMovable` default `[1,1,1,1]`, tile/bomb blocking, and `movableArea`)
- `0x5C7010` (`CGameObjectTemplateLib::LoadNameTable` -> `ObjectTable/NameTable/data.xml` + `objecttable.json` monster templates)
- `0x9C7188` (`CSkillTableMan::QueryRPGSkillTable`), `0x9C7E66` (`CSkillTableMan::QuerySkillTable`), `0x9C7FEF` (`CSkillTableMan::QueryLoadedTableName`), `0x9C624C` (`CSkillTable` ctor), `0x9C6071` (`CSkillTable::Load`), `0x9C53EF`/`0x9C56BB` (`CSkillInfo` ctor/Load), `0x9C4D83` (`CSkillProperty::Load`), `0x9C4199`/`0x9C42F8`/`0x9C4399`/`0x9C4419`/`0x9C44A8` (`CSkillTable` lookup API), `0x73022F` (`mapscriptoption.skilltablename`), `0x7B3248` (`CRPGComponent` ctor), `0x8CACE8` (RPG skill rank UI)
- `0x702DE4`, `0x72EE99`, `0x728E14`, `0x725A49`, `0x7299A8`, `0x5913AF`, `0x59164B`, `0x58F806`, `0x729009`, `0x71C8AD`, `0x5B90E6`, `0x5B9646`, `0x7324C0` (kicked/sliding bomb vs monster instant detonation gated by `CollisionAttr.bomb` `this+0x23C`)
- `0x954148`, `0x953675`, `0x953184`, `0x953205`, `0x73EF0A`, `0x59C61B`, `0x59FA89`, `0x596CE4`, `0x595B7E`, `0x598328`, `0x593AEC`, `0x59E856`, `0x594E8A`, `0x5A6244`, `0x592F29`, `0x595199`, `0x5A5423`, `0x5A54B9`, `0x5AF0BD`, `0x5B057D`, `0x71538D`, `0x7D737F`, `0x7D7113`, `0x7D5A1B`, `0x7AF8E3` (monster-vs-bomber collision gating, `m_fAiSlot`, rescue invuln/blink, spring leap `31..34`, personal shield vs TeamShield, auto-save, instant-death, Season 2 ±30px wall-checked knockback & RPG HP damage)
- `0x75B67E`, `0x75B93A`, `0x75B984`, `0x75BD63`, `0x75CCCF`, `0x75DC0B`, `0x75AE75`, `0x7606E9`, `0x7631D8`, `0x7635E4`, `0x7641FF`, `0x764376`, `0x7648F4`, `0x765737`, `0x765B12`, `0x765FF2`, `0x76643F`, `0x76698D`, `0x76895F`, `0x7690A5`, `0x7D8D33`, `0x7D92C9` (monster 0..33 `ObjectTable` state machine & per-family `InitSounds()` SoundTable IDs)

## Monster `ObjectTable` / `NameTable` & `RPG/*SkillTable` Integration
- **`ObjectTable/ObjectTable/objecttable.json` + `ObjectTable/NameTable/data.xml` (`CGameObjectTemplateLib::LoadNameTable` @ `0x5C7010`):**
  - Full asset audit confirms **100% monster coverage** inside `Client/Assets/fx/ObjectTable/ObjectTable/objecttable.json` (4,522 entries):
    - `44/44` `MapScriptTemplate/MonInfo_*/data.xml` `image="..."` values exist in both `objecttable.json` and `NameTable/data.xml`.
    - `59/59` monster `image="..."` values across all 444 `Map/*/map.json` `StageClearScript` blocks exist in `objecttable.json` (the only 8 non-matching `image` values are `Item/*` drop items).
    - All **40 Season 2 entries** also live in `objecttable.json` under `Monster2nd/*` (`Mon_Kuo`, `Mon_MKuo`, `Mon_Monkey`, `Mon_Riguner`, `Mon_RKuo`, `Mon_Sancho`, `Mon_SFlower`, `BossMon_Fire[_Angry]`, `BossMon_SandKing[_Angry]`, `Bomb_MonMissile00..06`, `Bomb_MonTMissile01`, `Bomb_PlayerMissile00`, `Effect_*`, `Obj_Fire01..02`, `Obj_Tornado_*`).
  - Monsters should play 30ms fixed-tick `ObjectTable` states (`00 Start`, `BeforeAttack`, `Attack`, `Walk`, `Die`) via `InitInfo.image`, keeping `_resolve_sprite_path()` only as fallback when `image` is omitted.
- **`MapScriptTemplate/MonAction_*` full audit (all 363 files):**
  - Only **2 XML tags** appear inside `<ActionList>`: `<Action .../>` (6,462) and `<Wait .../>` (5, e.g. `MonAction_00_MonGolem_00/data.xml:12`). No other shorthand tags exist.
  - `playAnim` supports `anitype="BeforeAttack"` and `func="PlayAndWait"|"WaitOnly"` synced to `ObjectTable` state duration.
  - `attack` `func="FallingRock"` uses `dist`, `forwarddistance`, `damage`, `power`, `stuntime`.
- **`CSkillTableMan` (RTTI `0xe584b0`, global `dword_E64B14`) & `CSkillTable` (RTTI `0xe58464`, vtable `0xc8a888`):**
  - `CSkillTableMan` fields: `+4` lock, `+132` `map<string, shared_ptr<CSkillTable>>` cache, `+148` (`this[37]`) cached `"RPG/SkillTable"`.
  - `QueryRPGSkillTable` (`0x9C7188`) loads `Client/Assets/fx/RPG/SkillTable/data.xml` (used by `CRPGComponent` `0x7B3248` and RPG UI `0x8CACE8`).
  - `QuerySkillTable(name)` (`0x9C7E66`) loads `Client/Assets/fx/<name>/data.xml` on demand (called by `CPlayMap` `<mapscriptoption skilltablename="..."/>` @ `0x73022F` for `RPG/SnowBallSkillTable` and `RPG/ZzolmanSkillTable`).
  - `QueryLoadedTableName(out)` (`0x9C7FEF`) lists cached table names in `this + 132`.
  - `CSkillTable::Load` (`0x9C6071`) -> `CSkillInfo::Load` (`0x9C56BB`, `<Skill Type Name>`) -> `CSkillProperty::Load` (`0x9C4D83`, `<Property Idx Name>`, stride 44B) -> `<Stat Level Value/>` (stride 24B: `level` at `+0`, `value` at `+12`, ascending).
  - Lookup formulas (`map::find` @ `0x9C4199`):
    - `GetSkillRankForLevel(skill_type, player_level, exact_match)` (`0x9C4419`): scans `prop[0].stats`, breaks when `player_level < stat.level`, returns **1-based rank** (`1..N`, or `0` if below min level; when `exact_match != 0`, requires `player_level == stat.level`).
    - `GetRequiredLevelForRank(skill_type, rank_1based)` (`0x9C44A8`): returns `prop[0].stats[rank - 1].level` (or `0` if out of range).
    - `GetPropertyValue(skill_type, prop_idx, rank_1based, *out)` (`0x9C4399`): writes `prop[prop_idx].stats[rank - 1].value` to `*out` and returns `1` (or `0` if invalid).
    - `GetPropertyValueByLevel(skill_type, prop_idx, player_level, *out)` (`0x9C42F8`, unreferenced in `ca_unpacked.exe`): scans `prop[prop_idx].stats` ascending while `player_level >= stat.level`, writing `*out = stat.value`, breaks on first `player_level < stat.level`, and returns `1` (returns `0` only if `skill_type`/`prop_idx` invalid or `stats` empty; leaves `*out` untouched if `player_level < stats[0].level`).

## `MapScriptTemplate` External Templates (`0xc1e6bc`)
- **Location:** `Client/Assets/fx/MapScriptTemplate/<template_name>/data.xml` (407 decoded XML templates: **44 `MonInfo_*`** + **363 `MonAction_*`**).
- **Resolution rule:** `<ScriptObjectTemplate monInfo="MapScriptTemplate/<info>" monAction="MapScriptTemplate/<action>">` loads:
  1. `res://Assets/fx/<monInfo>/data.xml` (`<MonsterInfo><InitInfo .../></MonsterInfo>`), then merges attribute overrides from `<OverrideInitInfo .../>` on top (case-insensitive keys, e.g. `pos`, `class`, `fromStart`, `life`).
  2. `res://Assets/fx/<monAction>/data.xml` (`<MonAction><TriggerTable>...</TriggerTable><ActionList ...>...</ActionList></MonAction>`), including Season 2 actions `createmonmissile` (`missiletype`, `angle`, `damage`, `speed`, `maxmovelen`) and `specialattack`.
- **Season 2 Sprites & Missiles:** Live in `Client/Assets/fx/MonsterSeason2/` (240 folders: `M_Sancho_*`, `M_Kuo_*`, `M_RKuo_*`, `M_MKuo_*`, `M_Monkey_*`, `M_Riguner_*`, `M_Sflower_*`, `BM08_*`, `BM09_*`, and `Bomb_M_Missile00..06` incl. 12-angle `Bomb_M_Missile05_00..11`).

## UNKNOWN
- None (all Monster Arena / StageClear / Season 2 templates, AI patterns, collide strategies, and sprites are resolved).
