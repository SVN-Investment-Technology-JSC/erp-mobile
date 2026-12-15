import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/chat/presentation/thread/chat_thread_parts.dart';
import 'package:power_quality_analysis/features/shared_docs/data/nas_link_service.dart';
import 'package:power_quality_analysis/features/shared_docs/domain/shared_nas_link.dart';
import 'package:power_quality_analysis/features/shared_docs/presentation/nas_link_card.dart';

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

  group('liên kết Kho NAS trong tin', () {
    const link = 'https://erp.svndts.com/modules/shared/nas?share=SAVINA&path=01.%20H%E1%BB%A2P%20%C4%90%E1%BB%92NG%202025/H%C4%90%2001.pdf';

    setUp(() {
      NasLinkService.instance.resetCache();
      NasLinkService.instance.originOf = () => 'https://erp.svndts.com';
    });

    Future<void> pump(WidgetTester tester, String text) => tester.pumpWidget(MaterialApp(home: Scaffold(body: ChatMessageBody(text: text, isMe: false))));

    testWidgets('hiện thẻ: tên tệp, đường dẫn rút gọn; chữ quanh liên kết và dấu câu cuối giữ nguyên', (tester) async {
      NasLinkService.instance.fetcher = (share, path) async {
        expect(share, 'SAVINA');
        expect(path, '01. HỢP ĐỒNG 2025/HĐ 01.pdf');
        return const NasLinkPreview(status: 'ok', shareLabel: 'SAVINA', name: 'HĐ 01.pdf', folderPath: '01. HỢP ĐỒNG 2025', path: '01. HỢP ĐỒNG 2025/HĐ 01.pdf');
      };
      await pump(tester, 'Anh xem file này nhé: $link.');
      await tester.pumpAndSettle();
      expect(find.byType(NasLinkCard), findsOneWidget);
      expect(find.text('HĐ 01.pdf'), findsOneWidget);
      expect(find.text('SAVINA › 01. HỢP ĐỒNG 2025'), findsOneWidget);
      // Không còn URL thô trong tin.
      expect(find.textContaining('modules/shared/nas'), findsNothing);
    });

    testWidgets('người xem không có quyền: chỉ báo không có quyền xem, không lộ tên', (tester) async {
      NasLinkService.instance.fetcher = (share, path) async => const NasLinkPreview(status: 'no_access', message: 'Bạn không có quyền xem mục này.');
      await pump(tester, link);
      await tester.pumpAndSettle();
      expect(find.text('Liên kết Kho NAS (không có quyền xem)'), findsOneWidget);
      expect(find.textContaining('HĐ 01'), findsNothing);
      expect(find.textContaining('HỢP ĐỒNG'), findsNothing);
    });

    testWidgets('không còn ở vị trí cũ: báo trên thẻ', (tester) async {
      NasLinkService.instance.fetcher = (share, path) async => const NasLinkPreview(status: 'missing', message: 'Tệp hoặc thư mục này không còn ở vị trí cũ.', nearestFolder: '');
      await pump(tester, link);
      await tester.pumpAndSettle();
      expect(find.text('Không còn ở vị trí cũ'), findsOneWidget);
    });

    testWidgets('liên kết ERP khác hoặc không phải Kho NAS là liên kết thường, không gọi máy chủ', (tester) async {
      var called = false;
      NasLinkService.instance.fetcher = (share, path) async {
        called = true;
        return const NasLinkPreview(status: 'ok');
      };
      await pump(tester, 'https://khac.example.com/modules/shared/nas?share=SAVINA https://example.com/a');
      await tester.pumpAndSettle();
      expect(find.byType(NasLinkCard), findsNothing);
      expect(called, isFalse);
    });
  });
}
