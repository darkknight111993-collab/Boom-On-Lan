# Phân Tích & Đối Chiếu Kiến Trúc Game Objects: Client Hiện Tại (Godot) vs. `CA.exe.c` (Client TW)

> **Kết luận tổng quan:** Nhận định của bạn **hoàn toàn chính xác**. Dữ liệu gốc (`Client/data/objecttable.json`, `Client/data/item_attr.json`, `Client/data/bomber_attr.json`) đã được giải mã đầy đủ 100% từ client gốc, nhưng các lớp GDScript hiện tại (`c_game_object.gd`, `cgo_bomber.gd`, `cgo_explosion.gd`, `c_map_action_bomb.gd`, `citem_attr.gd`, `map_view.gd`) lại **tự viết tay (hardcode) công thức frame, tự chế đạn xe tăng, tự gán thông số thú cưỡi và chạy bộ đếm tick theo FPS màn hình (`_process`)** thay vì bám sát định nghĩa đối tượng (`CGameObject`, `CGOBomber`, `CGOBubble`, `CGOShip`, `CShipAttr`, `CGOFlame`, `CBombOwner`) trong `AnalizeTWClient/CA.exe.c`.

---

## 1. Bảng Đối Chiếu Tổng Thể Kiến Trúc Đối Tượng

| Thành phần | Định nghĩa gốc trong `CA.exe.c` (TW Client) | Hiện trạng trong Godot (`Client/scripts/`) | Hệ quả / Lỗi phát sinh |
| :--- | :--- | :--- | :--- |
| **Chu kỳ cập nhật (`CGameObject`)** | Cố định **30ms/tick** (`0x1E` ms) trong `CGameStage::sub_4F5658` (dòng 236180) và `CGameObjectTemplate::sub_45F608`. Mọi bộ đếm (`counter`, `timer`, `frame`) đều tính theo **tick 30ms**. | `CGameObject._process(delta)` gọi `_on_update(delta)` **mỗi frame render** (60–240+ FPS). Trong `cgo_bomber.gd`, `bubble_ticks`, `anim_frame`, `hurrah_ticks`, `start_ticks`, `die_ticks` đều `+= 1` hoặc `-= 1` mỗi frame màn hình! | Mọi trạng thái nhân vật (bị nhốt bóng, nhảy múa thắng trận, chết, chớp mắt) chạy nhanh gấp **2x–8x** tốc độ thật tuỳ tần số quét màn hình. |
| **Bảng hoạt cảnh (`CGameObjectTemplate`)** | Mọi `CGameObject` nạp template từ `ObjectTable` (`sub_4625B7` / `sub_4409CA`), chuyển trạng thái qua `SetGroup(group_idx)` (vtable `+88`). Thời lượng từng frame lấy từ cặp `[logical_image, duration_ticks]` (`-1` là giữ nguyên frame cuối). | `cgo_bomber.gd` không đọc `Character/Cxx_A` trong `objecttable.json` mà tự chia `(anim_frame / 3) % 4`, `(anim_frame / 2) % 3`. | Sai thứ tự frame, sai thời lượng giữ frame (nhảy múa `Hurrah`, bóng nước `Bubble`, ngộp `Locked In`). |
| **Bong bóng ngộp (`CGOBubble` + `CGOBomber`)** | `CGOBomber` chứa sub-object `m_goBubble` (`this + 11635` / byte `+46540`, class `CGOBubble` vtable `0x7A8BEC`, template `"Bomb/Bubble"`). Có 3 group: `0: Lock`, `1: ExpLive`, `2: ExpKill`. | Không dùng `CGOBubble` hay template `"Bomb/Bubble"` trong `objecttable.json`. Vẽ trực tiếp `Bomb/Bubble00` frame `3..5` và `6..8` trong `cgo_bomber.gd`. | Hiển thị sai hoàn toàn: đang bị nhốt nhưng lại phát lặp lại frame bóng nổ chết (`3..5`) và bóng nổ cứu sống (`6..8`), cộng với lỗi trừ tick theo FPS khiến bóng nổ tức thì. |
| **Thú cưỡi (`CGOShip` + `CShipAttr`)** | `CGOBomber` chứa sub-object `m_goShip` (`this + 11574` / byte `+46296`, class `CGOShip` vtable `0x7AA18C`). Thông số thú cưỡi đọc từ bảng **`CShipAttr[12]`** trong `CItemResourceMan` (`this + 62520`, `sub_586789`, dòng 364319) và kích hoạt 5 cờ năng lực qua `sub_585800` (dòng 363313). | `citem_attr.gd` bỏ qua mảng `"categories"` trong `item_attr.json` (chính là bảng `CShipAttr[12]`). `cgo_bomber.gd` tự hardcode `match mount_id` với thông số đoán mò. | Sai tốc độ Đĩa bay (`Airship` bị gán 7 thay vì 10), thiếu cờ `m_fAbNotEatItem` (cưỡi đĩa bay vẫn ăn được đồ), thiếu cờ `m_fAbTank` (xe tăng bắn đạn giả thay vì bắn `CGOBomb`). |
| **Tia nước nổ (`CGOFlame`)** | Class **`CGOFlame`** (vtable `0x7A9C3C`, dòng 98690), template `"Flame/Flame"` (`Bomb/Fire00`, 76 group tâm/thân/ngọn 4 hướng). Mỗi ô bản đồ giữ tối đa 15 segment (`sub_454188`), mỗi tick `++counter`, khi `counter >= frame_count` (`sub_45FE8B`) thì xoá ngay segment (`sub_45436D`). | Dùng `CGOExplosion` với sprite `"Bomb/BombExplosion001"`. Lỗi logic trong `_tick_animation` trừ `anim_tick_timer -= frame_duration_sec` trước khi `CGOExplosion._process` kiểm tra `queue_free()`. | Điều kiện `anim_tick_timer >= 2.0 * TICK_SEC` trong `CGOExplosion._process` **không bao giờ thoả mãn**, khiến node nổ không bao giờ `queue_free()` mà kẹt vĩnh viễn ở frame cuối (hạt nước li ti). |

---

## 2. Phân Tích Chi Tiết 5 Vấn Đề Theo Mã Nguồn C (`CA.exe.c`)

### Vấn đề 1: Bot AI tự chạy/chết làm thoát trận & Trạng thái bị nhốt bóng nước sai, nổ quá nhanh

#### 1.1. Tại sao NPC (Bot Bazzi) vẫn chạy và làm thoát game?
- Trong `Client/scripts/map_view.gd`:
  - Biến `spawn_monsters_enabled := false` (dòng 21) chỉ tắt quái PvE (`_spawn_monsters`), nhưng trong `_spawn_players` (dòng 376–385) vẫn luôn sinh `_players[1]` (`Bot Bazzi`) với `is_bot = true`.
  - Ở vòng lặp `_process` (dòng 1132–1133): `if p2.is_bot: _update_bot(p2, delta)` vẫn chạy mỗi frame, khiến Bot tự đi đặt bom, tự dính bom chết.
  - Khi Bot chết, `_check_match_status()` (dòng 937–952) thấy `not p2_alive` liền bật `_match_over = true`, và sau 6.5 giây (dòng 1099–1103) gọi `Session.goto("prepare")` thoát khỏi màn chơi!
  - **Cần sửa:** Thêm cờ `@export var bot_ai_enabled := false` (hoặc tắt AI khi test map `DevTest01` / chế độ test) để `_players[1]` đứng yên làm hình nộm (dummy) cho bạn test va chạm, cứu/giết, và không tự kết thúc trận khi test.

#### 1.2. Đối chiếu trạng thái bị nhốt bóng nước (`CGOBubble` & `CGOBomber`) với `CA.exe.c`
Trong `AnalizeTWClient/CA.exe.c`, cơ chế bị nhốt bóng nước được định nghĩa qua 4 hàm cốt lõi:

1. **Khi bắt đầu bị nhốt (`CGOBomber::sub_44DA8F`, dòng 93193 & `sub_443EF5`, dòng 85487):**
   ```c
   // CA.exe.c dòng 93296
   sub_443EF5((void *)(this + 46540), v14, 56, 0);
   ```
   - Đặt group hoạt cảnh của `CGOBomber` thành **group `56` (`Locked In Stop`)** (hoặc `52..55` `Locked In Move Left/Up/Right/Down` khi di chuyển chậm trong bóng). Trong `ObjectTable` (`Character/C00_A`), các group `25` và `52..56` dùng sprite **`Character/Cxx-Die` frame `0`** (`[[0, 32767], [1, 32767]]`), **KHÔNG PHẢI** `Character/Cxx-Faint` (group `2` `Faint` chỉ dùng khi bị choáng 80 tick trong `sub_4470AF`).
   - Kích hoạt `m_goBubble` (`this + 46540` / dword `this + 11635`, template `"Bomb/Bubble"` ID=6 trong `objecttable.json`) ở **group `0` (`00 Lock`)** và reset bộ đếm `m_goBubble.counter = 0` (`this + 11642`).
   - Trong `objecttable.json` (ID=6 `Bomb/Bubble`), 3 group của `Bomb/Bubble00` là:
     - **Group `0` (`00 Lock` - Đang bị nhốt):** `[[0, 4], [1, 4], [2, 4], [6, -1]]` → Phát 3 frame phồng bóng `0, 1, 2` (mỗi frame 4 tick = 120ms, tổng 12 tick = 360ms), sau đó **giữ cố định ở frame `6` (`duration = -1`)** suốt thời gian bị nhốt!
     - **Group `1` (`01 ExpLive` - Được cứu sống):** `[[6, 4], [7, 4], [8, 4]]` (12 tick = 360ms), gọi bởi `CGOBomber::sub_44A18B` (dòng 90458) cùng với group `26` (`Release`) của nhân vật và cấp `33` tick (`1.0s`) bất tử sau khi được cứu (`sub_437FB8(this + 11541, 33)`).
     - **Group `2` (`02 ExpKill` - Bóng vỡ chết):** `[[3, 4], [4, 4], [5, 4]]` (12 tick = 360ms), gọi bởi `CGOBomber::sub_44A0C8` (dòng 90426) cùng với group `1` (`Die`) của nhân vật.

2. **Hiệu ứng tối màu bóng và di chuyển chậm khi bị nhốt (`CGOBubble::sub_443F1D`, dòng 85496 & `CGOBomber::sub_4503B5`, dòng 95534):**
   - Trong `CGOBubble::sub_443F1D`:
     ```c
     n150 = *(_DWORD *)(this + 28); // m_goBubble.counter (đơn vị: tick 30ms)
     n128 = 128;
     if ( n150 > 150 ) {
       n128 = 110 * (n150 - 150) / 50 + 128; // Tăng dần độ đậm từ 128 -> 238 trong 50 tick cuối (150..200)
       if ( n128 > 256 ) n128 = 256;
     }
     ```
   - Trong `CGOBomber::sub_4503B5` (case `52..55`, dòng 95534): Khi bị nhốt trong bóng, nhân vật **vẫn di chuyển được rất chậm**: cứ mỗi **2 tick (60ms)** nhích **1 pixel** (`if (++*(this + 12675) == 2) sub_44FED9(this, dir, 1)` → tốc độ `0.5 px/tick` = `16.67 px/s`).

3. **Thời gian tồn tại của bóng, thời gian ân hạn (Grace Period) và quy tắc miễn nhiễm tia nước (`sub_4F3D22`, dòng 235114 & `CGOBomber::sub_449CB9`, dòng 90243):**
   - Trong `sub_4F3D22` (dòng 235114):
     ```c
     if ( sub_443C2E(n7_1) ) {
       n16 = n7_1[11642]; // m_goBubble.counter (tăng +1 mỗi tick 30ms)
       if ( n16 < 16 )
         return;          // 16 tick đầu tiên (480ms): Ân hạn lúc bóng vừa phồng, KHÔNG AI có thể chạm nổ hay cứu!
       if ( n16 < 200 ) {
         // Kiểm tra va chạm hình chữ nhật (diện tích giao >= 400 px^2) với các bomber khác:
         // - Cùng màu đội (m_coloridx): Cứu sống (sub_44A18B)
         // - Khác màu đội: Chạm vỡ bóng giết (sub_44A0C8)
       }
       // Khi n16 >= 200 (200 tick * 30ms = 6.0 giây): Tự nổ bóng chết (sub_44A0C8)!
     }
     ```
   - Trong `CGOBomber::sub_449CB9` (dòng 90243, vtable `+140` được gọi ở đầu hàm kiểm tra trúng tia nước `sub_4EDB76` dòng 230164):
     ```c
     BOOL __thiscall CGOBomber::sub_449CB9(_DWORD *this) {
       return sub_43827E((int)(this + 2)) != 0
           && (*(int (__thiscall **)(_DWORD *))(*this + 84))(this) != 1
           && !sub_443C2E(this) // <--- ĐANG TRONG BÓNG NƯỚC THÌ MIỄN NHIỄM TIA NƯỚC BOM NỔ!
           ...
     ```
     **Cực kỳ quan trọng:** Trong game gốc, **tia nước của quả bom khác nổ KHÔNG làm vỡ bóng nước đang nhốt nhân vật** (`!sub_443C2E(this)`). Bóng nước chỉ vỡ khi hết 200 tick (6.0 giây), bị đối phương/quái chạm vào (sau 16 tick đầu), hoặc bị phi tiêu (`CGODart`) bắn trúng!

4. **Tại sao trong code Godot hiện tại bóng bị nhốt sai hình và nổ quá nhanh?**
   - **Lỗi 1 (Trừ tick theo FPS render):** Trong `cgo_bomber.gd` (dòng 471–476), `bubble_ticks -= 1` nằm trong `_on_update(delta)` được gọi mỗi frame `_process(delta)` (không phải tick 30ms). Ở màn hình 144Hz–240Hz, 166 tick bị trừ hết chỉ trong **0.7 – 1.1 giây**!
   - **Lỗi 2 (Tia nước làm nổ bóng ngay trong cùng 1 đợt nổ dây chuyền):** Trong `map_view.gd` (dòng 600–602):
     ```gdscript
     if p.in_bubble:
         p.pop_kill()
     ```
     Khi 2 quả bom nổ dây chuyền (hoặc bom nổ cạnh xe tăng), tia nổ thứ nhất vừa gọi `p.trap_in_bubble()`, tia nổ thứ hai trong cùng frame thấy `p.in_bubble == true` liền gọi `p.pop_kill()` làm nhân vật **vừa vào bóng đã nổ chết ngay lập tức trong 0ms**!
   - **Lỗi 3 (Sai frame hoạt cảnh bóng):** Trong `cgo_bomber.gd` (dòng 567–570), khi đang bị nhốt lại vẽ `b_frame = 3 + ((anim_frame / 2) % 3)` (tức frame `3, 4, 5` là hoạt cảnh `ExpKill` lúc bóng vỡ chết!) và `6 + ((anim_frame / 2) % 3)` (frame `6, 7, 8` là `ExpLive` lúc bóng vỡ cứu sống!).

---

### Vấn đề 2: Xe tăng (`Ship/Tank`) trong game gốc bắn được bom và có tốc độ di chuyển riêng

Đối chiếu với `CA.exe.c`:
1. **Định nghĩa `Ship/Tank` trong bảng `CShipAttr` (`CItemResourceMan`, dòng 365532 & `Client/data/item_attr.json`):**
   - Trong `Client/data/item_attr.json`, mục `"categories"` thực chất là mảng **`CShipAttr[12]`** (mỗi phần tử 192 byte tại `CItemResourceMan + 62520`, tra cứu qua `sub_586789` dòng 364319):
     ```json
     {"id": 12, "name": "Ship/Tank", "fields": [1, 5, 0, 5, 0, 0, 0, 0]}
     ```
   - Ý nghĩa 8 trường `fields` trong `CShipAttr` (`sub_45C438` dòng 106208 & `sub_585800` dòng 363313):
     - `fields[0] = 1`: Loại di chuyển mặt đất (`1` = mặt đất, `2` = bay trên không).
     - `fields[1] = 5`: **Tốc độ di chuyển riêng của xe tăng (`m_nShipSpeed = 5`**, tức `5 px / 30ms tick` = `166.67 px/s`). Hàm lấy tốc độ `CGOBomber::sub_44A30F` (dòng 90512) kiểm tra: nếu `m_goShip.IsValid() != 0` (`a1 + 46304`), nó trả về tốc độ riêng của `m_goShip` (`a1 + 46424`) thay vì `m_nSpeed` của nhân vật!
     - `fields[2] = 0`: Tốc độ phụ (`0`).
     - `fields[3] = 5`: Năng lực đặc biệt ID `5` → `sub_585800` gọi `sub_447DFC(bomber, 1)` bật cờ **`m_fAbTank = 1`** tại `CGOBomber + 46044` (`this + 11511`, kiểm tra qua `sub_447DF1` và `CBombOwner::sub_447E26` tại vtable `+48`).

2. **Cơ chế Xe tăng bắn bom thật (`CGOBomb`) trong `CA.exe.c` (KHÔNG PHẢI bắn đạn tên lửa giả):**
   - Trong code Godot hiện tại (`map_view.gd` dòng 554–571, 1326), xe tăng đang bị chế thành bấm `Ctrl` bắn ra sprite `"Item/SkillBombMissile"` bay như viên đạn. **Điều này hoàn toàn sai so với game gốc.**
   - Trong `CA.exe.c` (`sub_4F0C84` dòng 232563, `CBombOwner::sub_43866E` dòng 74272, `CBombOwner::sub_447E31` dòng 88804, `sub_4E5022` dòng 222029, `CGOBomb::sub_442542` dòng 84026, `CGOBomb::sub_442948` dòng 84200):
     1. **Số lượng bom được phép đặt/bắn mở khóa lên tối đa (`bombs_max`):**
        - Tại `CBombOwner::sub_43866E` (dòng 74272), hàm kiểm tra: nếu `m_fAbTank == 1` (`(*this + 48) != 0`), nó gọi `sub_5C6CAB(...)` tra bảng thuộc tính nhân vật và **trả về `bombs_max`** (số bom tối đa của nhân vật đó trong `bomber_attr.json`), thay vì `bombs_cur`!
        - Ví dụ: Bazzi (`C00`) mới vào trận chỉ có 1 bom (`bombs_cur = 1`), nhưng khi leo lên Tank sẽ bắn được tối đa **10 bom** liên thanh (`bombs_max = 10`); Dao (`C01`) bắn được tối đa **7 bom**; Lodumani (`C14`) bắn được tối đa **6 bom**!
     2. Khi người chơi cưỡi Tank bấm **phím đặt bom (`Space`)**, hệ thống gọi `CBombOwner::sub_447E31` (vtable `+52`):
        - Sinh ra một quả bóng nước **`CGOBomb` thật** (dùng chỉ số `power_cur`, `bomb_skin` của người chơi, giới hạn kiểm tra theo `bombs_max`).
        - Nếu đang cưỡi Tank (`sub_447DF1 != 0`), đặt `*(CGOBomber + 12682) = 0`.
     3. Trong `CGOBomber::sub_4503B5` (dòng 95167–95190), khi `*(this + 12682) >= 0`, `m_goShip` (`Ship/Tank`) chuyển sang **group `dir + 8` (`08 Shoot Left`, `09 Shoot Up`, `10 Shoot Right`, `11 Shoot Down`)** trong **24 tick (720ms)** (6 frame × 4 tick trong `objecttable.json` ID=947).
     4. Ngay tại thời điểm đặt bom (`sub_4F0C84` dòng 232730), vì `CBombOwner::sub_447E26()` (`m_fAbTank`) khác 0, game gọi **`sub_4E5022(CMap, row, col, &target_row, &target_col, dir)`**:
        - Hàm `sub_4E5022` (dòng 222029) quét tia theo hướng nhìn `dir` của xe tăng qua các ô trống liên tiếp (`sub_4E4681` & `sub_4E3A68`) cho đến trước vật cản (tường, hộp, bom khác, hoặc người chơi khác) để tìm ô đích `(target_row, target_col)`.
        - Nếu phía trước có ít nhất 1 ô trống (`sub_4E5022` trả về `1`), quả bom vừa đặt được kích hoạt trạng thái trượt/bắn tới ô đích qua **`CGOBomb::sub_442542(bomb, target_row, target_col, dir)`** (bật cờ `bomb + 256 = 1`).
        - Mỗi tick 30ms, `CGOBomb::sub_443339` gọi **`sub_442948`** (dòng 84200) đẩy quả bom bay thẳng dọc hànhlang tới `(target_col, target_row)` với tốc độ **20 px/tick** (`666.67 px/s`). Nếu trên đường bay chạm vào tia nổ đang hoạt động (`sub_4428F7`), quả bom phát nổ ngay lập tức tại ô đó!
        - Nếu ô ngay trước mặt xe tăng bị chặn (`sub_4E5022` trả về `0`): nếu ô trước mặt đang có lửa nổ thì bom nổ ngay tại chỗ (dòng 232797), ngược lại quả bom nằm lại tại ô hiện của xe tăng như đặt bom bình thường (`sub_4E8851`, dòng 232827).

---

### Vấn đề 3: Lỗi tia nước nổ xong không biến mất hẳn mà để lại hạt

Đây là sự kết hợp của **1 lỗi logic nghiêm trọng trong `CGameObject._tick_animation` / `CGOExplosion._process`** và **1 sai lệch trong việc chọn class/template đối tượng nổ**:

1. **Nguyên nhân trực tiếp khiến hạt nước nằm lại vĩnh viễn trên bản đồ (`c_game_object.gd` & `cgo_explosion.gd`):**
   - Hãy xem `Client/scripts/objects/c_game_object.gd` (dòng 83–106) và `Client/scripts/objects/cgo_explosion.gd` (dòng 15–19):
     ```gdscript
     # c_game_object.gd
     func _process(delta: float) -> void:
         _tick_animation(delta)
         _on_update(delta)

     func _tick_animation(delta: float) -> void:
         ...
         var frame_duration_sec: float = duration_ticks * TICK_SEC # 2 * 0.03 = 0.06s
         if anim_tick_timer >= frame_duration_sec:
             anim_tick_timer -= frame_duration_sec # <--- TRỪ VỀ ~0.0 NGAY TẠI ĐÂY!
             anim_frame_idx += 1
             if anim_frame_idx >= current_frames.size():
                 if anim_loop:
                     anim_frame_idx = 0
                 else:
                     anim_frame_idx = current_frames.size() - 1
                     return
     ```
     Và trong `cgo_explosion.gd`:
     ```gdscript
     func _process(delta: float) -> void:
         super._process(delta)
         # Auto remove when animation finishes
         if anim_frame_idx >= current_frames.size() - 1 and anim_tick_timer >= 2.0 * TICK_SEC:
             queue_free()
     ```
   - **Giải phẫu lỗi:**
     - Frame cuối cùng của `EXPLOSION_FRAMES` là `[9, 2]` (`anim_frame_idx == 9`, `duration_ticks == 2`, tức `frame_duration_sec = 2.0 * TICK_SEC`). Hình ảnh của frame 9 trong `Bomb/BombExplosion001` chính là vài hạt bọt nước nhỏ li ti lúc tia nước tan.
     - Trong mỗi frame, `CGOExplosion._process(delta)` gọi `super._process(delta)` **trước**.
     - Ngay khoảnh khắc `anim_tick_timer` tích luỹ đủ `>= 2.0 * TICK_SEC`, hàm `_tick_animation(delta)` của lớp cha chạy `anim_tick_timer -= frame_duration_sec` (trừ `anim_tick_timer` về `< 2.0 * TICK_SEC`, ví dụ `0.004s`) rồi mới kẹp `anim_frame_idx = current_frames.size() - 1` và thoát ra!
     - Khi luồng chạy quay về dòng 18 của `CGOExplosion._process(delta)`, biến `anim_tick_timer` **vừa bị lớp cha trừ mất `2.0 * TICK_SEC`**, nên điều kiện `anim_tick_timer >= 2.0 * TICK_SEC` **LUÔN LUÔN SAI (`false`)**!
     - Hậu quả: **`queue_free()` không bao giờ được gọi!** Mọi node `CGOExplosion` từng sinh ra đều kẹt vĩnh viễn ở frame 9 (hạt nước) trên bản đồ, đồng thời làm `get_danger_map()` (dòng 619) tưởng ô đó vẫn đang có lửa nổ mãi mãi!

2. **Đối chiếu với `CGOFlame` trong `CA.exe.c` (dòng 98690–98960):**
   - Trong `CA.exe.c`, tia nước nổ của bom không dùng `Bomb/BombExplosion001` (vốn chỉ là hiệu ứng phụ) mà là class **`CGOFlame`** (vtable `0x7A9C3C`) gắn với `ObjectTable` template **`"Flame/Flame"`** (ID=328 trong `Client/data/objecttable.json`, trỏ tới sprite **`"Bomb/Fire00"`** gồm 76 group):
     - **Tâm nổ (`sub_4E61E3`, dòng 223265):** Dùng group `power - 1` (`00 FireC01`..`14 FireC15`, từ 9 đến 18 frame, mỗi frame 1 tick = 270ms–540ms).
     - **Tia nổ 4 hướng Trái/Lên/Phải/Xuống (`sub_4E3CBE`, dòng 220918):** Dùng group `15 * dir + 14 + remaining_range` (trong đó `remaining_range = power - step + 1`, gồm `15..29 FireL01..15`, `30..44 FireU01..15`, `45..59 FireR01..15`, `60..74 FireD01..15`, mỗi group đúng 19 frame = 570ms; tự động hiển thị đúng đốt thân tia nước ở gần tâm và ngọn sóng nước ở đầu mút). Bộ đếm `counter` khởi tạo bằng `-(step - 1)` để tạo hiệu ứng sóng nước lan dần mỗi ô 1 tick (30ms).
     - **Xoá sạch tuyệt đối khi hết frame (`CGOFlame::sub_45436D`, dòng 98807):** Mỗi tick 30ms tăng `++counter`; ngay khi `counter >= sub_45FE8B(template, group)` (tổng số frame của group), segment bị xoá ngay khỏi mảng (`--count`), không bao giờ giữ lại frame cuối.

---

### Vấn đề 4: Khi cưỡi Đĩa bay (`Ship/Airship`) phải có tốc độ riêng và không ăn được đồ, chỉ được đặt bom

Đối chiếu với `CA.exe.c` và `Client/data/item_attr.json`:
1. **Định nghĩa `Ship/Airship` (Đĩa bay / UFO) trong bảng `CShipAttr` (`item_attr.json` mục `"categories"`):**
   ```json
   {"id": 1, "name": "Ship/Airship",       "fields": [2, 10, 0, 1, 2, 0, 0, 0]},
   {"id": 5, "name": "Ship/AirshipBroken", "fields": [2,  2, 0, 1, 2, 0, 0, 0]}
   ```
   Cùng tra cứu qua `sub_45C438` (dòng 106208) và `sub_585800` (dòng 363313):
   - `fields[0] = 2`: Loại bay (`n2 == 2` → đặt cờ bay tại `CGOShip + 116`).
   - `fields[1] = 10`: **Tốc độ riêng của Đĩa bay là `10`** (`10 px / 30ms tick` = `333.33 px/s`, tốc độ tối đa trong game! Đĩa bay hỏng `AirshipBroken` thì có tốc độ riêng là `2`). Trong `cgo_bomber.gd` dòng 308 hiện tại đang gán sai `m_speed = 7`.
   - `fields[3] = 1` (Năng lực ID `1`): Trong `sub_585800` (dòng 363324):
     ```c
     v4 = a2 - 1;
     if ( v4 == 0 )
       return sub_447D45(a4, a3); // Đặt CGOBomber + 11502 (byte +46008): m_fAbNotEatItem = 1!
     ```
     Trong hàm debug dump `CGOBomber::sub_4491A3` (dòng 89793), trường `this + 11502` (đọc bởi `sub_447D6F`) có tên gốc chính xác là **`m_fAbNotEatItem`**!
   - `fields[4] = 2` (Năng lực ID `2`): Trong `sub_585800` (dòng 363327):
     ```c
     v5 = v4 - 1;
     if ( v5 == 0 )
       return sub_447D10(a4, a3); // Đặt CGOBomber + 11496 (byte +45984): m_fAbPassBox = 1!
     ```
     Trường `this + 11496` (đọc bởi `sub_447D3A`) có tên gốc là **`m_fAbPassBox`** (đi xuyên qua hộp phá được và không đẩy hộp `CGOTileMovableBox` trong `sub_4EE0B1` dòng 230392).

2. **Cơ chế chặn ăn đồ khi `m_fAbNotEatItem == 1` trong `CA.exe.c` (`sub_4EF031`, dòng 231228):**
   ```c
   result = (char **)sub_447D6F((void *)n7); // Kiểm tra m_fAbNotEatItem (this + 46008)
   if ( result == nullptr )                  // Chỉ khi m_fAbNotEatItem == 0 mới được ăn item!
   {
     v10 = v17; // CGOItem tại ô hiện tại
     if ( sub_43827E((int)(v17 + 8)) != 0 && sub_4E9E6E(v10) != 0 )
       return sub_4E91BC((char *)(this + 11976), n7a, v11, v12); // Ăn item
   }
   ```
   - Khi cưỡi `Ship/Airship`, `m_fAbNotEatItem` bằng `1`, nên `sub_4EF031` bỏ qua hoàn toàn việc nhặt `CGOItem` (đĩa bay lướt qua phía trên vật phẩm, vật phẩm vẫn nằm nguyên dưới đất), trong khi hàm đặt bom `sub_4F0C84` vẫn cho phép đặt bom bình thường.
   - Khi đĩa bay trúng tia nổ (`sub_44AF53` → sau 50 tick gọi `sub_44AFF6` dòng 91028 → gọi `sub_586DD8` dòng 364698), `sub_585800` được gọi với `a3 = 0` để trả `m_fAbNotEatItem = 0` và `m_fAbPassBox = 0`, khôi phục tốc độ gốc `m_nSpeed` của nhân vật.
   - **Lỗi trong Godot hiện tại:** `map_view.gd:_check_item_pickup(p)` (dòng 493–508) không hề kiểm tra cờ `m_fAbNotEatItem` (hoặc `p.can_eat_item()`), khiến nhân vật cưỡi đĩa bay ăn sạch mọi vật phẩm đi qua (thậm chí ăn luôn thú cưỡi khác hoặc ăn Roller làm ghi đè tốc độ `speed` của đĩa bay!).

---

### Vấn đề 5: Nhân vật nhảy múa khi thắng trận (`Hurrah`) quá nhanh

Đối chiếu với `CA.exe.c` và `Client/data/objecttable.json`:
1. **Định nghĩa hoạt cảnh `03 Hurrah` trong `ObjectTable` (`Character/C00_A`, ID=58 trong `Client/data/objecttable.json`):**
   - Khi thắng trận, `CGOBomber::sub_44D9BC` (dòng 93157) bật `m_fWin = 1` (`this + 11478`) và chuyển nhân vật sang **group `3` (`03 Hurrah`)**:
     ```json
     {
       "state": "03 Hurrah",
       "sprite": "Character/C00-Hurrah_A",
       "frames": [
         [0, 66],
         [1, 6], [0, 6], [2, 6], [0, 6],
         [3, 6], [0, 6], [3, 6], [0, 6], [3, 6], [0, 6], [3, 6], [0, 6],
         [1, 6], [0, 6], [2, 6], [0, 6],
         [3, 6], [0, 6], [3, 6], [0, 6], [3, 6], [3, 6], [0, 6]
       ]
     }
     ```
   - Trong `CA.exe`, mỗi đơn vị thời lượng là **1 tick = 30ms**:
     - Khi bắt đầu hoặc lặp chu kỳ `Hurrah`, nhân vật đứng ở tư thế chuẩn bị `frame 0` trong **66 tick (`1.98 giây`)**.
     - Sau đó mới nhún nhảy xen kẽ `1 -> 0 -> 2 -> 0 -> 3 -> 0...`, mỗi động tác giữ trong **6 tick (`180 ms`)**.
     - Tổng thời gian 1 chu kỳ nhảy múa là **204 tick (`6.12 giây`)**.

2. **Tại sao trong Godot hiện tại nhân vật nhảy múa nhanh như máy khâu?**
   - Trong `Client/scripts/objects/cgo_bomber.gd`:
     - Dòng 493 (`_on_update(delta)`):
       ```gdscript
       elif hurrah_ticks > 0:
           anim_frame += 1
           _update_visuals()
       ```
     - Dòng 637 (`_update_visuals()`):
       ```gdscript
       "hurrah":
           act_name = "Hurrah"
           f_idx = (anim_frame / 3) % 4
       ```
   - Có **2 lỗi chồng lên nhau**:
     1. `_on_update(delta)` chạy theo mỗi frame render (`_process`), không phải tick 30ms.
     2. Công thức `(anim_frame / 3) % 4` chỉ giữ mỗi frame trong **3 frame màn hình** (tức `50ms` ở 60FPS, hoặc chỉ **`12ms–20ms`** ở 144Hz–240Hz) và xoay vòng `0 -> 1 -> 2 -> 3` liên tục mà không có nhịp nghỉ `[0, 66]` lẫn nhịp trả về frame `0` (`[1, 6], [0, 6], [2, 6], [0, 6]`) của bảng `ObjectTable`!

---

## 3. Cấu Trúc Cần Sửa Trong Mã Nguồn Hiện Tại (`Client/scripts/`)

Để mã nguồn bám sát 100% định nghĩa đối tượng của `CA.exe.c` và giải quyết triệt để cả 5 vấn đề trên (cũng như ngăn ngừa các lỗi tương tự cho toàn bộ object khác), cần tái cấu trúc các file sau:

### 3.1. `Client/scripts/objects/c_game_object.gd` (`CGameObject`)
1. **Đưa toàn bộ cập nhật logic về Fixed Tick 30ms (`TICK_SEC = 0.03`):**
   - Tách bộ tích luỹ `_tick_accum += delta` trong `CGameObject._process(delta)` để gọi hàm ảo `_on_tick()` đúng mỗi **30ms/lần** (giống hệt `CGameStage::sub_4F5658`), tách biệt với `_on_update(delta)` dùng cho di chuyển mượt.
2. **Sửa lỗi kết thúc hoạt cảnh không lặp (`anim_loop == false`) trong `_tick_animation`:**
   - Thêm biến trạng thái `anim_finished: bool = false` và signal `animation_finished`.
   - Khi `anim_frame_idx >= current_frames.size()` và `not anim_loop`: đặt `anim_finished = true`, giữ `anim_frame_idx = current_frames.size() - 1`, phát signal `animation_finished` và không tiếp tục trừ `anim_tick_timer` vô tận.
   - Hỗ trợ `duration_ticks == -1` (giữ frame vĩnh viễn theo đúng `CGameObjectTemplate::sub_45F608`, dùng cho `Bomb/Bubble` group `00 Lock` frame `[6, -1]`).

### 3.2. `Client/scripts/objects/citem_attr.gd` (`CItemResourceMan` / `CItemAttr` / `CShipAttr`)
1. **Đọc bảng `CShipAttr` từ trường `"categories"` của `res://data/item_attr.json`:**
   - Lưu bảng `_ships_by_id: Dictionary` và `_ships_by_name: Dictionary` ánh xạ cả 12 loại thú cưỡi (`Ship/Airship`, `Ship/Owl`, `Ship/Turtle0`, `Ship/Turtle1`, `Ship/AirshipBroken`, `Ship/Octopus0`, `Ship/Octopus1`, `Ship/RailCar`, `Ship/Chicken`, `Ship/Kart`, `Ship/Tank`).
   - Cung cấp hàm `CItemAttr.get_ship_attr(ship_key: Variant) -> Dictionary` trả về đúng cấu trúc `CShipAttr` từ `CA.exe.c` (`sub_45C438` & `sub_585800`):
     - `is_flying`: `fields[0] == 2`
     - `speed_normal`: `fields[1]` (Airship = `10`, Turtle1 = `9`, Turtle0 = `2`, Owl = `5`, Tank = `5`, Kart = `5`)
     - `speed_alt`: `fields[2]` (Kart/RailCar = `10`)
     - Cờ năng lực từ `fields[3..7]`:
       - Có `1` → `ab_not_eat_item = true` (`m_fAbNotEatItem`)
       - Có `2` → `ab_pass_box = true` (`m_fAbPassBox`)
       - Có `4` → `ab_kart = true`
       - Có `5` → `ab_tank = true` (`m_fAbTank`)

### 3.3. `Client/scripts/objects/cgo_bomber.gd` (`CGOBomber` + `CGOBubble` + `CGOShip`)
1. **Nạp bảng hoạt cảnh nhân vật từ `res://data/objecttable.json` (`Character/Cxx_A`) và `Bomb/Bubble`:**
   - Thay toàn bộ các phép chia frame tự chế (`(anim_frame / 3) % 4`, `anim_frame % 5`) bằng bộ phát frame chuẩn theo bảng `[logical_image, duration_ticks]` của `Character/Cxx_A` trên chu kỳ 30ms/tick:
     - `03 Hurrah`: chạy đúng mảng 24 cặp `[[0, 66], [1, 6], [0, 6], ...]` (204 tick/chu kỳ).
     - `20..23 Walk`: `[[0, 3], [1, 3], [2, 3], [0, 3], [3, 3], [4, 3]]` (18 tick/chu kỳ).
     - `16..19 Throw`: `[[.., 2], [.., 1], [.., 1], [.., 2]]` (6 tick).
     - `25 / 52..56 Locked In`: `Character/Cxx-Die` frame `0`.
     - `26 Release`: `Character/Cxx-Hurrah_A` `[[0, 8], [3, 4], [0, 4]]` (16 tick).
     - `01 Die`: đúng bảng 44 cặp frame của `Character/C00-Die` (92 tick).
2. **Chuẩn hóa `m_goBubble` (`CGOBubble`) theo `sub_44DA8F`, `sub_443F1D`, `sub_4F3D22`:**
   - Chuyển sang đếm `bubble_elapsed_ticks` theo **fixed tick 30ms** từ `0` đến `200` (`6.0 giây`).
   - **16 tick đầu (`0..15`, `480ms`):** Ân hạn lúc bóng phồng (`can_pop_or_rescue() -> bubble_elapsed_ticks >= 16`).
   - **Hoạt cảnh bóng (`Bomb/Bubble00`):**
     - Khi bị nhốt (`Lock`): chạy `[[0, 4], [1, 4], [2, 4], [6, -1]]` (phồng 3 frame đầu trong 12 tick rồi giữ ở frame `6`). Từ tick `150..200`, tăng độ tối/cảnh báo theo công thức `CGOBubble::sub_443F1D`.
     - Khi được cứu (`ExpLive`): phát `[[6, 4], [7, 4], [8, 4]]` (12 tick) + nhân vật phát group `26 Release` (16 tick) + cấp `rescue_invuln_ticks = 33` (`sub_44A18B`).
     - Khi nổ chết (`ExpKill`): phát `[[3, 4], [4, 4], [5, 4]]` (12 tick) đè lên nhân vật đang ở group `01 Die`, hết 12 tick thì ẩn bóng (`sub_4503B5` case 1).
   - **Di chuyển chậm trong bóng (`sub_4503B5` case `52..55`):** Cho phép nhích `1 px` mỗi `2 tick` (`16.67 px/s`) khi người chơi bấm phím di chuyển lúc đang bị nhốt.
   - **Hàm kiểm tra có thể trúng tia nước `can_be_hit_by_flame()` (`CGOBomber::sub_449CB9`):** Trả về `false` khi `!alive`, `in_bubble` (`!sub_443C2E`), `ship_dismount_ticks > 0` (`m_nShipRideCount < 0`, 50 tick bất tử khi nổ thú cưỡi), hoặc `rescue_invuln_ticks > 0` (`sub_446BF6`, 33 tick sau khi được cứu).
3. **Chuẩn hóa `m_goShip` (`CGOShip`) theo `CShipAttr`:**
   - Khi gọi `equip_mount(mount_id)`: tra `CItemAttr.get_ship_attr(mount_id)` để gán `mount_speed`, `m_fAbNotEatItem`, `m_fAbPassBox`, `m_fAbTank`.
   - Không ghi đè biến `base_speed` của nhân vật; hàm lấy tốc độ hiện tại trả về `mount.speed` khi `mount != null` (`CGOBomber::sub_44A30F`), và khi `destroy_mount()` (kèm 50 tick bất tử `ship_dismount_ticks = 50` theo `sub_44AF53`) thì tự động trở về `speed` thật của nhân vật.
   - Nạp hoạt cảnh của thú cưỡi từ `objecttable.json` (`Ship/Tank`, `Ship/Airship`, `Ship/Owl`, `Ship/Turtle0`, `Ship/Turtle1`...) gồm cả group `00..03 Move`, `04..07 Stop`, và `08..11 Shoot` (24 tick cho `Ship/Tank`).

### 3.4. `Client/scripts/objects/cgo_explosion.gd` & `c_map_action_bomb.gd` (`CGOFlame` & `CMapActionBomb`)
1. **Sửa dứt điểm lỗi để lại hạt nước & nâng cấp lên `CGOFlame` (`Flame/Flame`):**
   - Trong `cgo_explosion.gd`:
     - Nạp các group từ `ObjectTable` entry `"Flame/Flame"` (ID=328, sprite `"Bomb/Fire00"`):
       - Tâm nổ dùng group `clampi(power - 1, 0, 14)` (`FireC01..15`).
       - Tia 4 hướng dùng group `15 * dir + 14 + clampi(power - step + 1, 1, 15)` (`FireL/U/R/D`), với độ trễ lan sóng `delay_ticks = step - 1` (`sub_454188`).
     - Mỗi fixed tick 30ms tăng `tick_counter += 1`; ngay khi `tick_counter >= frames.size()` (`sub_45436D`), gọi **`queue_free()` ngay lập tức** (hoặc xoá segment). Không bao giờ giữ lại frame cuối!
2. **Hỗ trợ Xe tăng bắn bom (`sub_4E5022` & `CGOBomb::sub_442542` / `sub_442948`):**
   - Trong `CMapActionBomb` và `CGOBomb`:
     - Thêm chế độ trượt thẳng tới ô đích `start_tank_shot(target_col: int, target_row: int, dir: int)` theo đúng `CGOBomb::sub_442542` & `sub_442948` (di chuyển 20 px/tick = `666.67 px/s` dọc theo lưới tới `(target_col, target_row)`, nếu đi vào ô đang có `CGOExplosion` / `CGOFlame` thì phát nổ ngay).
     - Thêm hàm `trace_tank_shot_target(start_col: int, start_row: int, dir: int) -> Vector2i` trong `map_view.gd` / `CMapActionBomb` (tương đương `sub_4E5022`) quét các ô trống phía trước theo hướng `dir` (dừng trước tường, hộp, bom, hoặc người chơi khác).

### 3.5. `Client/scripts/map_view.gd`
1. **Thêm `@export var bot_ai_enabled := false`:**
   - Mặc định tắt AI của Bot khi đang ở chế độ test / bản đồ test (`DevTest01` hoặc khi `!bot_ai_enabled`), để nhân vật số 2 đứng yên cho bạn test mà không tự chạy đi chết làm thoát game.
   - Trên bản đồ `DevTest01`, không tự động kích hoạt `_match_over` chuyển về phòng chờ khi bạn giết thử NPC.
2. **Cập nhật `_place_bomb(p: CGOBomber)` cho Xe tăng (`Ship/Tank`):**
   - Khi người chơi cưỡi Tank (`p.m_fAbTank == true`) bấm `Space` (đặt bom):
     - Mở khóa số lượng bom cho phép đặt lên tới **`bombs_max`** của chính nhân vật đó (`CBombOwner::sub_43866E` dòng 74272, kiểm tra qua `p.get_effective_bomb_capacity()`).
     - Gọi `p.trigger_tank_shoot_anim()` (24 tick hoạt cảnh `Ship/Tank` group `dir + 8` + âm thanh `Itm_TankFire`).
     - Đặt quả bom `CGOBomb` thật qua `_map_action_bomb.place_bomb(...)` và tìm ô đích qua `trace_tank_shot_target(p.cell.x, p.cell.y, p.dir)`. Nếu ô đích khác ô hiện tại, gọi `bomb.start_tank_shot(target.x, target.y, p.dir)` để bắn quả bom trượt thẳng tới ô đích!
     - Xoá bỏ hoàn toàn cơ chế đạn tên lửa giả `_tank_projectiles` / `SkillBombMissile`.
3. **Cập nhật `_check_item_pickup(p: CGOBomber)` cho Đĩa bay (`Ship/Airship`):**
   - Kiểm tra `if p.m_fAbNotEatItem: return` ở ngay đầu hàm `_check_item_pickup(p)` (theo đúng `sub_4EF031` dòng 231228).
4. **Cập nhật `_check_player_hit_flame(cell: Vector2i)` và `_check_bubble_touch(p: CGOBomber)`:**
   - Trong `_check_player_hit_flame`: gọi `if not p.can_be_hit_by_flame(): continue` (để người đang trong bóng nước, đang nổ thú cưỡi trong 50 tick, hoặc vừa được cứu trong 33 tick không bị tia nước giết oan).
   - Trong `_check_bubble_touch`: kiểm tra `if not other.can_pop_or_rescue(): continue` (bỏ qua 16 tick = 480ms đầu tiên khi bóng mới phồng theo `sub_4F3D22`).


---

## 4. Kiểm Tra Toàn Bộ 12 Loại Thú Cưỡi (`CShipAttr` / `CGOShip`): Cú, Rùa, Bạch Tuộc, Đĩa Bay, Xe Goòng, Gà, Xe Đua, Xe Tăng

Trong `CA.exe.c` (`CItemResourceMan` dòng 365532, `sub_45C438` dòng 106208, `sub_585800` dòng 363313) và `Client/data/item_attr.json` (mục `"categories"`), toàn bộ 12 loại thú cưỡi được định nghĩa trong bảng **`CShipAttr[12]`**:

### 4.1. Bảng Thông Số Gốc `CShipAttr[12]` vs. Hiện Trạng Godot (`cgo_bomber.gd`)

| ID | Tên gốc (`CShipAttr`) | Tên gọi | `fields` gốc `[loại, tốc_độ, tốc_độ_2, ab0, ab1, ...]` | Thông số thật trong `CA.exe.c` | Hiện trạng trong `cgo_bomber.gd` (dòng 288–322) | Sai lệch / Lỗi |
| :-: | :--- | :--- | :--- | :--- | :--- | :--- |
| **1** | `Ship/Airship` | Đĩa bay (UFO) | `[2, 10, 0, 1, 2, 0, 0, 0]` | Bay (`type=2`), **Speed = 10**, `m_fAbNotEatItem=1` (`ab=1`), `m_fAbPassBox=1` (`ab=2`) | `m_speed = 7`, `can_pass_box = true`, vẫn ăn được đồ | **Sai tốc độ (7 vs 10)**, thiếu cờ cấm ăn đồ (`m_fAbNotEatItem`). |
| **2** | `Ship/Owl` | Cú | `[1, 5, 0, 0, 0, 0, 0, 0]` | Đi bộ (`type=1`), **Speed = 5**, ăn đồ bình thường, không xuyên hộp | `m_speed = 5` | Bị lỗi **ghi đè biến `speed` gốc của nhân vật** khi ăn thêm Giày patin (`Roller`) hoặc khi nổ Cú! |
| **3** | `Ship/Turtle0` | Rùa chậm | `[1, 2, 0, 0, 0, 0, 0, 0]` | Đi bộ (`type=1`), **Speed = 2** (cực chậm). Dùng `Item/ItemCan` biến thành `Turtle1` (`id=4`) | `m_speed = 2` | Đang cưỡi Rùa chậm mà ăn `Item/Roller` trong Godot thì **Rùa lại chạy nhanh lên** (sai với `sub_44A30F`)! Chưa hỗ trợ `ItemCan`. |
| **4** | `Ship/Turtle1` | Siêu rùa (Rùa nhanh) | `[1, 9, 0, 0, 0, 0, 0, 0]` | Đi bộ (`type=1`), **Speed = 9** | `m_speed = 9` | Đang cưỡi Siêu rùa đi qua Rùa chậm dưới đất bị **đổi thành Rùa chậm** (sai với `sub_44780E`)! |
| **5** | `Ship/AirshipBroken` | Đĩa bay hỏng | `[2, 2, 0, 1, 2, 0, 0, 0]` | Bay (`type=2`), **Speed = 2**, `m_fAbNotEatItem=1`, `m_fAbPassBox=1`. Dùng `Item/ItemSpanner` sửa thành `Airship` (`id=1`) | Chưa có trong `match mount_id` (rơi vào `_ -> m_speed = 5`, không xuyên hộp, vẫn ăn đồ) | **Thiếu hoàn toàn định nghĩa `AirshipBroken`** trong `cgo_bomber.gd`! |
| **6** | `Ship/Octopus0` | Bạch tuộc chậm | `[1, 2, 0, 0, 0, 0, 0, 0]` | Đi bộ (`type=1`), **Speed = 2**, **KHÔNG xuyên hộp** (`ab=0`). Dùng `Item/ItemCan` biến thành `Octopus1` (`id=7`) | `m_speed = 2`, **`can_pass_box = true`** | **Gán sai `can_pass_box = true`**! Trong `CShipAttr`, Bạch tuộc là bản tương đương của Rùa trên map biển, không đi xuyên hộp. |
| **7** | `Ship/Octopus1` | Siêu bạch tuộc | `[1, 9, 0, 0, 0, 0, 0, 0]` | Đi bộ (`type=1`), **Speed = 9**, **KHÔNG xuyên hộp** (`ab=0`) | `m_speed = 9`, **`can_pass_box = true`** | **Gán sai `can_pass_box = true`**! |
| **8** | `Ship/RailCar` | Xe goòng | `[1, 2, 10, 0, 0, 0, 0, 0]` | Đi bộ (`type=1`), **Speed = 2** (ngoài đường ray) / **10** (trên đường ray). Dùng `Item/ItemMotor` nâng tốc độ thành `9` (`sub_4485E6`) | Chưa có trong `match mount_id` (`m_speed = 5`) | Thiếu định nghĩa `RailCar`. |
| **9** | `Ship/Chicken` | Gà | `[2, 10, 0, 1, 2, 0, 0, 0]` | Bay (`type=2`), **Speed = 10**, `m_fAbNotEatItem=1`, `m_fAbPassBox=1` | Chưa có trong `match mount_id` | Thiếu định nghĩa `Chicken`. |
| **10, 11** | `Ship/Kart` | Xe đua | `[1, 5, 10, 4, 0, 0, 0, 0]` | Đi bộ (`type=1`), **Speed = 5** (thường) / **10** (Boost `Item/Nitro`, hết xăng `< 240` giảm nửa còn `2`), `ab=4` (`m_fAbKart`, bình xăng 680 tick) | `m_speed = 7` | **Sai tốc độ (7 vs 5/10)**, chưa có trạng thái Boost (`08..11 Boost`). |
| **12** | `Ship/Tank` | Xe tăng | `[1, 5, 0, 5, 0, 0, 0, 0]` | Đi bộ (`type=1`), **Speed = 5**, `ab=5` (`m_fAbTank=1` tại `CGOBomber + 46044`). **Mở khóa đặt bom tới `bombs_max` của nhân vật** (`sub_43866E` dòng 74272). | `m_speed = 5`, bắn đạn giả `SkillBombMissile` bằng `Ctrl`, giới hạn bom theo `bombs_cur` | Phải bắn **`CGOBomb` thật trượt 20 px/tick** khi bấm `Space` đặt bom (`sub_4E5022` & `sub_442948`), và cho phép đặt/bắn tới **`bombs_max`** của nhân vật đó. |

### 4.2. 5 Lỗi Cơ Chế Chung Của Mọi Thú Cưỡi (Cú, Rùa, Bạch Tuộc...) Trong Code Hiện Tại

1. **Lỗi ghi đè tốc độ nhân vật (`m_nSpeed`) và ăn Giày patin (`Item/Roller`) khi đang cưỡi Cú / Rùa:**
   - **Trong `CA.exe.c` (`CGOBomber::sub_44A30F` dòng 90512 & `CGOBomber::sub_447936` dòng 88476):**
     - `CGOBomber` giữ `m_nSpeed` của nhân vật tại `this + 45960` và tốc độ thú cưỡi tại `m_goShip + 128` (`this + 46424`).
     - Hàm lấy tốc độ di chuyển `sub_44A30F`:
       ```c
       if ( sub_43827E(a1 + 46304) == 0 ) // Không cưỡi thú (m_goShip.IsValid() == 0)
         return sub_43827E(a1 + 45960);   // Dùng m_nSpeed của nhân vật
       return sub_43827E(a1 + 46424);     // Đang cưỡi thú -> Luôn dùng tốc độ cố định của thú!
       ```
     - Khi đang cưỡi **Rùa chậm (`speed = 2`)** hoặc **Cú (`speed = 5`)** mà ăn **Giày patin (`Item/Roller`)**, hàm `sub_447936` tăng `m_nSpeed` của nhân vật lên `+1` (để dành lúc nổ thú nhảy xuống đất sẽ chạy nhanh), nhưng **tốc độ hiện tại của Rùa/Cú vẫn giữ nguyên là `2` hoặc `5`**!
   - **Trong `cgo_bomber.gd` hiện tại (dòng 322, 335, 420):**
     - Dùng chung 1 biến `speed`: khi cưỡi Rùa (`speed = 2`) mà ăn `Roller` (`speed = mini(speed + 1, speed_max)`), **con Rùa chậm lại tăng tốc chạy nhanh lên**!
     - Ngược lại, nếu nhân vật đã ăn max Giày patin (`speed = 7`) rồi mới cưỡi Cú/Rùa, khi Cú/Rùa bị nổ (`destroy_mount`, dòng 335: `speed = base_speed`), nhân vật bị **reset mất sạch toàn bộ Giày patin đã ăn từ đầu trận** về `base_speed`!

2. **Lỗi đang cưỡi thú này đi qua item thú khác bị đè thú cưỡi (`CGOBomber::sub_44780E`, dòng 88435):**
   - **Trong `CA.exe.c` (dòng 88441):**
     ```c
     if ( sub_43827E((int)(this + 46304)) != 0 ) // Đã có thú cưỡi (m_goShip.IsValid() != 0)
       return 0; // Từ chối đổi thú!
     ```
     Khi đang cưỡi Cú, Siêu rùa hay Xe tăng mà đi qua item Rùa chậm dưới đất, item dưới đất biến mất (`sub_4ECAAA` dòng 229327) nhưng nhân vật **giữ nguyên thú đang cưỡi**.
   - **Trong `cgo_bomber.gd` hiện tại (dòng 423–438):** Cứ chạm vào item thú cưỡi mới là gọi `equip_mount()` đè mất thú đang cưỡi.

3. **Lỗi thiếu 15 tick nhảy lên thú (`m_nShipRideCount = 15`) và 50 tick bất tử khi nổ thú (`m_nShipRideCount = -50`):**
   - **Trong `CA.exe.c`:**
     - Khi mới ăn thú (`sub_44780E` dòng 88450): đặt `m_nShipRideCount = 15` (`450ms`), kéo nhân vật trượt `4 px/tick` khớp vào tâm ô thú cưỡi.
     - Khi thú cưỡi trúng tia nổ (`sub_4EDB76` dòng 230255 → `sub_44AF53` dòng 90993): đặt `m_nShipRideCount = -50` (`1.5 giây`). Suốt 50 tick này, `CGOBomber::sub_449CB9` (dòng 90243) trả về `false` để nhân vật **bất tử trước mọi tia nổ khác**, hết 50 tick mới gọi `sub_44AFF6` xoá thú.
   - **Trong `map_view.gd` hiện tại (dòng 316, 604–605):** Khi thú trúng nổ, gọi `p.destroy_mount()` xoá thú ngay trong 0ms (không có thời gian bất tử) và còn gọi `_create_flame_at(p.cell)` tự sinh thêm một vụ nổ giả tại ô người chơi!

4. **Lỗi sai chuỗi frame hoạt cảnh của Cú, Rùa, Bạch tuộc, Đĩa bay (`objecttable.json` ID 933..949):**
   - Trong `Client/data/objecttable.json`:
     - Cú (`Ship/Owl`), Rùa (`Ship/Turtle0`, `Ship/Turtle1`), Bạch tuộc (`Ship/Octopus0`, `Ship/Octopus1`), Đĩa bay (`Ship/Airship`, `Ship/AirshipBroken`), Gà (`Ship/Chicken`), Xe goòng (`Ship/RailCar`) và cả nhân vật ngồi trên thú (`Character/C00_A` group `04..07 Ride`) đều dùng chuỗi **6 bước ping-pong (`0 -> 1 -> 2 -> 3 -> 2 -> 1`)**:
       ```json
       [[0, 6], [1, 3], [2, 3], [3, 6], [2, 3], [1, 3]]
       ```
       (Tổng 24 tick = 720ms/chu kỳ).
     - Xe tăng (`Ship/Tank`) và Xe đua (`Ship/Kart`) dùng chuỗi **6 frame tiến (`0 -> 1 -> 2 -> 3 -> 4 -> 5`)**:
       ```json
       [[0, 6], [1, 3], [2, 3], [3, 6], [4, 3], [5, 3]]
       ```
   - **Trong `cgo_bomber.gd` hiện tại (dòng 588, 595):** Hardcode `mf_idx = (anim_frame % 4)` cho tất cả thú cưỡi, làm mất nhịp vỗ cánh/bơi ping-pong của Cú/Rùa và cắt cụt mất frame `4, 5` của Xe tăng/Xe đua!

5. **Thiếu cơ chế nâng cấp / sửa thú cưỡi (`Item/ItemCan`, `Item/ItemSpanner`, `Item/ItemMotor`):**
   - Trong `CA.exe.c` (`CGOBomber::sub_448574` dòng 89173 & `sub_4485E6` dòng 89190):
     - Dùng `Item/ItemCan` (Lon tăng lực, `fields: [0, 1, 12, 4, 3, 7, 6, 0]`): biến Rùa chậm (`3`) → Siêu rùa (`4`), hoặc Bạch tuộc chậm (`6`) → Siêu bạch tuộc (`7`) kèm 33 tick xoay vòng (`m_nShipChangeCount = 33`).
     - Dùng `Item/ItemSpanner` (Cờ-lê, `fields: [0, 1, 12, 1, 5, 0, 0, 0]`): sửa Đĩa bay hỏng (`5`) → Đĩa bay xịn (`1`).

6. **Xe tăng (`Ship/Tank`) mở khóa số bom tối đa (`bombs_max`) của nhân vật (`CBombOwner::sub_43866E`, dòng 74272):**
   - Trong `CA.exe.c`, hàm kiểm tra sức chứa bom `sub_43866E` quy định: nếu `m_fAbTank == 1` (`(*this + 48) != 0`), hàm bỏ qua `bombs_cur` và gọi `sub_5C6CAB(...)` trả về **`bombs_max`** của nhân vật đó.
   - Khi cưỡi Xe tăng, người chơi được bắn bom liên thanh tới giới hạn tối đa `bombs_max` (Bazzi C00 bắn 10 bom, Dao C01 bắn 7 bom, Lodumani C14 bắn 6 bom), không bị giới hạn bởi số bom nhặt được lúc đi bộ.

7. **Tỷ lệ hên xui Rùa Đỏ vs. Rùa Xanh (15% vs. 85%) và Đĩa bay xịn vs. hỏng (68.2% vs. 31.8%):**
   - **Đánh lừa trên mặt đất:** File icon `Item/Turtle0` và `Item/Turtle1` có `diff.getbbox() == None` (hoàn toàn giống hệt nhau 100%, đều là mai rùa xanh). Tương tự cho `Item/Airship` và `Item/AirshipBroken`.
   - **Trọng số rơi từ hộp trong `item_attr.json`:**
     - Rùa Xanh (`Turtle0`, chậm, speed 2): trọng số **340 (85.0%)**.
     - Rùa Đỏ (`Turtle1`, siêu tốc, speed 9): trọng số **60 (15.0%)**.
     - Đĩa bay xịn (`Airship`, speed 10): trọng số **150 (68.2%)**.
     - Đĩa bay hỏng (`AirshipBroken`, speed 2): trọng số **70 (31.8%)**.

---

## 5. Kiểm Tra Các Đối Tượng Khác: Vật Phẩm, Bom, Phi Tiêu, Hộp Đẩy & Bụi Cỏ

Khi rà soát toàn bộ các file còn lại trong `Client/scripts/objects/` đối chiếu với `CA.exe.c`, còn phát hiện các sai lệch cấu trúc sau:

### 5.1. Vật phẩm Quỷ Đỏ (`RedDevil`) bị hiểu nhầm thành Đầu Lâu Tím (`Devil` debuff)
- **Trong `CA.exe.c` (`sub_5879D9` dòng 365460 & `sub_587178` dòng 364915) và `Client/data/item_attr.json`:**
  ```json
  {"name": "RedDevil", "name2": "Item/RedDevil", "fields": [80, 0, 1, 4, 3, 3, 3, 1]}
  ```
  - Khi ăn vật phẩm có `fields[2] == 1` (`item_type == 1`), `sub_5879D9` lần lượt thực thi cả 4 hiệu ứng `fields[3..6]` (`[4, 3, 3, 3]`) qua `sub_587178`:
    - `4`: `sub_447A85(bomber, 1)` → Bật **`m_fAbKickBomb = 1` (Đá bom)**.
    - `3, 3, 3`: Gọi `(*bomber + 224)()` 3 lần → Tăng **`+3 Tốc độ` (lên Max Speed)**.
  - Tức là **`RedDevil` (Quỷ Đỏ, trọng số rơi = 80) là vật phẩm BUFF SIÊU CẤP (+3 tốc độ + đá bom)**!
  - Còn vật phẩm gây hiệu ứng xấu (Debuff trong 144 tick = 4.32 giây, xoá được bằng `Item/ItemPotion` `sub_44B38F` dòng 91211) là:
    - `Item/ItemSkeleton0` (`fields[3] = 8` → `sub_445DEE`: tự động đặt bom liên tục `m_nAutoIgniteBombTimer = 144`).
    - `Item/ItemSkeleton1` (`fields[3] = 9` → `sub_445E0F`: đảo ngược 4 phím điều hướng `m_nReversedDirTimer = 144`).
- **Trong `cgo_bomber.gd` hiện tại (dòng 447):**
  ```gdscript
  elif code.contains("Devil"):
      devil_ticks = 300
  ```
  Do kiểm tra `code.contains("Devil")`, khi người chơi ăn **`RedDevil` (Quỷ Đỏ)** rơi ra từ hộp, game lại phạt người chơi đi ngược hướng (`is_devil`), trong khi ăn `Item/ItemSkeleton0` / `Item/ItemSkeleton1` (trọng số rơi = 200) thì lại không có tác dụng gì!

### 5.2. Giày đá bom (`Item/ItemShoe`) và Găng tay ném bom (`Item/ItemPunch`) [ĐÃ HOÀN TẤT & KHẮC PHỤC]
1. **Lỗi cũ đã phát hiện:**
   - Trong `cgo_bomber.gd`: `can_kick = int(base_attr.get("kick_cap", 0)) > 0`. Vì `stats[7]` trong `bomber_attr.json` là `10` (giới hạn thuộc tính), biến `can_kick` luôn bằng `true` ngay khi mới vào trận (trong khi ở `CA.exe.c` dòng 106533, `m_fAbKickBomb` luôn khởi tạo bằng `0` và chỉ bật khi ăn `Item/ItemShoe` hoặc `RedDevil`).
   - Hàm `CGOBomb.start_slide()` và `CGOBomb.start_throw()` chưa được gọi trong `map_view.gd` hay `cgo_bomber.gd`.
   - `Item/ItemPunch` chưa được xử lý trong `apply_item()`.
2. **Cơ chế gốc `CA.exe.c` đã đối chiếu và triển khai đầy đủ:**
   - **Đá bom (`Kick Bomb`):**
     - Cờ `m_fAbKickBomb` (`CGOBomber + 45972`), kiểm tra qua `sub_447AAF` (`m_fAbKickBomb != 0 && m_goShip == 0`: có giày đá và không cưỡi thú).
     - Kích hoạt khi di chuyển (`sub_4EF1AE` -> `sub_4EE238`): raycast `sub_4E5022` tìm ô trống xa nhất trước vật cản. Quả bom trượt 400 px/s tới ô đích với âm thanh `Cha_KickBomb`, phát hoạt cảnh đá `Throw` (6 tick). Nếu ngay trước mặt bị chặn, không đá được; nếu trượt qua lửa, kích nổ ngay lập tức.
   - **Ném bom (`Throw/Punch Bomb`):**
     - Cờ `m_fAbPunch` (`CGOBomber + 45996`), kiểm tra qua `sub_447B01` (`m_fAbPunch != 0 && m_goShip == 0`).
     - Kích hoạt trong hàm đặt bom `sub_4F0C84`: khi bấm phím Space trên ô ĐÃ CÓ BOM, nếu có găng tay thì đấm/ném quả bom bay về phía trước.
     - Ô đích `sub_442FF7`: bom nhảy cóc 3 ô về phía trước (xuyên qua mọi tường/hộp/người), dò từ ô 3 đến 6 tìm ô trống hợp lệ đầu tiên.
     - Quỹ đạo bay `sub_443339`: bay Parabol 15 tick (450ms), đỉnh cao 60px, `z_index = 20`. Khi tiếp đất chuyển về IDLE. Âm thanh gốc `Cha_ThrowBomb`.
   - **Code đã triển khai:** Đã cập nhật `cgo_bomber.gd`, `cgo_bomb.gd`, `c_map_action_bomb.gd`, và `map_view.gd`. Đã xác minh 100% bằng bộ test `test_kick_and_punch.gd`.

### 5.3. Phi tiêu (`CGODart` - `cgo_dart.gd`) bị lệch bảng hướng 90°–180° và sai mục tiêu va chạm
1. **Lỗi bắn phi tiêu bay sai hướng:**
   - Trong `cgo_bomber.gd` (dòng 17): `dir` là `0: Down, 1: Up, 2: Left, 3: Right`.
   - Trong `cgo_dart.gd` (dòng 10–13): `direction` lại là `0: UP, 1: RIGHT, 2: DOWN, 3: LEFT`!
   - Khi `cgo_bomber.gd` (dòng 455) gọi `dart.setup(self, position, dir, map_origin)` mà không ánh xạ lại hướng:
     - Nhân vật nhìn **Xuống (`0`)** → bắn phi tiêu bay **Lên (`0 = DIR_UP`)**!
     - Nhân vật nhìn **Lên (`1`)** → bắn phi tiêu bay **Sang Phải (`1 = DIR_RIGHT`)**!
     - Nhân vật nhìn **Sang Trái (`2`)** → bắn phi tiêu bay **Xuống (`2 = DIR_DOWN`)**!
     - Nhân vật nhìn **Sang Phải (`3`)** → bắn phi tiêu bay **Sang Trái (`3 = DIR_LEFT`)**!
2. **Đối chiếu mục tiêu va chạm của `CGODart` trong `CA.exe.c` (`sub_44B172`, dòng 91120):**
   - Trong `CA.exe.c` (dòng 91158–91173), khi phóng phi tiêu, `sub_44B172` quét các ô theo hướng nhìn:
     - Nếu gặp quả bom (`sub_4E1025`), phi tiêu bay tới vị trí quả bom và kích nổ quả bom đó (Packet `109`).
     - Nếu gặp tường hoặc hộp (`sub_4462A3`), phi tiêu dừng lại ở trước tường/hộp.
   - Trong `cgo_dart.gd` (dòng 89–104), code đang kiểm tra phi tiêu chạm trực tiếp vào `CGOBomber` đang ngộp và gọi `obj.pop_rescue()` (hàm này thậm chí không tồn tại trên `CGOBomber`, tên hàm trên `CGOBomber` là `rescue()`!) và kiểm tra `obj.team` (thuộc tính không tồn tại, tên đúng là `team_color`).

### 5.4. Hộp đẩy (`CGOTileMovableBox`) và Bụi cỏ / Lều (`CGOTilePassable`) trên bản đồ
1. **Hộp đẩy (`CGOTileMovableBox` vs `CGOTileFixedBox`):**
   - Trong `Client/data/tile_info.json`, các ô `type == 2` có trường `height` (dword thứ 3 trong 52-byte `CTileInfo`):
     - `height == 0` (ví dụ `Tile00_Box/BoxRed`, `Tile00_Box/BoxOrange`): **`CGOTileFixedBox`** — hộp cố định, chỉ nổ vỡ, không đẩy được.
     - `height == 1` (ví dụ `Tile00_Box/BoxGray`): **`CGOTileMovableBox`** — hộp đẩy được! Trong `CA.exe.c` (`sub_4EE0B1` dòng 230365 & `CGOTileMovableBox::sub_45DCD7` dòng 107619), khi nhân vật đi bộ (`m_fAbPassBox == 0`) ấn hướng đi vào hộp xám và ô phía sau hộp trống, hộp trượt sang ô kế tiếp với tốc độ **4 px/tick** (10 tick = 300ms cho 1 ô 40px).
   - Hiện tại `map_view.gd` đang coi mọi ô `type == 2` là hộp cố định như nhau, còn class `cgo_movable_box.gd` chưa được gắn vào `map_view.gd`.
2. **Bụi cỏ & Lều (`CGOTilePassable`, `type == 3` trong `tile_info.json`):**
   - Trong `CA.exe.c` (`CGOTilePassable` dòng 108340–108650, `CGOBomber::sub_44A5AB` dòng 90624, `CGOBomb::sub_44273D` dòng 84125, `sub_4E6AB4` dòng 223740):
     - **Ẩn thân & ẩn bom:** Khi nhân vật hoặc quả bom nằm trong ô `type == 3` có cờ che khuất (như Bụi cỏ `Tile00_Passable/Herb00`), nhân vật và quả bom được ẩn bên trong bụi cỏ.
     - **Rung bụi cỏ khi đi qua (`sub_449DEF` dòng 90282):** Khi nhân vật bước vào hoặc bước ra khỏi bụi cỏ theo chiều ngang/dọc, bụi cỏ chuyển sang state `ShakenHorz` / `ShakenVert` (`sub_45E96E`). Hiện tại trong `map_view.gd`, `shake_passable()` chỉ được gọi khi click chuột trái (dòng 1315), chưa gọi khi nhân vật đi qua!
     - **Bụi cỏ bị cháy mất khi trúng tia nước nổ (`sub_4E6AB4` dòng 223740):**
       ```c
       v31 = (_DWORD *)sub_43D325(this, row, col); // CGOTilePassable tại (row, col)
       if ( v31 != nullptr && *(_DWORD *)(v31[24] + 20) == 0 )
         (*(void (__thiscall **)(_DWORD *, _DWORD))(*v31 + 12))(v31, 0); // Xoá bụi cỏ!
       ```
       Với Bụi cỏ (`Tile00_Passable/Herb00`), dword tại byte `+24` của `raw` bằng `0`, nên khi tia nước đi xuyên qua, **bụi cỏ bị đốt cháy biến mất khỏi bản đồ** (tia nước vẫn đi xuyên qua bình thường). Với Lều (`Tile01_Passable/TentBlue`), byte `+24` bằng `1` nên lều không bị cháy, và 12 byte `raw[4..15]` (`00 01 00 01`) quy định chỉ đi vào/ra lều được theo hướng Lên/Xuống, chặn hướng Trái/Phải (`sub_45E7FC`). Hiện tại `map_view.gd` chưa xử lý nổ cháy bụi cỏ và hướng đi của lều.
