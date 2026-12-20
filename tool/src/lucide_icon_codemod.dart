// Đổi icon Material (`Icons.*`) sang Lucide (`LucideIcons.*`) theo bảng lucide_icon_map.dart, để mobile dùng cùng
// bộ icon với web. Dùng chung cho tool/lucide_icon_codemod.dart và test/core/theme/lucide_icons_guard_test.dart.
import 'dart:io';

import 'lucide_icon_map.dart';

const String kLucideImport = 'package:lucide_icons_flutter/lucide_icons.dart';

/// Tệp chứa dòng này được bỏ qua (giữ icon Material), vd. tệp phải so đúng icon Material gốc.
const String kSkipMarker = 'lucide_icon_codemod: bỏ qua tệp';

// `Icons.x` đứng riêng: không khớp `CupertinoIcons.x`, `LucideIcons.x`, `material.Icons.x`.
final RegExp _materialIcon = RegExp(r'(?<![\w.$])Icons\.([a-zA-Z0-9_]+)\b');
final RegExp _partOf = RegExp(r"^part of\s+'([^']+)';", multiLine: true);
final RegExp _importDirective = RegExp(r"^(import|export)\b[^;]*;[ \t]*(//[^\n]*)?$", multiLine: true);
final RegExp _libraryDirective = RegExp(r"^library\b[^;]*;[ \t]*$", multiLine: true);
final RegExp _variantSuffix = RegExp(r'_(outlined|rounded|sharp|outline|border)$');

String _baseName(String name) {
  var current = name;
  while (true) {
    final next = current.replaceFirst(_variantSuffix, '');
    if (next == current) return current;
    current = next;
  }
}

// Tên gốc (bỏ hậu tố biến thể) → Lucide, để icon Material mới là biến thể của icon đã có tự đổi được.
final Map<String, String> _byBase = () {
  final byBase = <String, String>{};
  for (final entry in kMaterialToLucide.entries) {
    final base = _baseName(entry.key);
    // Ưu tiên dòng có đúng tên gốc (vd. 'circle_outlined' ghi đè riêng không làm đổi 'circle_rounded').
    if (entry.key == base || !byBase.containsKey(base)) byBase[base] = entry.value;
  }
  return byBase;
}();

/// Tên hằng `LucideIcons` cho icon Material [name]; null nếu được giữ (allowlist) hoặc chưa có trong bảng.
String? lucideFor(String name) {
  if (kMaterialIconAllowlist.contains(name)) return null;
  return kMaterialToLucide[name] ?? _byBase[_baseName(name)];
}

class LucideCodemodResult {
  LucideCodemodResult(this.changedFiles, this.replacements, this.unknown);

  /// Đường dẫn → nội dung mới.
  final Map<String, String> changedFiles;
  final int replacements;

  /// Icon Material chưa có trong bảng (cũng không nằm trong allowlist) → các tệp dùng nó.
  final Map<String, Set<String>> unknown;
}

/// Quét [roots] (thư mục tương đối từ [projectDir]) và tính thay đổi; không ghi đĩa.
LucideCodemodResult planLucideCodemod(String projectDir, {List<String> roots = const ['lib', 'test']}) {
  final changed = <String, String>{};
  final needImport = <String>{};
  final unknown = <String, Set<String>>{};
  var replacements = 0;

  final files = <String>[];
  for (final root in roots) {
    final dir = Directory('$projectDir/$root');
    if (!dir.existsSync()) continue;
    for (final entity in dir.listSync(recursive: true, followLinks: false)) {
      if (entity is File && entity.path.endsWith('.dart')) files.add(entity.path);
    }
  }
  files.sort();

  for (final path in files) {
    final rel = path.substring(projectDir.length + 1);
    final original = File(path).readAsStringSync();
    if (original.contains(kSkipMarker)) continue;
    final text = original.replaceAllMapped(_materialIcon, (m) {
      final name = m.group(1)!;
      final lucide = lucideFor(name);
      if (lucide == null) {
        if (!kMaterialIconAllowlist.contains(name)) (unknown[name] ??= <String>{}).add(rel);
        return m.group(0)!;
      }
      replacements++;
      return 'LucideIcons.$lucide';
    });
    if (text == original) continue;
    changed[path] = text;
    if (!text.contains(kLucideImport)) needImport.add(path);
  }

  // Thêm import: tệp `part of` thì thêm vào tệp thư viện chính.
  for (final path in needImport) {
    var target = path;
    var text = changed[path]!;
    final part = _partOf.firstMatch(text);
    if (part != null) {
      target = File(path).parent.uri.resolve(part.group(1)!).toFilePath();
      text = changed[target] ?? File(target).readAsStringSync();
    }
    // Thư viện và tệp `part` của nó cùng cần import: chỉ thêm một lần.
    if (text.contains(kLucideImport)) continue;
    changed[target] = _addImport(text);
  }

  return LucideCodemodResult(changed, replacements, unknown);
}

String _addImport(String text) {
  // Import phải đứng trước `part`: chèn sau import/export cuối cùng, không có thì sau `library`, không có nữa thì đầu tệp.
  final line = "import '$kLucideImport';\n";
  final anchor = _importDirective.allMatches(text).lastOrNull ?? _libraryDirective.firstMatch(text);
  if (anchor == null) return '$line\n$text';
  final newline = text.indexOf('\n', anchor.end);
  if (newline == -1) return '$text\n$line';
  return '${text.substring(0, newline + 1)}$line${text.substring(newline + 1)}';
}
