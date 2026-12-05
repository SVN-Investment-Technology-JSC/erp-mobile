import 'package:flutter/foundation.dart';

import '../../domain/maintenance_plan.dart';

/// Bản nháp của ma trận (web `MaintenanceMatrixBoard`): mỗi thiết bị một [MaintDraft], tick nhiều ô rồi mới lưu một lần.
/// Dùng chung giữa danh sách thiết bị và màn chi tiết một thiết bị.
class MatrixDraftController extends ChangeNotifier {
  final Map<String, MaintDraft> _drafts = {};
  Map<String, MaintMatrixRow> _prev = {};

  /// Nạp lại ma trận KHÔNG được xoá thay đổi chưa lưu: hàng nào người dùng đã sửa so với bản máy chủ trước đó thì giữ
  /// nguyên bản nháp, chỉ hàng chưa sửa mới lấy dữ liệu mới.
  ///
  /// Không báo người nghe: hàm này chạy trong `didUpdateWidget`, lúc đó không được đánh dấu dựng lại màn khác. Nơi gọi
  /// gọi [touch] sau khung hình.
  void sync(List<MaintMatrixRow> rows) {
    final next = <String, MaintDraft>{};
    for (final row in rows) {
      final code = row.asset.code;
      final draft = _drafts[code];
      final before = _prev[code];
      final edited = draft != null && before != null && !draft.sameAs(MaintDraft.fromRow(before));
      next[code] = edited ? draft : MaintDraft.fromRow(row);
    }
    _drafts
      ..clear()
      ..addAll(next);
    _prev = {for (final r in rows) r.asset.code: r};
  }

  /// Báo người nghe dựng lại (sau [sync]).
  void touch() => notifyListeners();

  MaintDraft draftOf(MaintMatrixRow row) => _drafts[row.asset.code] ?? MaintDraft.fromRow(row);

  bool isDirty(MaintMatrixRow row) {
    final d = _drafts[row.asset.code];
    return d != null && !d.sameAs(MaintDraft.fromRow(row));
  }

  List<MaintMatrixRow> dirtyRows(List<MaintMatrixRow> rows) => rows.where(isDirty).toList();

  void mutate(MaintMatrixRow row, MaintDraft Function(MaintDraft) change) {
    _drafts[row.asset.code] = change(draftOf(row));
    notifyListeners();
  }

  void discard(Iterable<MaintMatrixRow> rows) {
    for (final r in rows) {
      _drafts[r.asset.code] = MaintDraft.fromRow(r);
    }
    notifyListeners();
  }
}
