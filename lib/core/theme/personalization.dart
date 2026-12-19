import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Họ font người dùng chọn. Các font có sẵn trong gói ứng dụng (`assets/fonts`, giấy phép OFL), đủ dấu tiếng Việt,
/// chạy được khi không có mạng.
/// `system` (mặc định, giữ mã cũ để bản đã lưu vẫn đọc được) là THEO CÔNG TY: font quản trị đặt ở trang Giao diện trên web
/// (mặc định web là Be Vietnam Pro). `device` là font của máy (Roboto / San Francisco).
enum AppFont {
  system('system', 'personal.font.system', null),
  beVietnamPro('be_vietnam_pro', 'personal.font.be_vietnam_pro', 'BeVietnamPro'),
  inter('inter', 'personal.font.inter', 'Inter'),
  notoSerif('noto_serif', 'personal.font.noto_serif', 'NotoSerif'),
  device('device', 'personal.font.device', 'Roboto');

  const AppFont(this.id, this.labelKey, this.family);

  final String id;
  final String labelKey;

  /// Tên họ font trong `ThemeData.fontFamily` (khai báo ở `pubspec.yaml`; `Roboto` là font hệ thống).
  /// `null`: theo font công ty cấu hình trên web.
  final String? family;

  static AppFont fromId(String? id) =>
      AppFont.values.firstWhere((f) => f.id == id, orElse: () => AppFont.system);
}

/// 5 mức cỡ chữ. Hệ số nhân vào cỡ chữ hệ điều hành.
class TextSizeLevel {
  const TextSizeLevel._();

  static const labelKeys = <String>[
    'personal.size.small',
    'personal.size.normal',
    'personal.size.large',
    'personal.size.xlarge',
    'personal.size.xxlarge',
  ];
  static const factors = <double>[0.9, 1.0, 1.15, 1.3, 1.5];
  static const defaultIndex = 1;

  /// Cỡ chữ sau cùng (hệ điều hành x mức đã chọn) luôn nằm trong khoảng này để bố cục không vỡ.
  static const minScale = 0.8;
  static const maxScale = 1.6;

  static int clampIndex(int? i) => (i ?? defaultIndex).clamp(0, factors.length - 1);

  /// Hệ số cỡ chữ cuối cùng cho `TextScaler.linear`.
  static double effectiveScale({required double systemScale, required int level}) =>
      (systemScale * factors[clampIndex(level)]).clamp(minScale, maxScale).toDouble();
}

/// Tuỳ chọn cá nhân hoá của một người dùng.
@immutable
class PersonalizationSettings {
  const PersonalizationSettings({this.sizeLevel = TextSizeLevel.defaultIndex, this.font = AppFont.system});

  final int sizeLevel;
  final AppFont font;

  static const defaults = PersonalizationSettings();

  bool get isDefault => sizeLevel == TextSizeLevel.defaultIndex && font == AppFont.system;

  PersonalizationSettings copyWith({int? sizeLevel, AppFont? font}) => PersonalizationSettings(
        sizeLevel: TextSizeLevel.clampIndex(sizeLevel ?? this.sizeLevel),
        font: font ?? this.font,
      );

  Map<String, dynamic> toJson() => {'sizeLevel': sizeLevel, 'font': font.id};

  factory PersonalizationSettings.fromJson(Object? json) {
    if (json is! Map) return defaults;
    final level = json['sizeLevel'];
    return PersonalizationSettings(
      sizeLevel: TextSizeLevel.clampIndex(level is num ? level.toInt() : null),
      font: AppFont.fromId(json['font']?.toString()),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is PersonalizationSettings && other.sizeLevel == sizeLevel && other.font == font;

  @override
  int get hashCode => Object.hash(sizeLevel, font);
}

/// Giữ và lưu cá nhân hoá theo từng người dùng trên thiết bị (SharedPreferences, khoá theo userId).
/// Đổi là áp dụng ngay (người nghe được thông báo), không cần khởi động lại.
class PersonalizationController extends ChangeNotifier {
  PersonalizationController._();

  /// Dùng chung toàn app; test tạo bản riêng bằng [PersonalizationController.forTest].
  static final PersonalizationController instance = PersonalizationController._();

  @visibleForTesting
  PersonalizationController.forTest();

  static const _keyPrefix = 'personalization.v1.';
  static const _lastUserKey = 'personalization.last_user';

  PersonalizationSettings _settings = PersonalizationSettings.defaults;
  String? _userId;

  PersonalizationSettings get settings => _settings;
  String? get userId => _userId;

  /// Gọi trước `runApp`: nạp cài đặt của người dùng dùng gần nhất để màn hình đầu đã đúng cỡ chữ/font.
  Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final last = prefs.getString(_lastUserKey);
      if (last != null && last.isNotEmpty) {
        _userId = last;
        _settings = _read(prefs, last);
      }
    } catch (_) {}
  }

  /// Chuyển sang cài đặt của người dùng này. `null` (đăng xuất) giữ nguyên cài đặt đang dùng
  /// để màn đăng nhập vẫn đọc được theo ý người dùng gần nhất.
  Future<void> bindUser(String? userId) async {
    if (userId == null || userId.isEmpty || userId == _userId) return;
    _userId = userId;
    PersonalizationSettings next = PersonalizationSettings.defaults;
    try {
      final prefs = await SharedPreferences.getInstance();
      // Người dùng đổi trong lúc đang đọc thì bỏ kết quả cũ.
      if (_userId != userId) return;
      next = _read(prefs, userId);
      await prefs.setString(_lastUserKey, userId);
    } catch (_) {}
    if (_userId != userId) return;
    _apply(next);
  }

  Future<void> setSizeLevel(int level) => _update(_settings.copyWith(sizeLevel: level));

  Future<void> setFont(AppFont font) => _update(_settings.copyWith(font: font));

  Future<void> reset() => _update(PersonalizationSettings.defaults);

  Future<void> _update(PersonalizationSettings next) async {
    _apply(next); // áp dụng ngay, lưu sau
    final uid = _userId;
    if (uid == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (next.isDefault) {
        await prefs.remove('$_keyPrefix$uid');
      } else {
        await prefs.setString('$_keyPrefix$uid', jsonEncode(next.toJson()));
      }
      await prefs.setString(_lastUserKey, uid);
    } catch (_) {}
  }

  void _apply(PersonalizationSettings next) {
    if (next == _settings) return;
    _settings = next;
    notifyListeners();
  }

  static PersonalizationSettings _read(SharedPreferences prefs, String userId) {
    final raw = prefs.getString('$_keyPrefix$userId');
    if (raw == null) return PersonalizationSettings.defaults;
    try {
      return PersonalizationSettings.fromJson(jsonDecode(raw));
    } catch (_) {
      return PersonalizationSettings.defaults;
    }
  }
}
