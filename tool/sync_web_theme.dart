// Chép mặc định giao diện của web vào mobile.
//
//   dart run tool/sync_web_theme.dart <đường dẫn web-theme-defaults.json>
//
// Tệp nguồn ở repo web: packages/contracts/identity/mobile/web-theme-defaults.json (test web báo khi token giao diện đổi mà tệp
// chưa sinh lại). Mỗi lần web đổi token giao diện: sinh lại tệp đó ở web rồi chạy lệnh này ở mobile và commit.
// Cấu hình RIÊNG của từng công ty thì app tự lấy từ máy chủ lúc chạy, không cần lệnh này.
import 'dart:convert';
import 'dart:io';

const String _out = 'lib/core/theme/web_theme/web_theme_defaults.g.dart';

void main(List<String> args) {
  if (args.isEmpty) {
    stderr.writeln('Cách dùng: dart run tool/sync_web_theme.dart <web-theme-defaults.json>');
    exit(2);
  }
  final raw = File(args.first).readAsStringSync();
  final json = jsonDecode(raw) as Map<String, dynamic>;
  final defaults = json['defaults'];
  if (defaults is! Map) {
    stderr.writeln('Tệp không có mục "defaults".');
    exit(1);
  }
  final pretty = const JsonEncoder.withIndent('  ').convert(defaults);
  if (pretty.contains("'''")) throw StateError('JSON có chuỗi không nhúng được.');
  File(_out).writeAsStringSync('''// TỆP SINH TỰ ĐỘNG bởi `dart run tool/sync_web_theme.dart`, không sửa tay.
// Mặc định giao diện của web (packages/contracts/identity/mobile/web-theme-defaults.json, phiên bản ${json['version']}):
// dùng khi chưa lấy được cấu hình của công ty (lần đầu mở app, mất mạng, máy chủ cũ).

const int kWebThemeDefaultsVersion = ${json['version']};

const String kWebThemeDefaultsJson = r\'\'\'
$pretty
\'\'\';
''');
  stdout.writeln('Đã ghi $_out');
}
