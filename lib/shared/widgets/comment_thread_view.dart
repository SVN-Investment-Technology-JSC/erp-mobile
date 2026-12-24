import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../features/auth/presentation/providers/auth_provider.dart';
import '../../features/chat/data/services/chat_draft_store.dart';

import 'user_avatar.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

/// Một tin/bình luận hiển thị trong [CommentThreadView].
class CommentThreadEntry {
  final String id;
  final String authorUserId;
  final String authorName;
  final DateTime createdAt;
  final String body;

  /// Tin của chính người xem (avatar chữ viết tắt tô vàng).
  final bool mine;

  /// Các đoạn nhắc tên trong [body] cần tô nổi, gồm cả ký tự `@` (ví dụ `@Nguyễn Văn A`, `@NguyenVanA`).
  final List<String> mentionTokens;

  /// Nhãn cạnh tên (ví dụ "Đã duyệt" của ý kiến phê duyệt).
  final Widget? badge;

  /// Khung có viền trắng (ý kiến phê duyệt) thay vì nền xám.
  final bool outlined;

  /// Tên các tệp đính kèm.
  final List<String> attachments;

  /// Người xem sửa được tin này (cần [CommentThreadView.onEdit]).
  final bool canEdit;

  /// Tin đã được người viết sửa lại (hiện nhãn "đã sửa").
  final bool edited;

  const CommentThreadEntry({
    required this.id,
    required this.authorUserId,
    required this.authorName,
    required this.createdAt,
    required this.body,
    this.mine = false,
    this.mentionTokens = const [],
    this.badge,
    this.outlined = false,
    this.attachments = const [],
    this.canEdit = false,
    this.edited = false,
  });
}

/// Một người gợi ý khi gõ `@`.
class CommentMentionCandidate {
  final String userId;
  final String name;
  final String? subtitle;

  /// Chuỗi chèn sau `@` (tên đầy đủ hoặc handle, tuỳ API của nơi dùng).
  final String insertText;

  const CommentMentionCandidate({required this.userId, required this.name, this.subtitle, required this.insertText});
}

/// Khối trao đổi dùng chung (chi tiết đơn từ, chi tiết công việc...): tiêu đề kèm số tin, danh sách tin (avatar, tên,
/// giờ, nội dung có tô tên được nhắc, tệp đính kèm), ô nhập có gợi ý `@` và nút gửi; đã khoá thì chỉ xem.
/// Nơi dùng lo phần dữ liệu: tải tin, tìm người để nhắc, gửi tin, đính kèm.
class CommentThreadView extends StatefulWidget {
  final String title;
  final bool loading;
  final List<CommentThreadEntry> entries;
  final String loadingText;
  final String emptyText;
  final String? error;

  /// Không cho trao đổi thêm (đơn đã xử lý...): ẩn ô nhập, hiện [closedNote].
  final bool closed;
  final String? closedNote;
  final String hintText;

  /// Tìm người để nhắc theo chữ sau `@` (có thể rỗng).
  final Future<List<CommentMentionCandidate>> Function(String query) searchMentions;

  /// Gửi tin; trả true khi thành công (ô nhập được xoá).
  final Future<bool> Function(String body, List<String> mentionUserIds) onSend;

  /// Cho gửi khi chưa gõ chữ (ví dụ đã chọn tệp đính kèm).
  final bool canSendEmpty;

  /// Khối đặt ngay trên ô nhập (chọn/tải tài liệu đính kèm...).
  final Widget? composerHeader;

  /// Nút kẹp giấy trong ô nhập; null thì không có nút.
  final VoidCallback? onAttach;
  final String? attachTooltip;

  /// Khoá nháp (vd. `chatDraftScope('comment', id)`): có thì chữ gõ dở được lưu và nạp lại khi mở lại.
  final String? draftKey;

  /// Lưu nội dung đã sửa của một tin của mình; trả true khi thành công. Null thì không có nút sửa.
  final Future<bool> Function(String id, String body)? onEdit;
  final String editTooltip;
  final String editedLabel;
  final String saveLabel;
  final String cancelLabel;

  const CommentThreadView({
    super.key,
    required this.title,
    required this.loading,
    required this.entries,
    required this.loadingText,
    required this.emptyText,
    this.error,
    this.closed = false,
    this.closedNote,
    required this.hintText,
    required this.searchMentions,
    required this.onSend,
    this.canSendEmpty = false,
    this.composerHeader,
    this.onAttach,
    this.attachTooltip,
    this.draftKey,
    this.onEdit,
    this.editTooltip = 'Sửa',
    this.editedLabel = 'đã sửa',
    this.saveLabel = 'Lưu',
    this.cancelLabel = 'Huỷ',
  });

  @override
  State<CommentThreadView> createState() => _CommentThreadViewState();
}

class _CommentThreadViewState extends State<CommentThreadView> with WidgetsBindingObserver {
  final TextEditingController _ctrl = TextEditingController();
  final TextEditingController _editCtrl = TextEditingController();
  String? _editingId;
  bool _editBusy = false;
  final FocusNode _focus = FocusNode();
  bool _sending = false;
  bool _showPicker = false;
  List<CommentMentionCandidate> _candidates = [];
  final List<CommentMentionCandidate> _selected = [];
  int _mentionStart = 0;
  int _searchSeq = 0;

  static const String _sep = '\u0001';
  final ChatDraftStore _drafts = ChatDraftStore.instance;
  Timer? _draftTimer;
  bool _draftsReady = false;

  @override
  void initState() {
    super.initState();
    if (widget.draftKey != null) {
      WidgetsBinding.instance.addObserver(this);
      unawaited(_restoreDraft());
    }
  }

  Future<void> _restoreDraft() async {
    final auth = context.read<AuthProvider>();
    _drafts.bind(userId: auth.userId, tenantId: auth.tenantId);
    await _drafts.ensureLoaded();
    if (!mounted) return;
    _draftsReady = true;
    final d = _drafts.get(widget.draftKey!);
    if (d == null || _ctrl.text.isNotEmpty) return;
    setState(() {
      _ctrl.value = TextEditingValue(text: d.text, selection: TextSelection.collapsed(offset: d.text.length));
      for (final raw in d.mentionIds) {
        final parts = raw.split(_sep);
        if (parts.length == 3) {
          _selected.add(CommentMentionCandidate(userId: parts[0], name: parts[1], insertText: parts[2]));
        }
      }
    });
  }

  void _persistDraftNow() {
    _draftTimer?.cancel();
    _draftTimer = null;
    final key = widget.draftKey;
    if (key == null || !_draftsReady) return;
    final text = _ctrl.text;
    unawaited(
      _drafts.save(
        key,
        text,
        mentionIds: [
          for (final m in _selected)
            if (text.contains('@${m.insertText}')) [m.userId, m.name, m.insertText].join(_sep),
        ],
      ),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _persistDraftNow();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _persistDraftNow();
    _ctrl.dispose();
    _editCtrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _onChanged(String val) {
    if (widget.draftKey != null) {
      _draftTimer?.cancel();
      _draftTimer = Timer(const Duration(milliseconds: 300), _persistDraftNow);
    }
    final pos = _ctrl.selection.baseOffset;
    if (pos > 0 && pos <= val.length) {
      final before = val.substring(0, pos);
      final match = RegExp(r'(^|\s)@([^\s@]{0,30})$').firstMatch(before);
      if (match != null) {
        final query = match.group(2) ?? '';
        final atIndex = before.length - query.length - 1;
        // Không mở lại danh sách nếu @ này thuộc một người đã chọn.
        for (final m in _selected) {
          if (val.startsWith('@${m.insertText} ', atIndex)) {
            _hidePicker();
            return;
          }
        }
        _mentionStart = atIndex;
        _search(query);
        return;
      }
    }
    _hidePicker();
  }

  void _hidePicker() {
    if (!_showPicker) return;
    setState(() {
      _showPicker = false;
      _candidates = [];
    });
  }

  Future<void> _search(String query) async {
    final seq = ++_searchSeq;
    final res = await widget.searchMentions(query);
    if (!mounted || seq != _searchSeq) return;
    setState(() {
      _candidates = res;
      _showPicker = res.isNotEmpty;
    });
  }

  void _insert(CommentMentionCandidate person) {
    final text = _ctrl.text;
    final pos = _ctrl.selection.baseOffset >= 0 ? _ctrl.selection.baseOffset : text.length;
    _ctrl.text = '${text.substring(0, _mentionStart)}@${person.insertText} ${text.substring(pos)}';
    _ctrl.selection = TextSelection.collapsed(offset: _mentionStart + person.insertText.length + 2);
    if (!_selected.any((m) => m.userId == person.userId)) _selected.add(person);
    setState(() {
      _showPicker = false;
      _candidates = [];
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  Future<void> _send() async {
    final body = _ctrl.text.trim();
    if ((body.isEmpty && !widget.canSendEmpty) || _sending) return;
    setState(() => _sending = true);
    final mentions = _selected.where((m) => body.contains('@${m.insertText}')).map((m) => m.userId).toList();
    final ok = await widget.onSend(body, mentions);
    if (!mounted) {
      if (ok && widget.draftKey != null) unawaited(_drafts.remove(widget.draftKey!));
      return;
    }
    if (ok) {
      _draftTimer?.cancel();
      if (widget.draftKey != null) unawaited(_drafts.remove(widget.draftKey!));
    }
    setState(() {
      _sending = false;
      if (ok) {
        _ctrl.clear();
        _selected.clear();
        _showPicker = false;
        _candidates = [];
      }
    });
  }

  void _startEdit(CommentThreadEntry e) {
    setState(() {
      _editingId = e.id;
      _editCtrl.text = e.body;
      _editCtrl.selection = TextSelection.collapsed(offset: e.body.length);
    });
  }

  Future<void> _saveEdit() async {
    final id = _editingId;
    final body = _editCtrl.text.trim();
    if (id == null || body.isEmpty || _editBusy || widget.onEdit == null) return;
    setState(() => _editBusy = true);
    final ok = await widget.onEdit!(id, body);
    if (!mounted) return;
    setState(() {
      _editBusy = false;
      if (ok) _editingId = null;
    });
  }

  Widget _editBox() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const Key('commentEditField'),
            controller: _editCtrl,
            autofocus: true,
            maxLines: 9,
            minLines: 2,
            style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral900, height: 1.35),
            decoration: const InputDecoration(isDense: true, border: InputBorder.none, contentPadding: EdgeInsets.zero),
          ),
          const SizedBox(height: 6),
          Row(mainAxisAlignment: MainAxisAlignment.end, children: [
            TextButton(
              key: const Key('commentEditCancel'),
              onPressed: _editBusy ? null : () => setState(() => _editingId = null),
              child: Text(widget.cancelLabel),
            ),
            const SizedBox(width: 6),
            FilledButton(
              key: const Key('commentEditSave'),
              onPressed: _editBusy ? null : _saveEdit,
              child: _editBusy
                  ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(widget.saveLabel),
            ),
          ]),
        ],
      );

  static String _time(DateTime dt) {
    String two(int n) => n.toString().padLeft(2, '0');
    final d = dt.toLocal();
    return '${two(d.hour)}:${two(d.minute)} ${two(d.day)}-${two(d.month)}';
  }

  Widget _body(CommentThreadEntry e) {
    const plain = TextStyle(fontSize: 12.5, color: WebPalette.neutral900, height: 1.35);
    final tokens = e.mentionTokens.where((t) => t.length > 1).toSet().toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    if (tokens.isEmpty) return Text(e.body, style: plain);
    final pattern = RegExp(tokens.map(RegExp.escape).join('|'));
    final spans = <InlineSpan>[];
    var last = 0;
    for (final m in pattern.allMatches(e.body)) {
      if (m.start > last) spans.add(TextSpan(text: e.body.substring(last, m.start), style: plain));
      spans.add(WidgetSpan(
        alignment: PlaceholderAlignment.middle,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
          margin: const EdgeInsets.symmetric(horizontal: 1),
          decoration: BoxDecoration(color: WebPalette.neutral100Xeff6ff, borderRadius: BorderRadius.circular(4)),
          child: Text(m.group(0)!,
              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: WebPalette.info600X1d4ed8)),
        ),
      ));
      last = m.end;
    }
    if (last < e.body.length) spans.add(TextSpan(text: e.body.substring(last), style: plain));
    return RichText(text: TextSpan(children: spans));
  }

  Widget _entry(CommentThreadEntry e) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          UserAvatar(
            userId: e.authorUserId,
            name: e.authorName,
            size: 28,
            background: e.mine ? WebPalette.primary500 : WebPalette.neutral200,
            foreground: e.mine ? const Color(0xFF1A1A1A) : WebPalette.neutral600,
            fontSize: 10,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 6, children: [
                  Text(e.authorName,
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: WebPalette.neutral900)),
                  if (e.badge != null) e.badge!,
                  Text(_time(e.createdAt), style: const TextStyle(fontSize: 10.5, color: WebPalette.neutral400)),
                  if (e.edited)
                    Text(widget.editedLabel,
                        style: const TextStyle(fontSize: 10.5, fontStyle: FontStyle.italic, color: WebPalette.neutral400)),
                  if (e.canEdit && widget.onEdit != null && _editingId != e.id)
                    InkWell(
                      key: Key('commentEdit-${e.id}'),
                      onTap: () => _startEdit(e),
                      borderRadius: BorderRadius.circular(10),
                      child: Padding(
                        padding: const EdgeInsets.all(2),
                        child: Tooltip(
                          message: widget.editTooltip,
                          child: BrandSlotIcon.lucide(MobileIconSlots.commentEdit, LucideIcons.pencil, size: 14, color: WebPalette.neutral500),
                        ),
                      ),
                    ),
                ]),
                const SizedBox(height: 4),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: e.outlined ? Colors.white : WebPalette.neutral50,
                    borderRadius: BorderRadius.circular(8),
                    border: e.outlined ? Border.all(color: WebPalette.neutral200) : null,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (_editingId == e.id)
                        _editBox()
                      else if (e.body.isNotEmpty)
                        _body(e),
                      for (final name in e.attachments)
                        Padding(
                          padding: EdgeInsets.only(top: e.body.isEmpty ? 0 : 6),
                          child: Row(children: [
                            BrandSlotIcon.lucide(MobileIconSlots.commentAttachment, LucideIcons.paperclip, size: 13, color: WebPalette.neutral500),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(name,
                                  style: const TextStyle(fontSize: 12, color: WebPalette.neutral700),),
                            ),
                          ]),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      );

  Widget _picker() => Container(
        margin: const EdgeInsets.only(bottom: 6),
        constraints: const BoxConstraints(maxHeight: 180),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: WebPalette.neutral200),
          boxShadow: const [BoxShadow(color: Color.fromRGBO(0, 0, 0, 0.06), blurRadius: 8, offset: Offset(0, 2))],
        ),
        child: ListView.builder(
          shrinkWrap: true,
          padding: const EdgeInsets.symmetric(vertical: 4),
          itemCount: _candidates.length,
          itemBuilder: (ctx, i) {
            final p = _candidates[i];
            return InkWell(
              onTap: () => _insert(p),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                child: Row(children: [
                  UserAvatar(userId: p.userId, name: p.name, size: 22, fontSize: 8.5),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(p.name,
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: WebPalette.neutral900)),
                      if ((p.subtitle ?? '').isNotEmpty)
                        Text(p.subtitle!, style: const TextStyle(fontSize: 10, color: WebPalette.neutral500)),
                    ]),
                  ),
                ]),
              ),
            );
          },
        ),
      );

  @override
  Widget build(BuildContext context) {
    final entries = widget.entries;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(children: [
          BrandSlotIcon.lucide(MobileIconSlots.commentThread, LucideIcons.messageCircle, size: 16, color: WebPalette.info500),
          const SizedBox(width: 6),
          Flexible(
            child: Text(widget.title,
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: WebPalette.neutral900)),
          ),
          if (widget.loading) ...[
            const SizedBox(width: 8),
            const SizedBox(
              width: 13,
              height: 13,
              child: CircularProgressIndicator(strokeWidth: 2, color: WebPalette.info500),
            ),
          ],
        ]),
        const SizedBox(height: 10),
        if (widget.loading && entries.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: Center(
              child: Text(widget.loadingText, style: const TextStyle(fontSize: 12, color: WebPalette.neutral500)),
            ),
          )
        else if (entries.isEmpty)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(color: WebPalette.neutral50, borderRadius: BorderRadius.circular(8)),
            child: Text(
              widget.emptyText,
              textAlign: widget.closed ? TextAlign.center : TextAlign.start,
              style: const TextStyle(fontSize: 12, color: WebPalette.neutral500),
            ),
          )
        else
          for (var i = 0; i < entries.length; i++) ...[
            if (i > 0) const SizedBox(height: 10),
            _entry(entries[i]),
          ],
        if (widget.error != null) ...[
          const SizedBox(height: 6),
          Text(widget.error!,
              style: const TextStyle(fontSize: 11.5, color: WebPalette.danger500, fontWeight: FontWeight.w500)),
        ],
        const SizedBox(height: 10),
        if (widget.closed)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(color: WebPalette.neutral50, borderRadius: BorderRadius.circular(8)),
            child: Text(
              widget.closedNote ?? '',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, color: WebPalette.neutral500),
            ),
          )
        else ...[
          if (widget.composerHeader != null) ...[widget.composerHeader!, const SizedBox(height: 6)],
          if (_showPicker && _candidates.isNotEmpty) _picker(),
          TextFieldTapRegion(
            child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: WebPalette.neutral200),
            ),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: _ctrl,
                  focusNode: _focus,
                  onChanged: _onChanged,
                  decoration: InputDecoration(
                    hintText: widget.hintText,
                    hintStyle: const TextStyle(fontSize: 12, color: WebPalette.neutral400),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.zero,
                  ),
                  maxLines: 9,
                  minLines: 2,
                ),
              ),
              if (widget.onAttach != null)
                IconButton(
                  icon: BrandSlotIcon.lucide(MobileIconSlots.commentAttach, LucideIcons.paperclip, size: 18, color: WebPalette.neutral500),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                  tooltip: widget.attachTooltip,
                  onPressed: _sending ? null : widget.onAttach,
                ),
              InkWell(
                onTap: _sending ? null : _send,
                borderRadius: BorderRadius.circular(6),
                child: Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(color: WebPalette.primary500, borderRadius: BorderRadius.circular(6)),
                  child: _sending
                      ? const SizedBox(
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF1A1A1A)),
                        )
                      : BrandSlotIcon.lucide(MobileIconSlots.commentSend, LucideIcons.send, size: 15, color: Color(0xFF1A1A1A)),
                ),
              ),
            ]),
            ),
          ),
        ],
      ],
    );
  }
}
