import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/i18n/app_i18n.dart';
import '../../../core/lifecycle/polling_controller.dart';
import '../../../core/theme/colors.dart';
import '../../../shared/widgets/in_app_file_viewer_screen.dart';
import '../../auth/presentation/providers/auth_provider.dart';
import 'google_drive_models.dart';
import 'google_drive_repository.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Mở một liên kết bằng trình duyệt trong app (thay được khi test).
typedef GoogleUrlOpener = Future<bool> Function(Uri url);
Future<bool> _defaultOpener(Uri url) => launchUrl(url, mode: LaunchMode.inAppBrowserView);

class GoogleDriveActions {
  GoogleDriveActions._();
  static GoogleUrlOpener opener = _defaultOpener;

  /// Trang web Tài liệu (Picker của Google chỉ chạy ở web): mobile chế độ chọn tệp mở trang này trong trình duyệt trong app.
  static Uri get webPage => Uri.parse('${AuthProvider.authBaseUrl}/shared#google-drive/add');
}

void _snack(BuildContext context, String text) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text), behavior: SnackBarBehavior.floating));
}

/// Kết nối Google: mở `authUrl` bằng trình duyệt trong app; Google gọi lại máy chủ (không cần cookie) rồi máy chủ chuyển về deep link.
Future<bool> connectGoogleDrive(BuildContext context, GoogleDriveRepository repo, {bool readonly = false}) async {
  try {
    final url = await repo.connect(readonly: readonly);
    if (url.isEmpty) throw const GoogleDriveException('Không kết nối được Google Drive.');
    return await GoogleDriveActions.opener(Uri.parse(url));
  } on GoogleDriveException catch (e) {
    if (context.mounted) _snack(context, e.message);
    return false;
  }
}

({String ext, String type}) googlePreviewType(String mime) {
  switch (mime) {
    case 'application/vnd.google-apps.document':
    case 'application/vnd.google-apps.presentation':
      return (ext: 'pdf', type: 'application/pdf');
    case 'application/vnd.google-apps.spreadsheet':
      return (ext: 'xlsx', type: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet');
    case 'application/vnd.google-apps.drawing':
      return (ext: 'png', type: 'image/png');
    default:
      return (ext: '', type: mime);
  }
}

String _withExt(String name, String ext) => ext.isEmpty || name.toLowerCase().endsWith('.$ext') ? name : '$name.$ext';

/// Xem hoặc tải một lối tắt bằng token của CHÍNH người xem. Các trạng thái: chưa kết nối (mời kết nối), không có quyền (nói rõ email của họ),
/// cần "Cho phép" (quyền hẹp: Picker chỉ chạy ở web nên mở trang web Tài liệu), tạm không dùng được; có quyền thì xem ngay bằng bộ xem sẵn có.
Future<void> openGoogleShortcut(BuildContext context, GoogleDriveRepository repo, GoogleDriveShortcut shortcut, {bool download = false, String? format}) async {
  GoogleDriveViewAccess access;
  try {
    access = await repo.access(shortcut.id);
  } on GoogleDriveException catch (e) {
    if (context.mounted) _snack(context, e.message);
    return;
  }
  if (!context.mounted) return;
  switch (access.state) {
    case GoogleViewState.notConnected:
      await _gate(context, title: 'gdrive.gate.connect'.tr(), actionLabel: 'gdrive.connect'.tr(), onAction: () => connectGoogleDrive(context, repo));
    case GoogleViewState.noAccess:
      await _gate(context, title: access.message ?? 'gdrive.gate.no_access'.tr(args: {'email': access.email ?? ''}));
    case GoogleViewState.needsGrant:
      await _gate(context, title: 'gdrive.gate.needs_grant'.tr(), actionLabel: 'gdrive.open_web'.tr(), onAction: () => GoogleDriveActions.opener(GoogleDriveActions.webPage));
    case GoogleViewState.unavailable:
      await _gate(context, title: access.message ?? 'gdrive.gate.unavailable'.tr());
    case GoogleViewState.ok:
      if (shortcut.isFolder || access.isFolder) {
        final link = shortcut.webViewLink;
        if (link != null) await GoogleDriveActions.opener(Uri.parse(link));
        return;
      }
      await _stream(context, repo, shortcut, access, download: download, format: format);
  }
}

Future<void> _gate(BuildContext context, {required String title, String? actionLabel, Future<Object?> Function()? onAction}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      content: Text(title, key: const Key('gdriveGateText')),
      actions: [
        TextButton(style: TextButton.styleFrom(minimumSize: const Size(48, 48)), onPressed: () => Navigator.pop(ctx), child: Text('common.close'.tr())),
        if (actionLabel != null)
          TextButton(
            key: const Key('gdriveGateAction'),
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: () async {
              Navigator.pop(ctx);
              await onAction?.call();
            },
            child: Text(actionLabel),
          ),
      ],
    ),
  );
}

Future<void> _stream(BuildContext context, GoogleDriveRepository repo, GoogleDriveShortcut s, GoogleDriveViewAccess access, {required bool download, String? format}) async {
  final progress = ValueNotifier<double?>(null);
  var cancelled = false;
  final dialog = showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (_) => ValueListenableBuilder<double?>(
      valueListenable: progress,
      builder: (_, v, _) => AlertDialog(
        content: Row(children: [SizedBox(width: 28, height: 28, child: CircularProgressIndicator(value: v, strokeWidth: 3)), const SizedBox(width: 14), Expanded(child: Text(s.name, maxLines: 2, overflow: TextOverflow.ellipsis))]),
      ),
    ),
  ).then((_) => cancelled = true);
  try {
    final bytes = await repo.content(s.id, download: download, format: format, onProgress: (r, t) => progress.value = t > 0 ? r / t : null);
    if (cancelled || !context.mounted) return;
    Navigator.of(context, rootNavigator: true).pop();
    final t = access.isGoogleApp ? googlePreviewType(access.contentType) : (ext: '', type: access.contentType);
    var name = access.fileName.isEmpty ? s.name : access.fileName;
    if (download && access.isGoogleApp) {
      name = _withExt(name, format == 'pdf' ? 'pdf' : googleOfficeExt(access.contentType));
    } else {
      name = _withExt(name, t.ext);
    }
    await InAppFileViewerScreen.open(context, fileName: name, initialBytes: bytes, contentType: download && access.isGoogleApp ? null : t.type);
  } on GoogleDriveException catch (e) {
    if (context.mounted && !cancelled) Navigator.of(context, rootNavigator: true).pop();
    if (!context.mounted) return;
    if (e.notConnected || e.needsGrant || e.noAccess) {
      await _gate(context, title: e.message);
    } else {
      _snack(context, e.tooLarge ? 'gdrive.too_large'.tr() : e.message);
    }
  } finally {
    try {
      await dialog;
    } catch (_) {}
    progress.dispose();
  }
}

String googleOfficeExt(String mime) => switch (mime) {
  'application/vnd.google-apps.document' => 'docx',
  'application/vnd.google-apps.spreadsheet' => 'xlsx',
  'application/vnd.google-apps.presentation' => 'pptx',
  'application/vnd.google-apps.drawing' => 'png',
  _ => '',
};

/// Tiến độ nhập/xuất (hỏi lại mỗi 3 giây khi còn việc): trạng thái từng tệp, lỗi, "Thử lại", dọn.
Future<void> showGoogleTransfers(BuildContext context, GoogleDriveRepository repo, {String? batchId}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    builder: (_) => GoogleTransfersSheet(repo: repo, batchId: batchId),
  );
}

class GoogleTransfersSheet extends StatefulWidget {
  const GoogleTransfersSheet({super.key, required this.repo, this.batchId, this.pollInterval = const Duration(seconds: 3)});
  final GoogleDriveRepository repo;
  final String? batchId;
  final Duration pollInterval;

  @override
  State<GoogleTransfersSheet> createState() => _GoogleTransfersSheetState();
}

class _GoogleTransfersSheetState extends State<GoogleTransfersSheet> {
  List<GoogleDriveTransfer> _items = const [];
  bool _loaded = false;
  String? _error;
  PollingController? _poll;

  @override
  void initState() {
    super.initState();
    _load();
    _poll = PollingController(name: 'gdrive_transfers', interval: widget.pollInterval, onTick: () async {
      if (_items.any((t) => t.active)) await _load();
    })..start();
  }

  @override
  void dispose() {
    _poll?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final l = await widget.repo.transfers(batchId: widget.batchId);
      if (mounted) setState(() { _items = l; _loaded = true; _error = null; });
    } on GoogleDriveException catch (e) {
      if (mounted) setState(() { _loaded = true; _error = e.message; });
    }
  }

  Future<void> _run(Future<void> Function() f) async {
    try {
      await f();
      await _load();
    } on GoogleDriveException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 8), child: Align(alignment: Alignment.centerLeft, child: Text('gdrive.transfers'.tr(), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)))),
        if (_error != null) Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: Text(_error!, key: const Key('transfersError'), style: const TextStyle(color: WebPalette.danger600Xb91c1c, fontSize: 13))),
        Flexible(
          child: !_loaded
              ? const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
              : _items.isEmpty
              ? Padding(padding: const EdgeInsets.all(32), child: Text('gdrive.transfers_empty'.tr(), style: const TextStyle(color: AppColors.slate500)))
              : ListView(
                  shrinkWrap: true,
                  children: [
                    for (final t in _items)
                      ListTile(
                        key: Key('transfer_${t.id}'),
                        minTileHeight: 56,
                        leading: _icon(t),
                        title: Text(t.name, maxLines: 2, overflow: TextOverflow.ellipsis),
                        subtitle: Text(_label(t), style: TextStyle(fontSize: 12.5, color: t.status == GoogleTransferStatus.failed ? WebPalette.danger600Xb91c1c : AppColors.slate500)),
                        trailing: t.status == GoogleTransferStatus.failed
                            ? TextButton(key: Key('retry_${t.id}'), style: TextButton.styleFrom(minimumSize: const Size(48, 48)), onPressed: () => _run(() => widget.repo.retryTransfer(t.id)), child: Text('common.retry'.tr()))
                            : (t.status == GoogleTransferStatus.done
                                  ? IconButton(tooltip: 'common.close'.tr(), constraints: const BoxConstraints(minWidth: 48, minHeight: 48), icon: const Icon(LucideIcons.x, size: 18), onPressed: () => _run(() => widget.repo.dismissTransfer(t.id)))
                                  : null),
                      ),
                  ],
                ),
        ),
        const SizedBox(height: 12),
      ],
    );
  }

  Widget _icon(GoogleDriveTransfer t) => switch (t.status) {
    GoogleTransferStatus.done => const Icon(LucideIcons.circleCheck, color: WebPalette.success500),
    GoogleTransferStatus.failed => const Icon(LucideIcons.circleAlert, color: WebPalette.danger600Xb91c1c),
    _ => const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.5)),
  };

  String _label(GoogleDriveTransfer t) {
    final dir = t.isImport ? 'gdrive.import'.tr() : 'gdrive.export'.tr();
    return switch (t.status) {
      GoogleTransferStatus.queued => '$dir · ${'gdrive.queued'.tr()}',
      GoogleTransferStatus.running => '$dir · ${'gdrive.running'.tr()}',
      GoogleTransferStatus.done => '$dir · ${'gdrive.done'.tr()}',
      GoogleTransferStatus.failed => t.error ?? 'gdrive.failed'.tr(),
    };
  }
}
