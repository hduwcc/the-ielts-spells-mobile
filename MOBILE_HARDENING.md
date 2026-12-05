# Mobile hardening — 05/12/2026

## Bảo mật

- Supabase session và PKCE dùng FlutterSecureStorage. Migration từ SharedPreferences chỉ xóa bản cũ sau khi lưu bảo mật thành công.
- Refresh token dùng chung cho request đồng thời. Lỗi 500/timeout sau refresh không làm logout; response của phiên cũ không được áp dụng cho tài khoản mới.
- Bỏ lời gọi Gemini trực tiếp từ app. Dịch qua backend hoặc MLKit offline.
- Lỗi lưu notebook, claim achievement hoặc thao tác ví của tài khoản đăng nhập không giả lập thành công bằng dữ liệu local.

## PvP

Kết quả online chuyển sang backend xác nhận: ghép trận, một câu hỏi mỗi lần, kiểm tra lựa chọn/thứ tự/thời gian, tính điểm và chốt rank/gems đúng một lần. Không gửi đáp án đúng xuống client. Bot vẫn chạy local và không tự cấp điểm rank. Gems ở đây là vật phẩm game; không sửa luồng tài chính, hóa đơn hoặc thanh toán.

API dưới `/api/v1`, yêu cầu JWT và quyền thành viên trận:

| Method | Path | Request / hành vi |
| --- | --- | --- |
| POST | `/student/pvp/matches` | `{difficulty: EASY\|MEDIUM\|HARD, challengeId?: UUID}`; resume trận đang có hoặc vào hàng chờ |
| GET | `/student/pvp/matches/{id}` | Trạng thái hiện tại, chốt nếu hết giờ |
| POST | `/student/pvp/matches/{id}/answers` | `{index: int, option: string}`; retry cùng câu trả lời không cộng điểm lần hai |
| POST | `/student/pvp/matches/{id}/hint` | Tiêu thụ gợi ý nguyên tử, tối đa hai lần/trận; không lặp trên cùng câu |
| DELETE | `/student/pvp/matches/{id}` | Hủy chờ hoặc đầu hàng; `?cancelWaiting=true` chỉ hủy nếu chưa có đối thủ |
| GET / DELETE | `/student/friends/challenges/{id}` | Xem / hủy lời mời có kiểm tra thành viên và trạng thái |
| POST | `/student/friends/challenges/{id}/cancel` | Tương thích client cũ, cùng kiểm tra quyền/trạng thái với DELETE |
| POST | `/student/friends/presence` | `{activity: ONLINE\|OFFLINE\|IN_MATCH\|IN_PRACTICE\|BUSY}`; JWT quyết định chủ thể, trả 204 |
| POST | `/student/portal/activity` | `{eventId: UUID, gameType, score, maxCombo, timeSpentSeconds}`; trả receipt và summary XP do server xác nhận |
| GET | `/student/portal/mobile-activity-summary` | Tổng XP mobile, XP hôm nay, streak và ngày theo giờ Việt Nam; không thay GET activity calendar đang có |

Response trận gồm `id`, `status` (`WAITING`, `PLAYING`, `FINISHED`), `ranked`, điểm/combo hai bên, `index`, `lastCorrect`, `lockMs`, `remainingMs`, thời điểm bắt đầu và đối thủ. Khi đang chơi có `question` gồm từ/các lựa chọn, không có `correctMeaning`. Khi kết thúc có `victory`, `draw`, thống kê và `wallet` do máy chủ trả về. Không phân trang vì mỗi request là một trận. Người chưa xác thực nhận 401; người ngoài trận nhận 404; input sai nhận 400; trạng thái/thứ tự/cooldown không hợp lệ nhận 409. Endpoint cũ `POST /student/economy/pvp-result` trả 409, không chấp nhận boolean thắng do client tự khai báo.

Backend dùng bank từ asset Speed Vocab hiện có, resource `pvp/speed-vocab.json`. Khóa hàng trận đảm bảo chốt thưởng một lần; khóa ví theo thứ tự UUID cố định; cược lời mời được giữ và hoàn/chốt trong transaction. Khi cả hai mất kết nối, kết quả được chốt ở lần GET hoặc join tiếp theo, chưa có worker chốt chủ động.

## Đồng bộ dữ liệu

- Outbox tiến độ có ID riêng và khóa ghi tuần tự. Chỉ xóa các ID máy chủ đã nhận; cập nhật thêm trong lúc request chạy vẫn được giữ.
- Hàng đợi và cache được tách theo tài khoản. Logout giữ tiến độ chưa gửi cho tài khoản cũ; không gửi sang tài khoản mới.
- Một sync cho mỗi phiên, giữ thứ tự cập nhật. Retry khi kết nối lại, resume và mỗi 30 giây; không gọi HTTP nếu outbox rỗng. Lỗi lưu local không được báo là đã lưu.
- Queue hỏng không bị âm thầm xóa. Lỗi vĩnh viễn giữ item để tránh mất dữ liệu; hiện chưa có UI xử lý từng item bị từ chối. Chống cộng XP trùng chỉ áp dụng khi retry giữ nguyên eventId.

### Bổ sung sửa XP/presence/hủy lời mời

- Migration `V127__mobile_activity_receipts_and_presence.sql` thêm client_event_id và unique index theo tài khoản/sự kiện vào bảng activity có sẵn, cùng bảng presence có RLS không mở policy trực tiếp cho client. Không thay cấu trúc tài chính.
- Activity được lưu vào cùng outbox theo tài khoản **trước** khi gửi HTTP; retry giữ nguyên eventId. Backend khóa ví, ghi activity và cập nhật XP/streak trong một transaction. Replay cùng payload trả receipt cũ, không cộng lần hai; tái sử dụng ID với payload khác trả 409. Receipt chỉ cập nhật cache XP và ACK outbox của phiên còn hiệu lực. Các summary được áp dụng tuần tự và không ghi lùi tổng XP từ response cũ.
- Client không gửi xpEarned làm căn cứ cộng thưởng. Với hoạt động luyện tập được hỗ trợ, backend tính `25 + 2 * min(maxCombo, 50)`, tối đa 2000 XP/ngày theo ngày **server nhận**, giờ Việt Nam. Duration bằng 0 nhận 0 XP. Đây là giới hạn thưởng luyện tập, không phải cơ chế xác minh điểm thi đấu. `PVP_REALTIME` không được nhận thưởng qua endpoint này; dùng VerifiedPvpService cho trận online.
- Client không cộng XP local rồi báo thành công khi HTTP lỗi. Activity đang chờ giữ `success=false, queued=true`; XP xác nhận được lấy từ receipt/summary. Bỏ bộ cộng riêng 2/5 XP của nhánh bot để tránh hai bộ đếm khác nhau. Bot đã đăng nhập không gọi lại endpoint `/economy/pvp-result` vốn từ chối kết quả tự khai. Các lần hoạt động cũ đã mất vì endpoint chưa tồn tại không được suy diễn/backfill thành XP server.
- Presence được trả trong friends/search/leaderboard qua `activityStatus`; khi heartbeat cũ hơn 90 giây thì đọc là OFFLINE. Watcher gửi heartbeat tối đa mỗi 30 giây, gửi OFFLINE khi app không active và phục hồi activity khi resume. Đây là trạng thái tạm thời, không dùng để cấp quyền vào trận.
- Hủy lời mời mới dùng DELETE; alias POST cũ giữ cùng kiểm tra thành viên. Không hủy trận đã ghép đủ hai người. Hủy lời mời đang chờ đóng luôn phòng chưa ghép để không chặn lượt tìm trận tiếp theo.
- Backend và widget/unit tests đã được bổ sung cho ghi XP một lần, retry offline, đổi tài khoản, summary đến lệch thứ tự, validation/cap XP, presence hết hạn và hủy lời mời/phòng chờ. Kiểm chứng native của bản APK chứa các sửa này cần được ghi riêng, không lấy lượt thử APK cũ bên dưới làm kết quả của bản mới.
- Kiểm chứng bản sửa: `dart analyze --fatal-infos` sạch (`build/activity-presence-dart-analyze.log`); 69 Flutter tests đạt (`build/activity-presence-tests.log`); Maven verify đạt 15 integration tests + 1 ModularityTests (`../artifacts/mobile-hardening/activity-presence-final-verify.log`, output riêng `activity-final/target`). Android debug build thành công (`build/activity-presence-android-final.log`, APK tại `build/app/outputs/flutter-apk/app-debug.apk`). Flutter analyze qua language-server bị treo trong lượt đầu nên dùng Dart analyzer trực tiếp; không tắt kiểm tra lint.
- Tại thời điểm hoàn tất các kiểm tra trên, `adb devices` đang trống. APK mới chưa được cài lên V2361A; **chưa xác nhận native XP/presence/hủy lời mời ở bản mới**. Backend QA đã áp dụng V127; giữ database thử nghiệm riêng và một peer `USB QA Peer (local only)` chỉ để thử lời mời, không tạo tài khoản Supabase thật cho peer này.

## Loading và polling

- Home đọc cache trước, refresh nền, gom request đang chạy và có retry khi lỗi. Startup không chặn runApp bằng init audio; Splash có lỗi/retry.
- Friends một request lấy cả bạn bè/lời mời, chu kỳ 10 giây, không chồng request, pause khi nền hoặc route khác; tìm kiếm debounce 300ms và hủy request cũ.
- Watcher: challenge 5 giây, notification 30 giây. PvP: hàng chờ 2 giây, đang chơi 1 giây, backoff khi lỗi. Chưa có benchmark chứng minh năng lực chịu tải ở số lượng người dùng cụ thể.

## Triển khai và giới hạn

1. Sao lưu theo quy trình môi trường; triển khai backend có migration `V126__verified_mobile_pvp.sql` và `V127__mobile_activity_receipts_and_presence.sql` trước mobile. Các migration thêm trạng thái trận/presence, RLS, rank shield và khóa chống lặp activity trong phạm vi game/học tập.
2. Smoke-test bằng hai tài khoản thử nghiệm: chờ/ghép trận, trả lời, reconnect, hint, đầu hàng, kết thúc, lời mời/cược game và retry kết quả.
3. Phát hành mobile sau backend. Client cũ không còn nhận thưởng từ endpoint tự khai kết quả. Không rollback về endpoint đó; giữ migration và dữ liệu trận khi khôi phục phiên bản.

Chưa triển khai lên server, không chạy giao dịch tài chính thật. Chưa kiểm thử OAuth/Keychain/Keystore trên thiết bị thật, FPS/RAM/pin, tải đồng thời production, iOS build hoặc phát hành release. Secure storage giảm rủi ro dữ liệu tại rest, không phải cam kết chống thiết bị root/hook. Bank câu hỏi đã có trong asset cũ: server xác nhận thao tác/điểm không đồng nghĩa chống bot hoặc đối chiếu đáp án từ bank cũ; cần bank riêng và biện pháp chống lạm dụng nếu thi đấu có giá trị cao.

## Kiểm chứng

### Kiểm tra USB trên V2361A (Android 16)

- Đã cài/mở app, kiểm tra validation đăng nhập và resume từ nền, chưa thấy crash trong bước khởi động.
- Đã thêm chính xác callback `io.supabase.theieltsspells://login-callback/` vào Supabase sau khi người dùng xác nhận; giữ nguyên Site URL và các redirect URL web. Người dùng đã đăng nhập Google và vào được app; backend xác thực JWT thật và tạo một hồ sơ local.
- Backend QA chạy cổng 8081, PostgreSQL riêng `mobile_usb_qa` trong container `ielts-mobile-usb-qa-20261205` (chỉ bind localhost:55432), migration 126, không có bảng/component tài chính. Đây không phải database nghiệp vụ hoặc môi trường production của API.
- App tải 72 bộ/2227 từ từ backend. Ví trên UI khớp database: 30 gems/120 RP. Trong phiên Technology (Basic), thao tác đánh dấu `privacy` và `device` đã tạo hai bản ghi `MASTERED`, `review_count=1` trong database QA.
- Chỉ gỡ `adb reverse` chưa đủ tạo offline vì kết nối TCP đang mở có thể còn hoạt động. Sau đó đã dừng riêng backend QA để thử mất kết nối thật rồi khởi động lại, health trở về UP và hai bản ghi online còn nguyên.
- Trong bước đọc outbox, ADB bị treo; sau khi người dùng cắm lại USB, đã đọc được outbox lưu trên đĩa (256 ký tự, có trạng thái MASTERED). Cập nhật `platform` chưa có trong database trước khi kết nối lại; sau khi phục hồi kết nối, database có đúng một bản ghi `platform|MASTERED|1`, outbox còn 0 mục. Cả `privacy`, `device`, `platform` đều có review_count=1. Bước ngắt/kết nối lại backend và USB này xác nhận tiến độ từ vựng được lưu và gửi lại, không chứng minh tất cả loại dữ liệu của app có offline sync.
- Đã force-stop và mở app lại (cold start); app vẫn vào Home với phiên Google đã lưu, không cần đăng nhập lại.
- PvP native: vào tìm trận tạo một WAITING match MEDIUM trên backend; bấm hủy đóng match và không đổi ví. Lượt sau hết thời gian chờ thì backend đóng match chờ trước khi app vào bot Ignis. Trả lời đúng một câu được 18 điểm; hoàn tất trận 18–353, giao diện ghi đấu giao hữu/0 RP. Database cuối: hai match chờ đã đóng, không match đang mở; 120 RP/30 gems/0 thắng/0 thua ranked được giữ nguyên. Không thấy Flutter/Android fatal error trong log đã lọc ở bước kiểm tra.
- Chỉ có một điện thoại/tài khoản trong lượt này (người dùng đã xác nhận). **Chưa kiểm chứng native end-to-end hai người chơi online**, kết quả ranked/hint/cược/reconnect trong trận thật. Các integration/widget tests bên dưới không thay thế bước native còn thiếu này.

### Lỗi hợp đồng API phát hiện ở APK trước bản sửa XP/presence

- Mobile `ApiClient.updatePresence` gửi `POST /student/friends/presence`; backend hiện không có endpoint này. Log backend ghi HttpRequestMethodNotSupportedException. Chưa thể xác nhận trạng thái ONLINE/IN_MATCH được đồng bộ.
- Mobile `submitGameResult` gửi `POST /student/portal/activity`; backend chỉ có GET tại đường dẫn này, nên không ghi `student_mobile_activities`. Sau trận bot: local `student_total_xp=27`, `activity_today_xp=27` (ngoài ra nhánh practice có bộ đếm riêng total_xp/today_xp=2), trong khi ví backend total_xp=0 và bảng mobile activities còn 0 dòng. Method client hiện nuốt lỗi HTTP và vẫn trả success; **XP/game activity chưa đồng bộ**. Không gộp kết quả này với bước offline từ vựng đã đạt.
- Đối chiếu source còn thấy `cancelPvpChallenge` dùng POST `/student/friends/challenges/{id}/cancel`, trong khi controller có DELETE `/student/friends/challenges/{id}`. Đây là lệch hợp đồng cần sửa; chưa thử luồng lời mời trên điện thoại do thiếu người chơi thứ hai.
- Các lỗi trên là bằng chứng ở APK cũ; hiện code đã có bản sửa mô tả ở mục bổ sung phía trên. Không coi các kiểm thử cũ là kiểm chứng native cho APK mới.

- `flutter analyze`: không có vấn đề tại `build/hardening-analyze.log`.
- `flutter test`: 64 kiểm thử đạt tại `build/hardening-tests.log` (session/PKCE migration, refresh đồng thời, đổi tài khoản, offline queue, lỗi API, Home cache, Friends lifecycle và luồng PvP widget).
- Backend: 10 integration tests PostgreSQL Testcontainers + 1 modularity test đạt. Build Maven cô lập ở `../artifacts/mobile-hardening/target`, log `../artifacts/mobile-hardening/verify.log`. Test application loại trừ nghiệp vụ/migration tài chính; xác nhận không có bảng tài chính trong test DB.
- Android debug: build thành công, lượt xác nhận cuối `BUILD SUCCESSFUL in 30s` tại `build/hardening-android-final.log` (lượt đầu: `build/hardening-android.log`). APK: `build/app/outputs/flutter-apk/app-debug.apk`. Dùng init script kiểm chứng offline pin Android test dependencies từ cache; không thay dependency production để phục vụ build này. Toolchain còn cảnh báo tương thích Kotlin/Gradle/SDK; chưa nâng cấp trong đợt sửa này. APK debug không dùng để phát hành.
