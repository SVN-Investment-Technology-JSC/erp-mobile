import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/connect/data/api/connect_realtime.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_models.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_repositories.dart';
import 'package:power_quality_analysis/features/connect/personal/presentation/personal_contacts.dart';
import 'package:power_quality_analysis/features/connect/presentation/customer/cx_theme.dart';
import 'package:power_quality_analysis/features/connect/presentation/shell/customer_inbox_controller.dart';
import 'package:power_quality_analysis/features/connect/presentation/w3/connect_group_events.dart';

import 'connect_test_support.dart';
import 'personal_test_support.dart';

/// Nguồn chat của một doanh nghiệp: đếm lần tải danh sách, điều khiển được tín hiệu realtime và trạng thái socket.
class _Repo implements ConnectChatRepository, ConnectLiveSource {
  _Repo(this.code, {bool hasSocket = true}) : _live = hasSocket ? ValueNotifier<bool>(false) : null;
  final String code;
  final ValueNotifier<bool>? _live;
  final events$ = StreamController<ConnectEvent>.broadcast();
  int loads = 0;

  @override
  ValueListenable<bool>? get live => _live;

  set up(bool v) => _live!.value = v;

  @override
  Stream<ConnectEvent> events() => events$.stream;

  @override
  Future<List<ConnectConversation>> listConversations() async {
    loads++;
    return [ConnectConversation(id: 'c-$code', kind: ConnectConversationKind.direct, title: code, participants: const [], unreadCount: loads)];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

CustomerSession _s(String code) => CustomerSession(tenantCode: code, tenantName: code.toUpperCase(), accountId: 'me-$code', displayName: 'Tôi', accessToken: 't-$code');

void main() {
  connectTestSetUpAll();

  ({CustomerInboxController c, Map<String, _Repo> repos}) make({bool sockets = true}) {
    final repos = {'a': _Repo('a', hasSocket: sockets), 'b': _Repo('b', hasSocket: sockets)};
    final c = CustomerInboxController(wallet: () => [_s('a'), _s('b')], repositoryFor: (code) => repos[code]!, pollInterval: const Duration(seconds: 45));
    return (c: c, repos: repos);
  }

  testWidgets('tín hiệu realtime của doanh nghiệp A chỉ tải lại A (B giữ nguyên danh sách đã có)', (tester) async {
    {
      final m = make();
      m.c.start();
      await tester.pump();
      expect((m.repos['a']!.loads, m.repos['b']!.loads), (1, 1));
      m.repos['a']!.events$.add(const ConnectEvent(ConnectEventKind.message, conversationId: 'c-a'));
      m.repos['a']!.events$.add(const ConnectEvent(ConnectEventKind.conversation, conversationId: 'c-a'));
      await tester.pump(const Duration(milliseconds: 300));
      expect((m.repos['a']!.loads, m.repos['b']!.loads), (2, 1), reason: 'gom trong 250 ms, chỉ A');
      expect(m.c.items.length, 2, reason: 'hội thoại của B vẫn còn');
      expect(m.c.unreadTotal, 2 + 1);
      m.repos['a']!.events$.add(const ConnectEvent(ConnectEventKind.typing, conversationId: 'c-a', typing: true));
      await tester.pump(const Duration(milliseconds: 300));
      expect(m.repos['a']!.loads, 2, reason: 'đang nhập không tải lại');
      m.c.dispose();
    }
  });

  testWidgets('socket mọi doanh nghiệp đang nối: không hỏi định kỳ; một socket rớt: hỏi lại, giãn dần 45 s → 90 s → 180 s', (tester) async {
    {
      final m = make();
      m.c.start();
      await tester.pump();
      expect(m.c.polling, isTrue, reason: 'socket chưa nối');
      m.repos['a']!.up = true;
      expect(m.c.polling, isTrue, reason: 'B chưa nối');
      m.repos['b']!.up = true;
      expect((m.c.realtimeUp, m.c.polling), (true, false));
      await tester.pump(const Duration(minutes: 10));
      expect((m.repos['a']!.loads, m.repos['b']!.loads), (1, 1), reason: 'không hỏi định kỳ khi realtime nối');

      m.repos['b']!.up = false;
      expect(m.c.polling, isTrue);
      int loadsOfB() => m.repos['b']!.loads;
      await tester.pump(const Duration(seconds: 46));
      expect(loadsOfB(), 2, reason: 'lần đầu sau 45 s');
      await tester.pump(const Duration(seconds: 88));
      expect(loadsOfB(), 2, reason: 'lần hai phải chờ 90 s');
      await tester.pump(const Duration(seconds: 2));
      expect(loadsOfB(), 3);
      await tester.pump(const Duration(seconds: 181));
      expect(loadsOfB(), 4, reason: 'lần ba sau 180 s');

      m.repos['b']!.up = true;
      expect(m.c.polling, isFalse, reason: 'nối lại: thôi hỏi định kỳ');
      await tester.pump(const Duration(minutes: 10));
      expect(loadsOfB(), 4);
      m.c.dispose();
    }
  });

  testWidgets('nguồn không có socket (bản giả, cầu nối): vẫn hỏi định kỳ như cũ', (tester) async {
    {
      final m = make(sockets: false);
      m.c.start();
      await tester.pump();
      expect(m.c.polling, isTrue);
      await tester.pump(const Duration(seconds: 46));
      expect(m.repos['a']!.loads, 2);
      m.c.dispose();
    }
  });

  testWidgets('số chưa đọc / nhóm cá nhân chỉ báo khi đổi', (tester) async {
    {
      final m = make();
      var unreadHits = 0;
      var groupHits = 0;
      m.c.unreadListenable.addListener(() => unreadHits++);
      m.c.personalGroupsListenable.addListener(() => groupHits++);
      m.c.start();
      await tester.pump();
      expect(m.c.unreadListenable.value, 2);
      expect(unreadHits, 1);
      m.c.search('x');
      expect(unreadHits, 1, reason: 'tìm không đổi số');
      expect(groupHits, 0, reason: 'không có nhóm cá nhân');
      m.c.dispose();
    }
  });

  test('ConnectRealtime.live: nối → true, rớt → false, huỷ nghe → false', () async {
    final sockets = <_FakeSocket>[];
    final rt = ConnectRealtime(
      tokenProvider: () => 'tok',
      socketFactory: (url, token) {
        final s = _FakeSocket();
        sockets.add(s);
        return s;
      },
    );
    final sub = rt.stream().listen((_) {});
    expect(rt.live.value, isFalse);
    sockets.single.fireConnect();
    expect(rt.live.value, isTrue);
    sockets.single.fireDisconnect('transport close');
    expect(rt.live.value, isFalse);
    sockets.single.fireConnect();
    expect(rt.live.value, isTrue);
    await sub.cancel();
    expect(rt.live.value, isFalse);
  });

  testWidgets('AuthProvider: số chưa đọc đổi không báo mọi người nghe (chỉ customerUnreadListenable); số như cũ thì im', (tester) async {
    await setUpConnectEnv();
    final auth = TestAuth();
    await auth.addWalletSession(kTestSession);
    var all = 0;
    var unread = 0;
    auth.addListener(() => all++);
    auth.customerUnreadListenable.addListener(() => unread++);
    await auth.updateCustomerWallet(unread: {'demo': 3});
    expect((all, unread, auth.customerUnread['demo']), (0, 1, 3));
    await auth.updateCustomerWallet(unread: {'demo': 3});
    expect(unread, 1, reason: 'không đổi thì không báo');
    await auth.updateCustomerWallet(unread: {'demo': 0});
    expect((all, unread), (0, 2));
  });

  test('thẻ sự kiện nhóm: MỘT hẹn giờ chung cho mọi thẻ, dừng khi hết thẻ', () {
    var a = 0;
    var b = 0;
    void ta() => a++;
    void tb() => b++;
    expect(ConnectEventCardTicker.running, isFalse);
    ConnectEventCardTicker.add(ta);
    ConnectEventCardTicker.add(tb);
    expect((ConnectEventCardTicker.listeners, ConnectEventCardTicker.running), (2, true));
    ConnectEventCardTicker.remove(ta);
    expect(ConnectEventCardTicker.running, isTrue);
    ConnectEventCardTicker.remove(tb);
    expect((ConnectEventCardTicker.listeners, ConnectEventCardTicker.running), (0, false));
    expect((a, b), (0, 0));
  });

  testWidgets('ảnh nhỏ giải mã đúng cỡ hiện (cacheWidth / cacheHeight theo mật độ điểm ảnh)', (tester) async {
    await setScreen(tester, width: 360, height: 640);
    tester.view.devicePixelRatio = 3;
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: CxAvatar(seed: 'x', name: 'Lan', imageUrl: 'https://img.test/a.jpg', size: 40))));
    final img = tester.widget<Image>(find.byType(Image));
    final provider = img.image as ResizeImage;
    expect((provider.width, provider.height), (120, 120));
  });

  testWidgets('Danh bạ 400 người: chỉ dựng các dòng đang thấy', (tester) async {
    final backend = await setUpConnectEnv();
    final p = personalTestController(backend);
    p.server.reply('GET /api/connect/v1/personal/friends', {
      'friends': [for (var i = 0; i < 400; i++) {'id': 'pa-$i', 'displayName': 'Bạn ${i.toString().padLeft(3, '0')}'}],
      'incoming': <Object>[],
      'outgoing': <Object>[],
      'blocked': <Object>[],
    });
    await setScreen(tester, width: 360, height: 640);
    await tester.runAsync(() async {
      await p.controller.ensureSession();
      await p.controller.loadFriends();
    });
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: PersonalContactsView(controller: p.controller, onOpenChat: (_, _) async {}, syncContacts: false))));
    await settle(tester);
    expect(find.byKey(const Key('contactRow_pa-0')), findsOneWidget);
    expect(find.byKey(const Key('contactRow_pa-399')), findsNothing, reason: 'dòng cuối chưa dựng');
    expect(find.byType(InkWell).evaluate().length, lessThan(40));
    await tester.scrollUntilVisible(find.byKey(const Key('contactRow_pa-399')), 800, scrollable: find.byType(Scrollable).first);
    expect(find.byKey(const Key('contactRow_pa-399')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

class _FakeSocket implements ConnectRealtimeSocket {
  void Function()? _onConnect;
  void Function(String? reason)? _onDisconnect;
  bool _connected = false;

  void fireConnect() {
    _connected = true;
    _onConnect?.call();
  }

  void fireDisconnect(String reason) {
    _connected = false;
    _onDisconnect?.call(reason);
  }

  @override
  bool get connected => _connected;
  @override
  void connect() {}
  @override
  void dispose() {}
  @override
  void emit(String event, Object data) {}
  @override
  void on(String event, void Function(dynamic data) handler) {}
  @override
  void onConnect(void Function() handler) => _onConnect = handler;
  @override
  void onConnectError(void Function(Object? error) handler) {}
  @override
  void onDisconnect(void Function(String? reason) handler) => _onDisconnect = handler;
}
