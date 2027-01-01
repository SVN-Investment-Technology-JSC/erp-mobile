import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../../core/theme/text_scale.dart';
import '../../../../shared/widgets/in_app_file_viewer_screen.dart';
import '../../data/mail_api.dart';
import '../../domain/mail_logic.dart';
import '../../domain/mail_models.dart';
import '../mail_scope.dart';
import '../widgets/mail_web_view.dart';
import 'mail_compose_screen.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Đọc thư: tiêu đề, người gửi/nhận, tệp đính kèm (chạm để tải và mở/chia sẻ), nội dung HTML đã làm sạch hiển thị đúng định dạng gốc.
/// Ảnh từ bên ngoài bị chặn mặc định (nút "Hiện ảnh").
class MailReaderScreen extends StatefulWidget {
  final MailListItem item;
  final MailAccount account;
  final List<MailAccount> accounts;
  final MailStatus status;
  final MailApi? api;

  const MailReaderScreen({super.key, required this.item, required this.account, required this.accounts, required this.status, this.api});

  @override
  State<MailReaderScreen> createState() => _MailReaderScreenState();
}

class _MailReaderScreenState extends State<MailReaderScreen> {
  MailApi get _api => widget.api ?? MailScope.instance.api;
  MailMessage? _message;
  String _error = '';
  bool _images = false;
  bool _downloading = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool images = false}) async {
    try {
      final m = await _api.read(widget.account.id, widget.item.folder, widget.item.uid, images: images);
      if (!mounted) return;
      setState(() {
        _message = m;
        _images = images;
        _error = '';
      });
    } on MailApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'mail.error.generic'.tr());
    }
  }

  Future<void> _link(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null || !{'http', 'https', 'mailto', 'tel'}.contains(uri.scheme)) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  /// Xem trước tệp ngay trong app (ảnh, PDF, Word, Excel...) bằng trình xem tệp sẵn có; loại khác thì chia sẻ.
  Future<void> _preview(MailAttachment file) async {
    final m = _message;
    if (m == null || _downloading) return;
    if (!RegExp(r'\.(pdf|png|jpe?g|gif|webp|txt|csv|docx?|xlsx?)$', caseSensitive: false).hasMatch(file.filename)) return _download(file);
    setState(() => _downloading = true);
    try {
      final bytes = await _api.attachment(widget.account.id, m.folder, m.uid, file.part);
      if (!mounted) return;
      await Navigator.push(context, MaterialPageRoute(builder: (_) => InAppFileViewerScreen(fileName: file.filename, initialBytes: bytes, contentType: file.contentType)));
    } on MailApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  Future<void> _download(MailAttachment file) async {
    final m = _message;
    if (m == null || _downloading) return;
    setState(() => _downloading = true);
    try {
      final bytes = await _api.attachment(widget.account.id, m.folder, m.uid, file.part);
      final dir = await getTemporaryDirectory();
      final safe = file.filename.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
      final path = File('${dir.path}/$safe');
      await path.writeAsBytes(bytes, flush: true);
      await SharePlus.instance.share(ShareParams(files: [XFile(path.path)]));
    } on MailApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  Future<void> _compose(MailSeed seed) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => MailComposeScreen(accounts: widget.accounts, initialAccountId: widget.account.id, seed: seed, status: widget.status, api: widget.api)));
  }

  @override
  Widget build(BuildContext context) {
    final m = _message;
    final now = DateTime.now();
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: Text(widget.item.subject.isEmpty ? 'mail.no_subject'.tr() : widget.item.subject, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
        backgroundColor: Colors.white,
        foregroundColor: WebPalette.neutral900,
        elevation: 0.5,
      ),
      body: _error.isNotEmpty
          ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_error, textAlign: TextAlign.center, style: const TextStyle(color: WebPalette.danger600Xb91c1c))))
          : m == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              children: [
                Text(m.subject.isEmpty ? 'mail.no_subject'.tr() : m.subject, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CircleAvatar(radius: 18, backgroundColor: _hex(widget.account.color), child: Text((m.from?.display ?? '?').characters.first.toUpperCase(), style: const TextStyle(color: Colors.white))),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${m.from?.display ?? ''} <${m.from?.address ?? ''}>', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                          Text('${'mail.to'.tr()}: ${m.to.map((a) => a.display).join(', ')}', style: const TextStyle(fontSize: 12, color: WebPalette.neutral600)),
                          if (m.cc.isNotEmpty) Text('Cc: ${m.cc.map((a) => a.display).join(', ')}', style: const TextStyle(fontSize: 12, color: WebPalette.neutral600)),
                        ],
                      ),
                    ),
                    Text(listDate(m.date, now), style: const TextStyle(fontSize: 12, color: WebPalette.neutral500)),
                  ],
                ),
                if (m.files.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      for (final f in m.files)
                        ActionChip(
                          avatar: const Icon(LucideIcons.paperclip, size: 16),
                          label: Text('${f.filename} · ${sizeLabel(f.size)}', overflow: TextOverflow.ellipsis),
                          onPressed: () => _preview(f),
                          tooltip: 'mail.preview_hint'.tr(),
                        ),
                    ],
                  ),
                ],
                if (m.blockedImages > 0 && !_images)
                  Container(
                    margin: const EdgeInsets.only(top: 10),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(color: WebPalette.primary50, borderRadius: BorderRadius.circular(6)),
                    child: Row(
                      children: [
                        Expanded(child: Text('mail.images_blocked'.tr(args: {'n': m.blockedImages}), style: const TextStyle(fontSize: 12, color: WebPalette.warning800X92400e))),
                        TextButton(onPressed: () => _load(images: true), child: Text('mail.show_images'.tr())),
                      ],
                    ),
                  ),
                const Divider(height: 24),
                if (m.html.isNotEmpty) MailBodyView(html: m.html, allowRemoteImages: _images, onLink: _link) else SelectableText(m.text, style: const TextStyle(fontSize: 14, height: 1.45)),
                SizedBox(height: scaledExtent(context, 24)),
              ],
            ),
      bottomNavigationBar: m == null
          ? null
          : SafeArea(
              child: Wrap(
                alignment: WrapAlignment.spaceAround,
                children: [
                  TextButton.icon(onPressed: () => _compose(replySeed(m, widget.account.email)), icon: const Icon(LucideIcons.reply), label: Text('mail.reply'.tr())),
                  TextButton.icon(onPressed: () => _compose(replySeed(m, widget.account.email, all: true)), icon: const Icon(LucideIcons.replyAll), label: Text('mail.reply_all'.tr())),
                  TextButton.icon(onPressed: () => _compose(forwardSeed(m)), icon: const Icon(LucideIcons.forward), label: Text('mail.forward'.tr())),
                ],
              ),
            ),
    );
  }
}

Color _hex(String value) {
  final text = value.replaceFirst('#', '');
  final parsed = int.tryParse(text.length == 6 ? 'FF$text' : text, radix: 16);
  return Color(parsed ?? 0xFF2563EB);
}
