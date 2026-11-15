# Ghi chú kiểm tra ảnh store (Stage A)

Tất cả 6 ảnh đích được tạo từ bản gốc trong `docs/ideas/store/raw/` và lưu vào `assets/ui/store/`, kiểm tra kích thước, kênh alpha, viền chroma-key `#00FF00`, và xem lại bằng mắt.

## Kết quả tự kiểm từng file

1. `assets/ui/store/app_icon_1024.png` (1024×1024, RGB đặc, 1,402,308 bytes)
   - Hiển thị hiệp sĩ Tân binh cười toe, tóc nâu bù xù, khăn choàng đỏ, kiếm gỗ chếch lên bên phải, khiên tròn ở góc dưới trái, phía sau là các ô gạch đỏ, xanh lá, vàng, tím phát sáng ấm.
   - Không bo góc, không kênh alpha, 4 góc đều là nền đặc.
   - Đã thu thử xuống 48×48 (`LANCZOS`): vẫn nhận ra rõ khuôn mặt, tóc, khăn đỏ, kiếm gỗ và các ô gạch màu phía sau.

2. `assets/ui/store/adaptive_fg_432.png` (432×432, RGBA nền trong suốt, 82,998 bytes)
   - Tách nền `#00FF00` từ `adaptive_fg_432_raw.png` bằng `tools/sprites/key_out.py` kèm khử ám xanh viền bóng đổ (`green_spill_px: 0`), thu phóng và căn giữa theo vòng tròn bao nhỏ nhất.
   - Kiểm tra vùng an toàn Android Adaptive Icon (đường kính 264 px, bán kính 132 px quanh tâm `(216, 216)`): bán kính lớn nhất của pixel có alpha > 0 là `130.55 px`, `0` pixel nằm ngoài vòng tròn 264 px (`pixels_outside_264px_circle: 0`).
   - Đã ghép thử lên `adaptive_bg_432.png` và cắt mặt nạ tròn 264 px: toàn bộ hiệp sĩ, tóc, mặt và kiếm gỗ nằm gọn, cân đối, không bị cắt mép.

3. `assets/ui/store/adaptive_bg_432.png` (432×432, RGB đặc, 276,056 bytes)
   - Cắt gọt nhẹ 20 px vào trong từ `adaptive_bg_432_raw.png` trước khi thu phóng `LANCZOS` về 432×432 để loại bỏ hoàn toàn các khe trắng li ti ở góc viền ngoài (`white_border_px: 0`), giữ nguyên cụm ô gạch đỏ, xanh lá, vàng, tím phát sáng ở tâm.

4. `assets/ui/store/splash_1080x1920.png` (1080×1920, RGB đặc, 2,508,266 bytes)
   - Cắt đúng tỷ lệ 9:16 từ `splash_1080x1920_raw.png` (giữ trọn phần trời trên cùng để chừa không gian tối đa) và phóng bằng `LANCZOS` lên 1080×1920.
   - Hiệp sĩ Tân binh đứng trên đường cỏ sáng trước lâu đài cổ tích, phần giữa trên (`y` 300–700) là nền trời thoáng để đặt `logo_title.png` không bị vướng. Đã ghép thử `logo_title.png` lên vùng trời này để kiểm tra độ tương phản và bố cục.

5. `assets/ui/store/feature_1024x500.png` (1024×500, RGB đặc, 876,538 bytes)
   - Cắt vùng `y = 24..696` (tỷ lệ chính xác 1024:500) từ `feature_1024x500_raw.png` và thu bằng `LANCZOS` xuống 1024×500 (không kéo giãn).
   - Hiệp sĩ vung kiếm bên trái, Tù Trưởng Orc bên phải, cụm ô gạch đang nổ tung ở giữa dưới; không bị cắt đầu kiếm hay chóp áo choàng; phần bầu trời giữa trên thoáng để đặt chữ tên game.

6. `assets/ui/store/logo_title.png` (900×360, RGBA nền trong suốt, 288,227 bytes)
   - Tách nền `#00FF00` từ `logo_title_raw.png` bằng `tools/sprites/key_out.py` kèm khử ám xanh viền bóng đổ (`green_spill_px: 0`), cắt sát vùng chữ+kiếm, giữ nguyên tỷ lệ và căn giữa trên khung 900×360 RGBA.
   - Đã kiểm tra chính tả từng chữ: **"Brickbound Hero"**, nét viền đậm, nổi khối vàng-cam, thanh kiếm gỗ chéo phía sau, không thêm chữ khác. Đã kiểm tra ghép trên nền tối và nền trời sáng: không còn viền xanh.
