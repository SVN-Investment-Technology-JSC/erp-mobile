import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/theme/web_theme/connect_customer_palette.dart';

import '../../domain/connect_crm_models.dart';
import '../connect_icon_names.dart';
import 'connect_cx_colors.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import '../connect_style.dart' show connectCachePx;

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

  Widget _actionButton(ConnectErpCardAction a, {required bool primary}) {
    final allowed = _canPress(a);
    final button = _CardButton(
      key: Key('erpCardAction_${a.id}'),
      label: a.label,
      primary: primary && a.style != 'danger',
      danger: a.style == 'danger',
      onTap: _busy || !allowed ? null : () => _press(a),
    );
    return allowed ? button : Tooltip(message: 'Bạn chưa được cấp quyền phê duyệt chứng từ.', child: button);
  }

  /// Nhãn trạng thái (mẫu `.chip`): xanh lá xong / vàng chờ / đỏ lỗi / xanh dương còn lại.
  (Color, Color) _chip(String? tone) => switch (tone) {
    'success' => (ConnectCx.tagGreenBg, ConnectCx.tagGreenText),
    'warning' => (ConnectCx.warningBg, ConnectCx.warningText),
    'danger' => (ConnectCx.tagRedBg, ConnectCx.tagRedText),
    'neutral' => (ConnectCx.inputBg, ConnectCx.muted),
    _ => (ConnectCx.tagBlueBg, ConnectCx.tagBlueText),
  };

  /// Dòng "Nhãn: giá trị" → hai cột (mẫu `dl`), dòng khác giữ nguyên.
  Widget _line(String line, {required bool first}) {
    final i = line.indexOf(': ');
    if (i > 0 && i < 28) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(line.substring(0, i), style: const TextStyle(fontSize: 12.5, color: ConnectCx.n500)),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                line.substring(i + 2),
                textAlign: TextAlign.right,
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: ConnectCx.text, fontFeatures: [FontFeature.tabularFigures()]),
              ),
            ),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Text(line, style: TextStyle(fontSize: first ? 13 : 12.5, height: 1.4, color: first ? ConnectCx.text : ConnectCx.n500)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    // Thẻ kiểu ERP: nền trắng viền mảnh; biến thể ngữ nghĩa giữ nền nhạt riêng (sự cố vàng, hợp đồng đã ký xanh lá, khuyến mãi hồng).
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
    const muted = TextStyle(fontSize: 12, height: 1.4, color: ConnectCx.n500);
    final image = c.imageUrl;
    final icon = connectIconByName(c.icon);
    final (chipBg, chipFg) = _chip(c.statusTone);
    final hasActions = actions.isNotEmpty && widget.onAction != null;
    final card = Container(
      key: Key('erpCard_${c.source}_${c.recordId}'),
      margin: const EdgeInsets.symmetric(vertical: 6),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: bg,
        border: Border.all(color: border),
        borderRadius: BorderRadius.circular(12),
        boxShadow: const [BoxShadow(color: ConnectCustomerPalette.cardShadow, blurRadius: 2, offset: Offset(0, 1))],
      ),
      // merge: giữ font của theme (Be Vietnam Pro), chỉ đặt cỡ / màu chữ của thẻ.
      child: DefaultTextStyle.merge(
        style: const TextStyle(fontSize: 13, height: 1.45, color: ConnectCx.text),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Đầu thẻ (mẫu `.ch`): ô biểu tượng màu công ty + mã/tên + nhãn trạng thái.
            Container(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: ConnectCx.divider))),
              child: Row(
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(color: ConnectCx.tileBg, borderRadius: BorderRadius.circular(8)),
                    alignment: Alignment.center,
                    child: BrandSlotIcon.lucide(connectCardSlotByName(icon == null ? 'file-text' : c.icon), icon ?? LucideIcons.fileText, size: 16, color: ConnectCx.tileInk),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(text: c.code, style: const TextStyle(fontWeight: FontWeight.w700)),
                          if (showTitle) TextSpan(text: ' · ${c.title}'),
                          if (inline) TextSpan(text: ' · ${c.lines.first}'),
                        ],
                      ),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13.5, height: 1.3, color: ConnectCx.text),
                    ),
                  ),
                  if (c.statusLabel != null) ...[
                    const SizedBox(width: 8),
                    Container(
                      constraints: const BoxConstraints(maxWidth: 140),
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(color: chipBg, borderRadius: BorderRadius.circular(999)),
                      child: Text(
                        c.statusLabel!,
                        key: const Key('erpCardStatus'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: chipFg),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (image != null && RegExp(r'^https://', caseSensitive: false).hasMatch(image))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxHeight: 180),
                          child: Image.network(image, fit: BoxFit.cover, cacheWidth: connectCachePx(context, 300, max: 900), errorBuilder: (_, _, _) => const SizedBox.shrink()),
                        ),
                      ),
                    ),
                  for (var i = 0; i < lines.length; i++) _line(lines[i], first: i == 0 && !inline),
                  if (c.stages.isNotEmpty) _Stages(stages: c.stages),
                  if (c.progressPercent != null) ConnectCxBar(percent: c.progressPercent!, tone: c.statusTone),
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
                  if (_error != null) Text(_error!, key: const Key('erpCardError'), style: const TextStyle(fontSize: 12, color: ConnectCx.danger)),
                ],
              ),
            ),
            // Nút (mẫu `.ca`): nút đầu nền màu nhấn chữ tối, nút sau viền mảnh.
            if (hasActions)
              Container(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                decoration: const BoxDecoration(border: Border(top: BorderSide(color: ConnectCx.divider))),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    for (var i = 0; i < actions.length; i++) _actionButton(actions[i], primary: i == 0),
                  ],
                ),
              ),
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

/// Các bước (mẫu `.steps`): thanh 4px, bước đã xong / đang làm tô màu nhấn đậm; nhãn bước dưới, bước hiện tại đậm.
class _Stages extends StatelessWidget {
  const _Stages({required this.stages});
  final List<ConnectErpCardStage> stages;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 6, bottom: 2),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            for (var i = 0; i < stages.length; i++) ...[
              if (i > 0) const SizedBox(width: 4),
              Expanded(
                child: Container(
                  height: 4,
                  decoration: BoxDecoration(color: stages[i].state == 'todo' ? ConnectCx.barTrack : ConnectCx.accentStrong, borderRadius: BorderRadius.circular(2)),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            for (var i = 0; i < stages.length; i++) ...[
              if (i > 0) const SizedBox(width: 4),
              Expanded(
                child: Text(
                  stages[i].label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: i == 0 ? TextAlign.left : (i == stages.length - 1 ? TextAlign.right : TextAlign.center),
                  semanticsLabel: '${_stageMark(stages[i].state)} ${stages[i].label}',
                  style: TextStyle(
                    fontSize: 11,
                    color: stages[i].state == 'current' ? ConnectCx.text : ConnectCx.n500,
                    fontWeight: stages[i].state == 'current' ? FontWeight.w700 : FontWeight.w400,
                  ),
                ),
              ),
            ],
          ],
        ),
      ],
    ),
  );
}

/// Nút trên thẻ (mẫu `.btn`): cao 32 bo 8; chính = nền màu nhấn chữ tối, phụ = viền `neutral-200` nền trắng, nguy hiểm = chữ đỏ.
class _CardButton extends StatelessWidget {
  const _CardButton({super.key, required this.label, required this.onTap, this.primary = false, this.danger = false});
  final String label;
  final VoidCallback? onTap;
  final bool primary;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final bg = primary ? ConnectCx.primary : ConnectCx.surface;
    final fg = primary ? ConnectCx.primaryText : (danger ? ConnectCx.danger : ConnectCx.text);
    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: Material(
        color: bg,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8), side: BorderSide(color: primary ? ConnectCx.primary : ConnectCx.inputBorder)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 36, minWidth: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (primary) ...[Icon(LucideIcons.check, size: 15, color: fg), const SizedBox(width: 6)],
                  Flexible(child: Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: fg))),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TextAction extends StatelessWidget {
  const _TextAction({super.key, required this.label, this.onTap, this.underline = false});
  final String label;
  final VoidCallback? onTap;
  final bool underline;

  @override
  Widget build(BuildContext context) {
    const color = ConnectCx.link;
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
              fontWeight: FontWeight.w600,
              color: onTap == null ? ConnectCx.muted : color,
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
          style: FilledButton.styleFrom(backgroundColor: ConnectCx.primary, foregroundColor: ConnectCx.primaryText),
          onPressed: _ctl.text.trim().isEmpty ? null : () => Navigator.pop(context, _ctl.text.trim()),
          child: const Text('Gửi'),
        ),
      ],
    );
  }
}
