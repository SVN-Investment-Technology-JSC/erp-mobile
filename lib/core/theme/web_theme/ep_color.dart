import 'dart:ui' show Color;

/// Họ màu của web (`--ept-<họ>-<bậc>` trong `contracts-identity/ui-theme`): màu viết cứng trong mã thuộc họ nào thì đi theo họ đó
/// khi công ty đổi màu ở trang Giao diện trên web. `neutral` là tông xám (chữ phụ, viền, nền nhạt).
enum EpFamily { primary, info, success, warning, danger, neutral }

/// 11 bậc sắc độ, giống web `COLOR_STEPS`.
const List<int> kEpSteps = [50, 100, 200, 300, 400, 500, 600, 700, 800, 900, 950];

/// Màu đi theo cấu hình giao diện của công ty, y như web:
/// - Mặc định (công ty chưa đổi họ màu đó) vẽ đúng mã màu gốc trong mã nguồn, giao diện không đổi.
/// - Công ty đổi họ màu (vd. màu chủ đạo) thì vẽ bậc [step] của bảng sắc độ máy chủ gửi về, giữ độ trong suốt gốc.
///
/// Là hằng (`const`) nên dùng được ở mọi chỗ `const Color(...)` cũ. Giá trị đọc lúc vẽ nên đổi cấu hình thì cả ứng dụng đổi theo
/// (xem `WebThemeRefresh`). Họ và bậc do công cụ `tool/web_theme_codemod.dart` tính bằng đúng thuật toán của web.
class EpColor extends Color {
  // ignore: use_super_parameters
  const EpColor(int argb, this.family, this.step)
      : _argb = argb,
        super(argb);

  final int _argb;
  final EpFamily family;
  final int step;

  /// Màu gốc trong mã nguồn (mặc định của web).
  Color get original => Color(_argb);

  Color? get _tenant => EpColorRuntime.colorFor(family, step);

  // Kênh màu đọc lúc vẽ: theo cấu hình công ty nếu họ màu đã đổi, không thì màu gốc. Độ trong suốt luôn là của màu gốc.
  // ignore: overridden_fields
  @override
  double get r => _tenant?.r ?? super.r;

  // ignore: overridden_fields
  @override
  double get g => _tenant?.g ?? super.g;

  // ignore: overridden_fields
  @override
  double get b => _tenant?.b ?? super.b;

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is EpColor && other._argb == _argb && other.family == family && other.step == step);

  @override
  int get hashCode => Object.hash(_argb, family, step);

  @override
  String toString() => 'EpColor(0x${_argb.toRadixString(16).padLeft(8, '0')}, ${family.name}.$step)';
}

/// Bảng sắc độ các họ màu công ty ĐÃ ĐỔI (họ chưa đổi thì rỗng: [EpColor] vẽ màu gốc).
abstract final class EpColorRuntime {
  static final List<List<Color?>?> _ramps = List<List<Color?>?>.filled(EpFamily.values.length, null);
  static int _generation = 0;

  /// Tăng mỗi lần cấu hình màu đổi (để nơi khác biết cần vẽ lại).
  static int get generation => _generation;

  static int _slot(int step) => step ~/ 50;

  static Color? colorFor(EpFamily family, int step) {
    final ramp = _ramps[family.index];
    if (ramp == null) return null;
    final slot = _slot(step);
    return slot < ramp.length ? ramp[slot] : null;
  }

  static bool isOverridden(EpFamily family) => _ramps[family.index] != null;

  /// Đặt các họ màu công ty đã đổi: họ → (bậc → màu). Họ không có trong [overridden] trở về màu gốc.
  static void apply(Map<EpFamily, Map<int, Color>> overridden) {
    for (final family in EpFamily.values) {
      final ramp = overridden[family];
      if (ramp == null || ramp.isEmpty) {
        _ramps[family.index] = null;
        continue;
      }
      final list = List<Color?>.filled(_slot(950) + 1, null);
      ramp.forEach((step, color) {
        final slot = _slot(step);
        if (slot >= 0 && slot < list.length) list[slot] = Color(color.toARGB32() | 0xFF000000);
      });
      _ramps[family.index] = list;
    }
    _generation++;
  }

  /// Về mặc định (đăng xuất, đổi công ty, test).
  static void reset() => apply(const {});
}
