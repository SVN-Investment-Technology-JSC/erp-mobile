import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../../tool/src/lucide_icon_codemod.dart';
import '../../../tool/src/lucide_icon_map.dart';

void main() {
  test('không còn icon Material ngoài allowlist (mobile dùng bộ icon Lucide như web)', () {
    final result = planLucideCodemod(Directory.current.path);
    final files = [for (final p in result.changedFiles.keys) p.substring(Directory.current.path.length + 1)];
    expect(files, isEmpty,
        reason: 'Còn ${result.replacements} icon Material đổi được sang Lucide. '
            'Chạy `dart run tool/lucide_icon_codemod.dart` rồi commit.\n${files.take(20).join('\n')}');
    expect(result.unknown, isEmpty,
        reason: 'Icon Material chưa có trong tool/src/lucide_icon_map.dart: thêm vào bảng (hoặc allowlist kèm lý do).');
  });

  test('bảng đổi: biến thể tô đầy/viền/bo góc về cùng icon Lucide, allowlist không bị đổi', () {
    expect(lucideFor('search'), 'search');
    expect(lucideFor('delete_outline_rounded'), 'trash2');
    // Biến thể chưa có trong bảng: dùng icon của tên gốc.
    expect(lucideFor('search_sharp'), 'search');
    expect(lucideFor('chat_bubble_outline_sharp'), lucideFor('chat_bubble_outline_rounded'));
    for (final name in kMaterialIconAllowlist) {
      expect(lucideFor(name), isNull, reason: name);
      expect(kMaterialToLucide.containsKey(name), isFalse, reason: '$name vừa trong bảng vừa trong allowlist');
    }
    expect(lucideFor('khong_co_icon_nay'), isNull);
  });
}
