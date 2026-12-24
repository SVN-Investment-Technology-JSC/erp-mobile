// Ảnh chụp danh sách chat có tab con "Nội bộ | Khách hàng" (390x844). Mặc định BỎ QUA (ảnh phụ thuộc font máy); chạy khi cần duyệt:
//   flutter test test/features/connect/chat_tabs_screenshots_test.dart --dart-define=CHAT_TAB_SCREENSHOTS=true --update-goldens
// Ảnh ra ở thư mục CHAT_TAB_SCREENSHOTS_DIR (mặc định test/features/connect/screenshots/, không commit).
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:power_quality_analysis/features/auth/presentation/providers/auth_provider.dart';
import 'package:power_quality_analysis/features/chat/data/models/chat_models.dart';
import 'package:power_quality_analysis/features/chat/presentation/providers/chat_provider.dart';
import 'package:power_quality_analysis/features/chat/presentation/screens/communication_hub_screen.dart';
import 'package:power_quality_analysis/features/connect/data/connect_inbox_access.dart';
import 'package:power_quality_analysis/features/connect/data/mock/mock_connect_backend.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_models.dart';
import 'package:provider/provider.dart';

import 'connect_test_support.dart';

const bool _enabled = bool.fromEnvironment('CHAT_TAB_SCREENSHOTS');
const String _outDir = String.fromEnvironment('CHAT_TAB_SCREENSHOTS_DIR');

Future<void> _loadFonts() async {
  Future<ByteData> file(String path) async => ByteData.sublistView(await File(path).readAsBytes());
  final vn = FontLoader('BeVietnamPro');
  for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    vn.addFont(file('assets/fonts/BeVietnamPro-$w.ttf'));
  }
  await vn.load();
  final pubCache = Platform.environment['PUB_CACHE'] ?? '${Platform.environment['HOME']}/.pub-cache';
  final lucideDir = Directory('$pubCache/hosted/pub.dev').listSync().whereType<Directory>().where((d) => d.path.contains('lucide_icons_flutter-')).last;
  final lucide = FontLoader('packages/lucide_icons_flutter/Lucide')..addFont(file('${lucideDir.path}/assets/lucide.ttf'));
  await lucide.load();
  final flutterRoot = Platform.environment['FLUTTER_ROOT'] ?? '/home/tho/flutter-3.41';
  final icons = FontLoader('MaterialIcons')..addFont(file('$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf'));
  await icons.load();
}

String _ago(Duration d) => DateTime.now().subtract(d).toUtc().toIso8601String();

ChatConversation _conv(String id, String kind, String title, String text, Duration ago, {int unread = 0, String sender = 'u-x', String? pinnedAt}) => ChatConversation(
  id: id,
  kind: kind,
  title: title,
  createdAt: '2026-11-01T00:00:00Z',
  lastMessageAt: _ago(ago),
  unreadCount: unread,
  pinnedAt: pinnedAt,
  lastMessage: ChatMessagePreview(id: 'm-$id', senderId: sender, kind: 'text', excerpt: text, createdAt: _ago(ago)),
);

void _seedCustomers(MockConnectBackend backend) {
  final t = backend.tenant('demo');
  void add(String id, String name, String phone, String text, Duration ago, {int unread = 0, bool fromMe = false, bool pending = false}) {
    final at = DateTime.now().subtract(ago);
    final conv = ConnectConversation(
      id: id,
      kind: ConnectConversationKind.direct,
      title: name,
      participants: [MockConnectBackend.staffAn, ConnectParticipant(id: 'c-$id', displayName: name)],
      lastMessage: pending ? null : ConnectMessage(id: 'm-$id', conversationId: id, senderId: fromMe ? MockConnectBackend.staffId : 'c-$id', body: text, createdAt: at),
      lastMessageAt: pending ? null : at,
      unreadCount: unread,
    );
    t.inbox[id] = ConnectInboxItem(
      conversation: conv,
      status: ConnectInboxStatus.open,
      assigneeId: MockConnectBackend.staffId,
      customer: ConnectCustomerInfo(id: 'c-$id', displayName: name, phone: phone, pending: pending, joinedAt: at.subtract(const Duration(days: 3))),
    );
  }

  add('k-dong-a', 'Công ty Điện lực Đông Á', '0912345678', 'Anh ơi bên em cần báo giá máy phân tích điện năng.', const Duration(minutes: 4), unread: 2);
  add('k-minh-phat', 'Anh Trần Minh Phát', '0987654321', 'Đã nhận hàng, cảm ơn em nhé!', const Duration(minutes: 38), unread: 1);
  add('k-hoa-binh', 'Nhà máy Thủy điện Hòa Bình', '0903111222', 'Lịch kiểm định tuần sau anh xác nhận giúp em.', const Duration(hours: 3), fromMe: true);
  add('k-ngoc-anh', 'Chị Nguyễn Ngọc Ánh', '0938222333', 'Em gửi lại hóa đơn VAT tháng 11 nhé chị.', const Duration(days: 1, hours: 2), fromMe: true);
  add('k-an-phu', 'Anh Lê An Phú', '0977444555', '', const Duration(days: 2), pending: true);
}

void main() {
  connectTestSetUpAll();
  setUpAll(() async {
    if (_enabled) await _loadFonts();
  });

  testWidgets('ảnh tab Nội bộ / Khách hàng / Khách hàng đang tìm (390x844)', (tester) async {
    final backend = await setUpConnectEnv();
    ConnectInboxAccess.resetCache();
    backend.tenant('demo').inbox.clear();
    _seedCustomers(backend);
    debugDisableShadows = false;
    await setScreen(tester, width: 390, height: 844);

    final chat = SeededChatProvider(
      seededUnread: 5,
      seededConversations: [
        _conv('company', 'company', 'Tất cả nội bộ', 'Thông báo lịch nghỉ Tết Dương lịch 2027', const Duration(hours: 5)),
        _conv('g-kt', 'group', 'Nhóm Kỹ thuật hiện trường', 'Hùng: Đã gửi biên bản đo tại trạm 110kV', const Duration(minutes: 7), unread: 3),
        _conv('d-lan', 'direct', 'Trần Thị Lan', 'Chị gửi file hợp đồng em xem nhé', const Duration(minutes: 52), unread: 2),
        _conv('g-kd', 'group', 'Phòng Kinh doanh', 'Bạn: Mai họp giao ban lúc 8h30', const Duration(hours: 2), sender: 'staff-1'),
        _conv('d-tuan', 'direct', 'Phạm Minh Tuấn', 'Ok anh, chiều em qua lấy thiết bị', const Duration(hours: 6)),
        _conv('d-ha', 'direct', 'Đỗ Thu Hà', 'Đơn nghỉ phép của em đã được duyệt chưa ạ?', const Duration(days: 1)),
      ],
    );
    final auth = TestAuth(staff: true, grants: {'connect.inbox.view', 'connect.invite.manage'});
    final dir = _outDir.isEmpty ? 'screenshots' : _outDir;
    Future<void> shot(String name) async {
      await settle(tester, frames: 12);
      await expectLater(find.byType(MaterialApp).first, matchesGoldenFile(Uri.file('$dir/$name.png')));
    }

    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>.value(value: auth),
        ChangeNotifierProvider<ChatProvider>.value(value: chat),
        ChangeNotifierProvider<AppI18n>.value(value: AppI18n.instance),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(useMaterial3: true, fontFamily: 'BeVietnamPro', colorScheme: ColorScheme.fromSeed(seedColor: WebPalette.primary500)),
        home: const CommunicationHubScreen(debugSkipWorkUnread: true, debugWorkView: SizedBox()),
      ),
    ));
    await shot('mobile-tab-noi-bo');

    await tester.tap(find.byKey(const Key('chatListTab_customers')));
    await shot('mobile-tab-khach-hang');

    await tester.enterText(find.descendant(of: find.byKey(const Key('chatInternalSearchBar')), matching: find.byType(TextField)), 'anh');
    await shot('mobile-tab-khach-hang-tim');
    FocusManager.instance.primaryFocus?.unfocus();
    debugDisableShadows = true;
  }, skip: !_enabled);

  // Thanh đầu màn Chat một hàng (‹ | tab | Họp): 360 / 390px × chữ 1.0 / 1.3, ảnh `chat-hub-1-hang-<rộng>-<chữ>.png`.
  for (final width in [360.0, 390.0]) {
    for (final scale in [1.0, 1.3]) {
      testWidgets('chat-hub-1-hang ${width.toInt()}px chữ ${scale}x', (tester) async {
        final backend = await setUpConnectEnv();
        ConnectInboxAccess.resetCache();
        backend.tenant('demo').inbox.clear();
        _seedCustomers(backend);
        debugDisableShadows = false;
        await setScreen(tester, width: width, height: 640);
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final chat = SeededChatProvider(
          seededUnread: 5,
          seededConversations: [
            _conv('g-kt', 'group', 'Nhóm Kỹ thuật hiện trường', 'Hùng: Đã gửi biên bản đo tại trạm 110kV', const Duration(minutes: 7), unread: 3),
            _conv('d-lan', 'direct', 'Trần Thị Lan', 'Chị gửi file hợp đồng em xem nhé', const Duration(minutes: 52), unread: 2),
            _conv('g-kd', 'group', 'Phòng Kinh doanh', 'Bạn: Mai họp giao ban lúc 8h30', const Duration(hours: 2), sender: 'staff-1'),
          ],
        );
        final auth = TestAuth(staff: true, grants: {'connect.inbox.view', 'connect.invite.manage'});
        await tester.pumpWidget(MultiProvider(
          providers: [
            ChangeNotifierProvider<AuthProvider>.value(value: auth),
            ChangeNotifierProvider<ChatProvider>.value(value: chat),
            ChangeNotifierProvider<AppI18n>.value(value: AppI18n.instance),
          ],
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: ThemeData(useMaterial3: true, fontFamily: 'BeVietnamPro', colorScheme: ColorScheme.fromSeed(seedColor: WebPalette.primary500)),
            home: const CommunicationHubScreen(debugSkipWorkUnread: true, debugWorkView: SizedBox()),
          ),
        ));
        await settle(tester, frames: 12);
        expect(tester.takeException(), isNull);
        final dir = _outDir.isEmpty ? 'screenshots' : _outDir;
        await expectLater(find.byType(MaterialApp).first, matchesGoldenFile(Uri.file('$dir/chat-hub-1-hang-${width.toInt()}-$scale.png')));
        debugDisableShadows = true;
      }, skip: !_enabled);
    }
  }
}
