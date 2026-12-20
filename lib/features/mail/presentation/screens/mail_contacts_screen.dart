import 'package:flutter/material.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../data/mail_api.dart';
import '../../domain/mail_models.dart';
import '../mail_scope.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Danh bạ cá nhân ("Người"): danh sách có tìm kiếm, thẻ liên hệ (nhiều email, điện thoại, công ty, chức vụ, ghi chú), soạn thư tới liên hệ.
/// Chọn "Soạn thư" trả về địa chỉ qua `Navigator.pop`.
class MailContactsScreen extends StatefulWidget {
  final MailApi? api;

  const MailContactsScreen({super.key, this.api});

  @override
  State<MailContactsScreen> createState() => _MailContactsScreenState();
}

class _MailContactsScreenState extends State<MailContactsScreen> {
  MailApi get _api => widget.api ?? MailScope.instance.api;
  final TextEditingController _q = TextEditingController();
  List<MailContactItem> _items = [];
  bool _loading = true;
  String _error = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final items = await _api.contacts(_q.text.trim());
      if (mounted) setState(() => _items = items);
    } on MailApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<String> _lines(String v) => v.split(RegExp(r'[\n,;]+')).map((e) => e.trim()).where((e) => e.isNotEmpty).toList();

  Future<void> _edit([MailContactItem? c]) async {
    final name = TextEditingController(text: c?.name ?? '');
    final emails = TextEditingController(text: c?.emails.join('\n') ?? '');
    final phones = TextEditingController(text: c?.phones.join('\n') ?? '');
    final company = TextEditingController(text: c?.company ?? '');
    final title = TextEditingController(text: c?.title ?? '');
    final note = TextEditingController(text: c?.note ?? '');
    var error = '';
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.only(left: 16, right: 16, top: 16, bottom: MediaQuery.of(ctx).viewInsets.bottom + 16),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(key: const Key('contact-name'), controller: name, decoration: InputDecoration(labelText: 'mail.contacts.name'.tr())),
                TextField(key: const Key('contact-emails'), controller: emails, minLines: 1, maxLines: 3, keyboardType: TextInputType.emailAddress, decoration: InputDecoration(labelText: 'mail.contacts.emails'.tr())),
                TextField(controller: phones, minLines: 1, maxLines: 3, keyboardType: TextInputType.phone, decoration: InputDecoration(labelText: 'mail.contacts.phones'.tr())),
                TextField(controller: company, decoration: InputDecoration(labelText: 'mail.contacts.company'.tr())),
                TextField(controller: title, decoration: InputDecoration(labelText: 'mail.contacts.title'.tr())),
                TextField(controller: note, minLines: 1, maxLines: 4, decoration: InputDecoration(labelText: 'mail.contacts.note'.tr())),
                if (error.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(error, style: const TextStyle(color: WebPalette.danger600Xb91c1c, fontSize: 13))),
                const SizedBox(height: 12),
                Row(
                  children: [
                    if (c != null)
                      TextButton(
                        onPressed: () async {
                          await _api.deleteContact(c.id);
                          if (ctx.mounted) Navigator.pop(ctx, true);
                        },
                        child: Text('mail.contacts.delete'.tr(), style: const TextStyle(color: WebPalette.danger600Xb91c1c)),
                      ),
                    const Spacer(),
                    FilledButton(
                      key: const Key('contact-save'),
                      onPressed: () async {
                        final list = _lines(emails.text);
                        if (name.text.trim().isEmpty && list.isEmpty) {
                          setSheet(() => error = 'mail.contacts.need_name'.tr());
                          return;
                        }
                        try {
                          await _api.saveContact({if (c != null) 'id': c.id, 'name': name.text.trim(), 'emails': list, 'phones': _lines(phones.text), 'company': company.text.trim(), 'title': title.text.trim(), 'note': note.text});
                          if (ctx.mounted) Navigator.pop(ctx, true);
                        } on MailApiException catch (e) {
                          setSheet(() => error = e.message);
                        }
                      },
                      child: Text('mail.save'.tr()),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (saved == true) await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('mail.contacts'.tr(), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600))),
      floatingActionButton: FloatingActionButton(key: const Key('contact-add'), onPressed: () => _edit(), child: const Icon(LucideIcons.userPlus)),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(8),
            child: TextField(key: const Key('contact-search'), controller: _q, onChanged: (_) => _load(), decoration: InputDecoration(prefixIcon: const Icon(LucideIcons.search), hintText: 'mail.contacts.search'.tr(), border: const OutlineInputBorder(), isDense: true)),
          ),
          if (_error.isNotEmpty) Padding(padding: const EdgeInsets.all(8), child: Text(_error, style: const TextStyle(color: WebPalette.danger600Xb91c1c))),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _items.isEmpty
                ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('mail.contacts.empty'.tr(), textAlign: TextAlign.center, style: const TextStyle(color: WebPalette.neutral500))))
                : ListView.separated(
                    itemCount: _items.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final c = _items[i];
                      return ListTile(
                        title: Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: Text([if (c.emails.isNotEmpty) c.emails.first, if (c.company.isNotEmpty) c.company].join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis),
                        trailing: c.emails.isEmpty ? null : IconButton(tooltip: 'mail.contacts.compose'.tr(), icon: const Icon(LucideIcons.pencil, size: 20), onPressed: () => Navigator.pop(context, c.emails.first)),
                        onTap: () => _edit(c),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
