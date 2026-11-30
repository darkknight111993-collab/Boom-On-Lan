# Kế hoạch Từng Bước Dựng Lại Toàn Bộ Game Objects (BnB CA.exe)

Tài liệu này vạch ra lộ trình chi tiết từng bước để phục dựng đầy đủ toàn bộ hệ thống đối tượng trò chơi (Game Objects) từ cây class RTTI được trích xuất từ mã nguồn đảo ngược `CA.exe.c` sang GDScript trên Godot 4.7.2.

---

## 1. Cây Phân Cấp Class Thật (RTTI Hierarchy)

```mermaid
graph TD
    CGameObject["CGameObject (Gốc toạ độ, sprite, state, tick)"]
    CGameObject --> CGOBomber["CGOBomber (54 hàm - Nhân vật)"]
    CGameObject --> CGOBomb["CGOBomb (Bóng nước)"]
    CGameObject --> CGOBubble["CGOBubble (Bong bóng ngộp)"]
    CGameObject --> CGODart["CGODart (Phi tiêu)"]
    CGameObject --> CGOItem["CGOItem (Vật phẩm)"]
    CGameObject --> CGONpcBasicMon["CGONpcBasicMon (34 hàm - Quái gốc)"]
    CGameObject --> CGOTileFixedBox["CGOTileFixedBox (Hộp cố định)"]
    CGameObject --> CGOTileMovableBox["CGOTileMovableBox (Hộp đẩy)"]
    CGameObject --> CGOObstacleTrap["CGOObstacleTrap (Bẫy gai / đẩy)"]

    CGOBomber --> CGOSimpleBomber["CGOSimpleBomber"]
    CGOBomber --> CGOCaptainBomber["CGOCaptainBomber (Trận đánh Boss / Đội trưởng)"]
    CGOBomber --> CGOSurvivalBomber["CGOSurvivalBomber (Sinh tồn)"]

    CGOBomb --> CGOSealBomb["CGOSealBomb (Bóng phong ấn)"]
    CGOBomb --> CGOBombSprinkler["CGOBombSprinkler (Bóng phun nước)"]

    CGONpcBasicMon --> CGONpcAttackMon["CGONpcAttackMon (Quái rượt đuổi)"]
    CGONpcBasicMon --> CGONpcIceMon["CGONpcIceMon (Quái Băng)"]
    CGONpcBasicMon --> CGONpcPudadakMon["CGONpcPudadakMon (Quái bay qua tường)"]
    CGONpcBasicMon --> CGONpcSealMon["CGONpcSealMon (Quái Niêm Phong)"]
    CGONpcBasicMon --> CGONpcMonEgg["CGONpcMonEgg (Trứng quái đẻ con)"]
```

---

## 2. Lộ Trình Triển Khai Chi Tiết (5 Giai Đoạn)

### Giai đoạn 1: Chuẩn hóa Dữ liệu Gốc (Data & Attributes Ingestion)
> **Mục tiêu:** Nạp đúng 100% số liệu gốc từ các bảng thuộc tính đã giải mã, thay thế hoàn toàn các giá trị hardcode tạm thời.

1. **Bước 1.1: Tích hợp `CBomberAttr` (`Attr/BomberAttr`)**
   - Đọc file `AnalizeTWClient/data/original/bomberAttr.json`.
   - Ánh xạ 10 chỉ số gốc cho từng nhân vật (`C00` - `C18`):
     - `stat[1]`: Tốc độ khởi đầu.
     - `stat[2]`: Tốc độ tối đa.
     - `stat[3]`: Số lượng bóng khởi đầu.
     - `stat[4]`: Số lượng bóng tối đa.
     - `stat[5]`: Chiều dài tia nước khởi đầu.
     - `stat[6]`: Chiều dài tia nước tối đa.
     - `stat[7]`: Khả năng sút bom / nhấc bom.
     - `stat[8..9]`: Tỷ lệ đặc biệt.
   - Tạo class tĩnh/singleton `CBomberAttr` quản lý và cấp phát chỉ số khi khởi tạo nhân vật.

2. **Bước 1.2: Tích hợp `CItemAttr` (`Attr/ItemAttr`)**
   - Đọc file `AnalizeTWClient/data/original/itemAttr.json`.
   - Nạp bảng tỷ lệ xuất hiện vật phẩm khi phá hộp và hiệu ứng tăng chỉ số của từng loại:
     - `Item/Bomb`: +1 bóng nước.
     - `Item/Fluid`: +1 độ dài tia nước.
     - `Item/Roller`: +1 tốc độ di chuyển.
     - `Item/RedFluid`: Max tia nước ngay lập tức.
     - `Item/Dart`: Nhặt được 3 phi tiêu.
     - `Item/Turtle`, `Item/Owl`, `Item/UFO`: Thú cưỡi và tốc độ tương ứng.

3. **Bước 1.3: Liên kết ID Âm Thanh (`CSoundMan` / `sound_table.json`)**
   - Ánh xạ 143 ID âm thanh đã trích xuất vào `AudioManager`:
     - ID 1 (`Wave/BombExplode`): Âm thanh nổ.
     - ID 2 (`Wave/BombIgnite`): Âm thanh đặt bom tích tắc.
     - ID 10 (`Wave/EatItem`): Âm thanh ăn đồ.
     - ID 17 (`Wave/Trapped`): Âm thanh ngộp nước.
     - ID 18 (`Wave/Rescue`): Âm thanh cứu đồng đội.

---

### Giai đoạn 2: Hoàn thiện Nhân vật & Bóng nước (Bomber & Bomb Core)
> **Mục tiêu:** Đầy đủ các tương tác phức tạp của nhân vật và cơ chế bóng nước trong trận đấu.

1. **Bước 2.1: Hoàn thiện `CGOBomber` (`cgo_bomber.gd`)**
   - Liên kết tự động chỉ số với `CBomberAttr`.
   - Nạp hoạt cảnh chuẩn từ `SpriteDB.get_character_frame()` (loại bỏ hoàn toàn lỗi khuyết layer khi chọn Bazzi `C02`, `C06`, `C08`...).
   - Cơ chế thú cưỡi (`Ship/Turtle`, `Ship/Tank`, `Ship/Owl`, `Ship/Spaceship`):
     - Khi cưỡi: đổi sprite thú, áp dụng tốc độ cố định của thú, nhận 1 lượt khiên chống nổ.
     - Khi trúng nổ: thú nổ văng mất, bomber nhảy ra an toàn không bị ngộp.
   - Kỹ năng Sút bom (`Kick`): Khi chạy đâm thẳng vào quả bom, bom trượt thẳng theo hướng di chuyển cho đến khi gặp vật cản.

2. **Bước 2.2: Mở rộng `CGOBomb` & `CMapActionBomb`**
   - `CGOBombSprinkler`: Bóng phun nước xoay tròn (phun 4 tia liên tục theo chu kỳ).
   - `CGOSealBomb`: Bóng phong ấn (không thể đá hoặc di chuyển).
   - Sóng nổ đa chiều chuẩn: xử lý các ô biên bo tròn cuộn vòng mép bản đồ (Wrap-around grid) đã tìm thấy trong C code.

3. **Bước 2.3: Bong bóng ngộp `CGOBubble` & Phi tiêu `CGODart`**
   - Tách logic bóng nước ngộp thành `CGOBubble` quản lý thời gian đếm ngược (đạt 5 giây tự nổ chết nếu không được giải cứu).
   - Tạo class `CGODart` (`cgo_dart.gd`):
     - Bomber bấm phím `Ctrl`: bắn phi tiêu bay thẳng theo hướng nhìn.
     - Khi chạm vào bomber đồng đội đang bị ngộp: cứu ngay lập tức từ xa.
     - Khi chạm vào bomber địch đang bị ngộp: kích nổ tiêu diệt ngay lập tức.
     - Khi chạm vào bóng nước: kích nổ bóng nước ngay.

---

### Giai đoạn 3: Hệ Thống Quái Vật AI (Monsters & NPCs)
> **Mục tiêu:** Tái hiện chế độ PvE (Đấu quái / Monster Mode) và Boss.

1. **Bước 3.1: Lớp cơ sở `CGONpcBasicMon` (`cgo_npc_basic_mon.gd`)**
   - Kế thừa `CGameObject`.
   - Máy trạng thái di chuyển:
     - Tuần tra theo ô lưới (Grid-based movement).
     - Thuật toán định hướng ngẫu nhiên hoặc bám biên khi gặp chướng ngại vật/hộp/bom.
     - Va chạm: Bomber chạm vào quái sẽ bị bọc bóng nước ngay lập tức.
     - Bị trúng sóng nổ: quái chuyển sang state `Die`, hiển thị frame ngất/bay hồn và biến mất, có xác suất rơi ra vật phẩm.

2. **Bước 3.2: Các phân lớp quái đặc biệt**
   - `CGONpcAttackMon`: Có vùng quét tầm nhìn (Aggro range), khi bomber đi vào cùng hàng/cột sẽ tăng tốc độ lao tới tấn công.
   - `CGONpcPudadakMon`: Quái có thể bay nhảy xuyên qua các hộp gỗ (Box).
   - `CGONpcMonEgg`: Quả trứng cố định, sau $N$ giây đếm ngược sẽ rung lắc và nở ra 1 quái con.
   - `CGONpcSealMon` & Boss phái sinh: Quái nhiều máu (HP > 1), trúng tia nước chỉ mất 1 HP và chớp đỏ bất tử tạm thời (1-2s).

---

### Giai đoạn 4: Ô Gạch, Bẫy và Bản Đồ Mở Rộng (Tiles, Traps & Bonus)
> **Mục tiêu:** Môi trường bản đồ đầy đủ tương tác cơ học.

1. **Bước 4.1: `CGOTileMovableBox` (Hộp đẩy)**
   - Khác với `CGOTileFixedBox` chỉ đứng yên và bị phá huỷ, hộp đẩy có thể bị bomber đẩy trượt ô khi có item trợ lực hoặc cơ chế đẩy của map.

2. **Bước 4.2: `CGOObstacleTrap` (Bẫy bản đồ)**
   - Mũi tên băng chuyền (Đẩy người và bom trượt sang ô kế tiếp theo hướng mũi tên).
   - Bẫy gai thụt thò (Nhô lên theo chu kỳ thời gian, ai bước vào khi gai nhô lên sẽ bị ngộp).
   - Lỗ chui / Cống dịch chuyển (Teleport portal: bước vào lỗ A sẽ lập tức xuất hiện ở lỗ B).

3. **Bước 4.3: `CGOBonusStageObject` (Màn thưởng)**
   - Đồng xu vàng (Lucci), xu bạc, kim cương xuất hiện trong các màn Bonus, bomber chỉ cần chạy qua để thu thập tăng Lucci.

---

### Giai đoạn 5: Tích hợp Hoàn Chỉnh, Test Suite & Đồng Bộ Mạng (Integration & LAN Sync)

1. **Bước 5.1: Hoàn thiện Test Suite (`test_all_game_objects.gd`)**
   - Mở rộng bộ test headless tự động kiểm tra đủ tất cả các class mới:
     - Test chỉ số `CBomberAttr` cho 100% nhân vật.
     - Test AI quái đổi hướng, gây sát thương và bị nổ chết.
     - Test phi tiêu phóng trúng mục tiêu.
     - Test bẫy đẩy và hộp di động.

2. **Bước 5.2: Tích hợp vào `map_view.gd`**
   - Map loader đọc trực tiếp dữ liệu quái từ `maps.json` (phần spawns quái).
   - Tạo bộ quản lý `MonsterManager` điều phối chu kỳ tick của toàn bộ quái trong màn đấu.

3. **Bước 5.3: Chuẩn hóa Tuần Tự Hóa LAN (`network_manager.gd`)**
   - Đồng bộ trạng thái quái vật, bom đặc biệt, phi tiêu qua host LAN RPC.

---

## 3. Cấu Trúc Thư Mục Mục Tiêu

```
Client/scripts/objects/
├── c_game_object.gd           # Base CGameObject
├── c_map_action_bomb.gd       # Quản lý mạng lưới nổ & bản đồ
├── bomber/
│   ├── cgo_bomber.gd          # Nhân vật chính
│   ├── cbomber_attr.gd        # Nạp dữ liệu từ bomberAttr.json
│   └── cgo_bubble.gd          # Trạng thái bọc bóng nước
├── bomb/
│   ├── cgo_bomb.gd            # Bóng nước thường
│   ├── cgo_seal_bomb.gd       # Bóng phong ấn
│   ├── cgo_sprinkler_bomb.gd  # Bóng phun nước
│   └── cgo_dart.gd            # Phi tiêu
├── monster/
│   ├── cgo_npc_basic_mon.gd   # Quái cơ sở (tuần tra, va chạm)
│   ├── cgo_npc_attack_mon.gd  # Quái đuổi theo người
│   ├── cgo_npc_pudadak_mon.gd # Quái bay qua vật cản
│   └── cgo_npc_mon_egg.gd     # Trứng quái
├── tile/
│   ├── cgo_tile.gd            # Hộp gạch & nền cố định
│   ├── cgo_movable_box.gd     # Hộp đẩy
│   └── cgo_obstacle_trap.gd   # Bẫy mũi tên / gai
└── item/
    ├── cgo_item.gd            # Vật phẩm
    └── citem_attr.gd          # Nạp dữ liệu từ itemAttr.json
```

---

## 5. Tiến Độ Triển Khai Thực Tế

- [x] **Giai đoạn 1: Chuẩn hóa Dữ liệu Gốc**
  - [x] `cbomber_attr.gd`: Nạp chỉ số tốc độ/bóng/nước của 19 nhân vật từ `bomber_attr.json`.
  - [x] `citem_attr.gd`: Nạp tỷ lệ rơi và hiệu ứng của 60+ item từ `item_attr.json`.
  - [x] `sound_table.json`: Bảng 143 ID âm thanh trích từ `CA.exe`.
- [x] **Giai đoạn 2: Nhân vật & Bóng nước**
  - [x] `c_game_object.gd`: Gốc toạ độ anchor `(40*col, 40*row+39)`, tick 30ms, animation player.
  - [x] `cgo_bomber.gd`: Tích hợp `CBomberAttr`, hỗ trợ đa layer `SpriteDB.get_character_frame()`, thú cưỡi, trượt góc (corner assist), sút bom, bắn phi tiêu.
  - [x] `cgo_bomb.gd` & `c_map_action_bomb.gd`: Đặt bom, đếm ngược, đồ thị sóng nổ 4 hướng, phản ứng dây chuyền FIFO, trượt/sút bom theo bảng tốc độ exe.
  - [x] `cgo_dart.gd`: Phi tiêu bay 1000 px/s, cứu đồng đội ngộp, tiêu diệt địch ngộp, kích nổ bom.
- [x] **Giai đoạn 3: Quái Vật AI**
  - [x] `cgo_npc_basic_mon.gd`: Quái tuần tra ô lưới, tự né vật cản, quẹt trúng bomber sẽ bọc bóng, trúng nổ sẽ rớt đồ.
  - [x] `cgo_npc_attack_mon.gd`: Quái rượt đuổi người theo hàng/cột (line-of-sight aggro & charge).
  - [x] `cgo_npc_mon_egg.gd`: Trứng quái vật đếm ngược nở ra quái con, bị nổ trước sẽ vỡ.
  - [x] `map_view.gd`: Tự động quét và sinh quái từ thẻ `<script_xml>` trong map (ví dụ các map `Monster01`..`Monster10`).
- [x] **Giai đoạn 4: Ô Gạch, Hộp Đẩy & Bẫy**
  - [x] `cgo_tile.gd`: Gạch cố định, hộp gỗ nổ vỡ rơi item.
  - [x] `cgo_movable_box.gd`: Hộp có thể đẩy trượt ô khi ô kế tiếp thông thoáng.
  - [x] `cgo_obstacle_trap.gd`: Bẫy cạm trên sàn (TrapGround) bọc bóng nước kẻ giẫm phải.
- [x] **Giai đoạn 5: Test Suite & Tích Hợp**
  - [x] `test_all_game_objects.gd`: 13/13 bài test tự động headless pass 100%.
  - [x] `test_map_view_integration.tscn`: Chạy tích hợp headless pass 100%.
