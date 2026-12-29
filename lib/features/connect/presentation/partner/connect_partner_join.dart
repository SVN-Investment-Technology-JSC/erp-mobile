import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

import '../../../call/presentation/call_service.dart';
import '../../../../core/theme/colors.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../chat/data/services/chat_list_tab_memory.dart';
import '../../data/api/connect_http.dart';
import '../../data/connect_inbox_access.dart';
import '../../data/connect_link_router.dart';
import '../../data/connect_partner_push.dart';
import '../../data/connect_services.dart';
import '../../domain/connect_links.dart';
import '../../domain/connect_partner.dart';
import '../auth/connect_qr_scanner.dart';
import '../chat_list/connect_chat_list.dart';
import 'connect_partner_thread.dart';

/// Vào doanh nghiệp khác bằng CHÍNH tài khoản ERP (docs/connect-tai-khoan-erp.md): link / QR mở từ ngoài app → "Tham gia (DN)" → vào; ô
/// "Nhập link mời" ở tab Khách hàng (dán link, quét QR, gõ mã). Vào xong mở ngay hội thoại (hoặc báo chờ duyệt), đăng ký push với doanh
/// nghiệp đó, socket nhân viên vào phòng khách mới.

ConnectPartnerRepository _repo(ConnectPartnerRepository? r) => r ?? (ConnectServices.instance..ensureReady()).partner;

/// Câu lỗi cho người dùng: câu tiếng Việt của máy chủ (4xx), không thì câu chung.
String connectPartnerErrorText(Object error, String fallback) {
  if (error is ConnectApiException) {
    if (error.network) return 'Không có kết nối mạng. Vui lòng thử lại.';
    final m = (error.message ?? '').trim();
    if (m.isNotEmpty && (error.status ?? 500) < 500) return m;
    if (error.code == ConnectPartnerErrors.notReady) return 'Chức năng chưa sẵn sàng.';
  }
  return fallback;
}

/// "Tham gia (DN)": xem trước lời mời (`partner/preview`) rồi vào (`partner/join`). Trả kết quả vào (null = huỷ / không vào được).
Future<ConnectPartnerJoinResult?> showConnectPartnerJoinSheet(BuildContext context, ConnectPartnerInvite invite, {ConnectPartnerRepository? repository}) =>
    showModalBottomSheet<ConnectPartnerJoinResult>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (_) => ConnectPartnerJoinSheet(invite: invite, repository: _repo(repository)),
    );

class ConnectPartnerJoinSheet extends StatefulWidget {
  const ConnectPartnerJoinSheet({super.key, required this.invite, required this.repository});
  final ConnectPartnerInvite invite;
  final ConnectPartnerRepository repository;

  @override
  State<ConnectPartnerJoinSheet> createState() => _ConnectPartnerJoinSheetState();
}

class _ConnectPartnerJoinSheetState extends State<ConnectPartnerJoinSheet> {
  ConnectPartnerPreview? _preview;
  String? _error;
  String? _pending;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final code = widget.invite.tenantCode;
    if (code == null) return;
    try {
      final p = await widget.repository.preview(code, widget.invite.invitationCode);
      if (mounted) setState(() => _preview = p);
    } catch (e) {
      if (mounted) setState(() => _error = connectPartnerErrorText(e, 'Không mở được lời mời.'));
    }
  }

  Future<void> _join() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final r = await widget.repository.join(widget.invite);
      if (!mounted) return;
      if (r.pending && r.conversationId == null) {
        // Chờ duyệt mà chưa có hội thoại: báo ngay trong ô, người gọi vẫn nhận kết quả khi đóng.
        setState(() {
          _pending = r.pendingText;
          _busy = false;
        });
        _result = r;
        return;
      }
      Navigator.of(context).pop(r);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = connectPartnerErrorText(e, 'Không vào được. Vui lòng thử lại.');
          _busy = false;
        });
      }
    }
  }

  ConnectPartnerJoinResult? _result;

  @override
  Widget build(BuildContext context) {
    final p = _preview;
    final name = p?.tenantName ?? '';
    final expired = p != null && !p.canJoin;
    final title = _error != null && p == null ? 'Không mở được lời mời' : name.isEmpty ? 'Đang mở lời mời…' : 'Tham gia $name';
    return SingleChildScrollView(
      key: const Key('partnerJoinSheet'),
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, key: const Key('partnerJoinTitle'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: WebPalette.neutral900)),
          if (p != null && p.displayName.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text('Bằng tài khoản ERP: ${p.displayName}', key: const Key('partnerJoinAs'), style: const TextStyle(fontSize: 13, color: WebPalette.neutral500)),
          ],
          if (p == null && _error == null) const Padding(padding: EdgeInsets.symmetric(vertical: 16), child: Center(child: CircularProgressIndicator(color: AppColors.emerald))),
          if (expired) _Note(key: const Key('partnerJoinExpired'), text: 'Link đã hết hạn hoặc đã dùng.'),
          if (_pending != null) _Note(key: const Key('partnerJoinPending'), text: _pending!),
          if (_error != null) _Note(key: const Key('partnerJoinError'), text: _error!, error: true),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  key: const Key('partnerJoinCancel'),
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(46), foregroundColor: WebPalette.neutral900),
                  onPressed: () => Navigator.of(context).pop(_result),
                  child: Text(_pending != null || expired || (p == null && _error != null) ? 'Đóng' : 'Huỷ', maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
              ),
              if (p != null && p.canJoin && _pending == null) ...[
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    key: const Key('partnerJoinConfirm'),
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(46), backgroundColor: AppColors.emerald),
                    onPressed: _busy ? null : _join,
                    child: Text(_busy ? 'Đang vào…' : p.member ? 'Mở chat' : 'Tham gia', maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({super.key, required this.text, this.error = false});
  final String text;
  final bool error;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(color: error ? WebPalette.danger50Xfef2f2 : WebPalette.neutral100, borderRadius: BorderRadius.circular(10)),
      child: Text(text, style: TextStyle(fontSize: 13, color: error ? WebPalette.danger600Xb91c1c : WebPalette.neutral700)),
    ),
  );
}

/// Ô "Nhập link mời" (tab Khách hàng ⋯): dán link / quét QR / gõ mã → "Vào". Trả kết quả vào (null = huỷ).
Future<ConnectPartnerJoinResult?> showConnectPartnerJoinDialog(BuildContext context, {ConnectPartnerRepository? repository, ConnectQrScanner? scanner}) =>
    showDialog<ConnectPartnerJoinResult>(
      context: context,
      builder: (_) => ConnectPartnerJoinDialog(repository: _repo(repository), scanner: scanner),
    );

class ConnectPartnerJoinDialog extends StatefulWidget {
  const ConnectPartnerJoinDialog({super.key, required this.repository, this.scanner});
  final ConnectPartnerRepository repository;

  /// Bộ quét QR (mặc định [ConnectScanners.scanner]).
  final ConnectQrScanner? scanner;

  @override
  State<ConnectPartnerJoinDialog> createState() => _ConnectPartnerJoinDialogState();
}

class _ConnectPartnerJoinDialogState extends State<ConnectPartnerJoinDialog> {
  final _text = TextEditingController();
  bool _busy = false;
  String? _error;
  ConnectPartnerJoinResult? _done;

  @override
  void initState() {
    super.initState();
    _text.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _scan() async {
    final v = await (widget.scanner ?? ConnectScanners.scanner).scan(context, title: 'Quét QR mời', hint: 'Dán link hoặc mã mời');
    if (!mounted || v == null || v.trim().isEmpty) return;
    _text.text = v.trim();
    await _submit();
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final v = data?.text?.trim() ?? '';
    if (!mounted || v.isEmpty) return;
    _text.text = v;
  }

  Future<void> _submit() async {
    if (_busy) return;
    final invite = parseConnectInviteInput(_text.text);
    if (invite == null) {
      setState(() => _error = 'Link hoặc mã mời không đúng.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final r = await widget.repository.join(invite);
      if (!mounted) return;
      if (r.pending && r.conversationId == null) {
        setState(() {
          _done = r;
          _busy = false;
        });
        return;
      }
      Navigator.of(context).pop(r);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = connectPartnerErrorText(e, 'Không vào được. Vui lòng thử lại.');
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final done = _done;
    return Dialog(
      key: const Key('partnerJoinDialog'),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Nhập link mời', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: WebPalette.neutral900)),
              const SizedBox(height: 12),
              if (done != null)
                _Note(key: const Key('partnerJoinDialogPending'), text: done.pendingText ?? '')
              else ...[
                TextField(
                  key: const Key('partnerJoinInput'),
                  controller: _text,
                  autofocus: true,
                  autocorrect: false,
                  enableSuggestions: false,
                  maxLength: 500,
                  textInputAction: TextInputAction.go,
                  onSubmitted: (_) => _submit(),
                  decoration: InputDecoration(
                    hintText: 'Dán link hoặc mã mời',
                    counterText: '',
                    isDense: true,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 4,
                  runSpacing: 0,
                  children: [
                    TextButton.icon(
                      key: const Key('partnerJoinPaste'),
                      style: TextButton.styleFrom(minimumSize: const Size(48, 40), foregroundColor: WebPalette.neutral700),
                      onPressed: _busy ? null : _paste,
                      icon: const Icon(LucideIcons.clipboardPaste, size: 18),
                      label: const Text('Dán'),
                    ),
                    TextButton.icon(
                      key: const Key('partnerJoinScan'),
                      style: TextButton.styleFrom(minimumSize: const Size(48, 40), foregroundColor: WebPalette.neutral700),
                      onPressed: _busy ? null : _scan,
                      icon: const Icon(LucideIcons.scanQrCode, size: 18),
                      label: const Text('Quét QR'),
                    ),
                  ],
                ),
                if (_error != null) _Note(key: const Key('partnerJoinDialogError'), text: _error!, error: true),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      key: const Key('partnerJoinDialogCancel'),
                      style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(46), foregroundColor: WebPalette.neutral900),
                      onPressed: () => Navigator.of(context).pop(done),
                      child: Text(done != null ? 'Đóng' : 'Huỷ', maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                  ),
                  if (done == null) ...[
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        key: const Key('partnerJoinDialogSubmit'),
                        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(46), backgroundColor: AppColors.emerald),
                        onPressed: _busy || _text.text.trim().isEmpty ? null : _submit,
                        child: Text(_busy ? 'Đang vào…' : 'Vào', maxLines: 1, overflow: TextOverflow.ellipsis),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Việc sau khi vào doanh nghiệp: đăng ký push với doanh nghiệp đó, tải lại danh sách khách (tab Khách hàng hiện ngay), mở hội thoại vừa vào
/// (chờ duyệt mà chưa có hội thoại thì thôi, câu chờ duyệt đã hiện trong ô).
/// Trả `true` khi đã mở hội thoại.
/// [awaitThread]: chờ khung chat đóng mới trả (người gọi dọn việc sau khi đóng khung).
Future<bool> connectPartnerAfterJoin(BuildContext context, ConnectPartnerJoinResult r, {ConnectPartnerRepository? repository, VoidCallback? onChanged, bool awaitThread = false}) async {
  unawaited(ConnectPartnerPush.instance.registerTenant(r.tenantCode, tenantName: r.tenantName));
  // Nguồn cuộc gọi cầu nối của doanh nghiệp vừa vào (nút gọi / chuông ngay, không chờ lượt tải lại).
  unawaited(CallService.instance.ensurePartnerSource(r.tenantCode));
  ConnectInboxAccess.requestRefresh();
  final auth = AuthProvider.instance;
  if (auth != null) ConnectUnreadWatcher.rebind(auth);
  onChanged?.call();
  final id = r.openConversationId;
  if (id == null || !context.mounted) return false;
  unawaited(ChatListTabMemory.select(ChatListTab.customers));
  final open = openConnectPartnerThreadById(context, r.tenantCode, id, onChanged: onChanged, repository: repository);
  if (awaitThread) return open;
  unawaited(open);
  return true;
}

/// "Nhập link mời" → vào → mở hội thoại.
Future<void> runConnectPartnerJoinDialog(BuildContext context, {ConnectPartnerRepository? repository, VoidCallback? onChanged}) async {
  final r = await showConnectPartnerJoinDialog(context, repository: repository);
  if (r == null || !context.mounted) return;
  await connectPartnerAfterJoin(context, r, repository: repository, onChanged: onChanged, awaitThread: true);
}

/// Link mời / QR mở từ ngoài app (phiên nhân viên): "Tham gia (DN)" → vào → mở hội thoại. Mã gõ tay (không có doanh nghiệp) đi ô "Nhập link mời".
Future<void> runConnectPartnerInvite(BuildContext context, ConnectPartnerInvite invite, {ConnectPartnerRepository? repository}) async {
  if (invite.isShortCode) {
    await runConnectPartnerJoinDialog(context, repository: repository);
    return;
  }
  final r = await showConnectPartnerJoinSheet(context, invite, repository: repository);
  if (r == null || !context.mounted) return;
  await connectPartnerAfterJoin(context, r, repository: repository);
}

/// Nhận [ConnectPartnerLinkInbox] (link mời, trang ERP nhận lời mời, bấm thông báo của doanh nghiệp khác) khi phiên NHÂN VIÊN và màn ERP đã sẵn
/// sàng. Cài một lần ở `main`; [flush] gọi lại sau khi đăng nhập xong (mở nguội bằng link).
class ConnectPartnerLinkHost {
  ConnectPartnerLinkHost._();

  static GlobalKey<NavigatorState>? _navigator;
  static bool _busy = false;

  @visibleForTesting
  static ConnectPartnerRepository? repository;

  static void install(GlobalKey<NavigatorState> navigator) {
    if (_navigator != null) ConnectPartnerLinkInbox.pending.removeListener(flush);
    _navigator = navigator;
    ConnectPartnerLinkInbox.pending.addListener(flush);
  }

  @visibleForTesting
  static void uninstall() {
    ConnectPartnerLinkInbox.pending.removeListener(flush);
    _navigator = null;
    _busy = false;
  }

  /// Xử lý việc đang chờ nếu đủ điều kiện (nhân viên đã đăng nhập, có màn). Link mời mở nguội lúc chưa đọc xong phiên (đã rơi vào hộp của lối
  /// khách) cũng được nhận về đây khi hoá ra là nhân viên.
  static void flush() {
    final auth = AuthProvider.instance;
    if (auth == null || !auth.isLoggedIn || auth.isCustomerSession) return;
    final stray = ConnectLinkInbox.pending.value;
    if (stray != null && stray.isInvite) {
      ConnectLinkInbox.take();
      final t = ConnectLinkRouter.partnerTargetOf(stray);
      if (t != null) ConnectPartnerLinkInbox.pending.value = t;
    }
    final context = _navigator?.currentContext;
    if (_busy || context == null || !context.mounted) return;
    final target = ConnectPartnerLinkInbox.take();
    if (target == null) return;
    _busy = true;
    unawaited(_handle(context, target).whenComplete(() {
      _busy = false;
      if (ConnectPartnerLinkInbox.pending.value != null) flush();
    }));
  }

  /// Chỉ giữ [_busy] trong lúc ô "Tham gia" đang mở; khung chat mở sau đó không chặn việc kế tiếp.
  static Future<void> _handle(BuildContext context, ConnectPartnerTarget target) async {
    try {
      final invite = target.invite;
      if (invite != null) {
        await runConnectPartnerInvite(context, invite, repository: repository);
        return;
      }
      unawaited(ChatListTabMemory.select(ChatListTab.customers));
      unawaited(openConnectPartnerThreadById(context, target.tenantCode!, target.conversationId!, repository: repository));
    } catch (e) {
      debugPrint('[ConnectPartner] handle $target failed: $e');
    }
  }
}
