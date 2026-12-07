import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../data/models/home_hero_settings.dart';

/// Nền và viền của khối chào theo tuỳ chỉnh (dùng chung cho Trang chủ và bản xem trước trong cài đặt).
BoxDecoration homeHeroDecoration(HomeHeroSettings hero) {
  final primary = colorFromHex(hero.textPrimary);
  return BoxDecoration(
    color: colorFromHex(hero.bgFrom),
    gradient: hero.gradient
        ? LinearGradient(
            colors: [colorFromHex(hero.bgFrom), colorFromHex(hero.bgTo)],
            begin: homeHeroAngleStart(hero.bgAngle),
            end: homeHeroAngleEnd(hero.bgAngle),
          )
        : null,
    borderRadius: BorderRadius.circular(16),
    border: Border.all(color: primary.withValues(alpha: 0.28)),
  );
}

/// Hướng dải màu theo độ như web (CSS: 0 là từ dưới lên, 90 từ trái sang phải, 135 chéo xuống phải).
Alignment homeHeroAngleStart(int degrees) {
  final r = degrees * math.pi / 180;
  return Alignment(-math.sin(r), math.cos(r));
}

Alignment homeHeroAngleEnd(int degrees) {
  final r = degrees * math.pi / 180;
  return Alignment(math.sin(r), -math.cos(r));
}
