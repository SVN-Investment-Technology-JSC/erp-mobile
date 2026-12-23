import 'dart:async';

import 'package:flutter/material.dart';

import '../../domain/connect_crm_models.dart';
import '../../domain/connect_crm_repository.dart';
import 'connect_cx_colors.dart';

/// Bảng chọn "#" (mẫu màn 4 "gõ # để gắn đơn", màn 7 "# để gắn chứng từ") ở CẢ HAI ô soạn của Connect: tìm đơn / hợp đồng / đợt thanh toán /
/// bảo hành / công nợ theo quyền của phía đang soạn (`GET chat/erp-refs`), chọn một dòng là gửi THẺ ERP vào hội thoại
/// (`POST chat/conversations/:id/erp-cards`). Trả `true` khi đã gửi.
Future<bool> showConnectErpRefPicker(
  BuildContext context, {
  required ConnectErpCardRepository repository,
  required String conversationId,
  required bool customerSide,
  String initialQuery = '',
}) async {
  final sent = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(ctx).height * 0.6,
        child: ConnectErpRefPanel(
          repository: repository,
          conversationId: conversationId,
          customerSide: customerSide,
          initialQuery: initialQuery,
          onSent: () => Navigator.of(ctx).pop(true),
        ),
      ),
    ),
  );
  return sent == true;
}

/// Thân bảng chọn "#" (dùng được trong ngăn trượt hoặc ghép vào bảng gợi mở của ô soạn).
class ConnectErpRefPanel extends StatefulWidget {
  const ConnectErpRefPanel({
    super.key,
    required this.repository,
    required this.conversationId,
    required this.customerSide,
    this.initialQuery = '',
    required this.onSent,
    this.debounce = const Duration(milliseconds: 220),
  });

  final ConnectErpCardRepository repository;
  final String conversationId;
  final bool customerSide;
  final String initialQuery;
  final VoidCallback onSent;
  final Duration debounce;

  @override
  State<ConnectErpRefPanel> createState() => _ConnectErpRefPanelState();
}

class _ConnectErpRefPanelState extends State<ConnectErpRefPanel> {
  late final TextEditingController _q = TextEditingController(text: widget.initialQuery);
  List<ConnectErpRef> _items = const [];
  bool _loading = true;
  bool _busy = false;
  String? _error;
  Timer? _timer;
  int _seq = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _q.dispose();
    super.dispose();
  }

  void _onChanged(String _) {
    _timer?.cancel();
    _timer = Timer(widget.debounce, _load);
  }

  Future<void> _load() async {
    final seq = ++_seq;
    setState(() => _loading = true);
    try {
      final list = await widget.repository.refs(widget.conversationId, _q.text.trim());
      if (!mounted || seq != _seq) return;
      setState(() {
        _items = list;
        _error = null;
      });
    } catch (e) {
      if (mounted && seq == _seq) setState(() => _error = connectCrmError(e, 'Không tải được danh sách.'));
    } finally {
      if (mounted && seq == _seq) setState(() => _loading = false);
    }
  }

  Future<void> _pick(ConnectErpRef r) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.repository.send(widget.conversationId, source: r.source, recordId: r.recordId);
      if (mounted) widget.onSent();
    } catch (e) {
      if (mounted) setState(() => _error = connectCrmError(e, 'Không gửi được thẻ.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final customer = widget.customerSide;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Text(customer ? 'Gắn đơn hàng' : 'Gắn đơn hàng, chứng từ', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: ConnectCx.text)),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: TextField(
            key: const Key('erpRefSearch'),
            controller: _q,
            autofocus: true,
            onChanged: _onChanged,
            decoration: InputDecoration(
              prefixIcon: const Padding(padding: EdgeInsets.only(left: 12, right: 6), child: Text('#', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: ConnectCx.primary))),
              prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
              hintText: customer ? 'Tìm mã đơn, hợp đồng…' : 'Tìm mã đơn, hợp đồng, hoá đơn, công nợ…',
              isDense: true,
              filled: true,
              fillColor: ConnectCx.inputBg,
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: ConnectCx.inputBorder)),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: ConnectCx.inputBorder)),
            ),
          ),
        ),
        const SizedBox(height: 6),
        if (_error != null)
          Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 4), child: Text(_error!, key: const Key('erpRefError'), style: const TextStyle(color: ConnectCx.danger, fontSize: 13))),
        Expanded(
          child: _items.isEmpty
              ? Center(
                  child: Text(
                    _loading ? 'Đang tìm…' : (_error == null ? 'Không có đơn hàng / chứng từ nào để gắn.' : ''),
                    style: const TextStyle(color: ConnectCx.muted),
                  ),
                )
              : ListView.separated(
                  key: const Key('erpRefList'),
                  itemCount: _items.length,
                  separatorBuilder: (_, _) => const Divider(height: 1, color: ConnectCx.border),
                  itemBuilder: (_, i) {
                    final r = _items[i];
                    return ListTile(
                      key: Key('erpRef_${r.source}_${r.recordId}'),
                      enabled: !_busy,
                      minTileHeight: 52,
                      leading: Text(connectErpRefIcons[r.source] ?? '📎', style: const TextStyle(fontSize: 20)),
                      title: Text(r.code, style: const TextStyle(fontWeight: FontWeight.w700, color: ConnectCx.text)),
                      subtitle: Text('${r.title}${r.statusLabel == null ? '' : ' · ${r.statusLabel}'}', style: const TextStyle(color: ConnectCx.muted, fontSize: 12.5)),
                      onTap: () => _pick(r),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
