import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gal/gal.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:power_quality_analysis/shared/widgets/in_app_file_viewer_screen.dart';

Future<Uint8List?> _fetch(String url) async => Uint8List.fromList(List<int>.generate(32, (i) => i));

void main() {
  late BuildContext ctx;
  Future<void> host(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (c) {
      ctx = c;
      return const SizedBox();
    }))));
  }

  testWidgets('video lưu vào thư viện (album SVN ERP), ảnh dùng putImage; không đụng hộp Lưu vào...', (tester) async {
    await host(tester);
    final calls = <String>[];
    await tester.runAsync(() async {
      final video = await InAppFileViewerScreen.saveToDevice(
        ctx,
        fileName: 'ghi hình họp.mp4',
        url: 'x',
        fetchBytes: _fetch,
        putVideo: (path, {album}) async => calls.add('video:$album:${path.split('/').last}'),
        putImage: (path, {album}) async => calls.add('image'),
        saveFile: ({required fileName, required bytes}) async => fail('video không qua hộp Lưu vào'),
      );
      expect(video, isTrue);
    });
    await tester.pump();
    expect(calls, ['video:SVN ERP:ghi hình họp.mp4']);
    expect(find.text('Đã lưu video vào thư viện'), findsOneWidget);

    ScaffoldMessenger.of(ctx).clearSnackBars();
    await tester.pump();
    await tester.runAsync(() async {
      await InAppFileViewerScreen.saveToDevice(
        ctx,
        fileName: 'anh',
        url: 'x',
        kind: InAppFileKind.image,
        fetchBytes: _fetch,
        putVideo: (path, {album}) async => calls.add('video'),
        putImage: (path, {album}) async => calls.add('image:${path.split('/').last}'),
      );
    });
    expect(calls.last, 'image:anh.jpg', reason: 'thiếu đuôi thì thêm .jpg');
  });

  testWidgets('tệp PDF/Word/Excel đi qua hộp Lưu vào...: đóng hộp thì không báo gì, lưu xong báo tên tệp', (tester) async {
    await host(tester);
    final saved = <String>[];
    await tester.runAsync(() async {
      final cancelled = await InAppFileViewerScreen.saveToDevice(
        ctx,
        fileName: 'bao-cao.pdf',
        url: 'x',
        fetchBytes: _fetch,
        saveFile: ({required fileName, required bytes}) async => null,
      );
      expect(cancelled, isFalse);
    });
    await tester.pump();
    expect(find.textContaining('Đã lưu'), findsNothing);
    expect(find.textContaining('Không'), findsNothing);

    await tester.runAsync(() async {
      final ok = await InAppFileViewerScreen.saveToDevice(
        ctx,
        fileName: 'a/b:bao-cao.xlsx',
        url: 'x',
        fetchBytes: _fetch,
        saveFile: ({required fileName, required bytes}) async {
          saved.add('$fileName:${bytes.length}');
          return Uri.parse('content://downloads/1');
        },
      );
      expect(ok, isTrue);
    });
    await tester.pump();
    expect(saved, ['a_b_bao-cao.xlsx:32']);
    expect(find.text('Đã lưu tệp: a_b_bao-cao.xlsx'), findsOneWidget);
  });

  testWidgets('bản ghi .webm (video/âm thanh WebM) không vào thư viện ảnh mà qua hộp Lưu vào...', (tester) async {
    await host(tester);
    final saved = <String>[];
    await tester.runAsync(() async {
      final ok = await InAppFileViewerScreen.saveToDevice(
        ctx,
        fileName: 'ghi-am-hop-giao-ban.webm',
        url: 'x',
        fetchBytes: _fetch,
        putVideo: (path, {album}) async => fail('webm không vào thư viện'),
        saveFile: ({required fileName, required bytes}) async {
          saved.add(fileName);
          return Uri.parse('content://downloads/2');
        },
      );
      expect(ok, isTrue);
    });
    expect(saved, ['ghi-am-hop-giao-ban.webm']);
  });

  testWidgets('lỗi: thiếu quyền Ảnh chỉ cách cấp; không tải được dữ liệu; lỗi bất ngờ gợi ý Chia sẻ', (tester) async {
    await host(tester);
    await tester.runAsync(() async {
      await InAppFileViewerScreen.saveToDevice(
        ctx,
        fileName: 'v.mp4',
        url: 'x',
        fetchBytes: _fetch,
        putVideo: (path, {album}) async =>
            throw GalException(type: GalExceptionType.permissionDenied, platformException: PlatformException(code: 'd'), stackTrace: StackTrace.empty),
      );
    });
    await tester.pump();
    expect(find.textContaining('Cài đặt của điện thoại'), findsOneWidget);

    ScaffoldMessenger.of(ctx).clearSnackBars();
    await tester.pump();
    await tester.runAsync(() async {
      final ok = await InAppFileViewerScreen.saveToDevice(ctx, fileName: 'a.pdf', url: 'x', fetchBytes: (_) async => null);
      expect(ok, isFalse);
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Không thể tải dữ liệu tệp.'), findsOneWidget);
  });
}
