import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart' show Lottie;
import 'package:power_quality_analysis/features/chat/data/models/chat_models.dart';
import 'package:power_quality_analysis/features/chat/data/services/chat_sticker_store.dart';
import 'package:power_quality_analysis/features/chat/domain/chat_emoji_logic.dart';
import 'package:power_quality_analysis/features/chat/domain/chat_sticker_logic.dart';
import 'package:power_quality_analysis/features/chat/presentation/widgets/components/chat_emoji_picker.dart';
import 'package:power_quality_analysis/features/chat/presentation/widgets/components/chat_sticker_widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Hoạt ảnh Lottie nhỏ nhất hợp lệ (một lớp trống, 1 giây) cho kiểm thử.
final Uint8List _tinyLottie = Uint8List.fromList(
  utf8.encode(jsonEncode({'v': '5.7.0', 'fr': 30, 'ip': 0, 'op': 30, 'w': 100, 'h': 100, 'nm': 't', 'ddd': 0, 'assets': [], 'layers': []})),
);

/// Tệp hoạt ảnh thật của máy chủ Noto (`noto-1f600`) để kiểm tra giải mã.
Uint8List _realLottie() => File('test/fixtures/noto_1f600.json').readAsBytesSync();

Map<String, dynamic> _readJson(String path) => jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;

ChatEmojiCatalog _emojiCatalog() => ChatEmojiCatalog.parse(_readJson('assets/chat/emoji_vi.json'));
ChatStickerCatalog _stickerCatalog() => ChatStickerCatalog.parse(_readJson('assets/chat/stickers.json'));

ChatStickerStore _store({Future<Uint8List> Function(String url)? fetch, List<String>? urls}) => ChatStickerStore(
  fetcher: (url) async {
    urls?.add(url);
    if (fetch != null) return fetch(url);
    return _tinyLottie;
  },
  cacheDir: () async => null,
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('tìm emoji', () {
    test('foldVietnamese bỏ dấu, đ thành d, chữ thường', () {
      expect(foldVietnamese('Trái TIM đỏ'), 'trai tim do');
      expect(foldVietnamese('Nhãn dán'), 'nhan dan');
    });

    test('bảng emoji đầy đủ theo nhóm, có tông da', () {
      final c = _emojiCatalog();
      expect(c.groups.map((g) => g.id), containsAll(['smileys', 'people', 'nature', 'food', 'travel', 'activity', 'objects', 'symbols', 'flags']));
      expect(c.all.length, greaterThan(1500));
      final wave = c.lookup('\u{1F44B}')!;
      expect(wave.hasTones, isTrue);
      expect(wave.withTone(3), '\u{1F44B}\u{1F3FD}');
      expect(wave.withTone(0), '\u{1F44B}');
      expect(c.lookup('❤️'), isNotNull);
      expect(c.lookup('❤'), isNotNull); // bỏ qua FE0F
    });

    test('tìm có dấu và không dấu ra cùng kết quả', () {
      final c = _emojiCatalog();
      final withMarks = searchEmoji(c, 'trái tim').map((e) => e.emoji).toList();
      final without = searchEmoji(c, 'trai tim').map((e) => e.emoji).toList();
      expect(withMarks, isNotEmpty);
      expect(without, withMarks);
      expect(withMarks, contains('❤️'));
      expect(searchEmoji(c, 'cuoi').map((e) => e.emoji), contains('\u{1F600}'));
      expect(searchEmoji(c, 'cười').map((e) => e.emoji), contains('\u{1F600}'));
      expect(searchEmoji(c, 'zzzxxqq'), isEmpty);
      expect(searchEmoji(c, '   '), isEmpty);
    });

    test('nhãn khớp trọn từ gõ xếp trước', () {
      final c = ChatEmojiCatalog.parse({
        'groups': [
          {
            'id': 'g',
            'label': 'G',
            'emoji': [
              ['A', 'mèo đen con', ''],
              ['B', 'mèo', ''],
            ],
          },
        ],
      });
      expect(searchEmoji(c, 'meo').map((e) => e.emoji), ['B', 'A']);
    });

    test('gần đây: mới lên đầu, không trùng, có giới hạn', () {
      expect(rememberEmojiIn(['a', 'b', 'c'], 'c'), ['c', 'a', 'b']);
      final many = List.generate(kChatEmojiRecentLimit + 5, (i) => 'e$i');
      expect(rememberEmojiIn(many, 'x').length, kChatEmojiRecentLimit);
    });
  });

  group('danh mục nhãn dán', () {
    test('manifest hợp lệ: 6-8 bộ, mã đúng dạng, không trùng, đủ số lượng', () {
      final c = _stickerCatalog();
      expect(c.packs.length, 8);
      expect(c.all.length, 139); // đúng danh sách của web (contracts-chat-stickers.ts)
      final ids = c.all.map((s) => s.id).toList();
      expect(ids.toSet().length, ids.length);
      for (final s in c.all) {
        expect(isChatStickerId(s.id), isTrue, reason: s.id);
        expect(s.keywords, isNotEmpty, reason: s.id);
        expect(s.emoji, isNotEmpty);
      }
      for (final p in c.packs) {
        expect(p.name.length, lessThanOrEqualTo(14));
        expect(p.stickers, isNotEmpty);
        expect(c.byId(p.iconId), isNotNull, reason: 'biểu tượng bộ ${p.id}');
      }
    });

    test('mã, emoji, đường dẫn', () {
      expect(isChatStickerId('noto-1f600'), isTrue);
      expect(isChatStickerId('noto-2764_fe0f'), isTrue);
      expect(isChatStickerId('noto-'), isFalse);
      expect(isChatStickerId('NOTO-1F600'), isFalse);
      expect(isChatStickerId('noto-1f600/../x'), isFalse);
      expect(isChatStickerId(null), isFalse);
      expect(stickerCode('noto-2764_fe0f'), '2764_fe0f');
      expect(stickerEmoji('noto-1f600'), '\u{1F600}');
      expect(stickerEmoji('noto-2764_fe0f'), '❤️');
      expect(stickerIdOfEmoji('❤️'), 'noto-2764_fe0f');
      expect(stickerUrl('https://erp.example.com/', 'noto-1f600'), 'https://erp.example.com/stickers/noto/1f600.json');
      expect(stickerUrl('https://x', '../etc'), isNull);
    });

    test('chữ xem trước không lộ mã nhãn dán', () {
      expect(chatStickerSafeText('[Nhãn dán]'), 'Nhãn dán');
      expect(chatStickerSafeText('noto-1f600'), 'Nhãn dán');
      expect(chatStickerSafeText('', sticker: 'noto-1f600'), 'Nhãn dán');
      expect(chatStickerSafeText('Xin chào'), 'Xin chào');
    });
  });

  group('gợi ý nhãn dán', () {
    final c = _stickerCatalog();
    List<String> ids(String t) => suggestStickers(c, t).map((s) => s.id).toList();

    test('đúng một emoji thì gợi ý nhãn dán cùng emoji (kể cả FE0F)', () {
      expect(ids('\u{1F602}'), ['noto-1f602']);
      expect(ids('❤'), ['noto-2764_fe0f']);
      expect(ids('❤️'), ['noto-2764_fe0f']);
      expect(ids(' \u{1F602} '), ['noto-1f602']);
      expect(ids('\u{1F602}\u{1F602}'), isEmpty);
    });

    test('từ khoá ngắn, có dấu hoặc không dấu', () {
      expect(ids('cảm ơn'), contains('noto-1f64f'));
      expect(ids('cam on'), ids('Cảm ơn'));
      expect(ids('haha'), containsAll(['noto-1f602', 'noto-1f923']));
      expect(ids('OK'), contains('noto-1f44d'));
      expect(ids('yêu'), contains('noto-1f970'));
      expect(ids('buồn'), contains('noto-1f622'));
    });

    test('không gợi ý khi chữ rỗng, quá ngắn, quá dài hoặc nhiều từ', () {
      expect(ids(''), isEmpty);
      expect(ids('a'), isEmpty);
      expect(ids('1'), isEmpty);
      expect(ids('xin chào các bạn buổi họp bắt đầu lúc chín giờ'), isEmpty);
      expect(ids('haha\nhaha'), isEmpty);
      expect(ids('ok!?'), isEmpty);
    });

    test('khớp trọn từ khoá xếp trước khớp đầu từ khoá; tối đa 12', () {
      final res = suggestStickers(c, 'tim');
      expect(res.map((s) => s.id), contains('noto-2764_fe0f')); // khớp trọn "tim"
      expect(res.first.foldedKeywords, contains('tim')); // từ khoá trùng cả cụm xếp trước
      expect(res.length, lessThanOrEqualTo(12));
      expect(ids('cuoi'), isNotEmpty);
    });
  });

  group('gõ tắt emoji', () {
    TextEditingValue v(String t, [int? at]) => TextEditingValue(text: t, selection: TextSelection.collapsed(offset: at ?? t.length));

    test(':) đổi thành emoji, con trỏ đứng sau', () {
      final r = applyEmojiShortcut(v(':'), v(':)'))!;
      expect(r.text, '\u{1F642}');
      expect(r.selection.baseOffset, r.text.length);
    });

    test('giữa câu, sau khoảng trắng; giữ phần còn lại', () {
      final r = applyEmojiShortcut(v('vui qua <'), v('vui qua <3'))!;
      expect(r.text, 'vui qua ❤️');
      final mid = applyEmojiShortcut(v('a : b', 3), v('a :D b', 4))!;
      expect(mid.text, 'a \u{1F604} b');
      expect(mid.selection.baseOffset, 'a \u{1F604}'.length);
    });

    test('dạng dài nhất thắng; phân biệt hoa thường', () {
      expect(applyEmojiShortcut(v(':-'), v(':-)'))!.text, '\u{1F642}');
      expect(applyEmojiShortcut(v(':\''), v(':\'('))!.text, '\u{1F622}');
      expect(applyEmojiShortcut(v('<'), v('</'), ), isNull);
      expect(applyEmojiShortcut(v(':d'), v(':dd')), isNull);
    });

    test('không đổi khi dính liền chữ, dán, xoá, bôi đen hay đang gõ dở', () {
      expect(applyEmojiShortcut(v('http:/'), v('http://')), isNull);
      expect(applyEmojiShortcut(v('abc:'), v('abc:)')), isNull);
      expect(applyEmojiShortcut(v(''), v(':)')), isNull); // dán 2 ký tự một lúc
      expect(applyEmojiShortcut(v(':))'), v(':)')), isNull); // xoá
      expect(applyEmojiShortcut(v(':'), const TextEditingValue(text: ':)', selection: TextSelection(baseOffset: 0, extentOffset: 2))), isNull);
      expect(
        applyEmojiShortcut(v(':'), const TextEditingValue(text: ':)', selection: TextSelection.collapsed(offset: 2), composing: TextRange(start: 0, end: 2))),
        isNull,
      );
    });
  });

  group('tin nhãn dán trong mô hình', () {
    Map<String, dynamic> json(Map<String, dynamic> extra) => {
      'id': 'm1',
      'conversationId': 'c1',
      'senderId': 'u1',
      'body': '[Nhãn dán]',
      'createdAt': '2026-12-10T08:00:00.000Z',
      'updatedAt': '2026-12-10T08:00:00.000Z',
      ...extra,
    };

    test('ChatMessage đọc trường sticker', () {
      expect(ChatMessage.fromJson(json({'sticker': 'noto-1f600'})).sticker, 'noto-1f600');
      expect(ChatMessage.fromJson(json({})).sticker, isNull);
      expect(ChatMessage.fromJson(json({'sticker': ''})).sticker, isNull);
    });

    test('xem trước ở danh sách và tin trả lời không lộ mã', () {
      final p = ChatMessagePreview.fromJson({'id': 'm', 'senderId': 'u', 'kind': 'text', 'excerpt': '[Nhãn dán]', 'sticker': 'noto-1f600', 'createdAt': ''});
      expect(p.excerpt, 'Nhãn dán');
      expect(p.sticker, 'noto-1f600');
      final empty = ChatMessagePreview.fromJson({'id': 'm', 'senderId': 'u', 'excerpt': '', 'sticker': 'noto-1f600', 'createdAt': ''});
      expect(empty.excerpt, 'Nhãn dán');
      final leaked = ChatMessagePreview.fromJson({'id': 'm', 'senderId': 'u', 'excerpt': 'noto-1f600', 'createdAt': ''});
      expect(leaked.excerpt, 'Nhãn dán');
      final reply = ChatReplyPreview.fromJson({'id': 'm', 'senderId': 'u', 'excerpt': '[Nhãn dán]'});
      expect(reply.excerpt, 'Nhãn dán');
      expect(ChatMessagePreview.fromJson({'id': 'm', 'senderId': 'u', 'excerpt': 'Chào', 'createdAt': ''}).excerpt, 'Chào');
    });
  });

  group('ChatStickerStore', () {
    test('tải đúng địa chỉ, giải mã, nhớ trong RAM', () async {
      final urls = <String>[];
      final store = _store(urls: urls);
      final first = await store.composition('noto-1f600');
      expect(first, isNotNull);
      expect(urls.single, endsWith('/stickers/noto/1f600.json'));
      expect(store.cached('noto-1f600'), same(first));
      await store.composition('noto-1f600');
      expect(urls.length, 1);
    });

    test('giải mã được tệp Noto thật (nhiều lớp, 60 khung/giây)', () async {
      final c = await _store(fetch: (_) async => _realLottie()).composition('noto-1f600');
      expect(c, isNotNull);
      expect(c!.duration, greaterThan(const Duration(seconds: 1)));
    });

    test('gọi đồng thời chỉ tải một lần', () async {
      final urls = <String>[];
      final store = _store(urls: urls);
      await Future.wait([store.composition('noto-1f601'), store.composition('noto-1f601'), store.composition('noto-1f601')]);
      expect(urls.length, 1);
    });

    test('lỗi mạng, tệp hỏng hoặc mã sai: trả null, không gọi dồn dập', () async {
      var calls = 0;
      final store = _store(fetch: (_) async {
        calls++;
        throw const SocketException('x');
      });
      expect(await store.composition('noto-1f600'), isNull);
      expect(await store.composition('noto-1f600'), isNull);
      expect(calls, 1);
      final bad = _store(fetch: (_) async => Uint8List.fromList(utf8.encode('<html>404</html>')));
      expect(await bad.composition('noto-1f602'), isNull);
      expect(await bad.composition('khong-hop-le'), isNull);
    });

    test('đĩa: ghi tệp sau lần tải đầu, lần sau không gọi mạng', () async {
      final dir = Directory.systemTemp.createTempSync('stk');
      addTearDown(() => dir.deleteSync(recursive: true));
      var calls = 0;
      ChatStickerStore make() => ChatStickerStore(
        fetcher: (_) async {
          calls++;
          return _tinyLottie;
        },
        cacheDir: () async => dir,
      );
      expect(await make().composition('noto-1f603'), isNotNull);
      expect(File('${dir.path}/1f603.json').existsSync(), isTrue);
      expect(await make().composition('noto-1f603'), isNotNull);
      expect(calls, 1);
    });

    test('yêu thích và gần đây', () {
      expect(rememberStickerIn(['a', 'b'], 'b'), ['b', 'a']);
      expect(rememberStickerIn(List.generate(30, (i) => 's$i'), 'x').length, ChatStickerPrefs.recentLimit);
      expect(toggleFavoriteIn(['a'], 'b'), ['b', 'a']);
      expect(toggleFavoriteIn(['b', 'a'], 'b'), ['a']);
    });
  });

  group('giao diện', () {
    Future<void> pumpWidthed(WidgetTester tester, Widget child, {double width = 320, double scale = 1}) async {
      tester.view.physicalSize = Size(width, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(size: Size(width, 700), textScaler: TextScaler.linear(scale)),
            child: Scaffold(body: Align(alignment: Alignment.bottomCenter, child: child)),
          ),
        ),
      );
    }

    testWidgets('tin nhãn dán: tải lỗi thì hiện emoji; hẹp 120px không tràn', (tester) async {
      final store = _store(fetch: (_) async => throw const SocketException('x'));
      await pumpWidthed(tester, SizedBox(width: 120, child: ChatStickerMessage(id: 'noto-1f600', store: store)));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('\u{1F600}'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('tin nhãn dán: có hoạt ảnh thì vẽ Lottie, phát rồi dừng, kích thước không quá 140', (tester) async {
      final store = _store(fetch: (_) async => _realLottie());
      await pumpWidthed(tester, ChatStickerMessage(id: 'noto-1f600', store: store), width: 400);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(Lottie), findsOneWidget);
      final box = tester.getSize(find.byType(ChatStickerView));
      expect(box.width, 140);
      expect(find.byType(ChatStickerView), findsOneWidget);
      // 3 lần x 1 giây rồi dừng: pumpAndSettle phải kết thúc.
      await tester.pumpAndSettle(const Duration(milliseconds: 500), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 10));
      expect(tester.takeException(), isNull);
    });

    testWidgets('giảm chuyển động của hệ thống: không phát', (tester) async {
      final store = _store();
      tester.view.physicalSize = const Size(400, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(size: Size(400, 700), disableAnimations: true),
            child: Scaffold(body: ChatStickerMessage(id: 'noto-1f600', store: store)),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 2));
      expect(tester.takeException(), isNull);
    });

    for (final w in [320.0, 360.0, 768.0]) {
      testWidgets('bảng nhãn dán + emoji ở bề rộng ${w.toInt()}, chữ hệ thống 2x: không tràn', (tester) async {
        final picked = <String>[];
        final stickers = <String>[];
        await pumpWidthed(
          tester,
          ChatEmojiPicker(onPick: picked.add, onSticker: stickers.add, emojiCatalog: _emojiCatalog(), stickerCatalog: _stickerCatalog(), store: _store(), height: 260, initialTab: 0),
          width: w,
          scale: 2,
        );
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.byType(ChatStickerView), findsWidgets);
        expect(tester.takeException(), isNull);

        await tester.tap(find.byKey(const Key('pickerTab1')));
        await tester.pump(const Duration(milliseconds: 200));
        expect(tester.takeException(), isNull);
        await tester.tap(find.byKey(const Key('cat-travel')));
        await tester.pump(const Duration(milliseconds: 400));
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('chọn nhãn dán gửi ngay, thành "gần đây"; chọn emoji chèn vào ô', (tester) async {
      final picked = <String>[];
      final stickers = <String>[];
      await pumpWidthed(
        tester,
        ChatEmojiPicker(onPick: picked.add, onSticker: stickers.add, emojiCatalog: _emojiCatalog(), stickerCatalog: _stickerCatalog(), store: _store(), height: 300, initialTab: 0),
        width: 400,
      );
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.byKey(const Key('pack-yeu')));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.byKey(const Key('sticker-noto-2764_fe0f')));
      await tester.pump();
      expect(stickers, ['noto-2764_fe0f']);
      await tester.tap(find.byKey(const Key('pack-recent')));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byKey(const Key('sticker-noto-2764_fe0f')), findsOneWidget);

      await tester.tap(find.byKey(const Key('pickerTab1')));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.text('\u{1F600}').first);
      expect(picked, ['\u{1F600}']);
    });

    testWidgets('nhấn giữ nhãn dán: xem to, đánh sao rồi nằm ở "Yêu thích"', (tester) async {
      await pumpWidthed(
        tester,
        ChatEmojiPicker(onPick: (_) {}, onSticker: (_) {}, emojiCatalog: _emojiCatalog(), stickerCatalog: _stickerCatalog(), store: _store(), height: 300, initialTab: 0),
        width: 400,
      );
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.byKey(const Key('pack-tay')));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.longPress(find.byKey(const Key('sticker-noto-1f44d')));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.byKey(const Key('previewFav')));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.byKey(const Key('pack-fav')));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byKey(const Key('sticker-noto-1f44d')), findsOneWidget);
      expect((await ChatStickerPrefs.favoriteStickers()), ['noto-1f44d']);
    });

    testWidgets('tìm emoji không dấu và tìm nhãn dán', (tester) async {
      final picked = <String>[];
      await pumpWidthed(
        tester,
        ChatEmojiPicker(onPick: picked.add, onSticker: (_) {}, emojiCatalog: _emojiCatalog(), stickerCatalog: _stickerCatalog(), store: _store(), height: 300, initialTab: 1),
        width: 400,
      );
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.byKey(const Key('pickerSearchButton')));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.enterText(find.byKey(const Key('pickerSearch')), 'trai tim');
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('❤️'), findsWidgets);
      await tester.enterText(find.byKey(const Key('pickerSearch')), 'zzqqxx');
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Không có kết quả'), findsOneWidget);

      await tester.tap(find.byIcon(LucideIcons.x));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.byKey(const Key('pickerTab0')));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.byKey(const Key('pickerSearchButton')));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.enterText(find.byKey(const Key('pickerSearch')), 'cam on');
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byKey(const Key('sticker-noto-1f64f')), findsOneWidget);
    });

    testWidgets('nút ⓘ hiện ghi nguồn giấy phép của nhãn dán', (tester) async {
      await pumpWidthed(tester, ChatEmojiPicker(onPick: (_) {}, onSticker: (_) {}, emojiCatalog: _emojiCatalog(), stickerCatalog: _stickerCatalog(), store: _store(), height: 260, initialTab: 0), width: 360);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.byKey(const Key('pickerCredit')));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.textContaining('CC BY 4.0'), findsOneWidget);
    });

    testWidgets('không có onSticker (chat công việc): chỉ có emoji, không có tab nhãn dán', (tester) async {
      await pumpWidthed(tester, ChatEmojiPicker(onPick: (_) {}, emojiCatalog: _emojiCatalog(), height: 260), width: 360);
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byKey(const Key('pickerTab0')), findsNothing);
      expect(find.byKey(const Key('pickerTab1')), findsOneWidget);
    });

    testWidgets('hàng gợi ý: bấm một nhãn dán trả mã của nó', (tester) async {
      final c = _stickerCatalog();
      final got = <String>[];
      await pumpWidthed(tester, ChatStickerSuggestionBar(stickers: suggestStickers(c, '\u{1F602}'), onPick: got.add, store: _store()), width: 320);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.byKey(const Key('suggest-noto-1f602')));
      expect(got, ['noto-1f602']);
      expect(tester.takeException(), isNull);
    });
  });
}
