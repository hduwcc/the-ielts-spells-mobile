# Cửa hàng trang bị linh vật

Ngày kiểm tra: 2026-12-05.

## Trạng thái hiện tại

Đã khôi phục sprite toàn thân sau khi người dùng từ chối chất lượng ghép lớp.
Cả Spellie và Ignis có đủ chín tư thế. Mỗi lần trang bị một món; chọn món mới
thay món đang mặc. Danh hiệu được chọn độc lập. Phòng thử đồ không tự lưu
thay đổi, mua/trang bị/tháo vẫn dùng API ví hiện có và kiểm tra sở hữu.

- 144 WebP 512 × 512 nền trong suốt: 8 món × 2 linh vật × 9 tư thế.
- Bộ đang dùng: `assets/mascots/equipped/`, khoảng 8,35 MB.
- Món không thay mũ giữ mũ mặc định của Spellie; vương miện thay mũ.
- Thân/đồ được vẽ sẵn cùng tư thế, không ghép phụ kiện động lên thân.
- Renderer dùng cache theo kích thước hiển thị; hỗ trợ giảm chuyển động.
- Bản thử lớp, nguồn và báo cáo giữ riêng ở
  `../artifacts/mascot-layers/rejected-prototype/`, không đóng gói vào app.
- Đã rút phần API/model/migration V129 mới của bản thử khỏi mã đang dùng;
  không chạy rollback hay xóa dữ liệu trên database người dùng.
- Mua đồ/kim cương và các sửa bảo mật, XP, presence, PvP trước đó được giữ.
- Không thay đổi tài chính, hóa đơn hoặc thanh toán tiền thật.

## Vật phẩm

| ID | Kim cương |
| --- | ---: |
| SCHOLAR_HAT | 80 |
| FLAME_CAPE | 120 |
| CYBER_VISOR | 150 |
| ACADEMIC_QUILL | 140 |
| CROWN_85 | 200 |
| WING_AURA | 260 |
| STAR_STAFF | 300 |
| ARCHMAGE_ROBE | 330 |

Nguồn và prompt bộ cũ: `../artifacts/mascot-shop/final-manifest.json`.
Xuất lại: `python ../artifacts/mascot-shop/export_sprites.py` từ mobile.
Tư thế teacher/speaking dùng chung một tư thế theo loài.

## Kiểm chứng bản khôi phục

Log hiện tại nằm ở `../artifacts/mascot-layers/restored-*.log`.
Backend kiểm thử nguồn hiện tại dùng output riêng
`../artifacts/mobile-hardening/fullbody-restored/target`.

Backend QA trên điện thoại dùng bản full-body đã kiểm tra trước đó ở
`../artifacts/mobile-hardening/mascot-shop/target`, database QA mới cổng 55434 sao chép riêng ví thử nghiệm từ QA cũ,
giữ mũ, áo đã mua và 30 kim cương. QA cũ giữ nguyên; không repair migration. Cổng QA là 8082, không đụng backend 8081.
USB cần `adb reverse tcp:8082 tcp:8082`; APK QA dùng
`--dart-define=API_BASE_URL=http://127.0.0.1:8082/api/v1`.
Lệnh QA: `../artifacts/mobile-hardening/run-restored-phone-backend.ps1`.

Kết quả bản khôi phục:

- `dart analyze --fatal-infos`: không có lỗi/cảnh báo.
- `flutter test --no-pub`: 80 test qua, gồm giải mã đủ 144 sprite và layout.
- APK debug ARM64 build/cài thành công trên Vivo V2361A qua USB.
- Quan sát Home: linh vật sprite cũ hiển thị đúng. Chưa kiểm tra lại đầy đủ
  thao tác cửa hàng trên máy sau khôi phục vì người dùng chuyển ứng dụng.
- Kiểm tra trực tiếp nội dung APK: 144 ảnh equipped, 0 asset layers.
- Backend Maven verify nguồn khôi phục: 20 test qua, BUILD SUCCESS.
