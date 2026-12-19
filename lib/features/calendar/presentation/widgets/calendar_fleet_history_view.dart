import 'package:flutter/material.dart';

import '../../data/calendar_service.dart';
import '../../domain/calendar_fleet_history.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

/// Lịch sử điều chỉnh gọn của một chuyến điều xe, mới nhất trên cùng: hành động, lúc nào, người làm, lý do, từng trường đổi cũ sang mới.
/// Tải khi mở; không xem được (không có quyền) hoặc lỗi thì báo một dòng, không chặn phần còn lại. Tài xế (mức cơ bản) chỉ thấy đổi gì, lúc nào.
class FleetHistoryView extends StatefulWidget {
  final CalendarService service;
  final String dispatchId;

  /// Báo lên cha khi tải xong (để form điều chỉnh biết có bắt buộc lý do không).
  final ValueChanged<CalendarDispatchHistory>? onLoaded;

  const FleetHistoryView({super.key, required this.service, required this.dispatchId, this.onLoaded});

  @override
  State<FleetHistoryView> createState() => _FleetHistoryViewState();
}

class _FleetHistoryViewState extends State<FleetHistoryView> {
  CalendarDispatchHistory? _history;
  String? _error;

  @override
  void initState() {
    super.initState();
    widget.service.getFleetDispatchHistory(widget.dispatchId).then((h) {
      if (!mounted) return;
      setState(() => _history = h);
      widget.onLoaded?.call(h);
    }).catchError((Object e) {
      if (mounted) setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    });
  }

  @override
  Widget build(BuildContext context) {
    const muted = TextStyle(fontSize: 12, color: WebPalette.neutral500);
    final h = _history;
    if (_error != null) return Text(_error!, style: muted);
    if (h == null) return const Padding(padding: EdgeInsets.symmetric(vertical: 6), child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)));
    if (!h.available) return const Text('Lịch sử điều chỉnh chưa khả dụng.', style: muted);
    if (h.entries.isEmpty) return const Text('Chưa có điều chỉnh nào.', style: muted);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final e in h.entries)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 6),
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: WebPalette.neutral200),
            ),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(width: 3, color: WebPalette.info500),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(fleetHistoryActionLabel(e.action), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: WebPalette.neutral900)),
                          Text(e.whenText, style: muted),
                          if ((e.reason ?? '').isNotEmpty) Padding(padding: const EdgeInsets.only(top: 3), child: Text('Lý do: ${e.reason}', style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral700))),
                          for (final c in e.changes) Padding(padding: const EdgeInsets.only(top: 2), child: Text(c.text, style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral700))),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
