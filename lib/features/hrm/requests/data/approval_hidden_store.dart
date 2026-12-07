import 'package:flutter/foundation.dart';

import '../domain/approval_progress_logic.dart';

/// Các đơn tôi vừa duyệt xong trong phiên (hoặc nhận 409 `HRM_ALREADY_APPROVED_BY_ME`): ẩn khỏi mọi danh sách
/// "cần tôi xử lý" ngay, không đợi tải lại. Là đường dự phòng cho máy chủ cũ chưa có cờ `myPartDone`; nhớ trong bộ nhớ
/// đến khi mở lại ứng dụng. Rút lại duyệt thì gỡ khỏi tập này.
class ApprovalHiddenStore extends ChangeNotifier {
  ApprovalHiddenStore();

  static final ApprovalHiddenStore instance = ApprovalHiddenStore();

  final Set<String> _keys = {};

  Set<String> get keys => Set.unmodifiable(_keys);

  bool isHidden(String kind, String id) => _keys.contains(directApprovalKey(kind, id));

  void hide(String kind, String id) {
    if (_keys.add(directApprovalKey(kind, id))) notifyListeners();
  }

  void unhide(String kind, String id) {
    if (_keys.remove(directApprovalKey(kind, id))) notifyListeners();
  }

  void clear() {
    if (_keys.isEmpty) return;
    _keys.clear();
    notifyListeners();
  }
}
