import 'package:flutter/material.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../data/mail_api.dart';
import '../../domain/mail_logic.dart';
import '../../domain/mail_models.dart';
import '../mail_scope.dart';
import 'mail_connect_view.dart';
import 'mail_settings_extras.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Cài đặt Mail cá nhân: từng hộp thư (tên hiển thị, chữ ký, mặc định, thông báo, đổi mật khẩu, ngắt kết nối) và thêm hộp thư.
/// Cấu hình máy chủ chung của công ty chỉ có trên web.
class MailSettingsScreen extends StatefulWidget {
  final MailStatus status;
  final MailApi? api;

  const MailSettingsScreen({super.key, required this.status, this.api});

  @override
  State<MailSettingsScreen> createState() => _MailSettingsScreenState();
}

class _MailSettingsScreenState extends State<MailSettingsScreen> {
  MailApi get _api => widget.api ?? MailScope.instance.api;
  late MailStatus _status = widget.status;
  bool _notifyAll = true;
  final Map<String, String> _modes = {};

  @override
  void initState() {
    super.initState();
    _loadNotify();
  }

  Future<void> _loadNotify() async {
    try {
      final on = await _api.notificationsEnabled();
      final modes = <String, String>{};
      for (final a in _status.accounts) {
        modes[a.id] = await _api.notifyMode(a.id);
      }
      if (mounted) {
        setState(() {
          _notifyAll = on;
          _modes
            ..clear()
            ..addAll(modes);
        });
      }
    } catch (_) {
      // Chưa tải được thì giữ mặc định (bật, mọi thư); người dùng vẫn đổi được.
    }
  }

  Future<void> _refresh() async {
    final status = await _api.status();
    if (mounted) setState(() => _status = status);
  }

  Future<void> _connect({MailAccount? existing}) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => Scaffold(
          appBar: AppBar(title: Text(existing == null ? 'mail.connect.title'.tr() : 'mail.settings.change_password'.tr())),
          body: MailConnectView(status: _status, existing: existing, onDone: (_) => Navigator.pop(ctx)),
        ),
      ),
    );
    await _refresh();
  }

  Future<void> _editSignature(MailAccount a) async {
    final controller = TextEditingController(text: htmlToText(a.signature));
    final saved = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('mail.settings.signature'.tr()),
        content: TextField(controller: controller, minLines: 4, maxLines: 8, decoration: InputDecoration(hintText: 'mail.settings.signature_hint'.tr(), border: const OutlineInputBorder())),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text('mail.cancel'.tr())), FilledButton(onPressed: () => Navigator.pop(ctx, controller.text), child: Text('mail.save'.tr()))],
      ),
    );
    if (saved == null) return;
    await _api.saveProfile(a.id, {'signature': textToHtml(saved.trim())});
    await _refresh();
  }

  Future<void> _disconnect(MailAccount a) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('mail.settings.disconnect_title'.tr(args: {'email': a.email})),
        content: Text('mail.settings.disconnect_body'.tr()),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('mail.cancel'.tr())), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text('mail.settings.disconnect'.tr()))],
      ),
    );
    if (ok != true) return;
    await _api.disconnect(a.id);
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final canAdd = _status.accounts.length < _status.maxAccounts;
    return Scaffold(
      appBar: AppBar(title: Text('mail.settings'.tr(), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600))),
      body: ListView(
        children: [
          SwitchListTile(
            key: const Key('mail-notify-all'),
            title: Text('mail.settings.notify_all'.tr()),
            value: _notifyAll,
            onChanged: (v) async {
              setState(() => _notifyAll = v);
              try {
                await _api.setNotificationsEnabled(v);
              } catch (_) {
                if (mounted) setState(() => _notifyAll = !v);
              }
            },
          ),
          for (final a in _status.accounts) ...[
            ListTile(title: Text(a.email, style: const TextStyle(fontWeight: FontWeight.w700)), subtitle: Text(a.authFailed ? 'mail.auth_failed_short'.tr() : (a.isDefault ? 'mail.settings.default'.tr() : '')), leading: CircleAvatar(radius: 8, backgroundColor: Color(int.tryParse('FF${a.color.replaceFirst('#', '')}', radix: 16) ?? 0xFF2563EB))),
            SwitchListTile(
              dense: true,
              title: Text('mail.settings.notify'.tr()),
              value: a.notify && _notifyAll,
              onChanged: !_notifyAll
                  ? null
                  : (v) async {
                      await _api.saveProfile(a.id, {'notify': v});
                      await _refresh();
                    },
            ),
            if (a.notify && _notifyAll)
              SwitchListTile(
                key: Key('mail-notify-important-${a.id}'),
                dense: true,
                title: Text('mail.settings.notify_important'.tr()),
                value: _modes[a.id] == 'important',
                onChanged: (v) async {
                  setState(() => _modes[a.id] = v ? 'important' : 'all');
                  await _api.setNotifyMode(a.id, v ? 'important' : 'all');
                },
              ),
            ListTile(dense: true, title: Text('mail.settings.signatures'.tr()), trailing: const Icon(LucideIcons.chevronRight), onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => MailSignaturesScreen(account: a, api: widget.api)))),
            ListTile(dense: true, title: Text('mail.settings.rules'.tr()), trailing: const Icon(LucideIcons.chevronRight), onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => MailRulesScreen(account: a, api: widget.api)))),
            ListTile(dense: true, title: Text('mail.settings.vacation'.tr()), trailing: const Icon(LucideIcons.chevronRight), onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => MailVacationScreen(account: a, api: widget.api)))),
            ListTile(dense: true, title: Text('mail.settings.signature'.tr()), subtitle: Text(htmlToText(a.signature).isEmpty ? '—' : htmlToText(a.signature), maxLines: 2, overflow: TextOverflow.ellipsis), trailing: const Icon(LucideIcons.pencil, size: 18), onTap: () => _editSignature(a)),
            if (!a.isDefault)
              ListTile(
                dense: true,
                title: Text('mail.settings.make_default'.tr()),
                onTap: () async {
                  await _api.saveProfile(a.id, {'isDefault': true});
                  await _refresh();
                },
              ),
            ListTile(dense: true, title: Text('mail.settings.change_password'.tr()), onTap: () => _connect(existing: a)),
            ListTile(dense: true, title: Text('mail.settings.disconnect'.tr(), style: const TextStyle(color: WebPalette.danger600Xb91c1c)), onTap: () => _disconnect(a)),
            const Divider(),
          ],
          ListTile(leading: const Icon(LucideIcons.plus), title: Text('mail.settings.add'.tr()), enabled: canAdd, subtitle: canAdd ? null : Text('mail.settings.max_accounts'.tr(args: {'n': _status.maxAccounts})), onTap: canAdd ? () => _connect() : null),
          Padding(padding: const EdgeInsets.all(16), child: Text('mail.settings.web_only'.tr(), style: const TextStyle(fontSize: 12, color: WebPalette.neutral500))),
        ],
      ),
    );
  }
}

/// Chữ ký HTML → văn bản (để sửa trên điện thoại): bỏ thẻ, đổi <br>/</p> thành xuống dòng.
String htmlToText(String html) => html
    .replaceAll(RegExp(r'<br\s*/?>|</p>|</div>', caseSensitive: false), '\n')
    .replaceAll(RegExp(r'<[^>]+>'), '')
    .replaceAll('&nbsp;', ' ')
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&amp;', '&')
    .trim();
