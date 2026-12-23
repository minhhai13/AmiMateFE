# 🤖 Đặc Tả Kiến Trúc Hệ Thống AmiMate (IoT Ecosystem)

Tài liệu này mô tả chi tiết kiến trúc bảo mật, luồng cấp phát thiết bị, Màn hình Front-end và **API Contract** cần thiết cho dự án AmiMate. 

---

## 📌 Lộ Trình Phát Triển (Phased Rollout)

* **Batch 1 (MVP - Giai đoạn hiện tại)**: Tập trung luồng cốt lõi: người dùng liên kết Robot bằng cách **nhập mã thủ công** (nhập ID robot và PIN) và **xem lại danh sách lịch sử hội thoại** của người dùng. Hệ thống xác thực tạm thời dùng **1 mã JWT duy nhất**.
* **Batch 2 (Nâng cấp trải nghiệm & Bảo mật)**: 
  * Nâng cấp hệ thống JWT thành cặp **Access Token & Refresh Token**.
  * Bổ sung tính năng **Quét mã QR** để tự động điền mã liên kết Robot (chức năng nhập tay vẫn giữ làm dự phòng).
* **Batch 3 (Triển khai đa nền tảng)**:
  * Triển khai ứng dụng cho iOS và Android.
  * Chuyển từ BE local sang một **Base URL production duy nhất** dùng chung cho cả iOS và Android.

### Môi trường phát triển MVP
* **Batch 1 chỉ chạy trên iOS Simulator** khi phát triển local.
* Base URL local của BE: `http://localhost:8080/api/v1`.
* Cấu hình Base URL nên được tách riêng để Batch 3 có thể đổi sang Base URL production dùng chung mà không sửa các API endpoint.

### Quyết định triển khai FE Batch 1
* State management: **Riverpod**; điều hướng: **GoRouter**.
* Splash chỉ kiểm tra trạng thái JWT rồi điều hướng đến Dashboard hoặc Login; không có onboarding giới thiệu riêng.
* Đăng ký thành công sẽ lưu JWT nhận được và mở Dashboard ngay.
* Ngôn ngữ giao diện: **tiếng Việt**.
* Thiết kế giao diện theo tông **xanh biển – trắng**.

---

## 1. Tổng Quan Hệ Thống
AmiMate là hệ sinh thái IoT gồm:
* **Robot (ESP32)**: Chạy firmware `.bin` tải từ xiaozhi.me, tự kết nối WebSocket tới server Xiaozhi. Robot **không** gọi trực tiếp BE AmiMate.
* **Xiaozhi (xiaozhi.me)**: Lưu toàn bộ lịch sử hội thoại. Mỗi robot tương ứng một `agentId`.
* **Server (Spring Boot / PostgreSQL)**: RESTful API, quản lý tài khoản, liên kết robot và đồng bộ lịch sử hội thoại từ Xiaozhi về DB của AmiMate.
* **User App (Flutter)**: App quản lý dành cho người dùng.

**Kiến trúc Bảo mật**: 
* User App dùng **JWT (JSON Web Token)**.
* BE gọi API Xiaozhi bằng **một Bearer token cố định** cấu hình ở biến môi trường `XIAOZHI_BEARER_TOKEN` (không đưa vào FE hay repository).
* Endpoint đăng ký robot chỉ dành cho quản trị, bảo vệ bằng header `X-Admin-Secret` (biến môi trường `ADMIN_SECRET`).
* Liên kết thiết bị: **PIN Pairing**. `agentId` của Xiaozhi là số tuần tự nên dễ đoán, vì vậy PIN 6 số là bí mật xác thực quyền sở hữu; sai PIN 5 lần thì khóa robot đó 15 phút.

---

## 2. Luồng Hoạt Động Chính (Lifecycle Thiết Bị)

### Giai đoạn 1: Khởi Tạo Tại Xưởng
1. Kỹ sư tạo agent trên xiaozhi.me, tải file `.bin` và nạp vào robot. Mã `agentId` do Xiaozhi quyết định (ví dụ `2496934`).
2. Kỹ sư gọi `POST /api/v1/devices/provision` (Header `X-Admin-Secret`) với `agentId`. Server tạo thiết bị có `deviceId = agentId`, sinh `PIN` (6 số), chỉ lưu hash SHA-256 (`ownerId` = null).
3. Server trả PIN gốc 1 lần duy nhất. Kỹ sư in `agentId` và `PIN` lên vỏ hộp.

### Giai đoạn 2: Về Tay Người Dùng (PIN Pairing)
1. Khách hàng bóc hộp, tải App, tạo tài khoản và Đăng nhập (nhận JWT).
2. Khách hàng chọn **"Thêm thiết bị mới"**, nhập tay ID robot (`agentId`) và `PIN` vào App.
3. App gọi API `/api/v1/devices/claim`. Server băm PIN nhập vào so với DB. Khớp -> cập nhật `ownerId`. Sai PIN nhiều lần bị khóa tạm (HTTP 429).

---

## 3. Yêu Cầu Frontend (Flutter App) - Dành cho AI Generator
Để phủ kín luồng nghiệp vụ Batch 1, yêu cầu tạo các màn hình sau:
1. **Splash & Onboarding**: Kiểm tra JWT trong `secure_storage`, điều hướng ra Home hoặc Login.
2. **Login / Register Screen**: Form nhập Email, Password. 
3. **Dashboard / My Devices Screen**: Hiển thị danh sách Robot đang sở hữu (Dạng Grid hoặc List). Có Floating Action Button để thêm Robot.
4. **Claim Device Screen (Thêm Robot)**: Form 2 ô nhập: `ID robot` (chỉ gồm chữ số) và `Mã PIN (6 số)`. (Ghi chú cho AI: Chưa cần code quét QR ở Batch này).
5. **Chat History Screen**:
   * Màn hình đầu tiên hiển thị danh sách các cuộc hội thoại, mỗi mục đại diện một `chatId` (`sessionId`) và có thời điểm hoạt động gần nhất.
   * Người dùng chọn một cuộc hội thoại để mở màn chi tiết dạng chat, tin nhắn cũ ở phía trên và tin mới nhất ở cuối màn hình.
   * Khi mở chi tiết, hiển thị phần mới nhất trước; cuộn lên để tải và xem các tin nhắn cũ hơn theo trang.
6. **Settings Screen**: Nút Đăng xuất (xóa JWT).

---

## 4. API Contract Chi Tiết (Cho Frontend Flutter)

**Base URL:** `http://<SERVER_IP>:8080`
**Chuẩn báo lỗi (Problem Details):** Khi API thất bại (400, 401, 404, 409), Server trả về JSON dạng:
```json
{
  "type": "about:blank",
  "title": "Bad Request",
  "status": 400,
  "detail": "Dữ liệu không hợp lệ",
  "errors": { "pinCode": "Mã PIN phải gồm 6 ký tự" }
}
```

### 4.1. Nhóm Auth (Không cần Token)

**A. Đăng ký tài khoản**
* **Endpoint:** `POST /api/v1/auth/register`
* **Request Body:**
```json
{
  "email": "phuhuynh@example.com",
  "password": "matkhaumanh123"
}
```
* **Response (201 Created):**
```json
{
  "token": "eyJhbGciOi...",
  "expiresInSeconds": 86400
}
```

**B. Đăng nhập**
* **Endpoint:** `POST /api/v1/auth/login`
* **Request Body:** Giống Đăng ký
* **Response (200 OK):** Giống Đăng ký

### 4.2. Nhóm User App (Bắt buộc Header `Authorization: Bearer <JWT>`)

**A. Lấy danh sách Robot của tôi**
* **Endpoint:** `GET /api/v1/devices`
* **Response (200 OK):**
```json
[
  {
    "deviceId": "2496934",
    "name": "AmiMate",
    "createdAt": "2026-10-13T09:00:00.000Z"
  }
]
```

**B. Liên kết Robot (Claim Device)**
* **Endpoint:** `POST /api/v1/devices/claim`
* **Request Body:**
```json
{
  "deviceId": "2496934",
  "pinCode": "889900"
}
```
* **Response (200 OK):**
```json
{
  "deviceId": "2496934",
  "name": "AmiMate",
  "createdAt": "2026-10-13T09:00:00.000Z"
}
```

**C. Xem lịch sử hội thoại (Có phân trang)**
* **Endpoint:** `GET /api/v1/logs?deviceId={deviceId}&page={page}&size={size}` (Mặc định page=0, size=50)
* **Response (200 OK):**
```json
{
  "items": [
    {
      "id": 1,
      "deviceId": "2496934",
      "sessionId": "session_abc123",
      "clientMessageId": "xz-88720701-3583508348",
      "userMessage": "Hôm nay thời tiết thế nào?",
      "botResponse": "Hôm nay trời nắng nhẹ bạn nhé.",
      "createdAt": "2026-10-13T09:30:00.123Z"
    }
  ],
  "page": 0,
  "size": 50,
  "totalElements": 1,
  "hasNext": false
}
```

**D. Đồng bộ lịch sử Xiaozhi**
* **Endpoint:** `POST /api/v1/logs/sync-xiaozhi?deviceId={deviceId}`
* **Headers:** `Authorization: Bearer <JWT người dùng>`
* BE xác minh quyền sở hữu `deviceId`, rồi dùng chính `deviceId` làm `agentId` để gọi `GET https://xiaozhi.me/api/chats/list` (token từ `XIAOZHI_BEARER_TOKEN`).
* **Đồng bộ tăng dần:** mỗi lần nói chuyện với robot là một chat mới nên chat cũ không đổi. BE lấy danh sách chat (kèm `msg_count`; danh sách mới nhất trước nên BE dừng ở trang đầu tiên mà mọi chat đã đồng bộ, trừ khi còn chat lỗi chưa xong thì duyệt hết) rồi chỉ tải tin nhắn của (1) chat chưa đồng bộ và (2) chat đã đồng bộ có `chatId` lớn nhất nếu `msg_count` đã thay đổi. `msg_count` của chat chỉ được ghi sau khi lưu tin nhắn thành công, nên chat bị lỗi giữa chừng sẽ được thử lại ở lần sau. Nhiều chat mới được tải song song (tối đa 4); mỗi robot chỉ đồng bộ một lần tại một thời điểm (đang đồng bộ trả `409`).
* **Tải phần mới của chat đang diễn ra:** BE lưu mốc `id` tin nhắn Xiaozhi cuối cùng đã ghép (`last_message_id`), rồi gọi `chats/messages?order=desc` và dừng ngay khi chạm mốc, thay vì tải lại cả chat. Nếu Xiaozhi không trả đúng thứ tự giảm dần thì BE tự quay về tải hết rồi lọc. Câu hỏi cuối chưa có trả lời không tính vào mốc nên được tải lại để ghép.
* **Giãn cách:** hai lần đồng bộ của cùng một robot cách nhau dưới `xiaozhi.sync.cooldown-seconds` (mặc định 30 giây) thì lần sau không gọi Xiaozhi và trả `0` ở mọi bộ đếm.
* Mỗi cặp user/assistant được lưu idempotent theo `clientMessageId = xz-{chatId}-{messageId}`, ghi theo lô cho từng chat; nếu lần trước chỉ có câu hỏi thì lần sau bổ sung câu trả lời.
* **Tiêu đề chat:** lấy từ `chat_summary.title` trong danh sách chat Xiaozhi (ví dụ "Học ngữ pháp tiếng Anh và phím tắt Excel"), cập nhật cho mọi chat mà không tốn thêm request, lưu ở bảng `chat_session`.
* **Response (200 OK):** `chatsFetched` là số chat đã tải tin nhắn trong lần này.
```json
{
  "deviceId": "2496934",
  "chatsFetched": 2,
  "messagesFetched": 14,
  "logsImported": 5,
  "logsSkipped": 2
}
```

### 4.3. Nhóm quản trị (Header `X-Admin-Secret`)

**A. Đăng ký robot đã nạp firmware Xiaozhi**
* **Endpoint:** `POST /api/v1/devices/provision`
* **Headers:** `X-Admin-Secret: <ADMIN_SECRET>`
* **Request Body:**
```json
{
  "agentId": "2496934",
  "name": "AmiMate"
}
```
* **Response (201 Created):** PIN chỉ hiển thị một lần.
```json
{
  "deviceId": "2496934",
  "name": "AmiMate",
  "pinCode": "889900"
}
```
* Lỗi: `409` nếu `agentId` đã đăng ký, `403` nếu sai secret.

> Đã bỏ nhóm API dành cho robot (`POST /api/v1/logs`, header `X-Device-Key`) và `POST /devices/factory/generate`: robot không còn gửi log trực tiếp lên BE.
