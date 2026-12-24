import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/permissions/hrm_permissions.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';
import 'package:power_quality_analysis/features/chat/presentation/widgets/components/chat_internal_view.dart';
import 'package:power_quality_analysis/features/chat/data/models/chat_models.dart';
import 'package:power_quality_analysis/features/auth/data/models/platform_models.dart';
import 'package:power_quality_analysis/features/connect/data/connect_inbox_access.dart';
import 'package:power_quality_analysis/features/home/presentation/widgets/components/home_mobile_modules_view.dart';
import 'package:provider/provider.dart';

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
          if (!code.values.any((src) => src.contains('MobileIconSlots.${e.key}')) && !moduleBlock.contains(': ${e.key},'))
            e.value,
      ];
      expect(unused, isEmpty);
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

  group('Menu phân hệ', () {
    connectTestSetUpAll();

    setUp(() async {
      await setUpConnectEnv();
      ConnectInboxAccess.resetCache();
    });
    tearDown(() => _assign(const []));

    Future<void> pumpHome(WidgetTester tester) async {
      await setScreen(tester, width: 400, height: 1400);
      await tester.pumpWidget(wrapApp(
        auth: TestAuth(staff: true, grants: {'connect.inbox.view'}),
        home: ChangeNotifierProvider<HrmCapabilities>.value(
          value: HrmCapabilities.instance,
          child: Scaffold(
            body: HomeMobileModulesView(
              modules: [ModuleCatalogItem(key: 'calendar', name: 'Lịch', description: '', launchUrl: '', version: '1', entitlementStatus: 'active')],
              onSelectOrgChart: () {},
              onOpenModule: (_) {},
            ),
          ),
        ),
      ));
      await settle(tester, frames: 15);
    }

    Finder tileSvg(String label) => find.descendant(
          of: find.ancestor(of: find.text(label), matching: find.byType(InkWell)).first,
          matching: find.byType(SvgPicture),
        );

    testWidgets('ô "Danh bạ khách" giữ icon Lucide; web gán vị trí mobile.connect.customers thì ô đổi sang icon web', (tester) async {
      _assign(const []);
      await pumpHome(tester);
      expect(find.text('Danh bạ khách'), findsOneWidget);
      expect(tileSvg('Danh bạ khách'), findsNothing);
      expect(find.byIcon(LucideIcons.bookUser), findsOneWidget);

      _assign(const [MobileIconSlots.connectCustomers]);
      await tester.pump();
      expect(tileSvg('Danh bạ khách'), findsOneWidget);
      expect(find.byIcon(LucideIcons.bookUser), findsNothing);
      expect(tester.takeException(), isNull);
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
