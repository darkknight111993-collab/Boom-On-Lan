# Shared Avatar Slot (`CGameSlot` / `CIDSlot`)

- **Source binary:** `AnalizeVNClient/ca_unpacked.exe.i64`
- **Assets (READ-ONLY):** `Client/Assets/fx/Prepare/PRE_Img/*`, `Client/Assets/fx/Shadow/Shadow/*`, `Client/Assets/fx/Character/*`

---

## Behavior summary

`CGameSlot` (`0xE34520`, vtable `0xC488FC`, `4232 B`) and its subclass `CIDSlot` (`0xE3458C`, vtable `0xC4899C`) form the **single shared avatar slot widget** reused across the entire client:

- Waiting rooms: `CPrepareStage` (`0x6CE9B8`, array of 8 at `this[4773]`, stride `4232 B`), `CPrepareStrategyAIBattle` (`0x6D2D0A`), `CAHero` (`0x422D4B`), `BonusMap` (`0x4EB464`), `Tutorial` (`0x6D679F`), `CHiddenCatchPrepareStage` (`0x46C710`).
- Shop & Profile/Result: `CShopStageNew` (`0x7FA94B`, `0x801A14`, `0x81C9B4`, `0x82370D`), `MyInfo`/`Result`/`Square` (`0x4CCFD8`, `0x650852`, `0x8402CE`, `0x840FD9`).

Every child layer inside a slot is positioned **relative to the slot's `(slot_x, slot_y)` origin** set by `CGameSlot::SetPos` (`0x64FFFE`), guaranteeing pixel-identical alignment across both rows and all screens.

---

## Class / state

### `CGameSlot` (`0xE34520`, vtable `0xC488FC`, `4232 B`) -> `Client/scripts/ui/c_game_slot.gd` (`Control`)

| Field / Offset | Type | Inferred Name | Evidence |
| :--- | :--- | :--- | :--- |
| `this[2]` (`+0x08`) | `Sprite*` | `m_preImg` (`Prepare/PRE_Img`) | `0x65030A` |
| `this + 12` | `CGOFlag` | `m_bgFlag` (slot origin & background) | `0x65025F`, `0x64FC63` |
| `this + 180` (`9 × 168 B`) | `CGOEffect[9]` | `m_decoLayers` (slot decos/effects) | `0x650280`, `0x650051` |
| `this + 1692` | `CGODisplayBomber` | `m_char1p` (1P character display) | `0x65028F`, `0x650032`, `0x64FC0B` |
| `this + 1892` | `COverlay` | `m_statusOverlay` | `0x65029E`, `0x650043` |
| `this + 1988` | `CForeground` | `m_fgOr2p` (foreground / 2P layer) | `0x6502AD`, `0x65007E` |
| `this + 3912` | `CGameObject` | `m_charOverrideSprite` | `0x6502BC`, `0x65076E` |
| `this + 4060..4064` | `int, int` | `m_slotX, m_slotY` | `0x650013..0x650019` |
| `this + 4076` | `CEmblem` | `m_emblem` | `0x6502CB`, `0x65008B` |
| `this[1045]` (`+4180`) | `int` | `m_isLockedOrTutorial` | `0x64FE1D` |
| `this[1046]` (`+4184`) | `int` | `m_is2pOrNoShift` | `0x64FC4C` |
| `this[1047]` (`+4188`) | `CGOPet*` | `m_pet` | `0x650998`, `0x650090` |

---

## Formulas and constants

### 1. Internal Layer Offsets Relative to `(slot_x, slot_y)` (`0x64FFFE`, `0x64FC0B`, `0x65053B`, `0x6CE9B8`)

| Sub-Layer | Relative `(dx, dy)` | Notes & Evidence |
| :--- | :--- | :--- |
| Background / Flag (`this + 12`) | `(0, 0)` | `0x65001F` |
| 9 Deco/Effect layers (`this + 180`) | `(0, 0)` | `0x650061` |
| Default Flag fallback (`PRE_Img` frame `10`) | `(+57, +46)` | `0x65053B` |
| 1P Character foot anchor (`this + 1692`) | `(+12, +94)` base; **`(+29, +85)`** when 1P solo (`+17, -9`) | `0x650032`, `0x64FC4C..0x64FC58` |
| Status overlay (`this + 1892`) | `(+72, +60)` | `0x650043` |
| Pet (`this[1047]`) | `(-8, +95)` | `0x6500B2`, `0x650A6A` |
| Nickname (`sub_A26DF0`) | `((86 - text_w)/2 + 6, +107)` | `0x6CEEE5`, white + dark outline |
| Status badge (`PRE_Img` `0/1/2/3`) | `(+2, +122)` (RPG: `+151`) | `0x6C2E81`, `0x6CF1E5` |

### 2. Waiting Room Slot Grid Tables (`0x6CF82B` -> `dword_EA4E48`)

| Layout Mode | Slot Count | Coordinates `(slot_x, slot_y)` | Evidence |
| :--- | :---: | :--- | :--- |
| **Default PvP (8-slot)** | 8 | Row 0: `(27,94), (133,94), (239,94), (345,94)`<br>Row 1: `(27,239), (133,239), (239,239), (345,239)` | `0x6CFECB..0x6CFE9F` (`col*106`, row step `145`) |
| **StageClear (`14`) / Zzolman (`19`)** | 4 | `(27,113), (133,113), (239,113), (345,113)` | `0x6CFF74..0x6D0038` |
| **3-Slot Special / Ladder** | 3 | `(54,113), (186,113), (318,113)` | `0x6CFD60..0x6CFD94` (step `132`) |
| **RPG (`17`)** | 4 | `(39,116), (228,116), (417,116), (606,116)` (`+46, +10` in `SetPos`) | `0x6D006A..0x6D00C3`, `0x6CC4C2` |

---

## Flow / state machine

```text
CPrepareStage::ctor (0x6CF82B) -> builds dword_EA4E48[(x,y)] table for active mode
  └── CPrepareStage::Init (0x6CBE14) -> for i in 0..slot_count-1: CGameSlot::SetPos(slot[i], x[i], y[i]) [0x64FFFE]
        └── CPrepareStage::RenderSlots (0x6CE9B8) -> for each slot:
              1. Background / Flag (0x65056A)
              2. Character 1P/2P (0x650712 -> 0x64FC0B)
              3. Pet (0x6500CE)
              4. Foreground / Frame (vtable+16)
              5. Nickname (0x6CEEE5) & PRE_Img Status Badge (0x6C2E81 / 0x6CF196)
```

---

## Test vectors

| ID | Input | Expected Output | Source |
| :--- | :--- | :--- | :--- |
| `TV-GS1` | Default 8-slot grid `i = 0..7` | `slot 0=(27,94)`, `slot 3=(345,94)`, `slot 4=(27,239)`, `slot 7=(345,239)` | Code-evidence (`0x6CFECB..0x6CFE9F`) |
| `TV-GS2` | StageClear (`14`) / Zzolman (`19`) 4-slot grid | `[(27,113), (133,113), (239,113), (345,113)]` | Code-evidence (`0x6CFF74..0x6D0038`) |
| `TV-GS3` | `GetCharacterPos` (`0x64FC0B`) solo vs 2P | Solo: `(slot_x + 29, slot_y + 85)`; 2P: `(slot_x + 12, slot_y + 94)` | Code-evidence (`0x64FFFE`, `0x64FC0B`) |
| `TV-GS4` | Relative badge & nick offsets | Badge `(slot_x + 2, slot_y + 122)`; Nick centered in `86px` at `slot_y + 107` | Code-evidence (`0x6CEEE5`, `0x6C2E81`) |

---

## Functions covered

- `0x65023B` (`CGameSlot::CGameSlot`), `0x6500F4` (`CGameSlot::~CGameSlot`), `0x64FFFE` (`CGameSlot::SetPos`), `0x64FC63` (`GetSlotPos`), `0x64FC0B` (`GetCharacterPos`), `0x64FE1D` (`SetLockedFlag`)
- `0x65056A` (`RenderBackground`), `0x6504EC` (`RenderDefaultFlag`), `0x650712` (`RenderBomber`), `0x6500CE` (`RenderPet`), `0x650852` (`RenderSimple`), `0x650998` (`SetPet`), `0x650352` (`Update`)
- `0x6CF82B` (`dword_EA4E48` slot grid tables), `0x6CBE14` (`Init` slot loop), `0x6CE9B8` (`CPrepareStage::RenderSlots`)

---

## UNKNOWN

None.
