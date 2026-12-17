import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/chat/data/models/chat_models.dart';
import 'package:power_quality_analysis/features/chat/presentation/thread/chat_composer_menu_logic.dart';
import 'package:power_quality_analysis/features/chat/presentation/thread/chat_thread_parts.dart';
import 'package:power_quality_analysis/features/chat/presentation/widgets/components/chat_attachment_widgets.dart';
import 'package:power_quality_analysis/shared/widgets/in_app_file_viewer_screen.dart';

ChatAttachment _att(String id, String name, {bool image = false}) =>
    ChatAttachment(id: id, fileName: name, contentType: image ? 'image/jpeg' : 'application/pdf', sizeBytes: 10, isImage: image);

ChatMessage _msg({List<ChatAttachment> attachments = const [], bool deleted = false, String kind = 'text'}) => ChatMessage(
  id: 'm',
  conversationId: 'c',
  senderId: 'u',
  kind: kind,
  body: 'x',
  attachments: attachments,
  isDeleted: deleted,
  createdAt: '2026-12-15T08:00:00Z',
  updatedAt: '2026-12-15T08:00:00Z',
);

void main() {
  test('nhãn mục Tải xuống: một tệp / nhiều tệp; ẩn khi không có tệp, đã thu hồi hoặc tin hệ thống', () {
    expect(chatDownloadActionLabel(_msg()), isNull);
    expect(chatDownloadActionLabel(_msg(attachments: [_att('1', 'a.pdf')])), 'Tải xuống');
    expect(chatDownloadActionLabel(_msg(attachments: [_att('1', 'a.jpg', image: true), _att('2', 'b.jpg', image: true), _att('3', 'c.pdf')])), 'Tải xuống tất cả (3 tệp)');
    expect(chatDownloadActionLabel(_msg(attachments: [_att('1', 'a.pdf')], deleted: true)), isNull);
    expect(chatDownloadActionLabel(_msg(attachments: [_att('1', 'a.pdf')], kind: 'system')), isNull);
  });

  Future<void> openSheet(WidgetTester tester, ChatMessage msg, {void Function(List<ChatAttachment>)? onDownload}) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (ctx) => TextButton(
              onPressed: () => showChatMessageActionSheet(
                ctx,
                msg: msg,
                isMe: false,
                myUserId: 'me',
                people: const [],
                canEdit: false,
                isPinned: false,
                hasMessageReminder: false,
                tombstoneOnRecall: true,
                onReact: (_) {},
                onReply: () {},
                onCopy: () {},
                onTogglePin: () {},
                onForward: () {},
                onShareOut: (_) {},
                onRemind: () {},
                onEdit: () {},
                onRecall: () {},
                onDownload: onDownload,
              ),
              child: const Text('mở'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('mở'));
    await tester.pumpAndSettle();
  }

  testWidgets('menu giữ-lâu tin có tệp: có "Tải xuống", bấm thì đưa đúng danh sách tệp của tin', (tester) async {
    final files = [_att('1', 'a.pdf')];
    List<ChatAttachment>? got;
    await openSheet(tester, _msg(attachments: files), onDownload: (list) => got = list);
    expect(find.text('Tải xuống'), findsOneWidget);
    await tester.tap(find.text('Tải xuống'));
    await tester.pumpAndSettle();
    expect(got, files);
  });

  testWidgets('tin nhiều tệp: "Tải xuống tất cả (2 tệp)"; tin không có tệp hoặc không có hàm tải thì không có mục', (tester) async {
    await openSheet(tester, _msg(attachments: [_att('1', 'a.pdf'), _att('2', 'b.pdf')]), onDownload: (_) {});
    expect(find.text('Tải xuống tất cả (2 tệp)'), findsOneWidget);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    await openSheet(tester, _msg(), onDownload: (_) {});
    expect(find.textContaining('Tải xuống'), findsNothing);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    await openSheet(tester, _msg(attachments: [_att('1', 'a.pdf')]));
    expect(find.textContaining('Tải xuống'), findsNothing);
  });

  testWidgets('tải tất cả: lần lượt từng tệp bằng URL tải về, lưu đúng tên và loại; một tệp lỗi URL không chặn tệp sau; báo kết quả', (tester) async {
    late BuildContext captured;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (context) {
      captured = context;
      return const SizedBox();
    }))));
    final order = <String>[];
    final saved = <String>[];
    var result = -1;
    final files = [_att('1', 'a.jpg', image: true), _att('2', 'hong.pdf'), _att('3', 'c.pdf')];
    await tester.runAsync(() async {
      result = await downloadChatAttachmentsToDevice(
        captured,
        files,
        downloadUrlLoader: (a) async {
          order.add(a.id);
          return a.id == '2' ? null : 'https://kho/${a.id}?download=1';
        },
        save: (context, {required fileName, required url, required kind}) async {
          saved.add('$fileName|$url|${kind.name}');
          return true;
        },
      );
    });
    await tester.pump();
    expect(order, ['1', '2', '3']);
    expect(saved, ['a.jpg|https://kho/1?download=1|${InAppFileKind.image.name}', 'c.pdf|https://kho/3?download=1|${InAppFileKind.pdf.name}']);
    expect(result, 2);
    expect(find.text('Đã lưu 2/3 tệp'), findsOneWidget);
  });

  testWidgets('một tệp mà xin URL lỗi mạng: báo lỗi tiếng Việt kèm tên tệp, không lưu gì', (tester) async {
    late BuildContext captured;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (context) {
      captured = context;
      return const SizedBox();
    }))));
    var called = false;
    await tester.runAsync(() async {
      final n = await downloadChatAttachmentsToDevice(
        captured,
        [_att('1', 'bao-gia.pdf')],
        downloadUrlLoader: (_) async => throw Exception('network'),
        save: (context, {required fileName, required url, required kind}) async {
          called = true;
          return true;
        },
      );
      expect(n, 0);
    });
    await tester.pump();
    expect(called, isFalse);
    expect(find.textContaining('Không tải được "bao-gia.pdf"'), findsOneWidget);
  });
}
