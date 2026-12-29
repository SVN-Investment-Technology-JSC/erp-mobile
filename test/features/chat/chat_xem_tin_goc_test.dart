import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/chat/data/models/chat_models.dart';
import 'package:power_quality_analysis/features/chat/presentation/screens/chat_shared_media_screen.dart';
import 'package:power_quality_analysis/features/chat/presentation/thread/chat_thread_control.dart';
import 'package:power_quality_analysis/features/chat/presentation/widgets/components/chat_image_gallery_screen.dart';
import 'package:power_quality_analysis/features/chat/presentation/widgets/components/chat_image_gallery_source.dart';

const _m1 = '00000000-0000-4000-8000-000000000001';
const _m2 = '00000000-0000-4000-8000-000000000002';

ChatAttachment _att(String id, {bool image = true}) =>
    ChatAttachment(id: id, fileName: image ? '$id.png' : '$id.pdf', contentType: image ? 'image/png' : 'application/pdf', sizeBytes: 10, isImage: image);

ChatGalleryImage _img(String messageId, String id, String at) => ChatGalleryImage(key: '$messageId:0', attachment: _att(id), messageId: messageId, senderId: 'u1', createdAt: at);

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 60));
  }
}

/// "Xem tin nhắn gốc" từ màn xem ảnh / tệp / kho Ảnh-Tệp-Liên kết (29/12, chat nội bộ + chat với khách): nút trên thanh đầu, nhấn giữ; ẩn với tin
/// đã thu hồi / tự xoá.
void main() {
  group('màn xem ảnh', () {
    Future<List<String>> open(WidgetTester tester, {double width = 400, double scale = 1.0, bool Function(String)? available}) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 760);
      addTearDown(tester.view.reset);
      final jumped = <String>[];
      await tester.pumpWidget(MaterialApp(
        builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)), child: child!),
        home: Builder(
          builder: (ctx) => Scaffold(
            body: TextButton(
              key: const Key('go'),
              onPressed: () => showChatImageGallery(
                ctx,
                source: ChatLoadedGallery(images: [_img(_m1, 'a', '2026-12-15T08:00:00Z'), _img(_m2, 'b', '2026-12-15T09:00:00Z')], nameOf: (_) => 'Lan'),
                initialId: 'b',
                urlLoader: (a) async => 'https://kho.test/${a.id}',
                onReply: () {},
                onForward: () {},
                actionsMessageId: _m2,
                onOpenOriginal: (id) async => jumped.add(id),
                originalAvailable: available,
              ),
              child: const Text('go'),
            ),
          ),
        ),
      ));
      await tester.tap(find.byKey(const Key('go')));
      await _settle(tester);
      return jumped;
    }

    for (final width in [320.0, 480.0]) {
      testWidgets('nút "Xem tin nhắn gốc" trên thanh đầu: đóng màn xem, nhảy tới tin của ảnh đang xem (rộng $width, chữ x1.6)', (tester) async {
        final jumped = await open(tester, width: width, scale: 1.6);
        expect(find.byKey(const Key('galleryOriginal')), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.tap(find.byKey(const Key('galleryOriginal')));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        await tester.pump();
        expect(jumped, [_m2]);
        expect(find.byType(ChatImageGalleryScreen), findsNothing);
      });
    }

    testWidgets('nhấn giữ ảnh → "Xem tin nhắn gốc"; lướt sang ảnh khác thì nhảy tới tin của ảnh đó', (tester) async {
      final jumped = await open(tester);
      await tester.tap(find.byKey(const Key('galleryPrevious')));
      await _settle(tester);
      await tester.longPress(find.byKey(const ValueKey('galleryPress-a')));
      await _settle(tester);
      await tester.tap(find.byKey(const Key('galleryOriginalMenu')));
      await _settle(tester);
      expect(jumped, [_m1]);
    });

    testWidgets('tin đã thu hồi / tự xoá: không có "Xem tin nhắn gốc"', (tester) async {
      await open(tester, available: (id) => id != _m2);
      expect(find.byKey(const Key('galleryOriginal')), findsNothing);
      await tester.longPress(find.byKey(const ValueKey('galleryPress-b')));
      await _settle(tester);
      expect(find.byKey(const Key('galleryOriginalMenu')), findsNothing);
    });
  });

  group('kho Ảnh/Video - Tệp - Liên kết', () {
    ChatSharedPage page(String kind) => ChatSharedPage(
      items: [
        if (kind == 'media') ChatSharedItem(kind: 'media', key: '$_m1:0', messageId: _m1, senderId: 'u1', createdAt: '2026-12-15T08:00:00Z', attachment: _att('a')),
        if (kind == 'file') ChatSharedItem(kind: 'file', key: '$_m2:0', messageId: _m2, senderId: 'u1', createdAt: '2026-12-15T09:00:00Z', attachment: _att('f', image: false)),
        if (kind == 'link') ChatSharedItem(kind: 'link', key: '$_m2:l', messageId: _m2, senderId: 'u1', createdAt: '2026-12-15T09:00:00Z', url: 'https://svndts.com'),
      ],
      hasMore: false,
    );

    Future<void> pump(WidgetTester tester, {required int tab}) async {
      await tester.pumpWidget(MaterialApp(
        home: ChatSharedMediaScreen(
          key: UniqueKey(),
          conversationId: 'conv-x',
          initialTab: tab,
          backwardOnly: true,
          pageLoader: (kind, {before, after, required limit}) async => page(kind),
          urlLoader: (a) async => 'https://kho.test/${a.id}',
          nameOf: (_) => 'Lan',
        ),
      ));
      await _settle(tester);
    }

    testWidgets('khung chat của hội thoại đang mở: nhấn giữ ảnh / tệp / liên kết → "Xem tin nhắn gốc" nhảy tới tin', (tester) async {
      final jumped = <String>[];
      final off = ChatThreadControl.register(
        'CONV-X',
        ChatThreadControl(pins: () => const [], jumpTo: (id) async => jumped.add(id), unpin: (_) async => null, openSearch: () async {}),
      );
      addTearDown(off);
      await pump(tester, tab: 0);
      await tester.longPress(find.byKey(const Key('sharedMedia_$_m1:0')));
      await _settle(tester);
      await tester.tap(find.byKey(const Key('sharedOriginalMenu')));
      await _settle(tester);
      await pump(tester, tab: 1);
      await tester.longPress(find.byKey(const Key('sharedFile_$_m2:0')));
      await _settle(tester);
      await tester.tap(find.byKey(const Key('sharedOriginalMenu')));
      await _settle(tester);
      await pump(tester, tab: 2);
      await tester.longPress(find.byKey(const Key('sharedLink_$_m2:l')));
      await _settle(tester);
      await tester.tap(find.byKey(const Key('sharedOriginalMenu')));
      await _settle(tester);
      expect(jumped, [_m1, _m2, _m2]);
    });

    testWidgets('không có khung chat nào của hội thoại: nhấn giữ không mở menu', (tester) async {
      await pump(tester, tab: 0);
      await tester.longPress(find.byKey(const Key('sharedMedia_$_m1:0')));
      await _settle(tester);
      expect(find.byKey(const Key('sharedOriginalMenu')), findsNothing);
    });

    test('ghi danh khung chat: khung mở sau cùng, gỡ khi đóng', () {
      final a = ChatThreadControl(pins: () => const [], jumpTo: (_) async {}, unpin: (_) async => null, openSearch: () async {});
      final b = ChatThreadControl(pins: () => const [], jumpTo: (_) async {}, unpin: (_) async => null, openSearch: () async {});
      final offA = ChatThreadControl.register('c1', a);
      final offB = ChatThreadControl.register('c1', b);
      expect(ChatThreadControl.of('C1'), same(b));
      offB();
      expect(ChatThreadControl.of('c1'), same(a));
      offA();
      expect(ChatThreadControl.of('c1'), isNull);
    });
  });
}
