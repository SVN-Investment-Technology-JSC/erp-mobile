import 'package:flutter/material.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/connect_services.dart';
import '../../domain/connect_models.dart';
import '../../data/api/api_connect_repositories.dart' show pairingCodeOf;
import '../auth/connect_qr_scanner.dart';
import '../connect_style.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

/// THIẾT BỊ CŨ: duyệt đăng nhập cho thiết bị mới. Nhận mã/link từ QR (hoặc dán), hiện TÊN thiết bị mới để khách xác nhận, rồi duyệt/từ chối.
/// Duyệt thì thiết bị mới nhận các thẻ doanh nghiệp trong ví của máy này (thẻ mới, mỗi thiết bị riêng, thu hồi được trong "Thiết bị").
/// Trả `true` nếu đã duyệt.
Future<bool> approveDeviceLogin(BuildContext context, AuthProvider auth, String codeOrLink) async {
  final services = ConnectServices.instance..ensureReady();
  final wallet = auth.customerWallet;
  if (wallet.isEmpty) return false;
  ConnectDeviceLoginPreview preview;
  try {
    preview = await services.auth.previewDeviceLogin(auth.customerSession ?? wallet.first, codeOrLink);
  } catch (_) {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('connect.device.invalid'.tr())));
    return false;
  }
  if (!context.mounted) return false;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => _ApproveDialog(preview: preview, expectedCode: pairingCodeOf(codeOrLink)),
  );
  if (ok == null) return false;
  try {
    await services.auth.answerDeviceLogin(auth.customerSession ?? wallet.first, codeOrLink, approve: ok);
    return ok;
  } catch (_) {
    return false;
  }
}

/// Mở bộ quét/dán mã rồi chạy [approveDeviceLogin].
Future<bool> scanAndApproveDevice(BuildContext context, AuthProvider auth) async {
  final raw = await ConnectScanners.scanner.scan(context, title: 'connect.device.scan_title'.tr(), hint: 'connect.device.scan_hint'.tr());
  if (raw == null || raw.isEmpty || !context.mounted) return false;
  return approveDeviceLogin(context, auth, raw);
}

/// Màn duyệt: tên máy, địa chỉ đã che, thời điểm; người duyệt PHẢI GÕ LẠI mã ngắn đang hiện trên máy mới (không tự điền từ link/QR) và chỉ duyệt máy của chính mình.
class _ApproveDialog extends StatefulWidget {
  const _ApproveDialog({required this.preview, required this.expectedCode});
  final ConnectDeviceLoginPreview preview;
  final String expectedCode;

  @override
  State<_ApproveDialog> createState() => _ApproveDialogState();
}

class _ApproveDialogState extends State<_ApproveDialog> {
  final _ctl = TextEditingController();

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  bool get _matches => pairingCodeOf(_ctl.text) == widget.expectedCode && widget.expectedCode.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final p = widget.preview;
    return AlertDialog(
      title: Text('connect.device.approve_title'.tr()),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(p.deviceName, key: const Key('approveDeviceName'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            if (p.maskedAddress.isNotEmpty) Text(p.maskedAddress, key: const Key('approveDeviceAddress'), style: const TextStyle(color: ConnectStyle.muted)),
            Text(connectShortTime(p.requestedAt), style: const TextStyle(color: ConnectStyle.muted, fontSize: 12.5)),
            const SizedBox(height: 12),
            TextField(
              key: const Key('deviceCodeInput'),
              controller: _ctl,
              autofocus: true,
              autocorrect: false,
              textCapitalization: TextCapitalization.characters,
              decoration: ConnectStyle.field('connect.device.type_code'.tr()),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 8),
            Text('connect.device.own_only'.tr(), style: const TextStyle(fontSize: 12.5, color: WebPalette.warning700Xb45309)),
          ],
        ),
      ),
      actions: [
        TextButton(key: const Key('deviceDeny'), style: TextButton.styleFrom(minimumSize: const Size(48, 48)), onPressed: () => Navigator.pop(context, false), child: Text('connect.device.deny'.tr())),
        TextButton(
          key: const Key('deviceApprove'),
          style: TextButton.styleFrom(minimumSize: const Size(48, 48), foregroundColor: ConnectStyle.brandDark),
          onPressed: _matches ? () => Navigator.pop(context, true) : null,
          child: Text('connect.device.approve'.tr()),
        ),
      ],
    );
  }
}
