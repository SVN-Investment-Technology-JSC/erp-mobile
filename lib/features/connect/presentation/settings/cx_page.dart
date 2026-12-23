import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../data/api/connect_http.dart';
import '../customer/cx_theme.dart';

/// Trang cài đặt kiểu mẫu (màn 8–11): thanh xanh "‹ Tiêu đề" (+ nút phải, vd. "Lưu") và nội dung cuộn, lề 12 như `.body`.
class CxPage extends StatelessWidget {
  const CxPage({super.key, required this.title, required this.children, this.actions = const [], this.listKey, this.onBack});
  final String title;
  final List<Widget> children;
  final List<Widget> actions;
  final Key? listKey;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Cx.surface,
    appBar: CxTopBar(title: title, actions: actions, onBack: onBack),
    body: SafeArea(
      top: false,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(key: listKey, padding: const EdgeInsets.fromLTRB(12, 6, 12, 24), children: children),
        ),
      ),
    ),
  );
}

/// Nút chữ trên thanh xanh (mẫu màn 9: "Lưu").
class CxBarButton extends StatelessWidget {
  const CxBarButton(this.label, {super.key, required this.onPressed});
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => TextButton(
    style: TextButton.styleFrom(foregroundColor: Cx.primaryText, disabledForegroundColor: Cx.onPrimaryMuted, minimumSize: const Size(56, 48), textStyle: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700)),
    onPressed: onPressed,
    child: Text(label),
  );
}

/// Câu lỗi hiện cho khách: câu tiếng Việt của máy chủ nếu có, mất mạng / không rõ thì câu chung.
String cxErrorText(Object e) {
  if (e is ConnectApiException) {
    if (e.network) return 'connect.account.error_network'.tr();
    if (e.status == 429) return 'connect.account.error_rate'.tr();
    final m = (e.message ?? '').trim();
    if (m.isNotEmpty) return m;
  }
  return 'connect.account.error_generic'.tr();
}

/// Hộp xác nhận kiểu mẫu (nút chính đỏ khi [danger]).
Future<bool> cxConfirm(BuildContext context, {required String title, String? body, required String confirm, bool danger = true, Key? confirmKey}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => cxThemed(
      ctx,
      AlertDialog(
        backgroundColor: Cx.surface,
        title: Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Cx.text)),
        content: body == null ? null : Text(body, style: const TextStyle(color: Cx.text, height: 1.4)),
        actions: [
          TextButton(style: TextButton.styleFrom(minimumSize: const Size(48, 48), foregroundColor: Cx.muted), onPressed: () => Navigator.pop(ctx, false), child: Text('connect.common.cancel'.tr())),
          TextButton(
            key: confirmKey,
            style: TextButton.styleFrom(minimumSize: const Size(48, 48), foregroundColor: danger ? Cx.danger : Cx.primary),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(confirm, style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    ),
  );
  return ok == true;
}

/// Bộ chọn một giá trị dạng danh sách (thay `<select>` của web: "Mãi mãi ▾", "Không ▾").
Future<T?> cxPick<T>(BuildContext context, {required String title, required List<(T, String)> options, required T selected, Set<T> disabled = const {}}) {
  return showModalBottomSheet<T>(
    context: context,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: Cx.surface,
    builder: (ctx) => cxThemed(
      ctx,
      SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 6), child: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Cx.text))),
            for (final (value, label) in options)
              ListTile(
                key: Key('cxPick_$value'),
                minTileHeight: 50,
                enabled: !disabled.contains(value),
                title: Text(label, style: TextStyle(color: disabled.contains(value) ? Cx.muted : Cx.text, fontWeight: value == selected ? FontWeight.w700 : FontWeight.w500)),
                trailing: value == selected ? const Icon(LucideIcons.check, color: Cx.primary) : null,
                onTap: () => Navigator.pop(ctx, value),
              ),
          ],
        ),
      ),
    ),
  );
}
