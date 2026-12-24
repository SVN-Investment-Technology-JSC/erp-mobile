import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/connect_crm_services.dart';
import '../../domain/connect_crm_models.dart';
import '../../domain/connect_crm_repository.dart';
import 'connect_cx_colors.dart';

/// Ô "Gắn với (tuỳ chọn): Đơn SO-1042 ▾" (mẫu màn 6; phần nhóm M3 dùng ở "Nhóm mới › Gắn với đơn"): chọn MỘT đơn còn mở của chính khách ở doanh
/// nghiệp [tenantCode] (`GET orders`). Khách chưa được xem đơn / chưa có đơn thì ẩn hẳn (không chiếm chỗ). [onChanged] trả mã đơn (null = không gắn)
/// và đơn đã chọn.
class CustomerOrderPicker extends StatefulWidget {
  const CustomerOrderPicker({super.key, required this.tenantCode, required this.value, required this.onChanged, this.label = 'Gắn với (tuỳ chọn):', this.repository});

  final String tenantCode;
  final String? value;
  final void Function(String? orderId, ConnectOrderSummary? order) onChanged;
  final String label;

  /// Nguồn dữ liệu; null = `ConnectCrmServices.customer(tenantCode)`.
  final ConnectCustomerCrmRepository? repository;

  @override
  State<CustomerOrderPicker> createState() => _CustomerOrderPickerState();
}

class _CustomerOrderPickerState extends State<CustomerOrderPicker> {
  List<ConnectOrderSummary>? _orders;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void didUpdateWidget(covariant CustomerOrderPicker old) {
    super.didUpdateWidget(old);
    if (old.tenantCode != widget.tenantCode) unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final r = await (widget.repository ?? ConnectCrmServices.instance.customer(widget.tenantCode)).orders();
      if (mounted) setState(() => _orders = r.ok ? r.orders.where((o) => !o.closed || o.id == widget.value).toList() : const []);
    } catch (_) {
      if (mounted) setState(() => _orders = const []);
    }
  }

  @override
  Widget build(BuildContext context) {
    final orders = _orders;
    if (orders == null || orders.isEmpty) return const SizedBox.shrink();
    final value = orders.any((o) => o.id == widget.value) ? widget.value : null;
    return Row(
      key: const Key('customerOrderPicker'),
      children: [
        Text(widget.label, style: const TextStyle(fontSize: 12.5, color: ConnectCx.muted)),
        const SizedBox(width: 6),
        Expanded(
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String?>(
              key: const Key('customerOrderPickerSelect'),
              isExpanded: true,
              value: value,
              hint: const Text('Không gắn đơn', style: TextStyle(fontSize: 13, color: ConnectCx.text)),
              style: const TextStyle(fontSize: 13, color: ConnectCx.text, fontWeight: FontWeight.w700),
              items: [
                const DropdownMenuItem<String?>(value: null, child: Text('Không gắn đơn')),
                for (final o in orders) DropdownMenuItem<String?>(value: o.id, child: Text('Đơn ${o.code} · ${o.title}', overflow: TextOverflow.ellipsis)),
              ],
              onChanged: (id) => widget.onChanged(id, id == null ? null : orders.firstWhere((o) => o.id == id)),
            ),
          ),
        ),
      ],
    );
  }
}

/// Cài đặt › Thông báo của khách: "🎁 Nhận thông báo chương trình khuyến mãi" (`GET|PUT me/promotions`). Phần cài đặt (M1) gắn vào màn Thông báo;
/// mỗi doanh nghiệp một công tắc ([tenantCode]). Chưa tải được (máy chủ cũ) thì ẩn.
class PromotionNotifyToggle extends StatefulWidget {
  const PromotionNotifyToggle({super.key, required this.tenantCode, this.repository, this.label = '🎁 Nhận thông báo chương trình khuyến mãi'});
  final String tenantCode;
  final ConnectCustomerCrmRepository? repository;
  final String label;

  @override
  State<PromotionNotifyToggle> createState() => _PromotionNotifyToggleState();
}

class _PromotionNotifyToggleState extends State<PromotionNotifyToggle> {
  bool? _enabled;
  String? _error;

  ConnectCustomerCrmRepository get _repo => widget.repository ?? ConnectCrmServices.instance.customer(widget.tenantCode);

  @override
  void initState() {
    super.initState();
    _repo.promotionsEnabled().then((v) {
      if (mounted) setState(() => _enabled = v);
    }).catchError((Object _) {});
  }

  Future<void> _set(bool next) async {
    setState(() {
      _enabled = next;
      _error = null;
    });
    try {
      final saved = await _repo.setPromotionsEnabled(next);
      if (mounted) setState(() => _enabled = saved);
    } catch (e) {
      if (mounted) {
        setState(() {
          _enabled = !next;
          _error = connectCrmError(e, 'Không lưu được.');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final on = _enabled;
    if (on == null) return const SizedBox.shrink();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SwitchListTile(
          key: const Key('promotionNotifyToggle'),
          contentPadding: const EdgeInsets.symmetric(horizontal: 4),
          activeTrackColor: ConnectCx.primary,
          title: Text(widget.label, style: const TextStyle(fontSize: 14, color: ConnectCx.text)),
          value: on,
          onChanged: _set,
        ),
        if (_error != null) Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: Text(_error!, style: const TextStyle(color: ConnectCx.danger, fontSize: 12))),
      ],
    );
  }
}
