import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/account/biometric_unlock_service.dart';
import '../../data/account/connect_settings_api.dart';
import '../../data/connect_services.dart';
import '../../domain/connect_account_models.dart';
import '../customer/cx_theme.dart';
import '../shell/connect_device_approval.dart';
import 'customer_settings_tab.dart';
import 'cx_page.dart';

/// Màn 10 "‹ Bảo mật": Đổi mật khẩu (hiện tại, mới + thanh độ mạnh, nhập lại, "Cập nhật mật khẩu") · 🔐 OTP khoá "Cần Zalo OA" ·
/// 🧬 Face ID / vân tay (qua [BiometricUnlockService] của M0) · 📱 Thiết bị đăng nhập (n) › · "Sau khi đổi, các thiết bị khác sẽ bị đăng xuất."
/// Khách vãng lai không có mật khẩu (mật khẩu thuộc tài khoản): dòng "Tạo tài khoản" (nếu M0 đã cắm).
class CustomerSecurityPage extends StatefulWidget {
  const CustomerSecurityPage({super.key});

  @override
  State<CustomerSecurityPage> createState() => _CustomerSecurityPageState();
}

class _CustomerSecurityPageState extends State<CustomerSecurityPage> {
  int? _devices;
  bool _bioAvailable = false;
  bool _bioEnabled = false;
  bool _bioBusy = false;
  String? _bioError;
  bool _loaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loaded) return;
    _loaded = true;
    _load();
  }

  Future<void> _load() async {
    final s = CustomerSettingsScope.of(context);
    final bio = BiometricUnlockServices.current;
    try {
      final available = await bio.isAvailable();
      final enabled = available && await bio.isEnabled();
      if (mounted) {
        setState(() {
          _bioAvailable = available;
          _bioEnabled = enabled;
        });
      }
    } catch (_) {}
    try {
      final n = s.account != null
          ? (await ConnectSettingsApis.current.sessions()).length
          : (s.session == null ? 0 : (await (ConnectServices.instance..ensureReady()).auth.listDevices(s.session!)).length);
      if (mounted) setState(() => _devices = n);
    } catch (_) {}
  }

  Future<void> _toggleBio(bool on) async {
    final bio = BiometricUnlockServices.current;
    setState(() {
      _bioBusy = true;
      _bioError = null;
    });
    try {
      if (on) {
        final ok = await bio.enable();
        if (mounted) setState(() => _bioEnabled = ok);
      } else {
        await bio.disable();
        if (mounted) setState(() => _bioEnabled = false);
      }
    } catch (e) {
      if (mounted) setState(() => _bioError = cxErrorText(e));
    } finally {
      if (mounted) setState(() => _bioBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = CustomerSettingsScope.of(context);
    final on = 'connect.account.settings.on'.tr();
    final off = 'connect.account.settings.off'.tr();
    return CxPage(
      title: 'connect.account.security.title'.tr(),
      listKey: const Key('cxSecurity'),
      children: [
        if (s.account != null) CustomerPasswordForm(needsCurrent: s.account!.needsCurrentPassword),
        CxRow(
          key: const Key('cxOtpRow'),
          icon: '🔐',
          label: 'connect.account.security.otp'.tr(),
          hint: 'connect.account.security.otp_unavailable'.tr(),
          trailing: CxSwitch(value: false, onChanged: null, onLabel: on, offLabel: off, semanticLabel: 'connect.account.security.otp'.tr()),
        ),
        CxRow(
          key: const Key('cxBiometricRow'),
          icon: '🧬',
          label: 'connect.account.security.biometric'.tr(),
          hint: !_bioAvailable ? 'connect.account.security.biometric_unsupported'.tr() : (s.account == null ? 'connect.account.security.biometric_need_account'.tr() : null),
          trailing: CxSwitch(
            key: const Key('cxBiometricSwitch'),
            value: _bioEnabled,
            onChanged: _bioAvailable && s.account != null && !_bioBusy ? _toggleBio : null,
            onLabel: on,
            offLabel: off,
            semanticLabel: 'connect.account.security.biometric'.tr(),
          ),
        ),
        if (_bioError != null) CxStatus(error: _bioError),
        CxRow(
          key: const Key('cxDevicesRow'),
          icon: '📱',
          label: 'connect.account.security.devices'.tr(args: {'n': _devices?.toString() ?? '…'}),
          onTap: () => openCustomerSettingsPage<void>(context, const CustomerDevicesPage()).then((_) => _load()),
        ),
        CxNote('connect.account.security.note'.tr()),
      ],
    );
  }
}

/// Đổi mật khẩu tài khoản (màn 10): thanh độ mạnh "Mạnh · ≥ 8 ký tự, gồm chữ hoa, số, ký tự đặc biệt". `PUT account/password`.
class CustomerPasswordForm extends StatefulWidget {
  const CustomerPasswordForm({super.key, required this.needsCurrent});
  final bool needsCurrent;

  @override
  State<CustomerPasswordForm> createState() => _CustomerPasswordFormState();
}

class _CustomerPasswordFormState extends State<CustomerPasswordForm> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _again = TextEditingController();
  bool _busy = false;
  String? _error;
  String? _ok;

  @override
  void initState() {
    super.initState();
    for (final c in [_current, _next, _again]) {
      c.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _again.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final next = _next.text;
    if (!connectPasswordStrength(next).ok) return setState(() => _error = 'connect.account.security.too_short'.tr());
    if (next != _again.text) return setState(() => _error = 'connect.account.security.mismatch'.tr());
    setState(() {
      _busy = true;
      _error = null;
      _ok = null;
    });
    try {
      await ConnectSettingsApis.current.setPassword(newPassword: next, currentPassword: widget.needsCurrent || _current.text.isNotEmpty ? _current.text : null);
      _current.clear();
      _next.clear();
      _again.clear();
      if (mounted) setState(() => _ok = 'connect.account.security.updated'.tr());
    } catch (e) {
      if (mounted) setState(() => _error = cxErrorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strength = connectPasswordStrength(_next.text);
    final color = strength.score >= 3 ? Cx.success : (strength.score == 2 ? Cx.warningBorder : Cx.badge);
    final canSubmit = !_busy && _next.text.isNotEmpty && (!widget.needsCurrent || _current.text.isNotEmpty);
    Widget field(Key key, TextEditingController c, String hint) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: TextField(key: key, controller: c, obscureText: true, decoration: cxInput(hint: hint)),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CxSectionTitle('connect.account.security.change_password'.tr()),
        if (widget.needsCurrent) field(const Key('cxPwCurrent'), _current, 'connect.account.security.current'.tr()),
        field(const Key('cxPwNew'), _next, 'connect.account.security.new'.tr()),
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: SizedBox(
              height: 6,
              child: Stack(
                children: [
                  const Positioned.fill(child: ColoredBox(color: Cx.border)),
                  FractionallySizedBox(key: const Key('cxPwMeter'), widthFactor: strength.score / 4, child: ColoredBox(color: color, child: const SizedBox.expand())),
                ],
              ),
            ),
          ),
        ),
        CxNote(_next.text.isEmpty ? 'connect.account.security.policy'.tr() : '${strength.labelKey.tr()} · ${'connect.account.security.policy'.tr()}', key: const Key('cxPwStrength')),
        field(const Key('cxPwAgain'), _again, 'connect.account.security.confirm'.tr()),
        const SizedBox(height: 6),
        CxButton('connect.account.security.update'.tr(), key: const Key('cxPwSubmit'), busy: _busy, onPressed: canSubmit ? _submit : null),
        CxStatus(error: _error, ok: _ok),
        const SizedBox(height: 6),
      ],
    );
  }
}

/// "Thiết bị đăng nhập": tài khoản → `account/sessions` (đăng xuất máy khác); khách vãng lai → thiết bị của phiên doanh nghiệp.
/// Kèm "Duyệt đăng nhập thiết bị mới" (quét QR của máy mới).
class CustomerDevicesPage extends StatefulWidget {
  const CustomerDevicesPage({super.key});

  @override
  State<CustomerDevicesPage> createState() => _CustomerDevicesPageState();
}

class _CustomerDevicesPageState extends State<CustomerDevicesPage> {
  List<ConnectAccountSessionView>? _rows;
  String? _error;
  bool _loaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loaded) return;
    _loaded = true;
    _load();
  }

  Future<void> _load() async {
    final s = CustomerSettingsScope.of(context);
    try {
      final List<ConnectAccountSessionView> rows;
      if (s.account != null) {
        rows = await ConnectSettingsApis.current.sessions();
      } else if (s.session != null) {
        rows = [
          for (final d in await (ConnectServices.instance..ensureReady()).auth.listDevices(s.session!))
            ConnectAccountSessionView(id: d.id, platform: '', deviceLabel: d.name, lastUsedAt: d.lastActiveAt, current: d.current),
        ];
      } else {
        rows = const [];
      }
      if (mounted) setState(() => _rows = rows);
    } catch (e) {
      if (mounted) setState(() => _error = cxErrorText(e));
    }
  }

  Future<void> _revoke(ConnectAccountSessionView row) async {
    final s = CustomerSettingsScope.of(context);
    try {
      if (s.account != null) {
        await ConnectSettingsApis.current.revokeSession(row.id);
      } else if (s.session != null) {
        await ConnectServices.instance.auth.revokeDevice(s.session!, row.id);
      }
      await _load();
    } catch (e) {
      if (mounted) setState(() => _error = cxErrorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    return CxPage(
      title: 'connect.account.security.devices_title'.tr(),
      listKey: const Key('cxDevices'),
      children: [
        if (rows == null && _error == null) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator(color: Cx.accentStrong))),
        for (final r in rows ?? const <ConnectAccountSessionView>[])
          CxRow(
            key: Key('device_${r.id}'),
            icon: r.platform == 'web' ? '💻' : '📱',
            label: r.current ? '${r.deviceLabel} ${'connect.account.security.this_device'.tr()}' : r.deviceLabel,
            hint: r.biometric ? 'connect.account.security.biometric'.tr() : null,
            trailing: r.current
                ? null
                : TextButton(
                    key: Key('revoke_${r.id}'),
                    style: TextButton.styleFrom(foregroundColor: Cx.danger, minimumSize: const Size(48, 44)),
                    onPressed: () => _revoke(r),
                    child: Text('connect.account.security.revoke'.tr()),
                  ),
          ),
        CxStatus(error: _error),
        const SizedBox(height: 12),
        CxButton(
          'connect.account.approve_device'.tr(),
          key: const Key('approveDeviceButton'),
          icon: '📷',
          outline: true,
          onPressed: () async {
            final auth = context.read<AuthProvider>();
            if (await scanAndApproveDevice(context, auth)) await _load();
          },
        ),
      ],
    );
  }
}

/// "🔑 Phương thức đăng nhập" (`account/login-methods`).
class CustomerLoginMethodsPage extends StatefulWidget {
  const CustomerLoginMethodsPage({super.key});

  @override
  State<CustomerLoginMethodsPage> createState() => _CustomerLoginMethodsPageState();
}

class _CustomerLoginMethodsPageState extends State<CustomerLoginMethodsPage> {
  ConnectAccountLoginMethods? _m;
  String? _error;

  @override
  void initState() {
    super.initState();
    ConnectSettingsApis.current.loginMethods().then((m) {
      if (mounted) setState(() => _m = m);
    }, onError: (Object e) {
      if (mounted) setState(() => _error = cxErrorText(e));
    });
  }

  @override
  Widget build(BuildContext context) {
    final m = _m;
    String state(bool on) => (on ? 'connect.account.methods.available' : 'connect.account.methods.unavailable').tr();
    return CxPage(
      title: 'connect.account.methods.title'.tr(),
      listKey: const Key('cxMethods'),
      children: [
        if (m == null && _error == null) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator(color: Cx.accentStrong))),
        CxStatus(error: _error),
        if (m != null) ...[
          CxRow(icon: '🔑', label: 'connect.account.methods.password'.tr(), value: state(m.password)),
          CxRow(icon: '🔐', label: 'connect.account.methods.otp'.tr(), hint: m.otpAvailable ? null : 'connect.account.security.otp_unavailable'.tr(), value: state(m.otpAvailable)),
          CxRow(icon: '📷', label: 'connect.account.methods.qr'.tr(), value: state(m.qrPairing)),
          CxRow(icon: '🧬', label: 'connect.account.methods.biometric'.tr(), value: state(m.biometricDevices.isNotEmpty)),
          for (final d in m.biometricDevices)
            CxRow(label: d.deviceLabel, hint: d.enabledAt == null ? null : '${d.enabledAt!.toLocal().day}/${d.enabledAt!.toLocal().month}/${d.enabledAt!.toLocal().year}'),
        ],
      ],
    );
  }
}

/// "🗑 Xoá tài khoản": gõ "XOÁ" + mật khẩu → `POST account/delete`.
class CustomerDeleteAccountPage extends StatefulWidget {
  const CustomerDeleteAccountPage({super.key});

  @override
  State<CustomerDeleteAccountPage> createState() => _CustomerDeleteAccountPageState();
}

class _CustomerDeleteAccountPageState extends State<CustomerDeleteAccountPage> {
  final _confirm = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _confirm.addListener(() => setState(() {}));
    _password.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _confirm.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final s = CustomerSettingsScope.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ConnectSettingsApis.current.deleteAccount(password: _password.text, confirm: _confirm.text.trim());
      if (!mounted) return;
      Navigator.of(context).popUntil((r) => r.isFirst);
      await s.onDeleted();
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = cxErrorText(e);
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ready = !_busy && _password.text.isNotEmpty && isConnectAccountDeleteConfirm(_confirm.text);
    return CxPage(
      title: 'connect.account.delete.title'.tr(),
      listKey: const Key('cxDelete'),
      children: [
        Padding(padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4), child: Text('connect.account.delete.warning'.tr(), style: const TextStyle(color: Cx.text, height: 1.45))),
        Padding(padding: const EdgeInsets.only(top: 6, bottom: 4, left: 2), child: Text('connect.account.delete.type'.tr(), style: const TextStyle(fontSize: 13.5, color: Cx.text))),
        TextField(key: const Key('cxDeleteConfirm'), controller: _confirm, textCapitalization: TextCapitalization.characters, autocorrect: false, decoration: cxInput()),
        Padding(padding: const EdgeInsets.only(top: 10, bottom: 4, left: 2), child: Text('connect.account.delete.password'.tr(), style: const TextStyle(fontSize: 13.5, color: Cx.text))),
        TextField(key: const Key('cxDeletePassword'), controller: _password, obscureText: true, decoration: cxInput()),
        CxStatus(error: _error),
        const SizedBox(height: 12),
        CxButton('connect.account.delete.confirm'.tr(), key: const Key('cxDeleteSubmit'), danger: true, busy: _busy, onPressed: ready ? _submit : null),
      ],
    );
  }
}
