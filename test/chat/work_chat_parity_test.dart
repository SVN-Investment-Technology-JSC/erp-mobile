import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/chat/data/models/chat_models.dart';
import 'package:power_quality_analysis/features/workspace/data/models/workspace_models.dart';
import 'package:power_quality_analysis/features/chat/presentation/widgets/components/chat_conversation_actions.dart';
import 'package:power_quality_analysis/features/chat/presentation/thread/chat_thread_backend.dart';
import 'package:power_quality_analysis/features/chat/presentation/thread/work_chat_mapper.dart';

ChatMessage _msg(String id, String at, {String body = 'x', bool deleted = false, List<ChatReactionSummary> reactions = const []}) =>
    ChatMessage(
      id: id,
      conversationId: 'c',
      senderId: 'u1',
      body: body,
      isDeleted: deleted,
      reactions: reactions,
      createdAt: at,
      updatedAt: at,
    );

void main() {
  group('ProjectChatThread / ProjectChatMessage parse (web WorkChatThread)', () {
    final json = {
      'messages': [
        {
          'id': 'm2',
          'channelId': 'ch',
          'body': 'Trả lời @An',
          'mentions': ['u-an'],
          'createdBy': 'u1',
          'createdAt': '2026-12-02T03:00:00.000Z',
          'updatedAt': '2026-12-02T03:05:00.000Z',
          'isEdited': true,
          'isDeleted': false,
          'attachmentDocumentIds': ['d1', 'd2'],
          'replyTo': {'id': 'm1', 'createdBy': 'u2', 'excerpt': 'Gốc', 'isDeleted': false, 'hasAttachment': true},
          'reactions': [
            {'reaction': 'love', 'userIds': ['u2', 'u3']},
          ],
        },
      ],
      'hasMore': true,
      'readers': [
        {'userId': 'u2', 'messageId': 'm2'},
        {'userId': 'u3'},
      ],
      'pins': [
        {
          'message': {'id': 'm1', 'body': 'Gốc', 'createdBy': 'u2', 'createdAt': '2026-12-02T02:00:00.000Z'},
          'pinnedBy': 'u1',
          'pinnedAt': '2026-12-02T04:00:00.000Z',
        },
      ],
      'focusFound': true,
    };

    test('reads reply quote, reactions, mentions, readers, pins and focusFound', () {
      final thread = ProjectChatThread.fromJson(json);
      expect(thread.hasMore, isTrue);
      expect(thread.focusFound, isTrue);
      final m = thread.messages.single;
      expect(m.mentions, ['u-an']);
      expect(m.isEdited, isTrue);
      expect(m.updatedAt, '2026-12-02T03:05:00.000Z');
      expect(m.replyTo?.id, 'm1');
      expect(m.replyTo?.hasAttachment, isTrue);
      expect(m.reactions.single.reaction, 'love');
      expect(m.reactions.single.userIds, ['u2', 'u3']);
      expect(m.attachmentDocumentIds, ['d1', 'd2']);
      expect(thread.readers.map((r) => r.userId), ['u2', 'u3']);
      expect(thread.readers.last.messageId, isNull);
      expect(thread.pins.single.message.id, 'm1');
      expect(thread.pins.single.pinnedBy, 'u1');
    });

    test('old payloads without the new fields still parse', () {
      final thread = ProjectChatThread.fromJson({
        'messages': [
          {'id': 'a', 'body': 'hi', 'createdBy': 'u', 'createdAt': '2026-01-01T00:00:00Z'},
        ],
      });
      final m = thread.messages.single;
      expect(m.replyTo, isNull);
      expect(m.reactions, isEmpty);
      expect(m.mentions, isEmpty);
      expect(m.updatedAt, '2026-01-01T00:00:00Z');
      expect(thread.readers, isEmpty);
      expect(thread.pins, isEmpty);
      expect(thread.focusFound, isFalse);
    });

    test('legacy single attachmentDocumentId becomes a one-element list', () {
      final m = ProjectChatMessage.fromJson({'id': 'a', 'createdBy': 'u', 'createdAt': 't', 'attachmentDocumentId': 'd9'});
      expect(workChatAttachmentIds(m), ['d9']);
    });
  });

  group('work_chat_mapper (web work-chat-adapter)', () {
    final raw = ProjectChatThread.fromJson({
      'messages': [
        {
          'id': 'm1',
          'body': 'có tệp',
          'createdBy': 'u1',
          'createdAt': '2026-12-02T03:00:00.000Z',
          'attachmentDocumentIds': ['img', 'doc', 'gone'],
          'replyTo': {'id': 'm0', 'createdBy': 'u2', 'excerpt': 'trước', 'isDeleted': true},
          'reactions': [
            {'reaction': 'like', 'userIds': ['u2']},
          ],
        },
      ],
    }).messages.single;

    test('maps to a chat message with quote, reactions and document attachments', () {
      final docs = <String, ChatAttachment>{
        'img': ChatAttachment(id: 'img', fileName: 'a.png', contentType: 'image/png', isImage: true),
        'doc': ChatAttachment(id: 'doc', fileName: 'b.pdf', contentType: 'application/pdf', sizeBytes: 1024),
      };
      final m = workChatToMessage(raw, channelId: 'ch', documents: docs);
      expect(m.conversationId, 'ch');
      expect(m.kind, 'text');
      expect(m.replyTo?.isDeleted, isTrue);
      expect(m.reactions.single.userIds, ['u2']);
      expect(m.attachments.map((a) => a.fileName), ['a.png', 'b.pdf', kWorkChatUnknownAttachmentName]);
      expect(m.attachments.first.isImage, isTrue);
      expect(m.attachments.last.isImage, isFalse);
    });

    test('workChatAttachmentOf marks only image/* documents as images', () {
      const doc = WorkspaceDocumentItem(id: 'd', name: 'Báo giá', fileName: 'bao-gia.xlsx', contentType: 'application/vnd.ms-excel', sizeBytes: 5);
      final a = workChatAttachmentOf(doc);
      expect(a.fileName, 'bao-gia.xlsx');
      expect(a.isImage, isFalse);
      expect(a.sizeBytes, 5);
    });

    test('readers become members whose lastReadAt is the read message time (drives "Đã xem")', () {
      final thread = ProjectChatThread.fromJson({
        'messages': [
          {'id': 'm1', 'body': 'a', 'createdBy': 'u1', 'createdAt': '2026-12-02T03:00:00.000Z'},
          {'id': 'm2', 'body': 'b', 'createdBy': 'u1', 'createdAt': '2026-12-02T04:00:00.000Z'},
        ],
        'readers': [
          {'userId': 'u2', 'messageId': 'm2'},
          {'userId': 'u3', 'messageId': 'm1'},
          {'userId': 'u4'},
        ],
      });
      final members = workChatReadersToMembers(thread.readers, thread.messages);
      expect(members.firstWhere((m) => m.userId == 'u2').lastReadAt, '2026-12-02T04:00:00.000Z');
      expect(members.firstWhere((m) => m.userId == 'u3').lastReadAt, '2026-12-02T03:00:00.000Z');
      expect(DateTime.parse(members.firstWhere((m) => m.userId == 'u4').lastReadAt!).isBefore(DateTime.parse('2026-01-01')), isTrue);
    });

    test('workChatWithReader moves an existing reader and adds a new one; unknown message is ignored', () {
      final msgs = [_msg('m1', '2026-12-02T03:00:00.000Z'), _msg('m2', '2026-12-02T04:00:00.000Z')];
      var members = [ChatMember(userId: 'U2', lastReadAt: '2026-12-02T03:00:00.000Z')];
      members = workChatWithReader(members, msgs, 'u2', 'm2');
      expect(members.length, 1);
      expect(members.single.lastReadAt, '2026-12-02T04:00:00.000Z');
      members = workChatWithReader(members, msgs, 'u9', 'm1');
      expect(members.length, 2);
      expect(workChatWithReader(members, msgs, 'u9', 'zzz'), same(members));
    });

    test('pins map to chat pinned messages', () {
      final pins = workChatPinsToPinned(
        ProjectChatPin.listFrom([
          {
            'message': {'id': 'm1', 'body': 'ghim', 'createdBy': 'u2', 'createdAt': '2026-12-02T02:00:00Z'},
            'pinnedBy': 'u1',
            'pinnedAt': '2026-12-02T04:00:00Z',
          },
        ]),
        channelId: 'ch',
      );
      expect(pins.single.message.body, 'ghim');
      expect(pins.single.message.conversationId, 'ch');
      expect(pins.single.pinnedBy, 'u1');
    });
  });

  group('mergeChatMessages (web mergeMessages / mergeWork)', () {
    test('sorts by time then id, takes the newer copy and keeps unchanged objects', () {
      final a = _msg('a', '2026-12-02T01:00:00Z');
      final b = _msg('b', '2026-12-02T02:00:00Z');
      final bReacted = _msg('b', '2026-12-02T02:00:00Z', reactions: [ChatReactionSummary(reaction: 'love', userIds: ['u2'])]);
      final c = _msg('c', '2026-12-02T03:00:00Z');
      final merged = mergeChatMessages([b, a], [c, a, bReacted]);
      expect(merged.map((m) => m.id), ['a', 'b', 'c']);
      expect(identical(merged[0], a), isTrue, reason: 'unchanged message keeps its object so the list does not repaint');
      expect(merged[1].reactions.single.reaction, 'love');
    });

    test('dropDeleted removes deleted messages (work chat) but keeps tombstones otherwise (internal chat)', () {
      final del = _msg('d', '2026-12-02T01:00:00Z', deleted: true);
      expect(mergeChatMessages([], [del], dropDeleted: true), isEmpty);
      expect(mergeChatMessages([], [del]).single.isDeleted, isTrue);
    });

    test('an edit (new body/updatedAt) replaces the old copy', () {
      final old = _msg('a', '2026-12-02T01:00:00Z', body: 'cũ');
      final edited = ChatMessage(
        id: 'a',
        conversationId: 'c',
        senderId: 'u1',
        body: 'mới',
        isEdited: true,
        createdAt: '2026-12-02T01:00:00Z',
        updatedAt: '2026-12-02T01:05:00Z',
      );
      expect(mergeChatMessages([old], [edited]).single.body, 'mới');
    });
  });

  group('mute choices (web MUTE_CHOICES)', () {
    final now = DateTime(2026, 12, 2, 14, 30);

    test('1h and 4h are relative; forever is null', () {
      expect(chatMuteUntil(ChatMuteChoice.hour1, now: now), now.add(const Duration(hours: 1)).toUtc().toIso8601String());
      expect(chatMuteUntil(ChatMuteChoice.hours4, now: now), now.add(const Duration(hours: 4)).toUtc().toIso8601String());
      expect(chatMuteUntil(ChatMuteChoice.forever, now: now), isNull);
    });

    test('tomorrow is 08:00 local of the next day', () {
      final iso = chatMuteUntil(ChatMuteChoice.tomorrow, now: now)!;
      final local = DateTime.parse(iso).toLocal();
      expect([local.year, local.month, local.day, local.hour, local.minute], [2026, 12, 3, 8, 0]);
    });

    test('note: same day shows the clock, other day shows date + clock, none is indefinite', () {
      final sameDay = DateTime(2026, 12, 2, 16, 5).toUtc().toIso8601String();
      final nextDay = DateTime(2026, 12, 3, 8, 0).toUtc().toIso8601String();
      expect(chatMuteNote(sameDay, now: now), 'đến 16:05');
      expect(chatMuteNote(nextDay, now: now), 'đến 03/12 08:00');
      expect(chatMuteNote(null, now: now), 'vô thời hạn');
    });
  });
}
