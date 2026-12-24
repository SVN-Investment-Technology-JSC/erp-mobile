import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../data/connect_account_service.dart';
import '../../domain/connect_account.dart';
import '../../domain/connect_links.dart';
import '../connect_customer_theme.dart';

/// "Nhập mã mời" (mã gõ tay ABC-7K2Q, mẫu màn 1): chuẩn hoá mã → `POST invite-code/resolve` → link mời để mở màn 1. Huỷ trả null.
Future<ConnectLink?> showInviteCodeSheet(BuildContext context, {ConnectAccountService? service}) => showModalBottomSheet<ConnectLink>(
  context: context,
  useSafeArea: true,
  isScrollControlled: true,
  showDragHandle: true,
  backgroundColor: Colors.white,
  builder: (ctx) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
    child: _InviteCodeSheet(service: service ?? ConnectAccountService()),
  ),
);

class _InviteCodeSheet extends StatefulWidget {
  const _InviteCodeSheet({required this.service});
  final ConnectAccountService service;

  @override
  State<_InviteCodeSheet> createState() => _InviteCodeSheetState();
}

class _InviteCodeSheetState extends State<_InviteCodeSheet> {
  final _ctl = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    if (normalizeInviteShortCode(_ctl.text) == null) {
      setState(() => _error = 'connect.entry.code_format'.tr());
      return;
    }
    final navigator = Navigator.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final link = await widget.service.resolveInviteCode(_ctl.text);
      if (mounted) navigator.pop(link);
    } on ConnectAccountException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.error == ConnectAccountError.inviteInvalid || e.error == ConnectAccountError.invalid ? 'connect.entry.code_invalid'.tr() : connectAccountErrorText(e);
      });
    } catch (e) {
      if (mounted) setState(() { _busy = false; _error = connectAccountErrorText(e); });
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(
        key: const Key('inviteCodeSheet'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('connect.entry.code'.tr(), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: ConnectCustomerTheme.text)),
          const SizedBox(height: 6),
          Text('connect.entry.code_hint'.tr(), style: ConnectCustomerTheme.mutedStyle),
          const SizedBox(height: 12),
          TextField(
            key: const Key('inviteCodeField'),
            controller: _ctl,
            autofocus: true,
            autocorrect: false,
            enableSuggestions: false,
            textCapitalization: TextCapitalization.characters,
            inputFormatters: [LengthLimitingTextInputFormatter(9), _UpperCase()],
            textInputAction: TextInputAction.go,
            onSubmitted: (_) => _submit(),
            onChanged: (_) => setState(() => _error = null),
            style: const TextStyle(color: ConnectCustomerTheme.text, fontSize: 20, fontWeight: FontWeight.w600, letterSpacing: 2),
            decoration: ConnectCustomerTheme.input('ABC-7K2Q'),
          ),
          if (_error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, key: const Key('inviteCodeError'), style: ConnectCustomerTheme.error)),
          const SizedBox(height: 14),
          FilledButton(
            key: const Key('inviteCodeSubmit'),
            style: ConnectCustomerTheme.primaryButton(),
            onPressed: _busy || _ctl.text.trim().isEmpty ? null : _submit,
            child: _busy
                ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: ConnectCustomerTheme.primaryText))
                : Text('connect.entry.code_open'.tr()),
          ),
        ],
      ),
    );
  }
}

class _UpperCase extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) => newValue.copyWith(text: newValue.text.toUpperCase());
}
