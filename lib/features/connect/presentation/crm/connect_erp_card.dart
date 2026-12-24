import 'package:flutter/material.dart';

import '../../domain/connect_crm_models.dart';
import '../connect_icon_names.dart';
import 'connect_cx_colors.dart';

/// Nguồn hiện thông tin đầu tiên ngay trên dòng tên như mẫu ("🧾 INV-2210 · 45.600.000đ", "📊 Công nợ T11 · 128.400.000đ").
const _inlineFirst = {'crm.payment_term', 'crm.receivable_statement'};

/// Nguồn hiện tên bản ghi cạnh mã (đơn hàng và công nợ không: dòng phụ đã nói đủ).
const _withTitle = {'crm.contract', 'crm.warranty', 'crm.promotion', 'maintenance.incident', 'workspace.task', 'workspace.project'};

String _stageMark(String state) => state == 'done' ? '●' : (state == 'current' ? '◉' : '○');

String _resolvedTime(String iso) {
  final t = DateTime.tryParse(iso)?.toLocal();
  if (t == null) return '';
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(t.day)}/${two(t.month)} ${two(t.hour)}:${two(t.minute)}';
}

/// THẺ NGHIỆP VỤ ERP trong chat (khách, nhân viên, và các phần khác như bảo trì) — y khuôn web `ConnectErpCard`:
/// "📦 SO-1042 / 12 mặt hàng · 45.600.000đ / Trạng thái: Đang giao / Xem chi tiết · Theo dõi" và "🧾 INV-2210 · 45.600.000đ / Chờ xác nhận /
/// [Xác nhận] [Yêu cầu chỉnh sửa]". Nền xanh nhạt viền #c7d2fe bo 10; biến thể vàng (sự cố), xanh lá (hợp đồng đã ký), hồng (khuyến mãi).
/// Nút chỉ hiện cho đúng phía ([side] so với `audience`); khách thiếu quyền (`requiresPermission`) thấy nút mờ. Nút cần ghi chú mở hộp nhập.
/// Thẻ đã chốt không còn nút, hiện "✔ nhãn · người chốt · giờ".
class ConnectErpCard extends StatefulWidget {
  const ConnectErpCard({super.key, required this.card, required this.side, this.portalPermissions, this.wide = false, this.onAction, this.onOpen});

  final ConnectErpCardData card;

  /// `customer` | `staff`.
  final String side;

  /// Quyền cổng của khách đang xem; null = không biết (vẫn hiện nút, máy chủ kiểm).
  final List<String>? portalPermissions;

  /// Chiếm hết bề ngang (trang chi tiết, xem trước), không phải bong bóng chat.
  final bool wide;

  /// Bấm nút trên thẻ; ném lỗi thì thẻ hiện câu lỗi.
  final Future<void> Function(String actionId, String? note)? onAction;

  /// Mở chi tiết (đường dẫn của phía đang xem).
  final void Function(String path)? onOpen;

  @override
  State<ConnectErpCard> createState() => _ConnectErpCardState();
}

class _ConnectErpCardState extends State<ConnectErpCard> {
  bool _busy = false;
  String? _error;

  ConnectErpCardData get _c => widget.card;

  bool _canPress(ConnectErpCardAction a) =>
      widget.side != 'customer' || a.requiresPermission == null || widget.portalPermissions == null || widget.portalPermissions!.contains(a.requiresPermission);

  Future<void> _press(ConnectErpCardAction a) async {
    final onAction = widget.onAction;
    if (onAction == null || _busy) return;
    String? note;
    if (a.needsNote) {
      note = await showConnectNoteDialog(context, title: a.label);
      if (note == null || !mounted) return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await onAction(a.id, note);
    } catch (e) {
      if (mounted) setState(() => _error = connectCrmError(e, 'Thao tác không thành công.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _actionButton(ConnectErpCardAction a) {
    final allowed = _canPress(a);
    final button = _TextAction(
      key: Key('erpCardAction_${a.id}'),
      label: '[${a.label}]',
      bold: true,
      color: a.style == 'danger' ? ConnectCx.danger : ConnectCx.primary,
      onTap: _busy || !allowed ? null : () => _press(a),
    );
    return allowed ? button : Tooltip(message: 'Bạn chưa được cấp quyền phê duyệt chứng từ.', child: button);
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    final (bg, border) = switch (c.accent) {
      'warning' => (ConnectCx.warningBg, ConnectCx.warningBorder),
      'success' => (ConnectCx.successCardBg, ConnectCx.successCardBorder),
      'pink' => (ConnectCx.pinkCardBg, ConnectCx.pinkCardBorder),
      _ => (ConnectCx.cardBg, ConnectCx.cardBorder),
    };
    final inline = _inlineFirst.contains(c.source) && c.lines.isNotEmpty;
    final lines = inline ? c.lines.sublist(1) : c.lines;
    final showTitle = _withTitle.contains(c.source) && c.title.isNotEmpty && c.title != c.code;
    final actions = c.resolved != null ? const <ConnectErpCardAction>[] : c.actions.where((a) => a.audience == 'both' || a.audience == widget.side).toList();
    final path = widget.side == 'customer' ? c.customerPath : c.staffPath;
    const base = TextStyle(fontSize: 13, height: 1.45, color: ConnectCx.text);
    const muted = TextStyle(fontSize: 12, height: 1.4, color: ConnectCx.muted);
    final statusStyle = switch (c.statusTone) {
      'danger' => muted.copyWith(color: ConnectCx.danger, fontWeight: FontWeight.w700),
      'success' => muted.copyWith(color: ConnectCx.tagGreenText),
      'warning' => muted.copyWith(color: ConnectCx.warnText, fontWeight: FontWeight.w700),
      _ => muted,
    };
    final image = c.imageUrl;
    final card = Container(
      key: Key('erpCard_${c.source}_${c.recordId}'),
      padding: const EdgeInsets.all(8),
      margin: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(color: bg, border: Border.all(color: border), borderRadius: BorderRadius.circular(10)),
      child: DefaultTextStyle(
        style: base,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    style: const TextStyle(fontWeight: FontWeight.w700),
                    children: [
                      ...connectIconPrefixSpans(c.icon, size: 15),
                      TextSpan(text: c.code),
                    ],
                  ),
                  if (showTitle) TextSpan(text: ' · ${c.title}'),
                  if (inline) TextSpan(text: ' · ${c.lines.first}'),
                ],
              ),
            ),
            if (image != null && RegExp(r'^https://', caseSensitive: false).hasMatch(image))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 180),
                    child: Image.network(image, fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox.shrink()),
                  ),
                ),
              ),
            for (var i = 0; i < lines.length; i++) Text(lines[i], style: i == 0 && !inline ? base : muted),
            if (c.stages.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text.rich(
                  TextSpan(
                    children: [
                      for (var i = 0; i < c.stages.length; i++)
                        TextSpan(
                          text: '${i > 0 ? ' ─ ' : ''}${_stageMark(c.stages[i].state)} ${c.stages[i].label}',
                          style: TextStyle(fontWeight: c.stages[i].state == 'current' ? FontWeight.w700 : FontWeight.w400),
                        ),
                    ],
                  ),
                  style: const TextStyle(fontSize: 12, color: ConnectCx.text),
                ),
              ),
            if (c.progressPercent != null) ConnectCxBar(percent: c.progressPercent!, tone: c.statusTone),
            if (c.statusLabel != null) Text(c.statusLabel!, key: const Key('erpCardStatus'), style: statusStyle),
            if (c.resolved != null)
              Text(
                '✔ ${c.resolved!.label} · ${c.resolved!.byName}${_resolvedTime(c.resolved!.at).isEmpty ? '' : ' · ${_resolvedTime(c.resolved!.at)}'}'
                '${(c.resolved!.note ?? '').isEmpty ? '' : ' · “${c.resolved!.note}”'}',
                key: const Key('erpCardResolved'),
                style: muted.copyWith(color: ConnectCx.tagGreenText),
              ),
            if (path != null && widget.onOpen != null)
              _TextAction(
                key: const Key('erpCardOpen'),
                label: c.source == 'crm.order' ? 'Xem chi tiết · Theo dõi' : 'Xem chi tiết',
                underline: true,
                onTap: () => widget.onOpen!(path),
              ),
            if (actions.isNotEmpty && widget.onAction != null)
              Wrap(
                spacing: 6,
                children: [
                  for (final a in actions) _actionButton(a),
                ],
              ),
            if (_error != null) Text(_error!, key: const Key('erpCardError'), style: const TextStyle(fontSize: 12, color: ConnectCx.danger)),
          ],
        ),
      ),
    );
    if (widget.wide) return card;
    return LayoutBuilder(
      builder: (context, box) {
        final max = box.maxWidth.isFinite ? (box.maxWidth * 0.85).clamp(0.0, 360.0) : 360.0;
        return ConstrainedBox(constraints: BoxConstraints(maxWidth: max), child: card);
      },
    );
  }
}

class _TextAction extends StatelessWidget {
  const _TextAction({super.key, required this.label, this.onTap, this.bold = false, this.underline = false, this.color = ConnectCx.primary});
  final String label;
  final VoidCallback? onTap;
  final bool bold;
  final bool underline;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(4),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 32),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              color: onTap == null ? ConnectCx.muted : color,
              fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
              decoration: underline ? TextDecoration.underline : null,
              decorationColor: color,
            ),
          ),
        ),
      ),
    );
  }
}

/// Hộp nhập ghi chú ("Yêu cầu chỉnh sửa", "Chưa đạt"): trả ghi chú đã nhập, null khi huỷ. Nút "Gửi" chỉ bật khi có chữ.
Future<String?> showConnectNoteDialog(BuildContext context, {required String title, String hint = 'Nội dung cần chỉnh sửa'}) {
  return showDialog<String>(
    context: context,
    builder: (ctx) => _NoteDialog(title: title, hint: hint),
  );
}

class _NoteDialog extends StatefulWidget {
  const _NoteDialog({required this.title, required this.hint});
  final String title;
  final String hint;

  @override
  State<_NoteDialog> createState() => _NoteDialogState();
}

class _NoteDialogState extends State<_NoteDialog> {
  final _ctl = TextEditingController();

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        key: const Key('erpNoteInput'),
        controller: _ctl,
        autofocus: true,
        minLines: 2,
        maxLines: 5,
        maxLength: 1000,
        decoration: InputDecoration(hintText: widget.hint, border: const OutlineInputBorder()),
        onChanged: (_) => setState(() {}),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Huỷ')),
        FilledButton(
          key: const Key('erpNoteSend'),
          style: FilledButton.styleFrom(backgroundColor: ConnectCx.primary),
          onPressed: _ctl.text.trim().isEmpty ? null : () => Navigator.pop(context, _ctl.text.trim()),
          child: const Text('Gửi'),
        ),
      ],
    );
  }
}
