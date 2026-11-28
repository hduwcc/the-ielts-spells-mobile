# BÁO CÁO KHẢO SÁT & ĐẶC TẢ CHI TIẾT 5 USE CASE CỐT LÕI ĐẦU TIÊN
> **Dự án:** The IELTS Spells — Hệ sinh thái Quản lý & Học tập IELTS Đa kênh (Web Portal & Mobile Companion)  
> **Phạm vi:** 5 Use Case đầu tiên thuộc Nhóm **Xác thực tài khoản (Identity)** và **Tuyển sinh & Quản lý Lead (Admissions)**  
> **Trạng thái:** Khảo sát từ mã nguồn thực tế (`the-ielts-spells-backend`, `the-ielts-spells-frontend`, `the-ielts-spells-mobile`).

---

## TỔNG HỢP DANH SÁCH 5 USE CASE

| Mã UC | Tên Use Case | Phân hệ chính | Actor thực hiện | Trạng thái hiện thực trong mã nguồn |
| :---: | :--- | :--- | :--- | :--- |
| **UC-001** | Đăng ký và kích hoạt tài khoản học viên | `identity`, `auth` | Khách vãng lai, Học viên | **Đã hoàn thiện 100%** trên Web và Mobile, kết nối Supabase Auth & Backend Onboarding API. |
| **UC-002** | Đăng nhập hệ thống | `identity`, `auth` | Học viên, Giáo viên, Admin, Tuyển sinh | **Đã hoàn thiện 100%** trên cả 3 nền tảng (Web Main, Management Web, Mobile App). |
| **UC-072** | Quản lý lời mời & kích hoạt tài khoản nhân sự | `identity` | Quản trị viên, Nhân sự được mời | **Đã hoàn thiện 100%** theo chuẩn bảo mật invitation-only, gửi mail kích hoạt token an toàn. |
| **UC-008** | Gửi yêu cầu tư vấn khóa học | `admissions`, `cms` | Khách vãng lai, Hệ thống | **Chưa hoàn thiện (Mock UI):** Web Landing Page đang giả lập `setTimeout`, chưa có API `POST /public/leads`. |
| **UC-009** | Quản lý và chăm sóc khách hàng tiềm năng | `admissions` | Nhân viên tuyển sinh, Admin | **Đã hoàn thiện 90%** (Quản lý pipeline, lọc lead, chuyển đổi sang học viên; chờ liên kết dữ liệu từ UC-008). |

---

## PHẦN 1: ĐẶC TẢ CHI TIẾT TỪNG USE CASE

---

### UC-001: ĐĂNG KÝ VÀ KÍCH HOẠT TÀI KHOẢN HỌC VIÊN

#### 1. Mục tiêu & Phạm vi
Cho phép khách vãng lai tự đăng ký tài khoản học viên bằng Email/Mật khẩu hoặc Google OAuth, xác minh hòm thư và tự động khởi tạo hồ sơ học viên chuẩn (`StudentProfile`, `studentCode`, role `STUDENT`) trong hệ thống cơ sở dữ liệu PostgreSQL thông qua Backend Onboarding.

#### 2. Tác nhân (Actors)
- **Actor chính:** Khách vãng lai (Guest).
- **Actor hệ thống:** Supabase Auth Service, Spring Boot Identity Module.

#### 3. Tiền điều kiện (Preconditions)
- Khách vãng lai chưa có tài khoản hoặc đang đăng ký bằng email chưa tồn tại trong hệ thống.
- Thiết bị có kết nối Internet tới Supabase Cloud và Spring Boot Backend.

#### 4. Luồng sự kiện chính (Happy Path)
1. **Khách nhập thông tin:**
   - Trên Web (`/student/register`) hoặc Mobile (`RegisterScreen`), người dùng nhập: Họ và tên, Email, Mật khẩu (tối thiểu 8 ký tự).
2. **Xác thực Supabase:**
   - Ứng dụng gọi Supabase Auth SDK (`signUp`).
   - Supabase gửi email xác nhận chứa liên kết/mã OTP (hoặc tự động xác nhận tùy cấu hình project).
3. **Chuyển hướng xác thực (Auth Callback):**
   - Người dùng click link kích hoạt email $\rightarrow$ điều hướng về `/student/auth/callback` (trên Web) hoặc deep link `io.supabase.theieltsspells://login-callback/` (trên Mobile).
4. **Đồng bộ hồ sơ với Backend (Onboarding Workflow):**
   - Client lấy Bearer Access Token từ Supabase và gửi request `POST /api/v1/auth/student/onboarding` kèm payload `{ fullName: "..." }`.
   - Backend xác thực token JWT, kiểm tra người dùng không mang vai trò nhân sự (`roles.existsNonStudentRole(userId)`).
   - Backend tự động sinh mã học viên duy nhất (dạng `STU-xxxxxx`).
   - Backend lưu/cập nhật thông tin vào bảng `profiles` và `student_profiles`.
   - Backend gán vai trò `STUDENT` vào bảng `user_roles` và đồng bộ ngược metadata sang Supabase qua `SupabaseAdminClient`.
5. **Hoàn tất:**
   - Hệ thống chuyển hướng học viên vào Dashboard (`/student/portal` hoặc `HomeScreen` Mobile) với trạng thái Zero-State chuẩn (0 XP, 0 streak, chưa ghi danh lớp).

#### 5. Luồng ngoại lệ & Rẽ nhánh (Alternative / Exception Flows)
- **Email đã tồn tại:** Supabase trả về lỗi `User already registered` $\rightarrow$ Giao diện hiển thị cảnh báo đỏ và gợi ý chuyển sang màn hình Đăng nhập.
- **Mật khẩu quá yếu:** Frontend chặn gửi nếu mật khẩu < 8 ký tự hoặc thiếu độ phức tạp.
- **Tài khoản nhân sự cố tình đăng ký làm học viên:** Backend `StudentOnboardingService` chặn và trả về `409 ConflictException` ("Tài khoản nhân sự không thể tự đăng ký thành học viên").
- **Tài khoản đã bị Admin vô hiệu hóa:** Trả về `400 BusinessRuleException` ("Tài khoản học viên đã bị vô hiệu hóa").

#### 6. Ánh xạ Mã nguồn & CSDL
- **Backend:**
  - Controller: `AuthController.java` (`POST /api/v1/auth/student/onboarding`)
  - Application Service: `StudentOnboardingService.java`
  - Persistence: `ProfileRepository.java`, `StudentProfileRepository.java`, `UserRoleRepository.java`
- **Frontend Web:**
  - Route: `apps/main-web/src/app/student/register/page.tsx`
  - Callback: `apps/main-web/src/app/student/auth/callback/route.ts`
- **Mobile:**
  - Screen: `lib/features/auth/presentation/register_screen.dart`
  - Service: `lib/core/services/auth_service.dart` (`signUp`, `syncStudentProfileWithBackend`)
- **Database Tables:** `public.profiles`, `public.student_profiles`, `public.user_roles`, `auth.users`.

---

### UC-002: ĐĂNG NHẬP HỆ THỐNG

#### 1. Mục tiêu & Phạm vi
Xác thực danh tính người dùng bằng Email/Password hoặc Google OAuth; cấp phát phiên làm việc (Session & JWT Token) và điều hướng đúng phân hệ dựa trên vai trò phân quyền (RBAC).

#### 2. Tác nhân (Actors)
- Học viên (Student).
- Giảng viên (Teacher).
- Chuyên viên tuyển sinh (Admissions).
- Quản trị viên (Admin).
- Hỗ trợ học viên (Student Support), Truyền thông (Social Media).

#### 3. Luồng sự kiện chính (Happy Path)
1. **Người dùng mở màn hình đăng nhập:**
   - Nhân sự truy cập Management Web (`http://localhost:5174/login`).
   - Học viên truy cập Main Web (`http://localhost:3000/student/login`) hoặc Mobile App (`LoginScreen`).
2. **Nhập thông tin xác thực:**
   - Cách 1 (Email/Password): Nhập email, mật khẩu $\rightarrow$ Nhấn "Đăng nhập".
   - Cách 2 (Google OAuth - Dành riêng cho học viên): Nhấn nút "Đăng nhập bằng Google".
3. **Xác thực và cấp Token:**
   - Supabase Auth xác thực thông tin và trả về `access_token` (JWT ES256) chứa claims và authorities.
4. **Kiểm tra phân quyền ranh giới (Security Boundary Check):**
   - **Tại Management Web:** Route Guard (`RequireRoles`) kiểm tra token có chứa ít nhất một trong các vai trò nhân sự: `admin`, `teacher`, `admissions`, `student_support`, `social_media`.
     - Nếu hợp lệ $\rightarrow$ Điều hướng về trang Dashboard tương ứng (`managementHome(roles)`).
     - Nếu là tài khoản học viên thông thường $\rightarrow$ Chặn truy cập, hiển thị thông báo "Tài khoản chưa được cấp quyền" và yêu cầu đăng xuất.
   - **Tại Main Web & Mobile:** Lưu token vào bộ nhớ (`LocalStorage` / `SharedPreferences`), gắn header `Authorization: Bearer <token>` vào `ApiClient`, điều hướng vào không gian học tập.

#### 4. Luồng ngoại lệ & Rẽ nhánh (Alternative / Exception Flows)
- **Sai mật khẩu hoặc email không tồn tại:** Hiển thị thông báo "Email hoặc mật khẩu không chính xác".
- **Token hết hạn (401 Unauthorized):** `ApiClient` tự động bắt mã 401, gọi Supabase SDK để refresh session 1 lần duy nhất; nếu thất bại, xóa session và đưa người dùng về trang Login.
- **Truy cập trái quyền (403 Forbidden):** Hệ thống chặn ngay tại giao diện hoặc backend `@PreAuthorize`, hiển thị thông báo từ chối truy cập (không kích hoạt vòng lặp refresh token).

#### 5. Ánh xạ Mã nguồn & CSDL
- **Backend:**
  - Controller: `AuthController.java` (`GET /api/v1/auth/me`)
  - Security Config: `SecurityConfig.java`, `JwtGrantedAuthoritiesConverter.java`
- **Frontend Web:**
  - Management: `apps/management-web/src/pages/LoginPage.tsx`, `App.tsx` (`RequireSession`, `RequireRoles`)
  - Main Web: `apps/main-web/src/app/student/login/page.tsx`
- **Mobile:**
  - Screen: `lib/features/auth/presentation/login_screen.dart`
  - Service: `lib/core/services/auth_service.dart` (`signIn`, `signInWithGoogle`)
- **Database Tables:** `auth.users`, `public.user_roles`, `public.profiles`.

---

### UC-072: QUẢN LÝ LỜI MỜI VÀ KÍCH HOẠT TÀI KHOẢN NHÂN SỰ

#### 1. Mục tiêu & Phạm vi
Đảm bảo chính sách bảo mật **Invitation-Only** tuyệt đối cho hệ thống quản trị nội bộ: Admin chủ động tạo hồ sơ và gửi lời mời; nhân sự tiếp nhận thư mời qua email, xác thực và tự thiết lập mật khẩu để kích hoạt tài khoản. Không có cổng đăng ký công khai cho nhân sự.

#### 2. Tác nhân (Actors)
- **Người gửi:** Quản trị viên (Admin).
- **Người nhận:** Nhân sự được tuyển dụng/mời vào trung tâm (Giáo viên, Tư vấn tuyển sinh, Trợ giảng...).

#### 3. Tiền điều kiện (Preconditions)
- Admin đã đăng nhập với quyền `identity.staff.manage`.
- Email nhân sự được mời chưa từng được kích hoạt tài khoản nhân sự trước đó.

#### 4. Luồng sự kiện chính (Happy Path)
1. **Admin tạo lời mời:**
   - Admin vào trang **Quản lý nhân sự** (`/staff`), nhấn **"Mời nhân sự"**.
   - Điền: Họ và tên, Email, Số điện thoại, Vai trò (`TEACHER`, `ADMISSIONS`, `STUDENT_SUPPORT`, `SOCIAL_MEDIA`, `ADMIN`).
   - Nhấn **Gửi lời mời** $\rightarrow$ Gọi `POST /api/v1/admin/staff/invitations`.
2. **Hệ thống tạo bản ghi & gửi email:**
   - Backend tạo bản ghi `StaffInvitation` (trạng thái `PENDING`, hạn dùng 7 ngày).
   - Tạo hồ sơ nháp `StaffProfile` (trạng thái `PENDING`).
   - `StaffInvitationEmailService` gửi email chứa link kích hoạt an toàn có token định danh: `http://localhost:5174/activate-account?invitation=...`.
3. **Nhân sự mở link & xác thực:**
   - Nhân sự click link trong email $\rightarrow$ Giao diện `ActivateAccountPage.tsx` hiển thị.
   - Giao diện gọi `GET /api/v1/auth/invitations/current` để lấy thông tin vai trò và tên người được mời.
4. **Kích hoạt tài khoản:**
   - Nhân sự nhập mật khẩu mới và xác nhận mật khẩu $\rightarrow$ Nhấn **"Hoàn tất kích hoạt"**.
   - Supabase Auth khởi tạo mật khẩu; Backend gọi `POST /api/v1/auth/invitations/activate`.
   - Backend chuyển `StaffProfile` sang `ACTIVE`, cập nhật `authUserId`, lưu vai trò vào `user_roles`, đánh dấu lời mời `ACCEPTED`.
5. **Hoàn tất:**
   - Nhân sự được đăng nhập thẳng vào trang làm việc tương ứng với quyền hạn của mình.

#### 5. Luồng ngoại lệ & Rẽ nhánh (Alternative / Exception Flows)
- **Thu hồi lời mời (Revoke):** Trước khi nhân sự kích hoạt, Admin có thể nhấn nút **"Thu hồi"** (`POST /api/v1/admin/staff/invitations/{id}/revoke`). Token bị hủy ngay lập tức.
- **Lời mời hết hạn:** Sau 7 ngày, link kích hoạt không còn hiệu lực. Người dùng nhấn vào sẽ nhận thông báo "Lời mời đã hết hạn, vui lòng liên hệ Admin".
- **Email trùng lặp:** Nếu mời email đã có tài khoản nhân sự đang hoạt động, hệ thống trả về lỗi `409 Conflict`.

#### 6. Ánh xạ Mã nguồn & CSDL
- **Backend:**
  - Controller: `StaffInvitationController.java` (`POST /api/v1/admin/staff/invitations`, `POST /api/v1/auth/invitations/activate`, `POST /api/v1/admin/staff/invitations/{id}/revoke`)
  - Application Service: `StaffInvitationApplicationService.java`
  - Email Service: `StaffInvitationEmailService.java`
- **Frontend Management Web:**
  - Quản lý lời mời: `apps/management-web/src/pages/StaffAdminPage.tsx`
  - Kích hoạt tài khoản: `apps/management-web/src/pages/ActivateAccountPage.tsx`
- **Database Tables:** `public.staff_invitations`, `public.staff_profiles`, `public.user_roles`, `public.profiles`.

---

### UC-008: GỬI YÊU CẦU TƯ VẤN KHÓA HỌC

#### 1. Mục tiêu & Phạm vi
Thu thập thông tin khách vãng lai có nhu cầu học IELTS từ Landing Page công khai, kiểm tra tính hợp lệ, chống spam, nhận diện trùng lặp và lưu trữ vào bảng khách tiềm năng (`leads`) để đội ngũ Tuyển sinh tiếp nhận chăm sóc.

#### 2. Tác nhân (Actors)
- **Khách vãng lai (Guest):** Người truy cập website cần tư vấn lộ trình và kiểm tra trình độ.
- **Hệ thống (System):** Nhận diện lead trùng, xác thực số điện thoại và phân loại nguồn.

#### 3. Hiện trạng mã nguồn & Vấn đề tồn đọng (Current Gap Analysis)
> [!WARNING]
> - **Giao diện hiện tại (`ConsultationForm.tsx`):** Đang sử dụng lệnh `setTimeout(() => setIsSubmitted(true), 1000)` để mô phỏng gửi thành công. **Chưa có lời gọi API thực tế.**
> - **Backend hiện tại:** Đã có bảng CSDL `public.leads` và entity `Lead.java`, nhưng **chưa có endpoint công khai `POST /api/v1/public/leads`** để tiếp nhận form từ bên ngoài.

#### 4. Đặc tả luồng chuẩn cần hoàn thiện (Target Specification)
1. **Khách điền biểu mẫu tư vấn:**
   - Tại section Tư vấn trên trang chủ (`#consultation`), khách điền:
     - Họ và tên (`fullName`) *bắt buộc*
     - Số điện thoại (`phone`) *bắt buộc, định dạng Việt Nam 10 chữ số*
     - Email (`email`) *tùy chọn*
     - Band điểm hiện tại (`currentBand`: 0-3.0, 4.0, 5.0...)
     - Band mục tiêu (`targetBand`: 6.5, 7.0, 7.5+)
     - Khóa học quan tâm (`interestedCourseId`)
     - Ghi chú / Lời nhắn (`notes`)
2. **Khách nhấn "Nhận tư vấn lộ trình ngay":**
   - Frontend kiểm tra client-side: Họ tên không rỗng, Số điện thoại hợp lệ.
   - Gửi request `POST /api/v1/public/leads`.
3. **Hệ thống xử lý:**
   - Kiểm tra rate-limit chống spam theo IP (tối đa 5 lượt gửi/phút).
   - Kiểm tra số điện thoại: Nếu trong 7 ngày gần nhất số điện thoại này đã gửi lead ở trạng thái `NEW`, hệ thống ghi nhận thêm ghi chú mới vào lead cũ thay vì tạo rác CSDL.
   - Nếu là khách mới: Tạo bản ghi `Lead` với trạng thái ban đầu là `NEW`, nguồn `source = "LANDING_PAGE"`.
4. **Phản hồi:**
   - Trả về mã `201 Created` kèm thông điệp cảm ơn thân thiện.
   - Giao diện chuyển sang màn hình thông báo: "Đăng ký thành công! Chuyên viên IELTS Spells sẽ liên hệ bạn trong vòng 24 giờ làm việc".

#### 5. Ánh xạ Mã nguồn & CSDL
- **Backend cần bổ sung:**
  - Controller: `PublicLeadController.java` (`POST /api/v1/public/leads`)
  - Request DTO: `CreatePublicLeadRequest.java`
  - Method: `LeadApplicationService.createPublicLead(...)`
- **Frontend Web cần cập nhật:**
  - Component: `apps/main-web/src/components/ConsultationForm.tsx` (thay thế `setTimeout` bằng gọi API thật qua `apiFetch`).
- **Database Tables:** `public.leads`.

---

### UC-009: QUẢN LÝ VÀ CHĂM SÓC KHÁCH HÀNG TIỀM NĂNG (LEADS CRM)

#### 1. Mục tiêu & Phạm vi
Cung cấp cho nhân viên Tuyển sinh (Admissions) và Admin bảng điều khiển tra cứu, tìm kiếm, lọc, ghi chép nhật ký cuộc gọi, cập nhật trạng thái trong phễu chuyển đổi (Pipeline) và chuyển đổi khách tư vấn đã chốt thành hồ sơ học viên chính thức (`StudentProfile`).

#### 2. Tác nhân (Actors)
- Nhân viên Tuyển sinh (Admissions Staff).
- Quản trị viên (Admin).

#### 3. Tiền điều kiện (Preconditions)
- Nhân viên đã đăng nhập và có quyền `admissions.lead.read` và `admissions.lead.manage`.

#### 4. Ma trận chuyển đổi trạng thái Lead (State Machine Rules)
Hệ thống quản lý chặt chẽ vòng đời của Lead theo quy tắc bất biến trong `LeadApplicationService.java`:
- **`NEW` (Mới tiếp nhận):** Có thể chuyển sang $\rightarrow$ `CONTACTED` (Đã liên hệ), `QUALIFIED` (Đủ điều kiện), hoặc `LOST` (Không theo đuổi).
- **`CONTACTED` (Đang trao đổi/tư vấn):** Có thể chuyển sang $\rightarrow$ `QUALIFIED` hoặc `LOST`.
- **`QUALIFIED` (Đã chốt khóa học, chuẩn bị ghi danh):** Có thể chuyển sang $\rightarrow$ `CONVERTED` (Đã nhập học) hoặc `LOST`.
- **`CONVERTED` (Đã thành học viên) & `LOST` (Thất bại/Dừng theo đuổi):** Trạng thái đóng, không được phép chuyển tiếp.

#### 5. Luồng sự kiện chính (Happy Path)
1. **Truy cập danh sách:**
   - Nhân viên tuyển sinh vào menu **Tuyển sinh & Học viên** $\rightarrow$ chọn tab **Khách tư vấn** (`AdmissionsLeads.tsx`).
   - Hệ thống tải danh sách qua `GET /api/v1/admin/leads?page=0&size=30&sort=createdAt,desc`.
2. **Tìm kiếm & Phân loại:**
   - Ô tìm kiếm tức thì (`useDeferredValue`): Tra cứu đa năng theo Họ tên, Email hoặc Số điện thoại.
   - Dropdown lọc theo trạng thái: Mới (`NEW`), Đã liên hệ (`CONTACTED`), Đủ điều kiện (`QUALIFIED`), Đã nhập học (`CONVERTED`), Không theo đuổi (`LOST`).
3. **Cập nhật tiến trình chăm sóc:**
   - Sau khi gọi điện tư vấn, nhân viên nhấn nút:
     - Nhấn **"Đã liên hệ"** $\rightarrow$ `PATCH /api/v1/admin/leads/{id}/status` với `{ status: "CONTACTED" }`.
     - Nhấn **"Xác nhận phù hợp"** $\rightarrow$ `PATCH /api/v1/admin/leads/{id}/status` với `{ status: "QUALIFIED" }`.
4. **Chuyển đổi thành học viên (Convert to Student):**
   - Khi khách đồng ý nhập học, nhân viên nhấn **"Liên kết & Ghi danh"** (`onConvert`).
   - Hệ thống mở modal liên kết: Tạo hồ sơ học viên mới hoặc gán ID học viên có sẵn.
   - Gửi request `PATCH /api/v1/admin/leads/{id}/convert` kèm `{ studentId: "..." }`.
   - Backend cập nhật `convertedStudentId`, chuyển trạng thái sang `CONVERTED`.
   - Chuyển tiếp người dùng sang giao diện Ghi danh khóa học (`EnrollmentsPage`).

#### 6. Luồng ngoại lệ & Rẽ nhánh (Alternative Flows)
- **Khách từ chối / Không liên lạc được:** Nhân viên nhấn **"Ngừng theo đuổi"** $\rightarrow$ Chuyển sang `LOST`, ghi chú lý do (sai số, không có nhu cầu, học phí chưa phù hợp).
- **Vi phạm quy tắc chuyển trạng thái:** Nếu client cố tình chuyển từ `NEW` thẳng sang `CONVERTED`, Backend trả về `400 BusinessRuleException` ("Không thể chuyển trạng thái khách tư vấn từ NEW sang CONVERTED").

#### 7. Ánh xạ Mã nguồn & CSDL
- **Backend:**
  - Controller: `LeadAdminController.java` (`GET /api/v1/admin/leads`, `PATCH /api/v1/admin/leads/{id}/status`, `PATCH /api/v1/admin/leads/{id}/convert`)
  - Application Service: `LeadApplicationService.java`
  - Repository: `LeadRepository.java`
- **Frontend Management Web:**
  - Component: `apps/management-web/src/components/enrollment/AdmissionsLeads.tsx`
  - Trang tích hợp: `apps/management-web/src/pages/EnrollmentsPage.tsx`
- **Database Tables:** `public.leads`, `public.student_profiles`.

---

## PHẦN 2: MA TRẬN TEST CASE KIỂM THỬ (TEST CASES)

| Mã TC | Use Case | Tên ca kiểm thử | Các bước thực hiện & Test Data | Kết quả mong đợi | Mức ưu tiên |
| :--- | :---: | :--- | :--- | :--- | :---: |
| **TC_AUTH_01** | UC-001 | Đăng ký tài khoản học viên thành công | Nhập Email mới, Password $\ge 8$ ký tự, Họ tên $\rightarrow$ Nhấn Đăng ký | Tài khoản được tạo trên Supabase, xác thực email thành công, API Onboarding sinh mã học viên `STU-xxxxxx`. | **P1 (Cao)** |
| **TC_AUTH_02** | UC-001 | Đăng ký thất bại do email đã tồn tại | Nhập email đã có trong hệ thống | Báo lỗi "Email đã được sử dụng", không cho tạo trùng lặp. | **P1 (Cao)** |
| **TC_AUTH_03** | UC-002 | Đăng nhập Admin thành công vào Web quản trị | Nhập email/mật khẩu Admin $\rightarrow$ Đăng nhập | Vào thẳng `/dashboard`, token chứa quyền `admin`, tải đầy đủ menu quản trị. | **P1 (Cao)** |
| **TC_AUTH_04** | UC-002 | Chặn tài khoản học viên đăng nhập Web quản trị | Đăng nhập bằng tài khoản Student vào `http://localhost:5174/login` | Bị chặn bởi `RequireRoles`, hiển thị màn hình "Tài khoản chưa được cấp quyền", nút Đăng xuất. | **P1 (Cao)** |
| **TC_AUTH_05** | UC-072 | Admin gửi lời mời nhân sự thành công | Nhập họ tên, email mới, chọn vai trò `TEACHER` $\rightarrow$ Nhấn Mời | Bản ghi `StaffInvitation` tạo ở trạng thái `PENDING`, email gửi đi chứa link kích hoạt hợp lệ 7 ngày. | **P1 (Cao)** |
| **TC_AUTH_06** | UC-072 | Nhân sự kích hoạt tài khoản qua link email | Click link từ email, nhập mật khẩu mới $\rightarrow$ Kích hoạt | Chuyển `StaffProfile` sang `ACTIVE`, gán quyền `TEACHER` vào `user_roles`, tự động đăng nhập. | **P1 (Cao)** |
| **TC_AUTH_07** | UC-072 | Admin thu hồi lời mời đang chờ (Revoke) | Nhấn "Thu hồi" trên danh sách lời mời đang `PENDING` | Trạng thái chuyển `REVOKED`, người được mời click vào link sẽ bị từ chối kích hoạt. | **P2 (Trung bình)** |
| **TC_LEAD_01** | UC-008 | Gửi form tư vấn trên Landing Page (Sau khi sửa) | Điền Họ tên, SĐT 10 số, chọn Target Band 7.0 $\rightarrow$ Gửi | Backend lưu bản ghi vào `leads` với status `NEW`, trả về mã 201 Created, UI báo thành công. | **P1 (Cao)** |
| **TC_LEAD_02** | UC-008 | Chặn form tư vấn khi SĐT không hợp lệ | Nhập SĐT chứa chữ cái hoặc < 9 số | Form báo lỗi đỏ tại chỗ, không gửi request lên backend. | **P2 (Trung bình)** |
| **TC_LEAD_03** | UC-009 | Tuyển sinh tìm kiếm và lọc khách tư vấn | Nhập từ khóa tên/SĐT, chọn lọc status = `NEW` | Danh sách hiển thị đúng các lead tương ứng, cập nhật pagination mượt mà. | **P1 (Cao)** |
| **TC_LEAD_04** | UC-009 | Chuyển trạng thái Lead (`NEW` $\rightarrow$ `CONTACTED` $\rightarrow$ `QUALIFIED`) | Nhấn "Đã liên hệ" rồi nhấn "Xác nhận phù hợp" | Trạng thái cập nhật tức thì trên giao diện và CSDL qua API `PATCH /status`. | **P1 (Cao)** |
| **TC_LEAD_05** | UC-009 | Chuyển đổi Lead thành công sang học viên | Tại lead `QUALIFIED`, nhấn "Liên kết & ghi danh", chọn học viên | Trạng thái đổi sang `CONVERTED`, gán `convertedStudentId`, mở giao diện ghi danh lớp học. | **P1 (Cao)** |

---

## PHẦN 3: KẾ HOẠCH HÀNH ĐỘNG KHẮC PHỤC (ACTION PLAN)

Để 5 use case cốt lõi đầu tiên đạt trạng thái hoàn thiện 100% từ Client tới Database:

1. **Khắc phục UC-008 (Backend):**
   - Tạo endpoint `POST /api/v1/public/leads` trong module `admissions`.
   - Viết DTO `CreatePublicLeadRequest` có validation Jakarta (`@NotBlank`, `@Pattern` số điện thoại Việt Nam).
   - Viết logic kiểm tra lead trùng theo số điện thoại trong 7 ngày.
2. **Khắc phục UC-008 (Frontend):**
   - Cập nhật `ConsultationForm.tsx` trong `apps/main-web`: Loại bỏ `setTimeout` giả lập, thay thế bằng hàm gọi `apiFetch("/public/leads", { method: "POST", body: JSON.stringify(formData) })`.
3. **Kiểm thử liên thông (End-to-End Smoke Test):**
   - Khách điền form trên Web $\rightarrow$ Dữ liệu xuất hiện ngay trong tab Khách tư vấn của Management Web $\rightarrow$ Tuyển sinh xử lý chốt đơn và chuyển đổi sang Học viên.
