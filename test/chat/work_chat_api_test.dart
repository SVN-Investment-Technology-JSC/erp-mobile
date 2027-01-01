import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/workspace/data/datasources/workspace_chat_thread_api.dart';
import 'package:power_quality_analysis/features/chat/presentation/thread/chat_thread_backend.dart';
import 'package:power_quality_analysis/features/chat/presentation/thread/work_chat_thread_backend.dart';
import 'package:power_quality_analysis/features/workspace/data/services/workspace_service.dart';

/// Chặn mọi request của [api] (chèn đầu chuỗi interceptor nên không ra mạng) và trả [respond].
class _Captured {
  final List<RequestOptions> requests = [];
  RequestOptions get last => requests.last;
}

_Captured _fake(WorkspaceChatThreadApi api, Response<dynamic> Function(RequestOptions) respond) {
  final captured = _Captured();
  api.dio.interceptors.insert(
    0,
    InterceptorsWrapper(
      onRequest: (options, handler) {
        captured.requests.add(options);
        handler.resolve(respond(options));
      },
    ),
  );
  return captured;
}

Response<dynamic> _ok(RequestOptions o, dynamic data, {int status = 200}) =>
    Response(requestOptions: o, statusCode: status, data: data);

Map<String, dynamic> _msg(String id, {String body = 'x', String at = '2026-12-02T03:00:00.000Z', Map<String, dynamic>? extra}) => {
      'id': id,
      'body': body,
      'createdBy': 'u1',
      'createdAt': at,
      'updatedAt': at,
      ...?extra,
    };

void main() {
  group('WorkspaceChatThreadApi (web work-chat-api.ts)', () {
    test('loadThread: latest page, older page by `before`, jump by `until` (before wins)', () async {
      final api = WorkspaceChatThreadApi();
      final cap = _fake(api, (o) => _ok(o, {'messages': [_msg('a')], 'hasMore': true, 'readers': [], 'pins': []}));

      final latest = await api.loadThread('work_item', 'W1');
      expect(cap.last.method, 'GET');
      expect(cap.last.path, '/api/workspace/v1/chat/work_item/W1');
      expect(cap.last.queryParameters, isEmpty);
      expect(latest.data!.hasMore, isTrue);

      await api.loadThread('project', 'P1', before: 'm9');
      expect(cap.last.path, '/api/workspace/v1/chat/project/P1');
      expect(cap.last.queryParameters, {'before': 'm9'});

      await api.loadThread('work_item', 'W1', until: 'm5');
      expect(cap.last.queryParameters, {'until': 'm5'});

      await api.loadThread('work_item', 'W1', before: 'm9', until: 'm5');
      expect(cap.last.queryParameters, {'before': 'm9'}, reason: 'web: before takes precedence over until');
    });

    test('sendMessage posts replyToId (NOT replyToMessageId), mentions, attachment ids; parses droppedMentions', () async {
      final api = WorkspaceChatThreadApi();
      final cap = _fake(
        api,
        (o) => _ok(o, {'message': _msg('new', body: 'ok'), 'droppedMentions': ['u-x']}, status: 201),
      );
      final res = await api.sendMessage(
        entityType: 'work_item',
        entityId: 'W1',
        body: 'ok',
        mentions: ['u2'],
        attachmentDocumentIds: ['d1'],
        replyToId: 'm1',
      );
      expect(cap.last.method, 'POST');
      expect(cap.last.path, '/api/workspace/v1/chat/messages');
      expect(cap.last.data, {
        'entityType': 'work_item',
        'entityId': 'W1',
        'body': 'ok',
        'mentions': ['u2'],
        'attachmentDocumentIds': ['d1'],
        'replyToId': 'm1',
      });
      expect((cap.last.data as Map).containsKey('replyToMessageId'), isFalse);
      expect(res.data!.message.id, 'new');
      expect(res.data!.droppedMentions, ['u-x']);
    });

    test('sendMessage without reply/files sends only the required fields', () async {
      final api = WorkspaceChatThreadApi();
      final cap = _fake(api, (o) => _ok(o, {'message': _msg('n'), 'droppedMentions': []}));
      await api.sendMessage(entityType: 'project', entityId: 'P1', body: 'hi');
      expect(cap.last.data, {'entityType': 'project', 'entityId': 'P1', 'body': 'hi', 'mentions': <String>[]});
    });

    test('edit / remove / react / pin / unpin use the web routes and parse the updated message / pins', () async {
      final api = WorkspaceChatThreadApi();
      final cap = _fake(api, (o) {
        if (o.path.endsWith('/pin')) {
          return _ok(o, {'pins': [{'message': _msg('m1'), 'pinnedBy': 'u1', 'pinnedAt': '2026-12-02T04:00:00Z'}]});
        }
        if (o.method == 'DELETE') return _ok(o, null, status: 204);
        return _ok(o, _msg('m1', body: 'đã sửa', extra: {
          'isEdited': true,
          'reactions': [{'reaction': 'love', 'userIds': ['u2']}],
        }));
      });

      final edited = await api.editMessage('m1', 'đã sửa', ['u2']);
      expect([cap.last.method, cap.last.path], ['PATCH', '/api/workspace/v1/chat/messages/m1']);
      expect(cap.last.data, {'body': 'đã sửa', 'mentions': ['u2']});
      expect(edited.data!.isEdited, isTrue);

      final reacted = await api.react('m1', 'love');
      expect([cap.last.method, cap.last.path], ['PUT', '/api/workspace/v1/chat/messages/m1/reaction']);
      expect(cap.last.data, {'reaction': 'love'});
      expect(reacted.data!.reactions.single.userIds, ['u2']);

      await api.react('m1', null);
      expect(cap.last.data, {'reaction': null});

      final pinned = await api.setPinned('m1', pinned: true);
      expect([cap.last.method, cap.last.path], ['PUT', '/api/workspace/v1/chat/messages/m1/pin']);
      expect(pinned.data!.single.message.id, 'm1');

      await api.setPinned('m1', pinned: false);
      expect(cap.last.method, 'DELETE');

      final removed = await api.removeMessage('m1');
      expect([cap.last.method, cap.last.path], ['DELETE', '/api/workspace/v1/chat/messages/m1']);
      expect(removed.ok, isTrue);
    });

    test('search sends q and pages by `before`', () async {
      final api = WorkspaceChatThreadApi();
      final cap = _fake(api, (o) => _ok(o, {'messages': [_msg('a'), _msg('b')], 'hasMore': true}));
      final page = await api.search('work_item', 'W1', '  báo giá ', before: 'b');
      expect(cap.last.path, '/api/workspace/v1/chat/work_item/W1/search');
      expect(cap.last.queryParameters, {'q': 'báo giá', 'before': 'b'});
      expect(page.data!.messages.length, 2);
      expect(page.data!.hasMore, isTrue);
    });

    test('server error message (Vietnamese) is surfaced', () async {
      final api = WorkspaceChatThreadApi();
      _fake(api, (o) => _ok(o, {'message': 'Chỉ ghim được tối đa 5 tin.'}, status: 409));
      final res = await api.setPinned('m1', pinned: true);
      expect(res.ok, isFalse);
      expect(res.error, 'Chỉ ghim được tối đa 5 tin.');
    });
  });

  group('WorkChatThreadBackend (maps API → shared chat thread)', () {
    WorkChatThreadBackend backendWith(WorkspaceChatThreadApi api) => WorkChatThreadBackend(
          // projectId rỗng: không tải tài liệu/thành viên dự án (không ra mạng)
          channel: const WorkChatChannel(entityType: 'work_item', entityId: 'W1', projectId: '', code: 'CV005', title: 'Báo giá'),
          workspace: WorkspaceService(),
          api: api,
        );

    test('loadLatest maps messages, readers → members, pins; drops deleted', () async {
      final api = WorkspaceChatThreadApi();
      _fake(api, (o) => _ok(o, {
            'messages': [
              _msg('m1', at: '2026-12-02T03:00:00.000Z'),
              _msg('m2', at: '2026-12-02T04:00:00.000Z'),
              _msg('gone', extra: {'isDeleted': true}),
            ],
            'hasMore': true,
            'readers': [{'userId': 'u2', 'messageId': 'm2'}],
            'pins': [{'message': _msg('m1'), 'pinnedBy': 'u1', 'pinnedAt': '2026-12-02T05:00:00Z'}],
          }));
      final page = (await backendWith(api).loadLatest())!;
      expect(page.messages.map((m) => m.id), ['m1', 'm2']);
      expect(page.hasMore, isTrue);
      expect(page.members.single.lastReadAt, '2026-12-02T04:00:00.000Z');
      expect(page.pins.single.message.id, 'm1');
    });

    test('loadLatest returns null when the request fails (screen keeps current messages)', () async {
      final api = WorkspaceChatThreadApi();
      _fake(api, (o) => _ok(o, {'message': 'lỗi'}, status: 500));
      expect(await backendWith(api).loadLatest(), isNull);
    });

    test('loadOlder passes before; loadAround: one "until" window, then pages back (like web) when the server cannot (> 300 messages); null when really missing', () async {
      final api = WorkspaceChatThreadApi();
      var focusFound = false;
      // Lịch sử: m1 (cũ) ← m5 ← m9 (mới nhất). Trang mới nhất chỉ có m9.
      final cap = _fake(api, (o) {
        final q = o.queryParameters;
        if (q['until'] != null) return _ok(o, {'messages': focusFound ? [_msg('m1')] : [_msg('m9', at: '2026-12-02T09:00:00.000Z')], 'focusFound': focusFound, 'hasMore': !focusFound});
        if (q['before'] == 'm9') return _ok(o, {'messages': [_msg('m5', at: '2026-12-02T05:00:00.000Z')], 'hasMore': true});
        if (q['before'] == 'm5') return _ok(o, {'messages': [_msg('m1', at: '2026-12-02T01:00:00.000Z')], 'hasMore': false});
        return _ok(o, {'messages': [_msg('m9', at: '2026-12-02T09:00:00.000Z')], 'hasMore': true});
      });
      final backend = backendWith(api);
      await backend.loadOlder('m5');
      expect(cap.last.queryParameters, {'before': 'm5'});

      // Xa quá một lượt "until": tải lùi từng trang tới m1.
      final far = (await backend.loadAround('m1'))!;
      expect(cap.requests.map((r) => r.queryParameters).skip(1).toList(), [
        {'until': 'm1'},
        <String, dynamic>{},
        {'before': 'm9'},
        {'before': 'm5'},
      ]);
      expect(far.messages.map((m) => m.id), ['m1', 'm5', 'm9']);
      expect(far.hasMore, isFalse);

      // Không có trong lịch sử.
      expect(await backend.loadAround('khong-co'), isNull);

      // Máy chủ tìm được trong một lượt.
      focusFound = true;
      expect((await backend.loadAround('m1'))!.messages.single.id, 'm1');
    });

    test('send maps the saved message and droppedMentions; failure keeps the server message', () async {
      final api = WorkspaceChatThreadApi();
      var fail = false;
      final cap = _fake(api, (o) => fail
          ? _ok(o, {'message': 'Gửi quá nhanh, thử lại sau.'}, status: 429)
          : _ok(o, {'message': _msg('n1', body: 'chào'), 'droppedMentions': ['u9']}, status: 201));
      final backend = backendWith(api);

      final ok = await backend.send(body: 'chào', mentions: ['u9'], replyToId: 'm1', attachmentIds: const [], clientId: 'c');
      expect(ok.ok, isTrue);
      expect(ok.message!.body, 'chào');
      expect(ok.droppedMentions, ['u9']);
      expect((cap.last.data as Map)['replyToId'], 'm1');

      fail = true;
      final bad = await backend.send(body: 'x', mentions: const [], attachmentIds: const [], clientId: 'c2');
      expect(bad.ok, isFalse);
      expect(bad.errorMessage, 'Gửi quá nhanh, thử lại sau.');
      expect(bad.rateLimited, isTrue);
    });

    test('react / edit / remove / pin return mapped results', () async {
      final api = WorkspaceChatThreadApi();
      _fake(api, (o) {
        if (o.path.endsWith('/pin')) {
          return o.method == 'PUT'
              ? _ok(o, {'pins': [{'message': _msg('m1', body: 'ghim'), 'pinnedBy': 'u1', 'pinnedAt': 't'}]})
              : _ok(o, {'pins': []});
        }
        if (o.method == 'DELETE') return _ok(o, null, status: 204);
        return _ok(o, _msg('m1', body: 'sửa', extra: {'isEdited': true, 'reactions': [{'reaction': 'like', 'userIds': ['me']}]}));
      });
      final backend = backendWith(api);
      expect((await backend.react('m1', 'like'))!.reactions.single.reaction, 'like');
      final edited = await backend.edit('m1', 'sửa', const []);
      expect(edited.message!.isEdited, isTrue);
      expect((await backend.setPinned('m1', pinned: true)).pins!.single.message.body, 'ghim');
      expect((await backend.setPinned('m1', pinned: false)).pins, isEmpty);
      expect(await backend.remove('m1'), isTrue);
    });

    test('capabilities: work chat deletes for good, no info screen / image button / per-message reminder', () {
      final b = backendWith(WorkspaceChatThreadApi());
      expect(b.tombstoneOnRecall, isFalse);
      expect(b.supportsMentionAll, isTrue);
      expect(b.hasInfoScreen, isFalse);
      expect(b.hasImageButton, isFalse);
      expect(b.hasMessageReminder, isFalse);
      expect(b.conversation.kind, 'work');
    });
  });

  group('parseWorkChatSignal (web WorkThreadView realtime rules)', () {
    Map<String, dynamic> sig(String change, {String entity = 'W1', String? actor = 'u2', String? msg = 'm1'}) => {
          'entityType': 'work_item',
          'entityId': entity,
          'change': change,
          'actorUserId': actor,
          'messageId': msg,
        };

    test('other thread and `prefs` are ignored', () {
      expect(parseWorkChatSignal(sig('created', entity: 'W2'), entityType: 'work_item', entityId: 'W1').signals, isEmpty);
      expect(parseWorkChatSignal(sig('prefs'), entityType: 'work_item', entityId: 'W1').signals, isEmpty);
      expect(parseWorkChatSignal({...sig('created'), 'entityType': 'project'}, entityType: 'work_item', entityId: 'W1').signals, isEmpty);
    });

    test('read updates in place (no reload) and stops the actor typing', () {
      final plan = parseWorkChatSignal(sig('read'), entityType: 'work_item', entityId: 'W1');
      expect(plan.signals.map((s) => s.change), [ChatThreadChange.read]);
      expect(plan.signals.single.actorUserId, 'u2');
      expect(plan.stoppedTypingUserId, 'u2');
    });

    test('deleted removes the message and still reloads; created/edited just reload', () {
      final del = parseWorkChatSignal(sig('deleted'), entityType: 'work_item', entityId: 'W1');
      expect(del.signals.map((s) => s.change), [ChatThreadChange.deleted, ChatThreadChange.reload]);
      expect(del.signals.first.messageId, 'm1');
      for (final c in ['created', 'edited']) {
        expect(parseWorkChatSignal(sig(c), entityType: 'work_item', entityId: 'W1').signals.map((s) => s.change), [ChatThreadChange.reload]);
      }
    });
  });
}
