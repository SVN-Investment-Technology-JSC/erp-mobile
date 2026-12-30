import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/chat/data/models/chat_models.dart';
import 'package:power_quality_analysis/features/chat/presentation/thread/chat_composer_menu_logic.dart';

ChatMessage msg({List<ChatAttachment> attachments = const [], bool deleted = false, String kind = 'text'}) => ChatMessage.fromJson({
      'id': 'm1',
      'conversationId': 'c1',
      'senderId': 'u1',
      'kind': kind,
      'body': 'x',
      'isDeleted': deleted,
      'createdAt': '2026-12-09T00:00:00Z',
      'updatedAt': '2026-12-09T00:00:00Z',
      'attachments': [for (final a in attachments) {'id': a.id, 'fileName': a.fileName, 'contentType': a.contentType, 'sizeBytes': 1, 'isImage': a.isImage}],
    });

void main() {
  final file = ChatAttachment(id: 'a1', fileName: 'bao-cao.pdf', contentType: 'application/pdf');

  test('menu ba chấm theo chuẩn: Ảnh, video · Tệp · (Vị trí) · Chụp ảnh · Danh thiếp; ảnh chỉ khi kênh có nút ảnh; đang sửa tin thì không hiện gì', () {
    expect(composerMenuActions(hasImageButton: true, editing: false), [
      ChatComposerAction.image,
      ChatComposerAction.file,
      ChatComposerAction.camera,
      ChatComposerAction.contact,
    ]);
    expect(composerMenuActions(hasImageButton: false, editing: false), [ChatComposerAction.file, ChatComposerAction.contact]);
    expect(composerMenuActions(hasImageButton: true, editing: true), isEmpty);
  });

  test('trao đổi dự án / công việc: mục riêng "Tài liệu dự án" đứng cuối, các mục chuẩn giữ nguyên thứ tự; đang sửa tin thì không hiện', () {
    expect(composerMenuActions(hasImageButton: true, editing: false, hasProjectDocuments: true), [
      ChatComposerAction.image,
      ChatComposerAction.file,
      ChatComposerAction.camera,
      ChatComposerAction.contact,
      ChatComposerAction.projectDocument,
    ]);
    expect(composerMenuActions(hasImageButton: true, editing: true, hasProjectDocuments: true), isEmpty);
  });

  test('chia sẻ: tin có tệp có cả chuyển tiếp và chia sẻ ra ngoài; tin chữ chỉ chuyển tiếp; tin thu hồi / hệ thống không', () {
    expect(chatShareRoutes(msg(attachments: [file])), [ChatShareRoute.forwardInApp, ChatShareRoute.shareOut]);
    expect(chatShareRoutes(msg()), [ChatShareRoute.forwardInApp]);
    expect(chatShareRoutes(msg(attachments: [file], deleted: true)), isEmpty);
    expect(chatShareRoutes(msg(kind: 'system')), isEmpty);
    expect(showShareAction(msg(attachments: [file])), isTrue);
    expect(showShareAction(msg()), isFalse);
  });

  test('nhãn tệp: ngắn giữ nguyên, dài cắt giữa nhưng giữ đuôi, rỗng có nhãn mặc định', () {
    expect(shareFileLabel('a.pdf'), 'a.pdf');
    final long = shareFileLabel('${'x' * 80}.docx');
    expect(long.length <= 34, isTrue);
    expect(long.endsWith('.docx'), isTrue);
    expect(shareFileLabel('  '), 'Tệp đính kèm');
  });
}
