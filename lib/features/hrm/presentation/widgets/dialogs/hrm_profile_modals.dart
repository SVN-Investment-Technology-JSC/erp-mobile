import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'package:file_picker/file_picker.dart';
import '../components/hrm_employee_custody_section.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../data/models/hrm_models.dart';
import '../../../../attendance/data/services/hrm_attendance_service.dart';
import '../../../../../core/services/pdf_export_service.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../../../core/utils/money_input_formatter.dart';
import '../../../../../core/permissions/hrm_permissions.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

part 'hrm_profile_modals_forms.dart';
part 'hrm_profile_modals_contract_upload.dart';
part 'hrm_profile_modals_helpers.dart';

/// Reusable HRM Modals for Employee Profiles, Documents, Qualifications, Dependents, and Contracts
class HrmProfileModals {

  // ==========================================
  // 1. FULL EMPLOYEE PROFILE MODAL (8 Sections)
  // ==========================================
  static void showEmployeeDetailSheet(
    BuildContext context,
    HrmEmployeeItem emp, {
    VoidCallback? onRefresh,
  }) {
    final Map<String, String> uploadedDocs = {};
    final List<Map<String, dynamic>> qualifications = [];
    final List<Map<String, dynamic>> dependents = [];
    final List<Map<String, dynamic>> contracts = [];
    // Nút lập / ban hành / xoá hợp đồng theo quyền thật; người chỉ xem nhờ phạm vi nhánh (`hrm.contract`) chỉ xem
    // danh sách (máy chủ đã che lương).
    final canManageContracts = HrmCapabilities.instance.can('hrm.contract.manage');
    Map<String, dynamic>? reportingOverview;
    bool initialDataLoaded = false;
    String? feedbackMessage;
    bool feedbackIsError = false;

    showAppModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setSheetState) {
          if (!initialDataLoaded && emp.id.isNotEmpty) {
            initialDataLoaded = true;
            _service.getEmployeeContracts(emp.id).then((serverContracts) {
              setSheetState(() {
                contracts.clear();
                contracts.addAll(serverContracts);
              });
            });
            _service.getEmployeeDependents(emp.id).then((serverDependents) {
              setSheetState(() {
                dependents.clear();
                dependents.addAll(serverDependents);
              });
            });
            _service.getEmployeeReportingLines(emp.id).then((serverReporting) {
              if (serverReporting != null) {
                setSheetState(() {
                  reportingOverview = serverReporting;
                });
              }
            });
          }
          return Container(
          height: MediaQuery.of(context).size.height * 0.93,
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            children: [
              // Top Header Bar
              Container(
                padding: const EdgeInsets.fromLTRB(18, 14, 14, 12),
                decoration: const BoxDecoration(
                  border: Border(bottom: BorderSide(color: WebPalette.neutral200)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(
                                  color: WebPalette.neutral100Xeff6ff,
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(color: WebPalette.info200Xbfdbfe),
                                ),
                                child: Text(
                                  emp.code,
                                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: WebPalette.info600X1d4ed8),
                                ),
                              ),
                              const SizedBox(width: 8),
                              _buildStatusBadge(emp.status),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            emp.fullName,
                            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: WebPalette.neutral900),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${emp.position} • ${emp.department}',
                            style: const TextStyle(fontSize: 12, color: WebPalette.neutral500),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, size: 22, color: WebPalette.neutral500),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
              ),

              // Prominent In-Sheet Feedback Banner (Success / Error)
              if (feedbackMessage != null)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  color: feedbackIsError ? WebPalette.danger50Xfef2f2 : WebPalette.success50Xecfdf5,
                  child: Row(
                    children: [
                      Icon(
                        feedbackIsError ? Icons.error_outline : Icons.check_circle_outline,
                        color: feedbackIsError ? WebPalette.danger500 : WebPalette.success600X059669,
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          feedbackMessage!,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: feedbackIsError ? WebPalette.danger700X991b1b : WebPalette.success800X065f46,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

              // Scrollable Content
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Section 1: HỒ SƠ CÁ NHÂN
                      _buildSectionHeader(Icons.description_outlined, 'hrm_modals.profile.1_ho_so_ca_nhan'.tr()),
                      _buildSectionCard([
                        _buildDataRow('hrm_modals.profile.so_dien_thoai'.tr(), emp.phone.isNotEmpty ? emp.phone : '----'),
                        _buildDataRow('Email:', emp.email.isNotEmpty ? emp.email : '----'),
                        _buildDataRow('hrm_modals.profile.dob_gender'.tr(), '${emp.dateOfBirth ?? '----'} (${emp.genderLabel})'),
                        _buildDataRow('hrm_modals.profile.so_cccd_ho_chieu'.tr(), emp.identityCardNumber ?? 'hrm_modals.profile.chua_cap_nhat'.tr()),
                        _buildDataRow('hrm_modals.profile.tinh_trang_hon_nhan'.tr(), emp.maritalStatusLabel),
                        _buildDataRow('hrm_modals.profile.nationality_ethnicity'.tr(), '${emp.nationality ?? 'hrm_modals.profile.vietnam'.tr()} / ${emp.ethnicity ?? 'hrm_modals.profile.kinh'.tr()}'),
                        _buildDataRow('hrm_modals.profile.birthplace_hometown'.tr(), '${emp.placeOfBirth ?? '----'} (${'hrm_modals.profile.hometown_label'.tr()}: ${emp.hometown ?? '----'})'),
                        _buildDataRow('hrm_modals.profile.dia_chi_thuong_tru'.tr(), emp.permanentAddress ?? '----', isLast: true),
                      ]),
                      const SizedBox(height: 14),

                      // Section 2: LIÊN HỆ KHẨN CẤP
                      _buildSectionHeader(Icons.favorite_border_rounded, 'hrm_modals.profile.2_lien_he_khan_cap'.tr()),
                      _buildSectionCard([
                        _buildDataRow('hrm_modals.profile.nguoi_lien_he'.tr(), emp.emergencyContactName ?? 'hrm_modals.profile.chua_thiet_lap'.tr()),
                        _buildDataRow('hrm_modals.profile.moi_quan_he'.tr(), emp.emergencyContactRelationship ?? '----'),
                        _buildDataRow('hrm_modals.profile.so_dien_thoai_lien_he'.tr(), emp.emergencyContactPhone ?? '----', isLast: true),
                      ]),
                      const SizedBox(height: 14),

                      // Section 3: QUAN HỆ LAO ĐỘNG
                      _buildSectionHeader(Icons.business_center_outlined, 'hrm_modals.profile.3_quan_he_lao_dong'.tr()),
                      _buildSectionCard([
                        _buildDataRow('hrm_modals.profile.ngay_gia_nhap'.tr(), _formatDate(emp.joinDate)),
                        _buildDataRow('hrm_modals.profile.hop_dong'.tr(), emp.contractType ?? 'hrm_modals.profile.chinh_thuc'.tr(), valueColor: WebPalette.success600X059669),
                        _buildDataRow(
                          'hrm_modals.profile.trang_thai_hien_tai'.tr(),
                          '',
                          customValueWidget: _buildStatusBadge(emp.status),
                          isLast: true,
                        ),
                      ]),
                      const SizedBox(height: 14),

                      // Section 4: TÀI CHÍNH NHÂN SỰ & THUẾ
                      _buildSectionHeader(Icons.account_balance_wallet_outlined, 'hrm_modals.profile.4_tai_chinh_nhan_su_thue'.tr()),
                      _buildSectionCard([
                        _buildDataRow('hrm_modals.profile.ma_so_thue_tncn'.tr(), emp.taxCode ?? 'hrm_modals.profile.chua_cap_nhat'.tr()),
                        _buildDataRow('hrm_modals.profile.so_tai_khoan_nhan_luong'.tr(), emp.bankAccountNumber ?? 'hrm_modals.profile.chua_lien_ket'.tr(), valueColor: WebPalette.info500),
                        _buildDataRow('hrm_modals.profile.ngan_hang_thu_huong'.tr(), emp.bankName ?? '----'),
                        _buildDataRow(
                          'hrm_modals.profile.quan_ly_truc_tiep'.tr(),
                          '',
                          customValueWidget: Builder(
                            builder: (context) {
                              final mgr = reportingOverview?['manager'];
                              final mgrName = mgr?['name']?.toString() ?? (emp.department.isNotEmpty ? 'hrm_modals.profile.chua_chi_dinh'.tr() : 'hrm_modals.profile.chua_co'.tr());
                              final mgrTitle = mgr?['title']?.toString();
                              final mgrCode = mgr?['code']?.toString();
                              final isCore = mgr?['source'] == 'CORE_POSITION';

                              return Row(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            mgrName,
                                            style: const TextStyle(fontSize: 12, color: WebPalette.neutral900, fontWeight: FontWeight.bold),
                                          ),
                                          if (mgrCode != null && mgrCode.isNotEmpty) ...[
                                            const SizedBox(width: 4),
                                            Text('($mgrCode)', style: const TextStyle(fontSize: 10.5, color: WebPalette.neutral500)),
                                          ],
                                        ],
                                      ),
                                      if (mgrTitle != null && mgrTitle.isNotEmpty)
                                        Text(
                                          mgrTitle,
                                          style: const TextStyle(fontSize: 10, color: WebPalette.neutral500, fontStyle: FontStyle.italic),
                                        ),
                                    ],
                                  ),
                                  if (isCore) ...[
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                      decoration: BoxDecoration(
                                        color: WebPalette.neutral100Xf0fdf4,
                                        borderRadius: BorderRadius.circular(4),
                                        border: Border.all(color: WebPalette.success100Xbbf7d0),
                                      ),
                                      child: Text('hrm_modals.profile.so_do_core'.tr(), style: TextStyle(fontSize: 9, color: WebPalette.success600X15803d, fontWeight: FontWeight.bold)),
                                    ),
                                  ],
                                ],
                              );
                            },
                          ),
                        ),
                        _buildDataRow('hrm_modals.profile.declared_dependents'.tr(), 'hrm_modals.profile.dependents_count'.tr(args: {'count': dependents.length}), isLast: true),
                      ]),
                      const SizedBox(height: 16),

                      // Section 5: Ảnh và giấy tờ
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: WebPalette.neutral200),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('hrm_modals.profile.anh_va_giay_to'.tr(), style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold, color: WebPalette.neutral900)),
                            const SizedBox(height: 2),
                            Text('hrm_modals.profile.cccd_la_bat_buoc_bang_cap'.tr(), style: TextStyle(fontSize: 11, color: WebPalette.neutral500)),
                            const SizedBox(height: 10),

                            // Warning Banner
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: WebPalette.primary50,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: WebPalette.primary300Xfde68a),
                              ),
                              child: Row(
                                children: [
                                  Icon(Icons.warning_amber_rounded, size: 16, color: WebPalette.warning600Xd97706),
                                  SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'hrm_modals.profile.ho_so_chua_du_giay_to'.tr(),
                                      style: TextStyle(fontSize: 10.5, color: WebPalette.warning800X92400e, height: 1.3),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),

                            // 3 Upload Boxes
                            Row(
                              children: [
                                Expanded(
                                  child: _buildDocUploadBox(
                                    title: 'hrm_modals.profile.anh_the'.tr(),
                                    isRequired: false,
                                    uploadedFileName: uploadedDocs['avatar'],
                                    onTap: () {
                                      showUploadDocumentModal(
                                        context,
                                        title: 'hrm_modals.profile.anh_the_ho_so'.tr(),
                                        docType: 'AVATAR',
                                        employeeId: emp.id,
                                        onUploaded: (name) {
                                          setSheetState(() => uploadedDocs['avatar'] = name);
                                        },
                                      );
                                    },
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: _buildDocUploadBox(
                                    title: 'hrm_modals.profile.cccd_mat_truoc'.tr(),
                                    isRequired: true,
                                    uploadedFileName: uploadedDocs['cccd_front'],
                                    onTap: () {
                                      showUploadDocumentModal(
                                        context,
                                        title: 'hrm_modals.profile.cccd_mat_truoc'.tr(),
                                        docType: 'CCCD_FRONT',
                                        employeeId: emp.id,
                                        onUploaded: (name) {
                                          setSheetState(() => uploadedDocs['cccd_front'] = name);
                                        },
                                      );
                                    },
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: _buildDocUploadBox(
                                    title: 'hrm_modals.profile.cccd_mat_sau'.tr(),
                                    isRequired: true,
                                    uploadedFileName: uploadedDocs['cccd_back'],
                                    onTap: () {
                                      showUploadDocumentModal(
                                        context,
                                        title: 'hrm_modals.profile.cccd_mat_sau'.tr(),
                                        docType: 'CCCD_BACK',
                                        employeeId: emp.id,
                                        onUploaded: (name) {
                                          setSheetState(() => uploadedDocs['cccd_back'] = name);
                                        },
                                      );
                                    },
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Text('hrm_modals.profile.ngay_het_han_cccd_khong_ghi'.tr(), style: TextStyle(fontSize: 11, color: WebPalette.neutral600)),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),

                      // Section 6: BẰNG CẤP VÀ CHỨNG CHỈ (Dùng form modal chuẩn của Profile)
                      _buildInteractiveTableSection(
                        title: 'hrm_modals.profile.bang_cap_va_chung_chi'.tr(),
                        actionLabel: 'hrm_modals.profile.them'.tr(),
                        columns: ['hrm_modals.profile.loai'.tr(), 'hrm_modals.profile.ten_bang_chung_chi'.tr(), 'common.actions'.tr()],
                        items: qualifications.map((q) => [q['typeName']?.toString() ?? q['type']?.toString() ?? '', q['name']?.toString() ?? '']).toList(),
                        emptyMessage: 'hrm_modals.profile.chua_co_bang_cap_chung_chi'.tr(),
                        onAction: () {
                          showAddQualificationModal(
                            context,
                            employeeId: emp.id,
                            onAdded: (item) {
                              setSheetState(() => qualifications.add(item));
                            },
                          );
                        },
                        onDelete: (idx) {
                          setSheetState(() => qualifications.removeAt(idx));
                        },
                      ),
                      const SizedBox(height: 14),

                      // Section 7: NGƯỜI THÂN VÀ GIA ĐÌNH (Dùng form modal chuẩn của Profile)
                      _buildInteractiveTableSection(
                        title: 'hrm_modals.profile.nguoi_than_va_gia_dinh'.tr(),
                        subtitle: 'hrm_modals.profile.thong_tin_tu_khai_giam_tru'.tr(),
                        actionLabel: 'hrm_modals.profile.them_nguoi_than'.tr(),
                        columns: ['hrm_modals.profile.ho_ten'.tr(), 'hrm_modals.profile.quan_he'.tr(), 'common.actions'.tr()],
                        items: dependents.map((d) => [d['fullName']?.toString() ?? d['name']?.toString() ?? '', d['relationship']?.toString() ?? '']).toList(),
                        emptyMessage: 'hrm_modals.profile.chua_co_thong_tin_nguoi_than'.tr(),
                        onAction: () {
                          showAddDependentModal(
                            context,
                            employeeId: emp.id,
                            onAdded: (item) async {
                              setSheetState(() {
                                feedbackMessage = 'hrm_modals.profile.da_them_nguoi_than_thanh_cong'.tr();
                                feedbackIsError = false;
                              });
                              final fresh = await _service.getEmployeeDependents(emp.id);
                              setSheetState(() {
                                dependents.clear();
                                dependents.addAll(fresh);
                              });
                              Future.delayed(const Duration(seconds: 4), () {
                                if (context.mounted) setSheetState(() => feedbackMessage = null);
                              });
                            },
                          );
                        },
                        onDelete: (idx) async {
                          final item = dependents[idx];
                          final id = item['id']?.toString();
                          if (id != null && id.isNotEmpty) {
                            final ok = await _service.deleteEmployeeDependent(emp.id, id);
                            setSheetState(() {
                              feedbackMessage = ok ? 'hrm_modals.profile.da_xoa_nguoi_than_thanh_cong'.tr() : 'hrm_modals.profile.xoa_nguoi_than_that_bai'.tr();
                              feedbackIsError = !ok;
                            });
                            final fresh = await _service.getEmployeeDependents(emp.id);
                            setSheetState(() {
                              dependents.clear();
                              dependents.addAll(fresh);
                            });
                            Future.delayed(const Duration(seconds: 4), () {
                              if (context.mounted) setSheetState(() => feedbackMessage = null);
                            });
                          }
                        },
                      ),
                      const SizedBox(height: 14),

                      // Section 8: HỢP ĐỒNG VÀ PHỤ LỤC (Full Lifecycle: DRAFT, ACTIVATE, DELETE)
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: WebPalette.neutral200),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text('hrm_modals.profile.hop_dong_va_phu_luc'.tr(), style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: WebPalette.neutral900)),
                                      SizedBox(height: 2),
                                      Text('hrm_modals.profile.luu_ho_so_ky_ket_va'.tr(), style: TextStyle(fontSize: 10, color: WebPalette.neutral500)),
                                    ],
                                  ),
                                ),
                                if (canManageContracts) ElevatedButton(
                                  onPressed: () {
                                    showCreateContractModal(
                                      context,
                                      employeeId: emp.id,
                                      defaultEmpName: emp.fullName,
                                      defaultEmpCode: emp.code,
                                      onCreated: (item) async {
                                        final code = item['contractCode']?.toString() ?? item['code']?.toString() ?? '';
                                        setSheetState(() {
                                          feedbackMessage = 'hrm_modals.profile.da_tao_hop_dong_nhap_code'.tr(args: {'code': code});
                                          feedbackIsError = false;
                                        });
                                        final fresh = await _service.getEmployeeContracts(emp.id);
                                        setSheetState(() {
                                          contracts.clear();
                                          contracts.addAll(fresh);
                                        });
                                        Future.delayed(const Duration(seconds: 4), () {
                                          if (context.mounted) setSheetState(() => feedbackMessage = null);
                                        });
                                      },
                                    );
                                  },
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: WebPalette.info500,
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                    minimumSize: const Size(0, 28),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                                    elevation: 0,
                                  ),
                                  child: Text('hrm_modals.profile.tao_hop_dong_nhap'.tr(), style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold)),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            if (contracts.isEmpty)
                              Padding(
                                padding: EdgeInsets.symmetric(vertical: 14),
                                child: Center(
                                  child: Text('hrm_modals.profile.chua_co_hop_dong'.tr(), style: TextStyle(fontSize: 11, color: WebPalette.neutral400)),
                                ),
                              )
                            else
                              ListView.separated(
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                itemCount: contracts.length,
                                separatorBuilder: (_, _) => const SizedBox(height: 8),
                                itemBuilder: (context, idx) {
                                  final c = contracts[idx];
                                  final code = c['contractCode']?.toString() ?? c['code']?.toString() ?? '--';
                                  final status = c['status']?.toString() ?? 'DRAFT';
                                  final rawType = c['contractType']?.toString() ?? c['type']?.toString() ?? '';
                                  final typeLabel = rawType == 'DEFINITE'
                                      ? 'hrm_modals.profile.xac_dinh_thoi_han'.tr()
                                      : rawType == 'INDEFINITE'
                                          ? 'hrm_modals.profile.khong_thoi_han'.tr()
                                          : rawType == 'PROBATION'
                                              ? 'hrm_modals.profile.thu_viec'.tr()
                                              : rawType == 'AMENDMENT'
                                                  ? 'hrm_modals.profile.phu_luc'.tr()
                                                  : (rawType.isNotEmpty ? rawType : 'hrm_modals.profile.xac_dinh_thoi_han'.tr());
                                  final from = c['effectiveFrom']?.toString() ?? '';
                                  final to = c['effectiveTo']?.toString() ?? '';
                                  final range = from.isNotEmpty ? (to.isNotEmpty ? '$from ~ $to' : 'hrm_modals.profile.tu_from'.tr(args: {'from': from})) : '';
                                  final id = c['id']?.toString() ?? '';
                                  final updatedAt = c['updatedAt']?.toString() ?? '';

                                  final isDraft = status == 'DRAFT';
                                  final isActive = status == 'ACTIVE';

                                  return Container(
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      color: isDraft ? WebPalette.primary50 : WebPalette.neutral50,
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: isDraft ? WebPalette.primary300Xfde68a : WebPalette.neutral200,
                                      ),
                                    ),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                          children: [
                                            Expanded(
                                              child: Row(
                                                children: [
                                                  Text(
                                                    code,
                                                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                                                  ),
                                                  const SizedBox(width: 8),
                                                  Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                    decoration: BoxDecoration(
                                                      color: isActive
                                                          ? WebPalette.success50Xdcfce7
                                                          : isDraft
                                                              ? WebPalette.primary100Xfef3c7
                                                              : WebPalette.neutral100,
                                                      borderRadius: BorderRadius.circular(4),
                                                      border: Border.all(
                                                        color: isActive
                                                            ? WebPalette.success300X86efac
                                                            : isDraft
                                                                ? WebPalette.primary400Xfcd34d
                                                                : WebPalette.neutral300,
                                                      ),
                                                    ),
                                                    child: Text(
                                                      isActive
                                                          ? 'hrm_modals.profile.da_ban_hanh'.tr()
                                                          : isDraft
                                                              ? 'hrm_modals.profile.nhap'.tr()
                                                              : status,
                                                      style: TextStyle(
                                                        fontSize: 9.5,
                                                        fontWeight: FontWeight.bold,
                                                        color: isActive
                                                            ? WebPalette.success600X15803d
                                                            : isDraft
                                                                ? WebPalette.warning700Xb45309
                                                                : WebPalette.neutral600,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            // Action Buttons
                                            if (isDraft && canManageContracts) ...[
                                              InkWell(
                                                onTap: () async {
                                                  final confirm = await showDialog<bool>(
                                                    context: context,
                                                    builder: (dCtx) => AlertDialog(
                                                      title: Text('hrm_modals.profile.ban_hanh_hop_dong'.tr(), style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                                                      content: Text('hrm_modals.profile.xac_nhan_ban_hanh_hop_dong'.tr(args: {'code': code})),
                                                      actions: [
                                                        TextButton(onPressed: () => Navigator.pop(dCtx, false), child: Text('common.cancel'.tr())),
                                                        ElevatedButton(
                                                          style: ElevatedButton.styleFrom(backgroundColor: WebPalette.success600X059669, foregroundColor: Colors.white),
                                                          onPressed: () => Navigator.pop(dCtx, true),
                                                          child: Text('hrm_modals.profile.ban_hanh'.tr(), style: TextStyle(color: Colors.white)),
                                                        ),
                                                      ],
                                                    ),
                                                  );
                                                  if (confirm == true && id.isNotEmpty) {
                                                    final res = await _service.activateEmployeeContract(id, expectedUpdatedAt: updatedAt);
                                                    final ok = res['success'] == true;
                                                    setSheetState(() {
                                                      feedbackMessage = ok
                                                          ? 'hrm_modals.profile.da_ban_hanh_hop_dong_code'.tr(args: {'code': code})
                                                          : (res['message']?.toString() ?? 'hrm_modals.profile.ban_hanh_that_bai'.tr());
                                                      feedbackIsError = !ok;
                                                    });
                                                    final fresh = await _service.getEmployeeContracts(emp.id);
                                                    setSheetState(() {
                                                      contracts.clear();
                                                      contracts.addAll(fresh);
                                                    });
                                                    Future.delayed(const Duration(seconds: 4), () {
                                                      if (context.mounted) setSheetState(() => feedbackMessage = null);
                                                    });
                                                  }
                                                },
                                                borderRadius: BorderRadius.circular(4),
                                                child: Container(
                                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                                  decoration: BoxDecoration(
                                                    color: WebPalette.success50Xdcfce7,
                                                    borderRadius: BorderRadius.circular(4),
                                                    border: Border.all(color: WebPalette.success300X86efac),
                                                  ),
                                                  child: Row(
                                                    mainAxisSize: MainAxisSize.min,
                                                    children: [
                                                      Icon(Icons.check_circle_outline, size: 12, color: WebPalette.success600X15803d),
                                                      SizedBox(width: 4),
                                                      Text('hrm_modals.profile.ban_hanh'.tr(), style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: WebPalette.success600X15803d)),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 6),
                                              InkWell(
                                                onTap: () async {
                                                  final confirm = await showDialog<bool>(
                                                    context: context,
                                                    builder: (dCtx) => AlertDialog(
                                                      title: Text('hrm_modals.profile.xoa_hop_dong_nhap'.tr(), style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                                                      content: Text('hrm_modals.profile.xac_nhan_xoa_hop_dong_nhap'.tr(args: {'code': code})),
                                                      actions: [
                                                        TextButton(onPressed: () => Navigator.pop(dCtx, false), child: Text('common.cancel'.tr())),
                                                        ElevatedButton(
                                                          style: ElevatedButton.styleFrom(backgroundColor: WebPalette.danger500, foregroundColor: Colors.white),
                                                          onPressed: () => Navigator.pop(dCtx, true),
                                                          child: Text('common.delete'.tr(), style: TextStyle(color: Colors.white)),
                                                        ),
                                                      ],
                                                    ),
                                                  );
                                                  if (confirm == true && id.isNotEmpty) {
                                                    final ok = await _service.deleteEmployeeContract(id, expectedUpdatedAt: updatedAt);
                                                    setSheetState(() {
                                                      feedbackMessage = ok ? 'hrm_modals.profile.da_xoa_hop_dong_code_thanh'.tr(args: {'code': code}) : 'hrm_modals.profile.xoa_hop_dong_that_bai'.tr();
                                                      feedbackIsError = !ok;
                                                    });
                                                    final fresh = await _service.getEmployeeContracts(emp.id);
                                                    setSheetState(() {
                                                      contracts.clear();
                                                      contracts.addAll(fresh);
                                                    });
                                                    Future.delayed(const Duration(seconds: 4), () {
                                                      if (context.mounted) setSheetState(() => feedbackMessage = null);
                                                    });
                                                  }
                                                },
                                                borderRadius: BorderRadius.circular(4),
                                                child: Container(
                                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                                                  decoration: BoxDecoration(
                                                    color: WebPalette.danger50Xfee2e2,
                                                    borderRadius: BorderRadius.circular(4),
                                                    border: Border.all(color: WebPalette.danger100Xfecaca),
                                                  ),
                                                  child: const Icon(Icons.delete_outline, size: 14, color: WebPalette.danger500),
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                        const SizedBox(height: 6),
                                        Row(
                                          children: [
                                            Text(typeLabel, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: WebPalette.neutral700)),
                                            if (range.isNotEmpty) ...[
                                              const SizedBox(width: 8),
                                              const Text('•', style: TextStyle(fontSize: 10, color: WebPalette.neutral400)),
                                              const SizedBox(width: 8),
                                              Text(range, style: const TextStyle(fontSize: 10.5, color: WebPalette.neutral500)),
                                            ],
                                          ],
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),

                      // Section 9: VẬT TƯ & TÀI SẢN CẤP PHÁT (Đồng bộ 1:1 Web HrmCustodyPanel)
                      HrmEmployeeCustodySection(
                        employeeId: emp.id,
                        employeeName: emp.fullName,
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
                child: Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () {
                          PdfExportService.exportProfilePdf(
                            profile: {
                              'phone': emp.phone,
                              'contractType': emp.contractType,
                              'joinDate': _formatDate(emp.joinDate),
                            },
                            employeeName: emp.fullName,
                            employeeCode: emp.code,
                            userEmail: emp.email,
                            department: emp.department,
                            position: emp.position,
                            statusLabel: emp.status,
                            qualifications: qualifications,
                            dependents: dependents,
                          );
                        },
                        icon: const Icon(Icons.picture_as_pdf_outlined, size: 16),
                        label: Text('hrm_modals.profile.in_xuat_pdf_ho_so'.tr()),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: WebPalette.neutral900,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          elevation: 0,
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
                      child: Text('hrm_modals.profile.dong_ho_so'.tr(), style: TextStyle(color: WebPalette.neutral700, fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
}

  static void showAddQualificationModal(
    BuildContext context, {
    String? employeeId,
    Map<String, dynamic>? editItem,
    int? editIndex,
    required Function(Map<String, dynamic>) onAdded,
  }) {
    _showAddQualificationModal(
      context,
      employeeId: employeeId,
      editItem: editItem,
      editIndex: editIndex,
      onAdded: onAdded,
    );
  }

  static void showAddDependentModal(
    BuildContext context, {
    String? employeeId,
    required Function(Map<String, dynamic>) onAdded,
  }) {
    _showAddDependentModal(context, employeeId: employeeId, onAdded: onAdded);
  }

  static void showCreateContractModal(
    BuildContext context, {
    String? employeeId,
    String? defaultEmpName,
    String? defaultEmpCode,
    required Function(Map<String, dynamic>) onCreated,
  }) {
    _showCreateContractModal(
      context,
      employeeId: employeeId,
      defaultEmpName: defaultEmpName,
      defaultEmpCode: defaultEmpCode,
      onCreated: onCreated,
    );
  }

  static void showUploadDocumentModal(
    BuildContext context, {
    required String title,
    required String docType,
    String? employeeId,
    required Function(String fileName) onUploaded,
  }) {
    _showUploadDocumentModal(
      context,
      title: title,
      docType: docType,
      employeeId: employeeId,
      onUploaded: onUploaded,
    );
  }
}
