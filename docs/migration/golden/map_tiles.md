# Golden Cases — Task 04: Map Tile Class Hierarchy (`CTileInfo` & `CGOTile*`)

> **Mục đích:** Ghi lại hành vi quan sát trực tiếp từ **client gốc (`ca.exe`)** để đối chiếu độc lập với bản port Godot (`TV-T1..TV-T10`) và giải quyết `UNKNOWN` cuối cùng (`Static b[12]==1`).

## G-MT1: Hộp nhiều máu & hộp bất tử (`CGOTileFixedBox` @ `0x5BF5BD` / `0x5BF6F9` / `0x5BF711`)
- **Kịch bản trong game gốc:**
  1. Đặt bom liên tiếp vào `StrongBox02` (2 máu) và `StrongBox01` (5 máu).
  2. Đặt bom vào `PuzzleUnmovablebox` (`hp >= 255`).
- **Expected từ binary:**
  - `StrongBox02` nhấp nháy 15 tick (`0.45 s`) sau đòn 1, vỡ ở đòn 2.
  - `StrongBox01` vỡ sau đúng 5 lần nổ.
  - `PuzzleUnmovablebox` không bao giờ vỡ.
- **Observed (Original Client):** _Pending_ `[ ]`

## G-MT2: Đẩy hộp `CGOTileMoveAbleBox` (`0x730EF4`)
- **Kịch bản trong game gốc:** Đẩy hộp di chuyển được vào 3 trường hợp:
  1. Ô trống bình thường -> hộp trượt sang ô kế, chặn đường đi & tia nước tại ô mới.
  2. Ô đang có vật phẩm rơi trên đất -> hộp đè nát/xóa vật phẩm.
  3. Ô đang có bụi `Herb00` -> hộp trượt vào bụi và ẩn bên dưới bụi (`_sync_box_concealment`).
- **Observed (Original Client):** _Pending_ `[ ]`

## G-MT3: Bụi cháy được vs Bụi vĩnh viễn (`CGOTilePassable` @ `0x70F346`)
- **Kịch bản trong game gốc:** Cho tia nước đi qua `Herb00` (`b[24]==0`) và `TentBlue` / `Icewater00` (`b[24]==1`).
- **Expected từ binary:** Tia nước xuyên qua cả hai; `Herb00` bị cháy mất, còn `TentBlue` / `Icewater00` vẫn giữ nguyên sau nổ.
- **Observed (Original Client):** _Pending_ `[ ]`

## G-MT4: Giải `UNKNOWN` `Static b[12] == 1` (`Rock10`, `Z_Candlelight`, `Temple01..11`)
- **Kịch bản trong game gốc:** Đặt bom cạnh ô `Rock10` hoặc `Temple01` với sức công phá >= 3.
- **Cần ghi lại:** Tia nước có bị chặn bởi `Rock10`/`Temple01` giống tường tĩnh thường hay xuyên qua được?
- **Observed (Original Client):** _Pending_ `[ ]`
