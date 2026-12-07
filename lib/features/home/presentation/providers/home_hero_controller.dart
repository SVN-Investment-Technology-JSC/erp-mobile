import 'package:flutter/foundation.dart';
import '../../data/models/home_hero_settings.dart';
import '../../data/services/home_hero_service.dart';

/// Tuỳ chỉnh khối chào hiện hành, dùng chung cho Trang chủ và màn cài đặt. Chưa tải được hoặc lỗi mạng thì giữ giá trị
/// trước đó (mặc định: giao diện khối chào cũ của mobile).
class HomeHeroController extends ChangeNotifier {
  HomeHeroController._({HomeHeroService? service}) : _service = service ?? HomeHeroService();

  static final HomeHeroController instance = HomeHeroController._();

  @visibleForTesting
  factory HomeHeroController.forTest(HomeHeroService service) => HomeHeroController._(service: service);

  final HomeHeroService _service;
  HomeHeroPrefs _prefs = const HomeHeroPrefs();
  bool _loaded = false;

  HomeHeroPrefs get prefs => _prefs;
  bool get loaded => _loaded;

  Future<void> load() async {
    final next = await _service.fetch();
    if (next == null) return;
    _prefs = next;
    _loaded = true;
    notifyListeners();
  }

  Future<void> save(HomeHeroSettings settings) async {
    _prefs = await _service.save(settings.toOverrides());
    _loaded = true;
    notifyListeners();
  }

  Future<void> reset() async {
    _prefs = await _service.save(const {});
    _loaded = true;
    notifyListeners();
  }
}
