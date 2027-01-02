import '../fake_connect_server.dart';

const String kTodoBase = '/api/connect/v1/personal/todos';

/// `dueAt` cả ngày của [day] (0 giờ giờ Việt Nam, như máy chủ).
String vnDayIso(DateTime day) => DateTime.utc(day.year, day.month, day.day).subtract(const Duration(hours: 7)).toIso8601String();

Map<String, dynamic> todoJson(
  String id,
  String title, {
  String? dueAt,
  bool allDay = false,
  bool done = false,
  String? conversationId,
  String? conversationTitle,
  Map<String, dynamic>? assignee,
  bool canEdit = true,
  bool canDelete = true,
}) => {
  'id': id,
  'title': title,
  'note': null,
  'dueAt': dueAt,
  'allDay': allDay,
  'done': done,
  'doneAt': done ? '2027-01-01T00:00:00Z' : null,
  'conversationId': conversationId,
  'conversationTitle': conversationTitle,
  'creator': {'id': 'pa-me', 'displayName': 'Phạm Quốc Khách', 'avatarUrl': null},
  'assignee': assignee,
  'sourceMessageId': null,
  'createdAt': '2027-01-01T00:00:00Z',
  'updatedAt': '2027-01-01T00:00:00Z',
  'canEdit': canEdit,
  'canDelete': canDelete,
};

/// Máy chủ "Việc cần làm" giả trong bộ nhớ (`GET/POST personal/todos`, `PATCH/DELETE personal/todos/:id`), gắn lên [FakeConnectServer].
class FakeTodoServer {
  FakeTodoServer(this.server, [List<Map<String, dynamic>> items = const []]) {
    for (final t in items) {
      byId[t['id'] as String] = Map.of(t);
    }
    server.on('GET $kTodoBase', (r) {
      final q = r.uri.queryParameters;
      final status = q['status'] ?? 'open';
      final conv = q['conversationId'];
      final list = [
        for (final t in byId.values)
          if ((status == 'all' || (status == 'done') == (t['done'] == true)) && (conv == null || t['conversationId'] == conv)) t,
      ];
      return FakeReply(200, {'items': list, 'nextCursor': null});
    });
    server.on('POST $kTodoBase', (r) {
      final b = Map<String, dynamic>.from(r.body as Map);
      final id = 'tn${++_seq}';
      final t = todoJson(id, b['title'] as String, dueAt: b['dueAt'] as String?, allDay: b['allDay'] == true, conversationId: b['conversationId'] as String?)
        ..['sourceMessageId'] = b['sourceMessageId']
        ..['note'] = b['note'];
      byId[id] = t;
      _route(id);
      return FakeReply(200, t);
    });
    for (final id in byId.keys.toList()) {
      _route(id);
    }
  }

  final FakeConnectServer server;
  final Map<String, Map<String, dynamic>> byId = {};
  int _seq = 0;

  void _route(String id) {
    server.on('PATCH $kTodoBase/$id', (r) {
      final b = Map<String, dynamic>.from(r.body as Map);
      final t = {...byId[id]!, ...b};
      if (b.containsKey('done')) t['doneAt'] = b['done'] == true ? '2027-01-02T01:00:00Z' : null;
      byId[id] = t;
      return FakeReply(200, t);
    });
    server.on('DELETE $kTodoBase/$id', (r) {
      byId.remove(id);
      return const FakeReply(200, {'ok': true});
    });
  }

  List<RecordedRequest> calls(String method) => [for (final r in server.requests) if (r.method == method && r.path.startsWith(kTodoBase)) r];
}
