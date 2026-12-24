import 'package:flutter/foundation.dart';

import '../../../chat/presentation/thread/chat_composer_trigger.dart';
import 'connect_chat_thread_backend.dart';

/// Dựng bảng chọn cho một khung chat kênh khách (có đủ hội thoại, nguồn dữ liệu, phía khách/nhân viên qua [backend]).
typedef ConnectComposerTriggerFactory = ChatComposerTrigger Function(ConnectChatThreadBackend backend);

/// CHỖ CẮM ô soạn của kênh khách (web `registerConnectComposerTrigger`): phần khác (vd. "#" gắn đơn/chứng từ) đăng ký bảng chọn cho một phía
/// mà không phải sửa khung chat. Ký tự đã có bảng thì bảng đăng ký sau thay bảng trước. Trả hàm gỡ.
class ConnectComposerTriggers {
  ConnectComposerTriggers._();

  static final Map<bool, Map<String, ConnectComposerTriggerFactory>> _bySide = {false: {}, true: {}};

  /// [staff] true: ô soạn nhân viên ("Trả lời… (gõ / để chèn mẫu, # để gắn chứng từ)"); false: ô soạn khách ("Nhắn tin, gõ # để gắn đơn…").
  static VoidCallback register({required bool staff, required String char, required ConnectComposerTriggerFactory factory}) {
    _bySide[staff]![char] = factory;
    return () {
      if (identical(_bySide[staff]![char], factory)) _bySide[staff]!.remove(char);
    };
  }

  static Map<String, ConnectComposerTriggerFactory> of({required bool staff}) => Map.unmodifiable(_bySide[staff]!);

  @visibleForTesting
  static void reset() {
    _bySide[false]!.clear();
    _bySide[true]!.clear();
  }
}
