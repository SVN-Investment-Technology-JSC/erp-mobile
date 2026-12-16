# Cập nhật phiên bản app SVN ERP (báo bản mới / bắt buộc cập nhật)

Mã: `lib/core/app_update/` (logic, bộ điều khiển, dịch vụ, giao diện). Máy chủ: `docs/mobile-app-version.md` của repo ERP
(trang Super admin **/platform/mobile-app-version**, endpoint công khai, push, tự phát hiện).

## Cách app quyết định

1. **Nguồn chính** — cấu hình do Super admin đặt: `GET {API}/api/platform/v1/public/mobile-app-version` (không cần đăng
   nhập). Mỗi nền tảng có: phiên bản + build mới nhất, phiên bản + build tối thiểu bắt buộc, link store, ghi chú, bật nhắc,
   số giờ hoãn.
2. **Nguồn phụ** — Android: Google Play In-App Updates (chỉ chạy khi app CÀI TỪ CH Play; dùng để cập nhật ngay trong app).
   iOS: iTunes lookup (chỉ hỏi khi cấu hình chưa có số hoặc gọi cấu hình lỗi).
3. So theo **phiên bản rồi build** (Android build = `versionCode`, iOS build = `CFBundleVersion`; thiếu build một bên thì
   chỉ so phiên bản).
   - Dưới **tối thiểu** → màn chặn "Cần cập nhật", chỉ có nút Cập nhật. Đang có cuộc gọi/họp thì **chờ** cuộc gọi kết thúc
     mới hiện (không cắt ngang cuộc gọi).
   - Dưới **mới nhất** (và đang bật nhắc) → thẻ nổi "Có bản x.y.z" + "Để sau" / "Cập nhật". "Để sau" hoãn đúng bản đó theo
     số giờ cấu hình; bản cao hơn thì nhắc lại ngay.
   - "Cập nhật": Android cài từ Play → tải nền (flexible), xong hiện "Khởi động lại"; bắt buộc → màn cập nhật của Play
     (immediate); không cài từ Play / Play chưa thấy bản mới → mở CH Play. iOS → mở App Store.
4. **Khi nào kiểm**: mỗi lần mở app và mỗi lần quay lại từ nền (kể cả ở màn đăng nhập), chống gọi dồn 5 phút; chỉ ghi mốc
   khi kiểm thành công (mất mạng thì lần sau kiểm lại ngay). Bản debug không tự kiểm, trừ khi chạy với
   `--dart-define=APP_UPDATE_DEBUG=true`; nút "Kiểm tra cập nhật" luôn chạy.
5. **Push "Đã có SVN ERP x.y.z"** (`type: app.update`) do máy chủ gửi khi phát hành: app đang mở → hiện thẻ ngay; bấm thông
   báo → vào luồng cập nhật. App gửi `appVersion`/`appBuild` khi đăng ký thiết bị để máy chủ chỉ đẩy cho máy còn bản cũ.
6. Tab **Tài khoản** → mục "Phiên bản": "SVN ERP 1.4.0 (31)" (đọc thật từ máy), trạng thái ("Đang dùng bản mới nhất" /
   "Có bản …" + Cập nhật / "Không kiểm được" + Thử lại), nút "Kiểm tra cập nhật"; chấm đỏ ở biểu tượng tab khi có bản mới.

## Quy trình mỗi lần phát hành

1. Tăng `version: x.y.z+N` trong `pubspec.yaml` (N = build, luôn tăng; Android dùng làm `versionCode`).
2. Build và đẩy lên store (Play Console, App Store Connect). Chờ store **duyệt và phát hành xong** (Play: rollout tới
   production; App Store: "Ready for Distribution").
3. Vào Super admin → **Phiên bản ứng dụng di động**:
   - Bấm "Lấy từ store" (iOS) hoặc tự gõ: **Phiên bản mới nhất** = x.y.z, **Build** = N (Android bắt buộc nên có build).
   - Sửa **Ghi chú phát hành** (tiếng Việt, ngắn — hiện trong app và trong thông báo).
   - **Lưu**. Nếu bật "Tự gửi thông báo khi có bản mới" thì máy chủ đẩy thông báo cho máy còn bản cũ (một lần cho mỗi
     nền tảng + phiên bản); nếu không, bấm **Gửi thông báo ngay**.
   - Lần đầu tiên điền phiên bản chỉ đặt mốc, KHÔNG tự gửi (máy bản ≤ 1.4.0 chưa báo phiên bản nên sẽ bị gửi nhầm);
     muốn báo thì bấm "Gửi thông báo ngay".
4. **Không** điền "mới nhất" trước khi store duyệt xong: người dùng bấm Cập nhật sẽ thấy store chưa có bản đó.
5. Có thể bật **Tự phát hiện**: máy chủ hỏi App Store mỗi 15 phút (cấu hình được) và tự cập nhật bản iOS mới nhất; Android
   cần dán JSON service account Google Play Developer API (không có thì Android phải lưu tay như bước 3).

### Khi nào đặt "tối thiểu bắt buộc"

Chỉ khi bản cũ **không dùng được nữa hoặc gây hại**: đổi API phá tương thích, lỗi bảo mật, lỗi làm sai dữ liệu. Đặt tối
thiểu = bản đầu tiên đã sửa (version + build). Mọi máy dưới mức đó bị chặn tới khi cập nhật. Đặt sau khi store đã phát
hành bản đó cho mọi người (Play: rollout 100%), nếu không người dùng bị chặn mà store chưa có bản để cập nhật. Bình
thường để trống.

## Thử trên máy thật

**Android** (In-App Updates chỉ chạy khi app cài TỪ Google Play — APK cài tay luôn báo lỗi "-10" và app chỉ dùng cấu
hình + mở CH Play):
1. Play Console → **Internal app sharing**: tải lên bản build N (cài vào máy qua link), rồi tải bản N+1 và mở link của
   N+1 trên máy (không bấm cài) để Play biết có bản mới. Hoặc dùng **Internal testing** với tài khoản tester.
2. Mở app bản N: thẻ "Có bản …" hiện khi Super admin đã đặt mới nhất = N+1 (hoặc khi chưa đặt mà Play thấy bản mới thì
   hiện "Có bản mới"). Bấm Cập nhật → hộp của Play → tải nền → "Khởi động lại".
3. Thử bắt buộc: đặt tối thiểu = N+1 → mở lại app → màn chặn → Cập nhật → màn immediate của Play.
4. Thử APK cài tay: thẻ vẫn hiện (theo cấu hình), Cập nhật mở CH Play.
5. Thử push: lưu phiên bản mới ở Super admin (bật tự gửi) hoặc "Gửi thông báo ngay" → app đang mở hiện thẻ; app ở nền
   có thông báo, bấm vào → luồng cập nhật.

**iOS**: TestFlight **không** xuất hiện trên iTunes lookup → mọi thử nghiệm dựa endpoint của mình.
1. Cài bản TestFlight build N. Ở Super admin đặt mới nhất iOS = phiên bản cao hơn → mở app → thẻ "Có bản …" → Cập nhật mở
   App Store (trang app thật).
2. Đặt tối thiểu cao hơn bản đang chạy → màn chặn. Đặt lại như cũ sau khi thử.
3. Push: như Android (máy phải đăng ký thông báo).

Nhật ký: `flutter logs` lọc `[AppUpdate]` — mỗi lần kiểm in bản đang chạy, cấu hình, Play/iTunes và kết luận.

## Vì sao trước đây không báo (16/12/2026)

- Mã báo cập nhật chỉ có từ bản **1.3.2** (App Store phát hành 14/12 18:45 UTC), bản 1.4.0 ra sau đó ~24 giờ (15/12
  18:53 UTC). Mọi máy đang ở ≤ 1.3.1 **không có mã kiểm** nên không bao giờ báo được; chỉ máy đã lên 1.3.2 trong khoảng
  24 giờ đó mới có thể thấy 1.4.0 (iPhone thường tự cập nhật ban đêm nên nhiều máy đã ở 1.4.0, không còn gì để báo).
- Android chỉ dựa In-App Updates: máy cài bằng APK (cách phát hành nội bộ thường dùng) luôn lỗi và lỗi bị nuốt im lặng;
  máy cài từ Play cũng chỉ thấy bản mới khi Play đã đẩy bản đó tới máy (rollout dần, cache Play nhiều giờ).
- Kiểm tối đa 1 lần / 6 giờ và ghi mốc TRƯỚC khi kiểm (lỗi mạng/khởi động lạnh làm im 6 giờ), chỉ kiểm sau đăng nhập,
  không có nút kiểm tay, mục Phiên bản ghi cứng "1.0.0" nên không ai biết máy đang ở bản nào.
- Bản mới (cấu hình Super admin + push + tự phát hiện) chỉ có tác dụng với máy đã cài bản chứa mã này; máy bản cũ vẫn
  nhận được **thông báo đẩy** "Đã có SVN ERP x.y.z" (gói có khối hiển thị nên hệ điều hành tự hiện) — bấm vào chỉ mở app,
  người dùng tự vào store cập nhật một lần.
