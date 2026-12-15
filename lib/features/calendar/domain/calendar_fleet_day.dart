import 'package:intl/intl.dart';

import 'calendar_models.dart';

/// Chuyến điều xe theo ngày (lưới tháng và danh sách ngày của tab Điều xe; cùng luật với web `fleet-model.ts`).

DateTime _dayOf(DateTime t) => DateTime(t.year, t.month, t.day);

/// Chuyến còn hiệu lực đi qua ngày [day] (kể cả chuyến qua đêm). Giờ về đúng 0 giờ không tính sang ngày sau. Sớm trước.
List<CalendarFleetDispatch> fleetDispatchesOnDay(Iterable<CalendarFleetDispatch> all, DateTime day) {
  final from = _dayOf(day);
  final to = from.add(const Duration(days: 1));
  final list = all.where((d) => !d.isCancelled && d.startAt.isBefore(to) && d.endAt.isAfter(from)).toList()
    ..sort((a, b) {
      final byStart = a.startAt.compareTo(b.startAt);
      return byStart != 0 ? byStart : a.vehiclePlateNo.compareTo(b.vehiclePlateNo);
    });
  return list;
}

/// Số chuyến và các màu xe (không trùng, tối đa [maxDots]) của một ngày, để vẽ chấm trên ô lưới.
({int count, List<String?> colors}) fleetDayDots(Iterable<CalendarFleetDispatch> all, DateTime day, {int maxDots = 3}) {
  final trips = fleetDispatchesOnDay(all, day);
  final colors = <String?>[];
  for (final t in trips) {
    if (!colors.contains(t.vehicleColor)) colors.add(t.vehicleColor);
    if (colors.length >= maxDots) break;
  }
  return (count: trips.length, colors: colors);
}

/// Giờ đi - về nhìn từ ngày [day]: trong ngày "08:00 - 17:00"; chuyến nhiều ngày ghi thêm ngày của đầu không thuộc ngày đang
/// xem, hoặc "Cả ngày" cho ngày ở giữa chuyến.
String fleetTripTimeLabel(CalendarFleetDispatch d, DateTime day) {
  final t = DateFormat('HH:mm');
  final dm = DateFormat('dd/MM');
  final start = d.startAt;
  final end = d.endAt;
  final target = _dayOf(day);
  final startsToday = _dayOf(start) == target;
  final endsToday = _dayOf(end) == target || (end.hour == 0 && end.minute == 0 && _dayOf(end.subtract(const Duration(days: 1))) == target);
  if (startsToday && endsToday) return '${t.format(start)} - ${t.format(end)}';
  if (startsToday) return '${t.format(start)} - ${t.format(end)} ${dm.format(end)}';
  if (endsToday) return '${dm.format(start)} ${t.format(start)} - ${t.format(end)}';
  return 'Cả ngày';
}

/// Chưa đi / đang đi / đã về theo giờ [now].
String fleetTripPhaseLabel(CalendarFleetDispatch d, DateTime now) {
  if (now.isBefore(d.startAt)) return 'Sắp đi';
  return now.isBefore(d.endAt) ? 'Đang đi' : 'Đã về';
}
