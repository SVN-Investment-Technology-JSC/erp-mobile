import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/chat/data/models/chat_models.dart';
import 'package:power_quality_analysis/features/chat/presentation/thread/chat_conversation_order.dart';

ChatConversation conv(String id, {String? last, String? pinned, String created = '2026-01-01T00:00:00Z', String kind = 'group'}) =>
    ChatConversation(id: id, kind: kind, createdAt: created, lastMessageAt: last, pinnedAt: pinned);

void main() {
  test('cuộc có tin mới nhất lên đầu, kể cả khi danh sách vào không đúng thứ tự', () {
    final out = sortConversationsByLatest([
      conv('a', last: '2026-12-10T08:00:00Z'),
      conv('b', last: '2026-12-12T08:00:00Z'),
      conv('c', last: '2026-12-11T08:00:00Z'),
    ]);
    expect(out.map((c) => c.id), ['b', 'c', 'a']);
  });

  test('so theo thời điểm thật khi múi giờ khác nhau, không so chuỗi', () {
    final out = sortConversationsByLatest([
      conv('x', last: '2026-12-12T10:00:00+07:00'), // = 03:00Z
      conv('y', last: '2026-12-12T05:00:00Z'),
    ]);
    expect(out.map((c) => c.id), ['y', 'x']);
  });

  test('ghim lên đầu (ghim sau trước), phần còn lại theo thời gian', () {
    final out = sortConversationsByLatest([
      conv('n1', last: '2026-12-12T09:00:00Z'),
      conv('p1', last: '2026-01-01T00:00:00Z', pinned: '2026-12-01T00:00:00Z'),
      conv('p2', last: '2026-01-02T00:00:00Z', pinned: '2026-12-05T00:00:00Z'),
      conv('n2', last: '2026-12-12T10:00:00Z'),
    ]);
    expect(out.map((c) => c.id), ['p2', 'p1', 'n2', 'n1']);
  });

  test('không có tin thì lấy lúc tạo; không có mốc nào thì xuống cuối', () {
    final out = sortConversationsByLatest([
      conv('none', created: ''),
      conv('old', created: '2026-03-01T00:00:00Z'),
      conv('new', last: '2026-12-01T00:00:00Z'),
    ]);
    expect(out.map((c) => c.id), ['new', 'old', 'none']);
  });

  test('hơn 100 cuộc bằng nhau vẫn giữ nguyên thứ tự ban đầu (không đảo)', () {
    final input = [for (var i = 0; i < 120; i++) conv('c$i', last: '2026-12-12T08:00:00Z')];
    expect(sortConversationsByLatest(input).map((c) => c.id), input.map((c) => c.id));
  });

  test('đang tìm (byTime=false): chỉ ghim lên đầu, giữ thứ tự xếp hạng tìm kiếm', () {
    final out = sortConversationsByLatest([
      conv('r1', last: '2026-01-01T00:00:00Z'),
      conv('r2', last: '2026-12-01T00:00:00Z'),
      conv('p', last: '2026-01-01T00:00:00Z', pinned: '2026-12-01T00:00:00Z'),
    ], byTime: false);
    expect(out.map((c) => c.id), ['p', 'r1', 'r2']);
  });
}
