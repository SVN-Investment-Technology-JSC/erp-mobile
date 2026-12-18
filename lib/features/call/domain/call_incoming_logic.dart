/// Logic thuần (không phụ thuộc Flutter) của trải nghiệm cuộc gọi đến kiểu điện thoại: hiện ở đâu (màn trong app hay thông báo
/// cuộc gọi của hệ thống), bấm thông báo thì có tắt chuông không, và cần nhắc người dùng bật quyền nào để cuộc gọi đến hiện
/// toàn màn hình / đổ chuông khi app tắt.
library;

import 'call_push_logic.dart';

/// Nơi hiện cuộc gọi đến.
enum CallRingSurface {
  /// App đang hiện trên màn hình: màn cuộc gọi đến toàn màn hình trong app + chuông/rung của app.
  inAppScreen,

  /// App ở nền / tắt màn hình / đã tắt hẳn: thông báo cuộc gọi của hệ thống (chuông hệ thống, toàn màn hình khi máy khoá).
  systemNotification,
}

CallRingSurface callRingSurface({required bool appVisible}) =>
    appVisible ? CallRingSurface.inAppScreen : CallRingSurface.systemNotification;

/// Ý định mở app từ thông báo cuộc gọi có tắt chuông/thông báo ngay không. Chỉ "hiện màn cuộc gọi đến" (thân thông báo / màn
/// toàn màn hình khi máy khoá) là KHÔNG: cuộc gọi vẫn đang đổ chuông, app chỉ hiện màn Nghe/Từ chối.
bool callLaunchStopsRinging(CallNotificationAction action) => action != CallNotificationAction.show;

/* ------------------------------------------------------------ hướng dẫn quyền */

/// Một việc người dùng cần bật để cuộc gọi đến đổ chuông/hiện toàn màn hình khi app tắt.
enum CallSetupIssue {
  /// Tắt thông báo của app, hoặc kênh "Cuộc gọi đến" bị hạ xuống im lặng/không nổi.
  notifications,

  /// Android 14+: chưa cấp "Thông báo toàn màn hình".
  fullScreen,

  /// Chưa cấp "Hiển thị trên ứng dụng khác": đang dùng app khác mà máy tắt "thông báo nổi" (Vivo, Oppo, Xiaomi...) thì cuộc gọi
  /// đến chỉ RUNG, không hiện gì; có quyền này app tự mở màn cuộc gọi đến lên trên như Zalo.
  overlay,

  /// App đang bị tối ưu pin (máy có thể không giao push khi app tắt).
  battery,

  /// Máy Xiaomi/Oppo/Vivo/Realme...: mặc định chặn hiện trên màn hình khoá, cửa sổ bật lên khi chạy nền, tự khởi động.
  oemRestrictions,
}

/// Các hãng có lớp giao diện mặc định chặn app chạy nền / hiện trên màn hình khoá (cần bật tay).
const Set<String> kCallRestrictiveOems = {
  'xiaomi', 'redmi', 'poco', 'oppo', 'realme', 'oneplus', 'vivo', 'iqoo', 'huawei', 'honor', 'samsung', //
};

bool isRestrictiveOem(String manufacturer) => kCallRestrictiveOems.contains(manufacturer.trim().toLowerCase());

/// Mức quan trọng của kênh thông báo (Android): dưới `IMPORTANCE_HIGH` (4) thì không nổi lên, không toàn màn hình.
const int kAndroidImportanceHigh = 4;

/// Những việc cần nhắc. [channelImportance] = -1 khi kênh chưa được tạo (chưa có cuộc gọi nào): không coi là lỗi.
List<CallSetupIssue> callSetupIssues({
  required bool notificationsEnabled,
  required int channelImportance,
  required bool canUseFullScreenIntent,
  required bool ignoringBatteryOptimizations,
  required String manufacturer,
  bool canDrawOverlays = true,
}) {
  return [
    if (!notificationsEnabled || (channelImportance >= 0 && channelImportance < kAndroidImportanceHigh)) CallSetupIssue.notifications,
    if (!canUseFullScreenIntent) CallSetupIssue.fullScreen,
    if (!canDrawOverlays) CallSetupIssue.overlay,
    if (!ignoringBatteryOptimizations) CallSetupIssue.battery,
    if (isRestrictiveOem(manufacturer)) CallSetupIssue.oemRestrictions,
  ];
}

/// Có nên hiện hộp hướng dẫn một lần không: chỉ khi có việc cần làm mà người dùng CHƯA được nhắc về nó (lần nhắc trước ghi
/// danh sách việc lúc đó; nay có việc mới thì nhắc lại một lần).
bool shouldPromptCallSetup(List<CallSetupIssue> issues, Set<String> alreadyPrompted) =>
    issues.any((issue) => !alreadyPrompted.contains(issue.name));
