import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../../core/network/api_client_helper.dart';
import '../../auth/presentation/providers/auth_provider.dart';
import '../domain/call_test_ring_logic.dart';

/// Nhờ máy chủ gửi một push "cuộc gọi đến" thử tới chính người dùng sau vài giây (xem `call_test_ring_logic.dart`).
Future<CallTestRingResult> requestCallTestRing({Dio? dio}) async {
  var client = dio;
  if (client == null) {
    client = Dio(BaseOptions(
      baseUrl: AuthProvider.authBaseUrl,
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 15),
    ));
    ApiClientHelper.configureDio(client);
  }
  try {
    final response = await client.post<Object?>(
      '/api/realtime/v1/calls/test-ring',
      options: Options(validateStatus: (_) => true),
    );
    return classifyCallTestRingStatus(response.statusCode);
  } catch (e) {
    debugPrint('[Call] test-ring failed: $e');
    return CallTestRingResult.failed;
  }
}
