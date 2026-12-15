import 'package:flutter/foundation.dart';

import '../data/report_api.dart';
import '../domain/report_models.dart';

/// Điểm truy cập dùng chung của ứng dụng Báo cáo: API và năng lực người xem (`/reports/capabilities`) lưu tạm.
/// Mục "Báo cáo" ở menu chỉ hiện khi [capabilities] khác null (máy chủ trả 200).
class ReportScope {
  ReportScope._();
  static final ReportScope instance = ReportScope._();

  ReportApi api = DioReportApi.instance;

  final ValueNotifier<ReportCapabilities?> capabilities = ValueNotifier<ReportCapabilities?>(null);
  DateTime? _loadedAt;
  Future<ReportCapabilities?>? _inflight;
  int _generation = 0;

  static const Duration _maxAge = Duration(minutes: 5);

  /// Lấy năng lực (dùng bản lưu nếu còn mới). Lỗi mạng giữ bản cũ; 403 thì về null (ẩn mục).
  Future<ReportCapabilities?> ensureCapabilities({bool force = false}) {
    final fresh = _loadedAt != null && DateTime.now().difference(_loadedAt!) < _maxAge;
    if (!force && fresh) return Future.value(capabilities.value);
    final running = _inflight;
    if (running != null) return running;
    final generation = _generation;
    late final Future<ReportCapabilities?> call;
    call =
        () async {
          try {
            final caps = await api.capabilities();
            if (generation == _generation) {
              capabilities.value = caps;
              _loadedAt = DateTime.now();
            }
            return caps;
          } catch (_) {
            return capabilities.value;
          }
        }().whenComplete(() {
          if (identical(_inflight, call)) _inflight = null;
        });
    return _inflight = call;
  }

  /// Đăng xuất / đổi công ty: bỏ năng lực đã lưu.
  void reset() {
    _generation++;
    _inflight = null;
    _loadedAt = null;
    capabilities.value = null;
  }

  @visibleForTesting
  void debugSet(ReportApi fake, {ReportCapabilities? caps}) {
    api = fake;
    _generation++;
    _inflight = null;
    capabilities.value = caps;
    _loadedAt = caps == null ? null : DateTime.now();
  }
}
