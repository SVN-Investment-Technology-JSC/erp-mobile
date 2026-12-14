import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_test/flutter_test.dart';
import 'package:gal/gal.dart';
import 'package:power_quality_analysis/features/chat/data/models/chat_models.dart';
import 'package:power_quality_analysis/features/chat/presentation/widgets/components/chat_attachment_widgets.dart';

GalException _gal(GalExceptionType type) => GalException(type: type, platformException: PlatformException(code: type.name), stackTrace: StackTrace.empty);

void main() {
  test('tên tệp ảnh lưu vào thư viện luôn có đuôi ảnh hợp lệ và không chứa ký tự cấm', () {
    expect(chatImageSaveName('IMG_001.JPG'), 'IMG_001.JPG');
    expect(chatImageSaveName('ảnh chụp.png'), 'ảnh chụp.png');
    expect(chatImageSaveName('bao-cao'), 'bao-cao.jpg');
    expect(chatImageSaveName('a/b:c?.webp'), 'a_b_c_.webp');
    expect(chatImageSaveName('  '), startsWith('anh_'));
    expect(chatImageSaveName('  '), endsWith('.jpg'));
  });

  test('lý do lỗi lưu ảnh bằng tiếng Việt, chỉ cách xử lý khi thiếu quyền', () {
    expect(chatImageSaveError(_gal(GalExceptionType.permissionDenied)), contains('Cài đặt'));
    expect(chatImageSaveError(_gal(GalExceptionType.notEnoughSpace)), contains('dung lượng'));
    expect(chatImageSaveError(_gal(GalExceptionType.notSupportedFormat)), contains('Chia sẻ'));
    expect(chatImageSaveError(_gal(GalExceptionType.unexpected)), contains('Không lưu được'));
  });


  testWidgets('bấm Tải xuống: lưu ảnh vào thư viện (album SVN ERP) đúng tên rồi báo đã lưu; lỗi quyền thì báo cách xử lý', (tester) async {
    const url = 'https://erp.example/a.jpg';
    Future<Uint8List?> fetch(String u) async => Uint8List.fromList(List<int>.generate(64, (i) => i));
    final att = ChatAttachment(id: 'att-1', fileName: 'ảnh họp.jpg', contentType: 'image/jpeg', sizeBytes: 64, isImage: true);

    late BuildContext captured;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (context) {
      captured = context;
      return const SizedBox();
    }))));

    final saved = <String>[];
    await tester.runAsync(() async {
      final ok = await saveChatImageToGallery(
        captured,
        att,
        prefetchedUrl: url,
        urlLoader: (_) async => url,
        fetchBytes: fetch,
        putImage: (path, {album}) async {
          expect(album, 'SVN ERP');
          saved.add(path);
          expect(File(path).existsSync(), isTrue, reason: 'tệp tạm tồn tại lúc lưu');
        },
      );
      expect(ok, isTrue);
    });
    await tester.pump();
    expect(find.text('Đã lưu ảnh vào thư viện'), findsOneWidget);
    expect(saved.single, endsWith('ảnh họp.jpg'));
    expect(File(saved.single).existsSync(), isFalse, reason: 'xoá tệp tạm sau khi lưu');

    ScaffoldMessenger.of(captured).clearSnackBars();
    await tester.pump();
    await tester.runAsync(() async {
      final ok = await saveChatImageToGallery(
        captured,
        att,
        urlLoader: (_) async => url,
        fetchBytes: fetch,
        putImage: (path, {album}) async => throw _gal(GalExceptionType.permissionDenied),
      );
      expect(ok, isFalse);
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('Cài đặt của điện thoại'), findsOneWidget);
  });
}

