import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('mọi khoá i18n connect.* dùng trong code đều có đủ vi + en, và không có chữ "email" thừa trong bản dịch kênh khách', () {
    final vi = json.decode(File('assets/translations/vi.json').readAsStringSync()) as Map<String, dynamic>;
    final en = json.decode(File('assets/translations/en.json').readAsStringSync()) as Map<String, dynamic>;
    final used = <String>{};
    final re = RegExp(r"'(connect\.(?:account|chat|choice|common|entry|inbox|login|notifications|shell|invite|device|workspaces|group|remind|forward|customers|notify|owner|pick|reach|scan|share|settings|calls|case|time|actions|work)\.[a-z_.A-Z0-9]*)'");
    // Bỏ danh sách mã vị trí icon (`connect.inbox.mine`…: mã vị trí, không phải khoá dịch).
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart') && !f.path.endsWith('mobile_icon_slots.dart'))) {
      for (final m in re.allMatches(f.readAsStringSync())) {
        used.add(m.group(1)!);
      }
    }
    // Tên quyền (không phải khoá dịch).
    used.removeWhere((k) => k == 'connect.inbox.view' || k == 'connect.inbox.manage' || k == 'connect.inbox.' || k == 'connect.invite.manage');
    expect(used, isNotEmpty);
    final missingVi = used.where((k) => !vi.containsKey(k)).toList()..sort();
    final missingEn = used.where((k) => !en.containsKey(k)).toList()..sort();
    expect(missingVi, isEmpty, reason: 'thiếu bản dịch vi');
    expect(missingEn, isEmpty, reason: 'thiếu bản dịch en');
    final unused = vi.keys.where((k) => k.startsWith('connect.') && !used.contains(k)).toList()..sort();
    expect(unused, isEmpty, reason: 'khoá dịch không dùng (đã dọn)');
    // Không có kênh email trong chữ hiển thị cho khách/nhân viên của kênh Connect.
    for (final e in vi.entries.where((e) => e.key.startsWith('connect.'))) {
      // Mẫu màn 9 (như web W1): ghi chú hồ sơ "Email & công ty do ERP quản lý…" nói về dữ liệu ERP, không phải kênh email.
      if (e.key == 'connect.account.profile.erp_note') continue;
      expect(e.value.toString().toLowerCase(), isNot(contains('email')), reason: e.key);
    }
  });

  test('chữ người dùng thấy không nhắc tên nền tảng khác (bản dịch + chuỗi trong lib/features/connect, lib/features/social)', () {
    final other = RegExp(r'\bzalo\b|messenger|facebook|viber|telegram|whatsapp|microsoft teams', caseSensitive: false);
    for (final name in ['vi', 'en']) {
      final m = json.decode(File('assets/translations/$name.json').readAsStringSync()) as Map<String, dynamic>;
      expect([for (final e in m.entries) if (other.hasMatch(e.value.toString())) e.key], isEmpty, reason: name);
    }
    // Chuỗi trong code (bỏ dòng chú thích): nhãn, câu báo lỗi, gợi ý.
    final literals = [RegExp(r"'(?:[^'\\]|\\.)*'"), RegExp(r'"(?:[^"\\]|\\.)*"')];
    final bad = <String>[];
    for (final dir in ['lib/features/connect', 'lib/features/social']) {
      for (final f in Directory(dir).listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
        final lines = f.readAsLinesSync();
        for (var i = 0; i < lines.length; i++) {
          if (lines[i].trimLeft().startsWith('//')) continue;
          for (final re in literals) {
            for (final l in re.allMatches(lines[i])) {
              if (other.hasMatch(l.group(0)!)) bad.add('${f.path}:${i + 1}');
            }
          }
        }
      }
    }
    expect(bad, isEmpty);
  });
}
