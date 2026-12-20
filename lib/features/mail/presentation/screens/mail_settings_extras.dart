import 'package:flutter/material.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../data/mail_api.dart';
import '../../domain/mail_logic.dart';
import '../../domain/mail_models.dart';
import '../mail_scope.dart';
import 'mail_settings_screen.dart' show htmlToText;
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Chữ ký nhiều mẫu của một hộp thư (cùng API với web): thêm, sửa, xoá, đặt mặc định cho thư mới và cho thư trả lời.
class MailSignaturesScreen extends StatefulWidget {
  final MailAccount account;
  final MailApi? api;

  const MailSignaturesScreen({super.key, required this.account, this.api});

  @override
  State<MailSignaturesScreen> createState() => _MailSignaturesScreenState();
}

class _MailSignaturesScreenState extends State<MailSignaturesScreen> {
  MailApi get _api => widget.api ?? MailScope.instance.api;
  List<MailSignatureItem> _items = const [];
  String _error = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final list = await _api.signatures(widget.account.id);
      if (mounted) setState(() => _items = list);
    } on MailApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _edit([MailSignatureItem? item]) async {
    final name = TextEditingController(text: item?.name ?? '');
    final body = TextEditingController(text: htmlToText(item?.html ?? ''));
    var defNew = item?.defaultNew ?? _items.isEmpty;
    var defReply = item?.defaultReply ?? _items.isEmpty;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text('mail.settings.signatures'.tr()),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: name, decoration: InputDecoration(labelText: 'mail.signature.name'.tr())),
                TextField(controller: body, minLines: 4, maxLines: 8, decoration: InputDecoration(labelText: 'mail.signature.body'.tr())),
                CheckboxListTile(dense: true, contentPadding: EdgeInsets.zero, value: defNew, title: Text('mail.signature.default_new'.tr()), onChanged: (v) => setD(() => defNew = v ?? false)),
                CheckboxListTile(dense: true, contentPadding: EdgeInsets.zero, value: defReply, title: Text('mail.signature.default_reply'.tr()), onChanged: (v) => setD(() => defReply = v ?? false)),
              ],
            ),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('mail.cancel'.tr())), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text('mail.save'.tr()))],
        ),
      ),
    );
    final input = {if (item != null) 'id': item.id, 'name': name.text.trim(), 'html': textToHtml(body.text.trim()), 'defaultNew': defNew, 'defaultReply': defReply};
    if (ok != true || (input['name'] as String).isEmpty) return;
    try {
      await _api.saveSignature(widget.account.id, input);
      await _load();
    } on MailApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('${'mail.settings.signatures'.tr()} · ${widget.account.email}', style: const TextStyle(fontSize: 15))),
    floatingActionButton: FloatingActionButton.extended(onPressed: () => _edit(), icon: const Icon(LucideIcons.plus), label: Text('mail.signature.add'.tr())),
    body: _error.isNotEmpty
        ? Center(child: Text(_error))
        : ListView(
            children: [
              for (final s in _items)
                ListTile(
                  title: Text(s.name),
                  subtitle: Text([if (s.defaultNew) 'mail.signature.default_new'.tr(), if (s.defaultReply) 'mail.signature.default_reply'.tr()].join(' · ')),
                  onTap: () => _edit(s),
                  trailing: IconButton(
                    tooltip: 'mail.delete_item'.tr(),
                    icon: const Icon(LucideIcons.trash2),
                    onPressed: () async {
                      await _api.deleteSignature(s.id);
                      await _load();
                    },
                  ),
                ),
            ],
          ),
  );
}

/// Luật tự động đơn giản (cùng API với web): điều kiện người gửi/chủ đề → đánh dấu đã đọc, gắn cờ, chuyển Thư rác/Thùng rác. Chạy trên thư hiện có được.
class MailRulesScreen extends StatefulWidget {
  final MailAccount account;
  final MailApi? api;

  const MailRulesScreen({super.key, required this.account, this.api});

  @override
  State<MailRulesScreen> createState() => _MailRulesScreenState();
}

class _MailRulesScreenState extends State<MailRulesScreen> {
  MailApi get _api => widget.api ?? MailScope.instance.api;
  List<MailRuleItem> _items = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final list = await _api.rules(widget.account.id);
      if (mounted) setState(() => _items = list);
    } on MailApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  String _describe(MailRuleItem r) {
    final c = r.conditions;
    final a = r.actions;
    return [if (c['from'] != null) 'Từ ${c['from']}', if (c['subject'] != null) 'Chủ đề "${c['subject']}"'].join(', ') +
        ' → ' +
        [if (a['markRead'] == true) 'đã đọc', if (a['flag'] == true) 'cờ', if (a['moveTo'] == 'junk') 'Thư rác', if (a['delete'] == true) 'Thùng rác', if (a['category'] != null) 'danh mục ${a['category']}'].join(', ');
  }

  Future<void> _add() async {
    final name = TextEditingController();
    final from = TextEditingController();
    final subject = TextEditingController();
    var markRead = false;
    var flag = false;
    var junk = false;
    var trash = false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text('mail.rule.add'.tr()),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: name, decoration: InputDecoration(labelText: 'mail.rule.name'.tr())),
                TextField(controller: from, decoration: InputDecoration(labelText: 'mail.rule.from'.tr())),
                TextField(controller: subject, decoration: InputDecoration(labelText: 'mail.rule.subject'.tr())),
                CheckboxListTile(dense: true, contentPadding: EdgeInsets.zero, value: markRead, title: Text('mail.rule.mark_read'.tr()), onChanged: (v) => setD(() => markRead = v ?? false)),
                CheckboxListTile(dense: true, contentPadding: EdgeInsets.zero, value: flag, title: Text('mail.rule.flag'.tr()), onChanged: (v) => setD(() => flag = v ?? false)),
                CheckboxListTile(dense: true, contentPadding: EdgeInsets.zero, value: junk, title: Text('mail.rule.junk'.tr()), onChanged: (v) => setD(() { junk = v ?? false; if (junk) trash = false; })),
                CheckboxListTile(dense: true, contentPadding: EdgeInsets.zero, value: trash, title: Text('mail.rule.trash'.tr()), onChanged: (v) => setD(() { trash = v ?? false; if (trash) junk = false; })),
              ],
            ),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('mail.cancel'.tr())), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text('mail.save'.tr()))],
        ),
      ),
    );
    final input = <String, Object?>{
      'name': name.text.trim().isEmpty ? 'Luật mới' : name.text.trim(),
      'conditions': {if (from.text.trim().isNotEmpty) 'from': from.text.trim(), if (subject.text.trim().isNotEmpty) 'subject': subject.text.trim()},
      'actions': {if (markRead) 'markRead': true, if (flag) 'flag': true, if (junk) 'moveTo': 'junk', if (trash) 'delete': true},
    };
    if (ok != true) return;
    try {
      await _api.saveRule(widget.account.id, input);
      await _load();
    } on MailApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('${'mail.settings.rules'.tr()} · ${widget.account.email}', style: const TextStyle(fontSize: 15))),
    floatingActionButton: FloatingActionButton.extended(onPressed: _add, icon: const Icon(LucideIcons.plus), label: Text('mail.rule.add'.tr())),
    body: ListView(
      children: [
        Padding(padding: const EdgeInsets.all(12), child: Text('mail.rule.note'.tr(), style: const TextStyle(fontSize: 12, color: WebPalette.neutral500))),
        for (final r in _items)
          ListTile(
            title: Text(r.name),
            subtitle: Text(_describe(r)),
            trailing: IconButton(
              icon: const Icon(LucideIcons.trash2),
              tooltip: 'mail.delete_item'.tr(),
              onPressed: () async {
                await _api.deleteRule(r.id);
                await _load();
              },
            ),
          ),
        if (_items.isNotEmpty)
          ListTile(
            leading: const Icon(LucideIcons.play),
            title: Text('mail.rule.run'.tr()),
            onTap: () async {
              try {
                final r = await _api.runRules(widget.account.id, 'INBOX');
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('mail.rule.run_done'.tr(args: {'checked': r.checked, 'matched': r.matched}))));
              } on MailApiException catch (e) {
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
              }
            },
          ),
      ],
    ),
  );
}

/// Trả lời tự động khi vắng mặt (phía ERP, cùng API với web). Ghi rõ giới hạn: chỉ gửi khi ERP quét thư mới.
class MailVacationScreen extends StatefulWidget {
  final MailAccount account;
  final MailApi? api;

  const MailVacationScreen({super.key, required this.account, this.api});

  @override
  State<MailVacationScreen> createState() => _MailVacationScreenState();
}

class _MailVacationScreenState extends State<MailVacationScreen> {
  MailApi get _api => widget.api ?? MailScope.instance.api;
  bool _enabled = false;
  final TextEditingController _subject = TextEditingController();
  final TextEditingController _body = TextEditingController();
  DateTime? _until;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _api.vacation(widget.account.id).then((v) {
      if (!mounted) return;
      setState(() {
        _enabled = v.enabled;
        _subject.text = v.subject;
        _body.text = v.body;
        _until = v.until == null ? null : DateTime.tryParse(v.until!)?.toLocal();
        _loaded = true;
      });
    }).catchError((Object e) {
      if (mounted) setState(() => _loaded = true);
    });
  }

  @override
  void dispose() {
    _subject.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    try {
      await _api.saveVacation(widget.account.id, {
        'enabled': _enabled,
        'subject': _subject.text.trim(),
        'body': _body.text,
        'from': null,
        'until': _until == null ? null : DateTime(_until!.year, _until!.month, _until!.day, 23, 59, 59).toUtc().toIso8601String(),
      });
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('mail.save'.tr())));
    } on MailApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('${'mail.settings.vacation'.tr()} · ${widget.account.email}', style: const TextStyle(fontSize: 15))),
    body: !_loaded
        ? const Center(child: CircularProgressIndicator())
        : ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: WebPalette.primary50, borderRadius: BorderRadius.circular(6)), child: Text('mail.vacation.note'.tr(), style: const TextStyle(fontSize: 12, color: WebPalette.warning800X92400e))),
              SwitchListTile(value: _enabled, title: Text('mail.vacation.enable'.tr()), onChanged: (v) => setState(() => _enabled = v)),
              TextField(controller: _subject, decoration: InputDecoration(labelText: 'mail.vacation.subject'.tr(), border: const OutlineInputBorder())),
              const SizedBox(height: 12),
              TextField(controller: _body, minLines: 5, maxLines: 10, decoration: InputDecoration(labelText: 'mail.vacation.body'.tr(), border: const OutlineInputBorder())),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: () async {
                  final d = await showDatePicker(context: context, initialDate: _until ?? DateTime.now(), firstDate: DateTime.now(), lastDate: DateTime.now().add(const Duration(days: 365)));
                  if (d != null) setState(() => _until = d);
                },
                child: Text(_until == null ? 'mail.vacation.until'.tr() : '${'mail.vacation.until'.tr()}: ${_until!.day}/${_until!.month}/${_until!.year}'),
              ),
              const SizedBox(height: 16),
              FilledButton(onPressed: _save, child: Text('mail.save'.tr())),
            ],
          ),
  );
}
