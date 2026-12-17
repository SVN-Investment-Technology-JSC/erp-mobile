import 'dart:math';

import 'post_approval_edit_models.dart';

/// Logic thuần của "Chỉnh sửa đơn đã duyệt": loại đơn có nút, giá trị ban đầu của biểu mẫu, nội dung gửi lên (chỉ trường
/// đã đổi), lỗi máy chủ và định dạng hiển thị. Thẩm quyền thật do máy chủ quyết định (`capability`); ở đây chỉ để ẩn/hiện
/// nút và chặn lỗi nhập hiển nhiên. Khớp web `post-approval-edit-model.ts` và `request-revision-model.ts`.

/// Loại đơn sửa được sau duyệt (khoá API; khoá màn duyệt `ATTENDANCE`... được đổi qua [postApprovalKindOf]).
const kPostApprovalKinds = {'leave', 'ot', 'business_trip', 'correction', 'shift_change', 'advance'};

/// Chuẩn hoá khoá loại đơn; null khi loại đơn chưa hỗ trợ (đính chính hồ sơ, đơn tuỳ chỉnh).
String? postApprovalKindOf(String? kind) {
  var key = (kind ?? '').trim().toLowerCase();
  if (key == 'attendance' || key == 'attendance_correction') key = 'correction';
  if (key == 'overtime') key = 'ot';
  if (key == 'trip') key = 'business_trip';
  return kPostApprovalKinds.contains(key) ? key : null;
}

/// Hiện nút "Chỉnh sửa" khi đơn ĐÃ DUYỆT, loại đơn hỗ trợ và máy chủ báo người dùng sửa được.
/// Chủ đơn không có nút (máy chủ trả `canEdit = false` với `SELF_EDIT`).
bool showEditApprovedButton({
  required bool isApproved,
  required String? kind,
  required HrmPostApprovalCapability? capability,
}) {
  if (!isApproved || postApprovalKindOf(kind) == null) return false;
  return capability != null && capability.canEdit;
}

/// Mã lý do máy chủ -> câu tiếng Việt (dùng khi máy chủ không kèm `reason`).
const _capabilityReasons = {
  'NOT_APPROVED': 'Đơn chưa ở trạng thái đã duyệt.',
  'UNSUPPORTED_KIND': 'Loại đơn này chưa chỉnh sửa sau duyệt được.',
  'SELF_EDIT': 'Bạn không thể tự chỉnh sửa đơn của chính mình.',
  'NOT_AUTHORIZED': 'Bạn không có thẩm quyền chỉnh sửa đơn này.',
  'APPROVERS_DISABLED': 'Loại đơn này đang tắt "Cho phép sửa sau khi duyệt" với người duyệt.',
  'PROXY_CREATOR': 'Người tạo hộ không tự chỉnh sửa đơn mình tạo hộ.',
  'PERIOD_LOCKED': 'Kỳ công/lương đã chốt, cần mở lại kỳ trước khi sửa.',
  'PROCEDURE_NOT_SETTLED': 'Hồ sơ quy trình của đơn chưa hoàn tất.',
  'NOT_MIGRATED': 'Đơn này thuộc dữ liệu cũ nên chưa chỉnh sửa sau duyệt được.',
};

/// Lý do không sửa được, để hiện cho người dùng; rỗng khi sửa được.
String postApprovalBlockedMessage(HrmPostApprovalCapability cap) {
  if (cap.canEdit) return '';
  final reason = (cap.reason ?? '').trim();
  if (reason.isNotEmpty) return reason;
  return _capabilityReasons[cap.reasonCode ?? ''] ?? 'Không chỉnh sửa được đơn này.';
}

/// Chuẩn hoá lý do chỉnh sửa (gom khoảng trắng).
String normalizeEditReason(String raw) => raw.trim().replaceAll(RegExp(r'\s+'), ' ');

/// Lý do chỉnh sửa: bắt buộc, từ 5 đến 2000 ký tự. Trả thông báo lỗi hoặc null khi hợp lệ.
String? validateEditReason(String raw) {
  final text = normalizeEditReason(raw);
  if (text.isEmpty) return 'Nhập lý do chỉnh sửa.';
  if (text.length < 5) return 'Lý do chỉnh sửa cần ít nhất 5 ký tự.';
  if (text.length > 2000) return 'Lý do chỉnh sửa tối đa 2000 ký tự.';
  return null;
}

/// Lỗi nhập chưa hợp lệ ở biểu mẫu (thông báo tiếng Việt, hiện thẳng cho người dùng).
class PostApprovalInputError implements Exception {
  final String message;
  const PostApprovalInputError(this.message);
  @override
  String toString() => message;
}

String _pad(int n) => n.toString().padLeft(2, '0');

/// `yyyy-MM-ddTHH:mm` giờ địa phương (định dạng `fromAt`/`toAt` gửi lên).
String formatLocalDateTime(DateTime dt) =>
    '${dt.year.toString().padLeft(4, '0')}-${_pad(dt.month)}-${_pad(dt.day)}T${_pad(dt.hour)}:${_pad(dt.minute)}';

/// `yyyy-MM-dd`.
String formatLocalDate(DateTime dt) => '${dt.year.toString().padLeft(4, '0')}-${_pad(dt.month)}-${_pad(dt.day)}';

/// Mốc thời gian (ISO hoặc `yyyy-MM-ddTHH:mm`) -> `yyyy-MM-ddTHH:mm` theo giờ thiết bị; rỗng nếu không đọc được.
String localDateTimeOf(Object? value) {
  if (value is! String || value.isEmpty) return '';
  if (RegExp(r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}$').hasMatch(value)) return value;
  final parsed = DateTime.tryParse(value);
  if (parsed == null) return '';
  final local = (parsed.isUtc || RegExp(r'(Z|[+-]\d{2}:?\d{2})$').hasMatch(value)) ? parsed.toLocal() : parsed;
  return formatLocalDateTime(local);
}

String _str(Map<String, dynamic> raw, String key) {
  final v = raw[key];
  return v == null ? '' : v.toString();
}

String _day(Map<String, dynamic> raw, String key) {
  final s = _str(raw, key);
  return s.length >= 10 ? s.substring(0, 10) : s;
}

/// Mốc giải trình hiện có: theo mốc, hoặc đơn cũ chỉ có giờ vào / giờ ra.
({String kind, String at})? _currentPunch(Map<String, dynamic> raw) {
  final list = raw['correctedPunches'];
  if (list is List && list.isNotEmpty && list.first is Map) {
    final first = list.first as Map;
    return (kind: first['kind']?.toString() == 'IN' ? 'IN' : 'OUT', at: first['at']?.toString() ?? '');
  }
  final out = raw['newCheckOutAt'];
  final inn = raw['newCheckInAt'];
  if (out != null && inn == null) return (kind: 'OUT', at: out.toString());
  if (inn != null) return (kind: 'IN', at: inn.toString());
  return null;
}

/// Giá trị các ô của biểu mẫu sửa đơn đã duyệt. Dùng chuỗi như web để so sánh "đã đổi" đơn giản.
class PostApprovalForm {
  /// Nghỉ phép, làm thêm giờ, công tác: `yyyy-MM-ddTHH:mm` (giờ địa phương).
  final String fromAt;
  final String toAt;

  /// Đổi ca: khoảng ngày `yyyy-MM-dd`.
  final String fromDate;
  final String toDate;

  /// Giải trình công: ngày công (không đổi), loại mốc (IN | OUT) và giờ `HH:mm`.
  final String punchDate;
  final String punchKind;
  final String punchTime;
  final String reasonId;
  final String description;
  final String destination;
  final String leaveTypeId;
  final String requestedShiftId;

  /// Tạm ứng: số tiền duyệt (đồng).
  final int approvedAmount;

  const PostApprovalForm({
    this.fromAt = '',
    this.toAt = '',
    this.fromDate = '',
    this.toDate = '',
    this.punchDate = '',
    this.punchKind = 'OUT',
    this.punchTime = '',
    this.reasonId = '',
    this.description = '',
    this.destination = '',
    this.leaveTypeId = '',
    this.requestedShiftId = '',
    this.approvedAmount = 0,
  });

  PostApprovalForm copyWith({
    String? fromAt,
    String? toAt,
    String? fromDate,
    String? toDate,
    String? punchKind,
    String? punchTime,
    String? reasonId,
    String? description,
    String? destination,
    String? leaveTypeId,
    String? requestedShiftId,
    int? approvedAmount,
  }) =>
      PostApprovalForm(
        fromAt: fromAt ?? this.fromAt,
        toAt: toAt ?? this.toAt,
        fromDate: fromDate ?? this.fromDate,
        toDate: toDate ?? this.toDate,
        punchDate: punchDate,
        punchKind: punchKind ?? this.punchKind,
        punchTime: punchTime ?? this.punchTime,
        reasonId: reasonId ?? this.reasonId,
        description: description ?? this.description,
        destination: destination ?? this.destination,
        leaveTypeId: leaveTypeId ?? this.leaveTypeId,
        requestedShiftId: requestedShiftId ?? this.requestedShiftId,
        approvedAmount: approvedAmount ?? this.approvedAmount,
      );

  @override
  bool operator ==(Object other) =>
      other is PostApprovalForm &&
      other.fromAt == fromAt &&
      other.toAt == toAt &&
      other.fromDate == fromDate &&
      other.toDate == toDate &&
      other.punchDate == punchDate &&
      other.punchKind == punchKind &&
      other.punchTime == punchTime &&
      other.reasonId == reasonId &&
      other.description == description &&
      other.destination == destination &&
      other.leaveTypeId == leaveTypeId &&
      other.requestedShiftId == requestedShiftId &&
      other.approvedAmount == approvedAmount;

  @override
  int get hashCode => Object.hash(fromAt, toAt, fromDate, toDate, punchDate, punchKind, punchTime, reasonId, description,
      destination, leaveTypeId, requestedShiftId, approvedAmount);

  /// Giá trị ban đầu từ dữ liệu đơn (danh sách đơn của API). [kind] đã chuẩn hoá bằng [postApprovalKindOf].
  factory PostApprovalForm.initial(String kind, Map<String, dynamic> raw) {
    final punch = kind == 'correction' ? _currentPunch(raw) : null;
    final punchLocal = punch == null ? '' : localDateTimeOf(punch.at);
    var fromAt = localDateTimeOf(raw['fromAt']);
    var toAt = localDateTimeOf(raw['toAt']);
    // Đơn OT cũ không có mốc tuyệt đối: dựng từ ngày làm và giờ bắt đầu / kết thúc (qua nửa đêm thì sang ngày hôm sau).
    if (fromAt.isEmpty && kind == 'ot' && raw['workDate'] != null && raw['startTime'] != null) {
      final date = _day(raw, 'workDate');
      final start = _str(raw, 'startTime');
      final startHm = start.length >= 5 ? start.substring(0, 5) : start;
      final end = _str(raw, 'endTime');
      final endHm = end.length >= 5 ? end.substring(0, 5) : end;
      fromAt = '${date}T$startHm';
      var endDate = date;
      final base = DateTime.tryParse(date);
      if (base != null && endHm.compareTo(startHm) <= 0) endDate = formatLocalDate(base.add(const Duration(days: 1)));
      toAt = '${endDate}T$endHm';
    }
    if (fromAt.isEmpty && (kind == 'leave' || kind == 'business_trip') && raw['fromDate'] != null) {
      fromAt = '${_day(raw, 'fromDate')}T08:00';
      final to = _day(raw, 'toDate').isNotEmpty ? _day(raw, 'toDate') : _day(raw, 'fromDate');
      toAt = '${to}T17:00';
    }
    final amount = raw['approvedAmount'] ?? raw['approved_amount'] ?? raw['requestedAmount'] ?? raw['amount'];
    final description = _str(raw, 'description').isNotEmpty ? _str(raw, 'description') : '';
    return PostApprovalForm(
      fromAt: fromAt,
      toAt: toAt,
      fromDate: _day(raw, 'fromDate'),
      toDate: _day(raw, 'toDate'),
      punchDate: _day(raw, 'requestDate').isNotEmpty
          ? _day(raw, 'requestDate')
          : (punchLocal.length >= 10 ? punchLocal.substring(0, 10) : ''),
      punchKind: punch?.kind ?? 'OUT',
      punchTime: punchLocal.length >= 16 ? punchLocal.substring(11, 16) : '',
      reasonId: kind == 'leave' ? '' : _str(raw, 'reasonId'),
      description: description,
      destination: _str(raw, 'destination'),
      leaveTypeId: _str(raw, 'leaveTypeId').isNotEmpty ? _str(raw, 'leaveTypeId') : _str(raw, 'leave_type_id'),
      requestedShiftId: _str(raw, 'requestedShiftId'),
      approvedAmount: amount is num ? amount.round() : int.tryParse(amount?.toString().split('.').first ?? '') ?? 0,
    );
  }
}

/// Mốc giải trình `at` ISO (UTC) từ ngày + giờ địa phương; ném lỗi tiếng Việt khi nhập thiếu.
String _punchIso(String date, String time) {
  final at = DateTime.tryParse('${date}T$time');
  if (date.isEmpty || !RegExp(r'^\d{2}:\d{2}$').hasMatch(time) || at == null) {
    throw const PostApprovalInputError('Nhập giờ vào / ra đề nghị (HH:mm).');
  }
  return at.toUtc().toIso8601String();
}

/// Nội dung `changes` gửi lên: chỉ các trường đã đổi so với [initial], và chỉ trường máy chủ cho phép ([allows]).
/// Ném [PostApprovalInputError] khi nhập thiếu hiển nhiên; trả map rỗng khi không đổi gì.
/// [requestedAmount] (tạm ứng): số tiền đề nghị, để chặn duyệt vượt số đề nghị.
Map<String, dynamic> buildPostApprovalChanges({
  required String kind,
  required PostApprovalForm initial,
  required PostApprovalForm current,
  bool Function(String field)? allows,
  int? requestedAmount,
}) {
  bool ok(String f) => allows == null || allows(f);
  final out = <String, dynamic>{};

  if (kind == 'advance') {
    if (current.approvedAmount != initial.approvedAmount && ok('approvedAmount')) {
      if (current.approvedAmount <= 0) throw const PostApprovalInputError('Nhập số tiền duyệt lớn hơn 0.');
      if (requestedAmount != null && requestedAmount > 0 && current.approvedAmount > requestedAmount) {
        throw const PostApprovalInputError('Số tiền duyệt không được vượt quá số tiền đề nghị.');
      }
      out['approvedAmount'] = current.approvedAmount;
    }
  }

  if (kind == 'correction') {
    if ((current.punchKind != initial.punchKind || current.punchTime != initial.punchTime) && ok('punches')) {
      out['punches'] = [
        {'kind': current.punchKind, 'at': _punchIso(current.punchDate, current.punchTime)},
      ];
    }
  }

  if ((kind == 'ot' || kind == 'business_trip' || kind == 'leave') && (ok('fromAt') || ok('toAt'))) {
    if (current.fromAt != initial.fromAt || current.toAt != initial.toAt) {
      if (current.fromAt.isEmpty || current.toAt.isEmpty) {
        throw const PostApprovalInputError('Nhập đủ từ ngày giờ và đến ngày giờ.');
      }
      if (current.toAt.compareTo(current.fromAt) <= 0) {
        throw const PostApprovalInputError('Đến ngày giờ phải sau từ ngày giờ.');
      }
      out['fromAt'] = current.fromAt;
      out['toAt'] = current.toAt;
    }
  }

  if (kind == 'shift_change') {
    if ((current.fromDate != initial.fromDate || current.toDate != initial.toDate) && (ok('fromDate') || ok('toDate'))) {
      if (current.fromDate.isEmpty || current.toDate.isEmpty) {
        throw const PostApprovalInputError('Nhập đủ từ ngày và đến ngày.');
      }
      if (current.toDate.compareTo(current.fromDate) < 0) {
        throw const PostApprovalInputError('Đến ngày phải từ ngày bắt đầu trở đi.');
      }
      out['fromDate'] = current.fromDate;
      out['toDate'] = current.toDate;
    }
    if (current.requestedShiftId != initial.requestedShiftId && ok('requestedShiftId')) {
      out['requestedShiftId'] = current.requestedShiftId;
    }
  }

  if (kind == 'business_trip' && current.destination.trim() != initial.destination.trim() && ok('destination')) {
    if (current.destination.trim().isEmpty) throw const PostApprovalInputError('Nhập nơi công tác.');
    out['destination'] = current.destination.trim();
  }
  if (kind == 'leave' && current.leaveTypeId != initial.leaveTypeId && ok('leaveTypeId')) {
    if (current.leaveTypeId.isEmpty) throw const PostApprovalInputError('Chọn loại nghỉ.');
    out['leaveTypeId'] = current.leaveTypeId;
  }
  if (kind != 'leave' &&
      kind != 'advance' &&
      current.reasonId != initial.reasonId &&
      current.reasonId.isNotEmpty &&
      ok('reasonId')) {
    out['reasonId'] = current.reasonId;
  }
  if (current.description.trim() != initial.description.trim() && ok('description')) {
    out['description'] = current.description.trim();
  }
  return out;
}

/// Các khoá `changes` mà từng ô của biểu mẫu cần để hiện ô đó (khi máy chủ báo `editableFields`).
const kFieldGroups = {
  'range': ['fromAt', 'toAt'],
  'dates': ['fromDate', 'toDate'],
  'punches': ['punches'],
  'leaveType': ['leaveTypeId'],
  'reason': ['reasonId'],
  'destination': ['destination'],
  'shift': ['requestedShiftId'],
  'amount': ['approvedAmount'],
  'description': ['description'],
};

/// Ô [group] (khoá của [kFieldGroups]) có hiện trong biểu mẫu loại [kind] không, theo `capability.editableFields`.
bool postApprovalFieldVisible(String kind, String group, HrmPostApprovalCapability cap) {
  const byKind = {
    'leave': {'range', 'leaveType', 'description'},
    'ot': {'range', 'reason', 'description'},
    'business_trip': {'range', 'destination', 'reason', 'description'},
    'correction': {'punches', 'reason', 'description'},
    'shift_change': {'dates', 'shift', 'reason', 'description'},
    'advance': {'amount', 'description'},
  };
  if (!(byKind[kind]?.contains(group) ?? false)) return false;
  return cap.allowsAny(kFieldGroups[group] ?? const []);
}

// -------------------------------------------------------------------------------------------------------------------
// Lỗi máy chủ

enum PostApprovalErrorKind { stale, periodLocked, other }

/// Lỗi gọi API sửa đơn đã duyệt. [message] đã là tiếng Việt, hiện thẳng cho người dùng.
class HrmPostApprovalException implements Exception {
  final int? statusCode;
  final String? code;
  final String message;
  const HrmPostApprovalException({this.statusCode, this.code, required this.message});

  PostApprovalErrorKind get kind {
    if (code == 'HRM_STALE_VERSION') return PostApprovalErrorKind.stale;
    if (code == 'HRM_PERIOD_LOCKED') return PostApprovalErrorKind.periodLocked;
    return PostApprovalErrorKind.other;
  }

  /// Phiên bản đơn lệch: cần nạp lại dữ liệu rồi mở lại.
  bool get isStale => kind == PostApprovalErrorKind.stale;

  bool get isPeriodLocked => kind == PostApprovalErrorKind.periodLocked;

  @override
  String toString() => message;
}

const _errorMessages = {
  'HRM_EDIT_SELF_EDIT': 'Bạn không thể tự chỉnh sửa đơn của chính mình.',
  'HRM_EDIT_NOT_AUTHORIZED': 'Bạn không có thẩm quyền chỉnh sửa đơn đã duyệt này.',
  'HRM_EDIT_APPROVERS_DISABLED': 'Loại đơn này không cho người duyệt sửa sau khi duyệt; chỉ nhân sự có quyền mới sửa được.',
  'HRM_EDIT_PROXY_CREATOR': 'Người tạo hộ không tự chỉnh sửa đơn mình tạo hộ.',
  'HRM_REQUEST_NOT_APPROVED': 'Đơn chưa ở trạng thái đã duyệt nên không dùng chức năng này được.',
  'HRM_COMP_OFF_ACCRUED': 'Tháng này đã cộng quỹ nghỉ bù cho đơn làm thêm giờ, cần đảo quỹ trước khi sửa.',
  'HRM_POST_APPROVAL_UNSUPPORTED': 'Loại đơn này chưa chỉnh sửa sau duyệt được.',
};

/// Thông báo cố định khi phiên bản lệch (409 `HRM_STALE_VERSION`).
const kPostApprovalStaleMessage =
    'Đơn vừa được người khác cập nhật nên bản đang mở đã cũ. Ứng dụng đã nạp lại dữ liệu, hãy mở lại đơn rồi chỉnh sửa lại.';

/// Thông báo mặc định khi kỳ đã chốt (409 `HRM_PERIOD_LOCKED`) mà máy chủ không kèm nội dung.
const kPostApprovalPeriodLockedMessage = 'Kỳ công/lương của tháng bị ảnh hưởng đã chốt, cần mở lại kỳ trước khi sửa.';

/// Dựng lỗi từ phản hồi lỗi `{ statusCode, code, message }` (hoặc `{ error: { message } }`).
HrmPostApprovalException postApprovalErrorFrom({int? statusCode, Object? body}) {
  String? code;
  String? message;
  if (body is Map) {
    code = body['code']?.toString();
    final m = body['message'] ?? (body['error'] is Map ? (body['error'] as Map)['message'] : null);
    if (m is List) {
      message = m.map((e) => e.toString()).join('; ');
    } else {
      message = m?.toString();
    }
    code ??= body['error'] is Map ? (body['error'] as Map)['code']?.toString() : null;
  }
  final serverText = (message ?? '').trim();
  if (code == 'HRM_STALE_VERSION') {
    return HrmPostApprovalException(statusCode: statusCode, code: code, message: kPostApprovalStaleMessage);
  }
  if (code == 'HRM_PERIOD_LOCKED') {
    return HrmPostApprovalException(
      statusCode: statusCode,
      code: code,
      message: serverText.isNotEmpty ? serverText : kPostApprovalPeriodLockedMessage,
    );
  }
  if (serverText.isNotEmpty) {
    return HrmPostApprovalException(statusCode: statusCode, code: code, message: serverText);
  }
  if (code != null && _errorMessages.containsKey(code)) {
    return HrmPostApprovalException(statusCode: statusCode, code: code, message: _errorMessages[code]!);
  }
  if (statusCode == 404) {
    return HrmPostApprovalException(
      statusCode: statusCode,
      code: code,
      message: 'Máy chủ chưa hỗ trợ chỉnh sửa đơn đã duyệt hoặc không tìm thấy đơn.',
    );
  }
  if (statusCode == 403) {
    return HrmPostApprovalException(
      statusCode: statusCode,
      code: code,
      message: 'Bạn không có quyền chỉnh sửa đơn đã duyệt này.',
    );
  }
  return HrmPostApprovalException(
    statusCode: statusCode,
    code: code,
    message: 'Không chỉnh sửa được đơn${statusCode == null ? '' : ' (HTTP $statusCode)'}. Vui lòng thử lại.',
  );
}

// -------------------------------------------------------------------------------------------------------------------
// Khoá idempotent

/// UUID v4 ngẫu nhiên làm `idempotencyKey` (gửi lại cùng khoá thì máy chủ trả kết quả lần đã ghi, không sửa thêm).
String newIdempotencyKey([Random? random]) {
  final r = random ?? Random.secure();
  final bytes = List<int>.generate(16, (_) => r.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  String hex(int from, int to) => bytes.sublist(from, to).map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return '${hex(0, 4)}-${hex(4, 6)}-${hex(6, 8)}-${hex(8, 10)}-${hex(10, 16)}';
}

// -------------------------------------------------------------------------------------------------------------------
// Hiển thị

/// "Nhãn: cũ → mới" (giá trị rỗng hiện là "(trống)").
String formatChangeDiff(HrmPostApprovalChange c) {
  String v(String s) => s.trim().isEmpty ? '(trống)' : s;
  return '${c.label}: ${v(c.before)} → ${v(c.after)}';
}

/// "Nhãn: chi tiết" của một hậu quả.
String formatConsequence(HrmPostApprovalConsequence c) {
  final label = c.label.trim();
  final detail = c.detail.trim();
  if (label.isEmpty) return detail;
  if (detail.isEmpty) return label;
  return '$label: $detail';
}

const _basisLabels = {
  'APPROVE_ALL': 'Quyền duyệt mọi đơn',
  'MANAGER_SCOPE': 'Quản lý có thẩm quyền duyệt',
  'APPROVER_OF_RECORD': 'Người đã duyệt đơn',
};

/// Căn cứ thẩm quyền của người sửa: ưu tiên nhãn máy chủ, rồi nhãn theo mã.
String actorBasisText(HrmPostApprovalEditRecord r) {
  if (r.actorBasisLabel.trim().isNotEmpty) return r.actorBasisLabel.trim();
  return _basisLabels[r.actorBasis] ?? '';
}

/// "Lần 2 · Nguyễn Văn A".
String editHeadline(HrmPostApprovalEditRecord r) {
  final name = r.actorName.trim().isEmpty ? 'Không rõ người sửa' : r.actorName.trim();
  return 'Lần ${r.editNo} · $name';
}

/// `dd/MM/yyyy HH:mm` theo giờ Việt Nam (UTC+7) từ mốc ISO; rỗng nếu không đọc được.
String dateTimeVn(String iso) {
  final parsed = DateTime.tryParse(iso);
  if (parsed == null) return '';
  final vn = parsed.toUtc().add(const Duration(hours: 7));
  return '${_pad(vn.day)}/${_pad(vn.month)}/${vn.year} ${_pad(vn.hour)}:${_pad(vn.minute)}';
}
