import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/chat/presentation/thread/chat_thread_parts.dart';

void main() {
  testWidgets('@tên đầy đủ được tô cả cụm, không chỉ chữ đầu', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ChatMessageBody(text: '@Nguyễn Đăng Khoa xem giúp @all', isMe: false, mentionNames: ['Nguyễn Đăng Khoa']),
        ),
      ),
    );
    final rich = tester.widget<RichText>(find.byType(RichText).first);
    final bold = <String>[];
    rich.text.visitChildren((span) {
      if (span is TextSpan && span.style?.fontWeight == FontWeight.bold && span.text != null) bold.add(span.text!);
      return true;
    });
    expect(bold, ['@Nguyễn Đăng Khoa', '@all']);
  });
}
