/// Đơn vắng mặt (kind `absence`): mô hình dữ liệu theo hợp đồng web `docs/hrm-don-vang-mat.md`.
library;

/// Hai cách tính của một lý do vắng mặt: có lương (vẫn tính công và trả lương) / không lương (trừ công và lương,
/// vẫn là vắng có phép). Giao diện chỉ dùng `paid`; cờ `countsAsWork` của máy chủ luôn bằng `paid` nên không hiển thị.
enum AbsenceTreatment { paid, unpaid }

/// Đọc `WORK|PAID|UNPAID` của `HrmDayRequest.absenceTreatment` (WORK cũ coi là có lương); null khi không nhận ra.
AbsenceTreatment? absenceTreatmentFromCode(Object? code) {
  switch (code?.toString().toUpperCase()) {
    case 'WORK':
    case 'PAID':
      return AbsenceTreatment.paid;
    case 'UNPAID':
      return AbsenceTreatment.unpaid;
  }
  return null;
}

AbsenceTreatment absenceTreatmentOf({bool? paid, bool? countsAsWork}) =>
    (paid ?? countsAsWork) == false
    ? AbsenceTreatment.unpaid
    : AbsenceTreatment.paid;

bool _bool(Object? v) =>
    v == true || v == 1 || v?.toString().toLowerCase() == 'true';

int _int(Object? v) =>
    v is num ? v.toInt() : int.tryParse(v?.toString() ?? '') ?? 0;

String _dateOnly(String? v) {
  final s = (v ?? '').trim();
  return s.length >= 10 ? s.substring(0, 10) : s;
}

String? _str(Object? v) {
  final s = v?.toString().trim();
  return s == null || s.isEmpty ? null : s;
}

/// Lý do vắng mặt trong danh mục (`GET /request-reasons?kind=ABSENCE&active=true`).
class AbsenceReason {
  final String id;
  final String name;
  final bool paid;
  final bool requiresDescription;
  final int sortOrder;

  const AbsenceReason({
    required this.id,
    required this.name,
    this.paid = true,
    this.requiresDescription = false,
    this.sortOrder = 0,
  });

  factory AbsenceReason.fromJson(Map<String, dynamic> json) {
    // Chỉ dùng `paid`; thiếu cờ thì coi là có lương.
    final rawPaid = json['paid'] ?? json['isPaid'] ?? json['is_paid'];
    return AbsenceReason(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      paid: rawPaid == null || _bool(rawPaid),
      requiresDescription: _bool(
        json['requiresDescription'] ?? json['requires_description'],
      ),
      sortOrder: _int(json['sortOrder'] ?? json['sort_order']),
    );
  }

  AbsenceTreatment get treatment => absenceTreatmentOf(paid: paid);
}

/// `HrmAbsenceRequest` của máy chủ (danh sách / chi tiết / kết quả tạo).
class HrmAbsenceRequest {
  final String id;
  final String employeeId;

  /// Ngày vắng `YYYY-MM-DD` (ngày bắt đầu ca).
  final String workDate;

  /// ISO (thường UTC); đổi sang giờ Việt Nam khi hiển thị.
  final String fromAt;
  final String toAt;
  final int durationMinutes;
  final bool paid;
  final String status; // PENDING | APPROVED | REJECTED | CANCELLED
  final String? reasonId;
  final String? reasonName;
  final String? description;
  final bool createdOnBehalf;
  final String? onBehalfReason;
  final String? onBehalfByName;
  final String? currentStepName;
  final String? currentAssigneeName;
  final String? approvedBy;
  final String? approvedAt;
  final String? rejectionReason;
  final String? createdAt;

  const HrmAbsenceRequest({
    required this.id,
    required this.employeeId,
    required this.workDate,
    required this.fromAt,
    required this.toAt,
    required this.durationMinutes,
    required this.paid,
    required this.status,
    this.reasonId,
    this.reasonName,
    this.description,
    this.createdOnBehalf = false,
    this.onBehalfReason,
    this.onBehalfByName,
    this.currentStepName,
    this.currentAssigneeName,
    this.approvedBy,
    this.approvedAt,
    this.rejectionReason,
    this.createdAt,
  });

  factory HrmAbsenceRequest.fromJson(Map<String, dynamic> json) {
    final rawPaid = json['paid'];
    return HrmAbsenceRequest(
      id: json['id']?.toString() ?? '',
      employeeId: (json['employeeId'] ?? json['employee_id'])?.toString() ?? '',
      workDate: _dateOnly((json['workDate'] ?? json['work_date'])?.toString()),
      fromAt: (json['fromAt'] ?? json['from_at'])?.toString() ?? '',
      toAt: (json['toAt'] ?? json['to_at'])?.toString() ?? '',
      durationMinutes: _int(
        json['durationMinutes'] ?? json['duration_minutes'],
      ),
      paid: rawPaid == null || _bool(rawPaid),
      status: (json['status']?.toString() ?? 'PENDING').toUpperCase(),
      reasonId: _str(json['reasonId']),
      reasonName: _str(json['reasonName']),
      description: _str(json['description']),
      createdOnBehalf: _bool(json['createdOnBehalf']),
      onBehalfReason: _str(json['onBehalfReason']),
      onBehalfByName: _str(json['onBehalfByName']),
      currentStepName: _str(json['currentStepName']),
      currentAssigneeName: _str(json['currentAssigneeName']),
      approvedBy: _str(json['approvedBy']),
      approvedAt: _str(json['approvedAt']),
      rejectionReason: _str(json['rejectionReason']),
      createdAt: _str(json['createdAt']),
    );
  }

  AbsenceTreatment get treatment => absenceTreatmentOf(paid: paid);
}

/// Vắng mặt có phép của một ngày công (`HrmBoardDay.absence`), phút làm việc trong ca. Giao diện chỉ hiện hai nhóm:
/// có lương ([paidMinutes]) và không lương ([unpaidMinutes]). `workMinutes` của máy chủ luôn bằng `paidMinutes`
/// (giữ tương thích) nên KHÔNG được cộng thêm.
class HrmBoardAbsence {
  final int workMinutes;
  final int paidMinutes;
  final int unpaidMinutes;
  final int authorizedMinutes;

  const HrmBoardAbsence({
    this.workMinutes = 0,
    this.paidMinutes = 0,
    this.unpaidMinutes = 0,
    this.authorizedMinutes = 0,
  });

  int get withPayMinutes => paidMinutes;

  factory HrmBoardAbsence.fromJson(Map<String, dynamic> json) {
    final work = _int(json['workMinutes']);
    final paid = _int(json['paidMinutes']);
    final unpaid = _int(json['unpaidMinutes']);
    final total = json['authorizedMinutes'] == null
        ? work + paid + unpaid
        : _int(json['authorizedMinutes']);
    return HrmBoardAbsence(
      workMinutes: work,
      paidMinutes: paid,
      unpaidMinutes: unpaid,
      authorizedMinutes: total,
    );
  }
}

/// `HrmBoardDay.halfDayAbsent`: ngày đi trễ / về sớm quá ngưỡng công ty đặt nên tính vắng nửa ca không phép;
/// `extraMinutes` là phút vắng không phép cộng thêm.
class AbsenceHalfDay {
  final bool late;
  final bool early;
  final int extraMinutes;

  const AbsenceHalfDay({this.late = false, this.early = false, this.extraMinutes = 0});

  static AbsenceHalfDay? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final h = AbsenceHalfDay(late: _bool(raw['late']), early: _bool(raw['early']), extraMinutes: _int(raw['extraMinutes']));
    return h.late || h.early || h.extraMinutes > 0 ? h : null;
  }
}

enum AbsenceSuggestionKind { late, early, gap, absent }

/// Khoảng vắng chưa có đơn phủ (`HrmBoardDay.absenceSuggestions[]`); `from`/`to` là `HH:mm`,
/// `to <= from` nghĩa là sang ngày hôm sau (ca qua đêm).
class AbsenceSuggestion {
  final AbsenceSuggestionKind kind;
  final String from;
  final String to;

  const AbsenceSuggestion({
    required this.kind,
    required this.from,
    required this.to,
  });

  /// Null khi thiếu giờ hoặc loại không nhận ra.
  static AbsenceSuggestion? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final from = _str(raw['from']);
    final to = _str(raw['to']);
    if (from == null || to == null) return null;
    final kind = switch (raw['kind']?.toString().toUpperCase()) {
      'LATE' => AbsenceSuggestionKind.late,
      'EARLY' => AbsenceSuggestionKind.early,
      'GAP' => AbsenceSuggestionKind.gap,
      'ABSENT' => AbsenceSuggestionKind.absent,
      _ => null,
    };
    return kind == null
        ? null
        : AbsenceSuggestion(kind: kind, from: from, to: to);
  }

  static List<AbsenceSuggestion> parseList(Object? raw) => raw is List
      ? raw.map(tryParse).whereType<AbsenceSuggestion>().toList()
      : const [];

  @override
  bool operator ==(Object other) =>
      other is AbsenceSuggestion &&
      other.kind == kind &&
      other.from == from &&
      other.to == to;

  @override
  int get hashCode => Object.hash(kind, from, to);
}
