import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../domain/maintenance_occurrence.dart';

/// Phần "Khách hàng & SLA" của chi tiết phiếu sự cố (web `IncidentCustomerPanel`): sự cố tạo từ chat ERP Connect hoặc có SLA — hạn phản hồi /
/// xử lý ("SLA còn 3h12"), check-in hiện trường (người được giao bấm "Check-in hiện trường"; máy chủ kiểm đúng người), kết quả nghiệm thu của
/// khách, nút "Mở chat phiếu với khách". Phiếu không có gì trong số đó thì ẩn.
class MaintenanceIncidentCustomerPanel extends StatefulWidget {
  const MaintenanceIncidentCustomerPanel({
    super.key,
    required this.occurrence,
    required this.canCheckIn,
    required this.onCheckIn,
    this.onOpenChat,
    this.now,
  });

  final MaintOccurrence occurrence;
  final bool canCheckIn;

  /// Gửi check-in với nơi check-in (tuỳ chọn); không được thì ném CHUỖI lỗi (câu tiếng Việt của máy chủ).
  final Future<void> Function(String? note) onCheckIn;

  /// Mở chat phiếu (nhóm Connect) của sự cố; null thì không hiện nút.
  final VoidCallback? onOpenChat;

  /// Mốc giờ (test).
  final DateTime? now;

  @override
  State<MaintenanceIncidentCustomerPanel> createState() => _MaintenanceIncidentCustomerPanelState();
}

class _MaintenanceIncidentCustomerPanelState extends State<MaintenanceIncidentCustomerPanel> {
  final _note = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _checkIn() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onCheckIn(_note.text.trim().isEmpty ? null : _note.text.trim());
      if (mounted) _note.clear();
    } catch (e) {
      if (mounted) setState(() => _error = e is String && e.isNotEmpty ? e : 'maintenance.occ.checkin_failed'.tr());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.occurrence;
    if (!o.hasCustomerPanel) return const SizedBox.shrink();
    final done = o.status == 'completed';
    final resolve = maintSlaText(o.slaResolveDueAt, now: widget.now, done: done);
    final acceptance = o.acceptance;
    const text = TextStyle(fontSize: 13, color: WebPalette.neutral800, height: 1.4);
    return Container(
      key: const Key('maintCustomerPanel'),
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: WebPalette.primary50,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: WebPalette.primary300Xfde68a),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('maintenance.occ.customer_sla'.tr(), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: WebPalette.neutral900)),
        const SizedBox(height: 6),
        if (o.slaResponseDueAt != null || o.slaResolveDueAt != null)
          Text.rich(
            TextSpan(children: [
              TextSpan(
                text: [
                  if (o.slaResponseDueAt != null) 'maintenance.occ.sla_response_before'.tr(args: {'time': formatMaintenanceDate(o.slaResponseDueAt)}),
                  if (o.slaResolveDueAt != null) 'maintenance.occ.sla_resolve_by'.tr(args: {'time': formatMaintenanceDate(o.slaResolveDueAt)}),
                ].join(' · '),
              ),
              if (resolve != null)
                TextSpan(
                  text: '  $resolve',
                  style: TextStyle(fontWeight: FontWeight.bold, color: resolve.startsWith('Quá hạn') ? WebPalette.danger600Xb91c1c : WebPalette.warning800X92400e),
                ),
            ]),
            key: const Key('maintSlaLine'),
            style: text,
          ),
        if (o.checkedInAt != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Icon(LucideIcons.mapPin, size: 15, color: WebPalette.neutral600),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'maintenance.occ.checked_in'.tr(args: {'time': formatMaintenanceDate(o.checkedInAt)}) +
                      ((o.checkInNote ?? '').isNotEmpty ? 'maintenance.occ.checked_in_at'.tr(args: {'place': o.checkInNote}) : ''),
                  key: const Key('maintCheckedIn'),
                  style: text,
                ),
              ),
            ]),
          ),
        if (acceptance != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              '${(acceptance.accepted ? 'maintenance.occ.accepted' : 'maintenance.occ.rejected').tr()}'
              '${(acceptance.byName ?? '').isNotEmpty ? ' (${acceptance.byName})' : ''} · ${formatMaintenanceDate(acceptance.at)}'
              '${(acceptance.note ?? '').isNotEmpty ? ': ${acceptance.note}' : ''}',
              key: const Key('maintAcceptance'),
              style: text.copyWith(color: acceptance.accepted ? WebPalette.success700X166534 : WebPalette.danger700X991b1b),
            ),
          )
        else if (done && o.connectConversationId != null)
          Padding(padding: const EdgeInsets.only(top: 4), child: Text('maintenance.occ.awaiting_acceptance'.tr(), style: text)),
        if (o.connectConversationId != null && widget.onOpenChat != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const Key('maintOpenTicketChat'),
              style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(48, 44)),
              onPressed: widget.onOpenChat,
              icon: const Icon(LucideIcons.messageCircle, size: 16),
              label: Text('maintenance.occ.open_ticket_chat'.tr()),
            ),
          ),
        if (!done && widget.canCheckIn) ...[
          const SizedBox(height: 6),
          Row(children: [
            Expanded(
              child: TextField(
                key: const Key('maintCheckInNote'),
                controller: _note,
                enabled: !_busy,
                maxLength: 200,
                decoration: InputDecoration(
                  isDense: true,
                  counterText: '',
                  hintText: 'maintenance.occ.checkin_place_hint'.tr(),
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                ),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              key: const Key('maintCheckIn'),
              style: OutlinedButton.styleFrom(minimumSize: const Size(48, 46), backgroundColor: Colors.white),
              onPressed: _busy ? null : _checkIn,
              icon: const Icon(LucideIcons.mapPin, size: 16),
              label: Text(_busy ? 'maintenance.occ.checkin_sending'.tr() : 'maintenance.occ.checkin'.tr()),
            ),
          ]),
        ],
        if (_error != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(_error!, key: const Key('maintCheckInError'), style: const TextStyle(fontSize: 12.5, color: WebPalette.danger700X991b1b))),
      ]),
    );
  }
}
