import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../data/mail_api.dart';
import '../../domain/mail_logic.dart';
import '../../domain/mail_models.dart';
import '../mail_scope.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Soạn thư: Gửi từ (chọn hộp thư), Đến/Cc/Bcc, chủ đề, nội dung, đính kèm từ máy, chữ ký của hộp thư, nháp tự lưu 30 giây.
class MailComposeScreen extends StatefulWidget {
  final List<MailAccount> accounts;
  final String initialAccountId;
  final MailSeed seed;
  final MailStatus status;
  final MailApi? api;
  final List<MailUpload> initialAttachments;
  final String initialBody;

  const MailComposeScreen({
    super.key,
    required this.accounts,
    required this.initialAccountId,
    this.seed = const MailSeed(),
    required this.status,
    this.api,
    this.initialAttachments = const [],
    this.initialBody = '',
  });

  @override
  State<MailComposeScreen> createState() => _MailComposeScreenState();
}

class _MailComposeScreenState extends State<MailComposeScreen> {
  MailApi get _api => widget.api ?? MailScope.instance.api;
  late String _accountId = widget.initialAccountId;
  late final TextEditingController _to = TextEditingController(text: widget.seed.to.join(', '));
  late final TextEditingController _cc = TextEditingController(text: widget.seed.cc.join(', '));
  final TextEditingController _bcc = TextEditingController();
  late final TextEditingController _subject = TextEditingController(text: widget.seed.subject);
  late final TextEditingController _body = TextEditingController(text: widget.initialBody);
  late final List<MailUpload> _files = [...widget.initialAttachments];
  bool _showCc = false;
  bool _sending = false;
  bool _dirty = false;
  Map<String, Object?>? _draft;
  Timer? _timer;
  Timer? _suggestTimer;
  List<MailSuggestion> _suggestions = [];

  /// Lưu nháp 30 giây/lần bằng hẹn giờ một lần tự nối tiếp (không dùng Timer.periodic trần).
  void _armDraftTimer() {
    _timer = Timer(const Duration(seconds: 30), () {
      _saveDraft(quiet: true);
      if (mounted) _armDraftTimer();
    });
  }

  @override
  void initState() {
    super.initState();
    _showCc = widget.seed.cc.isNotEmpty;
    _armDraftTimer();
    for (final c in [_to, _cc, _bcc, _subject, _body]) {
      c.addListener(() => _dirty = true);
    }
    _to.addListener(_onToChanged);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _suggestTimer?.cancel();
    for (final c in [_to, _cc, _bcc, _subject, _body]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Gợi ý người nhận cho địa chỉ đang gõ (sau dấu phẩy cuối): danh bạ cá nhân, nhóm, nhân sự, CRM, người đã liên hệ; mỗi gợi ý ghi nguồn.
  void _onToChanged() {
    _suggestTimer?.cancel();
    final token = _to.text.split(RegExp(r'[,;]')).last.trim();
    if (token.isEmpty || token.contains('@') && token.contains('.')) {
      if (_suggestions.isNotEmpty) setState(() => _suggestions = []);
      return;
    }
    _suggestTimer = Timer(const Duration(milliseconds: 250), () async {
      try {
        final list = await _api.suggest(token, account: _accountId);
        if (mounted) setState(() => _suggestions = list.take(5).toList());
      } catch (_) {
        if (mounted) setState(() => _suggestions = []);
      }
    });
  }

  void _pickSuggestion(MailSuggestion s) {
    final parts = _to.text.split(RegExp(r'[,;]')).map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    if (parts.isNotEmpty) parts.removeLast();
    parts.add(s.address);
    _to.text = '${parts.join(', ')}, ';
    _to.selection = TextSelection.collapsed(offset: _to.text.length);
    setState(() => _suggestions = []);
  }

  String _sourceLabel(String source) => 'mail.suggest.$source'.tr();

  MailAccount get _account => widget.accounts.firstWhere((a) => a.id == _accountId, orElse: () => widget.accounts.first);

  bool get _hasContent => _to.text.trim().isNotEmpty || _subject.text.trim().isNotEmpty || _body.text.trim().isNotEmpty || _files.isNotEmpty;

  Map<String, Object?> _payload() {
    final signature = _account.signature.trim();
    final html = '${textToHtml(_body.text)}${signature.isEmpty ? '' : '<div>-- </div>$signature'}${widget.seed.quotedHtml}';
    return {
      'accountId': _accountId,
      'to': splitMailAddresses(_to.text),
      'cc': splitMailAddresses(_cc.text),
      'bcc': splitMailAddresses(_bcc.text),
      'subject': _subject.text.trim(),
      'html': html,
      if (widget.seed.replyTo != null) 'replyTo': widget.seed.replyTo,
      if (widget.seed.forwardOf != null) 'forwardOf': widget.seed.forwardOf,
      if (_draft != null) 'replaceDraft': _draft,
    };
  }

  Future<void> _saveDraft({bool quiet = false}) async {
    if (!_dirty || !_hasContent || _sending) return;
    try {
      await _api.saveDraft(_payload(), _files);
      _dirty = false;
      if (!quiet && mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('mail.draft_saved'.tr())));
    } on MailApiException catch (e) {
      if (!quiet && mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _pick() async {
    final List<PlatformFile> picked;
    try {
      picked = await FilePicker.pickFiles();
    } catch (_) {
      return;
    }
    final next = [..._files];
    for (final file in picked) {
      final bytes = await file.readAsBytes();
      next.add(MailUpload(file.name, bytes));
    }
    final total = next.fold<int>(0, (s, f) => s + f.bytes.length);
    if (next.length > 10 || total > widget.status.maxAttachmentMb * 1024 * 1024) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('mail.attach_limit'.tr(args: {'mb': widget.status.maxAttachmentMb}))));
      return;
    }
    if (!mounted) return;
    setState(() {
      _files
        ..clear()
        ..addAll(next);
      _dirty = true;
    });
  }

  Future<void> _send() async {
    final all = [...splitMailAddresses(_to.text), ...splitMailAddresses(_cc.text), ...splitMailAddresses(_bcc.text)];
    String? problem;
    if (all.isEmpty) {
      problem = 'mail.compose.need_recipient'.tr();
    } else if (all.any((a) => !isMailAddress(a))) {
      problem = 'mail.compose.bad_address'.tr(args: {'a': all.firstWhere((a) => !isMailAddress(a))});
    } else if (all.length > widget.status.maxRecipients) {
      problem = 'mail.compose.too_many'.tr(args: {'n': widget.status.maxRecipients});
    }
    if (problem != null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(problem)));
      return;
    }
    // Hoàn tác gửi: đóng màn soạn, giữ thư 6 giây ở thanh thông báo; hết giờ mà không bấm Hoàn tác thì mới gửi thật (bấm Hoàn tác = chuyển vào Thư nháp).
    final api = _api;
    final payload = _payload();
    final files = [..._files];
    final messenger = ScaffoldMessenger.of(context);
    final sentText = 'mail.sent'.tr();
    final undoneText = 'mail.undo_done'.tr();
    var undone = false;
    _dirty = false;
    Navigator.pop(context, true);
    Timer? timer;
    timer = Timer(const Duration(seconds: 6), () async {
      if (undone) return;
      try {
        await api.send(payload, files);
        messenger.showSnackBar(SnackBar(content: Text(sentText)));
      } on MailApiException catch (e) {
        messenger.showSnackBar(SnackBar(content: Text(e.message)));
      }
    });
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 6),
        content: Text('mail.sending'.tr()),
        action: SnackBarAction(
          label: 'mail.undo'.tr(),
          onPressed: () async {
            undone = true;
            timer?.cancel();
            try {
              await api.saveDraft(payload, files);
              messenger.showSnackBar(SnackBar(content: Text(undoneText)));
            } on MailApiException catch (e) {
              messenger.showSnackBar(SnackBar(content: Text(e.message)));
            }
          },
        ),
      ),
    );
  }

  Future<bool> _confirmLeave() async {
    if (!_dirty || !_hasContent) return true;
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('mail.compose.leave_title'.tr()),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, 'cancel'), child: Text('mail.cancel'.tr())),
          TextButton(onPressed: () => Navigator.pop(ctx, 'discard'), child: Text('mail.compose.discard'.tr())),
          FilledButton(onPressed: () => Navigator.pop(ctx, 'save'), child: Text('mail.compose.save_draft'.tr())),
        ],
      ),
    );
    if (choice == 'save') await _saveDraft();
    return choice == 'save' || choice == 'discard';
  }

  Widget _field(String label, TextEditingController c, {TextInputType? type, Widget? suffix}) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12),
    child: TextField(controller: c, keyboardType: type ?? TextInputType.emailAddress, autocorrect: false, decoration: InputDecoration(labelText: label, border: InputBorder.none, suffixIcon: suffix)),
  );

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final navigator = Navigator.of(context);
        if (await _confirmLeave()) navigator.pop();
      },
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          title: Text('mail.compose.title'.tr(), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
          backgroundColor: Colors.white,
          foregroundColor: WebPalette.neutral900,
          elevation: 0.5,
          actions: [
            IconButton(tooltip: 'mail.compose.attach'.tr(), icon: const Icon(LucideIcons.paperclip), onPressed: _pick),
            IconButton(tooltip: 'mail.compose.send'.tr(), icon: _sending ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(LucideIcons.send, color: WebPalette.info500), onPressed: _sending ? null : _send),
          ],
        ),
        body: ListView(
          children: [
            if (widget.accounts.length > 1)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                child: DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: _accountId,
                  decoration: InputDecoration(labelText: 'mail.compose.from'.tr(), border: InputBorder.none),
                  items: [for (final a in widget.accounts) DropdownMenuItem(value: a.id, child: Text(a.email, overflow: TextOverflow.ellipsis))],
                  onChanged: (v) => setState(() {
                    _accountId = v ?? _accountId;
                    _dirty = true;
                  }),
                ),
              ),
            _field('mail.to'.tr(), _to, suffix: _showCc ? null : TextButton(onPressed: () => setState(() => _showCc = true), child: const Text('Cc/Bcc'))),
            if (_suggestions.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Wrap(
                  spacing: 6,
                  children: [
                    for (final s in _suggestions)
                      ActionChip(
                        key: Key('suggest-${s.address}'),
                        label: Text('${s.name.isEmpty ? s.address : s.name} · ${_sourceLabel(s.source)}', overflow: TextOverflow.ellipsis),
                        onPressed: () => _pickSuggestion(s),
                      ),
                  ],
                ),
              ),
            if (_showCc) ...[_field('Cc', _cc), _field('Bcc', _bcc)],
            _field('mail.compose.subject'.tr(), _subject, type: TextInputType.text),
            const Divider(height: 1),
            if (_files.isNotEmpty)
              Padding(
                padding: const EdgeInsets.all(12),
                child: Wrap(
                  spacing: 8,
                  children: [
                    for (var i = 0; i < _files.length; i++)
                      InputChip(
                        label: Text('${_files[i].filename} · ${sizeLabel(_files[i].bytes.length)}', overflow: TextOverflow.ellipsis),
                        onDeleted: () => setState(() => _files.removeAt(i)),
                      ),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: TextField(controller: _body, minLines: 10, maxLines: null, keyboardType: TextInputType.multiline, decoration: InputDecoration(hintText: 'mail.compose.body'.tr(), border: InputBorder.none)),
            ),
            if (_account.signature.trim().isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), child: Text('mail.compose.signature_note'.tr(), style: const TextStyle(fontSize: 12, color: WebPalette.neutral500))),
            if (widget.seed.quotedHtml.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), child: Text('mail.compose.quoted_note'.tr(), style: const TextStyle(fontSize: 12, color: WebPalette.neutral500))),
          ],
        ),
      ),
    );
  }
}
