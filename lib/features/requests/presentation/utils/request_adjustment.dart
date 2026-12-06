import 'package:flutter/material.dart';

import '../../../attendance/data/models/hrm_attendance_models.dart';
import '../widgets/dialogs/request_form_dialog.dart';

/// Loại đơn lập được đơn điều chỉnh trên form tạo đơn của app (web `openAdjustment`).
const kAdjustableRequestKinds = {'leave', 'ot', 'business_trip', 'correction'};

/// Tách tham số `?adjust=<loại>:<id>` của thông báo "Cần gửi đơn điều chỉnh"; null khi sai dạng.
({String kind, String id})? parseAdjustParam(String? raw) {
  final value = raw?.trim() ?? '';
  final at = value.indexOf(':');
  if (at <= 0 || at == value.length - 1) return null;
  return (kind: value.substring(0, at), id: value.substring(at + 1));
}

/// Giá trị điền sẵn cho đơn điều chỉnh (web `requests-screen.tsx` `openAdjustment`, không phải sửa đơn):
/// cùng ngày, cùng lý do/loại nghỉ, mô tả "Điều chỉnh đơn `mã`"; làm thêm giờ giữ giờ; công tác giữ loại chuyến,
/// nơi đến, dự án.
RequestFormPrefill buildAdjustmentPrefill(AttendanceCorrection original) {
  final d = original.rawDetails ?? const <String, dynamic>{};
  final kind = original.kind ?? 'leave';
  String str(String key) {
    final v = d[key];
    return v == null ? '' : v.toString().trim();
  }

  DateTime? day(String key) {
    final value = str(key);
    if (value.isEmpty) return null;
    final parsed = DateTime.tryParse(value);
    if (parsed == null) return null;
    final local = RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value) ? parsed : parsed.toLocal();
    return DateTime(local.year, local.month, local.day);
  }

  TimeOfDay? clock(String key) {
    final m = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(str(key));
    if (m == null) return null;
    final h = int.parse(m.group(1)!);
    final min = int.parse(m.group(2)!);
    if (h > 23 || min > 59) return null;
    return TimeOfDay(hour: h, minute: min);
  }

  final from = day('fromDate') ?? day('workDate') ?? day('requestDate') ?? DateTime.tryParse(original.fromDate ?? '');
  final to = day('toDate') ?? (original.toDate != null ? DateTime.tryParse(original.toDate!) : null) ?? from;
  final reasonRef = kind == 'leave' ? str('leaveTypeId') : str('reasonId');
  final code = (original.code ?? '').trim();
  final isTrip = kind == 'business_trip';
  final tripType = str('businessTripType');

  return RequestFormPrefill(
    fromDate: from == null ? null : DateTime(from.year, from.month, from.day),
    toDate: to == null ? null : DateTime(to.year, to.month, to.day),
    fromTime: kind == 'ot' ? (clock('startTime') ?? const TimeOfDay(hour: 18, minute: 0)) : null,
    toTime: kind == 'ot' ? (clock('endTime') ?? const TimeOfDay(hour: 21, minute: 0)) : null,
    leaveTypeId: kind == 'leave' && reasonRef.isNotEmpty ? reasonRef : null,
    reasonId: kind != 'leave' && reasonRef.isNotEmpty ? reasonRef : null,
    description: 'Điều chỉnh đơn ${code.isNotEmpty ? code : original.id}',
    destination: isTrip && str('destination').isNotEmpty ? str('destination') : null,
    businessTripType: isTrip ? (tripType.isNotEmpty ? tripType : 'DOMESTIC') : null,
    projectId: isTrip && str('projectId').isNotEmpty ? str('projectId') : null,
  );
}
