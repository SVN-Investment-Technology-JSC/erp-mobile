import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../../../../core/theme/web_theme/connect_customer_palette.dart';
import '../../../../core/theme/web_theme/web_theme_refresh.dart';
import '../../data/connect_brand_themes.dart';

/// Vùng màn khách vẽ theo màu ERP của doanh nghiệp [tenantCode] (null / `ca-nhan` = mặc định ERP). Vỏ khách bọc theo doanh nghiệp đang mở,
/// khung chat theo doanh nghiệp của hội thoại, màn mời/đăng nhập bọc `null`. Vùng dựng SAU (màn trên cùng) quyết định màu đang hiện;
/// đóng màn thì màu trở về vùng bên dưới. Bảng màu đã lưu dùng ngay, bản mới của máy chủ về thì đổi theo (vẽ lại, giữ màn đang mở).
class CxBrand extends StatefulWidget {
  const CxBrand({super.key, required this.tenantCode, required this.child});

  final String? tenantCode;
  final Widget child;

  @override
  State<CxBrand> createState() => _CxBrandState();
}

class _CxBrandState extends State<CxBrand> {
  late final Object _token;
  final _themes = ConnectBrandThemes.instance;

  @override
  void initState() {
    super.initState();
    _wireRepaint();
    _token = CxPaletteRuntime.push(_themes.paletteOf(widget.tenantCode));
    _themes.addListener(_sync);
    _themes.ensure(widget.tenantCode);
  }

  @override
  void didUpdateWidget(CxBrand oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tenantCode != widget.tenantCode) {
      _sync();
      _themes.ensure(widget.tenantCode);
    }
  }

  void _sync() => CxPaletteRuntime.update(_token, _themes.paletteOf(widget.tenantCode));

  @override
  void dispose() {
    _themes.removeListener(_sync);
    CxPaletteRuntime.remove(_token);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

bool _wired = false;
bool _repaintQueued = false;

/// Màu [CxColor] là hằng: đổi bảng màu thì vẽ lại cả app sau khung hình hiện tại (như đổi theme nhân viên, giữ màn đang mở).
void _wireRepaint() {
  if (_wired) return;
  _wired = true;
  CxPaletteRuntime.changes.addListener(() {
    if (_repaintQueued) return;
    _repaintQueued = true;
    final binding = SchedulerBinding.instance;
    binding.addPostFrameCallback((_) {
      _repaintQueued = false;
      WebThemeRefresh.repaintAll();
    });
    binding.scheduleFrame();
  });
}
