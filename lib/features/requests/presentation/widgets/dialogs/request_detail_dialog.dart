import 'package:power_quality_analysis/core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/shared/utils/erp_share_link.dart';
import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'package:flutter/material.dart';
import '../../../../hrm/requests/presentation/widgets/hrm_request_comments_section.dart';
import '../../../../hrm/requests/presentation/widgets/hrm_multi_approver_section.dart';
import '../../../../hrm/requests/presentation/widgets/hrm_request_formatters.dart';
import '../../../../hrm/requests/presentation/widgets/hrm_request_revise_sheet.dart';
import '../../../../hrm/requests/presentation/widgets/hrm_post_approval_history_section.dart';
import '../../../../hrm/data/services/hrm_service.dart';
import 'package:provider/provider.dart';
import '../../../../attendance/data/models/hrm_attendance_models.dart';
import '../../../../auth/presentation/providers/auth_provider.dart';
import '../../../../../core/utils/user_resolver.dart';
import '../sheets/request_full_detail_sheet.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

String _resolveApproverName(AttendanceCorrection c) {
  final uuidPattern = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );

  // 1. Tên người duyệt đã có sẵn dạng chuỗi hợp lệ (không phải null, không phải UUID, không phải nhãn chức vụ)
  if (c.approver != null &&
      c.approver!.trim().isNotEmpty &&
      c.approver != 'Cấp quản lý' &&
      !uuidPattern.hasMatch(c.approver!.trim())) {
    return c.approver!.trim();
  }

  // 2. Tra cứu qua UserResolver nếu c.approver là UUID
  if (c.approver != null && uuidPattern.hasMatch(c.approver!.trim())) {
    final resolved = UserResolver.resolveName(c.approver!.trim());
    if (resolved.isNotEmpty && resolved != '—' && !uuidPattern.hasMatch(resolved)) {
      return resolved;
    }
  }

  // 3. Tra cứu qua rawDetails (currentAssigneeName hoặc approvedBy)
  if (c.rawDetails != null) {
    final assignee = c.rawDetails!['currentAssigneeName']?.toString() ??
        c.rawDetails!['assigneeName']?.toString() ??
        c.rawDetails!['approvedByName']?.toString();
    if (assignee != null && assignee.trim().isNotEmpty && !uuidPattern.hasMatch(assignee.trim())) {
      return assignee.trim();
    }

    final approvedBy = c.rawDetails!['approvedBy']?.toString() ?? c.rawDetails!['approved_by']?.toString();
    if (approvedBy != null && approvedBy.trim().isNotEmpty) {
      final resolved = UserResolver.resolveName(approvedBy.trim());
      if (resolved.isNotEmpty && resolved != '—' && !uuidPattern.hasMatch(resolved)) {
        return resolved;
      }
    }
  }

  // 4. Fallback mặc định
  return 'Cấp quản lý';
}

void showCorrectionDetailDialog({
  required BuildContext context,
  required AttendanceCorrection c,
  AttendanceContext? attendanceContext,
  required Future<void> Function(AttendanceCorrection) onCancelRequest,
}) {
  final auth = context.read<AuthProvider>();

  // Determine Creator Info (không tự gán tên tài khoản đang đăng nhập lên đơn của nhân viên khác)
  final isOwnRequest = attendanceContext != null &&
      attendanceContext.employeeId.isNotEmpty &&
      c.employeeId.trim() == attendanceContext.employeeId.trim();
  final resolvedFromDirectory = c.employeeId.isNotEmpty ? UserResolver.resolveName(c.employeeId) : '';
  final hasDirectoryName = resolvedFromDirectory.isNotEmpty && resolvedFromDirectory != '—';

  final creatorName = (c.employeeName != null && c.employeeName!.isNotEmpty)
      ? c.employeeName!
      : (hasDirectoryName
          ? resolvedFromDirectory
          : (isOwnRequest
              ? (attendanceContext.fullName.isNotEmpty
                  ? attendanceContext.fullName
                  : (auth.fullName?.isNotEmpty == true ? auth.fullName! : 'Nhân viên'))
              : 'Nhân viên'));

  final creatorCode = (c.employeeCode != null && c.employeeCode!.isNotEmpty)
      ? c.employeeCode!
      : ((attendanceContext != null && attendanceContext.employeeCode.isNotEmpty)
          ? attendanceContext.employeeCode
          : '');

  final creatorDept = (c.department != null && c.department!.isNotEmpty)
      ? c.department!
      : ((attendanceContext != null && attendanceContext.department != null && attendanceContext.department!.isNotEmpty)
          ? attendanceContext.department!
          : '');

  // Format creation time: HH:mm dd/MM/yyyy
  String formattedCreatedAt = '';
  try {
    final parsed = DateTime.tryParse(c.createdAt);
    if (parsed != null) {
      final dt = (parsed.isUtc || c.createdAt.endsWith('Z')) ? parsed.toLocal() : parsed;
      final d = dt.day.toString().padLeft(2, '0');
      final m = dt.month.toString().padLeft(2, '0');
      final y = dt.year.toString();
      final h = dt.hour.toString().padLeft(2, '0');
      final min = dt.minute.toString().padLeft(2, '0');
      formattedCreatedAt = '$h:$min $d/$m/$y';
    } else {
      formattedCreatedAt = c.createdAt;
    }
  } catch (_) {
    formattedCreatedAt = c.createdAt;
  }

  // Kind Icon & Styling (Matching Web 1:1)
  IconData kindIcon = LucideIcons.fileText;
  Color kindBoxColor = WebPalette.neutral100;
  Color kindColor = WebPalette.neutral600;

  if (c.kind == 'ot') {
    kindIcon = LucideIcons.clock;
    kindBoxColor = WebPalette.info50Xede9fe;
    kindColor = const Color(0xFF7C3AED);
  } else if (c.kind == 'leave') {
    kindIcon = LucideIcons.calendar;
    kindBoxColor = WebPalette.success50Xecfdf5;
    kindColor = WebPalette.success600X059669;
  } else if (c.kind == 'business_trip') {
    kindIcon = LucideIcons.briefcase;
    kindBoxColor = WebPalette.warning50Xfff7ed;
    kindColor = WebPalette.warning500Xea580c;
  } else if (c.kind == 'shift_change') {
    kindIcon = LucideIcons.arrowLeftRight;
    kindBoxColor = WebPalette.neutral100Xf0fdfa;
    kindColor = WebPalette.info800X0d9488;
  } else if (c.kind == 'correction') {
    kindIcon = LucideIcons.fileText;
    kindBoxColor = WebPalette.danger50Xfff1f2;
    kindColor = WebPalette.danger500Xe11d48;
  } else if (c.kind == 'advance') {
    kindIcon = LucideIcons.wallet;
    kindBoxColor = WebPalette.neutral100Xeef2ff;
    kindColor = WebPalette.info500X4f46e5;
  } else if (c.kind == 'absence') {
    kindIcon = LucideIcons.userX;
    kindBoxColor = WebPalette.danger50Xfff1f2;
    kindColor = WebPalette.danger500Xe11d48;
  }

  // Status Meta
  Color statusBg = WebPalette.primary100Xfef3c7;
  Color statusBorder = WebPalette.primary300Xfde68a;
  Color statusText = WebPalette.warning600Xd97706;
  String statusLabel = c.kind == 'ot' ? 'Chờ duyệt OT' : 'Chờ duyệt';

  if (c.status == 'APPROVED') {
    statusBg = WebPalette.success50Xecfdf5;
    statusBorder = WebPalette.success200Xa7f3d0;
    statusText = WebPalette.success600X059669;
    statusLabel = c.kind == 'ot' ? 'Đã duyệt OT' : 'Đã duyệt';
  } else if (c.status == 'REJECTED') {
    statusBg = WebPalette.danger50Xfef2f2;
    statusBorder = WebPalette.danger100Xfecdd3;
    statusText = WebPalette.danger500;
    statusLabel = 'Đã từ chối';
  } else if (c.status == 'CANCELLED') {
    statusBg = WebPalette.neutral100;
    statusBorder = WebPalette.neutral200;
    statusText = WebPalette.neutral500;
    statusLabel = 'Đã rút / hủy';
  }

  final displayTitle = c.typeName ?? 'Đơn từ';
  final displayCode = (c.code != null && c.code!.isNotEmpty)
      ? c.code!
      : (c.id.length >= 8 ? c.id.substring(0, 8).toUpperCase() : c.id.toUpperCase());

  final displayPeriod = (c.groupRanges != null && c.groupRanges!.isNotEmpty)
      ? c.groupRanges!.map((r) => r.displayPeriod).join('\n')
      : (c.effectiveDate != null && c.effectiveDate!.isNotEmpty)
          ? c.effectiveDate!
          : '${c.fromDate ?? c.requestDate} - ${c.toDate ?? c.requestDate}';

  final displayDuration = (c.durationText != null && c.durationText!.isNotEmpty)
      ? c.durationText!
      : (c.duration != null ? '${c.duration} ngày' : '—');

  // Related Project info if present
  String? projectName;
  String? projectCode;
  if (c.rawDetails != null) {
    projectName = c.rawDetails!['projectName']?.toString() ??
        c.rawDetails!['project_name']?.toString() ??
        (c.rawDetails!['project'] is Map ? c.rawDetails!['project']['name']?.toString() : null);
    projectCode = c.rawDetails!['projectCode']?.toString() ??
        c.rawDetails!['project_code']?.toString() ??
        (c.rawDetails!['project'] is Map ? c.rawDetails!['project']['code']?.toString() : null);
  }

  showAppModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      return Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(ctx).size.height * 0.90,
        ),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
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

            // Top Header: Chi tiết đơn & Status badge
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Chi tiết đơn',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: WebPalette.neutral900,
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (c.id.isNotEmpty)
                        ErpShareButton(
                        targets: [ErpShareTarget(label: 'share_link.label_request'.tr(), url: ErpShareLink.hrmRequest(c.id))],
                      ),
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
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            const Divider(height: 1, color: WebPalette.neutral100),

            // Scrollable Body
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 1. Kind Identity Banner
                    Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: kindBoxColor,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          alignment: Alignment.center,
                          child: Icon(kindIcon, size: 22, color: kindColor),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                displayTitle,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                  color: WebPalette.neutral900,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Row(
                                children: [
                                  const Text(
                                    'Mã đơn: ',
                                    style: TextStyle(fontSize: 12, color: WebPalette.neutral500),
                                  ),
                                  Text(
                                    displayCode,
                                    style: const TextStyle(
                                      fontFamily: 'monospace',
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      color: WebPalette.neutral700,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    const Divider(height: 1, color: WebPalette.neutral100),
                    const SizedBox(height: 10),

                    // 2. Field Details Grid (Matching Web DetailField 1:1)
                    _buildDetailField('Thời gian', displayPeriod),
                    _buildDetailField(c.kind == 'ot' ? 'Tổng thời gian làm thêm' : 'Thời lượng', displayDuration),
                    if (c.kind == 'ot')
                      Builder(builder: (_) {
                        final rawFrom = c.rawDetails?['fromAt']?.toString() ?? c.rawDetails?['from_at']?.toString();
                        final rawTo = c.rawDetails?['toAt']?.toString() ?? c.rawDetails?['to_at']?.toString();
                        final restText = formatNextDayRestLabel(
                          c.nextDayRest,
                          isOvernight: isOvernightIsoRange(rawFrom, rawTo),
                        );
                        if (restText == null) return const SizedBox.shrink();
                        return _buildDetailField('Sáng hôm sau', restText);
                      }),
                    if (c.groupRanges != null && c.groupRanges!.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: WebPalette.neutral50,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: WebPalette.neutral200),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  c.kind == 'ot' ? 'Số khoảng làm thêm' : 'Chi tiết các khoản nghỉ',
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: WebPalette.neutral800),
                                ),
                                Text(
                                  c.kind == 'ot' ? '${c.groupRanges!.length} khoảng' : '${c.groupRanges!.length} khoản',
                                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: WebPalette.info500),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            ...c.groupRanges!.asMap().entries.map((entry) {
                              final idx = entry.key;
                              final r = entry.value;
                              if (c.kind == 'ot') {
                                final row = formatCompactOtRange(r, fallbackNextDayRest: c.nextDayRest);
                                return Container(
                                  margin: EdgeInsets.only(top: idx > 0 ? 6 : 0),
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(color: WebPalette.neutral100),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Text('${row.dayLabel} • ${row.timeLabel}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: WebPalette.neutral800)),
                                          Text(row.hoursLabel, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: WebPalette.success600X059669)),
                                        ],
                                      ),
                                      if (row.nextDayRestLabel != null) ...[
                                        const SizedBox(height: 3),
                                        Text('Sáng hôm sau: ${row.nextDayRestLabel}', style: const TextStyle(fontSize: 11, color: WebPalette.neutral500)),
                                      ],
                                    ],
                                  ),
                                );
                              }
                              final periodStr = r.displayPeriod;
                              return Container(
                                margin: EdgeInsets.only(top: idx > 0 ? 6 : 0),
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: WebPalette.neutral100),
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text('Khoản ${idx + 1}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: WebPalette.neutral500)),
                                          const SizedBox(height: 2),
                                          Text(periodStr, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: WebPalette.neutral800)),
                                        ],
                                      ),
                                    ),
                                    Text(
                                      formatLeaveDuration(r.duration, c.leaveUnit),
                                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: WebPalette.success600X059669),
                                    ),
                                  ],
                                ),
                              );
                            }),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                    _buildDetailField('Lý do', c.reason),
                    _buildDetailField('Mô tả', c.description),
                    if (projectName != null && projectName.isNotEmpty)
                      _buildDetailField(
                        'Dự án liên quan',
                        projectCode != null && projectCode.isNotEmpty
                            ? '$projectName ($projectCode)'
                            : projectName,
                      ),
                    _buildDetailField(
                      'Người tạo',
                      '$creatorName${creatorCode.isNotEmpty ? ' ($creatorCode)' : ''}',
                      subtitle: creatorDept.isNotEmpty ? creatorDept : null,
                    ),
                    _buildDetailField('Ngày tạo', formattedCreatedAt),
                    if (c.rejectionReason != null && c.rejectionReason!.isNotEmpty)
                      _buildDetailField('Lý do từ chối', c.rejectionReason!, isDanger: true),

                    const SizedBox(height: 14),
                    const Divider(height: 1, color: WebPalette.neutral100),
                    const SizedBox(height: 14),

                    // 3. Quy trình phê duyệt (TIẾN ĐỘ QUY TRÌNH - Matching Web)
                    const Text(
                      'Quy trình phê duyệt',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      'TIẾN ĐỘ QUY TRÌNH',
                      style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: WebPalette.warning700Xb45309),
                    ),
                    const SizedBox(height: 10),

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
                          // Step 1: Nhân viên khởi tạo yêu cầu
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
                                      style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),

                          // Vertical Connector
                          Padding(
                            padding: const EdgeInsets.only(left: 10),
                            child: Container(
                              width: 1.5,
                              height: 20,
                              color: WebPalette.neutral300,
                            ),
                          ),

                          // Step 2: Người duyệt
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
                                      _resolveApproverName(c),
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
                                        fontSize: 11,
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
                    const Divider(height: 1, color: WebPalette.neutral100),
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

                    // 4. Trao đổi và ý kiến — Mục 3.2: luôn mở, không khoá theo trạng thái.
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

            // 5. Pinned Bottom Actions Bar
            Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: WebPalette.neutral100)),
              ),
              child: Row(
                children: [
                  if (c.status == 'PENDING') ...[
                    // Đơn vắng mặt chưa có luồng sửa (huỷ rồi tạo lại).
                    if (c.kind != 'absence') ...[
                    OutlinedButton(
                      onPressed: () {
                        final rootContext = context;
                        Navigator.pop(ctx);
                        showAppModalBottomSheet(
                          context: rootContext,
                          isScrollControlled: true,
                          backgroundColor: Colors.transparent,
                          builder: (_) => HrmRequestReviseSheet(
                            hrmService: HrmService(),
                            kind: (c.kind ?? '').isNotEmpty ? c.kind! : 'correction',
                            requestId: c.id,
                            isApprover: false,
                            initialFromAt: DateTime.tryParse(c.rawDetails?['fromAt']?.toString() ?? c.fromDate ?? ''),
                            initialToAt: DateTime.tryParse(c.rawDetails?['toAt']?.toString() ?? c.toDate ?? ''),
                            initialDescription: c.description != '—' ? c.description : null,
                            initialDestination: c.rawDetails?['destination']?.toString(),
                            initialLeaveTypeId: (c.rawDetails?['leaveTypeId'] ?? c.rawDetails?['leave_type_id'])?.toString(),
                            initialLeaveTypeName: c.leaveTypeName,
                            initialReasonId: (c.rawDetails?['reasonId'] ?? c.rawDetails?['reason_id'])?.toString(),
                            expectedUpdatedAt: c.updatedAt,
                            onSuccess: () {},
                            employeeId: c.employeeId,
                            initialDurationDays:
                                c.leaveUnit != 'HOURS' && (c.groupRanges?.length ?? 0) <= 1 ? c.duration : null,
                          ),
                        );
                      },
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: WebPalette.info200Xbfdbfe),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      child: const Text(
                        'Chỉnh sửa đơn',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: WebPalette.info500),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ],
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          Navigator.pop(ctx);
                          await onCancelRequest(c);
                        },
                        icon: const Icon(LucideIcons.circleX, size: 15, color: WebPalette.danger500),
                        label: const Text(
                          'Thu hồi đơn',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.bold,
                            color: WebPalette.danger500,
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: WebPalette.danger100Xfecdd3),
                          padding: const EdgeInsets.symmetric(vertical: 11),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () {
                        Navigator.pop(ctx);
                        showFullCorrectionDetailSheet(
                          context: context,
                          c: c,
                          displayTitle: displayTitle,
                          displayCode: displayCode,
                          displayPeriod: displayPeriod,
                          displayDuration: displayDuration,
                          creatorName: creatorName,
                          formattedCreatedAt: formattedCreatedAt,
                          approverName: _resolveApproverName(c),
                          statusLabel: statusLabel,
                          statusBg: statusBg,
                          statusBorder: statusBorder,
                          statusText: statusText,
                          onCancelRequest: onCancelRequest,
                        );
                      },
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: WebPalette.neutral300),
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      child: const Text(
                        'Chi tiết',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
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

Widget _buildDetailField(String label, String value, {String? subtitle, bool isDanger = false}) {
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 104,
          child: Text(
            label,
            style: const TextStyle(fontSize: 12, color: WebPalette.neutral500),
          ),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: isDanger ? WebPalette.danger500 : WebPalette.neutral900,
                ),
              ),
              if (subtitle != null && subtitle.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(fontSize: 11, color: WebPalette.neutral500),
                ),
              ],
            ],
          ),
        ),
      ],
    ),
  );
}
