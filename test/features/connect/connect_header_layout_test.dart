// Thanh đầu khung chat phần khách hàng: chỉ ảnh + tên (+ dòng phụ) + Gọi + Video + "⋯"; tên / công ty không mất chữ ở 320–430 px với
// chữ 1.0 / 1.3 / 1.5x (đo bằng font thật Be Vietnam Pro như máy thật, không dùng font ô vuông của test).
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/features/auth/presentation/providers/auth_provider.dart';
import 'package:power_quality_analysis/features/chat/presentation/providers/chat_provider.dart';
import 'package:power_quality_analysis/features/connect/data/connect_services.dart';
import 'package:power_quality_analysis/features/connect/data/mock/mock_connect_backend.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_models.dart';
import 'package:power_quality_analysis/features/connect/presentation/inbox/connect_staff_thread.dart';
import 'package:power_quality_analysis/features/connect/presentation/shell/customer_shell.dart';
import 'package:provider/provider.dart';

import 'connect_test_support.dart';

const _customer = 'ANH THỌ KHÁCH DEMO';
const _company = 'Công ty CP Năng lượng SAVINA';

Future<void> _loadFonts() async {
  Future<ByteData> file(String path) async => ByteData.sublistView(await File(path).readAsBytes());
  final vn = FontLoader('BeVietnamPro');
  for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    vn.addFont(file('assets/fonts/BeVietnamPro-$w.ttf'));
  }
  await vn.load();
}

Widget _app(AuthProvider auth, Widget home) => MultiProvider(
  key: UniqueKey(),
  providers: [
    ChangeNotifierProvider<AuthProvider>.value(value: auth),
    ChangeNotifierProvider<ChatProvider>.value(value: FakeChatProvider()),
    ChangeNotifierProvider<AppI18n>.value(value: AppI18n.instance),
  ],
  child: MaterialApp(theme: ThemeData(useMaterial3: true, fontFamily: 'BeVietnamPro'), home: home),
);

RenderParagraph _para(WidgetTester tester, String key) => tester.renderObject<RenderParagraph>(find.byKey(Key(key)));

void main() {
  connectTestSetUpAll();
  setUpAll(_loadFonts);
  setUp(() {
    const recorder = MethodChannel('com.llfbandit.record/messages');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(recorder, (_) async => null);
  });

  for (final w in [320.0, 360.0, 390.0, 430.0]) {
    for (final scale in [1.0, 1.3, 1.5]) {
      testWidgets('nhân viên, hội thoại khách ${w.toInt()}px chữ ${scale}x: thanh đầu chỉ Gọi + Video + ⋯, tên khách đủ, không tràn', (tester) async {
        final b = await setUpConnectEnv();
        final t = b.tenant('demo');
        t.conversations['conv-direct'] = t.conversations['conv-direct']!.copyWith(title: _customer);
        t.inbox['conv-direct'] = ConnectInboxItem(
          conversation: t.conversations['conv-direct']!,
          status: ConnectInboxStatus.open,
          assigneeId: MockConnectBackend.staffId,
          assigneeName: 'Hồ Thọ',
          customer: const ConnectCustomerInfo(id: 'cust-1', displayName: _customer, canShare: true),
        );
        attachFakeCalls(me: MockConnectBackend.staffId, customer: false);
        await setScreen(tester, width: w, height: 700);
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        final item = await ConnectServices.instance.inbox.conversation('conv-direct');
        await tester.pumpWidget(_app(
          TestAuth(staff: true, grants: {'connect.inbox.view', 'connect.inbox.manage'}),
          Builder(builder: (ctx) => Scaffold(body: Center(child: TextButton(key: const Key('go'), onPressed: () => openConnectStaffThread(ctx, item), child: const Text('go'))))),
        ));
        await tester.tap(find.byKey(const Key('go')));
        await settle(tester, frames: 12);
        expect(tester.takeException(), isNull);
        expect(find.byKey(const Key('connectCallAudio')), findsOneWidget);
        expect(find.byKey(const Key('connectCallVideo')), findsOneWidget);
        expect(find.byKey(const Key('chatToolsMenu')), findsOneWidget);
        expect(find.byKey(const Key('inboxDetailButton')), findsNothing, reason: 'Thông tin khách nằm trong ⋯');
        expect(find.byKey(const Key('caseFinish')), findsOneWidget);
        if (w >= 360 && scale <= 1.3) expect(_para(tester, 'chatThreadTitle').didExceedMaxLines, isFalse, reason: 'tên khách hiện đủ');
        for (final k in ['connectCallAudio', 'connectCallVideo']) {
          expect(tester.getSize(find.byKey(Key(k))).width, greaterThanOrEqualTo(40), reason: 'cỡ chạm ≥ 40');
        }
        await tapChatTool(tester, 'chatTools-info', frames: 12);
        expect(find.text('connect.inbox.info.title'.tr()), findsWidgets, reason: '⋯ › Thông tin khách');
      });

      testWidgets('khách ${w.toInt()}px chữ ${scale}x: tên nhân viên + tên công ty đủ, nút Tuỳ chọn (kiểu Zalo, không ⋯), không tràn', (tester) async {
        final b = await setUpConnectEnv();
        final t = b.tenant('demo');
        final d = t.conversations['conv-direct']!;
        // Máy chủ đặt sẵn `title` = tên người phụ trách (docs/connect-chat-nhu-zalo.md mục 2).
        t.conversations['conv-direct'] = d.copyWith(title: 'Hồ Thọ', participants: [
          for (final p in d.participants) p.id == MockConnectBackend.staffId ? ConnectParticipant(id: p.id, displayName: 'Hồ Thọ', isStaff: true, role: p.role) : p,
        ]);
        attachFakeCalls(me: 'cust-1');
        await setScreen(tester, width: w, height: 700);
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        final auth = TestAuth();
        await auth.addWalletSession(const CustomerSession(accountId: 'cust-1', displayName: 'Phạm Quốc Khách', tenantCode: 'demo', tenantName: _company, accessToken: 'tok'));
        await tester.pumpWidget(_app(auth, const CustomerShell()));
        await settle(tester, frames: 10);
        await tester.tap(find.descendant(of: find.byKey(const Key('customerThreads')), matching: find.text('Hồ Thọ')).first);
        await settle(tester, frames: 12);
        expect(tester.takeException(), isNull);
        expect(find.byKey(const Key('connectCallAudio')), findsOneWidget);
        expect(find.byKey(const Key('chatThreadOptions')), findsOneWidget, reason: 'nút danh sách mở màn Tuỳ chọn');
        expect(find.byKey(const Key('chatToolsMenu')), findsNothing, reason: 'kiểu Zalo: không menu ⋯ ở thanh đầu');
        expect(find.byKey(const Key('connectMeetingHeader')), findsNothing, reason: 'Họp online không còn trên thanh đầu');
        if (w >= 360 && scale <= 1.3) {
          expect(_para(tester, 'chatThreadTitle').didExceedMaxLines, isFalse, reason: 'tên nhân viên hiện đủ');
          final sub = _para(tester, 'chatThreadSubtitle');
          final company = TextPainter(text: TextSpan(text: _company, style: sub.text.style), maxLines: sub.maxLines, textDirection: TextDirection.ltr, textScaler: sub.textScaler)
            ..layout(maxWidth: sub.size.width);
          expect(company.didExceedMaxLines, isFalse, reason: 'tên công ty hiện đủ trong dòng phụ');
          company.dispose();
        }
      });
    }
  }
}
