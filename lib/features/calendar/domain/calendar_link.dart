/// Đọc liên kết mở Lịch biểu từ thông báo/web (`contracts-calendar`):
/// - `/calendar?event=<id>[&at=<ISO lần lặp>]` → mở chi tiết lịch (`calendarEventLink`);
/// - `/calendar?dispatch=<id>&at=<giờ bắt đầu>` → tab Điều xe, đúng tháng, mở lịch điều xe (`fleetDispatchLink`);
/// - `/calendar?fleetRequest=<id>` → tab Điều xe, mở đăng ký xe (người duyệt vào hộp duyệt; `fleetRequestLink`).
/// Liên kết cũ `/calendar` (không tham số) chỉ mở trang.
class CalendarLink {
  final String? eventId;
  final String? dispatchId;
  final String? fleetRequestId;

  /// Chuỗi `at` nguyên gốc (ISO): lần lặp của lịch, hoặc giờ bắt đầu của lịch điều xe.
  final String? at;

  const CalendarLink({this.eventId, this.dispatchId, this.fleetRequestId, this.at});

  bool get isDispatch => (dispatchId ?? '').isNotEmpty;

  /// Ngày (giờ máy) để mở tháng chứa mục; `at` hỏng hoặc vắng thì null.
  DateTime? get atLocal {
    final raw = at;
    if (raw == null || raw.isEmpty) return null;
    return DateTime.tryParse(raw)?.toLocal();
  }

  static String? _clean(String? value) {
    final v = value?.trim();
    if (v == null || v.isEmpty || v.length > 100) return null;
    return v;
  }

  /// [link] là đường dẫn tương đối (`/calendar?...`) hoặc URL đầy đủ.
  static CalendarLink parse(String link) {
    final trimmed = link.trim();
    final normalized = trimmed.startsWith('http')
        ? trimmed
        : 'https://link.invalid/${trimmed.replaceFirst(RegExp(r'^/+'), '')}';
    final uri = Uri.tryParse(normalized);
    if (uri == null) return const CalendarLink();
    final q = uri.queryParameters;
    final at = q['at']?.trim();
    return CalendarLink(
      eventId: _clean(q['event']),
      dispatchId: _clean(q['dispatch']),
      fleetRequestId: _clean(q['fleetRequest']),
      at: (at == null || at.isEmpty) ? null : at,
    );
  }
}
