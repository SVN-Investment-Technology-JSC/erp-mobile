// Ảnh chụp email cá nhân (hồ sơ) + luồng quên mật khẩu (390x844). Mặc định BỎ QUA (ảnh phụ thuộc font máy); chạy khi cần duyệt:
//   flutter test test/features/auth/quen_mat_khau_screenshots_test.dart --dart-define=QUEN_MK_SCREENSHOTS=true \
//     --dart-define=QUEN_MK_SCREENSHOTS_DIR=/đường/dẫn/thư/mục --update-goldens
// Ảnh ra ở QUEN_MK_SCREENSHOTS_DIR (mặc định test/features/auth/screenshots/, không commit).
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/core/storage/secure_key_value_store.dart';
import 'package:power_quality_analysis/core/storage/session_vault.dart';
import 'package:power_quality_analysis/core/theme/app_theme.dart';
import 'package:power_quality_analysis/features/account/presentation/screens/account_screen.dart';
import 'package:power_quality_analysis/features/auth/data/services/login_theme_service.dart';
import 'package:power_quality_analysis/features/auth/data/services/password_recovery_api.dart';
import 'package:power_quality_analysis/features/auth/presentation/providers/auth_provider.dart';
import 'package:power_quality_analysis/features/auth/presentation/screens/forgot_password_screen.dart';
import 'package:power_quality_analysis/features/auth/presentation/screens/login_screen.dart';
import 'package:power_quality_analysis/features/chat/presentation/providers/chat_provider.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../account/recovery_email_section_test.dart' show StaffAuth;
import '../connect/connect_test_support.dart' show FakeChatProvider, setScreen, settle;
import 'login_screen_test.dart' show FakeLoginAuth;
import 'recovery_test_support.dart';

const bool _enabled = bool.fromEnvironment('QUEN_MK_SCREENSHOTS');
const String _outDir = String.fromEnvironment('QUEN_MK_SCREENSHOTS_DIR');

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

Finder _field(String key) => find.descendant(of: find.byKey(Key(key)), matching: find.byType(TextField), matchRoot: true);

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await AppI18n.instance.init();
    await AppI18n.instance.setLocale(const Locale('vi'));
    if (_enabled) await _loadFonts();
  });

  testWidgets('ảnh hồ sơ email cá nhân + quên mật khẩu (390x844)', (tester) async {
    SessionVault.resetForTest(InMemorySecureKeyValueStore());
    LoginThemeService.instance.resetForTest(fetcher: () async => null);
    PasswordRecoveryApi.forgotUnsupported = false;
    debugDisableShadows = false;
    await setScreen(tester, width: 390, height: 844);
    final dir = _outDir.isEmpty ? 'screenshots' : _outDir;
    Future<void> shot(String name) async {
      await settle(tester, frames: 12);
      await expectLater(find.byType(MaterialApp).first, matchesGoldenFile(Uri.file('$dir/$name.png')));
    }

    // ---- Hồ sơ: Email cá nhân ----
    final server = FakeRecoveryServer();
    Future<void> account() async {
      await tester.pumpWidget(MultiProvider(
        key: UniqueKey(),
        providers: [
          ChangeNotifierProvider<AuthProvider>.value(value: StaffAuth()),
          ChangeNotifierProvider<AppI18n>.value(value: AppI18n.instance),
        ],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildAppTheme(),
          home: AccountScreen(recoveryApi: fakeRecoveryApi(server)),
        ),
      ));
      await settle(tester);
    }

    // Đưa khối Email cá nhân lên gần đầu màn để thấy cả Email đăng nhập phía trên.
    Future<void> focusSection() async {
      await Scrollable.ensureVisible(tester.element(find.byKey(const Key('recovery.section'))), alignment: 0.12);
      await settle(tester);
    }

    await account();
    await tester.enterText(_field('recovery.email'), 'an.nguyen.canhan@gmail.com');
    await focusSection();
    await shot('ho-so-email-ca-nhan-1-nhap-email');

    await tester.tap(find.byKey(const Key('recovery.send')));
    await settle(tester);
    await tester.enterText(_field('recovery.code'), '1234');
    await focusSection();
    await shot('ho-so-email-ca-nhan-2-nhap-ma');

    await tester.enterText(_field('recovery.code'), '123456');
    await tester.pump();
    await tester.tap(find.byKey(const Key('recovery.verify')));
    await settle(tester);
    FocusManager.instance.primaryFocus?.unfocus();
    await focusSection();
    await shot('ho-so-email-ca-nhan-3-da-xac-nhan');
    await tester.pump(const Duration(minutes: 2));

    // ---- Đăng nhập → Quên mật khẩu ----
    PasswordRecoveryApi.debugOverride = fakeRecoveryApi(FakeRecoveryServer());
    addTearDown(() => PasswordRecoveryApi.debugOverride = null);
    await tester.pumpWidget(MultiProvider(
      key: UniqueKey(),
      providers: [
        ChangeNotifierProvider<AuthProvider>.value(value: FakeLoginAuth()),
        ChangeNotifierProvider<ChatProvider>.value(value: FakeChatProvider()),
        ChangeNotifierProvider<AppI18n>.value(value: AppI18n.instance),
      ],
      child: MaterialApp(debugShowCheckedModeBanner: false, theme: buildAppTheme(), home: const LoginScreen()),
    ));
    await settle(tester);
    await tester.enterText(_field('login.email'), 'an.nguyen@savina.com.vn');
    FocusManager.instance.primaryFocus?.unfocus();
    await shot('dang-nhap-quen-mat-khau');

    await tester.tap(find.byKey(const Key('login.forgot')));
    await settle(tester, frames: 12);
    expect(find.byType(ForgotPasswordScreen), findsOneWidget);
    await shot('quen-mat-khau-1-nhap-email');

    await tester.tap(find.byKey(const Key('forgot.send')));
    await settle(tester);
    await tester.enterText(_field('forgot.code'), '12345');
    await shot('quen-mat-khau-2-nhap-ma');

    await tester.enterText(_field('forgot.code'), '123456');
    await tester.pump();
    await tester.tap(find.byKey(const Key('forgot.verify')));
    await settle(tester);
    await shot('quen-mat-khau-3-da-gui-mat-khau-moi');

    LoginThemeService.instance.resetForTest();
    debugDisableShadows = true;
    await tester.pump(const Duration(minutes: 2));
  }, skip: !_enabled);
}
