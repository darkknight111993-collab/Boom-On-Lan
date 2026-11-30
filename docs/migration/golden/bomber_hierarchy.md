# Golden Cases — Task 03: Bomber Class Hierarchy (`CBomberAttr` & `CGOGameBomber`)

> **Mục đích:** Ghi lại hành vi quan sát trực tiếp từ **client gốc (`ca.exe`)** để đối chiếu độc lập với bản port Godot (`TV-B1..TV-B10`).
> Đánh dấu `[x]` và điền cột **Observed (Original Client)** sau khi thử trong game gốc.

## G-BH1: Chỉ số khởi đầu & giới hạn tối đa (`CBomberAttr` @ `0x97124A`)
- **Kịch bản trong game gốc:** Vào phòng chọn từng nhân vật bên dưới, mở trận ở map thường (không ăn vật phẩm), đếm số bom tối đa đặt liên tiếp, độ dài tia nước, và ăn tối đa vật phẩm Bom/Nước/Giày để kiểm tra mức trần.

| Nhân vật | ID gốc (`BomberAttr`) | Expected từ binary (`speed / bomb / power`, `init -> max`) | Observed (Original Client) | Status |
| :--- | :---: | :--- | :--- | :---: |
| `Character/C00` (Dao) | `0` | Speed `5 -> 7`, Bomb `1 -> 10`, Power `1 -> 7` | _Pending_ | `[ ]` |
| `Character/C01` (Dizini) | `1` | Speed `4 -> 8`, Bomb `2 -> 7`, Power `1 -> 9` | _Pending_ | `[ ]` |
| `Character/C06` (Bazzi) | `5` | Speed `5 -> 9`, Bomb `1 -> 6`, Power `1 -> 7` | _Pending_ | `[ ]` |
| `Character/C08` (Sue) | `8` | Speed `6 -> 10`, Bomb `2 -> 9`, Power `1 -> 7` | _Pending_ | `[ ]` |
| `Character/C14` (Lodumani) | `16` | Speed `6 -> 9`, Bomb `3 -> 9`, Power `3 -> 7` | _Pending_ | `[ ]` |

## G-BH2: Cooldown đặt bom liên tiếp (`0x5B19B3`, `0x1A` = 26 ticks ≈ 780 ms)
- **Kịch bản trong game gốc:** Ăn >= 3 bóng nước, giữ/nhấn liên tục phím `Space` (hoặc phím đặt đa bom/ném), ghi lại khoảng trễ tối thiểu giữa 2 lần kích hoạt multi-bomb action.
- **Expected từ binary:** Chặn kích hoạt lặp lại nếu `(cur_tick - last_tick) < 26` ticks (`~0.78 s` ở 30 ms/tick).
- **Observed (Original Client):** _Pending_ `[ ]`

## G-BH3: Ẩn trong bụi cây (`CGOBomberBase::IsVisible` @ `0x59F04D` / `0x59F107`)
- **Kịch bản trong game gốc:** Đi vào bụi cây `Herb00` (che kín), đặt bom trong bụi, sau đó đi ra khỏi bụi.
- **Expected từ binary:** Nhân vật ẩn hoàn toàn khi cả 2 ô giao cắt đều là bụi `b[19]==0`; hiện lại ngay khi thò ra ô thường hoặc bụi bị cháy.
- **Observed (Original Client):** _Pending_ `[ ]`
