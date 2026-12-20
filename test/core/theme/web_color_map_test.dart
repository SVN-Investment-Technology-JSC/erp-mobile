import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_color_map.dart';

void main() {
  // Bảng xuất từ đúng hàm `mapColor` của web (tools/gen-ui-theme-tailwind.mjs): 3000 màu gồm mọi màu cứng của mobile.
  final fixture = jsonDecode(File('test/fixtures/web_color_map_vectors.json').readAsStringSync()) as Map<String, dynamic>;

  test('xếp màu vào họ/bậc giống hệt web (3000 màu)', () {
    final vectors = fixture['vectors'] as List;
    final wrong = <String>[];
    for (final v in vectors) {
      final row = v as List;
      final got = mapWebColor(row[0] as String);
      final want = row[1] == null ? null : WebColorSlot(row[1] as String, row[2] as int);
      if (got != want) wrong.add('${row[0]}: web=$want mobile=$got');
    }
    expect(wrong, isEmpty, reason: wrong.take(10).join('\n'));
    expect(vectors.length, greaterThanOrEqualTo(3000));
  });

  test('bảng sắc độ mặc định trùng từng chữ số với web', () {
    final ramps = fixture['ramps'] as Map<String, dynamic>;
    for (final e in ramps.entries) {
      final web = (e.value as Map).map((k, v) => MapEntry(int.parse(k as String), v as String));
      expect(defaultWebRamp(e.key), web, reason: e.key);
    }
  });
}
