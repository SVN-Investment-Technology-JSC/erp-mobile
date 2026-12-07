import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:power_quality_analysis/features/chat/data/services/chat_draft_logic.dart';
import 'package:power_quality_analysis/features/chat/data/services/chat_draft_store.dart';

void main() {
  const day = Duration.millisecondsPerDay;

  group('chat_draft_logic', () {
    test('khoá tách theo tenant và người dùng', () {
      expect(chatDraftStorageKey('t1', 'u1'), isNot(chatDraftStorageKey('t1', 'u2')));
      expect(chatDraftStorageKey('t1', 'u1'), isNot(chatDraftStorageKey('t2', 'u1')));
    });

    test('phạm vi nháp: luồng và sửa tin khác nhau', () {
      expect(chatDraftScope('chat', 'c1'), 'chat:c1');
      expect(chatDraftScope('chat', 'c1', edit: true), isNot(chatDraftScope('chat', 'c1')));
      expect(chatDraftScope('chat', 'c1', thread: 'm9'), isNot(chatDraftScope('chat', 'c1')));
    });

    test('tuần tự hoá hai chiều, bỏ bản hỏng', () {
      final src = {
        'a': const ChatDraft(text: 'xin chào', replyToId: 'm1', mentionIds: ['u2'], updatedAt: 5),
        'b': const ChatDraft(text: 'sửa', editMessageId: 'm2', updatedAt: 6),
      };
      final back = decodeChatDrafts(encodeChatDrafts(src));
      expect(back['a']!.text, 'xin chào');
      expect(back['a']!.replyToId, 'm1');
      expect(back['a']!.mentionIds, ['u2']);
      expect(back['b']!.editMessageId, 'm2');
      expect(decodeChatDrafts('không phải json'), isEmpty);
      expect(decodeChatDrafts('{"x": 5, "y": {"t": 1}}'), isEmpty);
      expect(decodeChatDrafts(null), isEmpty);
    });

    test('dọn nháp quá 30 ngày, rỗng và giới hạn 200', () {
      const now = 100 * day;
      final drafts = {
        'old': ChatDraft(text: 'cũ', updatedAt: now - 31 * day),
        'blank': ChatDraft(text: '   ', updatedAt: now),
        'ok': ChatDraft(text: 'còn', updatedAt: now - 29 * day),
        for (var i = 0; i < 250; i++) 'k$i': ChatDraft(text: 'x', updatedAt: now - i * 1000),
      };
      final out = pruneChatDrafts(drafts, nowMs: now);
      expect(out.length, kChatDraftMaxCount);
      expect(out.containsKey('old'), isFalse);
      expect(out.containsKey('blank'), isFalse);
      expect(out.containsKey('k0'), isTrue);
      expect(out.containsKey('k249'), isFalse);
    });

    test('xem trước một dòng, cắt gọn', () {
      expect(chatDraftPreview('a\n  b\tc'), 'a b c');
      final long = chatDraftPreview('x' * 200);
      expect(long.length, kChatDraftPreviewMax + 1);
      expect(long.endsWith('…'), isTrue);
    });
  });

  group('ChatDraftStore', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    Future<ChatDraftStore> open(String user, String tenant) async {
      final s = ChatDraftStore();
      s.bind(userId: user, tenantId: tenant);
      await s.ensureLoaded();
      return s;
    }

    test('lưu, đọc lại ở phiên mới, xoá', () async {
      final a = await open('u1', 't1');
      await a.save('chat:c1', 'nháp', replyToId: 'm1', mentionIds: ['u2']);
      expect(a.preview('chat:c1'), 'nháp');

      final b = await open('u1', 't1');
      expect(b.get('chat:c1')!.text, 'nháp');
      expect(b.get('chat:c1')!.replyToId, 'm1');
      expect(b.get('chat:c1')!.mentionIds, ['u2']);

      await b.save('chat:c1', '   ');
      expect(b.get('chat:c1'), isNull);
      expect((await open('u1', 't1')).get('chat:c1'), isNull);
    });

    test('không lẫn giữa user và tenant', () async {
      final a = await open('u1', 't1');
      await a.save('chat:c1', 'của u1');
      expect((await open('u2', 't1')).get('chat:c1'), isNull);
      expect((await open('u1', 't2')).get('chat:c1'), isNull);
      expect((await open('u1', 't1')).get('chat:c1')!.text, 'của u1');
    });

    test('nháp sửa tin riêng với nháp thường', () async {
      final a = await open('u1', 't1');
      await a.save(chatDraftScope('chat', 'c1'), 'thường');
      await a.save(chatDraftScope('chat', 'c1', edit: true), 'sửa', editMessageId: 'm3');
      expect(a.get(chatDraftScope('chat', 'c1'))!.text, 'thường');
      expect(a.get(chatDraftScope('chat', 'c1', edit: true))!.editMessageId, 'm3');
      expect(a.preview(chatDraftScope('chat', 'c1', edit: true)), 'sửa');
    });

    test('dọn nháp cũ khi nạp', () async {
      SharedPreferences.setMockInitialValues({
        chatDraftStorageKey('t1', 'u1'): encodeChatDrafts({
          'old': const ChatDraft(text: 'cũ', updatedAt: 1),
          'new': ChatDraft(text: 'mới', updatedAt: DateTime.now().millisecondsSinceEpoch),
        }),
      });
      final a = await open('u1', 't1');
      expect(a.get('old'), isNull);
      expect(a.get('new')!.text, 'mới');
    });

    test('đăng xuất xoá nháp của tài khoản đó, giữ tài khoản khác', () async {
      final a = await open('u1', 't1');
      await a.save('chat:c1', 'a');
      final other = await open('u2', 't1');
      await other.save('chat:c1', 'b');
      await a.clearForCurrentUser();
      expect(a.get('chat:c1'), isNull);
      expect((await open('u1', 't1')).get('chat:c1'), isNull);
      expect((await open('u2', 't1')).get('chat:c1')!.text, 'b');
    });

    test('tệp đính kèm chỉ giữ trong bộ nhớ', () async {
      final a = await open('u1', 't1');
      a.stashAttachments('chat:c1', ['f1', 'f2']);
      expect(a.attachmentsOf<String>('chat:c1'), ['f1', 'f2']);
      a.stashAttachments('chat:c1', const []);
      expect(a.attachmentsOf<String>('chat:c1'), isEmpty);
    });

    test('chưa gắn tài khoản thì không ghi gì', () async {
      final s = ChatDraftStore();
      await s.save('chat:c1', 'x');
      expect(s.get('chat:c1'), isNull);
    });
  });
}
