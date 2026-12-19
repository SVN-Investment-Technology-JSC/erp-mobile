// Chuyển màu viết cứng của mobile sang bảng màu đi theo cấu hình giao diện công ty trên web.
//
//   dart run tool/web_theme_codemod.dart          # sửa mã + sinh lại lib/core/theme/web_theme/web_palette.g.dart
//   dart run tool/web_theme_codemod.dart --check  # chỉ kiểm (CI): còn màu cứng chưa chuyển thì báo lỗi
//
// Chạy lại được bất cứ lúc nào (vd. sau khi gộp nhánh khác có màu mới).
import 'dart:io';

import 'src/web_palette_codemod.dart';

void main(List<String> args) {
  final check = args.contains('--check');
  final project = Directory.current.path;
  final result = planCodemod(project);
  final paletteFile = File('$project/$kPalettePath');
  final paletteStale = !paletteFile.existsSync() || paletteFile.readAsStringSync() != result.palette;

  if (check) {
    if (result.changedFiles.isEmpty && !paletteStale) {
      stdout.writeln('OK: không còn màu cứng thuộc họ màu web.');
      return;
    }
    stderr.writeln('Còn ${result.replacements} màu cứng ở ${result.changedFiles.length} tệp (hoặc bảng màu cũ). '
        'Chạy: dart run tool/web_theme_codemod.dart');
    for (final path in result.changedFiles.keys.take(20)) {
      stderr.writeln('  ${path.substring(project.length + 1)}');
    }
    exit(1);
  }

  result.changedFiles.forEach((path, text) => File(path).writeAsStringSync(text));
  if (paletteStale) paletteFile.writeAsStringSync(result.palette);
  stdout.writeln('Đã đổi ${result.replacements} màu ở ${result.changedFiles.length} tệp; bảng màu '
      '${paletteStale ? 'đã sinh lại' : 'không đổi'}.');
}
