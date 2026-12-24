// web_theme_codemod: bỏ qua tệp — test so mã màu thật của theme công ty (không phải màu vẽ trong app).
// Màn khách ERP Connect theo MÀU ERP CỦA TỪNG DOANH NGHIỆP (portal `theme.vars`): mặc định ERP khi chưa biết doanh nghiệp / vùng Cá nhân /
// máy chủ cũ, đổi màu khi vào / chuyển doanh nghiệp, ô logo mỗi doanh nghiệp một màu, phía nhân viên giữ theme nhân viên.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/theme/web_theme/connect_customer_palette.dart';
import 'package:power_quality_analysis/core/theme/web_theme/ep_color.dart';
import 'package:power_quality_analysis/features/chat/presentation/screens/chat_thread_screen.dart';
import 'package:power_quality_analysis/features/connect/data/connect_brand_themes.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_account_models.dart';
import 'package:power_quality_analysis/features/connect/call/connect_call_colors.dart';
import 'package:power_quality_analysis/features/connect/presentation/crm/connect_cx_colors.dart';
import 'package:power_quality_analysis/features/connect/presentation/shell/customer_shell.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'connect_test_support.dart';

/// `theme.vars` của SAVINA (công ty đã chỉnh giao diện: màu nhấn xanh nhạt) như máy chủ gửi.
const Map<String, String> kSavinaVars = {
  '--ept-accent': '#8eceff',
  '--ept-accent-strong': '#7db5e0',
  '--ept-primary-50': '#f6fbff',
  '--ept-primary-100': '#edf7ff',
  '--ept-primary-200': '#dbefff',
  '--ept-primary-700': '#6694b8',
  '--ept-primary-900': '#395266',
  '--ept-info-50': '#ebf1f6',
  '--ept-info-500': '#004f8b',
  '--ept-info-600': '#00467a',
  '--ept-info-700': '#003964',
  '--ept-link': '#003964',
  '--ept-bg': '#eef6fb',
  '--ept-border': '#def4ff',
  '--ept-border-strong': '#e5eef5',
  '--ept-text-sub': '#0b77c8',
  '--ept-text-muted': '#0b77c8',
};

int _argb(Color c) => c.toARGB32();

Color _pill(WidgetTester tester, String tab) =>
    (tester.widget<Container>(find.byKey(Key('customerTabPill_$tab'))).decoration as BoxDecoration).color!;

Color _tile(WidgetTester tester, String tenant) {
  final box = find.descendant(of: find.byKey(Key('companyTile_$tenant')), matching: find.byType(Container)).first;
  return (tester.widget<Container>(box).decoration as BoxDecoration).color!;
}

void main() {
  connectTestSetUpAll();

  group('CxPalette (đọc theme.vars)', () {
    test('rỗng / null / máy chủ cũ = mặc định ERP', () {
      expect(CxPalette.fromVars(null).isDefault, isTrue);
      expect(CxPalette.fromVars(const {}).isDefault, isTrue);
      expect(CxPalette.fromVars(const {'--ept-accent': 'rgb(1,2,3)', '--khac': '#123456'}).isDefault, isTrue, reason: 'giá trị sai bỏ qua');
      final d = CxPalette.erpDefault;
      expect(_argb(d.accent), 0xFFFFC90A);
      expect(_argb(d[CxRole.accentStrong]), 0xFFE0B109);
      expect(_argb(d.tileBg), 0xFFFFF6D8);
      expect(_argb(d.tileInk), 0xFF665004);
      expect(_argb(d.onAccent), 0xFF18181B);
      expect(_argb(d[CxRole.link]), 0xFF1B47A9);
    });

    test('SAVINA: biến có thì dùng, biến vắng giữ mặc định ERP', () {
      final p = CxPalette.fromVars(kSavinaVars);
      expect(_argb(p.accent), 0xFF8ECEFF);
      expect(_argb(p[CxRole.accentStrong]), 0xFF7DB5E0);
      expect(_argb(p.tileBg), 0xFFEDF7FF);
      expect(_argb(p.tileInk), 0xFF395266);
      expect(_argb(p[CxRole.info500]), 0xFF004F8B);
      expect(_argb(p[CxRole.link]), 0xFF003964);
      expect(_argb(p[CxRole.bg]), 0xFFEEF6FB);
      expect(_argb(p[CxRole.border]), 0xFFDEF4FF);
      expect(_argb(p[CxRole.textMuted]), 0xFF0B77C8);
      expect(_argb(p[CxRole.text]), 0xFF18181B, reason: 'không gửi --ept-text: chữ ERP mặc định');
      expect(_argb(p.onAccent), 0xFF18181B, reason: 'nền xanh nhạt: chữ tối');
      expect(CxPalette.fromSignature(p.signature)!.signature, p.signature, reason: 'lưu đĩa đọc lại được');
    });

    test('chỉ có màu nhấn: dẫn xuất ô logo / màu đậm như web', () {
      final p = CxPalette.fromVars(const {'--ept-accent': '#8eceff'});
      expect(_argb(p.tileBg), 0xFFEDF7FF);
      expect(_argb(p.tileInk), 0xFF395266);
      expect(CxPalette.tileFor(null), (CxPalette.erpDefault.tileBg, CxPalette.erpDefault.tileInk));
      final (bg, fg) = CxPalette.tileFor(const Color(0xFF8ECEFF));
      expect((_argb(bg), _argb(fg)), (0xFFEDF7FF, 0xFF395266));
    });

    test('ConnectAccountCompany.accent (account/me): có thì đọc, máy chủ cũ không có = null', () {
      expect(ConnectAccountCompany.fromJson({'tenantCode': 'SAVINA', 'tenantName': 'SAVINA', 'accent': '#8eceff'}).accent, '#8eceff');
      expect(ConnectAccountCompany.fromJson({'tenantCode': 'posotec', 'tenantName': 'POSOTEC'}).accent, isNull);
    });
  });

  group('màu theo doanh nghiệp trong vỏ khách', () {
    testWidgets('1 doanh nghiệp (SAVINA đã chỉnh): tab chọn, tin của mình theo màu công ty; vùng Cá nhân về mặc định ERP', (tester) async {
      final backend = await setUpConnectEnv();
      backend.brandThemes['demo'] = kSavinaVars;
      await setScreen(tester, width: 390, height: 844);
      final auth = TestAuth();
      await auth.addWalletSession(kTestSession);
      await tester.pumpWidget(wrapApp(auth: auth, home: const CustomerShell()));
      await settle(tester, frames: 10);

      expect(_argb(_pill(tester, 'chat')), 0xFF8ECEFF, reason: 'viên tab đang chọn = --ept-accent của SAVINA');
      expect(_argb(ConnectCustomerPalette.accent), 0xFF8ECEFF);
      expect(CxPaletteRuntime.active, isTrue);

      await tester.tap(find.descendant(of: find.byKey(const Key('customerThreads')), matching: find.text('Nguyễn Văn An')).first);
      await settle(tester, frames: 10);
      final scheme = Theme.of(tester.element(find.byType(ChatThreadScreen))).colorScheme;
      expect(_argb(scheme.primary), 0xFF8ECEFF, reason: 'tin của mình / nút gửi nền màu nhấn công ty');
      expect(_argb(scheme.onPrimary), 0xFF18181B, reason: 'chữ tối trên màu nhấn');
      Navigator.of(tester.element(find.byType(ChatThreadScreen))).pop();
      await settle(tester, frames: 8);

      await tester.tap(find.byKey(const Key('cxSegment_1')));
      await settle(tester);
      expect(_argb(_pill(tester, 'chat')), 0xFFFFC90A, reason: 'vùng Cá nhân: mặc định ERP');
      await tester.tap(find.byKey(const Key('cxSegment_0')));
      await settle(tester);
      expect(_argb(_pill(tester, 'chat')), 0xFF8ECEFF);
    });

    testWidgets('nhiều doanh nghiệp: danh sách = mặc định ERP, ô logo mỗi doanh nghiệp một màu; vào doanh nghiệp đổi màu, ra lại mặc định', (tester) async {
      final backend = await setUpConnectEnv();
      backend.brandThemes['demo'] = kSavinaVars;
      await setScreen(tester, width: 390, height: 844);
      final auth = TestAuth();
      await auth.addWalletSession(kTestSession);
      await auth.addWalletSession(kTestSessionAbc, activate: false);
      await tester.pumpWidget(wrapApp(auth: auth, home: const CustomerShell()));
      await settle(tester, frames: 10);

      expect(find.byKey(const Key('cxCompanies')), findsOneWidget);
      expect(_argb(_pill(tester, 'chat')), 0xFFFFC90A, reason: 'chưa vào doanh nghiệp nào: mặc định ERP');
      expect(_argb(_tile(tester, 'demo')), 0xFFEDF7FF, reason: 'ô logo SAVINA: primary-100 của SAVINA');
      expect(_argb(_tile(tester, 'abc')), 0xFFFFF6D8, reason: 'doanh nghiệp chưa chỉnh: ô logo mặc định ERP');

      await tester.tap(find.byKey(const Key('company_demo')));
      await settle(tester, frames: 10);
      expect(_argb(_pill(tester, 'chat')), 0xFF8ECEFF);
      await tester.tap(find.byKey(const Key('cxBack')));
      await settle(tester, frames: 8);
      expect(_argb(_pill(tester, 'chat')), 0xFFFFC90A);

      await tester.tap(find.byKey(const Key('company_abc')));
      await settle(tester, frames: 10);
      expect(_argb(_pill(tester, 'chat')), 0xFFFFC90A, reason: 'ABC chưa chỉnh giao diện: mặc định ERP');
    });

    testWidgets('máy chủ cũ không có theme → mặc định; không hỏi được → giữ bản đã lưu (mở lại không nháy màu)', (tester) async {
      await setUpConnectEnv();
      // Máy chủ cũ: portal không có `theme` → `{}`.
      ConnectBrandThemes.instance.fetcher = (_) async => const {};
      await setScreen(tester, width: 390, height: 844);
      final auth = TestAuth();
      await auth.addWalletSession(kTestSession);
      await tester.pumpWidget(wrapApp(auth: auth, home: const CustomerShell()));
      await settle(tester, frames: 10);
      expect(_argb(_pill(tester, 'chat')), 0xFFFFC90A);

      // Bản đã lưu trên máy + máy chủ lỗi: dùng bản đã lưu ngay từ khung đầu.
      await tester.pumpWidget(const SizedBox());
      SharedPreferences.setMockInitialValues({'connect.brand.v1.demo': CxPalette.fromVars(kSavinaVars).signature});
      ConnectBrandThemes.instance.clear();
      await ConnectBrandThemes.instance.init();
      ConnectBrandThemes.instance.fetcher = (_) async => null;
      await tester.pumpWidget(wrapApp(auth: auth, home: const CustomerShell()));
      await tester.pump();
      expect(_argb(_pill(tester, 'chat')), 0xFF8ECEFF, reason: 'không nháy mặc định');
      await settle(tester, frames: 10);
      expect(_argb(_pill(tester, 'chat')), 0xFF8ECEFF, reason: 'lỗi mạng không xoá bản đã lưu');
    });
  });

  group('màu dùng chung hai phía (thẻ ERP)', () {
    testWidgets('phía nhân viên theo theme nhân viên, phía khách theo công ty đang mở', (tester) async {
      await setUpConnectEnv();
      addTearDown(EpColorRuntime.reset);
      expect(CxPaletteRuntime.active, isFalse);
      expect(_argb(ConnectCx.primary), 0xFFFFC90A, reason: 'nhân viên, theme mặc định');
      // Công ty của NHÂN VIÊN đổi màu chủ đạo → thẻ phía nhân viên đổi theo.
      EpColorRuntime.apply({
        EpFamily.primary: {for (final s in kEpSteps) s: const Color(0xFF0EA5E9)},
      });
      expect(_argb(ConnectCx.primary), 0xFF0EA5E9);
      EpColorRuntime.reset();
      // Phía khách (có vùng màu khách): theo công ty đang mở, không theo theme nhân viên.
      final token = CxPaletteRuntime.push(CxPalette.fromVars(kSavinaVars));
      addTearDown(() => CxPaletteRuntime.remove(token));
      expect(_argb(ConnectCx.primary), 0xFF8ECEFF);
      expect(_argb(ConnectCx.tileBg), 0xFFEDF7FF);
      CxPaletteRuntime.remove(token);
      expect(_argb(ConnectCx.primary), 0xFFFFC90A);
    });
  });

  group('màn gọi / họp (ConnectCallColors)', () {
    test('nhân viên giữ màu cũ; khách theo công ty đang mở, chữ trên màu nhấn là màu tương phản', () {
      CxPaletteRuntime.reset();
      addTearDown(CxPaletteRuntime.reset);
      expect(_argb(ConnectCallColors.primary), 0xFF0B5ED7, reason: 'phía nhân viên không đổi');
      expect(_argb(ConnectCallColors.onPrimary), 0xFFFFFFFF);
      expect(_argb(ConnectCallColors.navy), 0xFF0F2A5C);
      expect(_argb(ConnectCallColors.cardBg), 0xFFEEF2FF);
      final token = CxPaletteRuntime.push(CxPalette.fromVars(kSavinaVars));
      expect(_argb(ConnectCallColors.primary), 0xFF8ECEFF);
      expect(_argb(ConnectCallColors.onPrimary), 0xFF18181B, reason: 'nền xanh nhạt: chữ tối');
      expect(_argb(ConnectCallColors.link), 0xFF003964);
      expect(_argb(ConnectCallColors.navy), 0xFF1B1E24, reason: 'màn đang gọi giữ nền tối');
      expect(_argb(ConnectCallColors.cardBg), 0xFFFFFFFF, reason: 'thẻ cuộc họp nền trắng kiểu ERP');
      expect(_argb(ConnectCallColors.avatarBg), 0xFFEDF7FF);
      CxPaletteRuntime.remove(token);
      // Công ty có màu nhấn đậm: chữ trên nút đổi sang trắng.
      final dark = CxPaletteRuntime.push(CxPalette.fromVars(const {'--ept-accent': '#1d4ed8'}));
      expect(_argb(ConnectCallColors.onPrimary), 0xFFFFFFFF);
      CxPaletteRuntime.remove(dark);
    });
  });
}
