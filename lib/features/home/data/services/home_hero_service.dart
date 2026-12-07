import 'package:dio/dio.dart';
import '../../../../core/network/api_client_helper.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../models/home_hero_settings.dart';

/// `GET/PUT /api/platform/v1/home-hero` (cùng API với web; lưu theo người dùng nên đồng bộ mọi thiết bị).
class HomeHeroService {
  final Dio _dio;

  HomeHeroService({Dio? dio}) : _dio = dio ?? _defaultDio();

  static Dio _defaultDio() {
    final dio = Dio(BaseOptions(
      baseUrl: AuthProvider.authBaseUrl,
      connectTimeout: const Duration(seconds: 8),
      receiveTimeout: const Duration(seconds: 15),
    ));
    ApiClientHelper.configureDio(dio);
    return dio;
  }

  static const _path = '/api/platform/v1/home-hero';

  /// Lỗi mạng hoặc máy chủ thì trả `null` để nơi gọi giữ giao diện hiện có.
  Future<HomeHeroPrefs?> fetch() async {
    try {
      final res = await _dio.get(_path, options: Options(validateStatus: (s) => s != null && s < 500));
      if (res.statusCode == 200 && res.data is Map) return HomeHeroPrefs.fromJson(res.data);
    } catch (_) {}
    return null;
  }

  /// Lưu tuỳ chỉnh của mình; `{}` là về mặc định. Ném [HomeHeroSaveException] kèm thông báo của máy chủ khi bị từ chối.
  Future<HomeHeroPrefs> save(Map<String, dynamic> overrides) async {
    try {
      final res = await _dio.put(
        _path,
        data: {'settings': overrides},
        options: Options(validateStatus: (s) => s != null && s < 500),
      );
      if (res.statusCode != null && res.statusCode! >= 200 && res.statusCode! < 300 && res.data is Map) {
        return HomeHeroPrefs.fromJson(res.data);
      }
      final message = res.data is Map ? res.data['message'] : null;
      throw HomeHeroSaveException(message is String ? message : null);
    } on HomeHeroSaveException {
      rethrow;
    } catch (_) {
      throw HomeHeroSaveException(null);
    }
  }
}

class HomeHeroSaveException implements Exception {
  final String? serverMessage;
  HomeHeroSaveException(this.serverMessage);
}
