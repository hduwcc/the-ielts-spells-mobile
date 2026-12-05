# The IELTS Spells Mobile Companion

Ứng dụng di động **The IELTS Spells Mobile Companion** được thiết kế theo triết lý **"Micro-learning & Habit Loop"** (Học vi mô 3-5 phút mỗi ngày & Xây dựng thói quen kiên trì). Ứng dụng đóng vai trò là người bạn đồng hành cùng Web Portal của The IELTS Spells.

---

## 1. Tính năng nổi bật đã hoàn thiện

1. **Quản lý phiên bản & Khởi động thông minh (App Versioning & Remote Config):**
   - Tự động kiểm tra phiên bản tại Splash Screen (`/public/mobile/version-check`).
   - Hỗ trợ **Force Update (Buộc nâng cấp)**, **Soft Update (Gợi ý cập nhật)** và **Maintenance Mode (Chế độ bảo trì)**.
2. **Habit & Streak Engine (Module 1):**
   - Ngọn lửa Streak động thể hiện số ngày học liên tục.
   - Lịch theo dõi trạng thái hàng tháng: Hoàn thành (`COMPLETED`) hoặc Bảo vệ chuỗi bằng Khiên băng (`FROZEN`).
   - Hệ thống **Khiên Đóng Băng (Freeze Shield)** đổi bằng 200 XP hoặc chuỗi 7 ngày.
3. **Đấu trường Mini-Games (Module 2):**
   - **Collocation Hunter (30s)**: Nối nhanh 2 nửa collocation học thuật Band 7.0+. Kích hoạt **Fever Mode x3.0** khi đạt chuỗi combo $\ge 10$.
   - **Grammar Detective (10s/câu)**: Săn lỗi ngữ pháp kinh điển trong các bài thi Writing thật, chạm trực tiếp vào từ bị lỗi để nhận giải thích chi tiết tức thì.
   - **Speed Vocab (5s)**: Phản xạ nghĩa từ vựng tốc độ cao. Trả lời dưới 1.5s nhận thêm **Speed Bonus (+5 XP)**.
4. **Sổ từ Thông minh & Spaced Repetition Flashcard (Module 3):**
   - Thuật toán lặp lại ngắt quãng 4 cấp độ: **MỚI HỌC (`NEW`) -> ĐANG ÔN (`LEARNING`) -> GẦN NHỚ (`REVIEWING`) -> ĐÃ THUỘC (`MASTERED`)**.
   - Thẻ lật 3D (3D Matrix Transform) hiển thị: Từ vựng, IPA, Ngữ cảnh Band 7.0+, Từ đồng nghĩa.
   - Bộ lọc thông minh theo **Trạng thái SRS**, **Band mục tiêu (6.5, 7.5+)** và **Nguồn lỗi sai từ Web (`WEB_READING`, `WEB_WRITING`)**.
5. **Luyện Quick Speaking AI (Module 4):**
   - Câu hỏi Part 1 hàng ngày kèm từ khóa gợi ý Band 7.0+.
   - Giao diện thu âm 1 chạm tích hợp **Sóng âm nhảy trực tiếp (Live FFT Waveform)**.
   - Đánh giá tức thì qua mô hình AI đa phương thức: Điểm phát âm, Điểm trôi chảy, Bản gỡ băng (transcript), Từ phát âm sai kèm phiên âm IPA & mẹo sửa, và bài mẫu nâng cấp Band 7.5+.
6. **Bảng Xếp Hạng Tuần & Vinh Danh (Module 5):**
   - Tab 1: **Cùng Lớp Học (`Course Leaderboard`)** - thi đua với các bạn cùng lớp học (`LR-2605-001`).
   - Tab 2: **Toàn Trung Tâm (`Global Leaderboard`)** - bảng vàng Top 50 toàn hệ thống.
   - Bục vinh danh Top 3 (Vàng, Bạc, Đồng) kèm huy hiệu vương miện.

---

## 2. Cấu trúc thư mục chuẩn Flutter Clean Architecture

```text
the-ielts-spells-mobile/
├── pubspec.yaml
├── analysis_options.yaml
├── android/
├── ios/
└── lib/
    ├── main.dart
    ├── core/
    │   ├── config/          # AppConfig (URL API theo môi trường, version info)
    │   ├── network/         # ApiClient (Dio) + MockData đầy đủ 100%
    │   ├── services/        # HapticService, AudioService
    │   └── theme/           # AppColors (Rose/Pink), AppTheme (Outfit Font)
    └── features/
        ├── app_version/     # SplashScreen, ForceUpdateDialog, MaintenanceScreen
        ├── habit_streak/    # StreakFlameWidget, StreakCalendarModal, FreezeShieldDialog
        ├── mini_games/      # CollocationHunter, GrammarDetective, SpeedVocab, GameHub
        ├── vocab_srs/       # Flashcard3DFlipWidget, SmartFilterBar, SrsDeckScreen, SrsCalculator
        ├── quick_speaking/  # LiveWaveformWidget, QuickSpeakingScreen, AiFeedbackSheet
        ├── leaderboard/     # PodiumTop3Widget, LeaderboardScreen
        └── home/            # HomeScreen tổng hợp thói quen ngày & điều hướng
```

---

## 3. Cách chạy ứng dụng

Backend local mặc định dùng cổng **8081**, prefix `/api/v1`. Android mặc định dùng `10.0.2.2` (chỉ dành cho giả lập); Flutter web và iOS simulator dùng `localhost`. Không có cờ `useMockApi`. Một số nội dung học có asset/cache offline; đăng nhập, đồng bộ và chấm nói AI vẫn cần dịch vụ thật.

### Android thật qua USB

Chuyển cổng backend từ điện thoại về máy phát triển bằng `adb reverse`, sau đó truyền URL khi chạy:

```bash
adb -s <device-id> reverse tcp:8081 tcp:8081
flutter run -d <device-id> --dart-define=API_BASE_URL=http://127.0.0.1:8081/api/v1
```

Hoặc dùng URL API trong LAN nếu backend cho phép kết nối từ mạng đó. HTTP local chỉ được bật trong Android **debug** manifest. Bản phát hành cần URL HTTPS thật, bao gồm `/api/v1`:

```bash
flutter build apk --release --split-per-abi --dart-define=API_BASE_URL=https://<api-host>/api/v1
```

Không dùng mặc định giả lập cho bản phát hành. Cấu hình ký release hiện vẫn dùng debug key; cần cấu hình khóa phát hành trước khi phân phối chính thức. Không đổi URL hay cấu hình backend/tài chính để chạy các kiểm tra giao diện.

### Kiểm tra độ ổn định

```bash
flutter pub get
flutter analyze
flutter test
flutter test test/mobile_stability_test.dart --dart-define=API_BASE_URL=https://qa.example.test/api/v1/ --plain-name="API supports build configuration"
```

`test/mobile_stability_test.dart` kiểm tra sáu màn hình ở 320/360 logical px, chữ 130%, cuộn trang chủ/thư viện, bàn phím đăng nhập/đăng ký, dừng thu âm khi app vào nền và thoát màn hình khi dừng thu. Các widget test dùng môi trường test và không chứng nhận microphone hoặc dịch vụ AI thật.

Kết quả kiểm tra trong đợt này: `flutter test` đạt **50/50**, `flutter analyze` không báo vấn đề; kiểm thử riêng URL API qua `--dart-define` cũng đạt.

APK debug cho integration test đã build thành công. Do dependency Android test dùng version động và tải mạng chậm, lần build local dùng `build/mobile-qa.init.gradle` để chọn runner 1.3.0, rules 1.2.0 và espresso-core 3.3.0 đã có trong cache; đây là cấu hình kiểm tra tạm, không thay đổi dependency của repository. Log tại `build/mobile-native-build.log`.

Lúc bắt đầu chạy APK, thiết bị Android từng được nhận diện không còn xuất hiện trong danh sách kết nối. Vì vậy **chưa có kết quả sáu luồng trên Android thật** trong đợt này; xem `build/mobile-device-run.log`. APK này chứa test runner, không phải bản phát hành cho người dùng.

Chạy sáu luồng giao diện trên Android theo [integration_test/README.md](integration_test/README.md). Các luồng này dùng màn hình thật và nội dung local, không tạo tài khoản hoặc gọi API nghiệp vụ.

### Đánh giá mobile ngày 04/12/2026

| Hạng mục | Hiện trạng / xử lý |
| --- | --- |
| Kết nối trên điện thoại | Đã thêm `API_BASE_URL` qua `--dart-define`; giữ mặc định local theo nền tảng và cho phép HTTP trong debug Android. |
| Thu âm | Chặn bắt đầu/dừng chồng nhau, chặn đổi đề trong khi thu/chấm, kiểm tra `mounted` sau thao tác async, hủy thu khi app vào nền thay vì tự gửi chấm. |
| Màn hình nhỏ/chữ lớn | Sửa tràn ngang phần chọn Accent trong onboarding; có kiểm thử hồi quy 320/360 px và chữ 130%. |
| Phiên bản ứng dụng | iOS gửi platform `IOS` thay vì luôn gửi `ANDROID`. |
| Điều hướng khởi động | Nút thử lại bảo trì mở Splash mới, tránh callback của màn đã dispose; đóng gợi ý cập nhật tùy chọn vẫn tiếp tục vào app. |
| Hiệu năng | Chưa có phép đo FPS, RAM, pin hoặc kiểm tra tải dài hạn; không suy ra tốc độ từ widget test hay build debug. |
| Offline | Nội dung đóng gói/cache hỗ trợ một phần; chưa chứng nhận đồng bộ khi mạng chập chờn hoặc khôi phục sau khi OS tắt tiến trình. |
| iOS | Thư mục hiện thiếu project/workspace Xcode và Podfile; cần hoàn thiện runner và kiểm thử trên macOS/iPhone. Chưa thể chứng nhận iOS. |
| Phát hành | Cần API HTTPS đúng môi trường, khóa ký release riêng và kiểm tra OAuth, quyền microphone, AI/backend bằng tài khoản QA. |

Phạm vi thay đổi là ứng dụng Flutter companion. Không thay đổi backend, giao diện web hay luồng tài chính, hóa đơn và thanh toán.
