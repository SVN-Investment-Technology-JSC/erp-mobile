import 'package:flutter/widgets.dart';

import 'web_theme_data.dart';

/// Thang cỡ chữ của công ty so với mặc định web (12 / 13 / 14 / 16 / 20).
///
/// Mã mobile viết cỡ chữ theo mặc định của web (vd. `fontSize: 13` là "chữ nhỏ"). Công ty đổi thang chữ trên web (vd. chữ nội
/// dung 14 → 16) thì mọi cỡ chữ trong app đổi theo bằng nội suy giữa các mốc, không phải sửa từng màn.
@immutable
class WebFontScale {
  const WebFontScale._(this._from, this._to);

  factory WebFontScale.of(WebThemeData theme) {
    final defaults = WebThemeData.defaults;
    final pairs = <(double, double)>[
      for (final key in const ['caption', 'small', 'body', 'title', 'heading'])
        (defaults.fontSize(key), theme.fontSize(key)),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    final from = <double>[];
    final to = <double>[];
    for (final p in pairs) {
      // Mốc mặc định trùng nhau (không xảy ra với mặc định hiện tại) thì giữ mốc đầu.
      if (from.isNotEmpty && p.$1 <= from.last) continue;
      // Không để thang đi lùi (mốc sau nhỏ hơn mốc trước) làm chữ to hoá nhỏ.
      from.add(p.$1);
      to.add(to.isEmpty ? p.$2 : (p.$2 < to.last ? to.last : p.$2));
    }
    return WebFontScale._(from, to);
  }

  final List<double> _from;
  final List<double> _to;

  /// Công ty không đổi thang chữ: cỡ chữ giữ nguyên.
  bool get isIdentity {
    for (var i = 0; i < _from.length; i++) {
      if (_from[i] != _to[i]) return false;
    }
    return true;
  }

  /// Cỡ chữ mặc định web → cỡ chữ của công ty.
  double map(double size) => _interp(size, _from, _to);

  /// Ngược lại của [map]: cỡ cần viết để sau khi đổi thang ra đúng [size] (dùng cho vai trò chữ web đặt cỡ riêng).
  double unmap(double size) => _interp(size, _to, _from);

  static double _interp(double x, List<double> xs, List<double> ys) {
    if (xs.isEmpty) return x;
    if (x <= xs.first) return xs.first == 0 ? x : x * ys.first / xs.first;
    if (x >= xs.last) return xs.last == 0 ? x : x * ys.last / xs.last;
    for (var i = 1; i < xs.length; i++) {
      if (x <= xs[i]) {
        final t = (x - xs[i - 1]) / (xs[i] - xs[i - 1]);
        return ys[i - 1] + (ys[i] - ys[i - 1]) * t;
      }
    }
    return x;
  }

  @override
  bool operator ==(Object other) =>
      other is WebFontScale && _listEquals(other._from, _from) && _listEquals(other._to, _to);

  @override
  int get hashCode => Object.hash(Object.hashAll(_from), Object.hashAll(_to));

  static bool _listEquals(List<double> a, List<double> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

/// Bộ co giãn chữ cuối cùng: thang chữ công ty (web) rồi đến cỡ chữ cá nhân / hệ điều hành ([personal], tuyến tính).
@immutable
class WebTextScaler extends TextScaler {
  const WebTextScaler(this.personal, this.scale0);

  final TextScaler personal;
  final WebFontScale scale0;

  @override
  double scale(double fontSize) => personal.scale(scale0.map(fontSize));

  @Deprecated('Dùng scale(). Giữ để khớp giao diện TextScaler.')
  @override
  double get textScaleFactor => scale(14) / 14;

  @override
  bool operator ==(Object other) => other is WebTextScaler && other.personal == personal && other.scale0 == scale0;

  @override
  int get hashCode => Object.hash(personal, scale0);

  @override
  String toString() => 'WebTextScaler($personal)';
}
