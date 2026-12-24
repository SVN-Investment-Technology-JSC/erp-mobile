/// GỌI NHÓM, "👥 Thêm người", LỊCH SỬ GỌI và HỌP ONLINE với khách — bản Dart của `packages/contracts/connect/src/lib/connect-goi-hop.ts`
/// (đợt "Connect theo mẫu khách hàng" 23/12, mẫu màn 13 và 14; tài liệu web `docs/svn-connect-mau/w6-goi-hop.md`).
///
/// Logic thuần (không phụ thuộc Flutter): đọc JSON dung sai (thiếu trường thì mặc định, không ném), dựng chữ hiển thị giống web.
library;

import '../../call/domain/call_accept_logic.dart';
import '../../call/domain/call_models.dart';

Map<String, dynamic> _map(Object? v) => v is Map ? Map<String, dynamic>.from(v) : const <String, dynamic>{};
List<dynamic> _list(Object? v) => v is List ? v : const [];
String? _str(Object? v) {
  final s = v?.toString().trim() ?? '';
  return s.isEmpty ? null : s;
}

int _int(Object? v, int fallback) => v is num ? v.toInt() : (int.tryParse(v?.toString() ?? '') ?? fallback);
bool _bool(Object? v, bool fallback) => v is bool ? v : fallback;

/* ------------------------------------------------------------------ cài đặt của công ty */

/// `GET|PUT /api/platform/v1/connect/call-settings` (nhân viên; ghi cần `connect.inbox.manage`).
class ConnectCallSettings {
  const ConnectCallSettings({
    this.groupCallsEnabled = true,
    this.customerAddPeople = true,
    this.groupCallMax = 8,
    this.customerMeetingsEnabled = true,
    this.meetingReminderMinutes = 15,
    this.meetingMaxScheduleDays = 30,
    this.meetingDefaultMinutes = 60,
    this.meetingSummaryCard = true,
    this.crmActivityEnabled = true,
  });

  final bool groupCallsEnabled;
  final bool customerAddPeople;
  final int groupCallMax;
  final bool customerMeetingsEnabled;
  final int meetingReminderMinutes;
  final int meetingMaxScheduleDays;
  final int meetingDefaultMinutes;
  final bool meetingSummaryCard;
  final bool crmActivityEnabled;

  /// Giới hạn từng trường (giống `CONNECT_CALL_SETTINGS_LIMITS`).
  static const groupCallMaxRange = (min: 2, max: 50);
  static const reminderRange = (min: 0, max: 1440);
  static const scheduleDaysRange = (min: 1, max: 30);
  static const defaultMinutesRange = (min: 15, max: 480);

  factory ConnectCallSettings.fromJson(Object? raw) {
    final j = _map(raw);
    const d = ConnectCallSettings();
    int clamp(Object? v, int fallback, ({int min, int max}) r) => _int(v, fallback).clamp(r.min, r.max);
    return ConnectCallSettings(
      groupCallsEnabled: _bool(j['groupCallsEnabled'], d.groupCallsEnabled),
      customerAddPeople: _bool(j['customerAddPeople'], d.customerAddPeople),
      groupCallMax: clamp(j['groupCallMax'], d.groupCallMax, groupCallMaxRange),
      customerMeetingsEnabled: _bool(j['customerMeetingsEnabled'], d.customerMeetingsEnabled),
      meetingReminderMinutes: clamp(j['meetingReminderMinutes'], d.meetingReminderMinutes, reminderRange),
      meetingMaxScheduleDays: clamp(j['meetingMaxScheduleDays'], d.meetingMaxScheduleDays, scheduleDaysRange),
      meetingDefaultMinutes: clamp(j['meetingDefaultMinutes'], d.meetingDefaultMinutes, defaultMinutesRange),
      meetingSummaryCard: _bool(j['meetingSummaryCard'], d.meetingSummaryCard),
      crmActivityEnabled: _bool(j['crmActivityEnabled'], d.crmActivityEnabled),
    );
  }
}

/// Chữ của mức nhắc trước giờ họp ("Không nhắc", "15 phút trước", "1 giờ trước", "1 ngày trước").
String connectReminderLabel(int minutes) {
  if (minutes <= 0) return 'Không nhắc';
  if (minutes >= 1440) return '1 ngày trước';
  if (minutes >= 60 && minutes % 60 == 0) return '${minutes ~/ 60} giờ trước';
  return '$minutes phút trước';
}

/* ------------------------------------------------------------------ thiết bị mặc định của khách */

/// `GET|PUT /api/connect/v1/me/call-prefs` (Cài đặt "📞 Cuộc gọi & họp online" của khách).
class ConnectCustomerCallPrefs {
  const ConnectCustomerCallPrefs({this.micOn = true, this.cameraOn = false, this.speakerOn = true, this.noiseSuppression = true, this.ringEnabled = true});

  final bool micOn;
  final bool cameraOn;
  final bool speakerOn;
  final bool noiseSuppression;

  /// "Nhận cuộc gọi đến": tắt thì nhân viên gọi được trả "Khách đã tắt nhận cuộc gọi…", chỉ còn thẻ cuộc gọi nhỡ.
  final bool ringEnabled;

  factory ConnectCustomerCallPrefs.fromJson(Object? raw) {
    final j = _map(raw);
    return ConnectCustomerCallPrefs(
      micOn: _bool(j['micOn'], true),
      cameraOn: _bool(j['cameraOn'], false),
      speakerOn: _bool(j['speakerOn'], true),
      noiseSuppression: _bool(j['noiseSuppression'], true),
      ringEnabled: _bool(j['ringEnabled'], true),
    );
  }

  Map<String, dynamic> toJson() => {'micOn': micOn, 'cameraOn': cameraOn, 'speakerOn': speakerOn, 'noiseSuppression': noiseSuppression, 'ringEnabled': ringEnabled};

  ConnectCustomerCallPrefs copyWith({bool? micOn, bool? cameraOn, bool? speakerOn, bool? noiseSuppression, bool? ringEnabled}) => ConnectCustomerCallPrefs(
    micOn: micOn ?? this.micOn,
    cameraOn: cameraOn ?? this.cameraOn,
    speakerOn: speakerOn ?? this.speakerOn,
    noiseSuppression: noiseSuppression ?? this.noiseSuppression,
    ringEnabled: ringEnabled ?? this.ringEnabled,
  );
}

/* ------------------------------------------------------------------ "👥 Thêm người" */

class ConnectCallCandidate {
  const ConnectCallCandidate({required this.type, required this.id, required this.name, this.subtitle, this.member = true});

  /// `staff` | `customer`.
  final String type;
  final String id;
  final String name;

  /// Nhân viên: chức danh/đơn vị (chỉ bản nhân viên); bản của khách luôn null.
  final String? subtitle;
  final bool member;

  bool get isCustomer => type == 'customer';

  static ConnectCallCandidate? tryParse(Object? raw, {String? type}) {
    final j = _map(raw);
    final id = _str(j['id']);
    if (id == null) return null;
    return ConnectCallCandidate(
      type: (_str(j['type']) ?? type) == 'customer' ? 'customer' : 'staff',
      id: id,
      name: _str(j['name']) ?? 'Người dùng',
      subtitle: _str(j['subtitle']),
      member: j['member'] != false,
    );
  }
}

/// `GET chat/conversations/:id/call-candidates` (khách và nhân viên). `enabled = false` → ẩn nút "Thêm người".
class ConnectCallCandidates {
  const ConnectCallCandidates({this.enabled = false, this.maxParticipants = 8, this.staff = const [], this.customers = const []});

  final bool enabled;
  final int maxParticipants;
  final List<ConnectCallCandidate> staff;
  final List<ConnectCallCandidate> customers;

  List<ConnectCallCandidate> get all => [...customers, ...staff];

  factory ConnectCallCandidates.fromJson(Object? raw) {
    final j = _map(raw);
    return ConnectCallCandidates(
      enabled: j['enabled'] == true,
      maxParticipants: _int(j['maxParticipants'], 8),
      staff: [for (final s in _list(j['staff'])) ?ConnectCallCandidate.tryParse(s, type: 'staff')],
      customers: [for (final c in _list(j['customers'])) ?ConnectCallCandidate.tryParse(c, type: 'customer')],
    );
  }
}

/* ------------------------------------------------------------------ lịch sử gọi (nhân viên) */

class ConnectCallLogPerson {
  const ConnectCallLogPerson({required this.id, required this.name});
  final String id;
  final String name;

  static ConnectCallLogPerson? tryParse(Object? raw) {
    final j = _map(raw);
    final id = _str(j['id']);
    return id == null ? null : ConnectCallLogPerson(id: id, name: _str(j['name']) ?? '');
  }
}

class ConnectCallLogItem {
  const ConnectCallLogItem({
    required this.id,
    required this.callId,
    required this.conversationId,
    this.conversationTitle,
    required this.direction,
    required this.media,
    required this.group,
    required this.outcome,
    this.startedAt,
    this.endedAt,
    required this.durationSeconds,
    this.staff = const [],
    this.customers = const [],
  });

  final String id;
  final String callId;
  final String conversationId;
  final String? conversationTitle;

  /// `inbound` = khách gọi doanh nghiệp; `outbound` = nhân viên gọi khách.
  final String direction;
  final CallMedia media;
  final bool group;

  /// `answered` | `missed` | `declined` | `busy` | `cancelled` | `failed`.
  final String outcome;
  final DateTime? startedAt;
  final DateTime? endedAt;
  final int durationSeconds;
  final List<ConnectCallLogPerson> staff;
  final List<ConnectCallLogPerson> customers;

  static ConnectCallLogItem? tryParse(Object? raw) {
    final j = _map(raw);
    final id = _str(j['id']);
    if (id == null) return null;
    return ConnectCallLogItem(
      id: id,
      callId: _str(j['callId']) ?? id,
      conversationId: _str(j['conversationId']) ?? '',
      conversationTitle: _str(j['conversationTitle']),
      direction: j['direction'] == 'inbound' ? 'inbound' : 'outbound',
      media: CallMedia.parse(j['media']),
      group: j['group'] == true,
      outcome: _str(j['outcome']) ?? 'answered',
      startedAt: DateTime.tryParse(_str(j['startedAt']) ?? ''),
      endedAt: DateTime.tryParse(_str(j['endedAt']) ?? ''),
      durationSeconds: _int(j['durationSeconds'], 0),
      staff: [for (final s in _list(j['staff'])) ?ConnectCallLogPerson.tryParse(s)],
      customers: [for (final c in _list(j['customers'])) ?ConnectCallLogPerson.tryParse(c)],
    );
  }
}

class ConnectCallLogSummary {
  const ConnectCallLogSummary({this.total = 0, this.answered = 0, this.missed = 0, this.totalSeconds = 0});
  final int total;
  final int answered;
  final int missed;
  final int totalSeconds;
}

/// `GET /api/platform/v1/connect/customers/:id/calls?before=&limit=` / `…/chat/conversations/:id/calls` (mới nhất trước).
class ConnectCallLogPage {
  const ConnectCallLogPage({this.items = const [], this.summary = const ConnectCallLogSummary(), this.nextBefore});

  final List<ConnectCallLogItem> items;
  final ConnectCallLogSummary summary;
  final String? nextBefore;

  factory ConnectCallLogPage.fromJson(Object? raw) {
    final j = _map(raw);
    final s = _map(j['summary']);
    return ConnectCallLogPage(
      items: [for (final i in _list(j['items'])) ?ConnectCallLogItem.tryParse(i)],
      summary: ConnectCallLogSummary(total: _int(s['total'], 0), answered: _int(s['answered'], 0), missed: _int(s['missed'], 0), totalSeconds: _int(s['totalSeconds'], 0)),
      nextBefore: _str(j['nextBefore']),
    );
  }
}

/// "1 giờ 05 phút", "3 phút 12 giây", "45 giây" (giống `callLogDuration` của web).
String connectCallLogDuration(int totalSeconds) {
  final s = totalSeconds < 0 ? 0 : totalSeconds;
  final h = s ~/ 3600;
  final m = (s % 3600) ~/ 60;
  if (h > 0) return '$h giờ ${m.toString().padLeft(2, '0')} phút';
  return m > 0 ? '$m phút ${s % 60} giây' : '${s % 60} giây';
}

/// Dòng tổng ở đầu khối: "12 cuộc · 1 giờ 05 phút · 2 nhỡ".
String connectCallLogSummaryText(ConnectCallLogSummary summary) {
  if (summary.total == 0) return 'Chưa có cuộc gọi nào.';
  return [
    '${summary.total} cuộc',
    if (summary.totalSeconds > 0) connectCallLogDuration(summary.totalSeconds),
    if (summary.missed > 0) '${summary.missed} nhỡ',
  ].join(' · ');
}

const Map<String, String> _outcomeText = {
  'answered': '',
  'missed': 'Cuộc gọi nhỡ',
  'declined': 'Bị từ chối',
  'busy': 'Máy bận',
  'cancelled': 'Đã huỷ',
  'failed': 'Không kết nối được',
};

/// Chữ một dòng lịch sử (nhân viên xem): tiêu đề, dòng phụ, nhỡ hay không (giống `callLogText` của web).
({String title, String detail, bool missed}) connectCallLogText(ConnectCallLogItem item) {
  final media = item.media == CallMedia.video ? 'video' : 'thoại';
  final who = item.direction == 'inbound' ? 'Khách gọi đến' : 'Gọi khách';
  final missed = item.outcome != 'answered';
  final title = missed ? '${_outcomeText[item.outcome] ?? 'Cuộc gọi nhỡ'} · ${who.toLowerCase()}' : '$who · ${connectCallLogDuration(item.durationSeconds)}';
  final staff = item.staff.map((s) => s.name).where((n) => n.isNotEmpty).toList();
  final customers = item.group ? item.customers.map((c) => c.name).where((n) => n.isNotEmpty).toList() : const <String>[];
  final detail = [
    item.group ? 'Cuộc gọi nhóm $media' : 'Cuộc gọi $media',
    if (staff.isNotEmpty) staff.join(', '),
    if (customers.isNotEmpty) 'Khách: ${customers.join(', ')}',
  ].join(' · ');
  return (title: title, detail: detail, missed: missed);
}

/* ------------------------------------------------------------------ họp online (màn 14) */

class ConnectMeetingPerson {
  const ConnectMeetingPerson({required this.type, required this.id, required this.name});
  final String type;
  final String id;
  final String name;

  static ConnectMeetingPerson? tryParse(Object? raw) {
    final j = _map(raw);
    final id = _str(j['id']);
    return id == null ? null : ConnectMeetingPerson(type: j['type'] == 'customer' ? 'customer' : 'staff', id: id, name: _str(j['name']) ?? '');
  }
}

class ConnectMeetingSession {
  const ConnectMeetingSession({this.startedAt, this.endedAt, this.durationMinutes = 0, this.attendees = const [], this.minutes, this.recordingUrl});
  final DateTime? startedAt;
  final DateTime? endedAt;
  final int durationMinutes;
  final List<ConnectMeetingPerson> attendees;
  final String? minutes;
  final String? recordingUrl;

  static ConnectMeetingSession? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final j = _map(raw);
    return ConnectMeetingSession(
      startedAt: DateTime.tryParse(_str(j['startedAt']) ?? ''),
      endedAt: DateTime.tryParse(_str(j['endedAt']) ?? ''),
      durationMinutes: _int(j['durationMinutes'], 0),
      attendees: [for (final p in _list(j['attendees'])) ?ConnectMeetingPerson.tryParse(p)],
      minutes: _str(j['minutes']),
      recordingUrl: _str(j['recordingUrl']),
    );
  }
}

/// Cuộc họp online gắn một hội thoại Connect (`ConnectMeetingView`). KHÁCH: `joinPath = /<mã-dn>/hop/<id>`; NHÂN VIÊN: `/meet/<mã>`.
class ConnectMeetingView {
  const ConnectMeetingView({
    required this.id,
    required this.conversationId,
    this.conversationTitle,
    required this.title,
    this.description,
    required this.scheduledAt,
    required this.endAt,
    this.status = 'scheduled',
    this.live = false,
    this.createdBy,
    this.participants = const [],
    this.participantCount = 0,
    this.orderCode,
    this.orderId,
    this.joinPath = '',
    this.copyLink = '',
    this.canCancel = false,
    this.lastSession,
  });

  final String id;
  final String conversationId;
  final String? conversationTitle;
  final String title;
  final String? description;
  final DateTime scheduledAt;
  final DateTime endAt;

  /// `scheduled` | `live` | `ended` | `cancelled`.
  final String status;
  final bool live;
  final ConnectMeetingPerson? createdBy;
  final List<ConnectMeetingPerson> participants;
  final int participantCount;
  final String? orderId;
  final String? orderCode;
  final String joinPath;
  final String copyLink;
  final bool canCancel;
  final ConnectMeetingSession? lastSession;

  bool get isCancelled => status == 'cancelled';

  /// Còn vào được: chưa huỷ, chưa kết thúc, giờ kết thúc chưa qua.
  bool isOpen(DateTime now) => status != 'cancelled' && status != 'ended' && endAt.isAfter(now);

  /// Mã phòng họp nội bộ của bản NHÂN VIÊN (`/meet/<mã>`); null với bản của khách.
  String? get staffMeetingCode {
    final m = RegExp(r'/meet/([^/?#]+)').firstMatch(joinPath);
    return m?.group(1);
  }

  static ConnectMeetingView? tryParse(Object? raw) {
    final j = _map(raw);
    final id = _str(j['id']);
    final start = DateTime.tryParse(_str(j['scheduledAt']) ?? '');
    if (id == null || start == null) return null;
    final order = _map(j['order']);
    final participants = [for (final p in _list(j['participants'])) ?ConnectMeetingPerson.tryParse(p)];
    return ConnectMeetingView(
      id: id,
      conversationId: _str(j['conversationId']) ?? '',
      conversationTitle: _str(j['conversationTitle']),
      title: _str(j['title']) ?? 'Cuộc họp',
      description: _str(j['description']),
      scheduledAt: start,
      endAt: DateTime.tryParse(_str(j['endAt']) ?? '') ?? start.add(const Duration(hours: 1)),
      status: _str(j['status']) ?? 'scheduled',
      live: j['live'] == true,
      createdBy: ConnectMeetingPerson.tryParse(j['createdBy']),
      participants: participants,
      participantCount: _int(j['participantCount'], participants.length),
      orderId: _str(order['id']),
      orderCode: _str(order['code']),
      joinPath: _str(j['joinPath']) ?? '',
      copyLink: _str(j['copyLink']) ?? '',
      canCancel: j['canCancel'] == true,
      lastSession: ConnectMeetingSession.tryParse(j['lastSession']),
    );
  }

  static List<ConnectMeetingView> listOf(Object? raw) => [for (final m in _list(_map(raw)['items'])) ?ConnectMeetingView.tryParse(m)];
}

/// `GET /api/connect/v1/meetings/config` (khách): nút nào hiện.
class ConnectMeetingConfig {
  const ConnectMeetingConfig({this.enabled = false, this.customerCanCreate = false, this.maxScheduleDays = 30, this.defaultMinutes = 60, this.groupCallsEnabled = false, this.customerAddPeople = false});

  final bool enabled;
  final bool customerCanCreate;
  final int maxScheduleDays;
  final int defaultMinutes;
  final bool groupCallsEnabled;
  final bool customerAddPeople;

  static const ConnectMeetingConfig off = ConnectMeetingConfig();

  factory ConnectMeetingConfig.fromJson(Object? raw) {
    final j = _map(raw);
    return ConnectMeetingConfig(
      enabled: j['enabled'] == true,
      customerCanCreate: j['customerCanCreate'] == true,
      maxScheduleDays: _int(j['maxScheduleDays'], 30).clamp(1, 30),
      defaultMinutes: _int(j['defaultMinutes'], 60).clamp(15, 480),
      groupCallsEnabled: j['groupCallsEnabled'] == true,
      customerAddPeople: j['customerAddPeople'] == true,
    );
  }
}

/// Thời lượng chọn được khi lên lịch (phút) — giống `MEETING_DURATIONS` của web.
const List<int> kConnectMeetingDurations = [15, 30, 45, 60, 90, 120, 180];

/// "30 phút", "1 giờ", "1 giờ 30 phút".
String connectMeetingDurationLabel(int m) => m < 60 ? '$m phút' : (m % 60 == 0 ? '${m ~/ 60} giờ' : '${m ~/ 60} giờ ${m % 60} phút');

/// Mốc lên lịch mặc định: nửa giờ tròn kế tiếp, cách bây giờ ít nhất 15 phút.
DateTime connectDefaultMeetingStart(DateTime now) {
  const half = 30 * 60000;
  final ms = now.millisecondsSinceEpoch + 15 * 60000;
  return DateTime.fromMillisecondsSinceEpoch(((ms + half - 1) ~/ half) * half);
}

/// Kiểm giờ họp trước khi gửi (máy chủ kiểm lại).
String? connectMeetingScheduleError(DateTime? start, DateTime now, int maxDays) {
  if (start == null) return 'Chọn ngày giờ họp.';
  if (start.isBefore(now.subtract(const Duration(minutes: 1)))) return 'Giờ họp phải ở tương lai.';
  if (start.isAfter(now.add(Duration(days: maxDays)))) return 'Chỉ lên lịch được trong $maxDays ngày tới.';
  return null;
}

/// Cuộc họp ở mục "Sắp diễn ra": chưa huỷ, chưa kết thúc (giờ gần nhất trước).
List<ConnectMeetingView> connectUpcomingMeetings(Iterable<ConnectMeetingView> items, DateTime now) =>
    items.where((m) => m.isOpen(now)).toList()..sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));

/// Nhãn trạng thái trên thẻ ("Đã huỷ", "Đã kết thúc", "Đang diễn ra"); null = sắp diễn ra.
String? connectMeetingStatusTag(ConnectMeetingView m, DateTime now) {
  if (m.status == 'cancelled') return 'Đã huỷ';
  if (m.status == 'ended' || !m.endAt.isAfter(now)) return 'Đã kết thúc';
  if (m.live || m.status == 'live' || !m.scheduledAt.isAfter(now)) return 'Đang diễn ra';
  return null;
}

/// "Hôm nay 14:00–15:00" / "Ngày mai 09:30–10:00" / "Thứ 6, 26/12 14:00–15:00" theo giờ Việt Nam (UTC+7), như mẫu màn 14.
String formatConnectMeetingTime(DateTime scheduledAt, DateTime? endAt, {DateTime? now}) {
  const offset = Duration(hours: 7);
  final s = scheduledAt.toUtc().add(offset);
  final today = (now ?? DateTime.now()).toUtc().add(offset);
  int dayIndex(DateTime d) => DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch ~/ 86400000;
  final diff = dayIndex(s) - dayIndex(today);
  String two(int n) => n.toString().padLeft(2, '0');
  String hm(DateTime d) => '${two(d.hour)}:${two(d.minute)}';
  const weekdays = ['Thứ 2', 'Thứ 3', 'Thứ 4', 'Thứ 5', 'Thứ 6', 'Thứ 7', 'CN'];
  final day = diff == 0
      ? 'Hôm nay'
      : diff == 1
      ? 'Ngày mai'
      : diff == -1
      ? 'Hôm qua'
      : '${weekdays[s.weekday - 1]}, ${two(s.day)}/${two(s.month)}';
  final e = endAt?.toUtc().add(offset);
  return e != null && e.isAfter(s) ? '$day ${hm(s)}–${hm(e)}' : '$day ${hm(s)}';
}

/// `systemEvent.type` của tin hệ thống mang thẻ cuộc họp (lời mời / nhắc giờ / huỷ / biên bản).
const String kConnectMeetingSystemEvent = 'connect.meeting';

class ConnectMeetingCardMeta {
  const ConnectMeetingCardMeta({
    required this.card,
    required this.meetingId,
    required this.title,
    required this.scheduledAt,
    this.endAt,
    this.participantCount = 0,
    this.createdByName = '',
    this.orderCode,
    this.session,
  });

  /// `invited` | `reminder` | `cancelled` | `summary`.
  final String card;
  final String meetingId;
  final String title;
  final DateTime scheduledAt;
  final DateTime? endAt;
  final int participantCount;
  final String createdByName;
  final String? orderCode;
  final ConnectMeetingSession? session;

  /// Còn bấm [Tham gia] được (lời mời / nhắc giờ, chưa qua giờ kết thúc).
  bool actionable(DateTime now) => (card == 'invited' || card == 'reminder') && (endAt == null || endAt!.isAfter(now));
}

/// Đọc thẻ cuộc họp từ `systemEvent` của một tin (null nếu không phải).
ConnectMeetingCardMeta? connectMeetingCardOf(Object? systemEvent) {
  if (systemEvent is! Map || systemEvent['type'] != kConnectMeetingSystemEvent) return null;
  final m = _map(systemEvent['meeting']);
  final id = _str(m['meetingId']);
  final title = _str(m['title']);
  final start = DateTime.tryParse(_str(m['scheduledAt']) ?? '');
  if (id == null || title == null || start == null) return null;
  final card = _str(m['card']) ?? 'invited';
  return ConnectMeetingCardMeta(
    card: const {'invited', 'reminder', 'cancelled', 'summary'}.contains(card) ? card : 'invited',
    meetingId: id,
    title: title,
    scheduledAt: start,
    endAt: DateTime.tryParse(_str(m['endAt']) ?? ''),
    participantCount: _int(m['participantCount'], 0),
    createdByName: _str(m['createdByName']) ?? '',
    orderCode: _str(_map(m['order'])['code']),
    session: ConnectMeetingSession.tryParse(m['session']),
  );
}

/// Tiêu đề nhỏ của thẻ theo loại (giống `meetingCardHeading` của web).
String connectMeetingCardHeading(ConnectMeetingCardMeta meta) => switch (meta.card) {
  'reminder' => 'Sắp đến giờ họp',
  'cancelled' => 'Đã huỷ cuộc họp',
  'summary' => 'Biên bản họp',
  _ => 'Mời họp online · ${meta.createdByName}',
};

/// "14:02–14:47 · 45 phút · 4 người: Lan, Tuấn, Chị Hoa…" của thẻ biên bản.
String? connectMeetingSessionLine(ConnectMeetingCardMeta meta) {
  final session = meta.session;
  final start = session?.startedAt;
  final end = session?.endedAt;
  if (session == null || start == null || end == null) return null;
  String hm(DateTime d) {
    final v = d.toUtc().add(const Duration(hours: 7));
    return '${v.hour.toString().padLeft(2, '0')}:${v.minute.toString().padLeft(2, '0')}';
  }

  final names = session.attendees.map((p) => p.name).where((n) => n.isNotEmpty).toList();
  final people = names.isEmpty ? '' : ' · ${names.length} người: ${names.take(5).join(', ')}${names.length > 5 ? '…' : ''}';
  return '${hm(start)}–${hm(end)} · ${session.durationMinutes < 1 ? 1 : session.durationMinutes} phút$people';
}

/// Link https an toàn (link ghi hình do nhân viên dán); khác https thì null.
String? connectSafeHttps(String? url) {
  final u = Uri.tryParse(url ?? '');
  return u != null && u.scheme == 'https' && u.host.isNotEmpty ? url : null;
}

/* ------------------------------------------------------------------ màn cuộc gọi của khách (màn 13) */

/// Tên loại mạng (connectivity của máy): `wifi` → "Wi-Fi", `mobile` → "4G/5G", `ethernet` → "Mạng dây", còn lại "Mạng".
String connectNetworkLabel(String? type) => switch (type) {
  'wifi' => 'Wi-Fi',
  'mobile' || 'cellular' => '4G/5G',
  'ethernet' => 'Mạng dây',
  _ => 'Mạng',
};

/// Dòng "Cuộc gọi mã hoá · Wi-Fi tốt" (mẫu màn 13): chất lượng THẬT do LiveKit đo (người tệ nhất trong mình + người khác), loại mạng theo máy.
/// Chưa đo được thì chỉ có loại mạng. Cuộc gọi qua LiveKit luôn mã hoá đường truyền (DTLS-SRTP).
String connectCallQualityText(Iterable<CallNetworkQuality> qualities, String? networkType) {
  const rank = {CallNetworkQuality.unknown: -1, CallNetworkQuality.excellent: 0, CallNetworkQuality.good: 1, CallNetworkQuality.poor: 2, CallNetworkQuality.lost: 3};
  var worst = CallNetworkQuality.unknown;
  for (final q in qualities) {
    if (rank[q]! > rank[worst]!) worst = q;
  }
  final net = connectNetworkLabel(networkType);
  final word = switch (worst) {
    CallNetworkQuality.lost => 'mất kết nối',
    CallNetworkQuality.poor => 'yếu',
    CallNetworkQuality.unknown => '',
    _ => 'tốt',
  };
  return 'Cuộc gọi mã hoá · ${word.isEmpty ? net : '$net $word'}';
}

/// Chữ viết tắt trên ảnh đại diện tròn: chữ đầu của từ đầu và từ cuối ("Lan Nguyễn" → "LN").
String connectCallInitials(String name) {
  final words = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  if (words.isEmpty) return '?';
  final first = words.first.characters1;
  final last = words.length > 1 ? words.last.characters1 : '';
  return '$first$last'.toUpperCase();
}

extension on String {
  String get characters1 => isEmpty ? '' : String.fromCharCode(runes.first);
}

/// Tiêu đề màn cuộc gọi phía khách: `<người bên kia> – <doanh nghiệp>` ("Chị Lan – ABC Logistics"); cuộc nhóm: `Cuộc gọi nhóm – <doanh nghiệp>`.
String connectCallPeerTitle(CallState? call, String me) {
  final info = call?.connect;
  final business = info?.businessName.trim() ?? '';
  if (info != null && info.group) return business.isNotEmpty ? 'Cuộc gọi nhóm – $business' : 'Cuộc gọi nhóm';
  String peer = info?.staffName.trim() ?? '';
  if (peer.isEmpty && call != null && info != null) {
    for (final p in call.participants) {
      if (p.userId.toLowerCase() != me.toLowerCase() && (p.status == 'joined' || p.userId == call.initiatorId)) {
        peer = info.nameOf(p.userId);
        if (peer.isNotEmpty) break;
      }
    }
  }
  if (peer.isNotEmpty && business.isNotEmpty && peer != business) return '$peer – $business';
  return peer.isNotEmpty ? peer : (business.isNotEmpty ? business : 'Doanh nghiệp');
}

/// Người đang trong cuộc (đã vào hoặc đang được mời): không mời lại.
Set<String> connectCallBusyIds(CallState? call) => {
  for (final p in call?.participants ?? const <CallParticipant>[])
    if (p.status == 'joined' || p.status == 'invited') p.userId.toLowerCase(),
};

/* ------------------------------------------------------------------ thẻ cuộc gọi nhóm trong chat */

/// Chữ thẻ cuộc gọi NHÓM Connect (giống `connectCallCardText` nhánh nhóm của web): "Cuộc gọi nhóm · n người", "Không ai trả lời",
/// "Cuộc gọi nhóm nhỡ", "Không kết nối được". [outgoing] = người xem là người gọi.
({String title, String detail, bool missed}) connectGroupCallCardText({
  required CallMedia media,
  required bool answered,
  required bool outgoing,
  required int joinedCount,
  required int durationSeconds,
  required String endReason,
  required String durationText,
}) {
  final kind = media == CallMedia.video ? 'video' : 'thoại';
  final plain = media == CallMedia.video ? 'Cuộc gọi video' : 'Cuộc gọi thoại';
  if (endReason == 'join_timeout') return (title: 'Không kết nối được', detail: 'Cuộc gọi nhóm $kind', missed: true);
  if (answered) return (title: 'Cuộc gọi nhóm · ${joinedCount < 2 ? 2 : joinedCount} người', detail: '$plain · $durationText', missed: false);
  if (outgoing) return (title: 'Không ai trả lời', detail: 'Cuộc gọi nhóm $kind', missed: false);
  return (title: 'Cuộc gọi nhóm nhỡ', detail: plain, missed: true);
}
