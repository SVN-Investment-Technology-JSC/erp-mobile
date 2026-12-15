import 'package:intl/intl.dart';

import 'calendar_models.dart';

/// Đăng ký xe và duyệt của tab Điều xe (`/api/platform/v1/calendar/fleet/requests...`; cùng hợp đồng với web
/// `contracts-calendar`: `CalendarFleetRequest`). Đăng ký chưa duyệt KHÔNG phải chuyến: không lên lịch, không chiếm xe.

const kFleetRequestStatuses = ['PENDING', 'APPROVED', 'REJECTED', 'RETURNED', 'CANCELLED'];

const kFleetRequestPriorities = ['LOW', 'NORMAL', 'HIGH', 'URGENT'];

String fleetRequestPriorityLabel(String priority) {
  switch (priority) {
    case 'LOW':
      return 'Thấp';
    case 'HIGH':
      return 'Cao';
    case 'URGENT':
      return 'Khẩn';
    default:
      return 'Bình thường';
  }
}

/// Số lớn là quan trọng hơn (để sắp theo ưu tiên).
int fleetRequestPriorityRank(String priority) {
  final i = kFleetRequestPriorities.indexOf(priority);
  return i < 0 ? 1 : i;
}

String fleetRequestStatusLabel(String status) {
  switch (status) {
    case 'APPROVED':
      return 'Đã duyệt';
    case 'REJECTED':
      return 'Từ chối';
    case 'RETURNED':
      return 'Cần chỉnh sửa';
    case 'CANCELLED':
      return 'Đã huỷ';
    default:
      return 'Chờ duyệt';
  }
}

/// Người (mã và tên) trong đăng ký: người đi cùng, người được báo, người phụ trách.
class CalendarFleetPerson {
  final String userId;
  final String name;

  const CalendarFleetPerson({required this.userId, required this.name});

  static CalendarFleetPerson? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final id = (raw['userId'] ?? raw['user_id'] ?? raw['id'] ?? '').toString();
    if (id.isEmpty) return null;
    return CalendarFleetPerson(userId: id, name: (raw['name'] ?? raw['fullName'] ?? 'Người dùng').toString());
  }

  static List<CalendarFleetPerson> list(Object? raw) =>
      raw is List ? raw.map(tryParse).whereType<CalendarFleetPerson>().toList() : const [];
}

DateTime _date(Object? raw) => DateTime.tryParse((raw ?? '').toString())?.toLocal() ?? DateTime.now();

String _projectLabelOf(Object? entry) {
  if (entry is! Map) return '';
  final code = (entry['code'] ?? '').toString().trim();
  final name = (entry['name'] ?? '').toString().trim();
  return code.isNotEmpty ? code : name;
}

/// Đăng ký khác chờ duyệt có giờ giao nhau (cạnh tranh xe). Chỉ người duyệt thấy.
class CalendarFleetRequestRival {
  final String requestId;
  final String requesterName;
  final String priority;
  final DateTime startAt;
  final DateTime endAt;
  final String destination;
  final List<String> projects;
  final bool sameVehicle;

  const CalendarFleetRequestRival({
    required this.requestId,
    required this.requesterName,
    required this.priority,
    required this.startAt,
    required this.endAt,
    this.destination = '',
    this.projects = const [],
    this.sameVehicle = false,
  });

  factory CalendarFleetRequestRival.fromJson(Map<String, dynamic> json) => CalendarFleetRequestRival(
        requestId: (json['requestId'] ?? '').toString(),
        requesterName: (json['requesterName'] ?? '').toString(),
        priority: (json['priority'] ?? 'NORMAL').toString(),
        startAt: _date(json['startAt']),
        endAt: _date(json['endAt']),
        destination: (json['destination'] ?? '').toString(),
        projects: ((json['projects'] as List?) ?? const []).map((e) => e.toString()).toList(),
        sameVehicle: json['sameVehicle'] == true,
      );
}

/// Chuyến đã xếp giao giờ với đăng ký: xe và tài xế đang bận. Chỉ người duyệt thấy.
class CalendarFleetRequestBusy {
  final String dispatchId;
  final String vehicleId;
  final String plateNo;
  final String? driverId;
  final String? driverName;
  final DateTime startAt;
  final DateTime endAt;
  final String destination;
  final String requesterName;

  const CalendarFleetRequestBusy({
    required this.dispatchId,
    required this.vehicleId,
    required this.plateNo,
    this.driverId,
    this.driverName,
    required this.startAt,
    required this.endAt,
    this.destination = '',
    this.requesterName = '',
  });

  factory CalendarFleetRequestBusy.fromJson(Map<String, dynamic> json) => CalendarFleetRequestBusy(
        dispatchId: (json['dispatchId'] ?? '').toString(),
        vehicleId: (json['vehicleId'] ?? '').toString(),
        plateNo: (json['plateNo'] ?? '').toString(),
        driverId: json['driverId']?.toString(),
        driverName: json['driverName']?.toString(),
        startAt: _date(json['startAt']),
        endAt: _date(json['endAt']),
        destination: (json['destination'] ?? '').toString(),
        requesterName: (json['requesterName'] ?? '').toString(),
      );
}

class CalendarFleetRequest {
  final String id;
  final String requesterUserId;
  final String requesterName;
  final DateTime startAt;
  final DateTime endAt;
  final String origin;
  final String destination;
  final String purpose;
  final int? passengers;
  final List<CalendarFleetPerson> passengerUsers;
  final String priority;
  final List<Map<String, String>> projects; // {id, code, name}
  final String? preferredVehicleId;
  final String? preferredVehicleName;
  final bool notifyBoss;
  final List<CalendarFleetPerson> notifyUsers;
  final String note;
  final String status;
  final String? decisionByName;
  final String decisionNote;
  final String? dispatchId;
  final String? dispatchPlateNo;
  final String? dispatchVehicleName;
  final String? dispatchDriverName;
  final String? dispatchStatus;
  final List<CalendarFleetRequestRival> rivals;
  final List<CalendarFleetRequestBusy> busy;

  const CalendarFleetRequest({
    required this.id,
    required this.requesterUserId,
    required this.requesterName,
    required this.startAt,
    required this.endAt,
    this.origin = '',
    this.destination = '',
    this.purpose = '',
    this.passengers,
    this.passengerUsers = const [],
    this.priority = 'NORMAL',
    this.projects = const [],
    this.preferredVehicleId,
    this.preferredVehicleName,
    this.notifyBoss = false,
    this.notifyUsers = const [],
    this.note = '',
    this.status = 'PENDING',
    this.decisionByName,
    this.decisionNote = '',
    this.dispatchId,
    this.dispatchPlateNo,
    this.dispatchVehicleName,
    this.dispatchDriverName,
    this.dispatchStatus,
    this.rivals = const [],
    this.busy = const [],
  });

  factory CalendarFleetRequest.fromJson(Map<String, dynamic> json) {
    final dispatch = json['dispatch'] is Map ? Map<String, dynamic>.from(json['dispatch'] as Map) : null;
    return CalendarFleetRequest(
      id: (json['id'] ?? '').toString(),
      requesterUserId: (json['requesterUserId'] ?? '').toString(),
      requesterName: (json['requesterName'] ?? '').toString(),
      startAt: _date(json['startAt']),
      endAt: _date(json['endAt']),
      origin: (json['origin'] ?? '').toString(),
      destination: (json['destination'] ?? '').toString(),
      purpose: (json['purpose'] ?? '').toString(),
      passengers: (json['passengers'] as num?)?.toInt(),
      passengerUsers: CalendarFleetPerson.list(json['passengerUsers']),
      priority: (json['priority'] ?? 'NORMAL').toString(),
      projects: ((json['projects'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => {
                'id': (e['id'] ?? '').toString(),
                'code': (e['code'] ?? '').toString(),
                'name': (e['name'] ?? '').toString(),
              })
          .toList(),
      preferredVehicleId: json['preferredVehicleId']?.toString(),
      preferredVehicleName: json['preferredVehicleName']?.toString(),
      notifyBoss: json['notifyBoss'] == true,
      notifyUsers: CalendarFleetPerson.list(json['notifyUsers']),
      note: (json['note'] ?? '').toString(),
      status: (json['status'] ?? 'PENDING').toString().toUpperCase(),
      decisionByName: json['decisionByName']?.toString(),
      decisionNote: (json['decisionNote'] ?? '').toString(),
      dispatchId: dispatch?['id']?.toString(),
      dispatchPlateNo: dispatch?['plateNo']?.toString(),
      dispatchVehicleName: dispatch?['vehicleName']?.toString(),
      dispatchDriverName: dispatch?['driverName']?.toString(),
      dispatchStatus: dispatch?['status']?.toString().toUpperCase(),
      rivals: ((json['rivals'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => CalendarFleetRequestRival.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      busy: ((json['busy'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => CalendarFleetRequestBusy.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
    );
  }

  bool get isPending => status == 'PENDING';

  /// Còn sửa, huỷ được bởi chính người đăng ký (chờ duyệt hoặc được trả lại).
  bool get isEditable => status == 'PENDING' || status == 'RETURNED';

  /// Đã duyệt nhưng chuyến bị huỷ sau đó.
  bool get tripCancelled => status == 'APPROVED' && dispatchStatus == 'CANCELLED';

  String get statusLabel => tripCancelled ? 'Đã duyệt, chuyến đã huỷ' : fleetRequestStatusLabel(status);

  /// Số đăng ký, chuyến khác trùng giờ (chỉ khi người duyệt xem đăng ký chờ).
  int get conflictCount => rivals.length + busy.length;

  Set<String> get busyVehicleIds => busy.map((b) => b.vehicleId).toSet();
  Set<String> get busyDriverIds => busy.map((b) => b.driverId).whereType<String>().toSet();

  String get projectCodes => projects.map((p) => (p['code'] ?? '').isNotEmpty ? p['code']! : (p['name'] ?? '')).where((s) => s.isNotEmpty).join(', ');
}

/// "21/12/2026 08:00 - 17:00" cùng ngày; khác ngày ghi đủ hai đầu.
String fleetRequestWhen(DateTime start, DateTime end) {
  final d = DateFormat('dd/MM/yyyy');
  final t = DateFormat('HH:mm');
  final sameDay = start.year == end.year && start.month == end.month && start.day == end.day;
  return sameDay
      ? '${d.format(start)} ${t.format(start)} - ${t.format(end)}'
      : '${d.format(start)} ${t.format(start)} - ${d.format(end)} ${t.format(end)}';
}

/// Chọn nhanh giờ đi, về: cả ngày, buổi sáng, buổi chiều, hay chọn giờ (giờ làm việc theo `dayStart`, `dayEnd` của Lịch biểu).
enum FleetDayPart { day, morning, afternoon, custom }

String fleetDayPartLabel(FleetDayPart part) {
  switch (part) {
    case FleetDayPart.day:
      return 'Cả ngày';
    case FleetDayPart.morning:
      return 'Buổi sáng';
    case FleetDayPart.afternoon:
      return 'Buổi chiều';
    case FleetDayPart.custom:
      return 'Chọn giờ';
  }
}

/// Giờ đi - về (HH:mm) của lựa chọn nhanh; `custom` không có giờ cố định (null).
({String start, String end})? fleetDayPartTimes(FleetDayPart part, String dayStart, String dayEnd) {
  switch (part) {
    case FleetDayPart.day:
      return (start: dayStart, end: dayEnd);
    case FleetDayPart.morning:
      return (start: dayStart, end: '12:00');
    case FleetDayPart.afternoon:
      return (start: '13:00', end: dayEnd);
    case FleetDayPart.custom:
      return null;
  }
}

DateTime fleetAtTime(DateTime day, String hhmm) {
  final m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(hhmm.trim());
  final h = m == null ? 8 : int.parse(m.group(1)!);
  final min = m == null ? 0 : int.parse(m.group(2)!);
  return DateTime(day.year, day.month, day.day, h, min);
}

/// Dữ liệu biểu mẫu đăng ký xe đã nhập.
class FleetRequestDraft {
  DateTime start;
  DateTime end;
  String origin;
  String destination;
  String purpose;
  String passengers;
  List<String> passengerUserIds;
  String priority;
  List<Map<String, String>> projects;
  String? preferredVehicleId;
  bool notifyBoss;
  List<String> notifyUserIds;
  String note;

  FleetRequestDraft({
    required this.start,
    required this.end,
    this.origin = '',
    this.destination = '',
    this.purpose = '',
    this.passengers = '',
    List<String>? passengerUserIds,
    this.priority = 'NORMAL',
    List<Map<String, String>>? projects,
    this.preferredVehicleId,
    this.notifyBoss = false,
    List<String>? notifyUserIds,
    this.note = '',
  })  : passengerUserIds = passengerUserIds ?? [],
        projects = projects ?? [],
        notifyUserIds = notifyUserIds ?? [];

  factory FleetRequestDraft.fromRequest(CalendarFleetRequest r) => FleetRequestDraft(
        start: r.startAt,
        end: r.endAt,
        origin: r.origin,
        destination: r.destination,
        purpose: r.purpose,
        passengers: r.passengers?.toString() ?? '',
        passengerUserIds: r.passengerUsers.map((p) => p.userId).toList(),
        priority: r.priority,
        projects: r.projects.map((p) => Map<String, String>.from(p)).toList(),
        preferredVehicleId: r.preferredVehicleId,
        notifyBoss: r.notifyBoss,
        notifyUserIds: r.notifyUsers.map((p) => p.userId).toList(),
        note: r.note,
      );

  /// Lỗi tiếng Việt đầu tiên, hoặc null khi hợp lệ.
  String? validate() {
    if (!end.isAfter(start)) return 'Giờ về phải sau giờ đi.';
    if (destination.trim().isEmpty) return 'Nhập điểm đến.';
    if (purpose.trim().isEmpty) return 'Nhập mục đích, nội dung chuyến đi.';
    final n = passengers.trim();
    if (n.isNotEmpty && (int.tryParse(n) == null || int.parse(n) < 0 || int.parse(n) > 200)) return 'Số người đi phải từ 0 đến 200.';
    return null;
  }

  /// Nội dung gửi máy chủ (không có tài xế: người duyệt chọn).
  Map<String, dynamic> toPayload() => {
        'startAt': start.toUtc().toIso8601String(),
        'endAt': end.toUtc().toIso8601String(),
        'origin': origin.trim().isEmpty ? null : origin.trim(),
        'destination': destination.trim(),
        'purpose': purpose.trim(),
        'passengers': passengers.trim().isEmpty ? null : int.parse(passengers.trim()),
        'passengerUserIds': passengerUserIds,
        'priority': priority,
        'projects': projects,
        'preferredVehicleId': (preferredVehicleId ?? '').isEmpty ? null : preferredVehicleId,
        'notifyBoss': notifyBoss,
        'notifyUserIds': notifyUserIds,
        'note': note.trim().isEmpty ? null : note.trim(),
      };
}

/// Xe và tài xế đã chọn cho một dòng chờ duyệt.
class FleetBatchPick {
  final String vehicleId;
  final String driverId;

  const FleetBatchPick({this.vehicleId = '', this.driverId = ''});
}

/// Duyệt nhiều đăng ký một lượt: mỗi dòng phải có xe; hai đăng ký trùng giờ cùng xe (hoặc cùng tài xế) bị chặn sớm.
/// Trả (lỗi, null) hoặc (null, nội dung gửi máy chủ).
({String? error, Map<String, dynamic>? payload}) buildFleetBatch(List<CalendarFleetRequest> selected, Map<String, FleetBatchPick> picks) {
  if (selected.isEmpty) return (error: 'Chọn ít nhất một đăng ký để duyệt.', payload: null);
  final items = <Map<String, dynamic>>[];
  for (final row in selected) {
    final pick = picks[row.id];
    if (pick == null || pick.vehicleId.isEmpty) {
      return (error: 'Chọn xe cho đăng ký của ${row.requesterName} (${fleetRequestWhen(row.startAt, row.endAt)}).', payload: null);
    }
    items.add({'requestId': row.id, 'vehicleId': pick.vehicleId, 'driverId': pick.driverId.isEmpty ? null : pick.driverId});
  }
  for (var i = 0; i < selected.length; i++) {
    for (var j = i + 1; j < selected.length; j++) {
      final a = selected[i];
      final b = selected[j];
      if (!(a.startAt.isBefore(b.endAt) && a.endAt.isAfter(b.startAt))) continue;
      final pa = picks[a.id]!;
      final pb = picks[b.id]!;
      if (pa.vehicleId == pb.vehicleId) {
        return (error: 'Hai đăng ký ${a.requesterName} và ${b.requesterName} trùng giờ nhưng cùng một xe. Chọn xe khác cho một trong hai.', payload: null);
      }
      if (pa.driverId.isNotEmpty && pa.driverId == pb.driverId) {
        return (error: 'Hai đăng ký ${a.requesterName} và ${b.requesterName} trùng giờ nhưng cùng một tài xế.', payload: null);
      }
    }
  }
  return (error: null, payload: {'items': items});
}

/// Mọi người trong cây đơn vị và người chưa có đơn vị, theo tên, không trùng (để chọn người đi cùng, người được báo).
List<CalendarPeopleTreePerson> fleetFlattenPeople(CalendarPeopleTree tree) {
  final seen = <String>{};
  final out = <CalendarPeopleTreePerson>[];
  void add(CalendarPeopleTreePerson p) {
    if (seen.add(p.userId)) out.add(p);
  }

  void walk(CalendarPeopleTreeUnit unit) {
    unit.people.forEach(add);
    unit.children.forEach(walk);
  }

  tree.units.forEach(walk);
  tree.unassigned.forEach(add);
  out.sort((a, b) => a.fullName.toLowerCase().compareTo(b.fullName.toLowerCase()));
  return out;
}

/// Tên dự án trong danh sách chip: mã, hoặc tên khi không có mã.
String fleetProjectLabel(Map<String, String> p) {
  final code = p['code'] ?? '';
  final name = p['name'] ?? '';
  return [code, name].where((s) => s.isNotEmpty).join(' · ');
}

String fleetProjectCodeOf(Object? entry) => _projectLabelOf(entry);
