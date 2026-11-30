# Cursor System (`CCursor`)

- **Source binary:** `AnalizeVNClient/ca_unpacked.exe.i64`
- **Assets (READ-ONLY):** `Client/Assets/fx/Etc/Cursor/*`, `Client/Assets/fx/Etc/Cursor_Img_Resize/*`

---

## Behavior summary

Boom Online renders its own custom software cursor managed by `TSingleton<CCursor>` (`0xE5F27C`, global pointer `dword_E60FC4`):

1. **Sprites (`0x8DA3D6`, `CFxImageLib::ctor`):**
   - Normal cursor: `Etc/Cursor` (`0xC799E8`, `33×36`, 5 frames).
   - Resize cursor: `Etc/Cursor_Img_Resize` (`0xC799D0`, 4 frames: vertical/diagonal/horizontal).
2. **State & Frame Mapping (`0xA816FF` `SetType`, `0xA81689` `SetAction`):**
   - `cursor_type == 0` (`Etc/Cursor`):
     - `action == 0` (idle / mouse up): **`frame = 1`**, `anim_counter = 0`.
     - `action == 1` (pressed / mouse down): **`frame = 0`**.
   - `cursor_type == 1..4` (`Etc/Cursor_Img_Resize`):
     - `1 -> frame 0`, `2 -> frame 3`, `3 -> frame 1`, `4 -> frame 2`.
3. **Visibility, Modal Dialogs & 1-Second Auto-Hide (`0xA8180A` `Render`, `0xA78ABE` input, `0xA707F2` `DoModal`):**
   - Skips rendering when `m_visible == 0`.
   - `0xA78ABE` maps Win32 `WM_LBUTTONDOWN` (`513`) -> `SetAction(1)` (`frame = 0`), `WM_LBUTTONUP` (`514`) -> `SetAction(0)` (`frame = 1`).
   - `0xA707F2` (`CDialog::DoModal`) saves `m_autoHideInGame` (`sub_A816FB`), disables auto-hide (`sub_A816EE(0)`) while modal is open, and restores `sub_A816EE(1)` on close.
   - Tracks mouse movement (`sub_A7837A`); whenever `(x, y)` changes, updates `m_lastMoveTick = now`.
   - When `m_autoHideInGame != 0` (used during in-match gameplay), hides the cursor automatically once `now - m_lastMoveTick >= 1000` ms.
   - Draws `DrawSpriteFrame(renderer, mouse_x, mouse_y, this[5], this[11])` (`0xA8188C..0xA8189B`) — `Etc/Cursor` frames `2..4` are unused legacy frames in the sprite sheet.

---

## Class / state

### `CCursor` (`0xE5F27C`, vtable `0xC99E98`, singleton `dword_E60FC4`) -> `Client/scripts/cursor_manager.gd` (Autoload `CanvasLayer`, `layer = 128`)

| Field / Offset | Type | Inferred Name | Evidence |
| :--- | :--- | :--- | :--- |
| `this[3]` | `Sprite*` | `m_normalSprite` (`Etc/Cursor`) | `0xA81775`, `0x8DA4BC` |
| `this[4]` | `Sprite*` | `m_resizeSprite` (`Etc/Cursor_Img_Resize`) | `0xA81778`, `0x8DA4CF` |
| `this[5]` | `Sprite*` | `m_activeSprite` | `0xA8177B`, `0xA81720` |
| `this[6]` | `uint32` | `m_lastMoveTick` (ms) | `0xA81799`, `0xA81860` |
| `this[7]` | `int` | `m_autoHideInGame` (bool) | `0xA8188A` |
| `this[8]` | `int` | `m_visible` (default `1`) | `0xA8177E`, `0xA81830` |
| `this[9]` | `int` | `m_cursorType` (`0` normal, `1..4` resize) | `0xA81781`, `0xA816FF` |
| `this[10]` | `int` | `m_action` (`0` idle, `1` pressed) | `0xA81784`, `0xA81689` |
| `this[11]` | `int` | `m_frame` (default `1`) | `0xA81787`, `0xA81689` |
| `this[12]` | `int` | `m_animCounter` | `0xA8178A`, `0xA816C6` |
| `this[13..14]` | `int, int` | `m_width, m_height` (`33, 36`) | `0xA817A4..0xA817AF` |

---

## Formulas and constants

- **Default idle frame (`Etc/Cursor`):** `frame = 1` (`0xA81787`, `0xA816C9`).
- **Mouse-down frame (`Etc/Cursor`):** `frame = 0` (`0xA816C1`).
- **Resize frame map (`Etc/Cursor_Img_Resize`, `0xA81689`):** `{1: 0, 2: 3, 3: 1, 4: 2}`.
- **Auto-hide timeout (`0xA8188A`):** `1000` ms (`1.0` s) since last mouse position change when `m_autoHideInGame != 0`.
- **Hotspot:** `(0, 0)` (sprite `offset: [0, 0]` in `Etc/Cursor/sprite.json`).

---

## Flow / state machine

```text
Init (0xA81733): type=0, action=0, frame=1, visible=1, active=Etc/Cursor
  ├── Mouse Down  -> SetAction(1) [0xA81689] -> frame=0 (if type==0)
  ├── Mouse Up    -> SetAction(0) [0xA81689] -> frame=1, anim_counter=0 (if type==0)
  ├── Resize Edge -> SetType(1..4) [0xA816FF] -> active=Etc/Cursor_Img_Resize, frame={0,3,1,2}
  └── Render      -> [0xA8180A]: if visible && (!auto_hide || idle_ms < 1000) -> draw(active, frame, mouse_pos)
```

---

## Test vectors

| ID | Input | Expected Output | Source |
| :--- | :--- | :--- | :--- |
| `TV-CUR1` | Initial state after `ctor` (`0xA81733`) | `visible=true`, `type=0`, `action=0`, `frame=1`, sprite=`Etc/Cursor` | Code-evidence (`0xA81733`) |
| `TV-CUR2` | `SetAction(1)` then `SetAction(0)` with `type=0` | `frame=0` while pressed, returns to `frame=1` on release | Code-evidence (`0xA81689`) |
| `TV-CUR3` | `SetType(1..4)` | Switches to `Etc/Cursor_Img_Resize` with frames `[0, 3, 1, 2]` | Code-evidence (`0xA816FF`, `0xA81689`) |
| `TV-CUR4` | `auto_hide=true`, mouse idle `999 ms` vs `1000 ms` | Visible at `999 ms`, hidden at `1000 ms`; reappears immediately on move | Code-evidence (`0xA8180A`) |

---

## Functions covered

- `0x8DA3D6` (`CFxImageLib::ctor` — loads `Etc/Cursor` and `Etc/Cursor_Img_Resize`)
- `0xA81733` (`CCursor::CCursor`), `0xA817BC` (`CCursor::~CCursor`), `0xA818CF` (`TSingleton<CCursor>::scalar_deleting_dtor`)
- `0xA816FF` (`CCursor::SetType`), `0xA81689` (`CCursor::SetAction`), `0xA816D5` (`SetVisible`), `0xA816EE` (`SetAutoHide`), `0xA8180A` (`CCursor::Render`)
- `0xA78ABE` (mouse input -> `SetAction(1/0)`), `0xA707F2` (`CDialog::DoModal` auto-hide suspend/restore)

---

## UNKNOWN

None — disassembly of `0xA8180A` (`0xA8188C..0xA8189B`) and all callers of `dword_E60FC4` confirms `CCursor::Render` directly blits `this[11]` (`m_frame`), which for `type == 0` (`Etc/Cursor`) is only ever set to `1` (idle) or `0` (pressed); frames `2..4` are unused legacy frames in the sprite sheet.
