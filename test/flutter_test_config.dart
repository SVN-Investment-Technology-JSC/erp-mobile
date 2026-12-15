import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';

/// Dò chỗ tràn bố cục khi chữ to: đặt biến môi trường `TS` (ví dụ `TS=1.6 flutter test`) thì mọi widget test chạy với
/// cỡ chữ hệ điều hành đó, màn hình điện thoại 360x780. Không đặt `TS` thì không đổi gì.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  final scale = double.tryParse(Platform.environment['TS'] ?? '');
  if (scale != null) {
    setUp(() {
      binding.platformDispatcher.textScaleFactorTestValue = scale;
      final view = binding.platformDispatcher.implicitView!;
      view.physicalSize = const Size(1080, 2340);
      view.devicePixelRatio = 3.0;
    });
  }
  await testMain();
}
