import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

import '../../../chat/presentation/thread/chat_composer_trigger.dart';
import '../../data/api/connect_http.dart' show ConnectApiException;
import '../../domain/connect_message_actions.dart';
import 'connect_chat_thread_backend.dart';

/// MẪU TRẢ LỜI NHANH của nhân viên (mẫu màn 7 "gõ / để chèn mẫu"), khớp web `quick-replies.tsx`: bảng "/" trên ô soạn và màn quản lý
/// "Mẫu trả lời nhanh" (Của tôi | Dùng chung). Chỉ phía nhân viên; giao diện theo màu ERP.

String _err(Object e, String fallback) => e is ConnectApiException && (e.message ?? '').trim().isNotEmpty ? e.message!.trim() : fallback;

/// Danh sách mẫu nhớ 60 giây theo từng nguồn (web `loadQuickReplies`); `force` tải lại sau khi sửa ở màn quản lý.
class ConnectQuickReplyCache {
  ConnectQuickReplyCache._();

  static final Expando<({DateTime at, ConnectQuickReplyList value})> _cache = Expando('quickReplies');
  static const Duration ttl = Duration(seconds: 60);

  static Future<ConnectQuickReplyList> load(ConnectMessageActions actions, {bool force = false}) async {
    final hit = _cache[actions];
    if (!force && hit != null && DateTime.now().difference(hit.at) < ttl) return hit.value;
    final value = await actions.quickReplies();
    _cache[actions] = (at: DateTime.now(), value: value);
    return value;
  }

  static void invalidate(ConnectMessageActions actions) => _cache[actions] = null;
}

/// Bảng "/" cho ô soạn nhân viên của [backend].
ChatComposerTrigger connectQuickReplyTrigger(ConnectChatThreadBackend backend, ConnectMessageActions actions) => ChatComposerTrigger(
  char: '/',
  builder: (context, args) => ConnectQuickReplyPicker(
    key: const Key('quickReplyPicker'),
    actions: actions,
    query: args.query,
    customerName: backend.customerName,
    staffName: backend.selfName,
    onInsert: args.insert,
    onClose: args.close,
  ),
);

/// Bảng chọn mẫu khi gõ "/": lọc theo chữ sau "/" (không dấu), bấm là chèn (đã thay biến), "Quản lý mẫu" mở màn quản lý.
class ConnectQuickReplyPicker extends StatefulWidget {
  const ConnectQuickReplyPicker({
    super.key,
    required this.actions,
    required this.query,
    required this.onInsert,
    required this.onClose,
    this.customerName,
    this.staffName,
  });

  final ConnectMessageActions actions;
  final String query;
  final String? customerName;
  final String? staffName;
  final void Function(String text) onInsert;
  final VoidCallback onClose;

  @override
  State<ConnectQuickReplyPicker> createState() => _ConnectQuickReplyPickerState();
}

class _ConnectQuickReplyPickerState extends State<ConnectQuickReplyPicker> {
  ConnectQuickReplyList? _list;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
    unawaited(widget.actions.companyName().catchError((Object _) => ''));
  }

  Future<void> _load({bool force = false}) async {
    try {
      final v = await ConnectQuickReplyCache.load(widget.actions, force: force);
      if (mounted) setState(() => _list = v);
    } catch (e) {
      if (mounted) setState(() => _error = _err(e, 'Không tải được mẫu trả lời.'));
    }
  }

  Future<void> _choose(ConnectQuickReply item) async {
    String company = '';
    try {
      company = await widget.actions.companyName();
    } catch (_) {}
    widget.onInsert(expandQuickReply(item.body, {'ten_khach': widget.customerName, 'ten_nhan_vien': widget.staffName, 'ten_cong_ty': company}));
  }

  @override
  Widget build(BuildContext context) {
    final list = _list;
    final items = list == null ? const <ConnectQuickReply>[] : filterQuickReplies(list.items, widget.query);
    Widget note(String text) => Padding(padding: const EdgeInsets.fromLTRB(14, 6, 14, 10), child: Text(text, style: const TextStyle(fontSize: 13, color: WebPalette.neutral500)));
    return Container(
      constraints: const BoxConstraints(maxHeight: 260),
      decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: WebPalette.neutral200))),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 4, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    widget.query.isEmpty ? 'Mẫu trả lời nhanh' : 'Mẫu trả lời nhanh: “${widget.query}”',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: WebPalette.neutral600),
                  ),
                ),
                TextButton(
                  key: const Key('quickReplyManage'),
                  onPressed: () async {
                    widget.onClose();
                    await openConnectQuickRepliesManager(context, widget.actions);
                    await _load(force: true);
                  },
                  child: const Text('Quản lý mẫu'),
                ),
                IconButton(tooltip: 'Đóng', visualDensity: VisualDensity.compact, icon: const Icon(LucideIcons.x, size: 18, color: WebPalette.neutral400), onPressed: widget.onClose),
              ],
            ),
          ),
          if (_error != null) note(_error!),
          if (list == null && _error == null) note('Đang tải…'),
          if (list != null && items.isEmpty) note(list.items.isEmpty ? 'Chưa có mẫu nào. Bấm “Quản lý mẫu” để tạo mẫu đầu tiên.' : 'Không có mẫu khớp.'),
          if (items.isNotEmpty)
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                padding: const EdgeInsets.only(bottom: 6),
                itemCount: items.length,
                itemBuilder: (_, i) {
                  final it = items[i];
                  return InkWell(
                    key: Key('quickReply-${it.id}'),
                    onTap: () => _choose(it),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              if (it.shortcut != null) ...[
                                Text('/${it.shortcut}', style: const TextStyle(fontSize: 12.5, fontFamily: 'monospace', color: WebPalette.info600X1d4ed8)),
                                const SizedBox(width: 6),
                              ],
                              Expanded(child: Text(it.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: WebPalette.neutral900))),
                              _ScopeTag(scope: it.scope),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(it.body, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral500)),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _ScopeTag extends StatelessWidget {
  const _ScopeTag({required this.scope});
  final QuickReplyScope scope;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
    decoration: BoxDecoration(color: WebPalette.neutral100, borderRadius: BorderRadius.circular(8)),
    child: Text(scope == QuickReplyScope.shared ? 'Chung' : 'Riêng', style: const TextStyle(fontSize: 11, color: WebPalette.neutral600, fontWeight: FontWeight.w600)),
  );
}

/// Mở màn "Mẫu trả lời nhanh" (thanh menu khung chat, "Quản lý mẫu" trong bảng "/", màn Khách hàng).
Future<void> openConnectQuickRepliesManager(BuildContext context, ConnectMessageActions actions) =>
    Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => ConnectQuickRepliesScreen(actions: actions)));

/// Màn quản lý mẫu: hai nhóm Của tôi | Dùng chung; ai cũng tạo mẫu riêng, mẫu dùng chung cần quyền `connect.quick_reply.manage` (máy chủ kiểm lại).
class ConnectQuickRepliesScreen extends StatefulWidget {
  const ConnectQuickRepliesScreen({super.key, required this.actions, this.initialShared = false});
  final ConnectMessageActions actions;
  final bool initialShared;

  @override
  State<ConnectQuickRepliesScreen> createState() => _ConnectQuickRepliesScreenState();
}

class _ConnectQuickRepliesScreenState extends State<ConnectQuickRepliesScreen> {
  ConnectQuickReplyList? _list;
  String? _error;
  late bool _shared = widget.initialShared;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    try {
      final v = await ConnectQuickReplyCache.load(widget.actions, force: true);
      if (mounted) {
        setState(() {
          _list = v;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = _err(e, 'Không tải được mẫu trả lời.'));
    }
  }

  Future<void> _edit([ConnectQuickReply? initial]) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => ConnectQuickReplyFormScreen(actions: widget.actions, initial: initial, canShare: (_list?.canManageShared ?? false) && _shared)),
    );
    if (saved == true) await _reload();
  }

  Future<void> _delete(ConnectQuickReply item) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Xoá mẫu “${item.title}”?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Huỷ')),
          TextButton(key: const Key('quickReplyDeleteConfirm'), onPressed: () => Navigator.pop(ctx, true), child: const Text('Xoá', style: TextStyle(color: Colors.redAccent))),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await widget.actions.deleteQuickReply(item.id);
      await _reload();
    } catch (e) {
      if (mounted) setState(() => _error = _err(e, 'Không xoá được mẫu.'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = _list;
    final scope = _shared ? QuickReplyScope.shared : QuickReplyScope.personal;
    final shown = [for (final it in list?.items ?? const <ConnectQuickReply>[]) if (it.scope == scope) it];
    final canAdd = !_shared || (list?.canManageShared ?? false);
    return Scaffold(
      backgroundColor: WebPalette.neutral50,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0.5,
        title: const Text('Mẫu trả lời nhanh', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: WebPalette.neutral900)),
      ),
      floatingActionButton: canAdd && list != null
          ? FloatingActionButton.extended(
              key: const Key('quickReplyAdd'),
              onPressed: () => _edit(),
              icon: BrandSlotIcon.lucide(MobileIconSlots.connectToolsQuickReplyAdd, LucideIcons.plus),
              label: Text(_shared ? 'Thêm mẫu dùng chung' : 'Thêm mẫu'),
            )
          : null,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
        children: [
          const Text(
            'Trong khung chat với khách, gõ / để chèn mẫu. Biến như {ten_khach} được thay bằng tên thật khi chèn.',
            style: TextStyle(fontSize: 12.5, color: WebPalette.neutral500),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              ChoiceChip(key: const Key('quickReplyTabPersonal'), label: const Text('Của tôi'), selected: !_shared, onSelected: (_) => setState(() => _shared = false)),
              const SizedBox(width: 8),
              ChoiceChip(key: const Key('quickReplyTabShared'), label: const Text('Dùng chung'), selected: _shared, onSelected: (_) => setState(() => _shared = true)),
            ],
          ),
          const SizedBox(height: 8),
          if (_error != null) Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Text(_error!, style: const TextStyle(color: WebPalette.danger500))),
          if (list == null && _error == null) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator(strokeWidth: 2))),
          if (list != null && shown.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(_shared ? 'Công ty chưa có mẫu dùng chung.' : 'Bạn chưa có mẫu riêng.', style: const TextStyle(color: WebPalette.neutral500)),
            ),
          for (final it in shown)
            Container(
              key: Key('quickReplyRow-${it.id}'),
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: WebPalette.neutral200)),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text.rich(TextSpan(children: [
                          TextSpan(text: it.title, style: const TextStyle(fontWeight: FontWeight.w700, color: WebPalette.neutral900)),
                          if (it.shortcut != null) TextSpan(text: '  /${it.shortcut}', style: const TextStyle(color: WebPalette.neutral500, fontFamily: 'monospace')),
                        ])),
                        const SizedBox(height: 3),
                        Text(it.body, maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, color: WebPalette.neutral600)),
                      ],
                    ),
                  ),
                  if (it.canEdit) ...[
                    IconButton(key: Key('quickReplyEdit-${it.id}'), tooltip: 'Sửa mẫu ${it.title}', icon: BrandSlotIcon.lucide(MobileIconSlots.connectToolsQuickReplyEdit, LucideIcons.pencil, size: 18), onPressed: () => _edit(it)),
                    IconButton(key: Key('quickReplyDelete-${it.id}'), tooltip: 'Xoá mẫu ${it.title}', icon: BrandSlotIcon.lucide(MobileIconSlots.connectToolsQuickReplyDelete, LucideIcons.trash2, size: 18), onPressed: () => _delete(it)),
                  ],
                ],
              ),
            ),
          if (_shared && list != null && !list.canManageShared)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text(
                'Chỉ người được cấp quyền “Quản lý mẫu trả lời nhanh dùng chung” mới thêm/sửa mẫu dùng chung.',
                style: TextStyle(fontSize: 12.5, color: WebPalette.neutral500),
              ),
            ),
        ],
      ),
    );
  }
}

/// Thêm / sửa một mẫu: Tên mẫu, Từ gõ tắt, Nội dung, chèn biến, "Dùng chung cho cả công ty" (chỉ khi thêm từ nhóm Dùng chung và có quyền).
class ConnectQuickReplyFormScreen extends StatefulWidget {
  const ConnectQuickReplyFormScreen({super.key, required this.actions, this.initial, this.canShare = false});
  final ConnectMessageActions actions;
  final ConnectQuickReply? initial;
  final bool canShare;

  @override
  State<ConnectQuickReplyFormScreen> createState() => _ConnectQuickReplyFormScreenState();
}

class _ConnectQuickReplyFormScreenState extends State<ConnectQuickReplyFormScreen> {
  late final _title = TextEditingController(text: widget.initial?.title ?? '');
  late final _shortcut = TextEditingController(text: widget.initial?.shortcut ?? '');
  late final _body = TextEditingController(text: widget.initial?.body ?? '');
  late bool _shared = widget.canShare;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    for (final c in [_title, _shortcut, _body]) {
      c.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _shortcut.dispose();
    _body.dispose();
    super.dispose();
  }

  void _addVariable(String key) {
    final token = '{$key}';
    final v = _body.value;
    final start = v.selection.isValid ? v.selection.start : v.text.length;
    final end = v.selection.isValid ? v.selection.end : v.text.length;
    final text = v.text.replaceRange(start, end, token);
    _body.value = TextEditingValue(text: text, selection: TextSelection.collapsed(offset: start + token.length));
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final shortcut = _shortcut.text.trim().isEmpty ? null : _shortcut.text;
      final initial = widget.initial;
      if (initial != null) {
        await widget.actions.updateQuickReply(initial.id, title: _title.text, body: _body.text, shortcut: shortcut);
      } else {
        await widget.actions.createQuickReply(title: _title.text, body: _body.text, shortcut: shortcut, shared: _shared);
      }
      ConnectQuickReplyCache.invalidate(widget.actions);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() => _error = _err(e, 'Không lưu được mẫu.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final preview = normalizeQuickReplyShortcut(_shortcut.text);
    InputDecoration deco(String label, {String? hint}) => InputDecoration(
      labelText: label,
      hintText: hint,
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
    );
    final canSave = !_busy && _title.text.trim().isNotEmpty && _body.text.trim().isNotEmpty;
    return Scaffold(
      backgroundColor: WebPalette.neutral50,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0.5,
        title: Text(widget.initial == null ? 'Thêm mẫu' : 'Sửa mẫu', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: WebPalette.neutral900)),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(key: const Key('quickReplyTitle'), controller: _title, maxLength: kQuickReplyTitleMax, decoration: deco('Tên mẫu', hint: 'Ví dụ: Chào khách')),
          const SizedBox(height: 8),
          TextField(key: const Key('quickReplyShortcut'), controller: _shortcut, maxLength: kQuickReplyShortcutMax + 1, decoration: deco('Từ gõ tắt', hint: 'chao')),
          if (_shortcut.text.trim().isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text('Gõ /${preview ?? ''} để chèn', style: const TextStyle(fontSize: 12, color: WebPalette.neutral500)),
            ),
          TextField(key: const Key('quickReplyBody'), controller: _body, minLines: 4, maxLines: 8, maxLength: kQuickReplyBodyMax, decoration: deco('Nội dung')),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final v in kQuickReplyVariables) ActionChip(key: Key('quickReplyVar-${v.key}'), label: Text('+ ${v.label}'), onPressed: () => _addVariable(v.key)),
            ],
          ),
          if (widget.initial == null && widget.canShare)
            SwitchListTile(
              key: const Key('quickReplyShared'),
              contentPadding: EdgeInsets.zero,
              title: const Text('Dùng chung cho cả công ty'),
              value: _shared,
              onChanged: (v) => setState(() => _shared = v),
            ),
          if (_error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, style: const TextStyle(color: WebPalette.danger500))),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Huỷ')),
              const SizedBox(width: 8),
              FilledButton(key: const Key('quickReplySave'), onPressed: canSave ? _save : null, child: Text(_busy ? 'Đang lưu…' : 'Lưu mẫu')),
            ],
          ),
        ],
      ),
    );
  }
}
