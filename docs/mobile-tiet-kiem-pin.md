# Tiết kiệm pin — quy tắc cho app mobile

## Nguyên tắc
1. **Ở nền không polling HTTP.** Khi app không ở `resumed`, không được có `Timer`/`Stream.periodic` nào gọi mạng hay `setState`. Cập nhật khi ở nền do FCM (đẩy) và realtime lo; quay lại foreground thì tải bù MỘT lần.
2. **Mọi hẹn giờ lặp phải dùng `PollingController`** (`lib/core/lifecycle/polling_controller.dart`), không dùng `Timer.periodic` trần. Test `test/core/lifecycle/no_raw_periodic_timer_test.dart` sẽ báo lỗi nếu thêm mới ngoài danh sách ngoại lệ đã rà soát.
3. **Polling chỉ là dự phòng của realtime.** Dùng `intervalResolver` + `rescheduleOn: RealtimeService.instance.connection`: dài (60–90 giây) khi socket tốt, ngắn khi socket mất.
4. **Màn hình bị che cũng dừng.** Trong `didChangeDependencies()` gọi `syncPollingVisibility(controller, context)` (dựa trên `TickerMode`): route khác đè lên hoặc tab ẩn thì tạm dừng, hiện lại thì chạy bù.
5. **Gộp lệnh gọi mạng** mỗi chu kỳ (`Future.wait`), không để mỗi widget tự hẹn giờ cho cùng dữ liệu.
6. Tài nguyên phần cứng (mic, camera, chuông, rung, ghi âm, giữ sáng màn hình, GPS) phải có đường nhả ở MỌI lối thoát: thành công, lỗi, đăng xuất, thu nhỏ, app bị đóng, và một chốt thời gian tối đa nếu có thể.

## Cách dùng
```dart
late final PollingController _poll;

@override
void initState() {
  super.initState();
  _poll = PollingController(
    name: 'ten_man_hinh',                    // tên cho bộ đếm gỡ lỗi
    interval: const Duration(seconds: 30),
    intervalResolver: () => RealtimeService.instance.isConnected
        ? const Duration(seconds: 90) : const Duration(seconds: 30),
    rescheduleOn: RealtimeService.instance.connection,
    onTick: _refreshSilently,                // ném lỗi => giãn chu kỳ x2, x4... (tối đa maxBackoffFactor)
  )..start();
}

@override
void didChangeDependencies() {
  super.didChangeDependencies();
  syncPollingVisibility(_poll, context);
}

@override
void dispose() { _poll.dispose(); super.dispose(); }
```
Hành vi: ở nền/ẩn thì không có Timer; quay lại, nếu quá hạn thì chạy bù đúng một lần (không dồn lượt); không bao giờ chạy chồng; `markFresh()` khi vừa tải bằng đường khác.

## Danh mục đã chuyển sang PollingController
Thông báo (25s, 90s khi socket tốt), chat toàn cục (30s/90s, 3 lệnh gọi song song), luồng chat (15s/45s), bình luận đơn HRM (15s), danh sách quy trình (15s), sheet quy trình (5s), các bước quy trình của việc (20s), chờ mở hồ sơ quy trình (3s, tối đa 40s), giám sát chấm công (60s), đồng hồ chấm công (1s), đồng hồ bảng HRM (30s), quyền tài chính (2 phút), đồng hồ màn gọi / thanh gọi thu nhỏ (1s), đồng hồ ghi âm (500ms).

Ngoại lệ có chủ đích: heartbeat cuộc gọi (phải chạy khi gọi ở nền), rung dự phòng khi đổ chuông (chốt 95 giây), tự cuộn kéo thả kanban, thanh tiến trình phân tích.

## Checklist rò rỉ khi review PR
- [ ] Mọi `Timer`, `StreamSubscription`, `AnimationController`, `ChangeNotifier`, listener có huỷ trong `dispose()`.
- [ ] Chuông/rung/nhạc chờ: có `stop()` ở nghe, từ chối, huỷ, hết giờ, đăng xuất, lỗi. Native có chốt thời gian tối đa (`EpCallRingPlugin.MAX_RING_MS`, `CallRinger.maxRing`).
- [ ] Giữ sáng màn hình (`ScreenAwakeHolder`): `release` ở mọi pha kết thúc, `releaseAll` khi đăng xuất.
- [ ] Ghi âm: dừng bộ mã hoá + luồng đọc mic khi hết cuộc hoặc engine bị gỡ (`CallRecording`).
- [ ] Room LiveKit: `disconnect()` khi rời/lỗi; mic/camera tắt khi thu nhỏ nếu không cần.
- [ ] Video: tạm dừng khi app ra nền (`SocialVideoPlayer`).
- [ ] GPS: chỉ lấy một lần khi cần (`getCurrentPosition`, `timeLimit`); không dùng `getPositionStream` ở nền.
- [ ] Không thêm socket/stream thứ hai ngoài `RealtimeService`.

## Tự kiểm
**Bộ đếm gỡ lỗi (bản debug):** mỗi phút log `[Polling] chat=.., notifications=..` (`PollingStats`). Để app ở nền 5 phút: các số phải dừng (chỉ có heartbeat khi đang gọi).

**adb batterystats:**
```
adb shell dumpsys batterystats --reset
adb shell dumpsys battery unplug      # (hoặc rút cáp)
# dùng/để app ở nền 30 phút, tắt màn hình
adb shell dumpsys batterystats --charged <applicationId> > bs.txt
adb shell dumpsys batterystats | grep -A40 "Estimated power use"
adb shell dumpsys power | grep -i "wake lock"      # không được có wake lock của app khi rảnh
adb shell dumpsys alarm | grep <applicationId>      # số alarm đánh thức
adb shell dumpsys battery reset
```
Xem `Wifi Running`, `Mobile radio active`, `Foreground`, `partial wake lock`, `JobScheduler`. Radio di động bật nhiều khi ở nền là dấu hiệu còn polling.

**Android Studio Energy Profiler:** Profiler > Energy; ghi 5 phút với app ở nền; không được có Network request đều đặn, Wake lock, Alarm.
