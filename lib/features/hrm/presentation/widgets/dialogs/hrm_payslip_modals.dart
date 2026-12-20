import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../../attendance/data/services/hrm_attendance_service.dart';
import '../../../../../core/services/pdf_export_service.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../../../core/utils/payslip_view.dart';
import 'payslip_feedback_sheet.dart';
import '../components/payslip_penalty_events.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Reusable Modals for Payslip Breakdown and Employee Profile Corrections
class HrmPayslipModals {
  static final HrmAttendanceService _service = HrmAttendanceService();

  // ==========================================
  // 1. MODAL: CHI TIẾT PHIẾU LƯƠNG & BẢNG KÊ (Payslip Item Breakdown)
  // ==========================================
  static void showPayslipBreakdownSheet(
    BuildContext context,
    Map<String, dynamic> item, {
    Map<String, dynamic>? profile,
  }) {
    final snapshot = item['snapshotJson'] is Map<String, dynamic> ? item['snapshotJson'] as Map<String, dynamic> : <String, dynamic>{};
    final periodInfo = snapshot['period'] is Map<String, dynamic> ? snapshot['period'] as Map<String, dynamic> : <String, dynamic>{};
    final totalInfo = snapshot['total'] is Map<String, dynamic> ? snapshot['total'] as Map<String, dynamic> : <String, dynamic>{};
    final itemsList = snapshot['items'] is List ? snapshot['items'] as List : [];
    // Máy chủ mới gửi `lines` (tên khoản, số tiền, diễn giải): có thì hiện thay cho bảng kê từ snapshot.
    final lines = parsePayslipLines(item);
    // Phiếu điều chỉnh: tổng là số chênh lệch so với phiếu trước; số sau điều chỉnh ở `full_*`.
    final isAdjustment = isAdjustmentPayslip(item);
    final totals = PayslipTotals.of(item);
    _markViewed(item);

    final payslipNo = item['payslipNo'] ?? item['payslipNumber'] ?? item['payslip_number'] ?? 'PS-001';
    final periodCode = periodInfo['periodCode'] ?? periodInfo['code'] ?? item['periodCode'] ?? item['period_code'] ?? 'KY-LUONG';
    final fromDate = periodInfo['fromDate'] ?? periodInfo['from_date'] ?? item['from_date'] ?? '----';
    final toDate = periodInfo['toDate'] ?? periodInfo['to_date'] ?? item['to_date'] ?? '----';
    final netSalary = totalInfo['net_salary'] ?? item['netSalary'] ?? item['net_salary'] ?? 0;
    final grossSalary = totalInfo['gross_salary'] ?? item['baseSalary'] ?? item['base_salary'] ?? 0;

    showAppModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.88),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          children: [
            // Modal Handle
            Center(
              child: Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  color: WebPalette.neutral300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),

            // Modal Header
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('hrm_modals.payslip.chi_tiet_phieu_luong_payslip_no'.tr(args: {'payslip_no': payslipNo}), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: WebPalette.neutral900)),
                      const SizedBox(height: 2),
                      Text('hrm_modals.payslip.ky_period_code_from_date_to'.tr(args: {'period_code': periodCode, 'from_date': fromDate, 'to_date': toDate}), style: const TextStyle(fontSize: 11, color: WebPalette.neutral500)),
                      if (isAdjustment) ...[
                        const SizedBox(height: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: WebPalette.primary50,
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(color: WebPalette.primary400Xfcd34d),
                          ),
                          child: Text(
                            'hrm_modals.payslip.adjustment_badge'.tr(),
                            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: WebPalette.warning800X92400e),
                          ),
                        ),
                      ],
                    ],
                  ),
                  IconButton(
                    icon: const Icon(LucideIcons.x, size: 20, color: WebPalette.neutral500),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
            ),
            const Divider(color: WebPalette.neutral200, height: 1),

            // Scrollable Content
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Summary Banner
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: WebPalette.neutral900,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isAdjustment ? 'hrm_modals.payslip.adjustment_net_delta'.tr() : 'hrm_modals.payslip.thuc_linh_net'.tr(),
                                style: const TextStyle(fontSize: 11, color: WebPalette.neutral400, fontWeight: FontWeight.bold),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'hrm_modals.payslip.net_salary_d'.tr(args: {
                                  'net_salary': isAdjustment
                                      ? signedMoney(totals.net ?? 0, _formatCurrency)
                                      : _formatCurrency(netSalary),
                                }),
                                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: WebPalette.success500X10b981),
                              ),
                            ],
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                isAdjustment
                                    ? (totals.fullNet != null
                                        ? 'hrm_modals.payslip.adjustment_full_net'.tr()
                                        : 'hrm_modals.payslip.adjustment_gross_delta'.tr())
                                    : 'hrm_modals.payslip.tong_thu_nhap_gross'.tr(),
                                style: const TextStyle(fontSize: 10, color: WebPalette.neutral400),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'hrm_modals.payslip.gross_salary_d'.tr(args: {
                                  'gross_salary': !isAdjustment
                                      ? _formatCurrency(grossSalary)
                                      : totals.fullNet != null
                                          ? _formatCurrency(totals.fullNet)
                                          : signedMoney(totals.gross ?? 0, _formatCurrency),
                                }),
                                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.white),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    if (isAdjustment) ...[
                      const SizedBox(height: 8),
                      Text(
                        'hrm_modals.payslip.adjustment_note'.tr(),
                        style: const TextStyle(fontSize: 11, color: WebPalette.warning800X92400e, height: 1.35),
                      ),
                    ],
                    const SizedBox(height: 16),

                    // Section: Bảng kê chi tiết
                    Text('hrm_modals.payslip.bang_ke_thu_nhap_khau_tru'.tr(), style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: WebPalette.neutral600)),
                    const SizedBox(height: 8),

                    if (lines.isNotEmpty)
                      _buildPayslipLines(lines)
                    else if (itemsList.isEmpty)
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: WebPalette.neutral50,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: WebPalette.neutral200),
                        ),
                        child: Center(
                          child: Text('hrm_modals.payslip.chua_co_bang_ke_chi_tiet'.tr(), style: TextStyle(fontSize: 12, color: WebPalette.neutral400)),
                        ),
                      )
                    else
                      Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: WebPalette.neutral200),
                        ),
                        child: Column(
                          children: itemsList.map<Widget>((subItem) {
                            final name = subItem['item_name'] ?? subItem['name'] ?? 'hrm_modals.payslip.muc_luong'.tr();
                            final category = subItem['category'] ?? 'EARNING';
                            final amount = subItem['amount'] ?? 0;
                            final isDeduction = category.toString().toUpperCase().contains('DEDUCT') || name.toString().contains('BHXH') || name.toString().contains('Thuế') || name.toString().contains('Khấu trừ');

                            return Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              decoration: const BoxDecoration(
                                border: Border(bottom: BorderSide(color: WebPalette.neutral100)),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Row(
                                    children: [
                                      Icon(
                                        isDeduction ? LucideIcons.circleMinus : LucideIcons.circlePlus,
                                        size: 16,
                                        color: isDeduction ? WebPalette.danger500 : WebPalette.success600X059669,
                                      ),
                                      const SizedBox(width: 8),
                                      Text(name.toString(), style: const TextStyle(fontSize: 12, color: WebPalette.neutral700, fontWeight: FontWeight.w500)),
                                    ],
                                  ),
                                  Text(
                                    'hrm_modals.payslip.is_deduction_amount_d'.tr(args: {'is_deduction': isDeduction ? "-" : "+", 'amount': _formatCurrency(amount)}),
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      color: isDeduction ? WebPalette.danger500 : WebPalette.success600X059669,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                    const SizedBox(height: 20),
                  ],
                ),
              ),
            ),

            // Bottom Actions Bar
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: WebPalette.neutral200)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Trao đổi với nhân sự ngay trên phiếu (còn hạn gửi hoặc đã có trao đổi).
                  if (payslipFeedbackAvailable(item)) ...[
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: () => showPayslipFeedbackSheet(ctx, item),
                        icon: const Icon(LucideIcons.messageCircle, size: 16, color: WebPalette.info500),
                        label: Text(
                          ['payslip_feedback.button'.tr(), payslipFeedbackStatusText(item)].where((t) => t.isNotEmpty).join(' · '),
                          style: const TextStyle(color: WebPalette.info500, fontWeight: FontWeight.bold),
                        ),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          side: const BorderSide(color: WebPalette.info200Xbfdbfe),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () {
                            PdfExportService.exportPayslipPdf(
                              payslip: item,
                              employeeName: profile?['fullName']?.toString() ?? '—',
                              employeeCode: profile?['code']?.toString() ?? '—',
                              department: profile?['department']?.toString() ?? '—',
                              position: profile?['position']?.toString() ?? '—',
                            );
                          },
                          icon: const Icon(LucideIcons.fileText, size: 16),
                          label: Text('hrm_modals.payslip.in_xuat_pdf_phieu_luong'.tr()),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: WebPalette.neutral900,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      OutlinedButton(
                        onPressed: () => Navigator.pop(ctx),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                          side: const BorderSide(color: WebPalette.neutral300),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        child: Text('common.close'.tr(), style: TextStyle(color: WebPalette.neutral700, fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // 2. MODAL: ĐỀ NGHỊ CHỈNH SỬA THÔNG TIN CÁ NHÂN
  // ==========================================
  static void showProfileCorrectionDialog(
    BuildContext context, {
    required Map<String, dynamic>? profile,
    required Function(Map<String, String>) onSubmit,
  }) {
    String selectedField = 'Họ và tên';
    final currentValCtrl = TextEditingController(text: profile?['fullName']?.toString() ?? '');
    final newValCtrl = TextEditingController();
    final reasonCtrl = TextEditingController();
    bool isSubmitting = false;

    final fields = [
      'Họ và tên',
      'Ngày sinh',
      'Giới tính',
      'Số CCCD / CMND',
      'Ngày cấp CCCD',
      'Nơi cấp CCCD',
      'Quốc tịch / Dân tộc',
      'Tình trạng hôn nhân',
    ];
    final fieldKeys = <String, String>{
      'Họ và tên': 'hrm_modals.payslip.field_full_name',
      'Ngày sinh': 'hrm_modals.payslip.field_dob',
      'Giới tính': 'hrm_modals.payslip.field_gender',
      'Số CCCD / CMND': 'hrm_modals.payslip.field_id_number',
      'Ngày cấp CCCD': 'hrm_modals.payslip.field_id_issue_date',
      'Nơi cấp CCCD': 'hrm_modals.payslip.field_id_issue_place',
      'Quốc tịch / Dân tộc': 'hrm_modals.payslip.field_nationality_ethnicity',
      'Tình trạng hôn nhân': 'hrm_modals.payslip.field_marital_status',
    };

    showAppModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (modalCtx, setModalState) => Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          padding: EdgeInsets.only(
            left: 18,
            right: 18,
            top: 18,
            bottom: MediaQuery.of(modalCtx).viewInsets.bottom + 20,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: WebPalette.neutral100Xeff6ff,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Icon(LucideIcons.notebookPen, size: 20, color: WebPalette.info500),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'hrm_modals.payslip.de_nghi_chinh_sua_thong_tin'.tr(),
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                        ),
                      ],
                    ),
                    IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(LucideIcons.x, size: 20)),
                  ],
                ),
                const Divider(color: WebPalette.neutral200),
                const SizedBox(height: 8),

                // Field Selector
                Text('hrm_modals.payslip.truong_thong_tin_can_dieu_chinh'.tr(), style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: WebPalette.neutral600)),
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: WebPalette.neutral50,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: WebPalette.neutral200),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: selectedField,
                      isExpanded: true,
                      style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral900, fontWeight: FontWeight.w600),
                      items: fields.map((f) => DropdownMenuItem(value: f, child: Text(fieldKeys[f] != null ? fieldKeys[f]!.tr() : f))).toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setModalState(() {
                            selectedField = val;
                            if (val == 'Họ và tên') {
                              currentValCtrl.text = profile?['fullName']?.toString() ?? '';
                            } else if (val == 'Ngày sinh') {
                              currentValCtrl.text = profile?['dateOfBirth']?.toString() ?? '';
                            } else if (val == 'Giới tính') {
                              currentValCtrl.text = profile?['gender']?.toString() ?? 'Nam';
                            } else if (val == 'Số CCCD / CMND') {
                              currentValCtrl.text = profile?['idNumber']?.toString() ?? profile?['citizenIdNumber']?.toString() ?? '';
                            } else if (val == 'Tình trạng hôn nhân') {
                              currentValCtrl.text = profile?['maritalStatus']?.toString() ?? 'Độc thân';
                            } else {
                              currentValCtrl.text = '';
                            }
                          });
                        }
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 10),

                // Giá trị hiện tại
                _buildModalTextField(
                  label: 'hrm_modals.payslip.gia_tri_hien_tai'.tr(),
                  controller: currentValCtrl,
                  readOnly: true,
                ),
                const SizedBox(height: 10),

                // Giá trị mới đề xuất
                _buildModalTextField(
                  label: 'hrm_modals.payslip.gia_tri_moi_de_xuat'.tr(),
                  controller: newValCtrl,
                  hintText: 'hrm_modals.payslip.nhap_thong_tin_chinh_xac_can'.tr(),
                ),
                const SizedBox(height: 10),

                // Lý do điều chỉnh
                _buildModalTextField(
                  label: 'hrm_modals.payslip.ly_do_dieu_chinh'.tr(),
                  controller: reasonCtrl,
                  hintText: 'hrm_modals.payslip.vi_du_cap_nhat_theo_cccd'.tr(),
                ),
                const SizedBox(height: 18),

                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: isSubmitting
                        ? null
                        : () async {
                            if (newValCtrl.text.trim().isEmpty || reasonCtrl.text.trim().isEmpty) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text('hrm_modals.payslip.vui_long_nhap_gia_tri_moi'.tr()), behavior: SnackBarBehavior.floating),
                              );
                              return;
                            }
                            setModalState(() => isSubmitting = true);
                            final messenger = ScaffoldMessenger.of(context);
                            final today = DateFormat('yyyy-MM-dd').format(DateTime.now());
                            await _service.createCorrection(
                              requestDate: today,
                              newCheckInAt: '${today}T07:30:00',
                              newCheckOutAt: '${today}T17:00:00',
                              reason: '[Đính chính hồ sơ: $selectedField -> ${newValCtrl.text.trim()}] ${reasonCtrl.text.trim()}',
                            );

                            if (ctx.mounted) Navigator.pop(ctx);
                            onSubmit({
                              'field': selectedField,
                              'newValue': newValCtrl.text.trim(),
                              'reason': reasonCtrl.text.trim(),
                            });
                            messenger.showSnackBar(
                              SnackBar(
                                content: Text('hrm_modals.payslip.da_gui_de_nghi_chinh_sua'.tr()),
                                behavior: SnackBarBehavior.floating,
                                backgroundColor: WebPalette.success600X059669,
                              ),
                            );
                          },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: WebPalette.info500,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    child: Text(isSubmitting ? 'hrm_modals.payslip.dang_gui'.tr() : 'hrm_modals.payslip.gui_de_xuat_chinh_sua'.tr(), style: const TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static Widget _buildModalTextField({
    required String label,
    required TextEditingController controller,
    String? hintText,
    bool readOnly = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: WebPalette.neutral600)),
        const SizedBox(height: 4),
        TextField(
          controller: controller,
          readOnly: readOnly,
          style: TextStyle(fontSize: 12.5, color: readOnly ? WebPalette.neutral500 : WebPalette.neutral900),
          decoration: InputDecoration(
            hintText: hintText,
            hintStyle: const TextStyle(fontSize: 12, color: WebPalette.neutral400),
            filled: true,
            fillColor: readOnly ? WebPalette.neutral100 : WebPalette.neutral50,
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: WebPalette.neutral200)),
            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: WebPalette.neutral200)),
            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: WebPalette.info500)),
          ),
        ),
      ],
    );
  }

  /// Danh sách khoản của phiếu lương kèm diễn giải ngắn (`lines`).
  static Widget _buildPayslipLines(List<PayslipLine> lines) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: WebPalette.neutral200),
      ),
      child: Column(
        children: [
          for (final line in lines)
            if (line.change != null) _buildAdjustmentLine(line) else Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: WebPalette.neutral100)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Icon(
                      line.isDeduction ? LucideIcons.circleMinus : LucideIcons.circlePlus,
                      size: 16,
                      color: line.isDeduction ? WebPalette.danger500 : WebPalette.success600X059669,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          line.name,
                          style: const TextStyle(fontSize: 12, color: WebPalette.neutral700, fontWeight: FontWeight.w500),
                        ),
                        if (line.explanation != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            line.explanation!,
                            style: const TextStyle(fontSize: 10.5, color: WebPalette.neutral500, height: 1.3),
                          ),
                        ],
                        // Khoản phạt theo bậc: từng lần bị trừ (máy chủ cũ không gửi thì không hiện gì).
                        if (line.penaltyEvents.isNotEmpty) PayslipPenaltyEvents(events: line.penaltyEvents),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'hrm_modals.payslip.is_deduction_amount_d'.tr(args: {
                      'is_deduction': line.isDeduction ? '-' : '+',
                      'amount': _formatCurrency(line.amount.abs()),
                    }),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: line.isDeduction ? WebPalette.danger500 : WebPalette.success600X059669,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  /// Dòng của phiếu điều chỉnh: tăng/giảm so với phiếu trước, số chênh lệch có dấu.
  static Widget _buildAdjustmentLine(PayslipLine line) {
    final up = line.change == PayslipLineChange.increase;
    final color = up ? WebPalette.success600X059669 : WebPalette.danger500;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: WebPalette.neutral100)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(up ? LucideIcons.trendingUp : LucideIcons.trendingDown, size: 16, color: color),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(line.name, style: const TextStyle(fontSize: 12, color: WebPalette.neutral700, fontWeight: FontWeight.w500)),
                const SizedBox(height: 2),
                Text(
                  line.explanation ??
                      (up ? 'hrm_modals.payslip.adjustment_increase'.tr() : 'hrm_modals.payslip.adjustment_decrease'.tr()),
                  style: const TextStyle(fontSize: 10.5, color: WebPalette.neutral500, height: 1.3),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            'hrm_modals.payslip.net_salary_d'.tr(args: {'net_salary': signedMoney(line.signedDelta, _formatCurrency)}),
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: color),
          ),
        ],
      ),
    );
  }

  /// Đánh dấu phiếu đã xem (`POST my-payslips/:id/viewed`); lỗi thì bỏ qua.
  static void _markViewed(Map<String, dynamic> item) {
    final id = item['id']?.toString().trim() ?? '';
    final status = item['status']?.toString().toUpperCase();
    if (id.isEmpty || status == 'VIEWED' || status == 'DOWNLOADED') return;
    _service.markMyPayslipViewed(id).then((ok) {
      if (ok) item['status'] = 'VIEWED';
    }).catchError((_) {});
  }

  static String _formatCurrency(dynamic amount) {
    if (amount == null) return '0';
    final num? val = num.tryParse(amount.toString());
    if (val == null) return '0';
    return NumberFormat('#,###', 'vi_VN').format(val);
  }
}
