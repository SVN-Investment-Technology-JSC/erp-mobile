import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../../core/theme/web_theme/brand_slot_icons.dart';
import '../../../../core/theme/web_theme/mobile_icon_slots.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import '../../../auth/data/services/password_recovery_api.dart';
import '../../../auth/presentation/widgets/otp_code_input.dart';
import 'profile_row_label.dart';

final RegExp _emailPattern = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

/// Email dài xuống dòng ngay sau `@` (khoảng trắng rộng 0) thay vì cắt giữa tên miền.
String breakableEmail(String email) => email.replaceFirst('@', '@\u200B');

/// Dòng "Email cá nhân" trong hồ sơ: nhập email → Gửi mã → nhập 6 số → Xác nhận → "Đã xác nhận"; gửi lại sau đếm ngược; đổi / xoá.
/// Dùng để nhận mã và mật khẩu mới khi quên mật khẩu. Máy chủ chưa có chức năng (404) thì không hiện gì.
class RecoveryEmailSection extends StatefulWidget {
  const RecoveryEmailSection({super.key, this.api, this.onStatus, this.onUnavailable});

  /// Mặc định [PasswordRecoveryApi.instance].
  final PasswordRecoveryApi? api;

  /// Trạng thái vừa đọc / vừa xác nhận (hộp "Cập nhật thông tin" đóng khi đã xác nhận).
  final ValueChanged<RecoveryEmailStatus>? onStatus;

  /// Máy chủ chưa có chức năng (404) hoặc chưa cấu hình gửi thư: không chặn người dùng.
  final VoidCallback? onUnavailable;

  @override
  State<RecoveryEmailSection> createState() => _RecoveryEmailSectionState();
}

enum _Load { loading, hidden, error, ready }

class _RecoveryEmailSectionState extends State<RecoveryEmailSection> {
  final _emailCtrl = TextEditingController();
  final _codeCtrl = TextEditingController();
  final _emailFocus = FocusNode();
  final _codeFocus = FocusNode();

  _Load _load = _Load.loading;
  RecoveryEmailStatus _status = const RecoveryEmailStatus();
  bool _editing = false;
  RecoveryCodeTicket? _ticket;
  String? _ticketEmail;
  /// Thao tác đang chờ máy chủ: 'send' | 'resend' | 'verify' | 'remove'.
  String? _busyOp;
  String? _error;
  bool _notConfigured = false;
  String? _fieldError;
  int _resendLeft = 0;
  Timer? _timer;

  PasswordRecoveryApi get _api => widget.api ?? PasswordRecoveryApi.instance;

  bool get _busy => _busyOp != null;

  @override
  void initState() {
    super.initState();
    // Nút Xác nhận bật / tắt theo số chữ số đã nhập.
    _codeCtrl.addListener(_onCode);
    _fetch();
  }

  void _onCode() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _timer?.cancel();
    _codeCtrl.removeListener(_onCode);
    _emailCtrl.dispose();
    _codeCtrl.dispose();
    _emailFocus.dispose();
    _codeFocus.dispose();
    super.dispose();
  }

  Future<void> _fetch() async {
    if (_load != _Load.loading) setState(() => _load = _Load.loading);
    try {
      final status = await _api.getRecoveryEmail();
      if (!mounted) return;
      setState(() {
        _status = status;
        _load = _Load.ready;
        _editing = status.isEmpty;
      });
      widget.onStatus?.call(status);
    } on RecoveryApiException catch (e) {
      if (!mounted) return;
      setState(() => _load = e.kind == RecoveryErrorKind.unsupported ? _Load.hidden : _Load.error);
      if (e.kind == RecoveryErrorKind.unsupported) widget.onUnavailable?.call();
    } catch (_) {
      if (mounted) setState(() => _load = _Load.error);
    }
  }

  void _setError(Object e) {
    final error = e is RecoveryApiException ? e : RecoveryApiException.generic();
    _notConfigured = error.kind == RecoveryErrorKind.notConfigured;
    if (_notConfigured) WidgetsBinding.instance.addPostFrameCallback((_) => widget.onUnavailable?.call());
    _error = error.kind == RecoveryErrorKind.unsupported ? 'auth.recovery.error.generic'.tr() : error.message;
  }

  void _startCountdown(int seconds) {
    _timer?.cancel();
    _resendLeft = seconds;
    if (seconds > 0) _tick();
  }

  /// Đếm ngược từng giây bằng hẹn giờ MỘT LẦN tự nối tiếp (dừng khi hết lượt / rời màn) thay cho `Timer.periodic`.
  void _tick() {
    _timer = Timer(const Duration(seconds: 1), () {
      if (!mounted) return;
      setState(() => _resendLeft = _resendLeft > 0 ? _resendLeft - 1 : 0);
      if (_resendLeft > 0) _tick();
    });
  }

  Future<void> _send(String raw) async {
    final email = raw.trim();
    if (!_emailPattern.hasMatch(email)) {
      setState(() => _fieldError = 'account.recovery.email_invalid'.tr());
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busyOp = 'send';
      _error = null;
      _fieldError = null;
    });
    try {
      final ticket = await _api.setRecoveryEmail(email);
      if (!mounted) return;
      setState(() {
        _ticket = ticket;
        _ticketEmail = email;
        _editing = false;
        _codeCtrl.clear();
        _startCountdown(ticket.resendAfterSeconds);
      });
    } catch (e) {
      if (mounted) setState(() => _setError(e));
    } finally {
      if (mounted) setState(() => _busyOp = null);
    }
  }

  Future<void> _resend() async {
    final ticket = _ticket;
    if (ticket == null || _busy || _resendLeft > 0) return;
    setState(() {
      _busyOp = 'resend';
      _error = null;
    });
    try {
      final next = await _api.resendRecoveryEmail(ticket.requestId);
      if (!mounted) return;
      setState(() {
        _ticket = next;
        _codeCtrl.clear();
        _startCountdown(next.resendAfterSeconds);
      });
    } catch (e) {
      if (mounted) setState(() => _setError(e));
    } finally {
      if (mounted) setState(() => _busyOp = null);
    }
  }

  Future<void> _verify() async {
    final ticket = _ticket;
    final code = _codeCtrl.text;
    if (ticket == null || _busy || code.length != 6) return;
    setState(() {
      _busyOp = 'verify';
      _error = null;
    });
    try {
      final status = await _api.verifyRecoveryEmail(requestId: ticket.requestId, code: code);
      if (!mounted) return;
      _timer?.cancel();
      setState(() {
        _status = RecoveryEmailStatus(
          email: status.email ?? _ticketEmail,
          verified: true,
          verifiedAt: status.verifiedAt,
        );
        _ticket = null;
        _ticketEmail = null;
        _editing = false;
      });
      widget.onStatus?.call(_status);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _setError(e);
        _codeCtrl.clear();
      });
      _codeFocus.requestFocus();
    } finally {
      if (mounted) setState(() => _busyOp = null);
    }
  }

  Future<void> _remove() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('account.recovery.remove_title'.tr(), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('account.recovery.cancel'.tr())),
          TextButton(
            key: const Key('recovery.remove.confirm'),
            style: TextButton.styleFrom(foregroundColor: WebPalette.danger600Xb91c1c),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('account.recovery.remove'.tr()),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() {
      _busyOp = 'remove';
      _error = null;
    });
    try {
      await _api.removeRecoveryEmail();
      if (!mounted) return;
      _timer?.cancel();
      setState(() {
        _status = const RecoveryEmailStatus();
        _ticket = null;
        _ticketEmail = null;
        _emailCtrl.clear();
        _editing = true;
      });
    } catch (e) {
      if (mounted) setState(() => _setError(e));
    } finally {
      if (mounted) setState(() => _busyOp = null);
    }
  }

  /// Mã còn hạn từ lần gửi trước (GET trả `pendingRequestId`): nhập tiếp, không gửi thư mới.
  void _enterCode(RecoveryCodeTicket ticket, String email) {
    setState(() {
      _ticket = ticket;
      _ticketEmail = email;
      _editing = false;
      _error = null;
      _codeCtrl.clear();
      _startCountdown(ticket.resendAfterSeconds);
    });
  }

  void _edit([String? prefill]) {
    _timer?.cancel();
    setState(() {
      _ticket = null;
      _ticketEmail = null;
      _editing = true;
      _error = null;
      _fieldError = null;
      _emailCtrl.text = prefill ?? '';
      _emailCtrl.selection = TextSelection.collapsed(offset: _emailCtrl.text.length);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _emailFocus.requestFocus();
    });
  }

  void _cancelEdit() {
    FocusScope.of(context).unfocus();
    setState(() {
      _editing = false;
      _error = null;
      _fieldError = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_load == _Load.hidden) return const SizedBox.shrink();
    final ticket = _ticket;
    final showValue = ticket != null ? _ticketEmail : (_editing ? null : _status.email);
    return Column(
      key: const Key('recovery.section'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(height: 16, color: WebPalette.neutral100),
        _header(showValue),
        if (_load == _Load.ready) ...[
          if (ticket != null)
            _codeBlock(ticket)
          else if (_editing)
            _editBlock()
          else
            _displayBlock(),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                _error!,
                key: const Key('recovery.error'),
                style: TextStyle(
                  fontSize: 12,
                  height: 1.35,
                  fontWeight: FontWeight.w600,
                  color: _notConfigured ? WebPalette.warning700Xb45309 : WebPalette.danger700X991b1b,
                ),
              ),
            ),
        ],
      ],
    );
  }

  Widget _header(String? value) {
    return Row(
      children: [
        BrandSlotIcon.lucide(MobileIconSlots.profileRecoveryEmail, LucideIcons.mailCheck, size: 16, color: WebPalette.neutral400),
        const SizedBox(width: 10),
        ProfileRowLabel('account.recovery.label'.tr()),
        const SizedBox(width: 12),
        Expanded(
          child: switch (_load) {
            _Load.loading => const Align(
              alignment: Alignment.centerRight,
              child: SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: WebPalette.info500)),
            ),
            _Load.error => Align(
              alignment: Alignment.centerRight,
              child: _action('account.recovery.retry'.tr(), _fetch, key: const Key('recovery.retry')),
            ),
            _ => Text(
              breakableEmail(value ?? ''),
              key: const Key('recovery.value'),
              textAlign: TextAlign.right,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
            ),
          },
        ),
      ],
    );
  }

  Widget _displayBlock() {
    final s = _status;
    final pending = s.pendingOther;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (s.email != null)
            Wrap(
              alignment: WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 4,
              runSpacing: 4,
              children: [
                _chip(s.verified),
                if (!s.verified) _action('account.recovery.send'.tr(), _busy ? null : () => _send(s.email!), key: const Key('recovery.send_again')),
                _action('account.recovery.change'.tr(), _busy ? null : () => _edit(s.email), key: const Key('recovery.change')),
                _action('account.recovery.remove'.tr(), _busy ? null : _remove, key: const Key('recovery.remove'), danger: true),
              ],
            ),
          if (pending != null)
            Wrap(
              alignment: WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 4,
              runSpacing: 4,
              children: [
                Text(
                  'account.recovery.pending'.tr(args: {'email': pending}),
                  key: const Key('recovery.pending'),
                  style: const TextStyle(fontSize: 12, color: WebPalette.neutral600),
                ),
                if (s.pendingTicket != null)
                  _action(
                    'account.recovery.enter_code'.tr(),
                    _busy ? null : () => _enterCode(s.pendingTicket!, pending),
                    key: const Key('recovery.enter_code'),
                  )
                else
                  _action('account.recovery.send'.tr(), _busy ? null : () => _send(pending), key: const Key('recovery.send_pending')),
                if (s.email == null)
                  _action('account.recovery.remove'.tr(), _busy ? null : _remove, key: const Key('recovery.remove'), danger: true),
              ],
            ),
        ],
      ),
    );
  }

  Widget _editBlock() {
    final canCancel = !_status.isEmpty;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const Key('recovery.email'),
            controller: _emailCtrl,
            focusNode: _emailFocus,
            enabled: !_busy,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.send,
            autofillHints: const [AutofillHints.email],
            autocorrect: false,
            enableSuggestions: false,
            onChanged: (_) {
              if (_fieldError != null) setState(() => _fieldError = null);
            },
            onSubmitted: _busy ? null : _send,
            style: const TextStyle(fontSize: 13, color: WebPalette.neutral900),
            decoration: InputDecoration(
              isDense: true,
              hintText: 'account.recovery.hint'.tr(),
              hintStyle: const TextStyle(fontSize: 13, color: WebPalette.neutral400),
              errorText: _fieldError,
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              fillColor: WebPalette.neutral50,
              filled: true,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: WebPalette.neutral200)),
              enabledBorder:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: WebPalette.neutral200)),
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: WebPalette.info500)),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.end,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              if (canCancel) _action('account.recovery.cancel'.tr(), _busy ? null : _cancelEdit, key: const Key('recovery.cancel')),
              _primary(
                'account.recovery.send'.tr(),
                _busy ? null : () => _send(_emailCtrl.text),
                key: const Key('recovery.send'),
                busy: _busyOp == 'send',
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _codeBlock(RecoveryCodeTicket ticket) {
    final complete = _codeCtrl.text.length == 6;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'account.recovery.sent'.tr(),
            key: const Key('recovery.sent'),
            style: const TextStyle(fontSize: 12, color: WebPalette.neutral600, height: 1.35),
          ),
          const SizedBox(height: 8),
          OtpCodeInput(
            key: const Key('recovery.code'),
            controller: _codeCtrl,
            focusNode: _codeFocus,
            semanticsLabel: 'account.recovery.code_label'.tr(),
            onSubmitted: (_) => _verify(),
            colors: const OtpCodeColors(
              fill: WebPalette.neutral50,
              border: WebPalette.neutral200,
              focusBorder: WebPalette.info500,
              text: WebPalette.neutral900,
              cursor: WebPalette.info500,
            ),
          ),
          const SizedBox(height: 10),
          _primary(
            'account.recovery.verify'.tr(),
            _busy || !complete ? null : _verify,
            key: const Key('recovery.verify'),
            busy: _busyOp == 'verify',
          ),
          const SizedBox(height: 2),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 4,
            children: [
              _action(
                _resendLeft > 0
                    ? 'account.recovery.resend_in'.tr(args: {'s': _resendLeft})
                    : 'account.recovery.resend'.tr(),
                _busy || _resendLeft > 0 ? null : _resend,
                key: const Key('recovery.resend'),
              ),
              _action('account.recovery.change_email'.tr(), _busy ? null : () => _edit(_ticketEmail), key: const Key('recovery.change_email')),
            ],
          ),
        ],
      ),
    );
  }

  Widget _chip(bool verified) {
    final fg = verified ? WebPalette.success700X047857 : WebPalette.warning700Xb45309;
    final bg = verified ? WebPalette.success50Xecfdf5 : WebPalette.warning50Xfff7ed;
    return Container(
      key: const Key('recovery.status'),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(verified ? LucideIcons.circleCheck : LucideIcons.clock, size: 12, color: fg),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              (verified ? 'account.recovery.verified' : 'account.recovery.unverified').tr(),
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: fg),
            ),
          ),
        ],
      ),
    );
  }

  Widget _action(String label, VoidCallback? onTap, {Key? key, bool danger = false}) {
    return TextButton(
      key: key,
      onPressed: onTap,
      style: TextButton.styleFrom(
        foregroundColor: danger ? WebPalette.danger600Xb91c1c : WebPalette.info600X1d4ed8,
        disabledForegroundColor: WebPalette.neutral400,
        minimumSize: const Size(40, 40),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        visualDensity: VisualDensity.compact,
      ),
      // Cỡ chữ đặt ở Text (gộp với kiểu chữ của theme) để giữ font của app.
      child: Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
    );
  }

  Widget _primary(String label, VoidCallback? onTap, {Key? key, bool busy = false}) {
    return ElevatedButton(
      key: key,
      onPressed: onTap,
      style: ElevatedButton.styleFrom(
        elevation: 0,
        minimumSize: const Size(88, 40),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        disabledBackgroundColor: WebPalette.neutral200,
        disabledForegroundColor: WebPalette.neutral400,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      child: busy
          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: WebPalette.neutral500))
          : Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
    );
  }
}
