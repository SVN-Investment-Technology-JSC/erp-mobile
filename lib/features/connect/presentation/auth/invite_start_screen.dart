import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:url_launcher/url_launcher.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/connect_services.dart';
import '../../data/connect_workspace_actions.dart';
import '../../domain/connect_links.dart';
import '../../domain/connect_models.dart';
import '../connect_style.dart';
import '../shell/customer_shell.dart';

/// Mở link / quét QR mời: tên điền sẵn (hoặc tự gõ) -> "Bắt đầu" -> chat ngay, KHÔNG OTP. Thẻ doanh nghiệp vào "ví phiên" của máy.
class InviteStartScreen extends StatefulWidget {
  const InviteStartScreen({super.key, required this.tenantCode, this.inviteCode});

  final String tenantCode;
  final String? inviteCode;

  @override
  State<InviteStartScreen> createState() => _InviteStartScreenState();
}

class _InviteStartScreenState extends State<InviteStartScreen> {
  final _nameCtl = TextEditingController();
  ConnectInvitePreview? _preview;
  bool _loading = true;
  bool _busy = false;
  bool _invalid = false;
  bool _failed = false;
  String _failKey = 'connect.invite.failed';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _nameCtl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final services = ConnectServices.instance..ensureReady();
    try {
      final p = await services.auth.resolveInvite(widget.tenantCode, inviteCode: widget.inviteCode);
      if (!mounted) return;
      setState(() {
        _preview = p;
        _loading = false;
        if ((p.inviteeName ?? '').isNotEmpty && _nameCtl.text.isEmpty) _nameCtl.text = p.inviteeName!;
      });
    } catch (_) {
      // Mã sai / hết hạn / đã dùng: một thông báo chung (chống dò).
      if (mounted) setState(() { _loading = false; _invalid = true; });
    }
  }

  Future<void> _start() async {
    final name = _nameCtl.text.trim();
    if (name.isEmpty || _busy) return;
    final auth = context.read<AuthProvider>();
    final navigator = Navigator.of(context);
    setState(() { _busy = true; _failed = false; });
    try {
      await ConnectWorkspaceActions(auth).startWithInvite(tenantCode: widget.tenantCode, inviteCode: widget.inviteCode, displayName: name);
      if (!mounted) return;
      navigator.pushAndRemoveUntil(MaterialPageRoute<void>(builder: (_) => const CustomerShell()), (r) => false);
    } catch (e) {
      // Link cá nhân gắn thiết bị đầu tiên (409), giới hạn tốc độ (429), mạng: nói gọn, chỉ cách xử lý.
      final key = e is ConnectAuthException
          ? switch (e.error) {
              ConnectAuthError.deviceBound => 'connect.invite.device_bound',
              ConnectAuthError.rateLimited => 'connect.login.error.rate',
              ConnectAuthError.network => 'connect.login.error.network',
              _ => 'connect.invite.failed',
            }
          : 'connect.invite.failed';
      if (mounted) setState(() { _busy = false; _failed = true; _failKey = key; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tenant = _preview?.tenant;
    return Scaffold(
      backgroundColor: ConnectStyle.surface,
      appBar: AppBar(
        backgroundColor: ConnectStyle.surface,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          tooltip: MaterialLocalizations.of(context).backButtonTooltip,
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          icon: const Icon(Icons.arrow_back_ios_new, size: 18, color: ConnectStyle.ink),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: ConnectStyle.maxFormWidth),
            child: SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
              child: _loading
                  ? const Padding(padding: EdgeInsets.only(top: 80), child: Center(child: CircularProgressIndicator(color: ConnectStyle.brand)))
                  : _invalid || tenant == null
                  ? Column(
                      key: const Key('inviteInvalid'),
                      children: [
                        const SizedBox(height: 40),
                        const Icon(Icons.link_off_rounded, size: 48, color: ConnectStyle.muted),
                        const SizedBox(height: 12),
                        Text('connect.invite.invalid'.tr(), textAlign: TextAlign.center, style: const TextStyle(color: ConnectStyle.muted, fontSize: 14, height: 1.4)),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(child: ConnectAvatar(name: tenant.name, size: 64)),
                        const SizedBox(height: 14),
                        Text('connect.invite.from'.tr(), textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, color: ConnectStyle.muted)),
                        const SizedBox(height: 2),
                        Text(tenant.name, key: const Key('inviteTenantName'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: ConnectStyle.ink)),
                        const SizedBox(height: 22),
                        TextField(
                          key: const Key('inviteNameField'),
                          controller: _nameCtl,
                          textCapitalization: TextCapitalization.words,
                          textInputAction: TextInputAction.done,
                          decoration: ConnectStyle.field('connect.invite.name'.tr(), prefix: const Icon(Icons.person_outline_rounded)),
                          onChanged: (_) => setState(() => _failed = false),
                          onSubmitted: (_) => _start(),
                        ),
                        const SizedBox(height: 16),
                        if (_preview?.captchaRequired == true)
                          OutlinedButton.icon(
                            key: const Key('inviteOpenBrowser'),
                            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(ConnectStyle.touch)),
                            icon: const Icon(Icons.open_in_browser_rounded),
                            label: Text('connect.invite.open_browser'.tr()),
                            onPressed: () => launchUrl(Uri.parse(ConnectLink(tenantCode: widget.tenantCode, inviteCode: widget.inviteCode).toWebLink()), mode: LaunchMode.externalApplication),
                          )
                        else
                        FilledButton(
                          key: const Key('inviteStart'),
                          style: ConnectStyle.primaryButton(),
                          onPressed: _busy ? null : _start,
                          child: _busy ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : Text('connect.invite.start'.tr()),
                        ),
                        if (_failed) ...[
                          const SizedBox(height: 12),
                          Text(_failKey.tr(), key: const Key('inviteFailed'), textAlign: TextAlign.center, style: const TextStyle(color: ConnectStyle.danger, fontSize: 13)),
                        ],
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
