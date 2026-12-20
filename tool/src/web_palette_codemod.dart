// Lõi của `tool/web_theme_codemod.dart` (tách riêng để test gọi được).
//
// Đổi màu viết cứng `Color(0xAARRGGBB)` thuộc một họ màu của web thành hằng `WebPalette.<tên>` (kiểu `EpColor`): mặc định vẽ đúng
// màu cũ, công ty đổi họ màu trên web thì đổi theo. Họ/bậc tính bằng `mapWebColor` (chép nguyên thuật toán web). Màu không thuộc họ
// nào (tím, hồng, trắng, đen...) giữ nguyên như web.
import 'dart:io';

import 'package:power_quality_analysis/core/theme/web_theme/web_color_map.dart';

const String kPaletteImport = 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
const String kPalettePath = 'lib/core/theme/web_theme/web_palette.g.dart';

/// Dấu để công cụ bỏ qua cả tệp.
const String kSkipMarker = 'web_theme_codemod: bỏ qua tệp';

/// Thư mục không đổi (chính bộ màu web).
const String _skipDir = 'lib/core/theme/web_theme/';

final RegExp _colorLiteral = RegExp(r'(?<![\w.$])(const\s+)?Color\(\s*0x([0-9A-Fa-f]{8})\s*\)');
final RegExp _paletteUse = RegExp(r'\bWebPalette\.([a-zA-Z0-9]+)\b');
final RegExp _partOf = RegExp(r"^part of\s+'([^']+)';", multiLine: true);
final RegExp _importDirective = RegExp(r"^(import|export)\b[^;]*;[ \t]*(//[^\n]*)?$", multiLine: true);
final RegExp _libraryDirective = RegExp(r"^library\b[^;]*;[ \t]*$", multiLine: true);

/// Một hằng trong bảng màu: mã ARGB, họ, bậc.
class PaletteEntry {
  const PaletteEntry(this.argb, this.family, this.step);
  final int argb;
  final String family;
  final int step;

  String get rgbHex => (argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0');
  int get alpha => (argb >> 24) & 0xFF;

  /// `neutral500` (đúng màu mặc định của web), `info600X1d4ed8` (màu khác cùng bậc), thêm `A1a` khi có độ trong suốt.
  String get name {
    final isDefault = defaultWebRamp(family)[step] == '#$rgbHex';
    final base = isDefault ? '$family$step' : '$family${step}X$rgbHex';
    return alpha == 0xFF ? base : '${base}A${alpha.toRadixString(16).padLeft(2, '0')}';
  }

  static final RegExp _namePattern = RegExp(r'^(primary|info|success|warning|danger|neutral)(\d+)(?:X([0-9a-f]{6}))?(?:A([0-9a-f]{2}))?$');

  /// Đọc ngược từ tên (bảng màu sinh lại hoàn toàn từ các tên đang dùng).
  static PaletteEntry? fromName(String name) {
    final m = _namePattern.firstMatch(name);
    if (m == null) return null;
    final family = m.group(1)!;
    final step = int.parse(m.group(2)!);
    final ramp = defaultWebRamp(family);
    final hex = m.group(3) ?? ramp[step]?.substring(1);
    if (hex == null) return null;
    final alpha = m.group(4) == null ? 0xFF : int.parse(m.group(4)!, radix: 16);
    return PaletteEntry((alpha << 24) | int.parse(hex, radix: 16), family, step);
  }

  static PaletteEntry? forArgb(int argb) {
    final slot = mapWebColor('#${(argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}');
    return slot == null ? null : PaletteEntry(argb, slot.family, slot.step);
  }
}

class CodemodResult {
  CodemodResult(this.changedFiles, this.replacements, this.palette);
  final Map<String, String> changedFiles; // đường dẫn → nội dung mới
  final int replacements;
  final String palette;
}

/// Quét [roots] (thư mục tương đối từ [projectDir]) và tính thay đổi; không ghi đĩa.
CodemodResult planCodemod(String projectDir, {List<String> roots = const ['lib', 'test']}) {
  final changed = <String, String>{};
  final needImport = <String>{};
  var replacements = 0;
  final used = <String>{};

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
    if (rel.startsWith(_skipDir)) continue;
    final original = File(path).readAsStringSync();
    // Tệp cần so đúng mã màu gốc (vd. test vẽ màu) tự loại ra bằng dấu này.
    if (original.contains(kSkipMarker)) continue;
    var text = original.replaceAllMapped(_colorLiteral, (m) {
      final entry = PaletteEntry.forArgb(int.parse(m.group(2)!, radix: 16));
      if (entry == null) return m.group(0)!;
      replacements++;
      return 'WebPalette.${entry.name}';
    });
    // Tên đã có nhưng thuật toán web đổi họ/bậc: đổi tên theo.
    text = text.replaceAllMapped(_paletteUse, (m) {
      final entry = PaletteEntry.fromName(m.group(1)!);
      if (entry == null) return m.group(0)!;
      final fresh = PaletteEntry.forArgb(entry.argb);
      if (fresh == null || fresh.name == entry.name) return m.group(0)!;
      replacements++;
      return 'WebPalette.${fresh.name}';
    });
    for (final m in _paletteUse.allMatches(text)) {
      used.add(m.group(1)!);
    }
    if (_paletteUse.hasMatch(text) && !text.contains(kPaletteImport)) needImport.add(path);
    if (text != original) changed[path] = text;
  }

  // Thêm import: tệp `part of` thì thêm vào tệp thư viện chính.
  for (final path in needImport) {
    var target = path;
    var text = changed[path] ?? File(path).readAsStringSync();
    final part = _partOf.firstMatch(text);
    if (part != null) {
      target = File(path).parent.uri.resolve(part.group(1)!).toFilePath();
      text = changed[target] ?? File(target).readAsStringSync();
    }
    // Thư viện và tệp `part` của nó cùng cần import: chỉ thêm một lần.
    if (text.contains(kPaletteImport)) continue;
    changed[target] = _addImport(text);
  }

  final entries = <String, PaletteEntry>{};
  for (final name in used) {
    final entry = PaletteEntry.fromName(name);
    if (entry != null) entries[entry.name] = entry;
  }
  return CodemodResult(changed, replacements, renderPalette(entries.values));
}

String _addImport(String text) {
  // Import phải đứng trước `part`: chèn sau import/export cuối cùng, không có thì sau `library`, không có nữa thì đầu tệp.
  final line = "import '$kPaletteImport';\n";
  final anchor = _importDirective.allMatches(text).lastOrNull ?? _libraryDirective.firstMatch(text);
  if (anchor == null) return '$line\n$text';
  final newline = text.indexOf('\n', anchor.end);
  if (newline == -1) return '$text\n$line';
  return '${text.substring(0, newline + 1)}$line${text.substring(newline + 1)}';
}

/// Nội dung `web_palette.g.dart`.
String renderPalette(Iterable<PaletteEntry> entries) {
  const order = ['primary', 'info', 'success', 'warning', 'danger', 'neutral'];
  final list = entries.toList()
    ..sort((a, b) {
      final f = order.indexOf(a.family).compareTo(order.indexOf(b.family));
      if (f != 0) return f;
      final s = a.step.compareTo(b.step);
      return s != 0 ? s : a.name.compareTo(b.name);
    });
  final b = StringBuffer()
    ..writeln('// TỆP SINH TỰ ĐỘNG bởi `dart run tool/web_theme_codemod.dart`, không sửa tay.')
    ..writeln('// Màu cứng của mobile, xếp vào họ/bậc màu của web (`mapColor` của tools/gen-ui-theme-tailwind.mjs): mặc định vẽ đúng màu')
    ..writeln('// gốc, công ty đổi họ màu ở trang Giao diện trên web thì đổi theo. Viết mã mới: dùng hằng ở đây hoặc màu theme,')
    ..writeln('// không viết `Color(0x...)` thuộc các họ màu (test `web_palette_guard_test.dart` chặn).')
    ..writeln('// ignore_for_file: constant_identifier_names')
    ..writeln()
    ..writeln("import 'ep_color.dart';")
    ..writeln()
    ..writeln('abstract final class WebPalette {');
  for (final e in list) {
    final argb = '0x${e.argb.toRadixString(16).padLeft(8, '0').toUpperCase()}';
    b.writeln('  static const ${e.name} = EpColor($argb, EpFamily.${e.family}, ${e.step});');
  }
  b.writeln('}');
  return b.toString();
}
