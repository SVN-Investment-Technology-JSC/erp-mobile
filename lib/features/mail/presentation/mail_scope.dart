import 'package:flutter/foundation.dart';

import '../data/mail_api.dart';
import '../domain/mail_models.dart';

/// Điểm truy cập dùng chung của ứng dụng Mail: API và trạng thái người dùng (`/mail/status`) lưu tạm.
/// Mục "Mail" ở menu chỉ hiện khi [status] khác null (người này có `mail.use`).
class MailScope {
  MailScope._();
  static final MailScope instance = MailScope._();

  MailApi api = DioMailApi.instance;

  final ValueNotifier<MailStatus?> status = ValueNotifier<MailStatus?>(null);
  DateTime? _loadedAt;
  Future<MailStatus?>? _inflight;
  int _generation = 0;

  static const Duration _maxAge = Duration(minutes: 5);

  Future<MailStatus?> ensureStatus({bool force = false}) {
    final fresh = _loadedAt != null && DateTime.now().difference(_loadedAt!) < _maxAge;
    if (!force && fresh) return Future.value(status.value);
    final running = _inflight;
    if (running != null) return running;
    final generation = _generation;
    late final Future<MailStatus?> call;
    call = () async {
      try {
        final value = await api.status();
        if (generation == _generation) {
          status.value = value.canUse ? value : null;
          _loadedAt = DateTime.now();
        }
        return status.value;
      } on MailApiException catch (e) {
        // 403: không có quyền → ẩn mục. Lỗi mạng giữ bản cũ.
        if (e.status == 403 && generation == _generation) {
          status.value = null;
          _loadedAt = DateTime.now();
        }
        return status.value;
      } catch (_) {
        return status.value;
      }
    }().whenComplete(() {
      if (identical(_inflight, call)) _inflight = null;
    });
    return _inflight = call;
  }

  /// Đăng xuất / đổi công ty: bỏ trạng thái đã lưu.
  void reset() {
    _generation++;
    _inflight = null;
    _loadedAt = null;
    status.value = null;
  }

  @visibleForTesting
  void debugSet(MailApi fake, {MailStatus? value}) {
    api = fake;
    _generation++;
    _inflight = null;
    status.value = value;
    _loadedAt = value == null ? null : DateTime.now();
  }
}
