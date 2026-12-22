import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/chat/data/models/chat_models.dart';
import 'package:power_quality_analysis/features/chat/data/services/chat_draft_logic.dart';
import 'package:power_quality_analysis/features/chat/domain/chat_reply_logic.dart';
import 'package:power_quality_analysis/features/chat/presentation/thread/chat_thread_parts.dart';
import 'package:power_quality_analysis/features/chat/presentation/widgets/components/chat_image_gallery_screen.dart';
import 'package:power_quality_analysis/features/chat/presentation/widgets/components/chat_image_gallery_source.dart';
import 'package:power_quality_analysis/features/connect/data/api/connect_parsers.dart';
import 'package:power_quality_analysis/features/connect/data/connect_chat_mapper.dart';
import 'package:power_quality_analysis/features/connect/data/mock/mock_connect_backend.dart' show mockConnectReplyRef;
import 'package:power_quality_analysis/features/connect/domain/connect_models.dart';

/// Trả lời đúng một ảnh trong album (như Zalo): đọc hợp đồng API mới (tương thích bản cũ), nhãn "Ảnh 3/6", trích dẫn không bao giờ
/// trống, nút "Trả lời" ở màn xem ảnh trả lời đúng ảnh đang xem.

ChatAttachment _img(String id) => ChatAttachment(id: id, fileName: '$id.jpg', contentType: 'image/jpeg', sizeBytes: 10, isImage: true);
ChatAttachment _pdf(String id) => ChatAttachment(id: id, fileName: '$id.pdf', contentType: 'application/pdf', sizeBytes: 10);

ChatMessage _msg(String id, {String body = '', List<ChatAttachment> attachments = const [], bool deleted = false}) => ChatMessage(
  id: id,
  conversationId: 'c',
  senderId: 'u2',
  body: body,
  attachments: attachments,
  isDeleted: deleted,
  createdAt: '2026-12-22T08:00:00Z',
  updatedAt: '2026-12-22T08:00:00Z',
);

void main() {
  group('đọc trích dẫn từ máy chủ', () {
    test('máy chủ mới: chữ thật, ảnh được trả lời, vị trí trong album', () {
      final m = ChatMessage.fromJson({
        'id': 'r1',
        'senderId': 'me',
        'body': 'cái này',
        'createdAt': '',
        'updatedAt': '',
        'replyTo': {
          'id': 'm1',
          'senderId': 'u2',
          'excerpt': '[Ảnh 3/6]',
          'isDeleted': false,
          'hasAttachments': true,
          'text': '',
          'attachment': {'id': 'a3', 'isImage': true, 'fileName': 'a3.jpg', 'contentType': 'image/jpeg'},
          'attachmentIndex': 2,
          'attachmentCount': 6,
        },
      });
      final reply = m.replyTo!;
      expect((reply.text, reply.attachment?.id, reply.attachment?.isImage, reply.attachmentIndex, reply.attachmentCount), ('', 'a3', true, 2, 6));
      expect(chatReplySnippet(reply), 'Ảnh 3/6');
    });

    test('máy chủ cũ (không có các trường mới) vẫn đọc được; attachment hỏng thì bỏ qua', () {
      final old = ChatReplyPreview.fromJson({'id': 'm1', 'senderId': 'u2', 'excerpt': 'Chào', 'isDeleted': false, 'hasAttachments': false});
      expect((old.text, old.attachment, old.attachmentIndex, old.attachmentCount), (null, null, null, null));
      expect(chatReplySnippet(old), 'Chào');
      final broken = ChatReplyPreview.fromJson({'id': 'm1', 'senderId': 'u2', 'excerpt': '', 'attachment': {'fileName': 'x'}});
      expect(broken.attachment, isNull);
    });

    test('kênh khách: parser đọc ảnh được trả lời, mapper chuyển sang khung chat dùng chung', () {
      final m = parseMessage({
        'id': 'r1',
        'conversationId': 'c1',
        'senderId': 'acc-1',
        'body': 'cái này',
        'createdAt': '2026-12-22T08:00:00Z',
        'replyTo': {
          'id': 'm1',
          'senderId': 's1',
          'excerpt': '[Ảnh 2/4]',
          'isDeleted': false,
          'hasAttachments': true,
          'text': '',
          'attachment': {'id': 'a2', 'isImage': true, 'fileName': 'a2.png', 'contentType': 'image/png'},
          'attachmentIndex': 1,
          'attachmentCount': 4,
        },
      });
      expect((m.replyTo!.attachment!.id, m.replyTo!.attachmentIndex, m.replyTo!.attachmentCount, m.replyTo!.text), ('a2', 1, 4, ''));
      final chat = connectMessageToChat(m).replyTo!;
      expect((chat.attachment!.id, chat.attachment!.isImage, chat.attachment!.fileName), ('a2', true, 'a2.png'));
      expect(chatReplySnippet(chat), 'Ảnh 2/4');

      final old = parseMessage({
        'id': 'r2',
        'body': 'x',
        'replyTo': {'id': 'm1', 'senderId': 's1', 'excerpt': '', 'hasAttachments': true},
      });
      expect((old.replyTo!.attachment, old.replyTo!.text), (null, null));
    });

    test('máy chủ giả của kênh khách dựng trích dẫn như máy chủ thật', () {
      final album = ConnectMessage(
        id: 'm1',
        conversationId: 'c',
        senderId: 's1',
        body: '',
        createdAt: DateTime.utc(2026, 12, 22),
        attachments: const [
          ConnectAttachment(id: 'f1', fileName: 'bao-gia.pdf', contentType: 'application/pdf'),
          ConnectAttachment(id: 'a1', fileName: 'a1.jpg', contentType: 'image/jpeg', isImage: true),
          ConnectAttachment(id: 'a2', fileName: 'a2.jpg', contentType: 'image/jpeg', isImage: true),
        ],
      );
      final chosen = mockConnectReplyRef(album, 'a2');
      expect((chosen.attachment!.id, chosen.attachmentIndex, chosen.attachmentCount, chosen.excerpt), ('a2', 1, 2, '[Ảnh 2/2]'));
      final whole = mockConnectReplyRef(album, null);
      expect((whole.attachment!.id, whole.attachmentIndex), ('a1', 0));
      expect(mockConnectReplyRef(album, 'f1').excerpt, '[Tệp] bao-gia.pdf');
    });
  });

  group('dựng trích dẫn từ tin trong máy (khung "Đang trả lời")', () {
    final album = _msg('m1', attachments: [_pdf('f1'), _img('a1'), _img('a2'), _img('a3')]);

    test('chọn ảnh: đúng ảnh, vị trí trong các ẢNH (không tính tệp)', () {
      final p = chatReplyPreviewOfMessage(album, attachmentId: 'A2');
      expect((p.attachment!.id, p.attachmentIndex, p.attachmentCount), ('a2', 1, 3));
      expect(chatReplySnippet(p), 'Ảnh 2/3');
    });

    test('cả tin: ảnh đầu (dù tệp gửi trước); tin chỉ có tệp: tệp đầu, nhãn là tên tệp', () {
      expect(chatReplyPreviewOfMessage(album).attachment!.id, 'a1');
      final files = chatReplyPreviewOfMessage(_msg('m2', body: 'Báo giá\n tháng 12', attachments: [_pdf('f1'), _pdf('f2')]));
      expect(files.attachment!.id, 'f1');
      expect(chatReplySnippet(files), 'f1.pdf · Báo giá tháng 12');
    });

    test('ảnh một mình: "Ảnh"; ảnh đã chọn không còn: không trích ảnh, vẫn không trống', () {
      expect(chatReplySnippet(chatReplyPreviewOfMessage(_msg('m3', attachments: [_img('x')]))), 'Ảnh');
      final gone = chatReplyPreviewOfMessage(album, attachmentId: 'khong-co');
      expect(gone.attachment, isNull);
      expect(chatReplySnippet(gone), 'Tệp đính kèm');
    });

    test('tin chỉ có chữ, tin đã thu hồi', () {
      expect(chatReplySnippet(chatReplyPreviewOfMessage(_msg('m4', body: 'Xin chào'))), 'Xin chào');
      final deleted = chatReplyPreviewOfMessage(_msg('m5', attachments: [_img('a')], deleted: true));
      expect((deleted.isDeleted, deleted.attachment), (true, null));
      expect(chatReplySnippet(deleted), 'Tin nhắn đã được thu hồi');
    });

    test('bù cho máy chủ cũ: excerpt rỗng → ảnh đầu của tin gốc đang có; máy chủ mới thì giữ nguyên', () {
      final old = ChatReplyPreview(id: 'm1', senderId: 'u2', excerpt: '', hasAttachments: true);
      final resolved = chatReplyPreviewResolved(old, album);
      expect((resolved.attachment!.id, resolved.attachmentIndex, resolved.attachmentCount), ('a1', 0, 3));
      expect(chatReplySnippet(resolved), 'Ảnh 1/3');
      expect(chatReplySnippet(chatReplyPreviewResolved(old, null)), 'Tệp đính kèm');
      final fresh = ChatReplyPreview(id: 'm1', senderId: 'u2', excerpt: '[Tệp đính kèm]', hasAttachments: true, text: '');
      expect(identical(chatReplyPreviewResolved(fresh, album), fresh), isTrue);
    });

    test('nhãn: ảnh trong album, ảnh lẻ, tệp, không có tệp', () {
      const a = ChatReplyAttachment(id: 'a', isImage: true);
      expect(chatReplyAttachmentLabel(a, index: 2, count: 6), 'Ảnh 3/6');
      expect(chatReplyAttachmentLabel(a, index: 0, count: 1), 'Ảnh');
      expect(chatReplyAttachmentLabel(const ChatReplyAttachment(id: 'f', fileName: 'hop-dong.docx')), 'hop-dong.docx');
      expect(chatReplyAttachmentLabel(null), '');
    });
  });

  test('nháp lưu cả ảnh đang trả lời; nháp cũ (không có) vẫn đọc được', () {
    final draft = ChatDraft(text: 'dạ', replyToId: 'm1', replyAttachmentId: 'a2', updatedAt: 1);
    final back = ChatDraft.fromJson(draft.toJson())!;
    expect((back.replyToId, back.replyAttachmentId), ('m1', 'a2'));
    final legacy = ChatDraft.fromJson({'t': 'dạ', 'r': 'm1', 'at': 1})!;
    expect((legacy.replyToId, legacy.replyAttachmentId), ('m1', null));
  });

  group('giao diện', () {
    testWidgets('trích dẫn tệp: biểu tượng + tên tệp; tin gốc thu hồi: không có ảnh', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                ChatQuotedReplyBox(
                  reply: ChatReplyPreview(
                    id: 'm1',
                    senderId: 'u2',
                    excerpt: '[Tệp] bao-gia.pdf',
                    hasAttachments: true,
                    text: '',
                    attachment: const ChatReplyAttachment(id: 'f1', fileName: 'bao-gia.pdf', contentType: 'application/pdf'),
                    attachmentIndex: 0,
                    attachmentCount: 1,
                  ),
                  isMe: false,
                  people: const [],
                  onTap: null,
                  urlLoader: (_) async => null,
                ),
                ChatQuotedReplyBox(
                  reply: ChatReplyPreview(id: 'm2', senderId: 'u2', excerpt: '', isDeleted: true, text: ''),
                  isMe: true,
                  people: const [],
                  onTap: null,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.byKey(const Key('replyThumb-f1')), findsOneWidget);
      expect(find.text('bao-gia.pdf'), findsOneWidget);
      expect(find.text('[Tệp] bao-gia.pdf'), findsNothing);
      expect(find.text('Tin nhắn đã được thu hồi'), findsOneWidget);
    });

    testWidgets('màn xem ảnh: "Trả lời" trả lời đúng ảnh đang xem (không phải cả tin)', (tester) async {
      final gallery = ChatLoadedGallery(
        images: [for (var i = 1; i <= 3; i++) ChatGalleryImage(key: 'm1:$i', attachment: _img('a$i'), messageId: 'm1')],
        keepOrder: true,
      );
      ChatAttachment? replied;
      var wholeMessage = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => ChatImageGalleryScreen(
                      source: gallery,
                      fixedOrder: true,
                      initialId: 'a2',
                      actionsMessageId: 'm1',
                      urlLoader: (a) async => null,
                      onReply: () => wholeMessage++,
                      onReplyImage: (a) => replied = a,
                    ),
                  ),
                ),
                child: const Text('mở'),
              ),
            ),
          ),
        ),
      );
      // Màn xem ảnh có vòng chờ ảnh (quay mãi) nên không dùng pumpAndSettle.
      Future<void> settle() async {
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 60));
        }
      }

      await tester.tap(find.text('mở'));
      await settle();
      await tester.tap(find.byKey(const Key('galleryReply')));
      await settle();
      expect(replied?.id, 'a2');
      expect(wholeMessage, 0);
      expect(find.byType(ChatImageGalleryScreen), findsNothing);
    });
  });
}
