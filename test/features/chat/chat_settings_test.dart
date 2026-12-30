import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/chat/data/models/chat_models.dart';
import 'package:power_quality_analysis/features/chat/presentation/providers/chat_provider.dart';
import 'package:power_quality_analysis/features/chat/presentation/thread/chat_thread_parts.dart';
import 'package:power_quality_analysis/features/chat/presentation/widgets/sheets/chat_settings_sheet.dart';
import 'package:provider/provider.dart';

/// Máy chủ giả: ghi lại lần lưu, có thể giả lập lỗi.
class _SettingsChat extends ChatProvider {
  ChatSettings? server = const ChatSettings();
  bool failSave = false;
  final saves = <bool>[];
  int fetches = 0;

  @override
  void init() {}
  @override
  Future<void> loadPeople({bool force = false}) async {}
  @override
  Future<void> loadPresence({bool silent = false}) async {}
  @override
  Future<void> loadConversations({bool silent = false}) async {}

  @override
  Future<ChatSettings?> fetchSettings() async {
    fetches++;
    return server;
  }

  final presenceSaves = <bool>[];

  @override
  Future<ChatSettings?> pushSettings({bool? hideReadReceipts, bool? hidePresence}) async {
    if (hideReadReceipts != null) saves.add(hideReadReceipts);
    if (hidePresence != null) presenceSaves.add(hidePresence);
    if (failSave) return null;
    server = (server ?? const ChatSettings()).copyWith(hideReadReceipts: hideReadReceipts, hidePresence: hidePresence);
    return server;
  }
}

void main() {
  group('ChatSettings', () {
    test('đọc từ JSON, kể cả bọc trong settings; thiếu trường thì null', () {
      expect(ChatSettings.tryParse({'hideReadReceipts': true})!.hideReadReceipts, isTrue);
      expect(ChatSettings.tryParse({'settings': {'hideReadReceipts': false}})!.hideReadReceipts, isFalse);
      expect(ChatSettings.tryParse({}), isNull);
      expect(ChatSettings.tryParse('x'), isNull);
      expect(ChatSettings.tryParse({'hideReadReceipts': 'true'}), isNull);
      expect(const ChatSettings(hideReadReceipts: true), const ChatSettings(hideReadReceipts: true));
      // Ẩn trạng thái hoạt động: đọc được; máy chủ cũ thiếu trường thì tắt.
      expect(ChatSettings.tryParse({'hideReadReceipts': false, 'hidePresence': true})!.hidePresence, isTrue);
      expect(ChatSettings.tryParse({'hideReadReceipts': false})!.hidePresence, isFalse);
      expect(const ChatSettings(hidePresence: true) == const ChatSettings(), isFalse);
    });
  });

  group('ChatProvider cài đặt', () {
    test('tải từ máy chủ; lỗi mạng giữ giá trị cũ', () async {
      final chat = _SettingsChat()..server = const ChatSettings(hideReadReceipts: true);
      expect(chat.hideReadReceipts, isFalse);
      await chat.loadSettings();
      expect(chat.hideReadReceipts, isTrue);
      chat.server = null;
      await chat.loadSettings();
      expect(chat.hideReadReceipts, isTrue);
    });

    test('gạt công tắc đổi ngay rồi lưu; tải lại khi thiết bị khác đổi', () async {
      final chat = _SettingsChat();
      var notified = 0;
      chat.addListener(() => notified++);
      final ok = chat.setHideReadReceipts(true);
      expect(chat.hideReadReceipts, isTrue); // đổi ngay, chưa chờ máy chủ
      expect(await ok, isTrue);
      expect(chat.saves, [true]);
      expect(notified, greaterThan(0));
      // thiết bị khác tắt đi, nhận prefs.changed thì tải lại
      chat.server = const ChatSettings();
      await chat.loadSettings();
      expect(chat.hideReadReceipts, isFalse);
    });

    test('ẩn trạng thái hoạt động: chỉ gửi trường của nó, không đổi "đã xem"; lỗi thì trả lại', () async {
      final chat = _SettingsChat()..server = const ChatSettings(hideReadReceipts: true);
      await chat.loadSettings();
      expect(await chat.setHidePresence(true), isTrue);
      expect(chat.hidePresence, isTrue);
      expect(chat.hideReadReceipts, isTrue);
      expect(chat.presenceSaves, [true]);
      expect(chat.saves, isEmpty);
      chat.failSave = true;
      expect(await chat.setHidePresence(false), isFalse);
      expect(chat.hidePresence, isTrue);
    });

    test('lưu lỗi thì trả lại như cũ; gạt cùng giá trị không gọi máy chủ', () async {
      final chat = _SettingsChat()..failSave = true;
      expect(await chat.setHideReadReceipts(true), isFalse);
      expect(chat.hideReadReceipts, isFalse);
      expect(await chat.setHideReadReceipts(false), isTrue);
      expect(chat.saves, [true]);
    });
  });

  group('Đã xem / Đã nhận khi người kia ẩn trạng thái đã xem', () {
    final msg = ChatMessage(id: 'm', conversationId: 'c', senderId: 'me', body: 'x', createdAt: '2026-12-10T08:00:00.000Z', updatedAt: '2026-12-10T08:00:00.000Z');

    Future<void> pumpLine(WidgetTester tester, List<ChatMember> members) => tester.pumpWidget(
      MaterialApp(home: Scaffold(body: ChatSeenStatusLine(msg: msg, members: members, myUserId: 'me', people: const []))),
    );

    test('lastReadAt null hoặc thiếu trong JSON đọc được, giữ lastDeliveredAt', () {
      final m = ChatMember.fromJson({'userId': 'u2', 'lastReadAt': null, 'lastDeliveredAt': '2026-12-10T08:00:05.000Z'});
      expect(m.lastReadAt, isNull);
      expect(m.lastDeliveredAt, '2026-12-10T08:00:05.000Z');
      expect(ChatMember.fromJson({'userId': 'u3'}).lastReadAt, isNull);
    });

    testWidgets('mốc đọc null nhưng đã nhận: hiện "Đã nhận", không "Đã xem"', (tester) async {
      await pumpLine(tester, [ChatMember(userId: 'u2', lastReadAt: null, lastDeliveredAt: '2026-12-10T08:00:05.000Z')]);
      expect(find.text('Đã nhận'), findsOneWidget);
      expect(find.text('Đã xem'), findsNothing);
    });

    testWidgets('mốc đọc null và chưa nhận: "Đã gửi"', (tester) async {
      await pumpLine(tester, [ChatMember(userId: 'u2')]);
      expect(find.text('Đã gửi'), findsOneWidget);
    });

    testWidgets('có mốc đọc đủ mới: "Đã xem"; nhóm có người ẩn người không: vẫn "Đã xem" theo người không ẩn', (tester) async {
      await pumpLine(tester, [
        ChatMember(userId: 'u2', lastReadAt: null, lastDeliveredAt: '2026-12-10T08:00:05.000Z'),
        ChatMember(userId: 'u3', lastReadAt: '2026-12-10T08:01:00.000Z', lastDeliveredAt: '2026-12-10T08:00:05.000Z'),
      ]);
      expect(find.text('Đã xem'), findsOneWidget);
      expect(find.text('Đã nhận'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 30)); // avatar có hẹn giờ tải ảnh
    });

    testWidgets('mốc đọc cũ hơn tin: không tính là đã xem', (tester) async {
      await pumpLine(tester, [ChatMember(userId: 'u2', lastReadAt: '2026-12-10T07:00:00.000Z', lastDeliveredAt: '2026-12-10T08:00:05.000Z')]);
      expect(find.text('Đã nhận'), findsOneWidget);
    });
  });

  group('Sheet Cài đặt chat', () {
    Future<_SettingsChat> pump(WidgetTester tester, {double width = 320, double scale = 2}) async {
      final chat = _SettingsChat();
      tester.view.physicalSize = Size(width, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        ChangeNotifierProvider<ChatProvider>.value(
          value: chat,
          child: MaterialApp(
            builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)), child: child!),
            home: Scaffold(
              body: Builder(builder: (ctx) => TextButton(onPressed: () => showChatSettingsSheet(ctx), child: const Text('mở'))),
            ),
          ),
        ),
      );
      await tester.tap(find.text('mở'));
      await tester.pumpAndSettle();
      return chat;
    }

    testWidgets('chỉ có nhãn ngắn, gạt là lưu ngay, không tràn ở 320px chữ 2x', (tester) async {
      final chat = await pump(tester);
      expect(find.text('Cài đặt chat'), findsOneWidget);
      expect(find.text('Ẩn trạng thái đã xem'), findsOneWidget);
      expect(find.text('Ẩn trạng thái hoạt động'), findsOneWidget);
      expect(chat.fetches, 1); // mở là làm mới từ máy chủ
      await tester.tap(find.byKey(const Key('hideReadReceiptsSwitch')));
      await tester.pumpAndSettle();
      expect(chat.saves, [true]);
      expect(tester.widget<SwitchListTile>(find.byKey(const Key('hideReadReceiptsSwitch'))).value, isTrue);
      await tester.tap(find.byKey(const Key('hidePresenceSwitch')));
      await tester.pumpAndSettle();
      expect(chat.presenceSaves, [true]);
      expect(tester.widget<SwitchListTile>(find.byKey(const Key('hidePresenceSwitch'))).value, isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets('lưu lỗi: công tắc trả lại và báo lỗi', (tester) async {
      final chat = await pump(tester, width: 400, scale: 1);
      chat.failSave = true;
      await tester.tap(find.byKey(const Key('hideReadReceiptsSwitch')));
      await tester.pumpAndSettle();
      expect(tester.widget<SwitchListTile>(find.byKey(const Key('hideReadReceiptsSwitch'))).value, isFalse);
      expect(find.textContaining('Không lưu được'), findsOneWidget);
    });
  });
}
