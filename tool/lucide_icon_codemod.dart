// Đổi icon Material (`Icons.*`) của mobile sang bộ icon Lucide như web (lucide-react).
//
//   dart run tool/lucide_icon_codemod.dart          # sửa mã (lib/ + test/), thêm import lucide_icons_flutter
//   dart run tool/lucide_icon_codemod.dart --check  # chỉ kiểm (CI): còn icon Material đổi được, hoặc icon chưa có trong bảng, thì báo lỗi
//
// Chạy lại được bất cứ lúc nào (vd. sau khi gộp nhánh khác có icon Material mới).
// Bảng đổi: tool/src/lucide_icon_map.dart. Tệp cần giữ icon Material: thêm chú thích chứa `kSkipMarker`.
import 'dart:io';

import 'src/lucide_icon_codemod.dart';

void main(List<String> args) {
  final check = args.contains('--check');
  final project = Directory.current.path;
  final result = planLucideCodemod(project);

  void reportUnknown() {
    if (result.unknown.isEmpty) return;
    stderr.writeln('Icon Material chưa có trong tool/src/lucide_icon_map.dart (thêm vào bảng hoặc allowlist):');
    result.unknown.forEach((name, files) => stderr.writeln('  Icons.$name  (${files.take(3).join(', ')})'));
  }

  if (check) {
    if (result.changedFiles.isEmpty && result.unknown.isEmpty) {
      stdout.writeln('OK: không còn icon Material ngoài allowlist.');
      return;
    }
    stderr.writeln('Còn ${result.replacements} icon Material ở ${result.changedFiles.length} tệp. '
        'Chạy: dart run tool/lucide_icon_codemod.dart');
    for (final path in result.changedFiles.keys.take(20)) {
      stderr.writeln('  ${path.substring(project.length + 1)}');
    }
    reportUnknown();
    exit(1);
  }

  result.changedFiles.forEach((path, text) => File(path).writeAsStringSync(text));
  stdout.writeln('Đã đổi ${result.replacements} icon ở ${result.changedFiles.length} tệp sang Lucide.');
  reportUnknown();
  if (result.unknown.isNotEmpty) exit(1);
}
