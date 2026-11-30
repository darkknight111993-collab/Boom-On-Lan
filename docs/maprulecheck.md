# Phân Tích Cấu Trúc & Quy Tắc Bản Đồ: Doanh Trại 8 (`Camp08`)

Tài liệu này tổng hợp toàn bộ các thành phần tài nguyên, cấu trúc tile, quy tắc va chạm và bảng loot vật phẩm của bản đồ **Doanh Trại 8 (`Camp08`)** đang được sử dụng làm bản đồ kiểm thử chính.

---

## 1. Thông Tin Tổng Quan & Tài Nguyên Bản Đồ

* **Mã bản đồ:** `Camp08` (Doanh Trại 8)
* **Chủ đề đồ họa (Theme):** `Tile16` (`Army` - Doanh trại quân sự)
* **Kích thước lưới:** 15 cột × 13 dòng (tổng cộng 195 ô).
* **Kích thước mỗi ô (Tile Size):** $40 \times 40$ pixel.
* **Tọa độ gốc hiển thị (Map Origin):** `(20, 41)` (vùng chơi bắt đầu từ pixel $X=20, Y=41$).
* **File định nghĩa map:** [map.json](file:///c:/Users/Martin/source/repos/nguyenhung/BomOnLan/Client/Assets/fx/Map/Camp08/map.json)
* **Ảnh Minimap phòng chờ:** [Camp08_mm](file:///c:/Users/Martin/source/repos/nguyenhung/BomOnLan/Client/Assets/fx/Etc/Camp08_mm) (148×128 pixel)
* **Nhạc nền BGM:** [sound.ogg](file:///c:/Users/Martin/source/repos/nguyenhung/BomOnLan/Client/Assets/fx/MP3/Camp/sound.ogg) (`fx/MP3/Camp/sound.ogg`)
* **Tọa độ 8 vị trí xuất phát (Spawns):**
  1. Slot 1: `(0, 1)`
  2. Slot 2: `(0, 6)`
  3. Slot 3: `(3, 3)`
  4. Slot 4: `(2, 12)`
  5. Slot 5: `(14, 11)`
  6. Slot 6: `(14, 6)`
  7. Slot 7: `(11, 9)`
  8. Slot 8: `(12, 0)`

---

## 2. Danh Sách Các File Tile Cấu Thành Bản Đồ

Toàn bộ tile thuộc bộ chủ đề `Tile16` nằm tại thư mục [Client/Assets/fx/Tile16/](file:///c:/Users/Martin/source/repos/nguyenhung/BomOnLan/Client/Assets/fx/Tile16).
Mỗi thư mục tile chứa các file tài nguyên:
* `images/image_0000.png`: Texture gốc RGBA.
* `sprite.json`: Thông số kích thước canvas, điểm neo `pivot` và offset cắt hình.
* `meta.json`: Hash và metadata đóng gói.
* `frames.tres`: Tài nguyên Godot SpriteFrames.

### 2.1. Tile Nền Đất (`Ground Tiles` - 195 ô)
Đóng vai trò mặt sàn cho nhân vật di chuyển, đổ bóng, đặt bom và hiệu ứng cháy:

| ObjectTable ID | Tên Lớp Sprite | Thư Mục Tài Nguyên | Số Lượng Ô | Mô Tả & Vị Trí |
| :-: | :--- | :--- | :-: | :--- |
| **1813** | `Tile16_Ground/Army01` | [ArmyTile01](file:///c:/Users/Martin/source/repos/nguyenhung/BomOnLan/Client/Assets/fx/Tile16/ArmyTile01) | **81** | Nền gạch quân sự màu đậm, xếp so le caro |
| **1814** | `Tile16_Ground/Army02` | [ArmyTile02](file:///c:/Users/Martin/source/repos/nguyenhung/BomOnLan/Client/Assets/fx/Tile16/ArmyTile02) | **78** | Nền gạch quân sự màu nhạt, xếp so le caro |
| **1817** | `Tile16_Ground/Army05` | [ArmyTile05](file:///c:/Users/Martin/source/repos/nguyenhung/BomOnLan/Client/Assets/fx/Tile16/ArmyTile05) | **9** | Gạch viền hoa văn quân sự |
| **1816** | `Tile16_Ground/Army04` | [ArmyTile04](file:///c:/Users/Martin/source/repos/nguyenhung/BomOnLan/Client/Assets/fx/Tile16/ArmyTile04) | **8** | Gạch viền hoa văn quân sự |
| **1820** | `Tile16_Ground/Army08` | [ArmyTile08](file:///c:/Users/Martin/source/repos/nguyenhung/BomOnLan/Client/Assets/fx/Tile16/ArmyTile08) | **6** | Gạch vạch chỉ dẫn mặt đất |
| **1821** | `Tile16_Ground/Army09` | [ArmyTile09](file:///c:/Users/Martin/source/repos/nguyenhung/BomOnLan/Client/Assets/fx/Tile16/ArmyTile09) | **4** | Gạch vạch chỉ dẫn mặt đất |
| **1829** | `Tile16_Ground/PinGround01` | [Pin tile](file:///c:/Users/Martin/source/repos/nguyenhung/BomOnLan/Client/Assets/fx/Tile16/Pin%20tile) | **4** | Nền gạch gắn chông sắt |
| **1815** | `Tile16_Ground/Army03` | [ArmyTile03](file:///c:/Users/Martin/source/repos/nguyenhung/BomOnLan/Client/Assets/fx/Tile16/ArmyTile03) | **1** | Gạch góc trang trí |
| **1818** | `Tile16_Ground/Army06` | [ArmyTile06](file:///c:/Users/Martin/source/repos/nguyenhung/BomOnLan/Client/Assets/fx/Tile16/ArmyTile06) | **1** | Gạch góc trang trí |
| **1819** | `Tile16_Ground/Army07` | [ArmyTile07](file:///c:/Users/Martin/source/repos/nguyenhung/BomOnLan/Client/Assets/fx/Tile16/ArmyTile07) | **1** | Gạch góc trang trí |
| **1822** | `Tile16_Ground/Army10` | [ArmyTile10](file:///c:/Users/Martin/source/repos/nguyenhung/BomOnLan/Client/Assets/fx/Tile16/ArmyTile10) | **1** | Gạch góc trang trí |
| **1823** | `Tile16_Ground/Army11` | [ArmyTile11](file:///c:/Users/Martin/source/repos/nguyenhung/BomOnLan/Client/Assets/fx/Tile16/ArmyTile11) | **1** | Gạch góc trang trí |

---

### 2.2. Khối Hộp Có Thể Phá Hủy (`Destructible Box Tiles` - 90 ô)
Chặn bước đi bình thường và tia lửa bom; khi trúng lửa sẽ nổ tung và có xác suất rơi vật phẩm:

| ObjectTable ID | Tên Lớp Sprite | Thư Mục Tài Nguyên | Số Lượng Ô | Hành Vi Gameplay |
| :-: | :--- | :--- | :-: | :--- |
| **1808** | `Tile16_Box/Box01` | [Armybox01](file:///c:/Users/Martin/source/repos/nguyenhung/BomOnLan/Client/Assets/fx/Tile16/Armybox01) | **38** | Thùng gỗ quân sự 1 (phá nổ rơi đồ) |
| **1809** | `Tile16_Box/Box02` | [Armybox02](file:///c:/Users/Martin/source/repos/nguyenhung/BomOnLan/Client/Assets/fx/Tile16/Armybox02) | **32** | Thùng gỗ quân sự 2 (phá nổ rơi đồ) |
| **1807** | `Tile16_Box/Block02` | [ArmyBlock02](file:///c:/Users/Martin/source/repos/nguyenhung/BomOnLan/Client/Assets/fx/Tile16/ArmyBlock02) | **12** | Khối bê tông quân sự |
| **1810** | `Tile16_Box/StrongBox01` | [movable box01](file:///c:/Users/Martin/source/repos/nguyenhung/BomOnLan/Client/Assets/fx/Tile16/movable%20box01) | **4** | Thùng sắt kiên cố / thùng trượt |
| **1811** | `Tile16_Box/StrongBox02` | [movable box02](file:///c:/Users/Martin/source/repos/nguyenhung/BomOnLan/Client/Assets/fx/Tile16/movable%20box02) | **4** | Thùng sắt kiên cố / thùng trượt |

> **Quy tắc đặc biệt (`can_pass_box()` / `m_fAbPassBox`):** Bomber khi cưỡi Đĩa bay (`Airship`), Gà (`Chicken`) hoặc có thuộc tính `m_fAbPassBox` được phép bay lướt tự do xuyên qua các ô hộp này.

---

### 2.3. Vật Thể Đi Xuyên Được (`Passable / Decoration Tiles` - 35 ô)
Đóng vai trò ngụy trang / trang trí cảnh quan. Cả người chơi, bom lăn, tia lửa nổ và quái vật đều đi xuyên tự do:

| ObjectTable ID | Tên Lớp Sprite | Thư Mục Tài Nguyên | Số Lượng Ô | Hành Vi Gameplay |
| :-: | :--- | :--- | :-: | :--- |
| **1838** | `Tile16_Passble/Herb02` | [Herb02](file:///c:/Users/Martin/source/repos/nguyenhung/BomOnLan/Client/Assets/fx/Tile16/Herb02) | **12** | Bụi cỏ ngụy trang kiểu 2 |
| **1837** | `Tile16_Passble/Herb01` | [Herb01](file:///c:/Users/Martin/source/repos/nguyenhung/BomOnLan/Client/Assets/fx/Tile16/Herb01) | **10** | Bụi cỏ ngụy trang kiểu 1 |
| **1840** | `Tile16_Passble/Line02` | [Policeline02](file:///c:/Users/Martin/source/repos/nguyenhung/BomOnLan/Client/Assets/fx/Tile16/Policeline02) | **7** | Dây cảnh báo quân sự 2 |
| **1839** | `Tile16_Passble/Line01` | [Policeline01](file:///c:/Users/Martin/source/repos/nguyenhung/BomOnLan/Client/Assets/fx/Tile16/Policeline01) | **6** | Dây cảnh báo quân sự 1 |

---

### 2.4. Vật Thể Cố Định Không Thể Phá (`Static Hard Wall Tiles` - 5 ô)
Khối vật cản tuyệt đối, không thể phá hủy, chặn đứng bomber (kể cả Đĩa bay), chặn bom trượt và chặn tia lửa nổ:

| ObjectTable ID | Tên Lớp Sprite | Thư Mục Tài Nguyên | Số Lượng Ô | Mô Tả |
| :-: | :--- | :--- | :-: | :--- |
| **1852** | `Tile16_Static/Rock01` | [ArmyRock01](file:///c:/Users/Martin/source/repos/nguyenhung/BomOnLan/Client/Assets/fx/Tile16/ArmyRock01) | **1** | Tảng đá núi lớn kiên cố 1 |
| **1853** | `Tile16_Static/Rock02` | [ArmyRock02](file:///c:/Users/Martin/source/repos/nguyenhung/BomOnLan/Client/Assets/fx/Tile16/ArmyRock02) | **1** | Tảng đá núi lớn kiên cố 2 |
| **1846** | `Tile16_Static/MissileBase02` | [Missilebase02](file:///c:/Users/Martin/source/repos/nguyenhung/BomOnLan/Client/Assets/fx/Tile16/Missilebase02) | **1** | Bệ phóng tên lửa quân sự |
| **1849** | `Tile16_Static/PinPillar03` | [Pin pillar_left](file:///c:/Users/Martin/source/repos/nguyenhung/BomOnLan/Client/Assets/fx/Tile16/Pin%20pillar_left) | **1** | Trụ cột thép gai bên trái |
| **1850** | `Tile16_Static/PinPillar04` | [Pin pillar_right](file:///c:/Users/Martin/source/repos/nguyenhung/BomOnLan/Client/Assets/fx/Tile16/Pin%20pillar_right) | **1** | Trụ cột thép gai bên phải |

---

## 3. Bảng Tỷ Lệ Rơi Vật Phẩm của Doanh Trại 8 (`Loot Pool`)

Được trích xuất trực tiếp từ trường `items` trong [map.json](file:///c:/Users/Martin/source/repos/nguyenhung/BomOnLan/Client/Assets/fx/Map/Camp08/map.json):

| Tên Vật Phẩm | Trọng Số (`weight`) | Tỷ Lệ Tương Đối | Tác Dụng Trong Game |
| :--- | :-: | :-: | :--- |
| `Item/ItemBomb` | **5000** | ~45.0% | +1 số bom đặt đồng thời |
| `Item/ItemRoller` | **3000** | ~27.0% | +1 tốc độ di chuyển (+18 px/s) |
| `Item/ItemNiddle` | **700** | ~6.3% | Kim cứu tự thoát khỏi bóng nước |
| `Item/ItemMoonWalk` | **500** | ~4.5% | Giày lướt MoonWalk |
| `Item/ItemSuperMan` | **350** | ~3.1% | Siêu nhân bảo vệ |
| `Item/ItemGreenDevil` | **350** | ~3.1% | Mặt quỷ xanh debuff |
| `HollowBomb` | **350** | ~3.1% | Bóng ma tàng hình (alpha = 0.5 trong 244 ticks) |
| `Camouflage` | **350** | ~3.1% | Mặt nạ ngụy trang (ẩn tên, alpha = 0.35 trong 244 ticks) |
| `LucciPocketBronze/Silver/Gold` | **330** | ~3.0% | Túi tiền Lucci (Đồng / Bạc / Vàng) |
| `LucciBronze/Silver/Gold` | **200** | ~1.8% | Đồng tiền Lucci |
| `Item/ItemPunch` | 0 | 0.0% | Đã bị tắt trong map này |
| `Item/ItemShoe` | 0 | 0.0% | Đã bị tắt trong map này |
| `Item/ItemFire` | 0 | 0.0% | Đã bị tắt trong map này |
| `Item/ItemAirShip` | 0 | 0.0% | Đã bị tắt trong map này |
| `Item/ItemTurtle1` | 0 | 0.0% | Đã bị tắt trong map này |

> **Điểm thú vị của Doanh Trại 8:** Map này có tỷ lệ xuất hiện cực kỳ đặc trưng của **`Camouflage`** (Mặt nạ ngụy trang) và **`HollowBomb`** (Bóng tàng hình), khiến lối chơi trên map Camp08 mang đậm tính chiến thuật ngụy trang quân sự đúng với chủ đề Doanh Trại.
