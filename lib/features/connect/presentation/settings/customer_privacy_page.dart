import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../data/account/connect_device_prefs.dart';
import '../../data/account/connect_settings_api.dart';
import '../../domain/connect_account_models.dart';
import '../customer/cx_theme.dart';
import '../shell/customer_chat_tab.dart';
import '../shell/customer_inbox_controller.dart';
import 'customer_settings_tab.dart';
import 'cx_page.dart';

/// Mở / chia sẻ tệp PDF vừa xuất (mặc định: lưu vào thư mục tạm rồi mở bảng chia sẻ của hệ điều hành — "Lưu vào Tệp", Zalo, Drive…).
typedef CxPdfHandler = Future<void> Function(BuildContext context, Uint8List bytes, String fileName);

/// Màn 11 "‹ Tin nhắn & riêng tư": Đọc (Đã xem, đang nhập, Đánh dấu đã đọc tất cả) · Lưu (Lưu lịch sử chat, Lưu ảnh/file tự động — làm ở
/// máy, Xuất cuộc trò chuyện PDF) · Xoá (Tự xoá tin nhắn sau, Xoá toàn bộ cuộc trò chuyện) · Riêng tư khác (sơ đồ).
/// Có tài khoản: `account/privacy` (chung mọi doanh nghiệp); khách vãng lai: `me/privacy`. Công ty cho tự xoá / xuất PDF: `me/privacy`.
class CustomerPrivacyPage extends StatefulWidget {
  const CustomerPrivacyPage({super.key});

  static CxPdfHandler handlePdf = _sharePdf;

  static Future<void> _sharePdf(BuildContext context, Uint8List bytes, String fileName) async {
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/$fileName');
    await file.writeAsBytes(bytes, flush: true);
    await SharePlus.instance.share(ShareParams(files: [XFile(file.path, mimeType: 'application/pdf', name: fileName)], subject: fileName));
  }

  @override
  State<CustomerPrivacyPage> createState() => _CustomerPrivacyPageState();
}

class _CustomerPrivacyPageState extends State<CustomerPrivacyPage> {
  ConnectAccountPrivacy _privacy = const ConnectAccountPrivacy();
  bool _autoDeleteAllowed = true;
  bool _exportAllowed = true;
  bool _ready = true;
  String? _error;
  String? _ok;
  bool _loaded = false;
  String? _exporting;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loaded) return;
    _loaded = true;
    final s = CustomerSettingsScope.of(context);
    if (s.account != null) _privacy = s.account!.privacy;
    _ready = s.account != null || s.session != null;
    _load();
  }

  Future<void> _load() async {
    final s = CustomerSettingsScope.of(context);
    final api = ConnectSettingsApis.current;
    if (s.session != null) {
      try {
        final state = await api.companyPrivacy(s.session!);
        if (!mounted) return;
        setState(() {
          _autoDeleteAllowed = state.autoDeleteAllowed;
          _exportAllowed = state.exportAllowed;
          _ready = s.account != null || state.ready;
          if (s.account == null) _privacy = state.privacy;
        });
      } catch (_) {}
    }
    if (s.account != null) {
      try {
        final p = await api.accountPrivacy();
        if (mounted) setState(() => _privacy = p);
      } catch (_) {}
    }
    await ConnectDevicePrefs.setAutoSaveMedia(_privacy.autoSaveMedia);
  }

  Future<void> _update(Map<String, Object> patch) async {
    final s = CustomerSettingsScope.of(context);
    final before = _privacy;
    setState(() {
      _privacy = _privacy.apply(patch);
      _error = null;
      _ok = null;
    });
    try {
      final api = ConnectSettingsApis.current;
      if (s.account != null) {
        final p = await api.updateAccountPrivacy(patch);
        if (mounted) setState(() => _privacy = p);
        await s.onAccountChanged();
      } else if (s.session != null) {
        final st = await api.updateCompanyPrivacy(s.session!, patch);
        if (mounted) setState(() => _privacy = st.privacy);
      }
      await ConnectDevicePrefs.setAutoSaveMedia(_privacy.autoSaveMedia);
    } catch (e) {
      if (mounted) {
        setState(() {
          _privacy = before;
          _error = cxErrorText(e);
        });
      }
    }
  }

  int _unreadCount(List<CustomerThread> threads) => threads.where((t) => t.conversation.unreadCount > 0 || t.conversation.markedUnread).length;

  Future<void> _readAll() async {
    final s = CustomerSettingsScope.of(context);
    final n = _unreadCount(s.threads);
    // Nhiều cuộc thì hỏi lại cho chắc; một cuộc thì làm luôn (như web).
    if (n > 1) {
      final ok = await cxConfirm(
        context,
        title: 'connect.account.privacy.read_all_confirm_title'.tr(),
        body: 'connect.account.privacy.read_all_confirm_body'.tr(args: {'n': n}),
        confirm: 'connect.account.privacy.read_all_confirm'.tr(),
        danger: false,
        confirmKey: const Key('cxReadAllConfirm'),
      );
      if (!ok || !mounted) return;
    }
    try {
      final count = await s.onReadAll();
      if (mounted) setState(() => _ok = count > 0 ? 'connect.account.privacy.read_all_done'.tr(args: {'n': count}) : 'connect.account.privacy.read_all_none'.tr());
    } catch (e) {
      if (mounted) setState(() => _error = cxErrorText(e));
    }
  }

  Future<void> _pickRetention() async {
    final v = await cxPick<ConnectHistoryRetention>(
      context,
      title: 'connect.account.privacy.history'.tr(),
      selected: _privacy.historyRetention,
      options: [for (final r in ConnectHistoryRetention.values) (r, kConnectHistoryRetentionLabel[r]!.tr())],
    );
    if (v != null && v != _privacy.historyRetention) await _update({'historyRetention': kConnectHistoryRetentionWire[v]!});
  }

  Future<void> _pickAutoDelete() async {
    final v = await cxPick<ConnectAutoDelete>(
      context,
      title: 'connect.account.privacy.auto_delete'.tr(),
      selected: _privacy.autoDelete,
      disabled: _autoDeleteAllowed ? const {} : {ConnectAutoDelete.h24, ConnectAutoDelete.d7, ConnectAutoDelete.d30},
      options: [for (final r in ConnectAutoDelete.values) (r, kConnectAutoDeleteLabel[r]!.tr())],
    );
    if (v != null && v != _privacy.autoDelete) await _update({'autoDelete': kConnectAutoDeleteWire[v]!});
  }

  Future<void> _export() async {
    final s = CustomerSettingsScope.of(context);
    final session = s.session;
    if (session == null) return;
    final picked = await showModalBottomSheet<CustomerThread>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      isScrollControlled: true,
      backgroundColor: Cx.surface,
      builder: (ctx) => cxThemed(
        ctx,
        SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.7),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 6), child: Text('connect.account.privacy.export_pick'.tr(), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Cx.text))),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final t in s.threads)
                        ListTile(
                          key: Key('cxExport_${t.conversation.id}'),
                          minTileHeight: 52,
                          title: Text(customerChannelName(t), style: const TextStyle(fontWeight: FontWeight.w600, color: Cx.text)),
                          trailing: const Text('PDF', style: TextStyle(color: Cx.muted)),
                          onTap: () => Navigator.pop(ctx, t),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _exporting = picked.conversation.id;
      _error = null;
      _ok = null;
    });
    try {
      final pdf = await ConnectSettingsApis.current.exportPdf(session, picked.conversation.id);
      if (!mounted) return;
      await CustomerPrivacyPage.handlePdf(context, pdf.bytes, pdf.fileName);
      if (mounted) setState(() => _ok = 'connect.account.privacy.export_done'.tr(args: {'name': pdf.fileName}));
    } catch (e) {
      if (mounted) setState(() => _error = cxErrorText(e));
    } finally {
      if (mounted) setState(() => _exporting = null);
    }
  }

  Future<void> _clearAll() async {
    final s = CustomerSettingsScope.of(context);
    final session = s.session;
    if (session == null) return;
    final ok = await cxConfirm(
      context,
      title: 'connect.account.privacy.clear_all_confirm'.tr(),
      body: 'connect.account.privacy.clear_all_hint'.tr(),
      confirm: 'connect.account.privacy.clear_all'.tr(),
      confirmKey: const Key('cxClearAllConfirm'),
    );
    if (!ok || !mounted) return;
    try {
      final n = await ConnectSettingsApis.current.clearAll(session);
      if (mounted) setState(() => _ok = 'connect.account.privacy.clear_all_done'.tr(args: {'n': n}));
      s.onCleared();
    } catch (e) {
      if (mounted) setState(() => _error = cxErrorText(e));
    }
  }

  Widget _switch(String key, String label, bool value, Map<String, Object> Function(bool v) patch) => CxRow(
    key: Key('cxPriv_$key'),
    label: label,
    trailing: CxSwitch(
      key: Key('cxPrivSwitch_$key'),
      value: value,
      onChanged: _ready ? (v) => _update(patch(v)) : null,
      onLabel: 'connect.account.settings.on'.tr(),
      offLabel: 'connect.account.settings.off'.tr(),
      semanticLabel: label,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final s = CustomerSettingsScope.of(context);
    final p = _privacy;
    final hasTenant = s.session != null;
    return CxPage(
      title: 'connect.account.privacy.title'.tr(),
      listKey: const Key('cxPrivacy'),
      children: [
        // Kết quả thao tác hiện ở đầu trang (trang dài, cuối trang thường khuất).
        CxStatus(error: _error, ok: _ok),
        if (!_ready) CxNote('connect.account.privacy.not_ready'.tr(), key: const Key('cxPrivacyNotReady')),
        if (!hasTenant) CxNote('connect.account.privacy.pick_company'.tr()),
        CxSectionTitle('connect.account.privacy.read'.tr()),
        _switch('readReceipts', 'connect.account.privacy.read_receipts'.tr(), p.readReceipts, (v) => {'readReceipts': v}),
        _switch('typing', 'connect.account.privacy.typing'.tr(), p.typingIndicator, (v) => {'typingIndicator': v}),
        CxRow(key: const Key('cxPriv_readAll'), label: 'connect.account.privacy.read_all'.tr(), enabled: hasTenant, onTap: _readAll),
        CxSectionTitle('connect.account.privacy.keep'.tr()),
        CxRow(
          key: const Key('cxPriv_history'),
          label: 'connect.account.privacy.history'.tr(),
          value: '${kConnectHistoryRetentionLabel[p.historyRetention]!.tr()} ▾',
          enabled: _ready,
          onTap: _pickRetention,
        ),
        CxRow(
          key: const Key('cxPriv_autoSave'),
          label: 'connect.account.privacy.auto_save'.tr(),
          trailing: CxSwitch(
            key: const Key('cxPrivSwitch_autoSave'),
            value: p.autoSaveMedia,
            onChanged: _ready ? (v) => _update({'autoSaveMedia': v}) : null,
            onLabel: 'connect.account.settings.on'.tr(),
            offLabel: 'connect.account.settings.off'.tr(),
            semanticLabel: 'connect.account.privacy.auto_save'.tr(),
          ),
        ),
        CxRow(
          key: const Key('cxPriv_export'),
          label: 'connect.account.privacy.export'.tr(),
          hint: hasTenant && !_exportAllowed ? 'connect.account.privacy.export_off'.tr() : null,
          enabled: hasTenant && _exportAllowed && _exporting == null,
          trailing: _exporting != null ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : null,
          onTap: _export,
        ),
        CxSectionTitle('connect.account.privacy.delete'.tr()),
        CxRow(
          key: const Key('cxPriv_autoDelete'),
          label: 'connect.account.privacy.auto_delete'.tr(),
          hint: _autoDeleteAllowed ? null : 'connect.account.privacy.auto_delete_off'.tr(),
          value: '${kConnectAutoDeleteLabel[p.autoDelete]!.tr()} ▾',
          enabled: _ready && (_autoDeleteAllowed || p.autoDelete != ConnectAutoDelete.off),
          onTap: _pickAutoDelete,
        ),
        CxRow(key: const Key('cxPriv_clearAll'), label: 'connect.account.privacy.clear_all'.tr(), danger: true, enabled: hasTenant, onTap: _clearAll),
        CxSectionTitle('connect.account.privacy.other'.tr()),
        _switch('discoverable', 'connect.account.privacy.discoverable'.tr(), p.discoverableByPhone, (v) => {'discoverableByPhone': v}),
        CxRow(
          key: const Key('cxPriv_friends'),
          label: 'connect.account.privacy.friend_requests'.tr(),
          value: '${(p.friendRequestsEveryone ? 'connect.account.privacy.friend_everyone' : 'connect.account.privacy.friend_nobody').tr()} ▾',
          enabled: _ready,
          onTap: () async {
                  final v = await cxPick<bool>(context, title: 'connect.account.privacy.friend_requests'.tr(), selected: p.friendRequestsEveryone, options: [
                    (true, 'connect.account.privacy.friend_everyone'.tr()),
                    (false, 'connect.account.privacy.friend_nobody'.tr()),
                  ]);
                  if (v != null && v != p.friendRequestsEveryone) await _update({'friendRequests': v ? 'everyone' : 'nobody'});
                },
        ),
        CxRow(
          key: const Key('cxPriv_diary'),
          label: 'connect.account.privacy.diary'.tr(),
          value: '${(p.diaryCommunity ? 'connect.account.privacy.diary_community' : 'connect.account.privacy.diary_private').tr()} ▾',
          enabled: _ready,
          onTap: () async {
                  final v = await cxPick<bool>(context, title: 'connect.account.privacy.diary'.tr(), selected: p.diaryCommunity, options: [
                    (false, 'connect.account.privacy.diary_private'.tr()),
                    (true, 'connect.account.privacy.diary_community'.tr()),
                  ]);
                  if (v != null && v != p.diaryCommunity) await _update({'diaryDefaultVisibility': v ? 'community' : 'private'});
                },
        ),
        _switch('online', 'connect.account.privacy.online'.tr(), p.showOnlineStatus, (v) => {'showOnlineStatus': v}),
        // Vùng Cá nhân như Zalo (tài khoản): người lạ nhắn / gọi, bạn bè thấy ngày sinh tới đâu.
        if (s.account != null) ...[
          CxSectionTitle('Người lạ và bạn bè'),
          _switch('strangerMessages', 'Cho người lạ nhắn tin', p.allowStrangerMessages, (v) => {'allowStrangerMessages': v}),
          _switch('strangerCalls', 'Cho người lạ gọi', p.allowStrangerCalls, (v) => {'allowStrangerCalls': v}),
          CxRow(
            key: const Key('cxPriv_birthday'),
            label: 'Ngày sinh',
            hint: 'Chỉ bạn bè thấy',
            value: '${p.birthdayVisibility.label} ▾',
            enabled: _ready,
            onTap: () async {
              final v = await cxPick<ConnectBirthdayVisibility>(context, title: 'Ngày sinh', selected: p.birthdayVisibility, options: [
                for (final b in ConnectBirthdayVisibility.values) (b, b.label),
              ]);
              if (v != null && v != p.birthdayVisibility) await _update({'birthdayVisibility': v.wire});
            },
          ),
        ],
      ],
    );
  }
}
