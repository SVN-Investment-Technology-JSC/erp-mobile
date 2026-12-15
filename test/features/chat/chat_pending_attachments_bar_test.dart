import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/chat/data/models/chat_models.dart';
import 'package:power_quality_analysis/features/chat/presentation/widgets/components/chat_composer_extras.dart';

void main() {
  test('chatPendingFileSize rút gọn dung lượng', () {
    expect(chatPendingFileSize(512), '512 B');
    expect(chatPendingFileSize(4 * 1024), '4,0 KB');
    expect(chatPendingFileSize(35 * 1024), '35 KB');
    expect(chatPendingFileSize((1.5 * 1024 * 1024).round()), '1,5 MB');
  });

  testWidgets('tệp chờ gửi: tên dài cắt gọn, hiện dung lượng, nút bỏ tệp đủ lớn và bấm được', (tester) async {
    final removed = <String>[];
    final att = ChatAttachment(id: 'a1', fileName: 'anh-dan-20261215-171287-rat-dai-rat-dai-rat-dai.png', contentType: 'image/png', sizeBytes: 35 * 1024, isImage: true);
    await tester.binding.setSurfaceSize(const Size(360, 640));
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: ChatPendingAttachmentsBar(attachments: [att], isUploading: false, onRemove: removed.add)),
    ));
    expect(find.text('35 KB'), findsOneWidget);
    final button = find.byKey(const ValueKey('pendingRemove-a1'));
    final size = tester.getSize(button);
    expect(size.width, greaterThanOrEqualTo(32));
    expect(size.height, greaterThanOrEqualTo(32));
    final chip = tester.getRect(find.byType(Container).at(1));
    expect(tester.takeException(), isNull);
    expect(chip.width, lessThanOrEqualTo(240 + 8 + 0.5));
    await tester.tap(button);
    expect(removed, ['a1']);
    await tester.binding.setSurfaceSize(null);
  });
}
