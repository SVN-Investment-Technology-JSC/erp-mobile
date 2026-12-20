import 'package:power_quality_analysis/core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/shared/utils/erp_share_link.dart';
import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'package:flutter/material.dart';
import '../../../../hrm/requests/presentation/widgets/hrm_request_comments_section.dart';
import '../../../../hrm/requests/presentation/widgets/hrm_multi_approver_section.dart';
import '../../../../hrm/requests/presentation/widgets/hrm_post_approval_history_section.dart';
import '../../../../attendance/data/models/hrm_attendance_models.dart';
import '../../../../hrm/data/services/hrm_service.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Drawer / BottomSheet "Xem đầy đủ chi tiết đơn" đồng bộ 1:1 với Web `requests-screen.tsx`:
/// Khối 1: Thông tin nghiệp vụ | Khối 2: Thông tin hỗ trợ & Điều kiện áp dụng |
/// Khối 3: Tiến độ quy trình | Khối 4: Kết quả xử lý & Đồng bộ dữ liệu | Khối 5: Trao đổi & Ý kiến.
void showFullCorrectionDetailSheet({
  required BuildContext context,
  required AttendanceCorrection c,
  required String displayTitle,
  required String displayCode,
  required String displayPeriod,
  required String displayDuration,
  required String creatorName,
  required String formattedCreatedAt,
  required String approverName,
  required String statusLabel,
  required Color statusBg,
  required Color statusBorder,
  required Color statusText,
  required Future<void> Function(AttendanceCorrection) onCancelRequest,
}) {
  final raw = c.rawDetails ?? const <String, dynamic>{};
  final attrs = raw['attributes'] is Map
      ? Map<String, dynamic>.from(raw['attributes'] as Map)
      : const <String, dynamic>{};

  final projectName = raw['projectName']?.toString() ??
      raw['project_name']?.toString() ??
      attrs['projectName']?.toString() ??
      (raw['project'] is Map ? raw['project']['name']?.toString() : null);
  final projectCode = raw['projectCode']?.toString() ??
      raw['project_code']?.toString() ??
      attrs['projectCode']?.toString() ??
      (raw['project'] is Map ? raw['project']['code']?.toString() : null);

  final shiftName = attrs['shiftName']?.toString() ?? raw['shiftName']?.toString();
  final destination = raw['destination']?.toString() ?? attrs['destinationAddress']?.toString();
  final workDepartment = attrs['workDepartment']?.toString() ?? raw['workDepartment']?.toString();
  final vehicle = attrs['vehicle']?.toString() ?? raw['vehicle']?.toString();
  final rawStatus = (raw['requestStatus'] ?? raw['status'] ?? c.status).toString().toUpperCase();

  final isCancelledOrRejected =
      rawStatus == 'CANCELLED' || rawStatus == 'REJECTED' || c.status == 'CANCELLED' || c.status == 'REJECTED';
  final isApplied = rawStatus == 'APPLIED' || rawStatus == 'APPROVED';
  final isDisbursed = rawStatus == 'DISBURSED';

  final String applyStatusLabel = isCancelledOrRejected
      ? 'Không áp dụng'
      : isDisbursed
          ? 'Đã giải ngân'
          : isApplied
              ? 'Đã cập nhật dữ liệu công'
              : 'Chờ áp dụng';

  final String syncLabel = isCancelledOrRejected
      ? 'Không phát sinh hiệu lực'
      : (isApplied || isDisbursed)
          ? 'Đã đồng bộ'
          : 'Chưa đồng bộ';

  showAppModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      return Container(
        height: MediaQuery.of(ctx).size.height * 0.94,
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          children: [
            // Drag Handle
            const SizedBox(height: 10),
            Center(
              child: Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: WebPalette.neutral300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 10),

            // Header (Web 1:1: Code + Status Badge + Title + Created by)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        displayCode,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: WebPalette.info900X021e73,
                        ),
                      ),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3.5),
                        decoration: BoxDecoration(
                          color: statusBg,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: statusBorder),
                        ),
                        child: Text(
                          statusLabel,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                            color: statusText,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      if (c.id.isNotEmpty)
                        ErpShareButton(
                        targets: [ErpShareTarget(label: 'share_link.label_request'.tr(), url: ErpShareLink.hrmRequest(c.id))],
                      ),
                      IconButton(
                        icon: const Icon(LucideIcons.x, size: 20, color: WebPalette.neutral500),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    displayTitle,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: WebPalette.neutral900,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'Tạo ngày $formattedCreatedAt bởi $creatorName',
                    style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral500),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: WebPalette.neutral200),

            // Scrollable Full Content
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // KHỐI 1: THÔNG TIN NGHIỆP VỤ
                    _sectionHeader(LucideIcons.fileText, 'THÔNG TIN NGHIỆP VỤ'),
                    const SizedBox(height: 8),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: WebPalette.neutral50,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: WebPalette.neutral200),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _kvRow('Thời gian hiệu lực:', displayPeriod, boldValue: true),
                          const SizedBox(height: 8),
                          _kvRow('Thời lượng / Khối lượng:', displayDuration, boldValue: true),
                          if (c.nextDayRest != null && c.nextDayRest != 'NONE') ...[
                            const SizedBox(height: 8),
                            _kvRow(
                              'Sáng hôm sau:',
                              c.nextDayRest == 'HALF' ? 'Nghỉ nửa ngày' : 'Nghỉ cả ngày',
                              boldValue: true,
                            ),
                          ],
                          if (projectName != null && projectName.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            _kvRow(
                              'Dự án liên quan:',
                              (projectCode != null && projectCode.isNotEmpty)
                                  ? '$projectName ($projectCode)'
                                  : projectName,
                              boldValue: true,
                            ),
                          ],
                          if (destination != null && destination.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            _kvRow('Địa điểm công tác:', destination, boldValue: true),
                          ],
                          const SizedBox(height: 12),
                          const Text('Lý do:', style: TextStyle(fontSize: 12, color: WebPalette.neutral500)),
                          const SizedBox(height: 4),
                          _boxedText(c.reason.isNotEmpty ? c.reason : '—'),
                          if (c.description.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            const Text('Mô tả:', style: TextStyle(fontSize: 12, color: WebPalette.neutral500)),
                            const SizedBox(height: 4),
                            _boxedText(c.description),
                          ],
                          if (c.rejectionReason != null && c.rejectionReason!.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            const Text(
                              'Lý do từ chối:',
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: WebPalette.danger500),
                            ),
                            const SizedBox(height: 4),
                            _boxedText(c.rejectionReason!, isDanger: true),
                          ],
                        ],
                      ),
                    ),

                    const SizedBox(height: 18),

                    // KHỐI 2: THÔNG TIN HỖ TRỢ & ĐIỀU KIỆN ÁP DỤNG
                    _sectionHeader(LucideIcons.info, 'THÔNG TIN HỖ TRỢ & ĐIỀU KIỆN ÁP DỤNG'),
                    const SizedBox(height: 8),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: WebPalette.neutral50,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: WebPalette.neutral200),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (c.kind == 'ot') ...[
                            _kvRow(
                              'Chính sách áp dụng:',
                              'OT Policy (Đối soát min 2 vòng: Duyệt vs Quẹt thẻ)',
                              boldValue: true,
                            ),
                            if (shiftName != null && shiftName.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              _kvRow('Ca làm việc:', shiftName, boldValue: true),
                            ],
                          ] else if (c.kind == 'leave') ...[
                            if (raw['isPaid'] is bool)
                              _kvRow(
                                'Chế độ lương của lý do nghỉ:',
                                raw['isPaid'] == true ? 'Có lương' : 'Không lương',
                                boldValue: true,
                              )
                            else
                              _kvRow('Chính sách áp dụng:', 'Quy định nghỉ phép & đối soát công chuẩn', boldValue: true),
                            if (raw['isNegativeLeave'] == true) ...[
                              const SizedBox(height: 8),
                              _kvRow('Hình thức:', 'Đơn xin ứng phép (Âm phép)', boldValue: true),
                            ],
                          ] else if (c.kind == 'business_trip') ...[
                            _kvRow(
                              'Chính sách áp dụng:',
                              'Quy định công tác & ghi nhận công tự động',
                              boldValue: true,
                            ),
                            if (workDepartment != null && workDepartment.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              _kvRow('Phòng ban phối hợp:', workDepartment, boldValue: true),
                            ],
                            if (vehicle != null && vehicle.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              _kvRow('Phương tiện:', vehicle, boldValue: true),
                            ],
                          ] else ...[
                            _kvRow(
                              'Chính sách áp dụng:',
                              'Đối soát dữ liệu chấm công & bảng công tháng',
                              boldValue: true,
                            ),
                          ],
                        ],
                      ),
                    ),

                    const SizedBox(height: 18),

                    // KHỐI 3: TIẾN ĐỘ QUY TRÌNH
                    const Text(
                      'TIẾN ĐỘ QUY TRÌNH',
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: WebPalette.warning800X92400e),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: WebPalette.neutral50,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: WebPalette.neutral200),
                      ),
                      child: Column(
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                width: 22,
                                height: 22,
                                decoration: const BoxDecoration(
                                  color: WebPalette.success100Xd1fae5,
                                  shape: BoxShape.circle,
                                ),
                                alignment: Alignment.center,
                                child: const Icon(LucideIcons.check, size: 14, color: WebPalette.success600X059669),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'Nhân viên khởi tạo yêu cầu',
                                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: WebPalette.neutral800),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '$creatorName — $formattedCreatedAt',
                                      style: const TextStyle(fontSize: 12, color: WebPalette.neutral500),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                width: 22,
                                height: 22,
                                decoration: BoxDecoration(
                                  color: c.status == 'APPROVED'
                                      ? WebPalette.success100Xd1fae5
                                      : c.status == 'REJECTED'
                                          ? WebPalette.danger50Xfee2e2
                                          : WebPalette.primary100Xfef3c7,
                                  shape: BoxShape.circle,
                                ),
                                alignment: Alignment.center,
                                child: c.status == 'APPROVED'
                                    ? const Icon(LucideIcons.check, size: 14, color: WebPalette.success600X059669)
                                    : c.status == 'REJECTED'
                                        ? const Icon(LucideIcons.x, size: 14, color: WebPalette.danger500)
                                        : Container(
                                            width: 7,
                                            height: 7,
                                            decoration: const BoxDecoration(
                                              color: WebPalette.warning600Xd97706,
                                              shape: BoxShape.circle,
                                            ),
                                          ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'Người duyệt',
                                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: WebPalette.neutral800),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      approverName,
                                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: WebPalette.neutral800),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      c.status == 'APPROVED'
                                          ? 'Đã chấp thuận'
                                          : c.status == 'REJECTED'
                                              ? 'Đã từ chối'
                                              : c.status == 'CANCELLED'
                                                  ? 'Đã rút / hủy'
                                                  : 'Đang chờ xét duyệt (SLA 24h)',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: c.status == 'APPROVED'
                                            ? WebPalette.success600X059669
                                            : c.status == 'REJECTED'
                                                ? WebPalette.danger500
                                                : WebPalette.neutral500,
                                        fontWeight: c.status != 'PENDING' ? FontWeight.bold : FontWeight.normal,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 18),

                    // KHỐI 4: KẾT QUẢ XỬ LÝ & ĐỒNG BỘ DỮ LIỆU
                    _sectionHeader(LucideIcons.circleCheckBig, 'KẾT QUẢ XỬ LÝ & ĐỒNG BỘ DỮ LIỆU'),
                    const SizedBox(height: 8),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: WebPalette.neutral200),
                      ),
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'Trạng thái áp dụng:',
                                style: TextStyle(fontSize: 12.5, color: WebPalette.neutral600),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                                decoration: BoxDecoration(
                                  color: (isApplied || isDisbursed)
                                      ? WebPalette.success100Xd1fae5
                                      : WebPalette.neutral100,
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Text(
                                  applyStatusLabel,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: (isApplied || isDisbursed)
                                        ? WebPalette.success800X065f46
                                        : WebPalette.neutral700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'Đồng bộ Timesheet / Payroll:',
                                style: TextStyle(fontSize: 12.5, color: WebPalette.neutral500),
                              ),
                              Text(
                                syncLabel,
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: WebPalette.neutral700,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 18),
                    const Divider(height: 1, color: WebPalette.neutral200),
                    const SizedBox(height: 14),

                    HrmMultiApproverSection(
                      hrmService: HrmService(),
                      kind: (c.kind ?? '').isNotEmpty ? c.kind! : 'correction',
                      requestId: c.id,
                      directApprovalMode: c.directApprovalMode,
                      procedureApprovalNotes: c.procedureApprovalNotes,
                    ),
                    const SizedBox(height: 14),

                    // Đã chỉnh sửa sau duyệt: chủ đơn chỉ xem lịch sử (không có nút sửa); không hiện khi chưa có lần nào.
                    HrmPostApprovalHistorySection(
                      kind: (c.kind ?? '').isNotEmpty ? c.kind! : 'correction',
                      requestId: c.id,
                    ),

                    // KHỐI 5: TRAO ĐỔI & Ý KIẾN — Mục 3.2: luôn mở, không khoá theo trạng thái.
                    HrmRequestCommentsSection(
                      hrmService: HrmService(),
                      kind: (c.kind ?? '').isNotEmpty ? c.kind! : 'correction',
                      requestId: c.id,
                      closedByStatus: false,
                    ),
                  ],
                ),
              ),
            ),

            // Footer Actions (Web 1:1)
            Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
              decoration: const BoxDecoration(
                color: WebPalette.neutral50,
                border: Border(top: BorderSide(color: WebPalette.neutral200)),
              ),
              child: Row(
                children: [
                  if (c.status == 'PENDING') ...[
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          Navigator.pop(ctx);
                          await onCancelRequest(c);
                        },
                        icon: const Icon(LucideIcons.circleX, size: 15, color: WebPalette.danger500),
                        label: const Text(
                          'Rút / Huỷ đơn',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.bold,
                            color: WebPalette.danger500,
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          backgroundColor: Colors.white,
                          side: const BorderSide(color: WebPalette.danger100Xfecdd3),
                          padding: const EdgeInsets.symmetric(vertical: 11),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(ctx),
                      style: OutlinedButton.styleFrom(
                        backgroundColor: Colors.white,
                        side: const BorderSide(color: WebPalette.neutral300),
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      child: const Text(
                        'Đóng',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.bold,
                          color: WebPalette.neutral700,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );
}

Widget _sectionHeader(IconData icon, String title) {
  return Row(
    children: [
      Icon(icon, size: 15, color: WebPalette.info500),
      const SizedBox(width: 6),
      Text(
        title,
        style: const TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w800,
          color: WebPalette.warning800X92400e,
          letterSpacing: 0.3,
        ),
      ),
    ],
  );
}

Widget _kvRow(String label, String value, {bool boldValue = false}) {
  return Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral500),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: Text(
          value,
          textAlign: TextAlign.right,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: boldValue ? FontWeight.w700 : FontWeight.w500,
            color: WebPalette.neutral900,
          ),
        ),
      ),
    ],
  );
}

Widget _boxedText(String text, {bool isDanger = false}) {
  return Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(
      color: isDanger ? WebPalette.danger50Xfef2f2 : Colors.white,
      borderRadius: BorderRadius.circular(8),
      border: Border.all(
        color: isDanger ? WebPalette.danger100Xfecaca : WebPalette.neutral200,
      ),
    ),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 12.5,
        color: isDanger ? WebPalette.danger500 : WebPalette.neutral900,
        height: 1.4,
      ),
    ),
  );
}
