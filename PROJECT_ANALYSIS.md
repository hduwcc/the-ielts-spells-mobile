# Đánh giá lại Mobile sau khi cập nhật main — 05/12/2026

## Cập nhật sau sửa lỗi ưu tiên cao

Đã sửa session/PKCE storage bảo mật, refresh và cô lập phiên; chuyển PvP online sang backend xác nhận điểm/kết quả/thưởng; bảo toàn outbox khi sync đồng thời và logout; bỏ các fallback báo lưu/nhận thưởng thành công sai; tối ưu cache Home và polling Friends/challenge. Chi tiết hợp đồng API, migration, kiểm chứng và giới hạn nằm trong [MOBILE_HARDENING.md](MOBILE_HARDENING.md).

Phần đánh giá bên dưới giữ lại làm **snapshot trước sửa**, không mô tả toàn bộ trạng thái hiện tại. Các probe cũ xác nhận lỗi lịch sử không phải regression suite cho bản sửa. Chưa triển khai hoặc chứng nhận hiệu năng trên thiết bị thật.

## Phạm vi và kết luận

Đã fast-forward `main` từ `ba37328` lên `60ff2af2ec372463857fa73531877f835f659466` từ `origin/main`. Giữ các thay đổi local có trước; bản dự phòng nằm trong stash `codex-before-main-mobile-audit-20261205`. Xung đột duy nhất ở nút đổi đề Quick Speaking đã được kết hợp: giữ lịch sử đề mới của main và các chặn thao tác thu âm của local. Không commit hoặc push.

Đánh giá này áp dụng cho **main mới cộng các sửa local đang được giữ lại**. Các vấn đề ghi dưới đây vẫn tồn tại trong snapshot đó. Những sửa API URL, vòng đời thu âm, điều hướng Splash và Android runner từ lần trước chưa nằm trong commit main; không được xem checkout main sạch là tương đương snapshot đang kiểm tra.

**Kết luận:** nội dung và giao diện học đã phong phú hơn, nhưng chưa đủ cơ sở phát hành ổn định rộng rãi. Ưu tiên hiện tại là tính đúng đắn dữ liệu, xác thực kết quả PvP và bảo vệ session; sau đó mới tối ưu polling và loading. Chưa có benchmark chịu tải, FPS, RAM hoặc pin trên thiết bị thật.

| Hạng mục | Đánh giá |
| --- | --- |
| Tổ chức code | Có chia theo feature và có service/model; orchestration và state vẫn tập trung quá nhiều trong các màn hình lớn và API singleton. |
| Bảo mật | Có SecureStorage cho token riêng và kiểm tra phiên; OAuth còn storage mặc định chưa mã hóa, PvP thiếu kiểm chứng nguồn sự kiện/kết quả. |
| Chịu tải | Polling nền khi app foreground và request lặp tạo lượng truy cập đáng kể; chưa có số đo năng lực backend. |
| Loading | Có skeleton, tải song song, cache và lazy-init tab; khởi động còn chờ nhiều bước, thiếu phân biệt lỗi/empty/offline và một số thao tác báo thành công sai. |
| Mức hoàn thiện | Main mới thêm shop/achievement/onboarding, nhưng hợp đồng backend cho nhiều tính năng mới chưa có trong backend checkout hiện tại. Native STT, iOS và quy trình phát hành còn thiếu. |

## Kiểm chứng đã thực hiện

- `flutter analyze`: **No issues found**. Log: `build/audit-main-20261205-analyze.log`.
- `flutter test`: **51/51 đạt**, gồm suite hiện có và các kiểm tra mobile local. Log: `build/audit-main-20261205-tests.log`.
- Sáu probe cục bộ trong `build/audit_main_probe_test.dart` tái hiện sáu hành vi có vấn đề bên dưới. Các assertion cố ý xác nhận hành vi hiện tại; **probe đạt không có nghĩa kiểm tra bảo mật đạt**. Log: `build/audit-main-20261205-probes.log`.
- Probe dùng SharedPreferences mock, credential giả, HTTP bị chặn bởi flutter_test. Không đăng nhập tài khoản thật, không thao tác API nghiệp vụ/live transaction và không chạy load test lên production.
- `adb devices` không có thiết bị kết nối trong đợt đánh giá này. Không chạy lại native E2E hoặc đo hiệu năng thực tế. Không dùng APK build ở đợt trước để chứng nhận commit mới.
- Backend chỉ được đọc để đối chiếu hợp đồng API, tại HEAD `78f0067`; hai file EconomyController/EconomyService được kiểm tra không có thay đổi local. Chưa xác minh phiên bản đang triển khai hay chính sách Supabase RLS/Realtime trên dịch vụ thật.

## 1. Tổ chức code

Snapshot có 105 file Dart trong `lib`, khoảng 46.431 dòng, bao gồm cả dataset. Không coi dataset lớn là lỗi kiến trúc. Các điểm nên cải thiện nằm ở code thực thi:

- `lib/features/mini_games/presentation/pvp_arena_screen.dart`: khoảng 2.627 dòng; cùng giữ matchmaking, timer, Realtime, tính kết quả, ghi thưởng và UI.
- `lib/features/vocab_srs/presentation/curated_study_session_screen.dart`: khoảng 2.163 dòng; nhiều giai đoạn học và lưu dữ liệu trong cùng State.
- `lib/features/home/presentation/home_screen.dart`: khoảng 1.931 dòng; dashboard, điều hướng và orchestration dữ liệu.
- `lib/core/network/api_client.dart`: khoảng 1.114 dòng; gom endpoint của nhiều feature, cache và một phần xử lý XP. Import từ `core/network` sang feature personalization và vòng phụ thuộc với AuthService làm việc test/cô lập khó hơn.
- Khai báo cả Riverpod và BLoC, nhưng `lib` chỉ dùng `ProviderScope`; state thực tế chủ yếu là singleton, ValueNotifier và setState. Chưa có lợi ích tương xứng với hai dependency state management.

Hướng xử lý nhỏ nhất: tách điều phối phiên PvP và phiên học khỏi widget, chia API theo feature khi chạm tới feature đó, thống nhất cách biểu diễn kết quả API. Tiếp tục dùng cơ chế state hiện có nếu đáp ứng; chưa cần đổi framework hay viết lại toàn bộ ứng dụng.

## 2. Bảo mật

### SEC-01 — P1: Session OAuth còn bản lưu đọc được

`lib/main.dart:23` và các nhánh `Supabase.initialize` trong AuthService không truyền `authOptions.localStorage`. SDK đang cài là `supabase_flutter 2.18.3`; trong `lib/src/supabase.dart:137` nó chọn `SharedPreferencesLocalStorage`, và `lib/src/local_storage.dart:110` ghi nguyên JSON session vào preferences. SecureStorage của AuthService chỉ bảo vệ các key riêng `student_access_token`/`student_refresh_token`, không thay storage của SDK.

Probe xác nhận session JSON chứa token giả có thể đọc nguyên vẹn từ preferences. Đây là rủi ro dữ liệu lưu trên thiết bị, không phải kết luận token đã bị lấy cắp từ xa. Cần thống nhất storage bảo mật cho session SDK và token riêng, bao gồm migration/logout/backup.

### SEC-02 — P1: PvP nhận dữ liệu của người không phải đối thủ

`lib/features/mini_games/presentation/pvp_arena_screen.dart:325` dùng lobby theo difficulty cho ranked; callback score ở dòng 384 gọi parser mà không đối chiếu `_opponentId` hay match ID. `pvp_realtime_coordinator.dart:24` chỉ bỏ sự kiện có `fromId == myId`; điểm không bị kiểm tra giới hạn. `isOpponentSurrender` ở dòng 37 cũng chấp nhận bất kỳ sender khác mình.

Probe xác nhận sender `stranger` được nhận với điểm 999999/combo âm và được coi là đối thủ đầu hàng. Không cần giả định người ngoài có thể vào private room để thấy lỗi: nhiều cặp ranked cùng difficulty đã dùng chung tên lobby. Cần room riêng từng trận, kiểm tra sender đối thủ/match/version/state, kiểm chứng payload và quyền Realtime. Chính sách live chưa được kiểm tra.

### SEC-03 — P1: Kết quả rank/gems do client tự khai báo

Mobile gửi `isVictory` và `isRankedMatch` qua `lib/core/network/api_client.dart:840`. Backend checkout hiện tại, `StudentEconomyController.java:75`, lấy hai boolean đó rồi gọi `StudentEconomyService.recordPvpMatch` ở dòng 291 để cộng/trừ rank và gems. Không thấy ràng buộc match đã hoàn thành, ID kết quả dùng một lần hay xác thực điểm đối thủ trong đường gọi này. Các trường `roomCode`, `myScore`, `isDraw`, `isSurrender` mobile gửi không được controller đó dùng.

Đây là vấn đề tính toàn vẹn hệ thống xếp hạng và thưởng trò chơi. Cần server quyết định kết quả, kiểm tra thành viên trận và chống ghi lặp. Không thử khai thác API thật. Không thay đổi các luồng tài chính/hóa đơn/thanh toán.

### SEC-04 — P2: Lỗi retry có thể làm mất phiên hợp lệ

`api_client.dart:31` xử lý 401 bằng refresh rồi retry trong cùng `try`. Nếu đã có token mới nhưng request retry gặp 500/timeout, exception rơi vào catch rồi vẫn gọi `onUnauthorized` ở dòng 49. Đồng thời chưa có future refresh dùng chung cho nhiều request cùng gặp 401. Cần phân biệt refresh thất bại với request nghiệp vụ thất bại, tránh sign-out vì lỗi mạng và gom refresh đồng thời.

### SEC-05 — Điều kiện phát hành: không đóng gói Gemini secret vào app

`lib/features/dictionary/data/hybrid_dictionary_repository.dart:22` đọc `GEMINI_API_KEY` từ build environment; nhánh dịch trực tiếp ở dòng 443 đưa key vào request Google. Nếu build có cấp key, key sẽ nằm trong client và có thể bị trích xuất. Chưa xác nhận build nào đã có secret. Nên đưa lời gọi này qua backend có giới hạn truy cập. Supabase anon key trong AppConfig là khóa public dành cho client, không tự nó chứng minh lộ secret; quyền dữ liệu phải được đánh giá qua RLS/API riêng.

## 3. Khả năng chịu tải và độ bền dữ liệu

### LOAD-01 — P2: Polling và request lặp

`ChallengeInviteWatcher` chạy mỗi 3 giây (`challenge_invite_watcher.dart:73`), mỗi vòng gọi challenge feed và notification feed (dòng 124, 128). Nó có chặn vòng chồng và tạm dừng khi app không active, là điểm tốt.

Màn Friends có timer 5 giây (`friends_screen.dart:45`), gọi ba request mỗi vòng: hai lần cùng `/student/friends` thông qua getFriends/getFriendRequests và một search. Màn này chưa có chặn request chồng, observer pause khi app vào nền hoặc debounce tìm kiếm.

Ước tính từ code khi request trả nhanh: watcher khoảng `2/3` request/giây/người; người đang mở Friends cộng thêm `3/5`, tổng khoảng `1,27`. Với 1.000 client đều mở Friends, khoảng 1.267 request/giây, chưa tính thao tác và presence. **Đây là ước tính lưu lượng, không phải kết quả load test hay cam kết năng lực server.** Nên dùng một response friends để tách hai danh sách, debounce/cancel search, chặn overlap, backoff và dùng Realtime hoặc push cho sự kiện phù hợp.

### DATA-01 — P1: Sync offline có thể xóa cập nhật mới hoặc chạy sai scope

`api_client.dart:322` lấy snapshot queue, gửi tuần tự rồi `replacePendingQueue(remaining)`. `offline_cache_manager.dart:135` thay toàn bộ queue mà không hợp nhất item vừa thêm sau snapshot. Probe tái hiện: snapshot item A, thêm item B, thay queue bằng remaining rỗng của A thì B biến mất.

Ngoài ra sync chưa có khóa chạy đồng thời/cố định account scope. Nếu đổi tài khoản trong khi đang await, request sau dùng header Dio hiện tại và bước thay queue dùng SessionScope hiện tại. Nên giữ user scope cho toàn phiên sync, xóa theo ID đã ACK, chặn sync chồng và chỉ retry lỗi có thể phục hồi. Logout hiện xóa pending queue; cần chính sách rõ cho tiến độ chưa gửi.

### DATA-02 — P2, mới trong main: XP boost lọt sang tài khoản khác

`economy_service.dart:527` ghi `active_xp_boost_until` vào key chung. `auth_service.dart:630` dùng key đó để nhân XP; danh sách xóa trong signOut dòng 700 không có key này. Probe: logout tài khoản A đang boost, chuyển scope sang B, cộng 10 XP nhận 20 XP. Cần scope key theo user và làm sạch state khi đổi phiên.

## 4. Loading và độ trơn tru

Các điểm đã có: skeleton dashboard, Future.wait cho các nguồn độc lập, cache offline, lazy-init tab trong IndexedStack, giới hạn decode ảnh ở nhiều widget và có timeout HTTP. Chưa có bằng chứng để gọi app là 60/120 FPS hoặc đã tối ưu pin/RAM.

### UX-01 — P1: Báo lưu thành công khi thực tế không lưu

`api_client.dart:289` trả `true` ở catch của save-to-notebook, không lưu pending operation cho hành động này. Hai màn dùng kết quả đó để đánh dấu đã lưu/toast thành công (`curated_deck_detail_screen.dart:110`, `curated_study_session_screen.dart:188`). Probe xác nhận HTTP bị chặn vẫn nhận `true`. Sau khi mạng trở lại, từ đã báo lưu có thể không xuất hiện. Cần phân biệt confirmed/pending/error và chỉ dùng pending khi thật sự có queue bền vững.

### UX-02 — P2: Khởi động còn chờ nhiều bước, thiếu trạng thái lỗi phục hồi

`main.dart:13` chờ theme, audio/TTS rồi Supabase trước runApp. Splash chờ version/auth; Home lại gọi AuthService.init (`home_screen.dart:102`) rồi chờ wallet/dashboard/notification trước bỏ skeleton. Lỗi hoặc mạng chậm ở nguồn phụ có thể kéo dài thời gian nhìn thấy nội dung chính. Home chưa có nhánh error/retry/finally bao quanh pipeline; nếu một future throw thay vì trả fallback, skeleton không được giải phóng.

Nên render sớm, defer audio không thiết yếu, dùng auth state đã khôi phục, hiển thị cache trước rồi refresh từng phần. Không biến lỗi mạng thành dữ liệu rỗng/0 mà không báo trạng thái. Các GoogleFonts trong `app_theme.dart:13` chưa có font asset đi kèm; nên đóng gói font dùng chính nếu cần khởi động ổn định offline. Hiệu quả thực tế cần đo profile build trên máy tầm trung.

### UX-03 — P2: Một số đường async còn thiếu mounted guard

`curated_deck_detail_screen.dart:110` và `curated_study_session_screen.dart:188` await lưu notebook rồi setState/use context trước khi kiểm tra mounted đầy đủ. Người dùng quay lại trong lúc request còn chạy có thể gặp setState sau dispose. Sửa vòng đời ghi âm ở local không giải quyết các màn này.

## 5. Các phần chưa hoàn thiện

1. **Thành tựu mới chưa nối đầy đủ backend.** Mobile gọi `/student/economy/achievements/claim` (`api_client.dart:780`); không tìm thấy endpoint này trong `src/main` backend checkout hiện tại. `EconomyService.claimAchievementReward:715` bỏ qua cả response error và tự cộng thưởng local nếu thiếu wallet. Lần sync wallet sau có thể ghi đè thưởng/claimed/title vừa hiện. Cần triển khai hợp đồng server hoặc thể hiện rõ chế độ local, không coi đây là đã đồng bộ.
2. **Shop mở rộng chưa đồng bộ catalog/schema server.** Backend catalog hiện chưa có Rank Shield, Double XP và một số skin mới. `loadWallet` dùng catalog server khi server có trả danh sách, trong khi test mới chủ yếu chứng minh catalog/artwork local tồn tại. Một phần hàng mới có thể mất khỏi UI khi kết nối backend hoặc bị backend từ chối.
3. **Rank Shield hoạt động chưa đúng.** `pvp_rank_service.dart:121` thấy số khiên >0 thì giữ RP nhưng không tiêu hao khiên; probe xác nhận một khiên bảo vệ được hai lần thua. Đường cập nhật server vẫn áp dụng -10 RP và không hiểu khiên, gây lệch điểm giữa UI/local/server.
4. **Giọng nói trong chat mentor chưa hỗ trợ native.** Conditional import trong `ai_mentor_screen.dart:25` chọn implementation web chỉ cho js_interop. Android/iOS dùng `in_chat_speech_stub.dart` với `isSupported == false`. Không nhầm tính năng này với Quick Speaking vốn đã có recorder thật.
5. **Nhắc học mới có cấu hình/feed trong app.** Mobile lưu schedule qua API nhưng chưa thấy tích hợp native push/local notification, quyền POST_NOTIFICATIONS hay cơ chế đặt lịch OS. Chưa thể xác nhận lời nhắc hoạt động khi app đóng; phần scheduler dịch vụ triển khai chưa được kiểm chứng.
6. **iOS chưa có runner hoàn chỉnh.** Thư mục hiện thiếu project/workspace Xcode, Podfile và native entry point cần thiết. Chưa đủ điều kiện build/test iPhone từ repository.
7. **main sạch chưa chứa các sửa native local.** Gradle wrapper, MainActivity/resources và integration tests vẫn là untracked local; `android/local.properties` trong main chứa đường dẫn SDK của máy khác. Cấu hình release đang ký bằng debug key (`android/app/build.gradle:53`). Chưa có pipeline CI trong main. Cần đưa các file cần thiết vào version control, loại cấu hình máy cá nhân và thiết lập ký phát hành/môi trường API đúng trước phân phối.
8. **Tài liệu cũ có kết luận hết hiệu lực.** Phần khảo sát lịch sử bên dưới từng ghi Speaking là thu âm giả và nhiều feature chưa có; hiện Quick Speaking đã dùng recorder thật. Dùng phần đánh giá 05/12/2026 này cho trạng thái mobile hiện tại, không cộng gộp các kết luận lịch sử.

## Thứ tự xử lý đề xuất

1. Chặn kết quả PvP tự khai báo và event không thuộc trận; thống nhất secure session storage.
2. Sửa false-success, queue offline, account scope và các nhánh async sau dispose.
3. Hoàn thiện hợp đồng achievement/shop/boost/rank shield, kiểm tra tích hợp mobile–backend bằng account QA.
4. Giảm request polling/lặp, hiển thị cache sớm và bổ sung error/retry/loading từng phần.
5. Hoàn thiện runner/CI/release; đo startup, frame time, memory và pin trên Android thật; thực hiện native tests cho microphone/OAuth/offline/reconnect. iOS cần môi trường macOS và runner đầy đủ.

## Tài liệu đối chiếu

- [Supabase API keys](https://supabase.com/docs/guides/getting-started/api-keys): phân biệt khóa public với secret.
- [Supabase sessions](https://supabase.com/docs/guides/auth/sessions): session, access/refresh token và vòng đời phiên.
- [OWASP MASVS](https://mas.owasp.org/MASVS/): nhóm kiểm tra storage, auth, network và code; đây không phải chứng nhận đã đạt MASVS.
- [Flutter performance best practices](https://docs.flutter.dev/perf/best-practices): cơ sở lựa chọn các bước đo và tối ưu; chưa phải số đo ứng dụng này.

---

# Khảo sát lịch sử — giữ nguyên để đối chiếu

# Báo Cáo Khảo Sát & Đánh Giá Hiện Trạng Hệ Thống The IELTS Spells

> **Ngày thực hiện:** 12/11/2026  
> **Phạm vi khảo sát:** Toàn bộ hệ sinh thái The IELTS Spells (`the-ielts-spells-backend`, `the-ielts-spells-frontend`, `the-ielts-spells-mobile`).  
> **Mục đích:** Khảo sát kiến trúc, cơ chế dữ liệu, các luồng nghiệp vụ đã hiện thực, và phát hiện các rủi ro kỹ thuật/vấn đề tồn đọng trước khi triển khai các thay đổi tiếp theo.

---

## 1. Project Architecture (Kiến Trúc Tổng Thể)

Hệ thống **The IELTS Spells** phục vụ quản lý đào tạo, giảng dạy và học tập IELTS tích hợp đa kênh giữa Web Portal và Mobile Companion:

```mermaid
flowchart TD
    subgraph Clients["Tầng Giao Diện (Clients)"]
        WEB_MAIN["Web Main (Next.js 16 - React 19)<br/>Cổng học viên & Landing Page (Port 3000)"]
        WEB_MGMT["Management Web (React 19 + Vite 7)<br/>Cổng Quản trị & Vận hành (Port 5174)"]
        MOBILE["Mobile App (Flutter 3.19+ / Dart 3.3+)<br/>Companion Micro-learning (Port 3002 Web / Native)"]
    end

    subgraph Auth_Storage["Xác Thực & Lưu Trữ Ngoại Vi"]
        SUPABASE_AUTH["Supabase Auth (ES256/HS256 JWT)"]
        SUPABASE_RT["Supabase Realtime (Channels)"]
        SUPABASE_STORAGE["Supabase Storage / Local Disk"]
    end

    subgraph Backend_Layer["Tầng Nghiệp Vụ (Backend)"]
        API["Spring Boot 3.5 API (Java 21)<br/>Base URL: /api/v1 (Port 8081/8080)<br/>Kiến trúc: Spring Modulith 1.4"]
    end

    subgraph Persistence["Tầng Dữ Liệu Chuẩn"]
        PG[("PostgreSQL 16<br/>87 Flyway Migrations")]
    end

    subgraph External_AI["Dịch Vụ AI & Thanh Toán"]
        GEMINI["Google Gemini API (2.5 Flash / Flash Lite)"]
        NVIDIA["NVIDIA NIM AI Models"]
        SEPAY["Cổng Thanh Toán SePay (VietQR / Webhook)"]
    end

    WEB_MAIN -->|Đăng nhập / OAuth| SUPABASE_AUTH
    WEB_MGMT -->|Đăng nhập Nhân sự| SUPABASE_AUTH
    MOBILE -->|Đăng nhập / Google OAuth| SUPABASE_AUTH
    MOBILE -->|Matchmaking P2P| SUPABASE_RT

    WEB_MAIN -->|Bearer JWT| API
    WEB_MGMT -->|Bearer JWT| API
    MOBILE -->|Bearer JWT + Dio| API

    API -->|JPA / Hibernate| PG
    API -->|Xác thực JWT / Service Role| SUPABASE_AUTH
    API -->|Lưu trữ file| SUPABASE_STORAGE
    API -->|Đánh giá Writing / Reading Hub| GEMINI
    API -->|Xử lý nội dung đề| NVIDIA
    API -->|Webhook đối soát giao dịch| SEPAY
    MOBILE -.->|Gọi trực tiếp Client-side (Cần khắc phục)| GEMINI
```

### Các nguyên tắc miền cốt lõi (Domain Invariants)
- **Hợp nhất Course & Class:** Trong toàn bộ hệ thống, `Course` là aggregate gốc đại diện cho cả lớp học và khóa học. Mỗi khóa học dạy đúng 1 cặp kỹ năng: `LISTENING_READING` hoặc `SPEAKING_WRITING`.
- **Học viên và ghi danh:** Một học viên có thể có nhiều `Enrollment`. Vòng đời ghi danh, bảo lưu, chuyển lớp do module `academic` làm chủ.
- **Tính toàn vẹn dữ liệu:** Toàn bộ dữ liệu nghiệp vụ (Business data) được lưu trữ tại PostgreSQL; không được phép ghi trực tiếp dữ liệu nghiệp vụ qua Supabase Client từ Web/Mobile.
- **Draft vs Published Test:** Đề thi IELTS Reading Builder phân biệt giữa tài liệu draft JSON và các bảng quan hệ đã chuẩn hóa (`test_sections`, `question_groups`, `questions`, `options`, `answers`).

---

## 2. Main Modules (Các Phân Hệ Chính)

### 2.1. Backend (`the-ielts-spells-backend`)
Tổ chức theo mô hình **Spring Modulith** với 4 tầng tiêu chuẩn (`domain`, `application`, `infrastructure`, `presentation`):
1. **`identity`**: Xác thực Supabase JWT, quản lý tài khoản User, Profile (Admin, Manager, Teacher, Student, Admissions, Social Media, Student Support), quy trình thư mời kích hoạt tài khoản nhân sự (invitation-only).
2. **`academic`**: Lớp học (`Course`), thời khóa biểu (`ClassSession`), template lịch học, quy trình ghi danh và vòng đời học viên (`Enrollment`).
3. **`attendance`**: Điểm danh học viên theo từng buổi học session, thống kê tương tác lớp.
4. **`progress`**: Quản lý tiến độ học tập, checklist sau buổi học, bài tập nộp, **Kho từ vựng tuyển chọn (`StudentCuratedVocabularyController`)** và **Sổ từ vựng cá nhân (`StudentVocabularyController`)**.
5. **`adaptivelearning`**: Đồ thị thành phần tri thức (`KnowledgeComponent`), mối quan hệ tiên quyết (`PREREQUISITE`), ánh xạ dạng bài thi và thuật toán khuyến nghị bài học thích ứng theo năng lực học viên.
6. **`testing`**: Ngân hàng đề thi, Reading Test Builder, lưu vết và chấm điểm các bài làm Self-practice Reading, Speaking và Writing; CrawlHub thu thập và chuẩn hóa đề thi.
7. **`writingevaluation`**: Hệ sinh thái đánh giá bài thi Writing bằng AI (cấp phát hạn ngạch, phân phối lease, giao diện chấm sửa bài viết nhiều lớp cho giáo viên).
8. **`learninglibrary`**: Quản lý tài nguyên học tập, media, folder, bài tập mẫu và phân quyền truy cập file.
9. **`billing`**: Quản lý đơn hàng, xuất hóa đơn tự động, đối soát giao dịch ngân hàng qua SePay Webhook và mã VietQR tĩnh.
10. **`admissions` & `cms`**: Tiếp nhận lead tư vấn tuyển sinh và quản lý bài viết/nội dung trang chủ.
11. **`studentportal` & `reporting`**: Báo cáo tổng quan học viên, Dashboard quản trị và Dashboard giáo viên.

### 2.2. Frontend (`the-ielts-spells-frontend`)
Mô hình pnpm workspace gồm 2 ứng dụng web độc lập:
1. **`apps/main-web` (Next.js 16)**: Website công khai giới thiệu khóa học, cổng học viên (`/student/login`, `/student/portal`, giao diện luyện đề Reading/Writing/Speaking, sổ từ vựng cá nhân).
2. **`apps/management-web` (React 19 + Vite 7)**: Cổng quản trị phân quyền dành cho Admin, Quản lý, Giáo viên và Tư vấn tuyển sinh.
3. **Shared Packages**:
   - `packages/contracts`: Định nghĩa TypeScript interface đồng bộ 100% với DTO của backend.
   - `packages/api-client`: Wrapper HTTP client xử lý Bearer Token và chuẩn hóa phản hồi/lỗi.
   - `packages/design-tokens`: Bảng màu chuẩn thương hiệu (Pink/Rose `#C85F78`), font Outfit, spacing.
   - `packages/ui`: Thư viện UI primitives tái sử dụng.

### 2.3. Mobile (`the-ielts-spells-mobile`)
Kiến trúc Flutter Clean Architecture (`lib/core/` và `lib/features/`):
- **`core/`**: Cấu hình mạng (`ApiClient`, `OfflineCacheManager`), phân quyền (`AuthService`), xử lý âm thanh/rung (`AudioService`, `HapticService`), chủ đề giao diện (`AppColors`, `AppTheme`).
- **`features/auth`**: Đăng nhập Email/Password & Google OAuth qua Supabase Auth, đồng bộ dữ liệu hồ sơ học viên thật với Backend.
- **`features/home`**: Dashboard trang chủ, theo dõi mục tiêu học tập ngày, card truy cập nhanh tính năng và thông báo.
- **`features/habit_streak`**: Ngọn lửa chuỗi học tập, modal lịch học tháng (`COMPLETED`, `FROZEN`), cơ chế Khiên Đóng Băng.
- **`features/mini_games`**: Đấu trường Collocation Hunter (Fever Mode x3), Grammar Detective, Speed Vocab, và PvP Arena 1v1.
- **`features/vocab_srs`**: Kho từ vựng tuyển chọn (`CuratedDecks`), buổi học Flashcard 3D 10 từ kèm phát âm TTS, chế độ nghe Podcast rảnh tay (`HandsFreePodcastScreen`), đồng bộ tiến độ offline queue và sổ từ vựng cá nhân.
- **`features/gamification`**: Nhiệm vụ hàng ngày (`DailyQuest`), nhận thưởng XP và quà hoàn thành toàn bộ nhiệm vụ.
- **`features/quick_speaking`**: Luyện nói Part 1 hàng ngày, hiển thị waveform mô phỏng, chấm điểm AI (Pronunciation, Fluency, từ phát âm sai, bài mẫu Band 7.5).
- **`features/leaderboard`**: Bảng xếp hạng Lớp học (`Course Leaderboard`) và Toàn trung tâm (`Global Leaderboard`).
- **`features/analytics`, `achievements`, `profile`**: Thống kê số liệu học tập, huy hiệu và cài đặt cá nhân.

---

## 3. Implemented Features (Các Tính Năng Đã Hoàn Thiện)

| Phân hệ | Tính năng đã triển khai | Trạng thái kỹ thuật |
| :--- | :--- | :--- |
| **Auth & Sync** | Supabase Email/Password + Google OAuth (hỗ trợ Web popup & Native deep link). | Hoạt động tốt, đã bỏ mock data, khởi tạo user zero-state thật. |
| **Habit & Streak** | Động lực học tập vi mô: Chuỗi ngày học liên tục, lịch trạng thái hoạt động tháng, bảo lưu chuỗi bằng Freeze Shield. | Đồng bộ với XP và hoạt động hoàn thành trong ngày. |
| **Curated Vocab SRS** | Duyệt danh mục bộ từ (`BASIC`, `ADVANCED`, `INTENSIVE`), xem chi tiết danh sách từ, học session 10 từ với lật thẻ 3D Matrix, phát âm TTS, lưu vào sổ từ cá nhân. | Kết nối API Backend (`/student/curated-vocabulary`), hỗ trợ `OfflineCacheManager` và hàng đợi đồng bộ khi có mạng. |
| **Podcast Rảnh Tay** | `HandsFreePodcastScreen`: Tự động phát âm lặp lại từ vựng + nghĩa tiếng Việt + câu ví dụ kèm hiệu ứng sóng xung nhịp. | Hoạt động mượt mà bằng `flutter_tts` và `audioplayers`. |
| **Mini-Games Hub** | 3 minigame phản xạ (Collocation Hunter, Grammar Detective, Speed Vocab) có bộ câu hỏi đa dạng theo 3 cấp độ khó. | Chạy 60–120 FPS, có âm thanh WAV tạo bằng `generate_audio.js`, thưởng XP thật. |
| **PvP Arena 1v1** | Đấu trường thách đấu từ vựng thời gian thực: Radar tìm đối thủ qua Supabase Realtime Channel, fallback bot thông minh sau 30s. | Giao diện hoàn chỉnh, tính điểm combo đối kháng trực tiếp. |
| **Gamification Quests**| Hệ thống nhiệm vụ ngày: Hoàn thành 1 session từ vựng, đạt combo 5 mini-game, tích lũy 100 XP ngày. | Nhận thưởng XP tự động, reset mỗi ngày qua `QuestService`. |
| **Reading & Test Bank**| Ngân hàng đề thi Reading IELTS, cấu trúc phân đoạn passage/group/question, làm bài self-practice, lưu ghi chú highlight. | Đã triển khai đầy đủ trên Web và Backend API. |
| **Adaptive Learning** | Khung kiến thức tiên quyết, ma trận dạng bài đọc, tính toán xác suất thành thạo (`mastery_probability`) và gợi ý nội dung. | Backend đã có migration `V086` và controllers. |

---

## 4. Database Structure & Migrations (Cấu Trúc CSDL)

Database PostgreSQL được quản lý chặt chẽ thông qua **87 migration Flyway** (`V001__bootstrap_schema.sql` đến `V087__billing_p0_indexes.sql`):

1. **Người dùng & Nhân sự:** `users`, `staff_profiles`, `student_profiles`, `staff_invitations`, `access_requests`.
2. **Khóa học & Lớp học:** `courses`, `course_sessions`, `course_enrollments`, `schedule_templates`, `session_attendance`.
3. **Đề thi & Luyện tập:**
   - Đề thi chuẩn hóa: `tests`, `test_versions`, `test_sections`, `question_groups`, `questions`, `options`, `answers`.
   - Kết quả & Chấm điểm: `student_test_attempts`, `student_attempt_answers`, `reading_attempt_annotations`, `writing_attempts`, `speaking_attempts`.
4. **Học liệu & Từ vựng:**
   - Sổ từ cá nhân: `student_vocabulary`, `student_vocabulary_topics` (`V081`).
   - Kho từ vựng tuyển chọn: `curated_vocabulary_decks`, `curated_vocabulary_items`, `student_curated_vocabulary_progress` (`V082`, `V083`).
5. **Adaptive Learning Engine:**
   - `adaptive_knowledge_components`, `adaptive_knowledge_relations`, `adaptive_question_knowledge_mappings`, `adaptive_content_mappings`, `adaptive_learner_knowledge_states`, `adaptive_recommendations` (`V086`).
6. **Thanh toán & Hóa đơn:**
   - `invoices`, `payment_transactions`, `sepay_transactions` (`V035` đến `V044`, `V087`).
7. **Bảo mật:**
   - Migration `V046__lock_business_tables_behind_backend.sql` kích hoạt Row Level Security (RLS) để khóa tất cả bảng dữ liệu kinh doanh sau Spring Boot Backend, ngăn chặn client gọi trực tiếp Supabase Data API.

---

## 5. Authentication & Authorization (Xác Thực & Phân Quyền)

- **Cơ chế xác thực:**
  - Client đăng nhập qua Supabase Auth để lấy `access_token` định dạng JWT ES256.
  - Mọi request gọi tới Backend Spring Boot được đính kèm qua header: `Authorization: Bearer <access_token>`.
  - Backend tích hợp **Spring Security OAuth2 Resource Server**, phân tích claims và JWKS từ Supabase (`jwk-set-uri`).
- **Mô hình phân quyền (RBAC):**
  - Các vai trò (Roles): `admin`, `manager`, `teacher`, `admissions`, `student`, `social_media`, `student_support`.
  - Kiểm soát chi tiết tại controller bằng `@PreAuthorize("@permissionPolicy.has(authentication, '...')")`.
- **Ranh giới truy cập:**
  - `management-web`: Nhân sự bắt buộc phải kích hoạt từ thư mời; không có đăng ký mở hay OAuth mạng xã hội.
  - `main-web` & `mobile`: Dành riêng cho học viên, hỗ trợ đăng ký tự do và Google OAuth.

---

## 6. External Services & Storage (Dịch Vụ Ngoại Vi & Lưu Trữ)

1. **Supabase Cloud**:
   - Quản lý phiên đăng nhập và định danh tài khoản người dùng.
   - Kênh Realtime broadcast phục vụ ghép cặp thi đấu 1v1 trên Mobile.
   - Lưu trữ media/avatar (hoạt động song song cùng Local Storage `data/uploads/` trên backend).
2. **Google Gemini API**:
   - Backend: Hỗ trợ phân tích nội dung đề thi CrawlHub và đánh giá chấm bài Writing.
   - Mobile: Gọi model `gemini-2.5-flash` để đánh giá Speaking Part 1.
3. **NVIDIA NIM (Microservices)**:
   - Backend tích hợp các mô hình mã nguồn mở (`nvidia/nemotron-3-super-120b`, `mistralai/mistral-nemotron`) để xử lý tác vụ NLP học liệu.
4. **SePay (VietQR Payment Gateway)**:
   - Tự động sinh mã QR thanh toán có mã tham chiếu và nhận webhook thông báo giao dịch để kích hoạt khóa học tự động.
5. **Zoom & SMTP Mail**:
   - Tích hợp phòng học trực tuyến tự động cho các buổi học từ xa và gửi email thư mời kích hoạt tài khoản.
6. **Bộ nhớ cục bộ (Offline Cache & SharedPreferences)**:
   - Mobile lưu trữ tiến độ offline, danh sách từ vựng tuyển chọn, và hàng đợi đồng bộ qua `OfflineCacheManager`.

---

## 7. Potential Incomplete or Problematic Areas (Điểm Cần Lưu Ý & Vấn Đề Tồn Đọng)

Trong quá trình rà soát chi tiết mã nguồn, đã phát hiện một số điểm kỹ thuật cần được giải quyết:

> [!WARNING]
> ### 1. Lộ API Key Gemini trực tiếp ở Mobile Client
> - **Vị trí:** `lib/core/network/api_client.dart` (dòng 372)
> - **Chi tiết:** Key Gemini API (`AQ.Ab8RN6***REDACTED***Weokg`) trước đây từng được hardcode trực tiếp trong ứng dụng Flutter; đã được chuyển sang đọc từ `--dart-define=GEMINI_API_KEY` để tránh lộ secret trên client.
> - **Hậu quả:** Dễ dàng bị trích xuất qua dịch ngược file APK/Web bundle, vi phạm quy ước bảo mật nghiêm ngặt tại `AGENTS.md`. Toàn bộ luồng đánh giá Speaking AI cần được chuyển qua Spring Boot Backend xử lý.

> [!NOTE]
> ### 2. Tính năng Quick Speaking chưa thu âm giọng nói thật
> - **Vị trí:** `lib/features/quick_speaking/presentation/quick_speaking_screen.dart` (dòng 89–93)
> - **Chi tiết:** Dù dependency `record: ^5.1.2` đã có trong `pubspec.yaml`, màn hình hiện chỉ dùng một `Timer` đếm giây kèm sóng âm vẽ giả lập. File âm thanh gửi đi là tên giả `user_recording.m4a`, và nội dung gửi đi thực chất là chuỗi text cố định hoặc chuỗi người dùng gõ vào bàn phím.
> - **Cần bổ sung:** Tích hợp microphone stream thật thông qua `record` package và Speech-to-Text (hoặc Gemini Audio File API).

> [!NOTE]
> ### 3. Sai lệch cấu hình cổng Backend mặc định (Port 8080 vs 8081)
> - **Vị trí:** `lib/core/config/app_config.dart` (dòng 16) và `application.yml` (dòng 49)
> - **Chi tiết:** Tài liệu `README.md` của Backend và Frontend quy định cổng backend là `8080`, nhưng file cấu hình môi trường `.env` của backend đặt `PORT=8081`, dẫn đến `AppConfig.apiBaseUrl` trên Mobile cũng bị sửa cứng thành `8081`. Cần thống nhất cổng kết nối hoặc hỗ trợ cấu hình động qua biến môi trường.

> [!NOTE]
> ### 4. Bảng xếp hạng Mobile (Leaderboard) chưa có API tập trung
> - **Vị trí:** `lib/core/network/api_client.dart` (dòng 424–470)
> - **Chi tiết:** Endpoint `/api/v1/student/leaderboard` chưa được hiện thực độc lập ở backend cho Mobile; ứng dụng Mobile đang tự tổng hợp dữ liệu bản thân từ `/student/portal/overview` để hiển thị 1 dòng xếp hạng của chính mình. Cần bổ sung endpoint trả về danh sách đối thủ thực tế trong lớp học và toàn trung tâm.

> [!NOTE]
> ### 5. Nhiều thay đổi chưa commit trong kho lưu trữ Mobile
> - **Vị trí:** `the-ielts-spells-mobile`
> - **Chi tiết:** Đang có 25 file modified và 11 tệp/thư mục untracked mới (bao gồm cả các module `gamification/`, `pvp_arena_screen.dart`, `hands_free_podcast_screen.dart`, `offline_cache_manager.dart`). Tuy nhiên, `flutter analyze` đã chạy kiểm tra và đạt **No issues found**, và toàn bộ suite `flutter test` đã **Passed 100%**.
