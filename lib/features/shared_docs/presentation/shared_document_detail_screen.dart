import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/i18n/app_i18n.dart';
import '../../../core/theme/colors.dart';
import '../../../shared/widgets/in_app_file_viewer_screen.dart';
import '../../auth/presentation/providers/auth_provider.dart';
import '../data/shared_repository.dart';
import '../domain/shared_models.dart';
import '../google/google_drive_actions.dart';
import '../google/google_drive_models.dart';
import '../google/google_drive_repository.dart';
import '../google/google_drive_screen.dart';
import '../google/google_shortcut_widgets.dart';
import 'shared_forms.dart';
import 'shared_widgets.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Chi tiết một tài liệu công ty (web `DocumentDetail`): thông tin hồ sơ, phiên bản, nhật ký truy cập, xem trước, tải xuống,
/// phiên bản mới, khoá, lưu trữ, nhân bản, chuyển vào Thùng rác. Trả `true` khi dữ liệu đã đổi.
class SharedDocumentDetailScreen extends StatefulWidget {
  final String documentId;
  final SharedCapabilities caps;
  final FolderRights rights;
  /// Thay được khi test.
  final GoogleDriveRepository? googleRepo;
  const SharedDocumentDetailScreen({super.key, required this.documentId, required this.caps, required this.rights, this.googleRepo});

  @override
  State<SharedDocumentDetailScreen> createState() => _SharedDocumentDetailScreenState();
}

class _SharedDocumentDetailScreenState extends State<SharedDocumentDetailScreen> {
  final _repo = SharedRepository.instance;
  SharedDocument? _doc;
  String? _error;
  bool _busy = false;
  bool _changed = false;
  late final GoogleDriveRepository _google = widget.googleRepo ?? GoogleDriveRepository.instance;
  GoogleDriveStatus _gStatus = GoogleDriveStatus.off;

  static const _previewable = {'application/pdf', 'image/jpeg', 'image/png', 'image/gif', 'image/webp'};

  @override
  void initState() {
    super.initState();
    _load();
    _google.status().then((st) {
      if (mounted) setState(() => _gStatus = st);
    });
  }

  /// "Xuất lên Drive": máy chủ chép bản sao sang Google Drive của người dùng (nền, có tiến độ + thử lại). Chưa kết nối thì mời kết nối.
  Future<void> _exportToDrive() async {
    final d = _doc;
    if (d == null) return;
    if (!_gStatus.connected) {
      await Navigator.push(context, MaterialPageRoute(builder: (_) => GoogleDriveScreen(repo: _google)));
      final st = await _google.status();
      if (mounted) setState(() => _gStatus = st);
      return;
    }
    try {
      final batch = await _google.exportDocuments([d.id]);
      if (mounted) await showGoogleTransfers(context, _google, batchId: batch.isEmpty ? null : batch.first.batchId);
    } on GoogleDriveException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _load() async {
    try {
      final d = await _repo.document(widget.documentId);
      if (!mounted) return;
      setState(() {
        _doc = d;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  void _toast(String m, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(m), backgroundColor: error ? WebPalette.danger500 : null, behavior: SnackBarBehavior.floating));
  }

  Future<void> _run(Future<void> Function() action, {String? done, bool close = false}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      _changed = true;
      if (done != null) _toast(done);
      if (close) {
        if (mounted) Navigator.pop(context, true);
        return;
      }
      await _load();
    } catch (e) {
      _toast(e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _open({String? versionId, required bool download}) async {
    final d = _doc;
    if (d == null) return;
    try {
      final ticket = await _repo.downloadTicket(d.id, versionId: versionId, preview: !download);
      if (!mounted) return;
      if (download) {
        await InAppFileViewerScreen.downloadAndShare(context, fileName: ticket.fileName, url: ticket.url);
      } else {
        await InAppFileViewerScreen.open(context, fileName: ticket.fileName, url: ticket.url, contentType: ticket.contentType);
      }
    } catch (e) {
      _toast(e.toString(), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _doc;
    final myId = context.read<AuthProvider>().userId ?? '';
    final rights = widget.rights;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _changed);
      },
      child: Scaffold(
        backgroundColor: AppColors.slate50,
        appBar: AppBar(
          backgroundColor: AppColors.slate900,
          foregroundColor: Colors.white,
          elevation: 0,
          title: Text(d?.name ?? 'shared.doc.title'.tr(), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold), overflow: TextOverflow.ellipsis),
          leading: BackButton(onPressed: () => Navigator.pop(context, _changed)),
        ),
        body: d == null
            ? Center(child: _error != null ? Column(mainAxisSize: MainAxisSize.min, children: [Text(_error!, style: const TextStyle(color: WebPalette.danger600Xb91c1c)), TextButton(onPressed: _load, child: Text('common.retry'.tr()))]) : const CircularProgressIndicator())
            : _body(d, rights, myId),
      ),
    );
  }

  Widget _body(SharedDocument d, FolderRights rights, String myId) {
    final cur = d.currentVersion;
    final active = !d.archived;
    final lockedByOther = d.lockedByUserId != null && d.lockedByUserId != myId;
    final canEdit = rights.write && active && !lockedByOther;
    final canUnlock = d.lockedByUserId != null && (!lockedByOther || rights.unlockOthers);
    final uploaded = cur?.sizeBytes != null;
    final previewable = uploaded && (_previewable.contains(cur!.contentType) || rights.download);
    final tone = expiryTone(d.effectiveTo, DateTime.now());

    Widget fact(String k, String? v) => (v == null || v.isEmpty)
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(width: 120, child: Text(k, style: const TextStyle(fontSize: 13, color: AppColors.slate500))),
              Expanded(child: Text(v, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
            ]),
          );

    return ListView(padding: const EdgeInsets.all(14), children: [
      Wrap(spacing: 6, children: [
        if (d.docKind != null) SharedBadge(text: sharedDocumentKinds[d.docKind] ?? d.docKind!, color: WebPalette.info500),
        SharedBadge(text: sharedConfidentialityLabels[d.confidentiality] ?? d.confidentiality, color: const Color(0xFF7C3AED)),
        if (d.archived) SharedBadge(text: 'shared.status.archived'.tr(), color: AppColors.slate500),
        if (d.lockedByUserId != null) SharedBadge(text: lockedByOther ? 'shared.locked_other'.tr() : 'shared.locked_me'.tr(), color: WebPalette.warning700Xb45309),
        if (tone == 'expired') SharedBadge(text: 'shared.expired'.tr(), color: WebPalette.danger600Xb91c1c),
        if (tone == 'soon') SharedBadge(text: 'shared.expiring_soon'.tr(), color: WebPalette.warning700Xb45309),
      ]),
      const SizedBox(height: 8),
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppColors.slate200)),
        child: Column(children: [
          fact('shared.field.number'.tr(), d.docNumber),
          fact('shared.field.partner'.tr(), d.partner),
          fact('shared.field.issued'.tr(), formatSharedDate(d.issuedOn)),
          fact('shared.field.effective_to'.tr(), formatSharedDate(d.effectiveTo)),
          fact('shared.fact.uploader'.tr(), d.createdByName),
          fact('shared.fact.stored_at'.tr(), formatSharedDate(d.createdAt?.toIso8601String())),
          fact('shared.fact.location'.tr(), d.folderPath),
          fact('shared.fact.source'.tr(), d.sourceLabel),
          fact('shared.field.tags'.tr(), d.tags.join(', ')),
          fact('shared.field.description'.tr(), d.description),
        ]),
      ),
      const SizedBox(height: 10),
      Wrap(spacing: 8, runSpacing: 8, children: [
        if (previewable) FilledButton.icon(onPressed: _busy ? null : () => _open(download: false), icon: const Icon(LucideIcons.eye, size: 18), label: Text('shared.action.view'.tr())),
        if (rights.download) OutlinedButton.icon(onPressed: _busy || !uploaded ? null : () => _open(download: true), icon: const Icon(LucideIcons.download, size: 18), label: Text('shared.action.download'.tr())),
        if (rights.download && _gStatus.enabled) OutlinedButton.icon(key: const Key('gdriveExport'), onPressed: _busy || !uploaded ? null : _exportToDrive, icon: const Icon(kGoogleDriveIcon, size: 18), label: Text('gdrive.export'.tr())),
        if (canEdit) OutlinedButton.icon(onPressed: _busy ? null : () async {
          final ok = await SharedVersionSheet.show(context, documentId: d.id, documentName: d.name);
          if (ok == true) {
            _changed = true;
            _toast('shared.version.done'.tr());
            await _load();
          }
        }, icon: const Icon(LucideIcons.fileUp, size: 18), label: Text('shared.version.title'.tr())),
        if (canEdit) OutlinedButton.icon(onPressed: _busy ? null : () async {
          final ok = await SharedDocumentEditSheet.show(context, d);
          if (ok == true) {
            _changed = true;
            _toast('shared.doc.saved'.tr());
            await _load();
          }
        }, icon: const Icon(LucideIcons.pencil, size: 18), label: Text('shared.doc.edit'.tr())),
        if (rights.write && active && d.lockedByUserId == null) OutlinedButton.icon(onPressed: _busy ? null : () => _run(() => _repo.lock(d.id), done: 'shared.locked_done'.tr()), icon: const Icon(LucideIcons.lock, size: 18), label: Text('shared.action.lock'.tr())),
        if (active && canUnlock) OutlinedButton.icon(onPressed: _busy ? null : () => _run(() => _repo.unlock(d.id), done: 'shared.unlocked_done'.tr()), icon: const Icon(LucideIcons.lockOpen, size: 18), label: Text('shared.action.unlock'.tr())),
        if (rights.write && active) OutlinedButton.icon(onPressed: _busy ? null : () => _run(() => _repo.duplicate(d.id), done: 'shared.duplicated'.tr()), icon: const Icon(LucideIcons.copy, size: 18), label: Text('shared.action.duplicate'.tr())),
        if (rights.remove && active)
          OutlinedButton.icon(
            onPressed: _busy ? null : () async {
              final ok = await confirmDialog(context, title: 'shared.archive_title'.tr(args: {'name': d.name}), body: 'shared.archive_body'.tr(), okLabel: 'shared.action.archive'.tr(), danger: true);
              if (ok == true) await _run(() => _repo.archive(d.id), done: 'shared.archived'.tr());
            },
            icon: const Icon(LucideIcons.archive, size: 18),
            label: Text('shared.action.archive'.tr()),
          ),
        if (rights.remove && !active) OutlinedButton.icon(onPressed: _busy ? null : () => _run(() => _repo.restore(d.id), done: 'shared.restored'.tr()), icon: const Icon(LucideIcons.archiveRestore, size: 18), label: Text('shared.action.restore'.tr())),
        if (rights.remove)
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(foregroundColor: WebPalette.danger600Xb91c1c),
            onPressed: _busy || lockedByOther ? null : () async {
              final ok = await confirmDialog(context, title: 'shared.delete_title'.tr(args: {'name': d.name}), body: 'shared.delete_body'.tr(), okLabel: 'shared.to_trash'.tr(), danger: true);
              if (ok == true) await _run(() => _repo.deleteDocument(d.id), done: 'shared.deleted'.tr(), close: true);
            },
            icon: const Icon(LucideIcons.trash2, size: 18),
            label: Text('shared.to_trash'.tr()),
          ),
      ]),
      const SizedBox(height: 16),
      Text('shared.versions'.tr(args: {'n': d.versions.length}), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
      const SizedBox(height: 6),
      for (final v in d.versions)
        Container(
          margin: const EdgeInsets.only(bottom: 6),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10), border: Border.all(color: AppColors.slate200)),
          child: Row(children: [
            Text('v${v.versionNo}', style: const TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text((v.changeNote ?? '').isNotEmpty ? v.changeNote! : v.fileName, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                Text([v.uploadedByName, formatSharedDateTime(v.createdAt), if (!v.incomplete) formatBytes(v.sizeBytes!)].whereType<String>().where((e) => e.isNotEmpty).join(' · '), style: const TextStyle(fontSize: 11.5, color: AppColors.slate500)),
                if (v.incomplete) SharedBadge(text: 'shared.version.incomplete'.tr(), color: WebPalette.warning700Xb45309),
                if (!v.incomplete && v.id == d.currentVersionId) SharedBadge(text: 'shared.version.current'.tr(), color: WebPalette.success700X047857),
              ]),
            ),
            if (rights.download) IconButton(onPressed: v.incomplete ? null : () => _open(versionId: v.id, download: true), icon: const Icon(LucideIcons.download, size: 20)),
          ]),
        ),
      const SizedBox(height: 12),
      Text('shared.access_log'.tr(), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
      const SizedBox(height: 6),
      for (final e in d.accessLog.take(10))
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Text('${formatSharedDateTime(e.createdAt)} · ${e.userName ?? '—'} · ${sharedAccessActionLabels[e.action] ?? e.action}${e.versionNo != null ? ' v${e.versionNo}' : ''}', style: const TextStyle(fontSize: 12.5, color: AppColors.slate600)),
        ),
      const SizedBox(height: 40),
    ]);
  }
}
