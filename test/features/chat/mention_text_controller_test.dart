import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/chat/presentation/widgets/components/mention_text_controller.dart';

void main() {
  const style = TextStyle(fontSize: 14, color: Colors.black);

  Future<TextSpan> spanOf(WidgetTester tester, MentionTextEditingController c) async {
    late TextSpan span;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            span = c.buildTextSpan(context: context, style: style, withComposing: false);
            return const SizedBox();
          },
        ),
      ),
    );
    return span;
  }

  test('chỉ tô tên đã chọn, dò tên dài trước', () {
    final c = MentionTextEditingController(text: 'Chào @Nguyễn Văn An và @An nhé');
    c.setMentions(['An', 'Nguyễn Văn An'], allowAll: false);
    expect(c.mentionRanges(c.text), [(5, 19), (23, 26)]);
    expect(c.text.substring(5, 19), '@Nguyễn Văn An');
  });

  test('chữ gõ tay chưa chọn thì không tô; "@An" không khớp giữa chữ', () {
    final c = MentionTextEditingController(text: 'Xin @Bình xem và mail@An.vn');
    c.setMentions(['An'], allowAll: false);
    expect(c.mentionRanges(c.text), isEmpty);
  });

  test('@all chỉ tô khi nhóm cho phép', () {
    final c = MentionTextEditingController(text: 'Cả nhà @all nhé');
    c.setMentions(const [], allowAll: false);
    expect(c.mentionRanges(c.text), isEmpty);
    c.setMentions(const [], allowAll: true);
    expect(c.mentionRanges(c.text), [(7, 11)]);
  });

  test('dấu câu sau tên vẫn tô; tên có ký tự đặc biệt được escape', () {
    final c = MentionTextEditingController(text: '@Lê (Kế toán). Xin @Lê (Kế toán), cảm ơn');
    c.setMentions(['Lê (Kế toán)'], allowAll: false);
    expect(c.mentionRanges(c.text).length, 2);
  });

  test('hasMentions/setMentions chỉ báo đổi khi khác', () {
    final c = MentionTextEditingController();
    var notified = 0;
    c.addListener(() => notified++);
    c.setMentions(['An'], allowAll: true);
    c.setMentions(['An'], allowAll: true);
    expect(notified, 1);
    expect(c.hasMentions(['An'], allowAll: true), isTrue);
    expect(c.hasMentions(['An', 'Bình'], allowAll: true), isFalse);
  });

  testWidgets('đoạn được tô chỉ đổi MÀU (không đậm), ghép lại đúng chữ gốc', (tester) async {
    final c = MentionTextEditingController(text: 'Anh @Nguyễn Văn An ơi');
    c.setMentions(['Nguyễn Văn An'], allowAll: false);
    final span = await spanOf(tester, c);
    final parts = span.children!.cast<TextSpan>();
    expect(parts.map((p) => p.text).join(), 'Anh @Nguyễn Văn An ơi');
    final tinted = parts.firstWhere((p) => p.text == '@Nguyễn Văn An');
    expect(tinted.style!.color, kMentionComposerColor);
    expect(tinted.style!.fontWeight, style.fontWeight);
    expect(tinted.style!.fontSize, style.fontSize);
    expect(parts.first.style!.color, Colors.black);
  });

  testWidgets('không có tên nào được chọn thì vẽ mặc định', (tester) async {
    final c = MentionTextEditingController(text: 'Chào @An');
    final span = await spanOf(tester, c);
    expect(span.toPlainText(), 'Chào @An');
  });
}
