# Kế hoạch lên store – Brickbound Hero

Claude cập nhật ngày 15/11/2026 trên nhánh tích hợp `core/release-and-act3` (`58` màn, 4 đoạn bản đồ): **`.godot/imported` = 127.752.566 byte (121,83 MiB / 127,75 MB thập phân, 2.070 file)** — đạt mục tiêu `< 150 MB` (`< 143 MB`).

## 1. Hiện trạng

**Đã có, chơi được (cập nhật tích hợp Giai đoạn A + B):**
- Lõi nối ô, ô đặc biệt, hợp thể, dây chuyền; cơ chế **Hồi 3** (tay không, rễ cây, kẹo, gai, lửa, khóa màu, quái tách đôi, ô chiêu thứ hai, bảng khuyết `pyramid` / `u` / `twin_islands`).
- Trận đánh theo lượt, tuyệt chiêu, vật phẩm, thời tiết; bản đồ **4 đoạn** (`segment_01..04`, `ambience_g3.json`), lò rèn (khung chữ `SafeArea`, ô chiêu 1–2, nhãn `"Sắp có"` cho tính năng sau), truyện tranh **5 chương** (`chapter_01..05`).
- **58 màn hoàn chỉnh** (`data/levels/level_001.tres`–`level_058.tres`): mở đầu, hồi 1 Trại Orc, hồi 2 Đầm lầy, hồi 3 Rừng đen & nhà ba phù thủy.
- Hiệp sĩ đủ **6 bộ đồ + tay không (`unarmed`)**, chỉ giữ bộ `fresh_*` ở khung **288×288** (Basis Universal `mode=4`, `q=0.65`), bỏ `bruised_*`/`battered_*` (236 file) và thư mục `hero_iron/` thừa; mọi ảnh PNG còn lại dùng Lossy WebP (`mode=1`, `q=0.80`).
- Lớp vỏ di động (`MobileShell`): biểu tượng app & màn hình khởi động (`app_icon_1024.png`, `splash_1080x1920.png`), ngăn xếp nút Back Android, `SafeArea` tai thỏ, `PauseDialog`, `SettingsDialog` (âm thanh, nhạc nền `Bgm`, rung `Haptics`, xóa dữ liệu), `ComingSoonDialog` cuối màn 58, tự lưu khi ẩn app.

**Đo dung lượng `.godot/imported` sau tối ưu (`tools/sprites/optimize_build_size.py`):**

| Hạng mục | Cấu hình | Số file gốc / Kết quả |
|---|---|---|
| Clip nhân vật & FX đánh (`characters/**/anim/`, `fx/combat/anim/`) | Khung **288×288**, Basis Universal (`mode=4`, `high_quality=false`, `q=0.65`) | `329` sheet (`327` sheet nhân vật co 1 lượt từ `512→288`, `35` `anim.json`) |
| Toàn bộ PNG còn lại (`tiles`, `board`, `fx`, `bg`, `story`, `ui`, ảnh tĩnh nhân vật) | Lossy WebP (`mode=1`, `q=0.80`), giữ nguyên `tiles` `128×128` | `703` file |
| Dọn ảnh thừa | Xóa đệ quy `bruised_*`/`battered_*` + `hero_iron/` (giữ `anim/iron/`) | `236` file thừa đã xóa |
| **Tổng `.godot/imported` sạch** | Tái tạo sạch bằng `Godot --headless --import --path .` | **127.752.566 byte (121,83 MiB / 127,75 MB, 2.070 file)** |

## 2. Cách phát hành: ra từng phần

Làm đủ 100 màn còn khoảng 64 màn, 35 quái mới, công chúa chơi được, 4 bộ gạch, 4 nền và 4 chương truyện. Đợi xong hết mới lên store thì quá lâu. Đề xuất:

1. **Bản thử kín** (màn 1–36) lên Google Play (closed testing) và TestFlight càng sớm càng tốt.
   - Tài khoản Google Play cá nhân mới phải có **12 người thử trong 14 ngày** mới được phát hành công khai, nên phải bắt đầu đồng hồ này sớm.
2. Trong lúc thử kín, làm tiếp **hồi 3 Rừng đen** (màn 37–58).
3. **Ra mắt công khai với màn 1–58**, kết thúc ở cú lật của ba mụ phù thủy, kèm thông báo "còn tiếp".
4. Hồi 4, 5, 6 ra dần thành các bản cập nhật.

## 3. Việc cần làm

### Giai đoạn A: bản thử kín & hạ tầng phát hành (đã xong phần code/art)

| Việc | Ai | Trạng thái | Ghi chú |
|---|---|---|---|
| A1 Giảm dung lượng: khung 288, Basis Universal, WebP cho mọi ảnh khác, bỏ `bruised`/`battered` & `hero_iron` | Claude | **Hoàn tất** | `127.752.566` byte (`121,83 MiB`) `< 150 MB` |
| A2 Cấu hình xuất Android / khóa ký app & phát hành | Bạn | Chờ thiết bị / keystore | Đã gắn icon `1024×1024` & splash `1080×1920` trong `project.godot` |
| A3 Nút Back, lưu khi app bị ẩn, vùng an toàn tai thỏ, màn tạm dừng | Claude | **Hoàn tất** | `MobileShell`, `SafeArea`, `PauseDialog` |
| A4 Màn hình Cài đặt: âm thanh, nhạc, rung, xóa dữ liệu chơi | Claude | **Hoàn tất** | `SettingsDialog`, `Bgm`, `Haptics`, `Sfx` |
| A5 Cuối chiến dịch (màn 58): bảng "sắp có"; tính năng chưa mở hiện `"Sắp có"` | Claude | **Hoàn tất** | `ComingSoonDialog` trên bản đồ & lò rèn |
| A6 Bot chơi hết **58 màn**, kiểm lỗi, cân lại vàng và độ khó | Claude | **Hoàn tất** | `tests/sim_balance.gd -- --campaign=58 --fights=40` |
| A7 Biểu tượng app, màn khởi động, ảnh và chữ trang store | Swarm art | **Hoàn tất** | `assets/ui/store/` |
| A8 Âm thanh và nhạc thật | Bạn chọn nguồn | Chờ | `Bgm` tổng hợp tạm chạy sẵn, sẵn sàng thay file nhạc |
| A9 Chính sách riêng tư, xếp hạng tuổi, mục An toàn dữ liệu | Bạn, Claude viết sẵn chữ | Chờ hồ sơ store | |
| A10 Chạy thử trên điện thoại thật, đo bộ nhớ và độ mượt | Bạn cài, Claude đọc log | Chờ chạy thiết bị | |

### Giai đoạn B: hồi 3 Rừng đen (màn 37–58)

| Việc | Ai | Trạng thái |
|---|---|---|
| Chế độ tay không, rễ cây, dấu chân, gai, kẹo, lửa, khóa màu, quái tách đôi, ô chiêu thứ hai, bảng khuyết | Claude | **Hoàn tất** |
| Dữ liệu màn 37–58, 4 đoạn bản đồ (`segment_04`, `nodes_g3.json`, `ambience_g3.json`), truyện Ch.4–5 | Claude + Swarm art | **Hoàn tất** |
| Hiệp sĩ tay không (`hero_rookie/anim/unarmed/`), `black_wolf` đủ clip | Swarm art | **Hoàn tất** |
| Hoàn thiện các bộ clip quái hồi 3 còn lại (sau mốc reset quota **03:06 giờ VN** / `2026-11-15T20:06:42Z`) | Swarm art | **Chờ đợt vẽ sau** (xem danh sách bên dưới) |

### Kết quả kiểm thử & mô phỏng cân bằng 58 màn

- **Kiểm thử tự động (`Godot 4.7.2 --headless`):**
  - `tests/run_tests.gd`: **179 passed, 0 failed** (bao gồm `test_act3.gd`, `test_character_clips.gd`, `test_tile_art.gd`, `test_campaign.gd`, `test_levels.gd`, `test_weather.gd`).
  - `tests/test_mobile_shell.gd`: **6 passed, 0 failed**.
  - `tests/forge_flow_smoke.gd`: **PASS (0 failures)**.
- **Mô phỏng 58 màn (`tests/sim_balance.gd -- --campaign=58 --fights=40`, tiến độ trang bị/vàng thực tế):**
  - Đã giới hạn lửa tự lan trong `scripts/core/link_game.gd` (mỗi lượt lan tối đa 1 ô khi tổng ô lửa `< 6`) để tránh bùng lửa theo cấp số nhân làm cháy sạch màn 52, 55, 58.
  - Tinh chỉnh thông số hồi 3 (`level_037`, `level_039`, `level_042`, `level_050`, `level_052`; `gingerbread_guard`, `gingerbread_mini`, `black_crow`, `black_cat`, `witch_elder`, `witch_middle`, `witch_youngest`, `witch_three_faced`) và bỏ dòng `shield =` trùng thừa trên 6 file quái hồi 3.
  - Kết quả hồi 0–2 (`1–36`): `SMART` **70%–100%** (trùm 18: **100%**, trùm 36: **100%**, màn khó 14: **93%**, màn khó 34: **60%**).
  - Kết quả hồi 3 (`37–58`):
    - Màn dạy / mục tiêu / thường (`37–41`, `48–49`, `51–56`): `SMART` **80%–100%** (`37`: **100%**, `39`: **88%** từ 60%, `51`: **98%**, `52`: **80%**, `53`: **100%**, `55`: **88%** từ 62%, `56`: **98%**).
    - Màn thưởng (`42`, `50`): **100%** (`38` và `47` vàng TB, mục tiêu 3 sao `45` và `50`).
    - Đoạn tay không (`43–47`): `43`: **85%**, `44`: **100%**, `45`: **93%**, `46`: **100%**, `47` (khó): **90%** (`RAND` 3%).
    - Màn khó `57` (`witch_youngest`): `SMART` **68%**, `RAND` **10%** (đúng khung `60–75% / 10–30%` của mục 10).
    - Trùm cuối hồi 3 `58` (`witch_three_faced`): `SMART` **73%**, `RAND` **10%** (đúng khung `65–80%` của mục 10).

### Danh sách ảnh quái hồi 3 cần hoàn thiện sau mốc reset quota (`03:06 VN`)

- **`dungeon_rat`** (`Chuột Ngục`, đợt 3): tách bản vẽ bị trùng chùm chìa khóa giữa `anim/fresh_hurt.png` và `anim/fresh_attack.png`, cộng thêm **3 clip thiếu** (`special`, `defeat`, `victory`).
- **`gingerbread_guard`** (`Lính Bánh Gừng`, đợt 3): vẽ thêm **4 clip thiếu** (`special`, `defeat`, `victory`, và clip tách đôi `split` 10 khung / 12 fps theo `docs/ideas/sprites/monsters_round3.md`).
- **`black_cat`** (`Mèo Đen`, đợt 3): đã có ảnh tĩnh gốc `fresh_idle.png`, `rig.json` và trang mẫu `black_cat_model.png`; cần vẽ bộ **6 clip động tác** trong `anim/` (`idle`, `attack`, `hurt`, `special`, `defeat`, `victory`) kèm `anim/anim.json`.
- **6 quái hồi 3 chưa vẽ trang mẫu & clip động tác** (hiện dùng khung tạm của `CharacterRig` khi vào trận):
  1. `gingerbread_mini` (Bánh Gừng Nhỏ — đợt 3)
  2. `black_crow` (Quạ Đen — đợt 3)
  3. `witch_elder` (Bà Cả — đợt 4)
  4. `witch_middle` (Bà Hai — đợt 4)
  5. `witch_youngest` (Bà Út — đợt 4)
  6. `witch_three_faced` (Mụ Già Ba Mặt — đợt 4)

### Giai đoạn C: ra mắt công khai

Ảnh chụp màn hình mới, video ngắn, mở hồ sơ phát hành sau 14 ngày thử kín.

## 4. Cần bạn chốt

1. **Tên gói app** (không đổi được sau khi lên store), ví dụ `com.<tên-bạn>.brickboundhero`.
2. **Kiếm tiền:**
   - (a) miễn phí hoàn toàn;
   - (b) trả tiền một lần;
   - (c) miễn phí, có quảng cáo xem để nhận thưởng.

   Kế hoạch 100 màn đã chốt "không có gì phải trả tiền mới qua được"; cả ba cách đều giữ được điều đó.
3. **Ngôn ngữ:** chỉ tiếng Việt, hay thêm tiếng Anh ngay từ bản đầu (thêm khoảng 1 tuần code + dịch).
4. **Âm thanh:**
   - (a) gói âm thanh miễn phí bản quyền CC0, ví dụ Kenney;
   - (b) mua gói trên itch.io hoặc Unity Asset Store;
   - (c) thuê người làm.

   Hai AI vẽ không làm được âm thanh.
