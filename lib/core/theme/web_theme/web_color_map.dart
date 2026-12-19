// Chép NGUYÊN thuật toán xếp màu của web (`tools/gen-ui-theme-tailwind.mjs`, hàm `mapColor`): màu cứng dạng `#rrggbb` thuộc họ nào,
// bậc nào. Web dùng nó để màu khoá cứng trong mã đi theo họ màu công ty cấu hình; mobile dùng y hệt để hai bên đổi màu giống nhau.
// Không phụ thuộc Flutter (công cụ `tool/web_theme_codemod.dart` chạy bằng `dart run`). Test so với bảng kết quả xuất từ web.
import 'dart:math' as math;

/// Kết quả xếp màu: họ (`primary`, `info`, `success`, `warning`, `danger`, `neutral`) và bậc (50…950).
class WebColorSlot {
  const WebColorSlot(this.family, this.step);
  final String family;
  final int step;

  @override
  bool operator ==(Object other) => other is WebColorSlot && other.family == family && other.step == step;

  @override
  int get hashCode => Object.hash(family, step);

  @override
  String toString() => '$family-$step';
}

const List<int> _steps = [50, 100, 200, 300, 400, 500, 600, 700, 800, 900, 950];
const Map<int, (bool, double)> _mix = {
  50: (true, 0.92),
  100: (true, 0.84),
  200: (true, 0.68),
  300: (true, 0.5),
  400: (true, 0.25),
  500: (true, 0),
  600: (false, 0.12),
  700: (false, 0.28),
  800: (false, 0.44),
  900: (false, 0.6),
  950: (false, 0.76),
};
const Map<String, String> _base = {
  'primary': '#ffc90a',
  'info': '#2563eb',
  'success': '#16a34a',
  'warning': '#f59e0b',
  'danger': '#dc2626',
};
const Map<int, String> _slate = {
  50: '#f8fafc', 100: '#f1f5f9', 200: '#e2e8f0', 300: '#cbd5e1', 400: '#94a3b8', 500: '#64748b',
  600: '#475569', 700: '#334155', 800: '#1e293b', 900: '#0f172a', 950: '#020617',
};
const Map<int, String> _gray = {
  50: '#f9fafb', 100: '#f3f4f6', 200: '#e5e7eb', 300: '#d1d5db', 400: '#9ca3af', 500: '#6b7280',
  600: '#4b5563', 700: '#374151', 800: '#1f2937', 900: '#111827', 950: '#030712',
};

List<int> _rgb(String hex) => [for (final i in [1, 3, 5]) int.parse(hex.substring(i, i + 2), radix: 16)];

// Như `Math.round` của JS (làm tròn .5 lên), để bảng sắc độ trùng từng chữ số với web.
int _jsRound(num x) => (x + 0.5).floor();

String _toHex(List<num> c) =>
    '#${c.map((x) => math.max(0, math.min(255, _jsRound(x))).toRadixString(16).padLeft(2, '0')).join()}';

Map<int, String> _ramp(String base) {
  final rgb = _rgb(base);
  return {
    for (final s in _steps)
      s: _toHex([for (final v in rgb) v + ((_mix[s]!.$1 ? 255 : 0) - v) * _mix[s]!.$2]),
  };
}

final Map<String, Map<int, String>> _ramps = {for (final e in _base.entries) e.key: _ramp(e.value)};

/// [hue, lightness, saturation] như hàm `hsl` của web.
List<double> _hsl(String hex) {
  final c = _rgb(hex).map((x) => x / 255).toList();
  final r = c[0], g = c[1], b = c[2];
  final mx = math.max(r, math.max(g, b)), mn = math.min(r, math.min(g, b));
  final l = (mx + mn) / 2, d = mx - mn;
  if (d == 0) return [0, l, 0];
  final s = d / (1 - (2 * l - 1).abs());
  double hue;
  if (mx == r) {
    hue = ((g - b) / d).remainder(6); // `%` của JS giữ dấu như `remainder`
  } else if (mx == g) {
    hue = (b - r) / d + 2;
  } else {
    hue = (r - g) / d + 4;
  }
  hue = (hue * 60 + 360).remainder(360);
  return [hue, l, s];
}

int _dist(String a, String b) {
  final x = _rgb(a), y = _rgb(b);
  var sum = 0;
  for (var i = 0; i < 3; i++) {
    sum += (x[i] - y[i]).abs();
  }
  return sum;
}

int? _neutralStep(String hex) {
  int? bestDist;
  int? bestStep;
  for (final set in [_slate, _gray]) {
    for (final e in set.entries) {
      final d = _dist(hex, e.value);
      if (bestDist == null || d < bestDist) {
        bestDist = d;
        bestStep = e.key;
      }
    }
  }
  return bestDist != null && bestDist <= 14 ? bestStep : null;
}

String? _family(String hex) {
  final hsl = _hsl(hex);
  final hue = hsl[0], l = hsl[1], s = hsl[2];
  if (s < 0.3 || l > 0.985 || l < 0.03) return null;
  if (hue >= 345 || hue < 15) return 'danger';
  if (hue < 38) return 'warning';
  if (hue < 62) return 'primary';
  if (hue < 170) return 'success';
  if (hue < 255) return 'info';
  return null;
}

/// Xếp màu `#rrggbb` vào họ/bậc như web; `null` khi màu giữ nguyên (tím, hồng, trắng, đen, xám đậm lạ).
WebColorSlot? mapWebColor(String hex) {
  final h = hex.toLowerCase();
  final n = _neutralStep(h);
  if (n != null) return WebColorSlot('neutral', n);
  final f = _family(h);
  if (f == null) return null;
  final l = _hsl(h)[1];
  final ramp = _ramps[f]!;
  var best = _steps.first;
  for (final s in _steps) {
    if ((_hsl(ramp[s]!)[1] - l).abs() < (_hsl(ramp[best]!)[1] - l).abs()) best = s;
  }
  return WebColorSlot(f, best);
}

/// Bảng sắc độ mặc định của họ (dùng cho test đối chiếu với web).
Map<int, String> defaultWebRamp(String family) => family == 'neutral' ? _slate : _ramps[family]!;
