import 'package:flutter/material.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../domain/connect_links.dart';
import '../connect_style.dart';

/// Quét QR / nhập mã trong app. Giao diện cắm được: bản mặc định cho DÁN link hoặc gõ mã ngắn (dùng được mọi máy, không cần quyền camera);
/// bản quét bằng camera (thư viện nhận QR) gắn vào đây khi đã kiểm tra build gốc trên máy thật. Khách quét QR mời bằng camera điện thoại
/// vẫn mở thẳng app qua App Links/Universal Links.
abstract class ConnectQrScanner {
  /// Trả nội dung quét được (link hoặc mã), null nếu huỷ.
  Future<String?> scan(BuildContext context, {required String title, required String hint});
}

class PasteConnectQrScanner implements ConnectQrScanner {
  const PasteConnectQrScanner();

  @override
  Future<String?> scan(BuildContext context, {required String title, required String hint}) {
    return showDialog<String>(
      context: context,
      builder: (ctx) => _PasteDialog(title: title, hint: hint),
    );
  }
}

class _PasteDialog extends StatefulWidget {
  const _PasteDialog({required this.title, required this.hint});
  final String title;
  final String hint;

  @override
  State<_PasteDialog> createState() => _PasteDialogState();
}

class _PasteDialogState extends State<_PasteDialog> {
  final _ctl = TextEditingController();

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        key: const Key('scanInput'),
        controller: _ctl,
        autofocus: true,
        autocorrect: false,
        decoration: ConnectStyle.field(widget.hint),
        onSubmitted: (v) => Navigator.pop(context, v.trim()),
      ),
      actions: [
        TextButton(style: TextButton.styleFrom(minimumSize: const Size(48, 48)), onPressed: () => Navigator.pop(context), child: Text('connect.common.cancel'.tr())),
        TextButton(
          key: const Key('scanOk'),
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: () => Navigator.pop(context, _ctl.text.trim()),
          child: Text('connect.common.continue'.tr()),
        ),
      ],
    );
  }
}

/// Điểm cấp bộ quét (thay được khi test).
class ConnectScanners {
  ConnectScanners._();
  static ConnectQrScanner scanner = const PasteConnectQrScanner();
}

/// Chuẩn hoá nội dung quét/dán thành [ConnectLink]: nhận link đầy đủ, hoặc cặp `mã-dn/mã-mời` gõ tay.
ConnectLink? connectLinkFromScan(String raw) {
  final t = raw.trim();
  if (t.isEmpty) return null;
  final direct = ConnectLink.tryParse(t);
  if (direct != null) return direct;
  final parts = t.split(RegExp(r'[/\s]+')).where((e) => e.isNotEmpty).toList();
  if (parts.length == 2) return ConnectLink.tryParse('${ConnectLink.customScheme}://${ConnectLink.customHost}/${parts[0]}/${ConnectLink.inviteSegment}/${parts[1]}');
  return null;
}
