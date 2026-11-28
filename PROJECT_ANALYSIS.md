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
