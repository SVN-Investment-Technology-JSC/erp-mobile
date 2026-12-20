import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';

import '../../../../../core/i18n/app_i18n.dart';
import '../../../../attendance/data/services/hrm_attendance_service.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Phiếu có nút "Trao đổi với HR" khi còn hạn gửi hoặc đã có trao đổi (`feedback` của `GET my-payslips`).
bool payslipFeedbackAvailable(Map<String, dynamic> item) {
  final feedback = item['feedback'];
  if (feedback is! Map) return false;
  final count = feedback['count'];
  return feedback['canSend'] == true || (count is num && count > 0);
}

/// Nhãn trạng thái trao đổi của phiếu: rỗng khi chưa có trao đổi.
String payslipFeedbackStatusText(Map<String, dynamic> item) {
  final feedback = item['feedback'];
  final status = feedback is Map ? feedback['status']?.toString() : null;
  if (status == 'OPEN') return 'payslip_feedback.status_open'.tr();
  if (status == 'ANSWERED') return 'payslip_feedback.status_answered'.tr();
  return '';
}

/// Mở khung trao đổi với nhân sự trên một phiếu lương: tin nhắn dạng chat ngắn, một ô nhập và nút gửi.
Future<void> showPayslipFeedbackSheet(BuildContext context, Map<String, dynamic> item) {
  return showAppModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
      child: PayslipFeedbackSheet(item: item),
    ),
  );
}

typedef PayslipFeedbackLoader = Future<Map<String, dynamic>?> Function(String payslipId);
typedef PayslipFeedbackSender =
    Future<({Map<String, dynamic>? thread, String? error})> Function(String payslipId, String message);

class PayslipFeedbackSheet extends StatefulWidget {
  const PayslipFeedbackSheet({super.key, required this.item, this.load, this.send});

  final Map<String, dynamic> item;

  /// Mặc định gọi `GET/POST my-payslips/:id/feedback`; test truyền hàm giả.
  final PayslipFeedbackLoader? load;
  final PayslipFeedbackSender? send;

  @override
  State<PayslipFeedbackSheet> createState() => _PayslipFeedbackSheetState();
}

class _PayslipFeedbackSheetState extends State<PayslipFeedbackSheet> {
  late final PayslipFeedbackLoader _loadThread = widget.load ?? HrmAttendanceService().getMyPayslipFeedback;
  late final PayslipFeedbackSender _sendMessage = widget.send ?? HrmAttendanceService().sendMyPayslipFeedback;
  final _controller = TextEditingController();
  Map<String, dynamic>? _thread;
  bool _loading = true;
  bool _sending = false;

  String get _id => widget.item['id']?.toString() ?? '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final thread = await _loadThread(_id);
    if (!mounted) return;
    setState(() {
      _thread = thread;
      _loading = false;
    });
  }

  /// Ghi lại tóm tắt vào phiếu để danh sách hiện đúng trạng thái mà không phải tải lại.
  void _remember(Map<String, dynamic> thread) {
    widget.item['feedback'] = {
      'status': thread['status'],
      'count': thread['count'],
      'deadline': thread['deadline'],
      'canSend': thread['canSend'],
    };
  }

  Future<void> _send() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    final result = await _sendMessage(_id, text);
    if (!mounted) return;
    setState(() => _sending = false);
    if (result.thread != null) {
      _controller.clear();
      _remember(result.thread!);
      setState(() => _thread = result.thread);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('payslip_feedback.sent'.tr()), behavior: SnackBarBehavior.floating));
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result.error ?? 'payslip_feedback.send_failed'.tr()),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  String _time(dynamic value) {
    final parsed = DateTime.tryParse(value?.toString() ?? '');
    if (parsed == null) return '';
    return DateFormat('HH:mm dd/MM/yyyy').format(parsed.toLocal());
  }

  @override
  Widget build(BuildContext context) {
    final messages = (_thread?['messages'] is List ? _thread!['messages'] as List : const []).whereType<Map>().toList();
    final canSend = _thread?['canSend'] == true;
    final deadline = _thread?['deadline'];

    return Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.8),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Center(
            child: Container(
              width: 36,
              height: 4,
              margin: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(color: WebPalette.neutral300, borderRadius: BorderRadius.circular(2)),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Row(
              children: [
                const Icon(LucideIcons.messageCircle, size: 18, color: WebPalette.info500),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'payslip_feedback.title'.tr(),
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: WebPalette.neutral200),
          Flexible(
            child: _loading
                ? const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: CircularProgressIndicator()),
                  )
                : messages.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      'payslip_feedback.empty_hint'.tr(),
                      style: const TextStyle(fontSize: 13, color: WebPalette.neutral500),
                    ),
                  )
                : ListView.builder(
                    shrinkWrap: true,
                    padding: const EdgeInsets.all(12),
                    itemCount: messages.length,
                    itemBuilder: (context, index) {
                      final m = messages[index];
                      final mine = m['side'] == 'EMPLOYEE';
                      final author = m['authorName']?.toString() ?? '';
                      return Align(
                        alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                        child: Container(
                          constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.78),
                          margin: const EdgeInsets.symmetric(vertical: 4),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: mine ? WebPalette.neutral100Xeff6ff : WebPalette.neutral50,
                            border: Border.all(color: mine ? WebPalette.info200Xbfdbfe : WebPalette.neutral200),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${author.isNotEmpty ? author : (mine ? 'payslip_feedback.me'.tr() : 'payslip_feedback.hr'.tr())} · ${_time(m['createdAt'])}',
                                style: const TextStyle(fontSize: 11, color: WebPalette.neutral500),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                m['body']?.toString() ?? '',
                                style: const TextStyle(fontSize: 13, color: WebPalette.neutral900),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
          if (!_loading)
            SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                decoration: const BoxDecoration(
                  border: Border(top: BorderSide(color: WebPalette.neutral200)),
                ),
                child: canSend
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _controller,
                              minLines: 1,
                              maxLines: 4,
                              maxLength: 2000,
                              autofocus: messages.isEmpty,
                              textInputAction: TextInputAction.newline,
                              decoration: InputDecoration(
                                hintText: 'payslip_feedback.hint'.tr(),
                                counterText: '',
                                isDense: true,
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton.filled(
                            tooltip: 'payslip_feedback.send'.tr(),
                            onPressed: _sending ? null : _send,
                            icon: _sending
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                  )
                                : const Icon(LucideIcons.send, size: 18),
                          ),
                        ],
                      )
                    : Text(
                        deadline != null
                            ? 'payslip_feedback.closed_deadline'.tr(args: {'deadline': _time(deadline)})
                            : 'payslip_feedback.closed'.tr(),
                        style: const TextStyle(fontSize: 12, color: WebPalette.neutral500),
                      ),
              ),
            ),
        ],
      ),
    );
  }
}
