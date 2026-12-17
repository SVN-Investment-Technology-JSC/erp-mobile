import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/auth/presentation/providers/auth_provider.dart';
import 'package:power_quality_analysis/features/chat/presentation/providers/chat_provider.dart';
import 'package:power_quality_analysis/features/chat/presentation/widgets/chat_bubble_logic.dart';
import 'package:power_quality_analysis/features/chat/presentation/widgets/chat_bubble_overlay.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeAuth extends AuthProvider {
  _FakeAuth(this.loggedIn);
  bool loggedIn;
  @override
  Future<void> init() async {}
  @override
  bool get isLoggedIn => loggedIn;
}

class _FakeChat extends ChatProvider {
  _FakeChat(this.unread);
  int unread;
  @override
  void init() {}
  @override
  int get unreadTotal => unread;
}

const _screen = Size(400, 800);
const _padding = EdgeInsets.only(top: 24, bottom: 16);

Future<void> _pump(
  WidgetTester tester, {
  required _FakeAuth auth,
  required _FakeChat chat,
  GlobalKey<NavigatorState>? navKey,
}) async {
  tester.view.physicalSize = _screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final key = navKey ?? GlobalKey<NavigatorState>();
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>.value(value: auth),
        ChangeNotifierProvider<ChatProvider>.value(value: chat),
      ],
      child: MaterialApp(
        navigatorKey: key,
        builder: (context, child) => ChatBubbleOverlay(navigatorKey: key, child: child!),
        home: const Scaffold(body: Center(child: Text('Trang chủ'))),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('logic vị trí', () {
    final bounds = chatBubbleBounds(_screen, _padding);

    test('vùng cho phép tránh status bar và thanh dưới', () {
      expect(bounds.left, kChatBubbleEdgeGap);
      expect(bounds.right, _screen.width - kChatBubbleSize - kChatBubbleEdgeGap);
      expect(bounds.top, _padding.top + kChatBubbleTopGap);
      expect(bounds.bottom, _screen.height - kChatBubbleSize - _padding.bottom - kChatBubbleBottomReserve);
    });

    test('kẹp vào vùng cho phép', () {
      expect(clampChatBubbleOffset(const Offset(-50, -50), bounds), Offset(bounds.left, bounds.top));
      expect(clampChatBubbleOffset(const Offset(9999, 9999), bounds), Offset(bounds.right, bounds.bottom));
    });

    test('thả gần mép trái hít trái, gần mép phải hít phải', () {
      expect(chatBubbleSnap(const Offset(60, 300), bounds).onRight, isFalse);
      expect(chatBubbleSnap(const Offset(300, 300), bounds).onRight, isTrue);
    });

    test('quy đổi tỷ lệ qua lại và giữ hợp lệ khi đổi cỡ màn hình', () {
      final p = chatBubbleSnap(Offset(bounds.left, (bounds.top + bounds.bottom) / 2), bounds);
      expect(p.onRight, isFalse);
      expect(p.yRatio, closeTo(0.5, 1e-9));
      final landscape = chatBubbleBounds(const Size(800, 360), _padding);
      final o = chatBubbleOffsetFor(p, landscape);
      expect(o.dx, landscape.left);
      expect(o.dy, inInclusiveRange(landscape.top, landscape.bottom));
      expect(chatBubbleOffsetFor(const ChatBubblePlacement(yRatio: 5), landscape).dy, landscape.bottom);
    });

    test('màn hình quá thấp không làm vùng bị âm', () {
      final tiny = chatBubbleBounds(const Size(200, 100), _padding);
      expect(tiny.bottom, greaterThanOrEqualTo(tiny.top));
      expect(chatBubbleSnap(const Offset(10, 10), tiny).yRatio, 0);
    });
  });

  group('ChatBubbleView', () {
    testWidgets('huy hiệu chưa đọc: ẩn khi 0, số khi <=99, 99+ khi lớn hơn', (tester) async {
      Future<void> show(int n) => tester.pumpWidget(
            Directionality(textDirection: TextDirection.ltr, child: ChatBubbleView(unread: n)),
          );
      await show(0);
      expect(find.byKey(const ValueKey('chat-bubble-badge')), findsNothing);
      await show(7);
      expect(find.text('7'), findsOneWidget);
      await show(150);
      expect(find.text('99+'), findsOneWidget);
    });
  });

  group('ChatBubbleOverlay', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      ChatBubbleVisibility.chatScreens.value = 0;
    });

    testWidgets('chưa đăng nhập thì ẩn, đăng nhập rồi thì hiện', (tester) async {
      final auth = _FakeAuth(false);
      await _pump(tester, auth: auth, chat: _FakeChat(3));
      expect(find.byKey(const ValueKey('chat-bubble-body')), findsNothing);
      auth.loggedIn = true;
      auth.notifyListeners();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('chat-bubble-body')), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
    });

    testWidgets('mặc định hít mép phải; kéo sang trái thì hít mép trái và lưu vị trí', (tester) async {
      await _pump(tester, auth: _FakeAuth(true), chat: _FakeChat(0));
      final bubble = find.byKey(const ValueKey('chat-bubble-body'));
      final rightLeft = tester.getTopLeft(bubble).dx;
      expect(rightLeft, _screen.width - kChatBubbleSize - kChatBubbleEdgeGap);

      await tester.drag(bubble, const Offset(-300, -100));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(bubble).dx, kChatBubbleEdgeGap);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(ChatBubbleOverlay.prefsSideKey), isFalse);
      expect(prefs.getDouble(ChatBubbleOverlay.prefsYKey), isNotNull);
    });

    testWidgets('khôi phục vị trí đã lưu', (tester) async {
      SharedPreferences.setMockInitialValues({
        ChatBubbleOverlay.prefsSideKey: false,
        ChatBubbleOverlay.prefsYKey: 0.0,
      });
      await _pump(tester, auth: _FakeAuth(true), chat: _FakeChat(0));
      final tl = tester.getTopLeft(find.byKey(const ValueKey('chat-bubble-body')));
      expect(tl.dx, kChatBubbleEdgeGap);
      expect(tl.dy, kChatBubbleTopGap); // không có status bar trong test
    });

    testWidgets('ẩn khi đang ở màn hình chat', (tester) async {
      await _pump(tester, auth: _FakeAuth(true), chat: _FakeChat(0));
      expect(find.byKey(const ValueKey('chat-bubble-body')), findsOneWidget);
      ChatBubbleVisibility.chatScreens.value = 1;
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('chat-bubble-body')), findsNothing);
    });
  });
}
