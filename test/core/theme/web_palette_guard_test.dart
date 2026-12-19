import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../../tool/src/web_palette_codemod.dart';

void main() {
  test('không còn màu viết cứng thuộc họ màu web (màu phải đi theo cấu hình công ty trên web)', () {
    final result = planCodemod(Directory.current.path);
    final files = [for (final p in result.changedFiles.keys) p.substring(Directory.current.path.length + 1)];
    expect(files, isEmpty,
        reason: 'Còn ${result.replacements} màu cứng `Color(0x...)` thuộc họ màu web. '
            'Chạy `dart run tool/web_theme_codemod.dart` rồi commit.\n${files.take(20).join('\n')}');
    expect(File(kPalettePath).readAsStringSync(), result.palette, reason: 'web_palette.g.dart cũ: chạy lại codemod.');
  });

  test('tên hằng đọc ngược ra đúng màu, họ, bậc', () {
    for (final argb in [0xFF64748B, 0xFF2563EB, 0x1A2563EB, 0xFFDC2626, 0xFF1D4ED8, 0xFFEAB308]) {
      final entry = PaletteEntry.forArgb(argb)!;
      final back = PaletteEntry.fromName(entry.name)!;
      expect(back.argb, argb, reason: entry.name);
      expect(back.family, entry.family);
      expect(back.step, entry.step);
    }
    expect(PaletteEntry.forArgb(0xFF64748B)!.name, 'neutral500');
    expect(PaletteEntry.forArgb(0xFF7C3AED), isNull, reason: 'tím: giữ nguyên như web');
  });
}
