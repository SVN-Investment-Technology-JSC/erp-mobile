import 'package:flutter/material.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../data/mail_api.dart';
import '../../domain/mail_models.dart';
import '../mail_scope.dart';

/// Nối hộp thư: chỉ email và mật khẩu hộp thư (máy chủ do công ty cấu hình sẵn), "Kiểm tra và lưu" thử đăng nhập đúng một lần.
/// `existing` có thì đổi mật khẩu của hộp thư đó.
class MailConnectView extends StatefulWidget {
  final MailStatus status;
  final MailAccount? existing;
  final void Function(MailAccount account) onDone;

  const MailConnectView({super.key, required this.status, this.existing, required this.onDone});

  @override
  State<MailConnectView> createState() => _MailConnectViewState();
}

class _MailConnectViewState extends State<MailConnectView> {
  late final TextEditingController _email = TextEditingController(text: widget.existing?.email ?? (widget.status.accounts.isEmpty ? widget.status.suggestedEmail : ''));
  final TextEditingController _password = TextEditingController();
  late final TextEditingController _name = TextEditingController(text: widget.existing?.displayName ?? (widget.status.accounts.isEmpty ? widget.status.suggestedName : ''));
  bool _busy = false;
  bool _obscure = true;
  String _error = '';

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = '';
    });
    try {
      final account = await MailScope.instance.api.connect(
        id: widget.existing?.id,
        email: _email.text.trim(),
        password: _password.text,
        displayName: _name.text.trim(),
      );
      _password.clear();
      if (mounted) widget.onDone(account);
    } on MailApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'mail.error.generic'.tr());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final domain = widget.status.emailDomain;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        if (widget.existing == null) Text('mail.connect.intro'.tr(), style: const TextStyle(fontSize: 14, color: Color(0xFF475569))),
        const SizedBox(height: 14),
        TextField(
          controller: _email,
          enabled: widget.existing == null,
          keyboardType: TextInputType.emailAddress,
          autocorrect: false,
          decoration: InputDecoration(labelText: 'mail.connect.email'.tr(), hintText: domain.isEmpty ? 'ten@congty.vn' : 'ten@$domain', border: const OutlineInputBorder()),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _password,
          obscureText: _obscure,
          autocorrect: false,
          enableSuggestions: false,
          decoration: InputDecoration(
            labelText: 'mail.connect.password'.tr(),
            helperText: widget.existing != null ? 'mail.connect.keep_password'.tr() : null,
            border: const OutlineInputBorder(),
            suffixIcon: IconButton(icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined), onPressed: () => setState(() => _obscure = !_obscure)),
          ),
        ),
        const SizedBox(height: 12),
        TextField(controller: _name, decoration: InputDecoration(labelText: 'mail.connect.display_name'.tr(), border: const OutlineInputBorder())),
        if (_error.isNotEmpty) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: const Color(0xFFFEF2F2), border: Border.all(color: const Color(0xFFFECACA)), borderRadius: BorderRadius.circular(6)),
            child: Text(_error, key: const Key('mail-connect-error'), style: const TextStyle(color: Color(0xFFB91C1C), fontSize: 13)),
          ),
        ],
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: _busy ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : Text('mail.connect.submit'.tr()),
        ),
        const SizedBox(height: 10),
        Text('mail.connect.secure_note'.tr(), style: const TextStyle(fontSize: 12, color: Color(0xFF64748B))),
      ],
    );
  }
}
