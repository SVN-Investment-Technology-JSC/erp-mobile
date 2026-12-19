import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/i18n/app_i18n.dart';
import '../../../core/theme/colors.dart';
import '../data/shared_repository.dart';
import '../domain/shared_models.dart';
import 'google_drive_actions.dart';
import 'google_drive_browse_screen.dart';
import 'google_drive_models.dart';
import 'google_drive_repository.dart';
import 'google_drive_return.dart';
import 'google_shortcut_widgets.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// "Google Drive của tôi" (khu Tài liệu, ngay cạnh Kho NAS): kết nối/ngắt kết nối, danh sách lối tắt của tôi, xem/tải/nhập bản sao/gỡ.
/// Tệp VẪN Ở GOOGLE: app chỉ giữ lối tắt và xem bằng tài khoản Google của chính người xem.
/// Thêm lối tắt: chế độ duyệt (B) duyệt ngay trong app; chế độ chọn tệp (A) dùng Google Picker (chỉ chạy ở web) nên mở trang web Tài liệu
/// trong trình duyệt trong app. Mục chỉ hiện khi `status.enabled`.
class GoogleDriveScreen extends StatefulWidget {
  const GoogleDriveScreen({super.key, this.repo, this.sharedRepo, this.addToFolderId, this.startInAdd = false});
  final GoogleDriveRepository? repo;
  final SharedRepository? sharedRepo;

  /// Thêm lối tắt vào thư mục Tài liệu này (không có thì "chỉ của tôi").
  final String? addToFolderId;
  final bool startInAdd;

  @override
  State<GoogleDriveScreen> createState() => _GoogleDriveScreenState();
}

class _GoogleDriveScreenState extends State<GoogleDriveScreen> with WidgetsBindingObserver {
  late final GoogleDriveRepository _repo = widget.repo ?? GoogleDriveRepository.instance;
  GoogleDriveStatus _status = GoogleDriveStatus.off;
  List<GoogleDriveShortcut> _items = const [];
  bool _loading = true;
  String? _error;
  String? _notice;
  final _search = TextEditingController();
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    GoogleDriveReturn.openScreens++;
    GoogleDriveReturn.pending.addListener(_onReturn);
    _load().then((_) {
      if (widget.startInAdd && mounted && _status.connected) _add();
      _onReturn();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    GoogleDriveReturn.openScreens--;
    GoogleDriveReturn.pending.removeListener(_onReturn);
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Quay lại từ trình duyệt (kể cả khi không có deep link): làm mới trạng thái kết nối.
    if (state == AppLifecycleState.resumed) unawaited(_load(silent: true));
  }

  void _onReturn() {
    final r = GoogleDriveReturn.take();
    if (r == null || !mounted) return;
    setState(() => _notice = r.ok ? 'gdrive.connected_ok'.tr() : (r.message ?? 'gdrive.connected_fail'.tr()));
    _load(silent: true);
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) setState(() { _loading = true; _error = null; });
    try {
      final st = await _repo.status();
      var items = _items;
      if (st.enabled && st.connected) items = await _repo.shortcuts(q: _search.text);
      if (!mounted) return;
      setState(() { _status = st; _items = items; _error = null; });
    } on GoogleDriveException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _add() async {
    if (_status.canBrowse) {
      final n = await Navigator.of(context).push<int>(MaterialPageRoute(builder: (_) => GoogleDriveBrowseScreen(repo: _repo, folderId: widget.addToFolderId)));
      if (n != null && n > 0) await _load(silent: true);
      return;
    }
    if (_status.mode == GoogleDriveMode.browse && _status.needsMorePermission) {
      await connectGoogleDrive(context, _repo, readonly: true);
      return;
    }
    // Chế độ chọn tệp: Picker chỉ chạy ở web.
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      backgroundColor: Colors.white,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('gdrive.add_picker'.tr(), key: const Key('gdrivePickerHelp'), style: const TextStyle(fontSize: 15, height: 1.4)),
          const SizedBox(height: 14),
          FilledButton.icon(
            key: const Key('gdriveOpenWeb'),
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            icon: const Icon(LucideIcons.externalLink),
            label: Text('gdrive.open_web'.tr()),
            onPressed: () {
              Navigator.pop(ctx);
              GoogleDriveActions.opener(GoogleDriveActions.webPage);
            },
          ),
        ]),
      ),
    );
  }

  Future<void> _disconnect() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('gdrive.disconnect'.tr()),
        content: Text('gdrive.disconnect_body'.tr()),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('common.cancel'.tr())),
          TextButton(key: const Key('gdriveDisconnectOk'), onPressed: () => Navigator.pop(ctx, true), child: Text('gdrive.disconnect'.tr())),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _repo.disconnect();
      await _load();
    } on GoogleDriveException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _import(GoogleDriveShortcut s) async {
    final shared = widget.sharedRepo ?? SharedRepository.instance;
    List<SharedFolder> folders;
    try {
      folders = await shared.folders();
    } catch (_) {
      folders = const [];
    }
    if (!mounted) return;
    final folder = await showModalBottomSheet<SharedFolder>(
      context: context,
      useSafeArea: true,
      backgroundColor: Colors.white,
      builder: (ctx) => ListView(shrinkWrap: true, children: [
        Padding(padding: const EdgeInsets.all(16), child: Text('gdrive.import_to'.tr(), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
        if (folders.isEmpty) Padding(padding: const EdgeInsets.all(24), child: Text('gdrive.no_folders'.tr(), style: const TextStyle(color: AppColors.slate500))),
        for (final f in folders) ListTile(key: Key('importTo_${f.id}'), minTileHeight: 52, leading: const Icon(LucideIcons.folder), title: Text(f.name), onTap: () => Navigator.pop(ctx, f)),
      ]),
    );
    if (folder == null || !mounted) return;
    try {
      final batch = await _repo.importFiles([s.driveFileId], folder.id);
      if (mounted) await showGoogleTransfers(context, _repo, batchId: batch.isEmpty ? null : batch.first.batchId);
    } on GoogleDriveException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _action(String a, GoogleDriveShortcut s) async {
    switch (a) {
      case 'open':
        await openGoogleShortcut(context, _repo, s);
      case 'download':
        await _download(s);
      case 'import':
        await _import(s);
      case 'refresh':
        await _repo.refreshShortcuts(ids: [s.id]).catchError((_) {});
        await _load(silent: true);
      case 'remove':
        try {
          await _repo.removeShortcut(s.id);
          await _load(silent: true);
        } on GoogleDriveException catch (e) {
          if (mounted) setState(() => _error = e.message);
        }
    }
  }

  Future<void> _download(GoogleDriveShortcut s) async {
    String? format;
    if (s.mimeType.startsWith('application/vnd.google-apps.')) {
      format = await showModalBottomSheet<String>(
        context: context,
        useSafeArea: true,
        backgroundColor: Colors.white,
        builder: (ctx) => Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(key: const Key('formatOffice'), minTileHeight: 52, leading: const Icon(LucideIcons.fileText), title: Text('gdrive.format_office'.tr()), onTap: () => Navigator.pop(ctx, 'office')),
          ListTile(key: const Key('formatPdf'), minTileHeight: 52, leading: const Icon(LucideIcons.fileText), title: const Text('PDF'), onTap: () => Navigator.pop(ctx, 'pdf')),
        ]),
      );
      if (format == null || !mounted) return;
    }
    await openGoogleShortcut(context, _repo, s, download: true, format: format);
  }

  @override
  Widget build(BuildContext context) {
    final connected = _status.connected;
    return Scaffold(
      backgroundColor: AppColors.slate50,
      appBar: AppBar(
        backgroundColor: AppColors.slate900,
        foregroundColor: Colors.white,
        elevation: 0,
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('gdrive.title'.tr(), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          if (connected && (_status.email ?? '').isNotEmpty) Text(_status.email!, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: AppColors.slate400)),
        ]),
        actions: [
          if (connected) IconButton(key: const Key('gdriveTransfers'), tooltip: 'gdrive.transfers'.tr(), constraints: const BoxConstraints(minWidth: 48, minHeight: 48), icon: const Icon(LucideIcons.arrowRightLeft), onPressed: () => showGoogleTransfers(context, _repo)),
          IconButton(
            key: const Key('gdriveHelp'),
            tooltip: '?',
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            icon: const Icon(LucideIcons.circleHelp),
            onPressed: () => showModalBottomSheet<void>(context: context, useSafeArea: true, backgroundColor: Colors.white, builder: (_) => Padding(padding: const EdgeInsets.fromLTRB(20, 8, 20, 24), child: Text('gdrive.help'.tr(), key: const Key('gdriveHelpText'), style: const TextStyle(fontSize: 15, height: 1.45)))),
          ),
          if (connected)
            PopupMenuButton<String>(
              key: const Key('gdriveMenu'),
              onSelected: (v) => v == 'disconnect' ? _disconnect() : _load(),
              itemBuilder: (_) => [
                PopupMenuItem(value: 'refresh', height: 48, child: Text('common.refresh'.tr())),
                PopupMenuItem(value: 'disconnect', key: const Key('gdriveDisconnect'), height: 48, child: Text('gdrive.disconnect'.tr())),
              ],
            ),
        ],
      ),
      floatingActionButton: connected
          ? FloatingActionButton.extended(key: const Key('gdriveAdd'), backgroundColor: WebPalette.primary500Xfbbf24, foregroundColor: WebPalette.neutral800, onPressed: _add, icon: const Icon(LucideIcons.plus), label: Text('shared.add'.tr()))
          : null,
      body: _body(),
    );
  }

  Widget _body() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (!_status.enabled) return Center(child: Padding(padding: const EdgeInsets.all(32), child: Text(_error ?? 'gdrive.off'.tr(), key: const Key('gdriveOff'), textAlign: TextAlign.center, style: const TextStyle(color: AppColors.slate500))));
    if (!_status.connected) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(kGoogleDriveIcon, size: 56, color: WebPalette.info600X1a56c4),
            const SizedBox(height: 14),
            if (_notice != null) Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(_notice!, key: const Key('gdriveNotice'), textAlign: TextAlign.center)),
            if (_status.lastError != null) Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(_status.lastError!, textAlign: TextAlign.center, style: const TextStyle(color: WebPalette.danger600Xb91c1c, fontSize: 13))),
            if (_error != null) Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: WebPalette.danger600Xb91c1c, fontSize: 13))),
            FilledButton.icon(
              key: const Key('gdriveConnect'),
              style: FilledButton.styleFrom(minimumSize: const Size(220, 48)),
              icon: const Icon(LucideIcons.link2),
              label: Text('gdrive.connect'.tr()),
              onPressed: () => connectGoogleDrive(context, _repo),
            ),
          ]),
        ),
      );
    }
    return Column(children: [
      if (_notice != null) Container(width: double.infinity, color: WebPalette.success50Xecfdf5, padding: const EdgeInsets.all(10), child: Text(_notice!, key: const Key('gdriveNotice'), style: const TextStyle(fontSize: 13))),
      if (_status.mode == GoogleDriveMode.browse && _status.needsMorePermission)
        ListTile(key: const Key('gdriveMorePermission'), minTileHeight: 52, leading: const Icon(LucideIcons.lockOpen), title: Text('gdrive.more_permission'.tr()), onTap: () => connectGoogleDrive(context, _repo, readonly: true)),
      if (_error != null) Padding(padding: const EdgeInsets.all(10), child: Text(_error!, key: const Key('gdriveError'), style: const TextStyle(color: WebPalette.danger600Xb91c1c, fontSize: 13))),
      Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
        child: TextField(
          key: const Key('gdriveSearch'),
          controller: _search,
          decoration: InputDecoration(hintText: 'gdrive.search'.tr(), prefixIcon: const Icon(LucideIcons.search, size: 20), isDense: true, filled: true, fillColor: Colors.white, border: OutlineInputBorder(borderRadius: BorderRadius.circular(10))),
          onChanged: (_) {
            _debounce?.cancel();
            _debounce = Timer(const Duration(milliseconds: 300), () => _load(silent: true));
          },
        ),
      ),
      Expanded(
        child: RefreshIndicator(
          onRefresh: () => _load(silent: true),
          child: _items.isEmpty
              ? ListView(children: [Padding(padding: const EdgeInsets.all(40), child: Center(child: Text('gdrive.empty'.tr(), key: const Key('gdriveEmpty'), style: const TextStyle(color: AppColors.slate500))))])
              : ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(14, 6, 14, 100),
                  children: [
                    for (final s in _items)
                      GoogleShortcutTile(
                        shortcut: s,
                        onTap: () => openGoogleShortcut(context, _repo, s),
                        onMenu: (a) => _action(a, s),
                        menuItems: [
                          PopupMenuItem(value: 'open', height: 48, child: Text('gdrive.view'.tr())),
                          if (!s.isFolder) PopupMenuItem(value: 'download', height: 48, child: Text('shared.action.download'.tr())),
                          if (!s.isFolder) PopupMenuItem(value: 'import', height: 48, child: Text('gdrive.import_copy'.tr())),
                          PopupMenuItem(value: 'refresh', height: 48, child: Text('common.refresh'.tr())),
                          if (s.mine) PopupMenuItem(value: 'remove', height: 48, child: Text('gdrive.remove'.tr())),
                        ],
                      ),
                  ],
                ),
        ),
      ),
    ]);
  }
}
