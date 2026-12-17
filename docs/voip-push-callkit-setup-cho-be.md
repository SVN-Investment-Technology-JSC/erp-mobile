# Cấu hình nhận cuộc gọi khi tắt hẳn app (iOS APNs VoIP Push & Android FCM)

## Mục tiêu
Cho phép app mobile (`com.savina.enterprise.platform`) nhận và đổ chuông cuộc gọi đến ngay cả khi người dùng đã vuốt tắt hẳn app (terminated) hoặc khoá màn hình trên iOS và Android.

---

## 1. Thông tin chứng chỉ APNs của app iOS
- **File key:** `AuthKey_SV9942D4MG.p8` *(gửi kèm riêng, tuyệt đối không commit lên Git)*
- **Key ID:** `SV9942D4MG`
- **Team ID:** `W689RPSPTX`
- **iOS Bundle ID:** `com.savina.enterprise.platform`
- **VoIP Topic (`apns-topic`):** `com.savina.enterprise.platform.voip`

---

## 2. Mở rộng API đăng ký thiết bị (`/api/platform/v1/push/devices`)

Hiện tại app đang gọi:
- `POST /api/platform/v1/push/devices` với body `{ token, platform, deviceId }`
- `DELETE /api/platform/v1/push/devices` với body `{ token, deviceId }`

**Cần bổ sung phía BE:**
- Hỗ trợ lưu thêm **`voipToken`** (chuỗi hex từ PushKit của iOS, tách riêng khỏi `token` FCM) theo một trong 2 cách:
  1. Thêm field tùy chọn `voipToken?: string` vào `POST /api/platform/v1/push/devices` (cùng `deviceId`, `platform: 'ios'`), **hoặc**
  2. Cho phép `tokenType: 'fcm' | 'voip'` (mặc định `'fcm'`).
- Khi gọi `DELETE /api/platform/v1/push/devices` (đăng xuất), xóa/vô hiệu hóa cả `voipToken` gắn với `deviceId` đó.
- *(Khuyến nghị thêm cờ `apnsSandbox?: boolean` khi thiết bị đăng ký từ bản Debug Xcode để BE biết trỏ sang `api.sandbox.push.apple.com` thay vì `api.push.apple.com`.)*

---

## 3. Gửi Push khi có cuộc gọi (`call.incoming` / `call.cancelled`)

### 3.1. Đối với thiết bị iOS (dùng `voipToken` qua APNs HTTP/2)
- **Endpoint APNs:**
  - Production (TestFlight / App Store): `https://api.push.apple.com/3/device/{voipToken}`
  - Sandbox (Xcode Debug): `https://api.sandbox.push.apple.com/3/device/{voipToken}`
- **Headers bắt buộc:**
  - `authorization: bearer <JWT ký bằng AuthKey_SV9942D4MG.p8, iss=W689RPSPTX, kid=SV9942D4MG>`
  - `apns-push-type: voip`
  - `apns-topic: com.savina.enterprise.platform.voip`
  - `apns-priority: 10`
  - `apns-expiration: <unix_timestamp_hết_hạn_đổ_chuông>`
- **Payload JSON (khớp hợp đồng hiện tại của mobile):**
```json
{
  "type": "call.incoming",
  "callId": "<callId>",
  "conversationId": "<conversationId>",
  "media": "audio",
  "fromUserId": "<userId>",
  "fromName": "<Tên người gọi>",
  "groupName": "",
  "participantCount": 2,
  "ringTimeoutMs": 45000,
  "expiresAt": "2026-12-09T03:45:00.000Z",
  "deepLink": "/chat/<conversationId>"
}
```
- **Lưu ý quan trọng của Apple:**
  - Chỉ bắn `apns-push-type: voip` cho **`call.incoming`**.
  - **KHÔNG** bắn `apns-push-type: voip` cho `call.cancelled` hoặc tin nhắn chat thường (nếu iOS nhận VoIP push mà không bật CallKit ngay thì Apple sẽ thu hồi/chặn token).
  - Với `call.cancelled` khi app iOS đang tắt: gửi qua **FCM / APNs alert thường** (hoặc `content-available: 1` với `apns-push-type: background`) kèm `type: "call.cancelled"`, `callId`, `reason`, `handledBy`.

### 3.2. Đối với thiết bị Android (kiểm tra lại FCM Data-only)
Mobile đã có sẵn `firebaseMessagingBackgroundHandler` đọc gói FCM nền. Đảm bảo BE gửi Android đúng chuẩn sau:
- **Gửi Data-only message** (chỉ có block `data`, **KHÔNG** kèm block `notification`).
- Bắt buộc set **`android.priority = "high"`** và `android.ttl = "30s"`.
- Trong `data` gửi đầy đủ các key dạng chuỗi (`string`):
  - `type`: `"call.incoming"` hoặc `"call.cancelled"`
  - `callId`, `conversationId`, `media` (`"audio"` | `"video"`), `fromUserId`, `fromName`, `groupName`, `participantCount`, `ringTimeoutMs`, `expiresAt` (ISO UTC), `deepLink`
  - Nếu là `call.cancelled`: `callId`, `reason`, `handledBy`

---

## 4. Phía Mobile sẽ thực hiện ngay sau khi BE chốt xong mục 2
- Bật `Background Modes -> Voice over IP` trên Xcode (`Runner`).
- Tích hợp **PushKit (`PKPushRegistry`) + CallKit (`CXProvider`)** trên iOS để lấy `voipToken` gửi lên `/api/platform/v1/push/devices` và bật màn hình cuộc gọi gốc của iPhone khi có VoIP push.

---

## 5. Bắt máy nhanh, không phụ thuộc socket (17/12/2026)

**Nguyên nhân cũ (đã sửa ở mobile):** app đọc nhầm cookie hạn token `ep_access_expiry` (máy chủ ghi `ep_access_exp`) nên không bao giờ làm mới phiên trước hạn → app thức dậy từ CallKit/thông báo thì bắt tay socket bị 400, socket lùi dần 2 → 30 giây, trong khi đường bắt máy lại chờ socket tối đa 10 giây → hết chuông mà chưa vào phòng.

**Đường mới khi bấm Nghe (CallKit / thông báo / hộp trong app):**
1. `POST /api/realtime/v1/calls/:callId/accept` (REST, nhận + thẻ LiveKit một lượt). Phiên hết hạn thì interceptor làm mới MỘT lần (dùng chung với mọi request 401 khác) rồi gửi lại.
2. Có thẻ → nối LiveKit ngay; micro được mở song song với bắt tay.
3. Song song: ép socket nối lại ngay bằng cookie mới (bỏ nhịp lùi), nối xong thì hỏi `GET /calls/ringing`.
4. Máy chủ cũ trả 404 → lùi về socket `call.accept` + `POST /calls/:id/token` như trước. Từ chối: `POST .../decline`, 404 thì socket `call.decline`.
5. Mạng chập chờn: thử lại tối đa 12 giây rồi báo "Không kết nối được cuộc gọi. Kiểm tra mạng rồi thử lại." (không xoay mãi).

Nhật ký chẩn đoán trên máy: `[Call] REST accept <id>: ok in N ms`, `[Call] join <id>: accept …ms, token …ms, room …ms`.

**Socket realtime:** nhịp lùi 1 → 8 giây; nối lại NGAY khi app trở lại phía trước, mạng đổi (wifi ↔ 4G), hoặc bắt tay bị 400/401/403 (làm mới phiên một lần, tối đa mỗi 30 giây).

**iOS CallKit — âm thanh:** khi bấm Nghe, native đặt `playAndRecord` + `voiceChat` (chưa bật phiên) và khoá động cơ âm thanh LiveKit; `provider(_:didActivate:)` mới mở khoá (`LiveKitPlugin.setEngineAvailability`). Dart đặt LiveKit ở chế độ `externalCallSystem` cho cuộc nhận từ CallKit (LiveKit không tự bật/tắt phiên), hết cuộc trả về tự quản. Nút tắt tiếng của CallKit bật/tắt micro thật. Cuộc gọi hiện trong Nhật ký cuộc gọi của iPhone (handle = id hội thoại), bấm vào → gọi lại hội thoại đó (`INStartCallIntent`). Gói VoIP không cần đổ chuông (app đang mở, cuộc đã xong) báo qua bộ báo riêng không ghi Nhật ký.

**Android:** dịch vụ nền loại micro được bật ngay lúc đang nối (app ở trước, đã có quyền micro) để tắt màn hình không mất micro; gọi thoại loa trong thì áp tai tắt màn hình (cảm biến tiệm cận).
