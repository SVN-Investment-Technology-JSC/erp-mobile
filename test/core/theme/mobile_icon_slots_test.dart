import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';
import 'package:power_quality_analysis/features/auth/presentation/providers/auth_provider.dart';
import 'package:power_quality_analysis/features/notifications/data/models/notification_models.dart';
import 'package:power_quality_analysis/features/chat/presentation/widgets/components/chat_internal_view.dart';
import 'package:power_quality_analysis/features/chat/data/models/chat_models.dart';
import 'package:power_quality_analysis/features/connect/data/connect_inbox_access.dart';
import 'package:power_quality_analysis/features/connect/presentation/connect_icon_names.dart';
import 'package:power_quality_analysis/features/connect/presentation/inbox/connect_staff_actions.dart';

import '../../features/connect/connect_test_support.dart';

/// Manifest giống `GET /api/platform/v1/brand/slots/manifest` của web, gán một icon vuông cho các vị trí [slots].
Map<String, Object?> _manifest(String hash, List<String> slots) => {
      'hash': hash,
      'slots': {
        for (final slot in slots)
          slot: {
            'slot': slot,
            'iconId': 'icon-a',
            'version': 1,
            'colorMode': 'mono',
            'model': {
              'viewBox': '0 0 24 24',
              'rootAttrs': {'fill': 'currentColor'},
              'defs': <Object>[],
              'children': [
                {
                  'tag': 'rect',
                  'attrs': {'x': 2, 'y': 2, 'width': 20, 'height': 20},
                },
              ],
            },
          },
      },
    };

/// Phiên chỉ có tài khoản KHÁCH (ERP Connect).
class _CustomerOnlyAuth extends AuthProvider {
  @override
  Future<void> init() async {}

  @override
  bool get isLoggedIn => false;

  @override
  bool get isCustomerSession => true;
}

int _hashSeq = 0;
void _assign(List<String> slots) => BrandSlotService.instance.debugUseManifest(_manifest('h${_hashSeq++}', slots));

void main() {
  group('danh sách vị trí icon mobile khớp web', () {
    final json = jsonDecode(File('tool/mobile-icon-slots.json').readAsStringSync()) as Map<String, dynamic>;
    final slots = (json['slots'] as List).cast<Map<String, dynamic>>();

    test('bản chép tool/mobile-icon-slots.json (từ web) trùng đúng hằng số MobileIconSlots', () {
      expect(json['version'], 1);
      final mobile = {for (final s in slots) if (s['kind'] == 'mobile') s['id'] as String};
      final shared = {for (final s in slots) if (s['kind'] == 'shared') s['id'] as String};
      expect(MobileIconSlots.mobileOnly, mobile);
      expect(MobileIconSlots.shared, shared);
      expect(MobileIconSlots.all.length, slots.length);
      for (final id in MobileIconSlots.mobileOnly) {
        expect(id.startsWith('mobile.'), isTrue, reason: id);
      }
    });

    final definition = File('lib/core/theme/web_theme/mobile_icon_slots.dart').readAsStringSync();
    final constants = {
      for (final m in RegExp(r"static const (\w+) = '([^']+)';").allMatches(definition)) m.group(1)!: m.group(2)!,
    };
    final code = <String, String>{
      for (final f in Directory('lib').listSync(recursive: true).whereType<File>())
        if (f.path.endsWith('.dart') && !f.path.endsWith('mobile_icon_slots.dart')) f.path: f.readAsStringSync(),
    };

    test('mọi vị trí trong danh sách đều được vẽ ở đâu đó trong app (không có vị trí "chết" trên web)', () {
      final moduleBlock = definition.substring(definition.indexOf('_moduleSlots = {'));
      final unused = [
        for (final e in constants.entries)
          if (!MobileIconSlots.retired.contains(e.value) &&
              !MobileIconSlots.notOnPhone.contains(e.value) &&
              !code.values.any((src) => src.contains('MobileIconSlots.${e.key}')) &&
              !moduleBlock.contains(': ${e.key},'))
            e.value,
      ];
      expect(unused, isEmpty);
      // Mã đã nghỉ / mã web không có nút trên điện thoại: còn khai nhưng không chỗ nào vẽ.
      for (final id in {...MobileIconSlots.retired, ...MobileIconSlots.notOnPhone}) {
        final name = constants.entries.firstWhere((e) => e.value == id).key;
        expect(code.values.any((src) => src.contains('MobileIconSlots.$name')), isFalse, reason: id);
      }
    });

    test('code chỉ dùng mã vị trí qua MobileIconSlots, không viết tay chuỗi mã vị trí', () {
      final literal = RegExp(r"""(?:slot:\s*|'slot':\s*|BrandSlotIcon\.lucide\(\s*|svgFor\(\s*)'([a-z][a-z0-9_.-]+)'""");
      final bad = <String>[];
      code.forEach((path, src) {
        for (final m in literal.allMatches(src)) {
          final id = m.group(1)!;
          bad.add('$path: $id');
        }
      });
      expect(bad, isEmpty);
    });
  });

  group('BrandSlotIcon', () {
    tearDown(() => _assign(const []));

    Widget host(Widget child) => MaterialApp(home: Scaffold(body: Center(child: child)));

    testWidgets('web chưa gán icon: vẽ icon Lucide sẵn có, không đổi giao diện', (tester) async {
      _assign(const []);
      await tester.pumpWidget(host(BrandSlotIcon.lucide(MobileIconSlots.hrmPunch, LucideIcons.fingerprint, size: 30, color: Colors.red)));
      final icon = tester.widget<Icon>(find.byType(Icon));
      expect(icon.icon, LucideIcons.fingerprint);
      expect(icon.size, 30);
      expect(icon.color, Colors.red);
      expect(find.byType(SvgPicture), findsNothing);
    });

    testWidgets('slot null: luôn vẽ icon sẵn có', (tester) async {
      _assign(const [MobileIconSlots.hrmPunch]);
      await tester.pumpWidget(host(BrandSlotIcon.lucide(null, LucideIcons.house)));
      expect(find.byIcon(LucideIcons.house), findsOneWidget);
      expect(find.byType(SvgPicture), findsNothing);
    });

    testWidgets('web gán icon: vẽ SVG của web, tự vẽ lại khi manifest đổi (gán / bỏ gán)', (tester) async {
      _assign(const []);
      await tester.pumpWidget(host(BrandSlotIcon.lucide(MobileIconSlots.chatWork, LucideIcons.briefcase, size: 16)));
      expect(find.byIcon(LucideIcons.briefcase), findsOneWidget);

      _assign(const [MobileIconSlots.chatWork]);
      await tester.pump();
      expect(find.byType(SvgPicture), findsOneWidget);
      expect(find.byIcon(LucideIcons.briefcase), findsNothing);
      final svg = tester.getSize(find.byType(SvgPicture));
      expect(svg, const Size(16, 16));

      _assign(const []);
      await tester.pump();
      expect(find.byIcon(LucideIcons.briefcase), findsOneWidget);
    });

    testWidgets('ô ảnh (BrandAssetTile) chỉ đổi theo đúng vị trí của nó, không theo tên ảnh', (tester) async {
      _assign(const ['nav.users']);
      await tester.pumpWidget(host(const BrandAssetTile(
        slot: MobileIconSlots.crmCustomers,
        asset: 'assets/images/icons/nav_users.png',
        size: 54,
        fallback: Icon(LucideIcons.users),
      )));
      expect(find.byType(SvgPicture), findsNothing, reason: 'trước đây ảnh nav_users.png tự ăn theo vị trí nav.users');

      _assign(const [MobileIconSlots.crmCustomers]);
      await tester.pump();
      expect(find.byType(SvgPicture), findsOneWidget);
    });
  });

  group('tải manifest', () {
    test('máy chỉ có phiên KHÁCH vẫn tải manifest (đọc công khai), không qua máy khách API ERP (bị chặn ở phiên khách)', () async {
      final previous = AuthProvider.instance;
      _CustomerOnlyAuth();
      addTearDown(() => AuthProvider.instance = previous);
      final service = BrandSlotService.forTest();
      var calls = 0;
      service.fetcher = (etag) async {
        calls++;
        return (200, _manifest('hc', const [MobileIconSlots.connectPortalCall]), '"hc"');
      };
      await service.refresh(force: true);
      expect(calls, 1);
      expect(service.svgFor(MobileIconSlots.connectPortalCall), isNotNull);
      final client = service.debugClientForCurrentSession();
      expect(client.options.baseUrl, AuthProvider.authBaseUrl, reason: 'manifest chung toàn nền tảng, lấy ở máy chủ ERP');
      expect(client.interceptors.whereType<InterceptorsWrapper>(), isEmpty, reason: 'không kèm cookie / lớp chặn của API ERP');
    });
  });

  group('BrandSlotIcon.lucide không truyền size', () {
    tearDown(() => _assign(const []));

    testWidgets('lấy cỡ icon của theme như Icon (nút, chip…), cả khi web đã gán icon', (tester) async {
      _assign(const []);
      Widget host(Widget child) => MaterialApp(home: Scaffold(body: Center(child: IconTheme(data: const IconThemeData(size: 18), child: child))));
      await tester.pumpWidget(host(BrandSlotIcon.lucide(MobileIconSlots.chatComposerSend, LucideIcons.send)));
      expect(tester.getSize(find.byIcon(LucideIcons.send)), const Size(18, 18));
      _assign(const [MobileIconSlots.chatComposerSend]);
      await tester.pump();
      expect(tester.getSize(find.byType(SvgPicture)), const Size(18, 18));
    });
  });

  test('tên icon Connect: sự kiện nhóm / RSVP / thẻ khác có vị trí riêng', () {
    expect(connectNamedSlot('package'), MobileIconSlots.connectCardOrder);
    expect(connectNamedSlot('paperclip'), MobileIconSlots.connectCardOther);
    expect(connectCardSlotByName('paperclip'), MobileIconSlots.connectCardOther);
    expect(connectNamedSlot('cake'), MobileIconSlots.connectGroupEventBirthday);
    expect(connectNamedSlot('handshake'), MobileIconSlots.connectGroupEventMeetup);
    expect(connectNamedSlot('utensils'), MobileIconSlots.connectGroupEventParty);
    expect(connectNamedSlot('plane'), MobileIconSlots.connectGroupEventTravel);
    expect(connectNamedSlot('calendar'), MobileIconSlots.connectGroupEventOther);
    expect(connectNamedSlot('thumbs-up'), MobileIconSlots.connectGroupRsvpYes);
    expect(connectNamedSlot('help-circle'), MobileIconSlots.connectGroupRsvpMaybe);
    expect(connectNamedSlot('thumbs-down'), MobileIconSlots.connectGroupRsvpNo);
    expect(connectNamedSlot('party-popper'), MobileIconSlots.connectGroupEventCelebrate, reason: 'icon chúc mừng (web đăng ký 02/01/2027)');
    expect(connectNamedSlot('rocket'), isNull);
    expect(connectNamedSlot(null), isNull);
  });

  test('nhóm thông báo Kinh doanh (crm) và Ứng dụng di động (app) như web, không còn gộp vào Nhân sự', () {
    expect(NotificationModule.fromString('crm'), NotificationModule.crm);
    expect(NotificationModule.crm.slot, MobileIconSlots.notificationCrm);
    expect(NotificationModule.crm.icon, LucideIcons.handshake);
    expect(NotificationModule.crm.displayName, 'Kinh doanh');
    expect(NotificationModule.fromString('app'), NotificationModule.app);
    expect(NotificationModule.app.slot, MobileIconSlots.notificationApp);
    expect(NotificationModule.app.icon, LucideIcons.smartphone);
    expect(NotificationModule.app.displayName, 'Ứng dụng di động');
    expect(NotificationModule.fromString('la'), NotificationModule.hrm);
  });

  group('tab Khách hàng của khung Chat (mục Khách hàng ở màn hình chính đã bỏ)', () {
    connectTestSetUpAll();

    setUp(() async {
      await setUpConnectEnv();
      ConnectInboxAccess.resetCache();
    });
    tearDown(() => _assign(const []));

    Finder svgIn(Finder f) => find.descendant(of: f, matching: find.byType(SvgPicture));

    testWidgets('"Danh bạ khách" (nút ⋯) và nút Mời khách giữ icon Lucide; web gán mobile.connect.customers / connect.action.invite thì đổi sang icon web', (tester) async {
      _assign(const []);
      await setScreen(tester, width: 400, height: 900);
      await pumpStaffCustomers(tester, TestAuth(staff: true, grants: {'connect.inbox.view', 'connect.invite.manage'}));
      final invite = find.byKey(const Key('chatInviteCustomerButton'));
      expect(svgIn(invite), findsNothing);
      expect(find.descendant(of: invite, matching: find.byIcon(LucideIcons.userPlus)), findsOneWidget);
      await tester.tap(find.byKey(const Key('customerToolsButton')));
      await settle(tester);
      final directory = find.byKey(const Key('customerTool_directory'));
      expect(find.descendant(of: directory, matching: find.byIcon(LucideIcons.bookUser)), findsOneWidget);
      expect(svgIn(directory), findsNothing);

      _assign(const [MobileIconSlots.connectCustomers, MobileIconSlots.connectInvite]);
      await tester.pump();
      expect(svgIn(invite), findsNothing, reason: 'mã cũ mobile.connect.invite không còn vẽ');
      _assign(const [MobileIconSlots.connectCustomers, MobileIconSlots.connectActionInvite]);
      await tester.pump();
      expect(svgIn(directory), findsOneWidget);
      expect(find.descendant(of: directory, matching: find.byIcon(LucideIcons.bookUser)), findsNothing);
      expect(svgIn(invite), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('vị trí icon ERP Connect (danh sách chung web / mobile / trợ lý)', () {
    connectTestSetUpAll();
    setUp(() async {
      await setUpConnectEnv();
      ConnectInboxAccess.resetCache();
    });
    tearDown(() => _assign(const []));

    Finder svgIn(Finder f) => find.descendant(of: f, matching: find.byType(SvgPicture));
    Finder iconIn(Finder f, IconData i) => find.descendant(of: f, matching: find.byIcon(i));

    testWidgets('bộ lọc danh sách khách: mặc định icon Lucide, web gán connect.inbox.* thì đổi', (tester) async {
      _assign(const []);
      await setScreen(tester, width: 420, height: 900);
      await pumpStaffCustomers(tester, TestAuth(staff: true, grants: {'connect.inbox.view', 'connect.inbox.manage'}));
      final chips = {
        'mine': LucideIcons.user,
        'waiting': LucideIcons.inbox,
        'done': LucideIcons.circleCheck,
      };
      // Chat với khách là riêng tư (01/01/2027): không còn bộ lọc "Tất cả".
      expect(find.byKey(const Key('customerScope_all')), findsNothing);
      for (final e in chips.entries) {
        final chip = find.byKey(Key('customerScope_${e.key}'));
        expect(iconIn(chip, e.value), findsOneWidget, reason: e.key);
        expect(svgIn(chip), findsNothing);
      }
      _assign(const [MobileIconSlots.connectInboxWaiting, MobileIconSlots.connectInboxDone]);
      await tester.pump();
      expect(svgIn(find.byKey(const Key('customerScope_waiting'))), findsOneWidget);
      expect(svgIn(find.byKey(const Key('customerScope_done'))), findsOneWidget);
      expect(svgIn(find.byKey(const Key('customerScope_mine'))), findsNothing, reason: 'chỉ đổi đúng vị trí được gán');
      expect(tester.takeException(), isNull);
    });

    test('thao tác nhân viên + thẻ ERP: đúng mã vị trí của danh sách chung', () {
      expect(connectStaffActionSlot(ConnectStaffAction.share), 'connect.action.handover');
      expect(connectStaffActionSlot(ConnectStaffAction.assign), 'connect.action.transfer');
      expect(connectStaffActionSlot(ConnectStaffAction.createGroup), 'connect.action.create-group');
      expect(connectStaffActionSlot(ConnectStaffAction.reentry), 'connect.action.relink');
      expect(connectCardSlotByName('package'), 'connect.card.order');
      expect(connectCardSlotByName('bar-chart-3'), 'connect.card.receivable');
      expect(connectCardSlotByName('headphones'), 'connect.card.incident');
      expect(connectCardSlotByName('cake'), isNull, reason: 'icon sự kiện nhóm không phải thẻ');
    });

    testWidgets('icon thẻ ERP theo tên: mặc định Lucide, web gán connect.card.order thì đổi', (tester) async {
      _assign(const []);
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: Row(children: [connectNamedIcon('package', key: const Key('k'))!]))));
      expect(find.byIcon(LucideIcons.package), findsOneWidget);
      _assign(const [MobileIconSlots.connectCardOrder]);
      await tester.pump();
      expect(find.byIcon(LucideIcons.package), findsNothing);
      expect(find.byType(SvgPicture), findsOneWidget);
    });
  });
  group('nhóm chung công ty (connect.group.company)', () {
    connectTestSetUpAll();
    setUp(() async {
      await setUpConnectEnv();
      ConnectInboxAccess.resetCache();
    });
    tearDown(() => _assign(const []));

    for (final scale in [1.0, 1.3]) {
      testWidgets('thẻ nhóm chung đầu danh sách: icon toà nhà mặc định, web gán thì đổi; không tràn 320px chữ ${scale}x', (tester) async {
        _assign(const []);
        await setScreen(tester, width: 320, height: 800);
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        final company = ChatConversation(id: 'g-all', kind: 'group', title: 'Nhóm chung toàn công ty SAVINA', createdAt: '2026-11-01T00:00:00Z', companyWide: true, memberCount: 42);
        await tester.pumpWidget(wrapApp(auth: TestAuth(staff: true), chat: SeededChatProvider(seededConversations: [company]), home: const Scaffold(body: ChatInternalView())));
        await settle(tester);
        expect(tester.takeException(), isNull);
        expect(find.byIcon(LucideIcons.building2), findsOneWidget);
        _assign(const [MobileIconSlots.connectGroupCompany]);
        await tester.pump();
        expect(find.byIcon(LucideIcons.building2), findsNothing);
        expect(find.byType(SvgPicture), findsWidgets);
        expect(tester.takeException(), isNull);
      });
    }
  });
}
