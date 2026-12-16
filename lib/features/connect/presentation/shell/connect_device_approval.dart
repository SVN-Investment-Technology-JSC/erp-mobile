import 'package:flutter/material.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/connect_services.dart';
import '../../domain/connect_models.dart';
import '../auth/connect_qr_scanner.dart';
import '../connect_style.dart';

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
    builder: (ctx) => AlertDialog(
      title: Text('connect.device.approve_title'.tr()),
      content: Text('connect.device.approve_body'.tr(args: {'name': preview.deviceName})),
      actions: [
        TextButton(key: const Key('deviceDeny'), style: TextButton.styleFrom(minimumSize: const Size(48, 48)), onPressed: () => Navigator.pop(ctx, false), child: Text('connect.device.deny'.tr())),
        TextButton(
          key: const Key('deviceApprove'),
          style: TextButton.styleFrom(minimumSize: const Size(48, 48), foregroundColor: ConnectStyle.brandDark),
          onPressed: () => Navigator.pop(ctx, true),
          child: Text('connect.device.approve'.tr()),
        ),
      ],
    ),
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
