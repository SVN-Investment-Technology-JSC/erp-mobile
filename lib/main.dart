import 'dart:async';
import 'package:flutter/material.dart';
import 'shared/widgets/keyboard_dismisser.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:firebase_core/firebase_core.dart';
import 'firebase_options.dart';
import 'core/i18n/app_i18n.dart';
import 'core/permissions/hrm_permissions.dart';
import 'package:provider/provider.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'features/notifications/data/services/push_notification_service.dart';
import 'features/auth/presentation/providers/auth_provider.dart';
import 'features/analysis/presentation/providers/analysis_provider.dart';
import 'features/notifications/presentation/providers/notification_provider.dart';
import 'features/chat/presentation/providers/chat_provider.dart';
import 'features/auth/presentation/screens/login_screen.dart';
import 'features/home/presentation/screens/home_screen.dart';
import 'features/notifications/data/services/notification_router.dart';
import 'services/deep_link_service.dart';
import 'features/chat/presentation/screens/chat_thread_screen.dart';
import 'features/call/presentation/widgets/call_header_buttons.dart';
import 'features/call/presentation/call_service.dart';
import 'features/call/presentation/widgets/call_overlay_host.dart';
import 'features/chat/presentation/widgets/chat_bubble_overlay.dart';
import 'features/call/presentation/widgets/call_message_card.dart';
import 'features/dev_tools/data/dev_watch_bridge.dart';
import 'core/app_update/app_update_service.dart';

final GlobalKey<NavigatorState> appNavigatorKey = NotificationRouter.navigatorKey;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppI18n.instance.init();

  // 1. Initialize Firebase Core safely
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } catch (e) {
    debugPrint('[Main] Firebase.initializeApp error: $e');
  }

  // 2. Initialize push notification background listeners without blocking UI
  unawaited(PushNotificationService.instance.init(
    onNotificationTapped: (data) {
      debugPrint('[Main] Push notification tapped: $data');
      // Thông báo cuộc gọi đến (iOS alert thường / Android) mở màn nhận cuộc gọi, không đi vào router thông báo chung.
      if (CallService.instance.handleNotificationTap(data)) return;
      NotificationRouter.handleAppNotificationTap(data);
    },
  ));

  // Nút Gọi thoại / Gọi video ở đầu khung chat 1-1 và nhóm (phân hệ call).
  ChatThreadScreen.headerActionsHook = callHeaderActions;
  // Thẻ cuộc gọi trong khung chat và dòng xem trước ở danh sách hội thoại.
  installCallChatHooks();
  // Cầu nối Apple Watch cục bộ (chỉ hoạt động ở bản Debug).
  DevWatchBridge.instance.init();

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        ChangeNotifierProvider(create: (_) => AnalysisProvider()),
        ChangeNotifierProvider(create: (_) => NotificationProvider()),
        ChangeNotifierProvider(create: (_) => ChatProvider()),
        ChangeNotifierProvider<AppI18n>.value(value: AppI18n.instance),
        ChangeNotifierProvider<HrmCapabilities>.value(value: HrmCapabilities.instance),
      ],
      child: const MyApp(),
    ),
  );
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final initialRoute = WidgetsBinding.instance.platformDispatcher.defaultRouteName;
      if (initialRoute.isNotEmpty && initialRoute != '/') {
        final loggedIn = context.read<AuthProvider>().isLoggedIn;
        DeepLinkService.instance.handleIncomingLink(initialRoute, isLoggedIn: loggedIn);
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Future<bool> didPushRouteInformation(RouteInformation routeInformation) async {
    final uriStr = routeInformation.uri.toString();
    final webPath = DeepLinkService.normalizeToWebPath(uriStr);
    if (webPath != null && mounted) {
      final loggedIn = context.read<AuthProvider>().isLoggedIn;
      DeepLinkService.instance.handleIncomingLink(uriStr, isLoggedIn: loggedIn);
      return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return ScreenUtilInit(
      designSize: const Size(1440, 900), // Standard web/desktop resolution design size
      minTextAdapt: true,
      splitScreenMode: true,
      builder: (context, child) {
        final authProvider = context.watch<AuthProvider>();
        final i18n = context.watch<AppI18n>();
        if (authProvider.isLoggedIn) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            DeepLinkService.instance.flushPendingIfLoggedIn(isLoggedIn: true);
            // Báo bản mới từ CH Play / App Store sau khi đã vào màn chính (chạy nền, không chặn UI).
            AppUpdateService.instance.start();
          });
        } else {
          AppUpdateService.instance.stop();
        }

        return MaterialApp(
          navigatorKey: appNavigatorKey,
          // Lớp nổi toàn cục: bong bóng chat (kéo thả) nằm trên nội dung, dưới lớp cuộc gọi (hộp cuộc gọi đến
          // và thanh nổi khi thu nhỏ) để không che cuộc gọi.
          builder: (context, child) => KeyboardDismisser(
            child: CallOverlayHost(
              navigatorKey: appNavigatorKey,
              child: ChatBubbleOverlay(navigatorKey: appNavigatorKey, child: child ?? const SizedBox.shrink()),
            ),
          ),
          // Rebuild the whole tree when the language changes.
          key: ValueKey(i18n.locale.languageCode),
          locale: i18n.locale,
          supportedLocales: AppI18n.supportedLocales,
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          title: 'SVN ERP',
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
            useMaterial3: true,
            colorScheme: ColorScheme.fromSeed(
              seedColor: const Color(0xFF2563EB), // Professional Enterprise Blue
              primary: const Color(0xFF2563EB),
              secondary: const Color(0xFF10B981),
              surface: Colors.white,
              surfaceContainer: Colors.white,
              surfaceContainerLow: Colors.white,
              surfaceContainerHigh: Colors.white,
              surfaceContainerHighest: Colors.white,
              surfaceTint: Colors.transparent,
            ),
            fontFamily: 'Roboto', // Modern system font fallback
            scaffoldBackgroundColor: const Color(0xFFF8FAFC),
            popupMenuTheme: PopupMenuThemeData(
              color: Colors.white,
              surfaceTintColor: Colors.transparent,
              elevation: 8,
              shadowColor: Colors.black.withValues(alpha: 0.12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: const BorderSide(color: Color(0xFFE2E8F0)),
              ),
              textStyle: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: Color(0xFF1E293B),
                fontFamily: 'Roboto',
              ),
            ),
          ),
          onGenerateRoute: (settings) {
            final name = settings.name ?? '';
            if (name.isNotEmpty && name != '/') {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                DeepLinkService.instance.handleIncomingLink(name, isLoggedIn: authProvider.isLoggedIn);
              });
            }
            return MaterialPageRoute(
              builder: (_) => authProvider.isLoggedIn ? const HomeScreen() : const LoginScreen(),
            );
          },
          home: authProvider.isLoggedIn
              ? const HomeScreen()
              : const LoginScreen(),
        );
      },
    );
  }
}
