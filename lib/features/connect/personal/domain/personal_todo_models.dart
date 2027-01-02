/// "VIỆC CẦN LÀM" (To do) của vùng Cá nhân (chốt 02/01/2027, thay "Nhật ký"): việc riêng (chỉ mình) hoặc việc chung của một cuộc trò chuyện
/// cá nhân (nhóm cá nhân / chat 1-1 bạn bè). Route `personal/todos` bằng thẻ cá nhân (khách) hoặc cầu nối `partner/ca-nhan/...` (nhân viên).
///
/// Đọc phòng thủ: máy chủ cũ (chưa có route / thiếu trường) vẫn chạy, trường vắng lấy mặc định.
library;

import '../../data/api/connect_http.dart';

/// Phạm vi danh sách (`scope`): `mine` = mình tạo hoặc giao cho mình (mặc định); `conversation` = mọi việc của một cuộc.
enum PersonalTodoScope { mine, assigned, created, conversation }

/// Lọc trạng thái (`status`).
enum PersonalTodoStatus { open, done, all }

/// Người trong việc (tên + ảnh, không số điện thoại).
class PersonalTodoPerson {
  const PersonalTodoPerson({required this.id, this.displayName = '', this.avatarUrl});
  final String id;
  final String displayName;
  final String? avatarUrl;

  static PersonalTodoPerson? tryParse(Object? raw) {
    final j = asMap(raw);
    final id = str(j['id']);
    if (id == null) return null;
    return PersonalTodoPerson(id: id, displayName: str(j['displayName']) ?? str(j['name']) ?? '', avatarUrl: str(j['avatarUrl']));
  }
}

/// Giờ Việt Nam (UTC+7): hạn "cả ngày" máy chủ lưu là 0 giờ của ngày đó theo giờ Việt Nam.
DateTime _vnDay(DateTime t) {
  final vn = t.toUtc().add(const Duration(hours: 7));
  return DateTime(vn.year, vn.month, vn.day);
}

DateTime _localDay(DateTime t) {
  final l = t.toLocal();
  return DateTime(l.year, l.month, l.day);
}

/// Một việc cần làm.
class ConnectPersonalTodo {
  const ConnectPersonalTodo({
    required this.id,
    required this.title,
    this.note,
    this.dueAt,
    this.allDay = false,
    this.done = false,
    this.doneAt,
    this.conversationId,
    this.conversationTitle,
    this.creator,
    this.assignee,
    this.sourceMessageId,
    this.sourceConversationId,
    this.createdAt,
    this.updatedAt,
    this.canEdit = true,
    this.canDelete = true,
  });

  final String id;
  final String title;
  final String? note;
  final DateTime? dueAt;

  /// Hạn cả ngày (chỉ hiện ngày).
  final bool allDay;
  final bool done;
  final DateTime? doneAt;

  /// Việc chung của cuộc này; null = việc riêng.
  final String? conversationId;
  final String? conversationTitle;
  final PersonalTodoPerson? creator;
  final PersonalTodoPerson? assignee;
  final String? sourceMessageId;
  final String? sourceConversationId;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  /// Sửa tên / ghi chú / hạn / người được giao (người tạo). Vắng = cho sửa (máy chủ vẫn chặn nếu không được).
  final bool canEdit;

  /// Xoá (người tạo).
  final bool canDelete;

  bool get shared => (conversationId ?? '').isNotEmpty;

  /// Ngày của hạn (cả ngày: theo giờ Việt Nam; có giờ: theo giờ máy).
  DateTime? get dueDay {
    final d = dueAt;
    if (d == null) return null;
    return allDay ? _vnDay(d) : _localDay(d);
  }

  /// Chưa xong mà đã quá hạn (cả ngày: qua ngày đó; có giờ: qua giờ đó).
  bool isOverdue(DateTime now) {
    final d = dueAt;
    if (done || d == null) return false;
    if (allDay) return dueDay!.isBefore(_localDay(now));
    return d.isBefore(now);
  }

  /// Hạn rơi vào hôm nay.
  bool isDueToday(DateTime now) {
    final day = dueDay;
    return day != null && day == _localDay(now);
  }

  ConnectPersonalTodo copyWith({
    String? title,
    String? note,
    bool clearNote = false,
    DateTime? dueAt,
    bool clearDue = false,
    bool? allDay,
    bool? done,
    DateTime? doneAt,
    PersonalTodoPerson? assignee,
    bool clearAssignee = false,
  }) => ConnectPersonalTodo(
    id: id,
    title: title ?? this.title,
    note: clearNote ? null : (note ?? this.note),
    dueAt: clearDue ? null : (dueAt ?? this.dueAt),
    allDay: allDay ?? this.allDay,
    done: done ?? this.done,
    doneAt: done == false ? null : (doneAt ?? this.doneAt),
    conversationId: conversationId,
    conversationTitle: conversationTitle,
    creator: creator,
    assignee: clearAssignee ? null : (assignee ?? this.assignee),
    sourceMessageId: sourceMessageId,
    sourceConversationId: sourceConversationId,
    createdAt: createdAt,
    updatedAt: updatedAt,
    canEdit: canEdit,
    canDelete: canDelete,
  );

  static ConnectPersonalTodo? tryParse(Object? raw) {
    final j = asMap(raw);
    final id = str(j['id']);
    if (id == null) return null;
    return ConnectPersonalTodo(
      id: id,
      title: str(j['title']) ?? '',
      note: str(j['note']),
      dueAt: date(j['dueAt']),
      allDay: j['allDay'] == true,
      done: j['done'] == true || str(j['status']) == 'done',
      doneAt: date(j['doneAt']),
      conversationId: str(j['conversationId']),
      conversationTitle: str(j['conversationTitle']),
      creator: PersonalTodoPerson.tryParse(j['creator']),
      assignee: PersonalTodoPerson.tryParse(j['assignee']),
      sourceMessageId: str(j['sourceMessageId']),
      sourceConversationId: str(j['sourceConversationId']),
      createdAt: date(j['createdAt']),
      updatedAt: date(j['updatedAt']),
      canEdit: j['canEdit'] is bool ? j['canEdit'] as bool : true,
      canDelete: j['canDelete'] is bool ? j['canDelete'] as bool : true,
    );
  }
}

/// Một trang việc (`GET personal/todos`): `{items, nextCursor}` (máy chủ trả mảng trần cũng đọc được).
class ConnectPersonalTodoPage {
  const ConnectPersonalTodoPage({this.items = const [], this.nextCursor});
  final List<ConnectPersonalTodo> items;
  final String? nextCursor;

  static ConnectPersonalTodoPage parse(Object? raw) {
    final list = raw is List ? raw : asMap(raw)['items'];
    return ConnectPersonalTodoPage(
      items: [for (final x in asList(list)) ?ConnectPersonalTodo.tryParse(x)],
      nextCursor: raw is Map ? str(raw['nextCursor']) : null,
    );
  }
}

/// Thứ tự như máy chủ: chưa xong trước, hạn gần trước, không hạn sau, rồi mới tạo trước.
int comparePersonalTodos(ConnectPersonalTodo a, ConnectPersonalTodo b) {
  if (a.done != b.done) return a.done ? 1 : -1;
  final x = a.dueAt;
  final y = b.dueAt;
  if (x != null && y != null && x != y) return x.compareTo(y);
  if (x == null && y != null) return 1;
  if (x != null && y == null) return -1;
  final ca = a.createdAt;
  final cb = b.createdAt;
  if (ca != null && cb != null) return cb.compareTo(ca);
  return 0;
}

/// `YYYY-MM-DD` của một ngày (hạn cả ngày gửi lên máy chủ).
String personalTodoDayWire(DateTime day) =>
    '${day.year.toString().padLeft(4, '0')}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';
