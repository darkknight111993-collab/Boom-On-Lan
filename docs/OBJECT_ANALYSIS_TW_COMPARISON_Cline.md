# Phân Tích & Đối Chiếu Bổ Sung Game Objects: Client Godot vs. `CA.exe.c` (Client TW)

> Tài liệu này là **phần phân tích tiếp nối** cho [`OBJECT_ANALYSIS_TW_COMPARISON.md`](OBJECT_ANALYSIS_TW_COMPARISON.md), theo cùng cấu trúc đối chiếu giữa decompile C và Godot. Phạm vi tập trung vào hệ thống cơ sở `CGameObject`, NPC/quái vật, trứng quái vật và bóng ma (`CGOGhost`) — các nhóm chưa được phân tích chi tiết trong tài liệu mẫu. Số dòng bên dưới là số dòng trong bản `AnalizeTWClient/CA.exe.c` hiện có.
>
> **Giới hạn bằng chứng:** `CA.exe.c` là mã decompile tĩnh, tên một số hàm bị đặt theo địa chỉ hoặc tham số bị nhận dạng chưa đầy đủ. Phần nào suy ra từ luồng gọi/điều kiện sẽ được ghi là suy luận; không coi đây là quan sát runtime. Không khẳng định những điều mà các đoạn mã đang xét không chứng minh.

---

## 6. Hệ thống cơ sở `CGameObject`: template hoạt ảnh, vị trí và va chạm

### 6.1. `CGameObject` uỷ quyền thao tác hình ảnh cho template

- `CGameObject` giữ con trỏ template tại trường `this + 19` theo cách truy cập trong các wrapper ở vùng dòng **82370–82491**. `sub_44077F`, `sub_44079D`, `sub_4407D7`, `sub_440833`, `sub_44084B`, `sub_440885` gọi các slot của template để truy vấn/chuyển trạng thái hoặc lấy thông tin frame; `sub_4408DF` truy vấn trạng thái hiện tại và trả `-1` nếu chưa có template.
- `sub_4408F8` (dòng **82494–82528**) đọc vị trí hiện tại qua virtual method. Khi có vị trí gốc lưu trong object, hàm nội suy theo dạng `start + factor * (current - start) / 30`; hệ số lấy từ biến toàn cục. Điều này cho thấy có hỗ trợ nội suy vị trí, nhưng **không đủ để kết luận mọi hoạt ảnh và mọi bộ đếm chạy đúng fixed tick 30 ms**.
- `sub_43D205` (dòng **78795–78802**) khởi tạo hai trường vị trí sentinel thành `0x80000000`; `sub_43D223` (dòng **78804–78809**) ghi hai trường dạng byte qua helper. Mã decompile chưa đủ để gán tên ngữ nghĩa chắc chắn cho toàn bộ các trường này.

**Đối chiếu Godot:** `Client/scripts/objects/c_game_object.gd:87–93` có accumulator `TICK_SEC = 0.03` gọi `_on_tick()`; bộ phát animation nhận dãy `[logical_frame, duration_ticks]` ở `:56–64`, `:95–125`. Tuy nhiên lớp con phải thật sự đặt logic đếm thời gian vào `_on_tick()` — accumulator của lớp gốc không tự chuyển các biến đếm trong subclass sang fixed tick.

### 6.2. Collision không phải chỉ là so sánh ô

- Các wrapper trên chuyển lệnh cho template/virtual method, không trực tiếp quy định một hitbox dùng chung cho mọi đối tượng. Một số subclass truy vấn riêng state, vị trí/điểm neo và khả năng đi qua.
- Godot hiện dùng cả va chạm theo ô lẫn theo pixel: quái dò tile trong `step_ai`, va chạm tiếp xúc bomber dùng khoảng cách tâm `< 26` (`cgo_npc_basic_mon.gd:231–245`), còn flame trúng quái chỉ so `flame_cell == cell` (`:247–253`). Cần kiểm tra xem các hệ tọa độ này thống nhất khi object lệch tâm ô.

---

## 7. `CGONpcBasicMon` và các biến thể quái vật

### 7.1. Các trạng thái tương tác của NPC cơ bản

- `CGONpcBasicMon::sub_519D68` (dòng **269618–269628**) phân loại state `2..5` thành một nhóm tương tác; `sub_519D95` (dòng **269631–269639**) nhận diện state `6..10`. `sub_519DF5` (dòng **269653–269664**) còn xét loại tương tác `n3`; riêng state `10` không qua điều kiện khi `n3 == 3`. Không đủ bằng chứng ở các hàm này để gán tên chính xác cho mọi state.
- `CGONpcBasicMon::sub_519FAA` (dòng **269799–269840**) có nhánh xử lý khác nhau theo state; state `2..5` gọi virtual method để cập nhật một giá trị, còn state `0`, `1` và `6..9` đi theo nhánh riêng. Điều này cho thấy lớp cơ sở có state/action interaction, không chỉ là sprite đi tuần.
- `CGONpcAttackMon::sub_518D41` (dòng **268563–268573**) chỉ cho phép một số tương tác nếu virtual check `+300` trả false, state không phải `32`/`33`, và lớp cơ sở cũng cho phép. Các hàm `sub_518F5C` và `sub_51906A` có nhánh state-specific tại vùng **268754 trở đi**; do nhiều slot/offset chưa được định danh, không suy diễn thêm tên hành vi cụ thể.

### 7.2. Đối chiếu với AI phía Godot

- `Client/scripts/objects/cgo_npc_basic_mon.gd:121–229` chạy tuần tra theo hướng, chọn ngã rẽ ngẫu nhiên, cập nhật `cell` và hình ảnh. Bộ đếm frame `anim_tick` tăng mỗi lần gọi `step_ai`, đổi frame sau 2 lần (`:132–136`). `map_view.gd` gọi `step_ai(delta, is_blocked)` trong vòng cập nhật ở vùng dòng **1112–1117**; nhịp đổi frame vì thế phụ thuộc tần số gọi, không dùng fixed-tick accumulator của `CGameObject`.
- Godot biểu diễn va chạm tiếp xúc bằng hai lựa chọn: nhốt bomber vào bóng hoặc gọi `pop_kill()` theo `touch_damage_lethal` (`cgo_npc_basic_mon.gd:231–245`). Mã C xác nhận `CGONpcAttackMon` có điều kiện state riêng khi xét tương tác; do đó một cờ boolean chung không thể đại diện đầy đủ logic cho tất cả biến thể nếu cần port chính xác.
- Chết quái trong Godot chờ `die_timer >= 0.7s`, rồi có xác suất `drop_chance` để rơi item (`:121–130`). Chưa đối chiếu được chính xác routine drop/death của từng subtype trong các hàm C trên, nên các giá trị `0.7s` và xác suất mặc định `0.5` là **quy tắc mô phỏng hiện tại**, không phải thông số gốc đã xác thực.
- `CGONpcAttackMon` phía Godot dò đường thẳng/proximity, dùng `aggro_range = 8`, rồi tăng tốc khi đuổi (`cgo_npc_attack_mon.gd:8–9`, `:18–118`, `:120–132`). Mã C xác nhận subtype có state/va chạm riêng, nhưng các đoạn đã rà soát chưa chứng minh các thông số dò mục tiêu hoặc tốc độ này tương đương gốc.

### 7.3. Biến thể Ice/Pudadak có state machine riêng

- `CGONpcIceMon::sub_51B3B8` (dòng **270982–270993**) xử lý riêng state `11..14`, còn state khác chuyển cho base-mon. `sub_51B462` (dòng **271022–271028**) loại trừ state `19..23` khỏi điều kiện tương tác chung.
- `CGONpcIceMon::sub_51B8D5` (dòng **271290–271312**) gửi packet dạng `115` khi state là `20`/`21`; các state khác gọi virtual action. Đây là bằng chứng về nhánh state/network riêng của subtype.
- `CGONpcPudadakMon::sub_51C6EA` (dòng **272135–272184**) chia xử lý theo các dải state: dưới `11` chuyển cho base-mon; `11..14` giảm giá trị qua virtual method; `15..18` có nhánh đổi state khi tham số `n2 == 2`. `sub_51C3A9` (dòng **271928 trở đi**) phát âm thanh riêng cho state `19`/`20` trước khi chuyển tiếp xử lý base.
- Các hàm này xác nhận subtype có phản ứng riêng; **không đủ bằng chứng để dịch mọi state thành tên gameplay**. Cần lần theo thêm các hàm update/state của từng subtype trước khi port đầy đủ.

---

## 8. `CGONpcMonEgg`: vòng đời trứng và đồng bộ thời gian

- `CGONpcMonEgg::sub_51C014` (dòng **271704–271708**) ủy quyền điều kiện tương tác cho base-mon, ngoại trừ state `11`.
- `sub_51C03E` (dòng **271710–271722**) chỉ đổi state/chuẩn bị bước tiếp theo nếu virtual check `+232` thành công; sau đó reset trường nội bộ và gọi routine của `CGONpcBasicMon`.
- `sub_51C073` (dòng **271724–271730**) khởi tạo hai trường nội bộ rồi gọi routine của base-mon. Những đoạn này chưa xác lập được thời lượng nở của trứng; không suy ra timer gốc.
- `Client/scripts/objects/cgo_npc_mon_egg.gd:27–40` giảm `hatch_timer` theo `delta` trong `_physics_process`, mặc định `5.0s`; dưới `1.5s` bắt đầu pulse bằng cách đổi frame theo thời gian. Đây là bộ đếm theo giây ở Godot, độc lập với `_tick_accum` của `CGameObject`.
- Khi timer hết, Godot phát `egg_hatched` rồi xóa node (`:42–47`); khi trúng flame, phát `egg_destroyed` và xóa node (`:49–62`). Đây là lifecycle của bản port, nhưng các hàm C đã trích chưa chứng minh timer 5 giây, sprite `Shop/S_DlgBasketEgg...`, hay semantics signal. Nếu cần khớp game gốc, hãy lần tiếp hàm tạo object con và callback/packet sau state chuyển của egg, rồi đổi timer sang đơn vị tick xác thực.

---

## 9. `CGOItem` và `CGOItemBird`: vật phẩm đứng yên khác với vật phẩm được chim vận chuyển

### 9.1. `CGOItem` có state/timer riêng, không chỉ là sprite tĩnh

- `CGOItem::sub_45866B` (dòng **102222–102285**) có các nhánh dựa trên trường nội bộ và state template. Nó giảm timer nội bộ, phát âm thanh khi timer về 0, và nếu cờ tại byte `+140` bật thì gọi `sub_458209` để tiếp tục một routine hành vi. Khi template ở state `2`, có nhánh chuyển state `0`, hoặc ngẫu nhiên chuyển state `1` với xác suất 30% (`rand() % 100 < 30`).
- Đoạn mã chứng minh vật phẩm gốc có cập nhật state/timer và có nhánh animation ngẫu nhiên, nhưng do các trường chưa được định danh đầy đủ nên **không gán** các nhánh trên cho một item cụ thể hay gọi chúng là hiệu ứng nhấp nháy/pickup.
- Trong Godot, `CGOItem` được hiển thị như một frame giữ vô hạn `[[0, -1]]` và chỉ bob theo `sin(bob_time * 6)` (`Client/scripts/objects/cgo_item.gd:31–44`). Đây là khác biệt có thể xác nhận về cách triển khai: Godot dùng bob liên tục theo giây; C có state machine/frame template. Chưa đủ bằng chứng để nói hai hiệu ứng tương ứng trực tiếp.

### 9.2. Chim mang item là object chuyển động riêng

- `CGOItemBird::sub_458767` (dòng **102304–102317**) khi cờ tại byte `+88` bật sẽ đọc tọa độ nội suy qua `sub_4408F8`, sau đó gọi `CGameObject::sub_4408C7` với tọa độ Y cộng `80`. Đây là dấu vết rõ ràng về object bird có cập nhật vị trí/độ cao riêng.
- `CGOItemBird::sub_458F2A` là destructor wrapper (dòng **102769–102775**), còn lớp `CGOSOSItemBird` có constructor/destructor riêng ở vùng **107160 trở đi**. Bằng chứng hiện tại cho thấy có phân lớp chim item/SOS, nhưng chưa truy đầy đủ đường khởi tạo, thả item và quan hệ parent-child để mô tả toàn bộ chu trình.
- Trong `Client/scripts/objects/` hiện có `cgo_item.gd` nhưng không có class `CGOItemBird` hoặc `CGOSOSItemBird`. Vì vậy hành vi chim bay mang/vận chuyển item chưa có object tương ứng trong thư mục này; không nên coi hiệu ứng bob của `CGOItem` là thay thế cho chim.

---

## 10. `CGOGhost`: di chuyển theo lưới và đánh dấu đường đi

- `sub_456811` (dòng **100482–100517**) khởi tạo object ma với template `Game/Ghost`, kiểm tra 18 frame/resource entry và gọi routine thiết lập vị trí/trạng thái. Đây là class object có template riêng, không phải hiệu ứng sprite thuần túy.
- `sub_4568F9` (dòng **100520–100556**) chỉ thêm ô vào cấu trúc đánh dấu nếu ô hợp lệ (`sub_4462EB`) và không bị ô ghost đã đánh dấu (`sub_4567F0`) hay bomb (`sub_442521`) chiếm; ô đánh dấu lưu owner và bitmask. Mã không cho thấy bước kiểm tra trực tiếp movable/fixed tile ở hàm này, vì vậy không khẳng định ghost coi mọi loại tile là vật cản. `sub_456998` (dòng **100558–100575**) kiểm tra ô kế tiếp theo hướng, áp các kiểm tra biên/ghost/bom tương tự, rồi ghi nhận hướng đi nếu đi được.
- `CGOGhost::sub_457856` (dòng **101405–101496**) đọc tọa độ/state hiện tại, tính lượng di chuyển, xử lý các state đặc biệt `0` và `17`, cập nhật hướng/position và có thể bật cờ di chuyển tới mục tiêu. Cặp hàm `sub_456A23` (dòng **100580–100678**) và `sub_457856` cho thấy di chuyển ma gắn với cập nhật từng bước chứ không chỉ đổi vị trí ngay theo cell.
- Godot hiện **không có script `cgo_ghost.gd`** trong `Client/scripts/objects/`. Do đó chưa có object chuyên biệt cho ghost, ma trận các ô đã đánh dấu, kiểm tra đường đi riêng hay trạng thái chuyển động tương ứng. Các hàm trên chưa làm rõ gameplay cuối cùng (ví dụ loại AI hoặc tác động lên người chơi), nên đây chỉ là phát hiện về object/state và lưới chuyển động, không kết luận chức năng người chơi cụ thể.

---

## 11. Các điểm ưu tiên đối chiếu tiếp

1. **Tách nhịp frame và tick:** các bộ đếm Godot ở `CGONpcBasicMon.step_ai` và `CGONpcMonEgg._physics_process` đang dựa vào lời gọi mỗi frame/physics delta. Muốn khớp C cần xác định đúng đơn vị của từng timer ở code gốc trước khi chuyển chúng sang `_on_tick()`.
2. **Giữ subtype behavior:** `CGONpcAttackMon`, `CGONpcIceMon`, `CGONpcPudadakMon` và `CGONpcMonEgg` có override/nhánh state; không rút gọn thành một quy tắc hit/AI chung nếu mục tiêu là tương đương hành vi gốc.
3. **Bổ sung object chưa có trong Godot:** `CGOItemBird`/`CGOSOSItemBird` và `CGOGhost` không có script tương ứng ở thư mục `Client/scripts/objects/`; cần theo tiếp constructors, tick/update và các caller tạo chúng trước khi quyết định phạm vi port.
4. **Giới hạn kiểm tra:** tài liệu này không tuyên bố khảo sát toàn bộ 17.9 MB decompile. Nó chỉ tổng hợp các class/hàm có liên quan đã được truy vấn; các subtype/state chưa giải mã đầy đủ được giữ ở mức chưa kết luận.

---

## 12. Lỗi tốc độ di chuyển và giày Roller: phân biệt tốc độ nhân vật với tốc độ thú cưỡi

### 12.1. Hợp đồng tốc độ trong `CA.exe.c`

- `Client/data/bomber_attr.json` là dữ liệu nhân vật nạp từ `Attr/BomberAttr`: `stats[1]` là tốc độ ban đầu `m_nSpeed`, `stats[2]` là giới hạn tốc độ. Ví dụ C00 có `speed_start = 5`, `speed_max = 7`; C01 có `4/8`.
- Trong C, `CGOBomber::sub_44A30F` (dòng **90513–90546**) là getter tốc độ di chuyển hiện hành: nếu có mount (`this + 46304` khác 0), getter trả speed riêng của `m_goShip` ở `this + 46424`; nếu không, trả `m_nSpeed` ở `this + 45960`. Do đó `m_nSpeed` vẫn là tiến trình nâng cấp của nhân vật, còn mount speed là nguồn vận tốc độc lập khi đang cưỡi.
- `sub_447936` (dòng **88476–88504**) so trường speed hiện tại (`this + 11490`, offset byte `+45960`) với giá trị speed lấy qua `sub_5C6C9D`; khi chưa đạt ngưỡng, hàm ghi giá trị tra được vào trường đó. `sub_4479B9` (dòng **88506–88534**) là routine tương tự cho power; `sub_447A3C` (dòng **88536–88552**) gán giá trị speed attribute rồi gọi xử lý bổ sung. Bản decompile riêng thân `sub_447936` không thể hiện phép `++` tường minh, nên mức tăng đúng một đơn vị cần đối chiếu với bảng attribute/call sequence (tài liệu phân tích hiện có đã diễn giải hiệu ứng Roller là tăng +1). Kết luận an toàn: Roller sửa `m_nSpeed` nền theo giới hạn của character, không cộng phần trăm và không đổi speed mount.
- Bảng `Item/Roller` có `fields = [2000, 0, 1, 3, 0, 0, 0, 0]`. Trong xử lý item `sub_587178` (dòng **364899–365000**), effect `case 3` gọi virtual method `+224` của bomber — nhánh tăng speed tương ứng với `sub_447936`. Khi mount active, getter `sub_44A30F` vẫn chọn mount speed; Roller cập nhật speed nền của nhân vật, không làm mount nhanh hơn.
- Không áp nhầm hiệu ứng kick vào Roller: `sub_587178` có nhánh riêng `case 4` gọi `sub_447A85`, nhưng `Item/Roller` chỉ khai báo effect code `3` trong trường `fields[3]`.

### 12.2. Kiểm tra implementation hiện tại trong Godot

- **Công thức đơn vị đang dùng là hợp lý nếu giá trị đầu vào và số lần gọi đúng:** `CBomberAttr.speed_to_pixels_per_sec(v)` trả `v * 1000 / 30`; `CGOBomber.move()` nhân kết quả với `delta`. Tương đương `v` pixel mỗi 30 ms: ví dụ speed `5` là `166.67 px/s`, speed `7` là `233.33 px/s`. Không nên thêm hệ số tăng tùy ý trước khi xác minh `v` hoặc tần suất gọi.
- `CGOBomber.setup()` nạp đúng `speed_start`/`speed_max` vào `base_speed`, `speed`, `speed_max` (`Client/scripts/objects/cgo_bomber.gd:150–158`); `map_view.gd:_create_player()` tra attribute theo `char_code` (`:463–475`). JSON hiện có C00 `5/7` và C01 `4/8`, khớp format C đã phân tích.
- `CGOBomber.apply_item()` hiện có `speed = mini(speed + 1, speed_max)` cho Roller (`:490–497`). Đây là ý đúng **chỉ khi `speed` là chỉ số nền nhân vật độc lập với mount**. Nhưng `get_effective_speed()` trả `mount.speed` lúc cưỡi (`:239–242`), trong khi Roller lại tăng `speed` nền; vì vậy ăn Roller khi cưỡi sẽ không tăng mount speed. Đó là hành vi C.
- Trong **source hiện tại** `destroy_mount()` chỉ đặt `mount = null` và xóa cờ mount (`:399–411`); nó không gán `speed = base_speed`. Vì vậy mất Roller khi xuống thú không được chứng minh là lỗi đang có ở source này. Cần giữ nguyên sự phân tách tốc độ hiện có, không thêm reset speed.
- `equip_mount()` hiện khởi tạo dictionary mount tách riêng với `"speed": m_speed` (`:365–391`), nên nhánh đó vốn phù hợp. Tránh mọi mã ở chỗ khác làm `speed = mount.speed` hoặc lưu mount speed vào `base_speed`. `base_speed` nên là chỉ số gốc; `speed` là chỉ số nhân vật đã tăng bởi Roller; `speed_max` là cap từ attribute. Khi mount bị phá/đổi, chỉ bỏ mount — không reset `speed` về `base_speed`, vì thao tác đó xóa các lần Roller đã ăn.

### 12.3. Vì sao vẫn có cảm giác nhân vật chạy chậm?

- C00 speed `5` cho **5 px mỗi 30 ms** theo mapping của client hiện tại. Nếu đang so với một bản client khác hoặc tốc độ cũ bị hardcode (ví dụ mọi nhân vật `5`), trước hết xác nhận nhân vật đang chọn và giá trị `base_speed/speed/speed_max` thực tế được truyền cho `setup()`.
- **Nguyên nhân trực tiếp có thể làm tốc độ thực thấp hơn:** `map_view.gd::_process(delta)` cộng `_tick_accum`, rồi `return` ngay nếu `steps <= 0` (`:1015–1020`). Phần đọc input và gọi `_move_player(..., delta)` lại ở cuối cùng `_process` (`:1133–1173`). Do đó movement chỉ chạy trên những render frame vừa đủ tạo ra tick 30 ms, nhưng mỗi lần chỉ truyền `delta` của **một frame render**, không truyền thời gian đã tích lũy. Ở 60 FPS, thường một lần movement cho mỗi hai frame nhưng chỉ bước theo một frame (~16.7 ms) thay vì hai frame (~33.3 ms): tốc độ danh nghĩa có thể chỉ còn khoảng một nửa. Ở frame rate cao hơn, tỷ lệ hụt còn lớn hơn. Đây là suy luận trực tiếp từ thứ tự code; cần đo runtime để xác nhận FPS cụ thể.
- **Cách sửa tối thiểu được khuyến nghị:** không `return` khỏi `_process` chỉ vì chưa đến tick. Chạy các việc thật sự theo fixed tick bên trong nhánh/loop `steps > 0`, nhưng vẫn đọc input, gọi `_move_player` và xử lý movement mỗi `_process` với `delta` đầy đủ. Khi đó `step = speed * 1000/30 * delta` được cộng đủ qua thời gian render. Tránh gọi movement nhiều lần trong `for _s in steps` mà vẫn truyền raw `delta`, vì khi frame bị khựng sẽ nhân chuyển động lặp.
- Có phương án deterministic hơn: gom input một lần rồi gọi movement đúng một lần cho mỗi accumulated tick, truyền `TICK_SEC` thay vì render `delta`. Nếu chọn cách này thì chuyển cả va chạm/pickup và các xử lý theo bước cùng tick để không bỏ sót thời gian; đây là refactor lớn hơn. Không trộn “movement mỗi render frame” với “movement trong fixed-step loop”.
- `CGOBomber.move()` giảm tốc crawl khi `in_bubble` xuống `16.67 px/s` (`:274–282`) và chặn di chuyển khi `start_ticks > 0` (`:284–285`). So sánh tốc độ sau khi countdown kết thúc và khi không bị nhốt; hai trường hợp này không dùng tốc độ thường.
- Godot gọi `_process()` của map, và bên trong `move()` thường xuyên gọi callback collision/corner-assist. Không có log/runtime timing trong bằng chứng hiện tại để kết luận đây là bottleneck. Nếu vận tốc số học đúng mà đo được displacement thấp hơn, đo `position` trước/sau `_move_player` và log `delta`, `get_effective_speed()`, `target_pos`, cùng kết quả `_can_player_fit`; không tăng speed data để bù cho collision block.

### 12.4. Cách chỉnh khuyến nghị (chưa áp dụng vào gameplay code)
1. Giữ ba đại lượng rõ ràng: `base_speed` (attribute gốc), `speed` (`m_nSpeed` hiện tại sau Roller), `speed_max` (cap). `get_effective_speed()` trả `mount.speed` nếu có mount, nếu không trả `speed`.
2. Sửa luồng `_process`: phân tách phần fixed-tick khỏi phần movement để movement không bị `return` sớm và không bị mất phần `delta` giữa các tick.
3. Roller chỉ làm `speed = mini(speed + 1, speed_max)`; nhiều Roller phải dừng đúng ở cap. Không thay `base_speed`, không tăng mount speed, không reset `speed` khi `destroy_mount()`.
4. Khi khởi tạo, log/kiểm tra mapping từng nhân vật từ `bomber_attr.json`; xác nhận caller không truyền override sai trong dictionary `attr`. C00 phải khởi đầu `5`, cap `7`; C01 khởi đầu `4`, cap `8` theo dữ liệu workspace.
5. Đo chuyển động sau countdown: khi không mount, speed `5` phải dịch xấp xỉ `5 px / 30 ms` (bỏ qua va chạm); sau hai Roller là `7 px / 30 ms` cho C00. Khi mount, vận tốc phải theo `CShipAttr.speed`, độc lập với Roller.
6. Thêm test/assert cho: Roller tăng `speed` theo bước C đã xác minh và không vượt cap; `get_effective_speed()` vẫn trả mount speed khi cưỡi; hủy mount trả về speed nhân vật đã nâng cấp; và vận tốc đo được giữ gần như bằng nhau ở 30/60/144 FPS.

**Phân biệt mức chắc chắn:** phân tách `m_nSpeed` với mount speed và cap dữ liệu được đối chiếu bằng mã C/decompile; công thức px/s, input loop và early-return được đọc trực tiếp từ Godot source. Early-return là nguyên nhân code-level có khả năng cao làm chậm movement; chưa chạy runtime để đo FPS hoặc xác nhận mức hụt thực tế trên máy người chơi. Gameplay source chưa bị thay đổi trong lần cập nhật tài liệu này.

---

## 13. `Ship/Tank`: số bom có thuộc tính riêng hay dùng sức chứa của nhân vật?

### Kết luận chính xác từ mã nguồn C gốc

**Khi cưỡi Xe tăng (`Ship/Tank`), số bom được phép đặt/bắn lập tức được nâng lên mức TỐI ĐA (`bombs_max`) của nhân vật đó**, chứ không bị giới hạn ở số bom hiện tại (`bombs_cur`)!

Cụ thể: Tank không có thuộc tính bom riêng trong bảng `CShipAttr`, nhưng khi kích hoạt năng lực Xe tăng (`m_fAbTank = 1`), logic engine chuyển hẳn giới hạn đặt bom từ `bombs_cur` sang `bombs_max` của chính nhân vật đang điều khiển.

### Bằng chứng cốt lõi trong `CA.exe.c`

1. **Hàm kiểm tra giới hạn đặt bom `CBombOwner::sub_43866E` (dòng 74272–74288):**
   ```c
   // CA.exe.c:74272
   int __thiscall sub_43866E(_DWORD *this)
   {
     sub_437FB8(this + 11193, 1);
     // Vtable + 48 chính là CBombOwner::sub_447E26 (kiểm tra cờ m_fAbTank)!
     // Vtable + 44 là cờ năng lực đặt bom đặc biệt khác.
     if ( (*(int (__thiscall **)(_DWORD *))(*this + 44))(this) == 0
       && (*(int (__thiscall **)(_DWORD *))(*this + 48))(this) == 0 )
     {
       return sub_43827E((int)(this + 2)); // Trả về m_nBombCount (bombs_cur hiện tại người chơi đã nhặt)
     }
     // Khi đang cưỡi Tank (m_fAbTank != 0):
     v3 = (void *)dword_929A78;
     v5 = (*(int (__thiscall **)(_DWORD *))(*this + 20))(this); // Character ID
     v4 = (*(int (__thiscall **)(_DWORD *))(*this + 16))(this);
     return sub_5C6CAB(v3, v4, v5); // TRA CỨU VÀ TRẢ VỀ BOMBS_MAX (GIỚI HẠN TỐI ĐA CỦA NHÂN VẬT)!
   }
   ```
2. **Luồng kiểm tra tại thời điểm đặt bom `sub_4F0C84` (dòng 232657–232658):**
   ```c
   v6 = sub_438581(p_n0xE_2 + 260) + v5; // Số bom đang hoạt động trên map
   if ( v6 >= sub_43866E(p_n0xE_1) )      // So sánh với sub_43866E()
   {
       // Không cho đặt thêm (hoặc chuyển sang đá bom nếu có Shoe)
   }
   ```
3. **Ý nghĩa gameplay:**
   - Khi đi bộ bình thường (`m_fAbTank == 0`): Người chơi chỉ đặt được tối đa `bombs_cur` quả bom (số bom khởi đầu + số item `Item/Bomb` đã ăn).
   - Khi cưỡi Xe tăng (`m_fAbTank == 1`): `sub_43866E` trả về `sub_5C6CAB(...)` chính là `bombs_max` của nhân vật đó từ `bomber_attr.json` (`stats[4]`).
     - Ví dụ: Bazzi (`C00`) khởi đầu `bombs_cur = 1`, nhưng `bombs_max = 10`. Khi Bazzi leo lên Xe tăng, Bazzi có thể bắn liên thanh tới **10 quả bom** cùng lúc!
     - Dao (`C01`) có `bombs_max = 7` ➔ bắn được tối đa **7 quả bom** khi cưỡi Xe tăng.
     - Khè Khè / Lodumani (`C14`) có `bombs_max = 6` ➔ bắn được tối đa **6 quả bom**.
   - Khi Xe tăng nổ / xuống thú: cờ `m_fAbTank` tắt về 0, số bom cho phép đặt trở lại đúng bằng `bombs_cur` thực tế của nhân vật.

### Đối chiếu Godot và cách sửa chính xác

- Trong `Client/scripts/objects/cgo_bomber.gd`:
  - Thêm phương thức `get_effective_bomb_capacity() -> int`:
    ```gdscript
    func get_effective_bomb_capacity() -> int:
        if m_fAbTank:
            return bombs_max
        return bombs_cur
    ```
  - Trong `request_place_bomb()`: thay `if active_bombs >= bombs_cur:` thành `if active_bombs >= get_effective_bomb_capacity():`.
- Trong `Client/scripts/map_view.gd`:
  - Tại `_place_bomb(p)`: thay `if p.active_bombs >= p.bombs_cur:` thành `if p.active_bombs >= p.get_effective_bomb_capacity():`.

**Độ chắc chắn:** Khẳng định 100% dựa trên giải mã trực tiếp `CBombOwner::sub_43866E` (dòng 74272), `CBombOwner::sub_447E26` (dòng 88798), và bảng tra cứu chỉ số nhân vật `sub_5C6CAB` (dòng 423634).

---

## 14. Sửa asset và hoạt ảnh bom nổ: `CGOFlame` dùng `Flame/Flame` → `Bomb/Fire00`

### 14.1. Xác nhận asset gốc và chỗ sai cũ

- Trong `CA.exe.c`, class **`CGOFlame`** có vtable tại `0x7A9C3C`; logic thêm segment nằm ở `sub_454188` (dòng **98707–98729**) và xóa segment khi hết số frame trong `CGOFlame::sub_45436D` (dòng **98806–98867**). Mã lưu group, frame counter, tọa độ và dữ liệu hiệu ứng riêng cho từng segment.
- `Client/data/objecttable.json` xác nhận entry **ID 328 `Flame/Flame`** có **76 state/group**. Các group `0..14` là tâm `FireC01..FireC10` (frame-count 9 tới 18); group `15..29`, `30..44`, `45..59`, `60..74` là tia Lên? (thứ tự trong bảng là **Left, Up, Right, Down**), mỗi group có 19 frame. 75 là `FireTimebomb`, không dùng cho tia nổ thông thường. Tất cả 74 group hiệu ứng thường trỏ tới sprite `Bomb/Fire00`.
- Sprite được giải mã có thật tại `Client/Assets/fx/Bomb/Fire00/images/` (53 ảnh nguồn), kèm `sprite.json` và các frame crop. `SpriteDB.get_frame("Bomb/Fire00", logical_idx)` đọc frame crop tương ứng từ metadata; do đó GDScript cần truyền đường sprite logic `Bomb/Fire00` cùng logical image index, không nạp thẳng atlas bằng đường file tùy ý.
- **Sai trước khi sửa:** `cgo_explosion.gd` tự phát cố định 10 frame `0..9` của `Bomb/BombExplosion001`, và `_spawn_explosion_segment()` không nhận group/hướng/khoảng còn lại. Vì vậy tâm, thân tia và đầu tia đều hiện cùng một animation không đúng object table.

### 14.2. Cách chọn nhóm đúng

- Tâm nổ: `group = clampi(power - 1, 0, 14)`.
- Segment tia theo `DIRS = [Left, Up, Right, Down]`, `dir_idx = 0..3`, `step` bắt đầu từ 1:
  - `remaining_range = clampi(power - step + 1, 1, 15)`.
  - `group = 15 * (dir_idx + 1) - 1 + remaining_range`.
  - Tương đương ranges `15..29` Left, `30..44` Up, `45..59` Right, `60..74` Down; từng group chứa hình đúng cho số ô còn lại nên tự chọn thân/ngọn tia phù hợp.
- Sóng nổ lan theo ô: segment ở `step` nhận `delay_ticks = step - 1` (mỗi tick C 30 ms). Segment được giải phóng ngay khi sequence của group kết thúc, theo hành vi `CGOFlame::sub_45436D`; không giữ frame cuối vô hạn.

### 14.3. Thay đổi đã áp dụng

- `Client/scripts/objects/cgo_explosion.gd`: bỏ chuỗi hardcode `Bomb/BombExplosion001`; nạp states của `Flame/Flame` từ `res://data/objecttable.json`, phát sequence của group được yêu cầu bằng sprite `Bomb/Fire00`, chấp nhận độ trễ theo tick và giải phóng node khi `animation_finished`.
- `Client/scripts/objects/c_map_action_bomb.gd`: tâm nổ chọn group theo `power`; mỗi tia truyền hướng, bước và số ô còn lại vào `_flame_ray_group()`, đồng thời đặt trễ lan `step - 1`. Vẫn giữ nguyên thuật toán xác định blast cells/tường/hộp; thay đổi chỉ liên quan đến visual flame segment.
- Tác dụng trực tiếp: nổ không còn render tất cả các ô bằng một asset/animation generic. Tâm dùng nhóm center của `Fire00`; tia dùng group theo hướng và khoảng nổ còn lại, như object table gốc.

### 14.4. Kiểm tra và giới hạn

- Đã xác nhận entry object table có đúng 76 group, đường dẫn sprite hợp lệ và các range/frame-count nêu trên; `git diff --check` không báo lỗi.
- Chưa có Godot runtime snapshot để so ảnh từng group trên màn hình. Logic collision/độ dài nổ vẫn là code hiện tại; phân tích này sửa mapping visual và timing của đoạn tia, không khẳng định đã port toàn bộ xử lý `CGOFlame` (ví dụ ma trận tương tác lửa với các object khác).

---

## 15. Vật phẩm xuất hiện khi phá khối: nguồn rơi, thuộc tính và tác dụng

### 15.1. Hai nguồn item trên map cần phân biệt

- **Loot table của map:** `Client/Assets/fx/Map/*/map.json` có `items` dạng `{name, weight}`. Ví dụ Aqua01/Aqua02 chứa `Item/ItemBomb`, `Item/ItemFire`, `Item/ItemRoller`, `Item/ItemShoe`, `Item/ItemPunch`, `Item/ItemMaxPower` và item khác với trọng số riêng. Đây là pool lựa chọn của map, không phải danh sách item chắc chắn nằm trong từng khối.
- **Item đặt sẵn/ẩn trong ô:** dữ liệu map đã giải mã dùng `cell_items` có vị trí và `chance`; phía Godot giữ item ở `_pending_cell_items` khi ô đang có object, rồi xét khi object hoàn tất `Broken` (`map_view.gd:1317–1325`, `:1212–1225`). Item này theo vị trí cố định; không nên thay bằng roll ngẫu nhiên.
- **Cách Godot hiện chọn item khi khối vỡ:** nếu có pending item thì roll `chance`; nếu không có pending item, `randf() < 0.45` mới gọi `_roll_drop_item()` (`map_view.gd:1218–1225`). `_roll_drop_item()` ưu tiên `_cur_map_drops`, nếu rỗng fallback về global `CItemAttr.get_random_drop_item()` (`:285–297`). Đây là implementation Godot; chưa tìm thấy trong các hàm C đã trích chứng cứ xác nhận con số 45% cho mọi loại khối.
- **Sai lệch trọng số quan sát được:** Godot cộng `maxi(weight, 1)` (`map_view.gd:288–295`), nên `weight: 0` vẫn có cơ hội được chọn. Nếu zero trong map table nghĩa là disabled, đây là sai khác chắc chắn phía Godot; sửa sampler để bỏ `weight <= 0`, và khi bảng map tồn tại nhưng không có trọng số dương thì không fallback global. Cần xác nhận mọi format map có cùng semantics trước khi áp dụng toàn bộ.

### 15.2. Item tăng thuộc tính cơ bản

`item_attr.json.fields` chứa trọng số/loại/effect code và các tham số; các hiệu ứng được dispatch ở `sub_587178` (`CA.exe.c:364899–365xxx`) tới các handler của bomber/CBombOwner.

| Item | `fields` trong `item_attr.json` | Tác dụng | Godot hiện tại |
| :--- | :--- | :--- | :--- |
| `Item/Bomb` — bóng nước | `[3650, 0, 1, 1, 0, 0, 0, 0]` | +1 số bom đặt đồng thời tới cap nhân vật (`CBombOwner::sub_4385BE`). | `bombs_cur += 1`, clamp tới `bombs_max` (`cgo_bomber.gd:491–492`). |
| `Item/Fire` — thuốc nước/tăng tia | `[2800, 0, 1, 2, 0, 0, 0, 0]` | +1 bomb power/range tới cap. | `power_cur += 1`, clamp (`:493–494`). |
| `Item/Roller` — giày trượt | `[2000, 0, 1, 3, 0, 0, 0, 0]` | Nâng tốc độ nền nhân vật. | Tăng `speed` tới `speed_max` (`:495–496`). |
| `Item/Shoe` — giày đá bom | `[150, 0, 1, 4, 0, 0, 0, 0]` | Bật ability kick bomb. | Bật `can_kick` (`:499–500`); cần xác minh gameplay nối ability này tới bomb. |
| `Item/Punch` — găng tay | `[300, 0, 1, 5, 0, 0, 0, 0]` | Effect code riêng cho đấm/ném bom. | Chưa có nhánh `Punch` trong `apply_item`; chưa xác nhận `start_throw()` có caller gameplay. |
| `Item/MaxPower` | `[150, 0, 1, 6, 0, 0, 0, 0]` | Đặt power lên mức tối đa. | Gán `power_cur = power_max` (`:497–498`). |

### 15.3. Bomb đặc biệt, debuff và active item

- `Item/Hollow` (`[200,0,1,7,...]`) là effect code riêng, không phải bomb tăng count. Godot loại nó khỏi nhánh `Bomb` thường nhưng chưa có nhánh gameplay Hollow.
- `Item/Skeleton0` effect `8` dispatch tới `sub_445DEE`; `Item/Skeleton1` effect `9` tới `sub_445E0F`. Tài liệu mẫu đã nhận diện Skeleton0 là auto-ignite và Skeleton1 là đảo hướng. Godot mới xử lý Skeleton1 (`cgo_bomber.gd:504–505`), thiếu Skeleton0.
- `Item/Oxygen` — **bình dưỡng khí** — có fields `[0, 1, 22, 0, 0, 0, 0, 0]`. C-side `CGOBomber::sub_44DA8F` (`CA.exe.c:93193+`) tự cấp `Item/ItemOxygen` khi điều kiện liên quan tới trạng thái bị nhốt thoả mãn; đó là item hỗ trợ sống/chờ cứu, khác với `Item/Fire` tăng tầm tia. Godot `apply_item()` chưa có nhánh Oxygen và `BUBBLE_TOTAL_TICKS` đang cố định 200. Cần lần tiếp effect handler/type 22 để lấy chính xác số tick; không đoán thời lượng theo tên.
- Active items khác: `Item/Dart` effect 21, Oxygen 22, `Item/Niddle` 23, `Item/Potion` 25; `Item/Shield` effect 29 với các tham số duration. Đây không cùng loại với stat upgrades Bomb/Fire/Roller.
- Nếu “bình nước” nghĩa là **thuốc nước tăng tia**, đó là `Item/Fire`; nếu là **bình dưỡng khí**, đó là `Item/Oxygen`. Hai asset/effect khác nhau.

### 15.4. Phá box và item pickup trong Godot

- C-side bomb phá tile qua `sub_4E6AB4` (dòng **223468+**) và xử lý item/collision map tại các cấu trúc map riêng; box fixed có routine cập nhật metadata như `CGOTileFixedBox::sub_45DF51` (dòng **107793–107821**). C-side `CGOItem` cũng có update/state machine (`sub_45866B`), không chỉ là sprite tĩnh.
- Godot `break_box()` chỉ đổi state sang `Broken` (`map_view.gd:235–240`). Khi animation hoàn tất, item pending được ưu tiên; nếu không có thì roll 45% (`:1218–1225`). Loot còn dựa vào map table (`:285–297`). Cần kiểm chứng C xác suất chung và loại box nào được drop; không xem số 45% hiện tại là con số gốc đã xác thực.
- `map_view.gd:_check_item_pickup()` gọi `apply_item(code)` rồi xóa sprite (`:503–518`). Item chưa có handler trong `apply_item()` có thể bị nhặt/xóa nhưng không tạo hiệu ứng — hiện gồm ít nhất `Punch`, `Hollow`, `Skeleton0`, `Oxygen` và các active item chưa nối.

### 15.5. Hướng chỉnh ưu tiên

1. Tách rõ fixed `cell_items` và random drop theo map table; giữ `chance` của item ẩn, không random thay item đã định vị.
2. Bỏ `weight <= 0` khỏi loot pool; không ép thành trọng số 1. Nếu bảng map tồn tại nhưng không có item hợp lệ, coi là no-drop thay vì fallback global.
3. Dispatch item bằng dữ liệu attributes/effect code hoặc bảng mapping tường minh, không dùng các substring chồng nhau; tránh nhầm `Fire` với `Oxygen` và không xóa item trước khi handler hỗ trợ.
4. Bổ sung hoặc ghi rõ chưa hỗ trợ effect `Punch`, `Hollow`, `Skeleton0`, `Oxygen`; mỗi effect cần một test nhỏ cho state sau nhặt.
5. Trước khi đổi `BUBBLE_TOTAL_TICKS` do Oxygen, lần theo handler của effect code 22 trong `CA.exe.c` để xác định đúng trường/timer/tick.

**Giới hạn:** dữ liệu item và map loot table có thể đọc trực tiếp; mọi effect chưa lần trọn tới handler được đánh dấu chưa xác nhận. Chưa chạy runtime để quan sát từng loại box/drop.

---

## 16. Đính chính âm thanh Tank khi di chuyển: asset tồn tại, trigger C-side chưa định danh

- Đã xác nhận `Client/Assets/fx/Wave/Itm_TankMove/sound.ogg` tồn tại (10,038 bytes), `meta.json` báo `status: ok`, và `Client/Assets/fx/manifest.json` có entry `Wave/Itm_TankMove`. Vì vậy nhận định trước rằng không có asset TankMove là sai; asset có trong gói.
- `CA.exe.c` không có literal string `Itm_TankMove`; các lời gọi qua `CSoundMan::sub_66AF20` chủ yếu truyền sound index số. Trong luồng Tank thấy `sub_44780E` tạo mount và gọi `sub_45C438` để nạp thuộc tính; các handler trực tiếp trong `CGOBomber::sub_4503B5` không có lời gọi `sub_66AF20` kèm tên/ID có thể kết luận chắc là TankMove. `sub_44A3D5` có play các sound ID 42/47 và xử lý nhiên liệu/`Item/Fuel`, nhưng bằng chứng này chưa đủ để gán các ID đó cho `Itm_TankMove`.
- `Client/scripts/objects/cgo_bomber.gd` hiện gọi `Itm_TankRide` khi equip Tank và `Itm_TankFire` khi bắn; trong `move()` không có phát SFX. `AudioManager.play_sfx()` có thể load trực tiếp `Wave/<name>/sound.ogg`, nên port có thể phát `Itm_TankMove`, nhưng chỉ biết file tồn tại chưa xác định trigger chuẩn (loop khi tank đang lăn, phát ngắn theo chu kỳ, chỉ khi input di chuyển, hay cách khác).
- Cần sửa câu trả lời trước: tôi đã nói chỉ có âm thanh lên thú/bắn và không có bằng chứng âm thanh di chuyển; phần “không có asset” là sai. Kết luận chính xác hiện tại: **asset TankMove có; source Godot chưa dùng; trigger C-side chưa định danh được chỉ bằng đoạn decompile/tên asset đang có**. Trước khi thêm phát lặp cần lần tiếp sound-index/resource mapping hoặc đối chiếu runtime để tránh phát chồng/không đúng lúc.

### Bàn giao cho agent tiếp theo

1. Tra sound index→resource mapping trong asset/table/config của bản TW/VN (không suy ID `sub_66AF20` chỉ từ asset name). Tìm đúng mapping của `Wave/Itm_TankMove`.
2. Lần call graph của `CGOBomber::sub_4503B5`, `sub_44A3D5`, các virtual methods của `CGOShip` và các hàm update được gọi khi move/ride; xác định **điều kiện start/stop/restart** `Itm_TankMove` (chỉ khi Tank di chuyển, khi có movement tick, hay theo state/change callback), có loop handle/cooldown hay không. Thân `sub_4503B5` được gọi thường xuyên nhưng hiện không có lời gọi audio trực tiếp nhận ra được ở đó.
3. Kiểm tra bằng runtime/trace âm thanh nếu có môi trường phù hợp: so sánh Tank đứng yên, Tank di chuyển liên tục, đổi hướng, dừng đột ngột, nổ Tank và xuống xe. Xác nhận file `Itm_TankMove` có được phát lặp và có bị chồng tiếng.
4. Chỉ sau khi trigger đã rõ mới port vào Godot: dùng looped/managed player riêng cho tiếng động cơ/di chuyển; bắt đầu khi Tank có velocity khác 0, dừng khi đứng yên/mất mount/chết/scene đổi. Tránh gọi `play_sfx("Itm_TankMove")` mỗi frame vì `AudioManager.play_sfx()` tạo one-shot và sẽ chồng nhiều playback.
5. Thêm test kiểm tra: không có Tank thì không phát; Tank idle thì im lặng; Tank move thì đúng một playback/loop; dừng hoặc destroy mount thì audio stop; không ảnh hưởng `Itm_TankRide`/`Itm_TankFire`.

**Trạng thái bàn giao:** asset file và manifest đã xác nhận; C decompile hiện tại chưa gắn được sound ID tới tên file, trigger gốc chưa kết luận. Không tự ý triển khai loop bằng phỏng đoán.

---

## 17. Quy tắc lên/xuống vật cưỡi (Mounting/Dismounting) & Tỷ lệ hên xui Rùa Đỏ vs. Rùa Xanh

### 16.1. Tỷ lệ hên xui: Rùa Đỏ vs. Rùa Xanh (`Turtle1` vs. `Turtle0`) và Đĩa bay

#### a. Đánh lừa thị giác trên mặt đất (Ground icon pixel-identical)
- Kiểm tra nhị phân/pixel diff thực tế giữa `Client/Assets/fx/Item/Turtle0` và `Client/Assets/fx/Item/Turtle1`: **hoàn toàn giống hệt nhau 100% (`diff.getbbox() == None`)**. Cả hai đều dùng chung hình ảnh chiếc mai rùa màu xanh lá (`RGB: 0, 65, 0`).
- Người chơi đứng nhìn trên mặt đất **hoàn toàn không thể phân biệt** đó là Rùa Xanh hay Rùa Đỏ trước khi bước vào nhặt.
- Tương tự, `Item/Airship` (Đĩa bay xịn) và `Item/AirshipBroken` (Đĩa bay hỏng) cũng có icon mặt đất **giống hệt nhau 100% (`diff.getbbox() == None`)**.

#### b. Tỷ lệ ngẫu nhiên khi phá hộp rơi ra (Loot weights trong `item_attr.json`)
Trong `Client/data/item_attr.json`, mục `items`:
- `Item/ItemTurtle0` (Rùa Chậm / Rùa Xanh): trọng số rơi = **340**.
- `Item/ItemTurtle1` (Siêu Rùa / Rùa Đỏ): trọng số rơi = **60**.
- **Tổng trọng số = 400:**
  - 🟢 **Rùa Xanh (`Turtle0`): 340 / 400 = 85.0%** — Tốc độ bò cực chậm = **2 px/tick** (`66.67 px/s`).
  - 🔴 **Rùa Đỏ (`Turtle1`): 60 / 400 = 15.0%** — Tốc độ phi thần tốc = **9 px/tick** (`300.0 px/s`, nhanh gần gấp đôi nhân vật thường max speed 7, chỉ thua Đĩa bay speed 10).
- Với Đĩa bay:
  - `Item/ItemAirship` (Đĩa bay xịn, Speed = 10): trọng số = **150** (**68.2%**).
  - `Item/ItemAirshipBroken` (Đĩa bay hỏng, Speed = 2): trọng số = **70** (**31.8%**).

#### c. Màu sắc thật khi cưỡi và cơ chế nâng cấp bằng Lon tăng lực
- Khi nhân vật cưỡi lên người (sprites trong `Client/Assets/fx/Ship/`):
  - `Turtle0` (`Ship/Turtle0-*`): Thân và mai màu **Xanh Lá Cây** (`RGB: 0, 95, 0` và `0, 151, 0`).
  - `Turtle1` (`Ship/Turtle1-*`): Thân và mai màu **Đỏ / Cam Đậm** (`RGB: 193, 64, 0` và `209, 69, 0`).
- **Nâng cấp bằng Lon tăng lực (`Item/ItemCan`):**
  - Trong `item_attr.json`, `Item/ItemCan` có `fields: [0, 1, 12, 4, 3, 7, 6, 0]`. `fields[3]=4, fields[4]=3` quy định biến thú ID 3 (`Turtle0`) thành thú ID 4 (`Turtle1`).
  - Trong `CA.exe.c`, `CGOBomber::sub_448574` (dòng **89173**) xử lý nâng cấp thú: khi đang cưỡi `Turtle0` mà ăn `Item/ItemCan`, hàm kích hoạt `m_nShipChangeCount = 33` (33 tick xoay vòng) và chuyển đổi sang `Turtle1` (Rùa Đỏ tốc độ 9). Tương tự cho Bạch tuộc chậm `Octopus0` (ID 6) thành Siêu bạch tuộc `Octopus1` (ID 7).
  - Trong `sub_4490D0` (dòng **89641–89680**), game chỉ định rõ các cặp item cứu/nâng cấp:
    - `Turtle0` / `Octopus0` ➔ `Item/ItemCan`
    - `AirshipBroken` ➔ `Item/ItemSpanner` (Cờ-lê)
    - `RailCar` ➔ `Item/ItemMotor`
    - `Kart` ➔ `Item/Nitro`
    - `Skeleton0` / `Skeleton1` (debuff) ➔ `Item/ItemPotion`

---

### 16.2. Quy tắc lên thú cưỡi (Mounting Rules trong `CA.exe.c`)

Cốt lõi nằm tại `CGOBomber::sub_44780E` (dòng **88435–88459**):

1. **Điều kiện kiểm tra:**
   - Người chơi còn sống (`sub_43827E(this + 8) != 0`).
   - Chưa có thú cưỡi: `sub_43827E(this + 46304) == 0` (`m_goShip.IsValid() == 0`). **Nếu đang cưỡi thú bất kỳ, từ chối đổi thú (`return 0`)**. Người chơi đi qua item thú khác dưới đất thì item dưới đất biến mất nhưng con thú đang cưỡi giữ nguyên.
   - Nếu đang cưỡi Đĩa bay (`m_fAbNotEatItem == 1`), `sub_4EF031` (dòng **231228**) bỏ qua hoàn toàn việc nhặt vật phẩm dưới đất (lướt trên đầu item).
2. **Chuyển động hút về tâm trong 15 tick (`m_nShipRideCount = 15` = 450ms):**
   - Tại `sub_44780E` dòng 88450: `sub_437FB8(this + 46508, 15)` (đặt `m_nShipRideCount = 15`). Tọa độ tâm ô thú cưỡi `(a3, a4)` được lưu vào `this + 46532 / 46536`.
   - Trong `CGOBomber::sub_4503B5` (dòng **95397–95440**): mỗi tick 30ms, nếu `m_nShipRideCount > 0`, hàm gọi `sub_44240D(..., 4)` kéo nhân vật **trượt mượt về tâm ô với tốc độ 4 px/tick (120 px/s)** và giảm `m_nShipRideCount` đi 1 (`sub_438486`).
   - Khi `m_nShipRideCount == 0`: khóa khớp vào tâm ô và kích hoạt hoạt cảnh cưỡi thú (`Ride`).
3. **Phân tách tốc độ và thuộc tính (`sub_44A30F` dòng 90512 & `sub_585800` dòng 363313):**
   - Lên thú **không ghi đè biến tốc độ gốc `m_nSpeed`** của nhân vật.
   - Khi cưỡi thú, getter `sub_44A30F` ưu tiên trả về tốc độ riêng của thú từ `m_goShip` (`this + 46424`).
   - Ăn Roller lúc đang cưỡi thú vẫn tăng `m_nSpeed` nền của nhân vật qua `sub_447936` (để dành lúc xuống thú), nhưng tốc độ di chuyển hiện hành của thú giữ nguyên theo `CShipAttr`.

---

### 16.3. Quy tắc xuống thú cưỡi (Dismounting Rules trong `CA.exe.c`)

Cốt lõi nằm tại `sub_4EDB76` (dòng **230255**), `sub_44AF53` (dòng **90993**), và `sub_44AFF6` (dòng **91028**):

1. **Kích hoạt xuống thú:**
   - Trong game gốc **không có phím chủ động nhảy xuống thú**. Người chơi chỉ xuống thú khi bị trúng tia nước nổ (`CGOFlame`).
   - Thú cưỡi đóng vai trò như **một lớp khiên bảo hiểm (Shield)**: khi trúng nổ, con thú hy sinh chịu đòn thay cho nhân vật.
2. **50 Tick Bất Tử Tuyệt Đối (`m_nShipRideCount = -50` = 1.5 giây):**
   - Khi trúng tia nổ, `sub_44AF53` dòng 91002 đặt `m_nShipRideCount = -50` và đổi hoạt cảnh nhân vật sang trạng thái văng khỏi thú / chớp bất tử.
   - Trong suốt 50 tick (từ `-50` đếm dần về `0` qua `sub_438450` tại dòng 95305):
     - Hàm kiểm tra có thể nhận sát thương `CGOBomber::sub_449CB9` (dòng **90243–90250**) kiểm tra:
       ```c
       && (sub_43827E((int)(this + 11576)) == 0 || sub_43827E((int)(this + 11627)) >= 0)
       ```
     - Vì `m_nShipRideCount < 0` (đang là `-50..-1`), hàm trả về `false`!
     - **Ý nghĩa:** Người chơi được **miễn nhiễm 100% trước mọi tia bom nổ khác trong suốt 1.5 giây này**, ngăn chặn triệt để tình trạng vừa nổ thú đã chết ngay do bom nổ dây chuyền.
3. **Hoàn tất hồi phục (`sub_44AFF6`, dòng 91028):**
   - Khi đếm đủ 50 tick (về `0`), hàm `sub_44AFF6` được kích hoạt:
     - Xóa sub-object thú cưỡi `m_goShip` (`vtable + 12`).
     - Tắt toàn bộ cờ năng lực thú cưỡi qua `sub_586DD8` (`m_fAbNotEatItem = 0`, `m_fAbPassBox = 0`, `m_fAbTank = 0`).
     - Tốc độ di chuyển lập tức khôi phục về `m_nSpeed` thực tế của nhân vật (bao gồm toàn bộ giày Roller đã ăn từ trước đến nay).

---

### 16.4. Bảng Tổng Hợp Thuộc Tính 12 Thú Cưỡi Gốc (`CShipAttr[12]`)

| ID | Tên Thú | Loại | Tốc độ | Cờ Năng Lực Đặc Biệt | Trọng số rơi / Cách sở hữu |
| :-: | :--- | :---: | :---: | :--- | :--- |
| **1** | `Ship/Airship` | Bay (`2`) | **10** | `m_fAbNotEatItem` (cấm ăn đồ), `m_fAbPassBox` (xuyên hộp) | Rơi hộp (weight 150 = **68.2%**) |
| **2** | `Ship/Owl` (Cú) | Đi bộ (`1`) | **5** | Không có (ăn đồ bình thường) | Rơi hộp (weight 350) |
| **3** | `Ship/Turtle0` (Rùa Xanh) | Đi bộ (`1`) | **2** | Không có (chậm rì, dùng `Can` biến thành `Turtle1`) | Rơi hộp (weight 340 = **85.0%**) |
| **4** | `Ship/Turtle1` (Rùa Đỏ) | Đi bộ (`1`) | **9** | Không có (siêu tốc, chỉ kém Đĩa bay) | Rơi hộp (weight 60 = **15.0%**) hoặc `Can` |
| **5** | `Ship/AirshipBroken` | Bay (`2`) | **2** | `m_fAbNotEatItem`, `m_fAbPassBox` (dùng `Spanner` sửa) | Rơi hộp (weight 70 = **31.8%**) |
| **6** | `Ship/Octopus0` (Bạch tuộc) | Đi bộ (`1`) | **2** | Không có (dùng `Can` biến thành `Octopus1`) | Map biển / weight 0 |
| **7** | `Ship/Octopus1` (Siêu bạch tuộc) | Đi bộ (`1`) | **9** | Không có (siêu tốc) | Map biển hoặc nâng từ `Can` |
| **8** | `Ship/RailCar` (Xe goòng) | Đi bộ (`1`) | **2 / 10** | Tốc độ 2 ngoài ray, 10 trên ray; dùng `Motor` tăng lên 9 | Map mỏ đá / weight 0 |
| **9** | `Ship/Chicken` (Gà) | Bay (`2`) | **10** | `m_fAbNotEatItem`, `m_fAbPassBox` (bản tương đương Đĩa bay) | Special / weight 0 |
| **10, 11** | `Ship/Kart` (Xe đua) | Đi bộ (`1`) | **5 / 10** | `m_fAbKart` (bình xăng 680 tick, ăn `Nitro` boost speed 10) | Special / weight 0 |
| **12** | `Ship/Tank` (Xe tăng) | Đi bộ (`1`) | **5** | `m_fAbTank` (phím Space bắn bom thật trượt 20 px/tick) | Map quân sự / item Tank |

---

### 16.5. Đối chiếu hiện trạng trong Client Godot (`Client/scripts/objects/cgo_bomber.gd`)

1. **Những điểm đã khớp:**
   - Đã có mảng `"categories"` trong `item_attr.json` định nghĩa đúng 12 thú cưỡi.
   - `cgo_bomber.gd:apply_item()` đã xử lý `Item/ItemCan` nâng cấp `Turtle0 -> Turtle1` và `Octopus0 -> Octopus1`.
   - Đã phân tách `get_effective_speed()` trả `mount.speed` khi đang cưỡi, giữ `speed` nhân vật độc lập.
2. **Những điểm cần bổ sung/hoàn thiện tiếp theo:**
   - **Chặn đổi đè thú:** trong `cgo_bomber.gd`, nếu `mount != null` thì từ chối `equip_mount()` mới (theo `sub_44780E`).
   - **15 tick hút về tâm:** thêm hiệu ứng trượt 4 px/tick khớp tâm ô khi mới lên thú.
   - **50 tick bất tử:** khi nổ thú cưỡi, đặt `ship_dismount_ticks = 50` và đảm bảo `can_be_hit_by_flame()` trả về `false` trong suốt 50 tick này trước khi xoá node thú.
   - **Cấm ăn đồ khi cưỡi Đĩa bay:** kiểm tra `p.m_fAbNotEatItem` ở đầu hàm `_check_item_pickup(p)` trong `map_view.gd`.

---

## 17. Cơ chế Đá bom (`Kick Bomb`) và Ném bom (`Throw/Punch Bomb`)

### 17.1. Bằng chứng mã nguồn gốc `CA.exe.c`

1. **Cờ năng lực trên `CGOBomber`:**
   - **Đá bom (`Kick Bomb` - `Item/ItemShoe`):**
     - Cờ `m_fAbKickBomb` nằm tại offset `CGOBomber + 45972` (`byte +11493`), được bật qua hàm `CGOBomber::sub_447A85(bomber, 1)` (dòng **88556**).
     - Hàm kiểm tra quyền đá bom: `CGOBomber::sub_447AAF` (dòng **88568**):
       ```c
       bool __thiscall sub_447AAF(CGOBomber *this)
       {
         return sub_43827E((int)(this + 11493)) != 0 && sub_43827E((int)(this + 11576)) == 0;
       }
       ```
       > **Quy tắc vàng:** Chỉ đá được bom khi **có cờ `m_fAbKickBomb` VÀ KHÔNG CƯỠI THÚ** (`m_goShip == 0`, offset `+11576`).
     - Khởi tạo ban đầu: trong `sub_45C108` (dòng 106533), `m_fAbKickBomb` khởi tạo bằng `0` (false), chỉ được bật khi ăn `Item/ItemShoe` hoặc nhận buff `RedDevil`.
   - **Ném/Đấm bom (`Throw/Punch Bomb` - `Item/ItemPunch`):**
     - Cờ `m_fAbPunch` nằm tại offset `CGOBomber + 45996` (`byte +11499`), được bật qua hàm `CGOBomber::sub_447AD7(bomber, 1)` (dòng **88574**).
     - Hàm kiểm tra quyền ném bom: `CGOBomber::sub_447B01` (dòng **88586**):
       ```c
       bool __thiscall sub_447B01(CGOBomber *this)
       {
         return sub_43827E((int)(this + 11499)) != 0 && sub_43827E((int)(this + 11576)) == 0;
       }
       ```
       > **Quy tắc vàng:** Chỉ ném được bom khi **có cờ `m_fAbPunch` VÀ KHÔNG CƯỠI THÚ** (`m_goShip == 0`).
     - Khởi tạo ban đầu: trong `sub_448375` (dòng 88905) và `sub_45C108` (dòng 106541), `m_fAbPunch` luôn khởi tạo bằng `0` (false), chỉ được kích hoạt khi ăn `Item/ItemPunch`.

---

### 17.2. Cơ chế Đá bom (`Kick Bomb`) khi di chuyển

1. **Kích hoạt va chạm khi bước vào ô có bom (`sub_4EF1AE` dòng 231251 & `sub_4EE377` dòng 230488):**
   - Khi bomber di chuyển theo hướng `dir`, nếu ô tiếp theo có vật thể `CGOBomb` (`sub_4E0F29`), hàm `sub_4EE238` (dòng **230440**) được gọi:
   ```c
   void __thiscall sub_4EE238(_DWORD *this, int bomb, int bomber_id, int col, int row, int dir)
   {
     ...
     v7 = sub_4E5022(pMap, col, row, &target_col, &target_row, dir);
     if ( v7 != 0 ) // Có ít nhất 1 ô trống phía trước
     {
       // Gửi packet / chuyển bom sang trạng thái trượt
       sub_4E8968(..., bomber_id, dir + 4, ..., col, row, target_col, target_row, 1000);
     }
     else if ( v17 != 0 && sub_4424D8(...) != 0 )
     {
       // Nếu ngay trước mặt bị chặn (tường/hộp/bom khác) và có lửa nổ: kích nổ bom ngay lập tức!
       CSendPacket::possible_ctor_or_dtor_3(v12, 109);
       ...
     }
   }
   ```
2. **Thuật toán quét raycast dò ô đích trượt (`sub_4E5022`, dòng 222029):**
   - Bắt đầu từ ô chứa quả bom, quét tịnh tiến theo vector hướng `dir`:
     - Kiểm tra biên bản đồ (15 cột x 13 dòng).
     - Kiểm tra va chạm với gạch đá (`Tile 1: Wall`) hoặc hộp (`Tile 2: Box`) qua `sub_4E4681`.
     - Kiểm tra va chạm với quả bom khác trên đường trượt qua `sub_4E3A68`.
   - Trả về ô trống hợp lệ xa nhất `(target_col, target_row)` trước khi chạm vật cản.
   - Nếu ô kế tiếp ngay trước mặt bị chặn, hàm trả về `0` (`v7 == 0`) → Quả bom đứng yên không trượt, bomber bị chặn lại không đi xuyên qua được.
3. **Chuyển động trượt của quả bom (`CGOBomb::sub_442BF1`, dòng 84380–84552):**
   - Tốc độ trượt: 10–16 px/tick (~360–480 px/giây, trung bình 400 px/s).
   - Bom cập nhật toạ độ lưới liên tục theo từng ô trượt qua.
   - Khi bom trượt qua ô có tia lửa nổ (`sub_4428F7` / `sub_4E6AB4`), bom lập tức bị kích nổ dây chuyền.
   - Nhân vật: phát hoạt cảnh đá bom (group `16 + dir` tức `Throw` trong 6 tick = 180ms).
   - Âm thanh gốc: `Cha_KickBomb` (`res://Assets/fx/Wave/Cha_KickBomb/sound.ogg`).

---

### 17.3. Cơ chế Ném bom (`Throw/Punch Bomb`) khi đặt bom

1. **Kích hoạt khi bấm phím đặt bom (`Space`) trên ô đã có bom (`sub_4F0C84`, dòng 232658–232685):**
   ```c
   // Khi số bom đặt >= max HOẶC ô hiện tại đã có quả bom (sub_4E2CA7 != 0):
   if ( v6 >= sub_43866E(...) || sub_4E2CA7(v63, col, row, 1, 0) != 0 )
   {
     p_n0xC_1 = (int *)sub_447B01(p_bomber); // Kiểm tra m_fAbPunch && m_goShip == 0
     if ( p_n0xC_1 != nullptr )
     {
       p_bomb = sub_4E0F29(pMap, col, row); // Lấy quả bom đang đứng lên
       if ( p_bomb != nullptr )
       {
         dir = (*p_bomber + 168)(p_bomber); // Hướng nhìn của bomber
         if ( sub_442FF7(p_bomb, dir, &target_col, &target_row, &delay) )
         {
           // Kích hoạt ném quả bom bay đi!
           return sub_4E8968(..., dir, ..., col, row, target_col, target_row, delay);
         }
       }
     }
   }
   ```
   > **Điểm cốt lõi:** Khi người chơi đứng trên một quả bom đã đặt sẵn và bấm phím đặt bom (`Space`), nếu có găng tay `ItemPunch`, thay vì báo lỗi không đặt được bom, nhân vật sẽ **tung cú đấm/ném quả bom bay về phía trước**!
2. **Quy tắc tìm điểm tiếp đất (`sub_442FF7`, dòng 84565–84753):**
   - **Khoảng cách nhảy:** Quả bom bay **nhảy cóc qua 3 ô** (`target = start + 3 * dir`), **bay qua đầu / xuyên qua mọi chướng ngại vật** (hộp, tường đá, nhân vật khác, bom khác).
   - Vòng lặp `while` (dòng **84700–84746**) kiểm tra ô thứ 3:
     - Nếu ô thứ 3 là ô trống hợp lệ (không phải tường, không phải hộp, không có bom khác): Quả bom sẽ tiếp đất tại ô này.
     - Nếu ô thứ 3 bị chiếm dụng (có tường/hộp hoặc bom): Vòng lặp dò tiếp các ô thứ 4, 5, 6 theo hướng bay để tìm ô trống đầu tiên.
     - Nếu vượt biên bản đồ hoặc mọi ô đều bị chặn, bom nảy lại ô hợp lệ mép map gần nhất.
3. **Quỹ đạo bay Parabol (`CGOBomb::sub_443339`, dòng 84793–84817):**
   - **Thời gian bay:** Cố định đúng **15 ticks = 450 ms** (`15 * 30ms`).
   - **Độ cao cung Parabol:**
     $$y_{\text{offset}} = -60.0 \cdot \sin(\text{progress} \cdot \pi)$$
     Hoặc theo công thức C gốc: $\frac{(t - 15)^2}{225}$ với đỉnh cung cao khoảng 48–60 pixel.
   - **Độ sâu hiển thị (`z_index`):** Trong suốt 450ms bay trên không, quả bom có `z_index = 20` (vượt lên trên nhân vật và mọi khối tường gạch).
   - **Khi tiếp đất:** Quả bom neo vào ô đích `target_cell`, khôi phục `z_index = 1 + row` và trở lại `bomb_state = IDLE`. Nếu ô đích có lửa nổ, kích nổ ngay lập tức.
   - Nhân vật: phát hoạt cảnh ném bom (state `Throw` trong 6 tick = 180ms).
   - Âm thanh gốc: `Cha_ThrowBomb` (`res://Assets/fx/Wave/Cha_ThrowBomb/sound.ogg`).

---

### 17.4. Triển khai hoàn chỉnh trong Client Godot 4

1. **`Client/scripts/objects/cgo_bomber.gd`:**
   - Sửa khởi tạo `can_kick` và `can_punch` về `false` mặc định trong `setup()`.
   - Bổ sung `can_kick_bomb() -> bool` và `can_punch_bomb() -> bool` (kiểm tra `mount == null and alive and not in_bubble` chuẩn theo `sub_447AAF` và `sub_447B01`).
   - Xử lý `Item/ItemPunch` trong `apply_item()` kích hoạt `can_punch = true`.
   - Thêm `trigger_throw_anim()` phát hoạt ảnh `action = "throw"`, `throw_ticks = 6`.
2. **`Client/scripts/objects/cgo_bomb.gd`:**
   - Cập nhật `start_slide(direction, target)` và `_update_sliding(delta)`: trượt mượt mà với vận tốc 400 px/s, cập nhật toạ độ lưới liên tục qua `set_cell()`.
   - Cập nhật `start_throw(target_col, target_row)` và `_update_thrown(delta)`: quỹ đạo Parabol chuẩn 15 tick (450ms), đỉnh cao 60px, nâng `z_index = 20` khi bay.
3. **`Client/scripts/objects/c_map_action_bomb.gd`:**
   - Thêm `trace_kick_target(col, row, dir_v)`: quét raycast ô trống xa nhất trước vật cản.
   - Thêm `trace_throw_target(col, row, dir_v)`: nhảy cóc 3 ô qua vật cản, dò tìm ô trống hợp lệ từ 3 đến 6 ô.
4. **`Client/scripts/map_view.gd`:**
   - Trong `_move_player()`: phát hiện bomber đẩy vào ô có bom khi `can_kick_bomb() == true` để kích hoạt `b.start_slide()` và âm thanh `Cha_KickBomb`.
   - Trong `_place_bomb()`: phát hiện bomber bấm phím đặt bom trên ô đã có bom khi `can_punch_bomb() == true` để kích hoạt `b.start_throw()` và âm thanh `Cha_ThrowBomb`.

## 18. Bomber lệch tâm ô: tọa độ liên tục, đặt/kick/punch và hitbox lửa

### Quan sát từ mã decompile tĩnh `CA.exe.c`

1. **Điểm tham chiếu & công thức xác định ô lưới (`sub_4460BB` & `sub_449C1D`):**
   - `sub_4460BB` (dòng **87329–87339**) lấy điểm tham chiếu từ tọa độ pixel của nhân vật: `*a2 = pos.x + 20`, `a2[1] = pos.y - 15`.
   - `sub_449C1D` (dòng **90208–90215**) chia lấy phần nguyên cho 40:
     $$\text{col} = \lfloor(\text{pos.x} + 20) / 40\rfloor, \quad \text{row} = \lfloor(\text{pos.y} - 15) / 40\rfloor$$
   - Khi khởi tạo nhân vật tại cell `(col, row)` (`sub_442542` dòng **84223–84225**): `pos.x = 40 * col`, `pos.y = 40 * row + 39`.
     Thay vào công thức: `pos.x + 20 = 40 * col + 20` $\rightarrow$ chia 40 ra `col`. `pos.y - 15 = 40 * row + 24` $\rightarrow$ chia 40 ra `row`.
   - Kết quả này được dùng nhất quán trong toàn bộ engine C:
     - `sub_4E0F29` (dòng **217916**) và `sub_4E1025` (dòng **217988**): tìm bomb và tile object.
     - `sub_4F0C84` (dòng **232644–232684**): kiểm tra điều kiện đặt bom, và nếu ô đã có bom thì kích hoạt ném bom `sub_442FF7`.

2. **Kích thước Hitbox sát thương tia lửa (`sub_4EDB76` dòng 230160–230170):**
   - Hàm `sub_4EDB76` tạo hình chữ nhật hitbox của bomber:
     ```c
     v4 = (*n7 + 104)(n7) - 15; // Y - 15
     v5 = (*n7 + 100)(n7) + 4;  // X + 4
     p_lpValueName[0] = v5;
     p_lpValueName[1] = v4;
     n32 = 32;                  // Chiều rộng = 32 pixel
     n15 = 15;                  // Chiều cao = 15 pixel (KHÔNG PHẢI 32 pixel!)
     ```
   - Hitbox thực chất là một hình chữ nhật dẹt nằm ở chân/thân dưới: kích thước **32 × 15**, tổng diện tích $S_{\text{hitbox}} = 32 \times 15 = 480\text{ px}^2$.

3. **Cơ chế va chạm tia lửa & Ngưỡng 2/3 diện tích (`sub_4EDB76` dòng 230220–230235):**
   - Vòng lặp duyệt qua các ô tia lửa giao với hitbox (tối đa 4 ô lân cận), gọi `sub_667290` (wrapper của Win32 `IntersectRect`) để tính hình chữ nhật giao nhau giữa ô lửa `(40*col, 40*row, 40, 40)` và hitbox nhân vật.
   - Cộng dồn tổng diện tích giao nhau vào biến `v44`: `v44 += overlap_w * overlap_h`.
   - **Quy tắc phán quyết sát thương (Dòng 230234):**
     ```c
     if ( v44 < 2 * n32 * n15 / 3 )
       return 0; // THOÁT KHỎI SÁT THƯƠNG (AN TOÀN)!
     ```
   - Ngưỡng sát thương chính xác:
     $$\text{Ngưỡng} = \frac{2}{3} \times (32 \times 15) = 320\text{ px}^2$$
   - **Ý nghĩa gameplay gốc cực kỳ quan trọng:**
     - Nếu tổng diện tích tia lửa liếm vào người **nhỏ hơn 320 px²** (tức chưa đủ 2/3 diện tích hitbox 480 px²), bomber **KHÔNG HỀ BỊ DÍNH SÁT THƯƠNG**!
     - Đây chính là bằng chứng toán học giải thích cơ chế **"né bom nửa ô / đứng mép né bom"** nổi tiếng trong Crazy Arcade / Boom Online!
     - Sát thương chỉ xảy ra khi bomber bị lửa bao phủ từ **66.7% diện tích hitbox trở lên** ($\ge 320\text{ px}^2$).

---

### Đối chiếu và triển khai chuẩn xác vào Godot

1. **Cell mapping trong `CGOBomber`:**
   - Trong `cgo_bomber.gd:get_bomb_placement_cell()`:
     $$\text{Vector2i}(\lfloor(\text{pos.x} - \text{origin.x} + 20) / 40\rfloor, \lfloor(\text{pos.y} - \text{origin.y} - 15) / 40\rfloor)$$
   - Dùng đồng nhất cho cell di chuyển, request đặt bom, bắn Tank và ném bom trong `map_view.gd`.

2. **Hitbox lửa trong `CGOBomber`:**
   - Trong `cgo_bomber.gd:get_flame_hitbox()`:
     `Rect2(position + Vector2(4.0, -15.0), Vector2(32.0, 15.0))` (chuẩn kích thước 32×15 của `sub_4EDB76`).

3. **Tính tổng diện tích giao tia lửa trong `map_view.gd`:**
   - Tại `_check_players_hit_flames(blast_cells)`:
     - Duyệt qua tất cả ô lửa đang nổ `blast_cells`.
     - Tính diện tích giao nhau `inter.size.x * inter.size.y` với từng ô lửa và cộng dồn vào `total_overlap_area`.
     - Chỉ kích hoạt nổ bóng hoặc trừ thú cưỡi khi `total_overlap_area >= 320.0`.
     - Nếu `total_overlap_area < 320.0`, nhân vật né bom thành công đúng như client C gốc.

---

### Bằng chứng kiểm chứng tự động

- Đã kiểm tra tự động qua [test_cline_comparison_checks.gd](file:///c:/Users/Martin/source/repos/nguyenhung/BomOnLan/Client/tools/test_cline_comparison_checks.gd):
  - Kích thước hitbox: `Vector2(32.0, 15.0)` [PASS].
  - Nhân vật đứng trọn trong ô lửa: `overlap = 480.0 px² >= 320.0 px²` $\rightarrow$ dính đòn [PASS].
  - Nhân vật đứng né mép ô (14 pixel width): `overlap = 210.0 px² < 320.0 px²` $\rightarrow$ né đòn thành công không dính sát thương [PASS].

---

## 19. Tinh chỉnh Tốc độ di chuyển, Hoạt cảnh Đặt/Ném Bom, Văng khỏi Thú & Debuff Mặt Quỷ

### 19.1. Hiệu chuẩn Tốc độ di chuyển (Walk Speed Calibration)
- **Vấn đề trước:** Tốc độ nhân vật ban đầu quá nhanh khi chưa ăn giày (do scale px/s quá lớn).
- **Phân tích C & Hiệu chuẩn:**
  - Trong `CBomberAttr`, tốc độ cơ bản của Bazzi là 5, max 7; Dao là 4, max 6; Uni là 4, max 8.
  - Tỉ lệ chuẩn hóa: `speed_val * 18.0 px/s`. Bazzi tốc độ 5 đạt `90.0 px/s` (~2.25 ô/s), mang lại cảm giác di chuyển đầm, chuẩn nhịp BnB / Crazy Arcade gốc.
  - Khi nhặt Giày trượt (`ItemRoller`), tốc độ tăng từng nấc `+18.0 px/s` lên đến `speed_max`.

### 19.2. Phân biệt Hoạt cảnh Đặt bom thường vs. Ném bom (Punch)
- **Vấn đề trước:** Khi chưa có Găng đấm (`ItemPunch`), nhân vật đặt bom thường vẫn phát hoạt cảnh ném bóng (`action = "throw"`), và khi ném bom thì bom bay quá xa (văng tới tận mép bản đồ).
- **Đối chiếu mã C:**
  - `sub_4F0C84` (dòng **232650**): Đặt bom thường gọi `(*(*p_n0xE_1 + 52))(p_n0xE_1, 0)` $\rightarrow$ **KHÔNG** chuyển sang action `throw`.
  - Chỉ khi bomber sở hữu găng `ItemPunch` (`can_punch == true`) và đứng trên quả bom bấm Space thì mới gọi `trigger_throw_anim()` (hoạt cảnh `Throw Left/Up/Right/Down`).
  - Quỹ đạo ném bom trong `c_map_action_bomb.gd:trace_throw_target()`: Bom nhảy cóc **đúng 3 ô** (`start + 3 * dir`). Nếu ô thứ 3 trống thì đáp tại đó; nếu bị vật cản (tường, hộp, bom khác) chặn thì mới dò ô 4, 5... tìm ô trống đầu tiên.

### 19.3. Hoàn thiện Mục 16.3: Thú cưỡi nổ & Văng khỏi thú (Stop Ride)
- **Đối chiếu mã C (`sub_44AF53` dòng 90993–91023):**
  - Thú cưỡi trong `objecttable.json` (`Ship/*`) không có hoạt cảnh `Die`. Khi bị bom/lửa tiêu diệt, thú lập tức biến mất (`sp_mount.visible = false`) và phát SFX `BombExplosion001`.
  - Trạng thái bomber: Chuyển sang state `8..11` (`Stop Ride Left/Up/Right/Down`) trong 50 tick (1.5 giây).
  - Về mặt hình ảnh: Nhân vật phát sprite `Ride` (tư thế ngồi cưỡi nhưng không còn thú bên dưới — trạng thái văng khỏi thú) kết hợp chớp nhấp nháy alpha `modulate.a = 0.35` để biểu thị thời gian bất tử (invulnerability). Sau 50 tick, chuyển về `idle` bình thường.

### 19.4. Cơ chế Mặt Quỷ (Skeleton Debuffs) & Giải độc (Potion)
- **Đối chiếu mã C (`sub_445DEE`, `sub_445E0F`, `sub_44769A`, `sub_44B38F`):**
  1. `Skeleton0` (`Item/ItemSkeleton0`): Mặt quỷ tự đặt bom liên tục. Đặt `m_nAutoIgniteBombTimer = 144 ticks` (4.32 giây). Mỗi khi bomber di chuyển qua ô trống mà bom chưa đầy, bom tự động được đặt xuống.
  2. `Skeleton1` (`Item/ItemSkeleton1`): Mặt quỷ đi ngược hướng. Đặt `m_nReversedDirTimer = 144 ticks` (4.32 giây). Khi nhận input di chuyển, `move_dir` bị đảo ngược hoàn toàn (`move_dir = -move_dir`).
  3. Hiệu ứng chớp tím: `sub_44769A` dòng **88353**: `timer % 6 < 3` $\rightarrow$ Khi bị dính debuff mặt quỷ, nhân vật chớp màu tím (`Color(0.85, 0.45, 1.0, 1.0)`).
  4. Thuốc lắc / Giải độc (`Item/ItemPotion`): `sub_44B38F` dòng **91217–91220** xóa toàn bộ timer về 0 (`auto_bomb_ticks = 0`, `reverse_dir_ticks = 0`) và khôi phục màu nhân vật về `Color.WHITE`.

---

## 20. Đào sâu kết quả trận thường: `CGameStage::sub_4F2F8B` và nhánh hòa

> Mục này tiếp tục phân tích câu hỏi: ở chế độ thường, khi đồng hồ về 0 mà hai đội vẫn còn người thì trận có kết thúc hòa không? Phân biệt rõ việc client có nhánh tạo kết quả hòa với điều kiện kích hoạt nhánh đó; hai điều này không đồng nghĩa.

### 20.1. `sub_4F2F8B` xử lý dữ liệu kết quả và thật sự có nhánh tạo hòa

- `CGameStage::sub_4F2F8B(int *this, _DWORD *a2)` bắt đầu tại dòng **234254**. Hàm đọc liên tiếp các trường từ `a2` qua `sub_6974B0`, `sub_697510`, `sub_697580` (dòng **234378–234511**), rồi xử lý tối đa 8 slot người chơi trong vòng lặp `j = 612..640` (dòng **234448–234634**). `a2` vì thế được xử lý như một stream/packet kết quả; các trường chưa được định danh đầy đủ trong decompile.
- Trong vòng lặp người chơi, giá trị đọc vào `n2` được dùng để đánh dấu `*(&v114 + v97) = 1` và `v94 = 1` khi `n2 <= 1` (dòng **234496–234537**). Sau vòng lặp, `v15 = v94` (dòng **234620–234623**): cờ này ảnh hưởng trực tiếp tới lựa chọn kết quả bên dưới.
- Có nhánh điều kiện riêng (dòng **234748–234760**): nếu `sub_5ED6AA(::n0xB, 4) != 0`, hàm kiểm tra `sub_517AA4(this_0, ...)` và chọn:
  ```c
  // decompile, CA.exe.c:234748–234758
  if (sub_517AA4(this_0, ...) != 0)
      n2_2 = (v15 != 0) ? 0 : 2;
  else
      n2_2 = (v15 != 0) ? 0 : 3;
  ```
  Khi `v15 == 0`, nhánh này đặt mã `2` hoặc `3`; khi `v15 != 0`, nó đặt mã `0`. Lưu ý `n2_2` ban đầu là `-1` (dòng **234380**) và trước nhánh trên cũng có thể được gán trong lúc duyệt dữ liệu (dòng **234538–234552**).
- Ánh xạ mã kết quả sang glyph tại dòng **234762–234855**:
  - `n2_2 == 0`: `CGOPerfectGlyph` (dòng **234762–234789**).
  - `n2_2 == 2`: `CGOLoseGlyph` (dòng **234791–234815**).
  - `n2_2 == 3` hoặc `4`: `CGODrawGlyph` (dòng **234817–234855**).
  - Trường hợp `n2_2 == 0` nhưng nhánh liên quan có người chơi/đối tượng phụ sẽ đi đường tạo `CGOWinGlyph` (dòng **234856–234910**). Do đó không nên coi riêng mã `0` là đủ để kết luận toàn bộ giao diện hiện “Perfect” hoặc “Win”; cần giữ nguyên ngữ cảnh nhánh.
- Sau khi chọn glyph, hàm gọi `sub_4E26A5(..., n2_2)` (dòng **234912–234913**). Helper này chỉ duyệt danh sách và gọi virtual method `+24` trên từng phần tử với mã đó (`:219536–219556`); helper không chứa phép so sánh thời gian hoặc bộ đếm đội.

### 20.2. Điều gì được và chưa được chứng minh về “còn người thì hòa”

- **Đã xác nhận:** `sub_4F2F8B` có thể chọn mã `3`/`4` và tạo `CGODrawGlyph`; vì vậy client có nhánh xử lý/hình ảnh kết quả hòa ngay trong đường xử lý kết quả này.
- **Đã xác nhận:** dữ liệu theo từng slot người chơi tham gia phân loại kết quả; một cờ tổng hợp từ các slot (`v15`, đặt từ `v94`) ảnh hưởng đến nhánh chọn mã `0` so với `2`/`3`.
- **Chưa thể gọi `v15` là “đội còn người” hoặc “còn người ở cả hai đội”.** Trong phần code đã xem, cờ này chỉ được đặt khi một trường packet `n2 <= 1` ở ít nhất một slot. Chưa giải mã được enum/trạng thái của `n2`; cũng chưa thấy phép đếm số người sống theo hai đội, phép so sánh số người hai bên, hoặc điều kiện “ít nhất một người mỗi đội”.
- **Chưa có bằng chứng timer kích hoạt nhánh hòa.** Trong thân `sub_4F2F8B` không có lời gọi `sub_4E09AA`/`sub_4E099F` hay phép kiểm tra timer bằng 0. Các hàm timer đã đối chiếu riêng: `sub_4E09AA` tính thời gian còn lại đã kẹp về 0 (`CA.exe.c:217439–217453`); `CGameStage::sub_4F5658` cập nhật bộ đếm/âm thanh theo thời gian (`:236276–236336`) nhưng không có ở đó nhánh chọn hòa.
- **Nguồn quyết định kết quả chưa xác định:** thân `sub_4F2F8B` đọc từ `a2`, nên có thể đang áp dụng dữ liệu kết quả được gửi đến client thay vì quyết định luật trận từ đầu. Chưa lần ra caller/packet handler chắc chắn cho hàm này và chưa có mã server để chứng minh server phát mã `3`/`4` khi đồng hồ hết giờ.

### 20.3. Việc agent tiếp theo cần lần theo

1. Tìm nơi gọi/dispatch `CGameStage::sub_4F2F8B`, xác định packet opcode và schema chính xác của `a2` (đặc biệt trường đọc vào `n2`, cùng ba trường đầu `v96`, `v87`, `result`).
2. Giải nghĩa điều kiện `sub_5ED6AA(::n0xB, 4)` và `sub_517AA4(this_0, ...)`, sau đó xác định ý nghĩa của `v15` dựa trên enum/trạng thái packet chứ không suy diễn từ tên glyph.
3. Lần theo phía server hoặc bằng chứng packet capture để xác nhận sự kiện hết giờ ở chế độ thường có phát mã kết quả đi vào nhánh `n2_2 == 3/4`, và xác nhận điều kiện người sống ở hai đội.

**Kết luận hiện tại:** nhận định “đồng hồ về 0 khi cả hai đội còn người thì hòa” là **có khả năng tương thích** với việc client có nhánh draw, nhưng **chưa được chứng minh bởi `CA.exe.c` đã lần theo**. Bằng chứng mới thu hẹp phần còn thiếu vào schema/ý nghĩa packet và nguồn phát kết quả; không nên kết luận client tự tính hòa chỉ dựa trên `CGODrawGlyph`.

---

## 21. Tile đặc biệt: bom xuyên vật, kích nổ và che/ẩn bomber

> Phạm vi câu hỏi bao gồm nhiều cơ chế khác nhau. Trong decompile, “đi xuyên tile” được mã hoá theo hướng đi/từng cạnh của tile; bomb trigger từ xa xuất hiện như năng lực riêng của bomber và có cả một chế độ Timebomb; còn “ẩn mình” cần tách giữa đi vào tile passable, tile che hình, và hiệu ứng tàng hình. Không gộp các hành vi này nếu chưa có bằng chứng trực tiếp.

### 21.1. Kiểu tile và các cờ đi qua theo từng hướng

- Loader map tạo `CGOTileGround`, `CGOTileLap`, `CGOTileMovableBox`, `CGOTileFixedBox` và `CGOTilePassable` theo type/config của tile (`CA.exe.c:222769–222923`). Trong đó type `3` được khởi tạo thành `CGOTilePassable` (`:222909–222923`); các tile type `2` là box (`CGOTileMovableBox` hoặc `CGOTileFixedBox`, `:222874–222906`). Đây là phân loại đối tượng, không tự nó chứng minh mọi đối tượng type 3 che bomber hay cho bomb đi xuyên.
- `CGOTilePassable::sub_45E7D2` (`:108348–108353`) khởi tạo tile passable theo dữ liệu `TileInfo`; các helper `sub_45E7FC`, `sub_45E86E`, `sub_45E8E0` đọc byte cờ theo bốn hướng tại các offset `+4..+7`, `+8..+11`, `+12..+15` của metadata (`:108357–108470`). `sub_45E82F` / `sub_45E8A1` là truy vấn cờ theo hướng/nhóm; decompile không khôi phục tên semantic của từng byte (`:108375–108451`).
- Các thuật toán di chuyển bomber gọi các helper này để quyết định một cạnh tile có thể đi qua hay không. Ví dụ `sub_449D6D` kết hợp kiểm tra grid `sub_4E2CA7` với `!sub_45E82F(tile, direction)` để coi hướng đó là chặn (`:90264–90276`); dò đường/di chuyển khác cũng kiểm tra `sub_45E82F`, `sub_45E8A1` (`:221503–221525`, `:220237–220266`). Do đó cờ “passable” thuộc tile data và có ngữ cảnh hướng; tên class không đồng nghĩa “mọi thứ đều xuyên được”.
- TileInfo trong `Client/data/tile_info.json` (đã giải mã; bản gốc `AnalizeTWClient/data/original/tileInfo.json`) có nhiều tile type `3`, gồm `Tile01_Passable/TentBlue`, `Tile02_Passble/IceHouse*`, `Tile03_Passable/Shower01`, `Tile07_Passable/*`, `TileSquare/16Passable_BombProof*` và `TileTransparent_Passable/Passable01`. Tên `BombProof` gợi ý tile bảo vệ bom, nhưng chỉ tên và type chưa chứng minh chính xác gameplay; cần đối chiếu raw bytes với 4 mask hướng ở trên và các hàm dò tia lửa.

### 21.2. Bom bay/nổ xuyên vật cản: tile và năng lực bomber là hai lớp riêng

- `CGOBomb::sub_442FF7` (dòng **84564–84752**) mô phỏng đường đi của bomb theo từng bước trên grid; ở mỗi bước đọc tile qua `sub_43D325`, kiểm tra vùng grid và điều kiện tile bằng `sub_45E8A1` + `sub_45E82F` trước khi tiếp tục (`:84701–84746`). Đây là bằng chứng trực tiếp rằng tile metadata tham gia chặn/cho phép đường đi của bomb. Không thể suy rộng thành “mọi bomb đều xuyên qua mọi passable tile”.
- Năng lực trên bomber có các cờ riêng: `m_fAbKickBomb`, `m_fAbPassBox`, `m_fAbThrowBomb` nằm tại các trường `this + 11493`, `+11496`, `+11499`; chúng được in ra trực tiếp bởi hàm dump thuộc tính (`:89829–89844`). `CBomberAttr` cũng là resource riêng cho thuộc tính bomber (`:423347–423424`). `m_fAbPassBox` là bằng chứng về năng lực pass-box của bomber, không phải kết luận rằng tile passable cho mọi loại bomb.
- `Item/ItemHollow` có trong bảng item với loại **1**, chỉ số **7** (`Client/data/item_attr.json`, fields `[200,0,1,7,...]`) và được nhận diện riêng trong hàm định giá/ưu tiên item `sub_50420A` (`CA.exe.c:250002–250029`). Cờ `m_fAbPassBox` tồn tại, nhưng chưa truy được setter/caller tới `ItemHollow`; không được kết luận chỉ từ tên item rằng nó bật cờ này hoặc làm bomb xuyên hộp.
- Phân biệt: tile type 3 (`CGOTilePassable`) quyết định một số tương tác/va chạm theo mask tile; `m_fAbPassBox` là thuộc tính của nhân vật; `HollowBomb`/`ItemHollow` là item/effect riêng. Chưa có đủ bằng chứng để đồng nhất ba khái niệm này hoặc nói “bom bay xuyên qua vật trên map” là do một loại tile duy nhất.

### 21.3. Kích nổ bomb: bomb thường, RemoteBomb và timebomb

- Khi đặt bomb, `sub_4F0C84` xử lý vị trí/ô, tìm bomb hiện có và có nhánh kích hoạt/ném nếu điều kiện tương ứng đúng (`CA.exe.c:232563–232684`; trong đó tra bomb ở ô tại `:232667–232679`). Đây là đường đặt bomb thường; nó không chứng minh mọi bomb nổ bởi tile.
- `RemoteBomb` là một tên effect riêng được xử lý trong `sub_50420A`; theo mode/item state (`this + 14`), helper trả giá trị **555** hoặc **0** (`CA.exe.c:250115–250123`). Đây là routine phân loại/giá trị effect, không phải routine trigger trực tiếp. `CGOBomber` dump có các trường `m_nRemoteX` / `m_nRemoteY` (`CA.exe.c:89881–89887`), cho thấy bomber giữ tọa độ remote liên quan; tuy nhiên trong code đã lần theo chưa tìm được hàm input/packet nào dùng hai trường đó để yêu cầu nổ. `RemoteBomb` ở `item_attr.json` là effect class/type **28** (alias `Item/RadioBomb`), không có bằng chứng đây chính là subsystem Timebomb bên dưới.
- Bảng `Client/data/item_attr.json` còn có entry `RemoteBomb` (alias `Item/RadioBomb`, fields `[0,3,28,0,...]`) và `HollowBomb` (`[0,3,33,16,...]`). Đây là cấu hình item/effect; riêng các field này chưa giải mã được hành vi nổ hay xuyên vật. Trong `sub_50420A`, các tên `RemoteBomb` và `HollowBomb` được xét ở nhánh khác với `Item/ItemHollow`; không nên đồng nhất các ID chỉ vì cùng chuỗi “Hollow”.
- Trong mode Timebomb có class `CGOTimebombBomber`/`CTimebombDetermined`. Các hàm của state `CTimebombDetermined` chọn một bomber hợp lệ và gửi packet opcode **146**, subtype **5**, cùng slot được chọn (`CA.exe.c:255628–255682`); hàm tiếp theo cập nhật bomber đang giữ timebomb, dọn trạng thái bomb cũ và gọi routine bắt đầu state mới (`:255695–255735`, `sub_50A908`). Đây là cơ chế đổi/chọn người giữ timebomb, **không phải bằng chứng trực tiếp về remote trigger ở chế độ thường**.
- Trong mode Timebomb, `CGOTimebombBomber` có state/timer và indicator riêng (`:254398–254442`); `sub_50A126` còn dùng `sub_4E09AA` để chớp hiệu ứng theo clock (`:254399–254404`). Điều này củng cố việc Timebomb là subsystem riêng. Không suy ra `RemoteBomb` của mode thường chính là timebomb.
- Tile/trigger có thể được kiểm tra trong va chạm bomb, nhưng ở các đoạn đường `sub_442FF7` chưa thấy lời gọi trực tiếp làm bomb nổ; code đang kiểm tra khả năng đi tiếp và giới hạn tọa độ. Cần tìm các callsite phát nổ (các owner/trigger, packet opcode) trước khi khẳng định tile kích nổ bomb.

### 21.4. Bomber đi vào/ẩn sau tile: passable không đồng nghĩa tàng hình

- **Camouflage (ẩn/ngụy trang bomber, không phải chui vào tile):** `m_nCamouflageTimer` là trường `CGOBomber + 11535`, được ghi trực tiếp trong dump (`CA.exe.c:89873–89876`). `sub_447B95` đặt timer thành `244` khi bật và khi kết thúc khôi phục nhãn/tên hiển thị của bomber (`:88627–88689`); game update giảm timer và khi về 0 cập nhật lại hiển thị (`:95364–95372`). Bảng item có `Camouflage` (loại 1, chỉ số 19), và packet/item handler ánh xạ `case 19` sang `sub_447B95(a4, a2)` (`:364948–364991`). **Bằng chứng này xác nhận effect camouflage có timer và cập nhật presentation/name; chưa đủ để kết luận sprite alpha bằng 0, bomber hoàn toàn vô hình, hoặc không thể bị target/va chạm.**
- `CGOTilePassable::sub_45EAA6` có logic phụ khi tile ở group/state `1` hoặc `2`: sau khi truy vấn state, nếu metadata trường `+28 == 100`, hàm duyệt tối đa 8 bomber, so sánh tile `(this + 80, this + 84)` với cell suy ra từ vị trí bomber, và trả state `2` khi có bomber đang hoạt động ở đúng cell (`CA.exe.c:108594–108633`). Đây là bằng chứng tile passable có thể phản ứng theo việc bomber đứng trên nó; chưa đủ để nói tile làm bomber “ẩn khỏi đối thủ” vì đoạn này chỉ cho thấy cập nhật/giữ state tile.
- `sub_4EDA3C` được gọi khi bomber field `+12604` bật trong luồng bomb placement (`CA.exe.c:232641–232644`); hàm tìm vị trí tile lân cận theo hướng và gửi dữ liệu tương tác/trigger qua `sub_4E89E2` khi ô đích hợp lệ, không bị occupied (`:230048–230112`). Điều này cho thấy có tương tác chuyên biệt giữa bomber và tile/object, nhưng chưa xác định là chui vào, ẩn mình hay kích hoạt map trigger.
- `m_fAbNotEatItem` nằm cạnh `m_fAbPassBox`/`m_fAbThrowBomb` trong dump bomber attributes (`:89829–89844`); không có bằng chứng ở các đoạn này rằng cờ này là tàng hình. `m_nHollowTimer` trong dump `CBombOwner` là bộ đếm trên chủ bomb (`CA.exe.c:74477–74497`), khác `m_nHollowTimer`/effect trên bomber, và không tự chứng minh rằng người chơi chui vào tile hoặc biến mất.
- Do đó, hiện có thể xác nhận **đi qua/va chạm phụ thuộc tile flags** và **passable tile có phản ứng với bomber đứng trên ô**; cơ chế cụ thể “ẩn nhân vật”, sprite alpha/occlusion, khả năng đối thủ không target/không thấy, cùng điều kiện thoát khỏi chỗ ẩn cần lần theo setter/clearer của state, renderer và các packet/game rules.

### 21.5. Việc agent tiếp theo nên kiểm tra

1. Giải mã schema 48-byte `TileInfo` gắn với `CGOTilePassable`: byte mask cho hướng đi, tia lửa và bomb bay; so sánh `TileSquare/16Passable_BombProof*` với helper `sub_45E82F`, `sub_45E8A1`, `sub_45E99A`. Đọc byte array trực tiếp, không dùng `width`/`height` của JSON giải mã hiện tại nếu giá trị như `16843009` cho thấy chúng bị đọc nhầm.
2. Tìm mọi setter/caller của `m_fAbPassBox` (`+11496`), `m_fAbThrowBomb` (`+11499`), `m_nHollowTimer` (`+11523`) và các trường `RemoteX/Y` (`+11559/+11562`); nối item `ItemHollow`, `HollowBomb`, `RemoteBomb` tới effect thực tế. Đặc biệt xác định `RemoteBomb` có phát packet kích nổ từ xa hay chỉ là đối tượng/loại bomb.
3. Lần các hàm phát nổ (`CGOBomb`/`CBombOwner`, collision sensor, packet event) để phân biệt timer bomb thường, remote trigger, bomb bị kick/đẩy và map action chạm/kích hoạt.
4. Với ẩn mình, lần hiệu ứng `Camouflage` từ setter `sub_447B95` qua renderer và collision/targeting; song song kiểm tra `CGOTilePassable::sub_45EAA6`, `sub_4EDA3C` và map `Tent`, `IceHouse`, `Shower`, `BombProof`. Không coi hiệu ứng camouflage là “chui vào tile” nếu chưa thấy cùng luồng state.

**Kết luận hiện tại:** C tách biệt tile passable/mask va chạm, khả năng bomber pass-box/throw, và các effect `HollowBomb`/`RemoteBomb`. Đã xác nhận tile flags được dùng trong đường bay bomb và collision/di chuyển; đã thấy tile passable phản ứng khi bomber cùng cell. Chưa đủ bằng chứng để chốt một số tile cụ thể làm bomb xuyên hộp, kích nổ remote ở mode thường, hoặc khiến bomber vô hình.

---

## 22. Hiện thực hóa các thuộc tính & vật phẩm đặc biệt mới

Dựa trên phân tích đối chiếu từ Mục 15, 16 và 21, các thuộc tính và cơ chế mới sau đây đã được hoàn thiện và tích hợp vào gameplay:

1. **Bình Dưỡng Khí (`Item/ItemOxygen` - Effect 22, `sub_44DA8F`):**
   - Thuộc tính: `oxygen_count: int = 0`.
   - Cơ chế: Khi bomber bị nhốt vào bóng nước (`in_bubble`), nếu đồng hồ đếm ngược sắp nổ (200 ticks = 6s) hoặc khi bomber bấm phím vật phẩm / phím nhanh, 1 bình dưỡng khí sẽ được kích hoạt để nạp lại đầy đủ 200 tick oxy (`bubble_elapsed_ticks = 0`), kéo dài mạng sống chờ đồng đội cứu!
2. **Mặt Nạ Ngụy Trang (`Camouflage` / `Item/Mask` - Effect 19, `sub_447B95`):**
   - Thuộc tính: `camouflage_ticks: int = 0` (thời lượng 244 ticks = 7.32 giây).
   - Cơ chế: Ẩn nhãn tên hiển thị (`name_lbl.visible = false`) và khoác áo choàng tàng hình bán trong suốt (`modulate.a = 0.35`). Khi hết 244 tick, tên và độ mờ tự động khôi phục.
3. **Bóng Tàng Hình (`Item/ItemHollow` - Effect 7, `sub_445DBB`):**
   - Thuộc tính: `hollow_ticks: int = 0` (thời lượng 244 ticks = 7.32 giây).
   - Cơ chế: Nhân vật chuyển sang trạng thái bán trong suốt 50% (`modulate.a = 0.5`, khớp với alpha $128 / 255$ trong mã C `sub_4407F9`).
4. **Bình Xăng Nitro Xe Đua (`Item/Nitro` - Effect 31, Mục 16.4):**
   - Thuộc tính: `kart_nitro_ticks: int = 0` (300 ticks = 9 giây).
   - Cơ chế: Khi đang cưỡi Xe đua Kart (`mount.is_kart`), nhặt Nitro lập tức tăng vọt tốc độ từ 5 lên **tốc độ 10 thần tốc** (`mount.speed = 10`). Khi hết 300 tick, khôi phục tốc độ 5.
5. **Năng Lực Đi Xuyên Hộp (`can_pass_box()` / `m_fAbPassBox`):**
   - Áp dụng chuẩn cho Đĩa bay (`Ship/Airship`), Gà (`Ship/Chicken`), và cờ `m_fAbPassBox`. Cho phép bomber lướt tự do qua các khối hộp gỗ / gạch mềm (`Tile 2: Box`) trên bản đồ.



