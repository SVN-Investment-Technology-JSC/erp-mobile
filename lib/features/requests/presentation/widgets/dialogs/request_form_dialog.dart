import 'package:power_quality_analysis/shared/utils/search_match.dart';
import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import '../../../../attendance/data/models/hrm_attendance_models.dart';
import '../../../../workspace/data/models/workspace_models.dart';
import '../../../../workspace/domain/workspace_search.dart';
import '../../../../attendance/data/services/hrm_attendance_service.dart';
import '../../../../attendance/data/services/linkable_projects.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../../../core/utils/error_handler.dart';
import 'proxy_request_dialog.dart';
import '../../../../hrm/absence/presentation/absence_request_sheet.dart';
import '../../../domain/request_group_logic.dart';
import '../../../domain/leave_fund_preview.dart';
import '../components/leave_fund_summary.dart';
import '../../../../../core/theme/text_scale.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

part 'request_form_dialog_models.dart';
part 'request_form_dialog_leave_overtime_forms.dart';
part 'request_form_dialog_trip_correction_forms.dart';
part 'request_form_dialog_selectors.dart';
part 'request_form_dialog_pickers.dart';

/// Mở form tạo đơn; trả về đơn vừa gửi (nhiều khoảng thời gian là đơn cuối cùng), null khi đóng không gửi.
Future<AttendanceCorrection?> showCorrectionFormDialog({
  required BuildContext context,
  required HrmAttendanceService service,
  AttendanceRecord? item,
  String? initialType,
  AttendanceCorrection? draftItem,
  AttendanceContext? attendanceContext,
  List<LeaveType> availableLeaveTypes = const [],
  RequestFormPrefill? prefill,
  bool allowProxyTab = false,
  List<String> allowedProxyKinds = const ['leave', 'ot', 'business_trip', 'correction'],
  List<Map<String, dynamic>> customRequestTypes = const [],
  ValueChanged<Map<String, dynamic>>? onSelectCustomRequestType,

  /// Mở biểu mẫu đơn vắng mặt riêng (từ ô "Loại đơn" hoặc luồng tạo đơn hộ).
  void Function({AbsenceProxyTarget? proxy})? onOpenAbsence,
  int initialFormTab = 0,
  VoidCallback? onProxySuccess,
  required Future<void> Function(AttendanceCorrection draft) onSaveDraft,
  required Future<void> Function(AttendanceCorrection? deletedDraft) onSubmitSuccess,
}) {
  String selectedCategoryKey = _normalizeRequestKey(initialType);
  int formModeTab = allowProxyTab ? initialFormTab.clamp(0, 1) : 0;
  ProxyRequestSelection? activeProxy;

  // Parse draft or item
  String initialReason = '';
  if (draftItem != null) {
    initialReason = draftItem.reason;
    final match = RegExp(r'^\[(.*?)\]').firstMatch(draftItem.reason);
    if (match != null) {
      final tag = match.group(1)!;
      initialReason = draftItem.reason.substring(match.end).trim();
      selectedCategoryKey = _normalizeRequestKey(tag);
    } else if (draftItem.leaveTypeName != null && draftItem.leaveTypeName!.isNotEmpty) {
      selectedCategoryKey = _normalizeRequestKey(draftItem.leaveTypeName);
    }
  } else if (item != null) {
    selectedCategoryKey = 'correction';
  }

  final now = DateTime.now();
  final initialFromDate = DateTime(now.year, now.month, now.day);
  final initialToDate = DateTime(now.year, now.month, now.day);

  // List of leave intervals (cho phép thêm nhiều khoảng nghỉ)
  final leaveIntervals = <TimeInterval>[
    TimeInterval(
      fromDate: initialFromDate,
      toDate: initialToDate,
      fromTime: const TimeOfDay(hour: 7, minute: 30),
      toTime: const TimeOfDay(hour: 17, minute: 0),
      kind: 'leave',
    ),
  ];

  // List of OT intervals
  final otIntervals = <TimeInterval>[
    TimeInterval(
      fromDate: initialFromDate,
      toDate: initialToDate,
      fromTime: const TimeOfDay(hour: 17, minute: 30),
      toTime: const TimeOfDay(hour: 20, minute: 30),
      kind: 'ot',
    ),
  ];

  // List of Business trip intervals
  final tripIntervals = <TimeInterval>[
    TimeInterval(
      fromDate: initialFromDate,
      toDate: initialToDate,
      fromTime: const TimeOfDay(hour: 7, minute: 30),
      toTime: const TimeOfDay(hour: 17, minute: 0),
      kind: 'business_trip',
    ),
  ];

  // Form specific state
  HrmRequestReason? selectedLeaveReason;
  HrmRequestReason? selectedOtReason;
  HrmRequestReason? selectedTripReason;
  HrmRequestReason? selectedCorrectionReason;

  List<HrmRequestReason> otReasons = List.from(kDefaultOtReasons);
  List<HrmRequestReason> tripReasons = List.from(kDefaultTripReasons);
  List<HrmRequestReason> correctionReasons = List.from(kDefaultCorrectionReasons);
  bool didFetchServerReasons = false;

  final descController = TextEditingController(text: initialReason);

  // Specific fields for Business Trip
  String tripScope = 'Công tác trong nước (Nội địa)';
  final tripLocationCtrl = TextEditingController();
  final tripDeptCtrl = TextEditingController();
  String tripTransport = 'Không cần phương tiện';
  String tripExternalVehicle = 'Taxi hoặc xe ngoài';
  ProjectItem? selectedTripProject;

  // Specific fields for OT
  String otNextDayRest = 'NONE';
  ProjectItem? selectedOtProject;
  List<ProjectItem> linkableProjects = [];

  // Specific fields for Attendance Correction
  DateTime correctionDate = DateTime(now.year, now.month, now.day);
  String correctionTimeType = 'Giờ vào'; // 'Giờ vào' | 'Giờ ra'
  TimeOfDay correctionTime = const TimeOfDay(hour: 7, minute: 30);
  if (item != null) {
    correctionDate = DateTime.tryParse(item.workDate) ?? DateTime(now.year, now.month, now.day);
    if (item.firstCheckInAt != null && item.lastCheckOutAt == null) {
      correctionTimeType = 'Giờ ra';
      correctionTime = const TimeOfDay(hour: 17, minute: 0);
    } else if (item.firstCheckInAt == null && item.lastCheckOutAt != null) {
      correctionTimeType = 'Giờ vào';
      correctionTime = const TimeOfDay(hour: 7, minute: 30);
    }
  } else if (draftItem != null) {
    if (draftItem.newCheckOutAt != null) {
      correctionTimeType = 'Giờ ra';
      final parsed = DateTime.tryParse(draftItem.newCheckOutAt!)?.toLocal();
      if (parsed != null) {
        correctionDate = DateTime(parsed.year, parsed.month, parsed.day);
        correctionTime = TimeOfDay(hour: parsed.hour, minute: parsed.minute);
      }
    } else if (draftItem.newCheckInAt != null) {
      correctionTimeType = 'Giờ vào';
      final parsed = DateTime.tryParse(draftItem.newCheckInAt!)?.toLocal();
      if (parsed != null) {
        correctionDate = DateTime(parsed.year, parsed.month, parsed.day);
        correctionTime = TimeOfDay(hour: parsed.hour, minute: parsed.minute);
      }
    }
  }

  // Điền sẵn từ bản nháp của Trợ lý (lý do, dự án áp khi danh mục tải xong, xem bên dưới).
  if (prefill != null) {
    final target = switch (selectedCategoryKey) {
      'ot' => otIntervals.first,
      'business_trip' => tripIntervals.first,
      'leave' => leaveIntervals.first,
      _ => null,
    };
    if (target != null) {
      if (prefill.fromDate != null) target.fromDate = prefill.fromDate!;
      if (prefill.toDate != null) target.toDate = prefill.toDate!;
      if (prefill.fromTime != null) target.fromTime = prefill.fromTime!;
      if (prefill.toTime != null) target.toTime = prefill.toTime!;
    }
    if (prefill.description != null) descController.text = prefill.description!;
    if (prefill.destination != null) tripLocationCtrl.text = prefill.destination!;
    switch (prefill.businessTripType) {
      case 'OVERSEAS':
        tripScope = 'Công tác nước ngoài (Quốc tế)';
      case 'INTERSITE':
        tripScope = 'Công tác nội bộ liên chi nhánh';
      case 'DOMESTIC':
        tripScope = 'Công tác trong nước (Nội địa)';
    }
  }

  // Attachments & submission state
  String? selectedFileName;
  int? selectedFileSize;
  Uint8List? selectedFileBytes;
  String? uploadedAttachmentFileId;
  bool isSubmitting = false;
  bool isSavingDraft = false;
  String? modalErrorMessage;

  // Quỹ phép năm / nghỉ bù của người được lập đơn (mình hoặc người được tạo hộ): nạp khi chọn lý do nghỉ, theo năm / ngày nghỉ.
  String selfEmployeeId = attendanceContext?.employeeId ?? '';
  bool didLoadSelfEmployee = selfEmployeeId.isNotEmpty;
  final fundBalances = <String, List<Map<String, dynamic>>>{}; // '$empId|$year'
  final fundCompOff = <String, Map<String, dynamic>?>{}; // '$empId|$yyyy-mm-dd'
  final fundRequested = <String>{};

  return showAppModalBottomSheet<AttendanceCorrection>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (modalContext, setModalState) {
          final currentCategory = kRequestCategories.firstWhere(
            (c) => c.key == selectedCategoryKey,
            orElse: () => kRequestCategories.first,
          );

          // Priority 1: Map from real availableLeaveTypes from server (Zero-Mock Policy)
          final leaveReasonsList = <HrmRequestReason>[];
          if (availableLeaveTypes.isNotEmpty) {
            for (final lt in availableLeaveTypes) {
              if (lt.code.toUpperCase().contains('SENIOR') || lt.name.toLowerCase().contains('thâm niên')) {
                continue; // Lọc bỏ loại thâm niên cũ theo chuẩn Web selectableLeaveTypesOf
              }
              final isAnnual = lt.name.toLowerCase().contains('phép năm') ||
                  lt.code.toUpperCase().contains('ANNUAL') ||
                  lt.code.toUpperCase().contains('AL');
              final isUnpaid = lt.name.toLowerCase().contains('không lương') ||
                  lt.code.toUpperCase().contains('UNPAID') ||
                  lt.name.toLowerCase().contains('unpaid');
              leaveReasonsList.add(
                HrmRequestReason(
                  id: lt.id,
                  kind: 'LEAVE',
                  code: lt.code,
                  name: lt.name,
                  description: isAnnual ? 'Trừ trực tiếp vào quỹ phép năm hiện có' : (lt.description ?? ''),
                  paid: isUnpaid ? false : lt.isPaid,
                  requiresDescription: false,
                  sortOrder: 10,
                ),
              );
            }
          }

          // Priority 2: Fallback to exact 4 items matching Web ESS
          if (leaveReasonsList.isEmpty) {
            leaveReasonsList.addAll(kDefaultLeaveReasons.map((r) => HrmRequestReason(
              id: r.name,
              kind: 'LEAVE',
              code: r.isAnnualLeave ? 'ANNUAL' : 'OTHER',
              name: r.name,
              description: r.isAnnualLeave ? 'Trừ trực tiếp vào quỹ phép năm hiện có' : null,
              paid: r.isPaid,
              requiresDescription: false,
              sortOrder: 10,
            )));
          }

          selectedLeaveReason ??=
              leaveReasonsList.where((r) => r.id == prefill?.leaveTypeId).firstOrNull ?? leaveReasonsList.first;

          // Fetch dynamic reasons and linkable projects independently so one error never blocks the others
          if (!didFetchServerReasons) {
            didFetchServerReasons = true;
            // Web `reloadWorkspaceProjects`: nạp lại danh sách dự án MỖI lần mở form (tạo/sửa/tạo hộ), không dùng bộ nhớ đệm.
            service.getLinkableProjects(forceRefresh: true).then((projList) {
              linkableProjects = projList;
              final wantedProjectId = prefill?.projectId;
              if (wantedProjectId != null) {
                selectedTripProject =
                    linkableProjects.where((p) => p.id == wantedProjectId).firstOrNull ?? selectedTripProject;
                selectedOtProject =
                    linkableProjects.where((p) => p.id == wantedProjectId).firstOrNull ?? selectedOtProject;
              }
              if (modalContext.mounted) setModalState(() {});
            }).catchError((e) {
              debugPrint('[request_form_dialog] fetch linkable projects error: $e');
            });

            Future.wait([
              service.getRequestReasons('OVERTIME').catchError((_) => <HrmRequestReason>[]),
              service.getRequestReasons('BUSINESS_TRIP').catchError((_) => <HrmRequestReason>[]),
              service.getRequestReasons('ATTENDANCE_CORRECTION').catchError((_) => <HrmRequestReason>[]),
            ]).then((results) {
              if (results[0].isNotEmpty) otReasons = results[0];
              if (results[1].isNotEmpty) tripReasons = results[1];
              if (results[2].isNotEmpty) correctionReasons = results[2];
              final wantedReasonId = prefill?.reasonId;
              if (wantedReasonId != null) {
                selectedOtReason = otReasons.where((r) => r.id == wantedReasonId).firstOrNull ?? selectedOtReason;
                selectedTripReason = tripReasons.where((r) => r.id == wantedReasonId).firstOrNull ?? selectedTripReason;
              }
              selectedOtReason = otReasons.firstWhere((r) => r.id == selectedOtReason?.id, orElse: () => otReasons.first);
              selectedTripReason = tripReasons.firstWhere((r) => r.id == selectedTripReason?.id, orElse: () => tripReasons.first);
              selectedCorrectionReason = correctionReasons.firstWhere((r) => r.id == selectedCorrectionReason?.id, orElse: () => correctionReasons.first);
              if (modalContext.mounted) setModalState(() {});
            }).catchError((e) {
              debugPrint('[request_form_dialog] fetch request reasons error: $e');
            });
          }

          selectedOtReason ??= otReasons.first;
          selectedTripReason ??= tripReasons.first;
          selectedCorrectionReason ??= correctionReasons.first;

          if (draftItem != null) {
            final otMatch = otReasons.where((r) => draftItem.reason.contains(r.name) || (r.code.isNotEmpty && draftItem.reason.contains(r.code))).firstOrNull;
            if (otMatch != null) selectedOtReason = otMatch;
            final tripMatch = tripReasons.where((r) => draftItem.reason.contains(r.name) || (r.code.isNotEmpty && draftItem.reason.contains(r.code))).firstOrNull;
            if (tripMatch != null) selectedTripReason = tripMatch;
            final corMatch = correctionReasons.where((r) => draftItem.reason.contains(r.name) || (r.code.isNotEmpty && draftItem.reason.contains(r.code))).firstOrNull;
            if (corMatch != null) selectedCorrectionReason = corMatch;
          }

          // Quỹ nghỉ của lý do đang chọn: hiện ngay trên form, cùng chốt chặn máy chủ khi gửi đơn (leave_fund_preview.dart).
          final fundPreviews = <LeaveFundPreview>[];
          var fundLoading = false;
          var fundLoadingLabel = 'Quỹ phép năm';
          if (selectedCategoryKey == 'leave' && formModeTab == 0) {
            if (!didLoadSelfEmployee && activeProxy == null) {
              didLoadSelfEmployee = true;
              service.getAttendanceContext().then((c) {
                selfEmployeeId = c?.employeeId ?? '';
                if (selfEmployeeId.isNotEmpty && modalContext.mounted) setModalState(() {});
              }).catchError((_) {});
            }
            final empId = activeProxy?.employeeId ?? selfEmployeeId;
            final leaveType = availableLeaveTypes.where((t) => t.id == selectedLeaveReason?.id).firstOrNull;
            if (empId.isNotEmpty && leaveType != null) {
              final first = leaveIntervals.first.fromDate;
              final dateKey =
                  '${first.year}-${first.month.toString().padLeft(2, '0')}-${first.day.toString().padLeft(2, '0')}';
              if (deductsAnnualFund(leaveType)) {
                final byYear = leaveDaysByYear(leaveIntervals.map((iv) => (from: iv.fromDate, days: iv.days)));
                final years = byYear.isEmpty ? <int>[first.year] : (byYear.keys.toList()..sort());
                for (final year in years) {
                  final key = '$empId|$year';
                  if (fundRequested.add(key)) {
                    service.getEmployeeLeaveBalances(empId, year: year).then((rows) {
                      fundBalances[key] = rows;
                      if (modalContext.mounted) setModalState(() {});
                    });
                  }
                  final rows = fundBalances[key];
                  if (rows == null) {
                    fundLoading = true;
                    continue;
                  }
                  final row = leaveBalanceRowOf(rows, leaveType.id);
                  if (row == null) continue; // không có số quỹ: không đoán, máy chủ vẫn kiểm khi gửi
                  fundPreviews.add(annualFundPreview(
                    year: year,
                    balanceRow: row,
                    requested: byYear[year] ?? 0,
                    negativeLimit: leaveType.isAnnual ? 0 : (leaveType.negativeLimit ?? 0),
                  ));
                }
              } else {
                final key = '$empId|$dateKey';
                if (fundRequested.add('c:$key')) {
                  service.getCompOffAvailability(empId, date: dateKey).then((a) {
                    fundCompOff[key] = a;
                    if (modalContext.mounted) setModalState(() {});
                  });
                }
                if (!fundCompOff.containsKey(key)) {
                  fundLoading = leaveType.isCompOff;
                  fundLoadingLabel = 'Quỹ nghỉ bù';
                } else if (isManagedCompOffType(fundCompOff[key], leaveType.id)) {
                  final p = compOffFundPreview(
                    availability: fundCompOff[key]!,
                    rangeDays: [for (final iv in leaveIntervals) iv.days],
                  );
                  if (p != null) fundPreviews.add(p);
                }
              }
            }
          }
          final fundProblem = fundPreviews.where((p) => p.blocked).firstOrNull?.problem;

          // Bàn phím mở: thu chiều cao theo `viewInsets` để nút Gửi duyệt đơn luôn nhìn thấy (phần thân tự cuộn).
          final mq = MediaQuery.of(modalContext);
          final keyboard = mq.viewInsets.bottom;
          final sheetHeight = (mq.size.height * 0.94).clamp(0.0, (mq.size.height - keyboard - mq.padding.top - 8).clamp(0.0, mq.size.height));
          return Padding(
            padding: EdgeInsets.only(bottom: keyboard),
            child: Container(
            height: sheetHeight,
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: Column(
              children: [
                // Handle
                Center(
                  child: Container(
                    width: 44,
                    height: 4,
                    margin: const EdgeInsets.only(top: 10, bottom: 6),
                    decoration: BoxDecoration(
                      color: WebPalette.neutral300,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),

                // Modal Header
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Row(
                    children: [
                      Icon(
                        formModeTab == 1 ? LucideIcons.userPlus : currentCategory.icon,
                        size: 20,
                        color: WebPalette.neutral800,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          formModeTab == 1 ? 'Tạo đơn hộ nhân sự' : currentCategory.label,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: WebPalette.neutral900,
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(LucideIcons.x, color: WebPalette.neutral500, size: 22),
                        onPressed: () => Navigator.pop(ctx),
                        splashRadius: 20,
                      ),
                    ],
                  ),
                ),
                if (allowProxyTab) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                    child: Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: WebPalette.neutral100,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: GestureDetector(
                              onTap: () => setModalState(() => formModeTab = 0),
                              child: Container(
                                padding: const EdgeInsets.symmetric(vertical: 8),
                                decoration: BoxDecoration(
                                  color: formModeTab == 0 ? Colors.white : Colors.transparent,
                                  borderRadius: BorderRadius.circular(8),
                                  boxShadow: formModeTab == 0
                                      ? [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 4, offset: const Offset(0, 1))]
                                      : null,
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  'Tạo đơn',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: formModeTab == 0 ? FontWeight.w700 : FontWeight.w500,
                                    color: formModeTab == 0 ? WebPalette.neutral900 : WebPalette.neutral500,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Expanded(
                            child: GestureDetector(
                              onTap: () => setModalState(() => formModeTab = 1),
                              child: Container(
                                padding: const EdgeInsets.symmetric(vertical: 8),
                                decoration: BoxDecoration(
                                  color: formModeTab == 1 ? Colors.white : Colors.transparent,
                                  borderRadius: BorderRadius.circular(8),
                                  boxShadow: formModeTab == 1
                                      ? [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 4, offset: const Offset(0, 1))]
                                      : null,
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  'Tạo đơn hộ',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: formModeTab == 1 ? FontWeight.w700 : FontWeight.w500,
                                    color: formModeTab == 1 ? WebPalette.neutral900 : WebPalette.neutral500,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                const Divider(height: 1, color: WebPalette.neutral200),

                if (formModeTab == 1)
                  Expanded(
                    child: ProxyRequestDialog(
                      embedded: true,
                      allowedKinds: allowedProxyKinds,
                      onSuccess: () => onProxySuccess?.call(),
                      onContinue: (selection) {
                        if (selection.kind == 'absence' && onOpenAbsence != null) {
                          Navigator.pop(ctx);
                          WidgetsBinding.instance.addPostFrameCallback((_) {
                            onOpenAbsence(
                              proxy: AbsenceProxyTarget(
                                employeeId: selection.employeeId,
                                employeeName: selection.employeeName,
                                employeeCode: selection.employeeCode,
                                onBehalfReason: selection.onBehalfReason,
                              ),
                            );
                          });
                          return;
                        }
                        setModalState(() {
                          activeProxy = selection;
                          selectedCategoryKey = selection.kind;
                          formModeTab = 0;
                        });
                      },
                    ),
                  )
                else ...[
                // Modal Body (Scrollable Form)
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (activeProxy != null) ...[
                          Container(
                            width: double.infinity,
                            margin: const EdgeInsets.only(bottom: 12),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: WebPalette.primary50,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: WebPalette.primary300Xfde68a),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Icon(LucideIcons.userPlus, size: 18, color: WebPalette.warning700Xb45309),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Đang tạo đơn hộ cho: ${activeProxy!.employeeName}${activeProxy!.employeeCode.isNotEmpty ? ' (${activeProxy!.employeeCode})' : ''}',
                                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: WebPalette.warning800X92400e),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        'Lý do tạo hộ: ${activeProxy!.onBehalfReason}',
                                        style: const TextStyle(fontSize: 11.5, color: WebPalette.warning800X78350f),
                                      ),
                                    ],
                                  ),
                                ),
                                TextButton(
                                  onPressed: () => setModalState(() => formModeTab = 1),
                                  style: TextButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                    padding: const EdgeInsets.symmetric(horizontal: 8),
                                  ),
                                  child: const Text('Đổi', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                                ),
                              ],
                            ),
                          ),
                        ],
                        if (modalErrorMessage != null) ...[
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: WebPalette.danger50Xfef2f2,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: WebPalette.danger100Xfecdd3),
                            ),
                            child: Row(
                              children: [
                                const Icon(LucideIcons.circleAlert, color: WebPalette.danger500, size: 20),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    modalErrorMessage!,
                                    style: const TextStyle(fontSize: 12, color: WebPalette.danger500),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                InkWell(
                                  onTap: () => setModalState(() => modalErrorMessage = null),
                                  child: const Icon(LucideIcons.x, color: WebPalette.danger700X991b1b, size: 16),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),
                        ],

                        // ==========================================
                        // 1. SELECT LOẠI ĐƠN ĐỀ NGHỊ (4 LOẠI ĐỒNG BỘ)
                        // ==========================================
                        const Text(
                          'Loại đơn đề nghị *',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: WebPalette.neutral800,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          decoration: BoxDecoration(
                            color: WebPalette.neutral50,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: WebPalette.neutral300),
                          ),
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<String>(
                              isExpanded: true,
                              menuMaxHeight: 280,
                              borderRadius: BorderRadius.circular(12),
                              value: selectedCategoryKey,
                              items: [
                                ...kRequestCategories.map((c) {
                                  return DropdownMenuItem<String>(
                                    value: c.key,
                                    child: Row(
                                      children: [
                                        Icon(c.icon, size: 17, color: WebPalette.info500),
                                        const SizedBox(width: 8),
                                        Text(
                                          c.label,
                                          style: const TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w600,
                                            color: WebPalette.neutral800,
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                }),
                                if (activeProxy == null && onOpenAbsence != null)
                                  DropdownMenuItem<String>(
                                    value: 'absence',
                                    child: Row(
                                      children: [
                                        const Icon(LucideIcons.userX, size: 17, color: WebPalette.info500),
                                        const SizedBox(width: 8),
                                        Flexible(
                                          child: Text(
                                            'hrm_absence.type_title'.tr(),
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600,
                                              color: WebPalette.neutral800,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                if (activeProxy == null && onSelectCustomRequestType != null)
                                  ...customRequestTypes.map((ct) {
                                    final ctKey = 'custom:${ct['id'] ?? ct['code'] ?? ''}';
                                    final isRemote = ct['isRemote'] == true ||
                                        ct['is_remote'] == true ||
                                        ct['code']?.toString().toUpperCase() == 'REMOTE';
                                    return DropdownMenuItem<String>(
                                      value: ctKey,
                                      child: Row(
                                        children: [
                                          Icon(
                                            isRemote ? LucideIcons.house : LucideIcons.fileText,
                                            size: 17,
                                            color: WebPalette.info700X0284c7,
                                          ),
                                          const SizedBox(width: 8),
                                          Text(
                                            (ct['name'] ?? 'Đơn tuỳ chỉnh').toString(),
                                            style: const TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600,
                                              color: WebPalette.neutral800,
                                            ),
                                          ),
                                        ],
                                      ),
                                    );
                                  }),
                              ],
                              onChanged: (newKey) {
                                if (newKey == 'absence' && onOpenAbsence != null) {
                                  Navigator.pop(ctx);
                                  WidgetsBinding.instance.addPostFrameCallback((_) => onOpenAbsence());
                                  return;
                                }
                                if (newKey != null && newKey.startsWith('custom:') && onSelectCustomRequestType != null) {
                                  final targetId = newKey.substring('custom:'.length);
                                  final matched = customRequestTypes.where((ct) => '${ct['id'] ?? ct['code'] ?? ''}' == targetId).firstOrNull;
                                  if (matched != null) {
                                    Navigator.pop(ctx);
                                    WidgetsBinding.instance.addPostFrameCallback((_) {
                                      onSelectCustomRequestType(matched);
                                    });
                                  }
                                  return;
                                }
                                if (newKey != null && newKey != selectedCategoryKey) {
                                  setModalState(() {
                                    selectedCategoryKey = newKey;
                                    modalErrorMessage = null;
                                  });
                                }
                              },
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),

                        // ==========================================
                        // DYNAMIC FORM CONTENT BASED ON SELECTED KEY
                        // ==========================================
                        if (selectedCategoryKey == 'leave') ...[
                          _buildLeaveForm(
                            context: modalContext,
                            setModalState: setModalState,
                            reasons: leaveReasonsList,
                            selectedReason: selectedLeaveReason!,
                            onReasonChanged: (r) => setModalState(() => selectedLeaveReason = r),
                            descController: descController,
                            intervals: leaveIntervals,
                            onClearError: () => setModalState(() => modalErrorMessage = null),
                            fundSummary: LeaveFundSummary(
                              previews: fundPreviews,
                              loading: fundLoading,
                              loadingLabel: fundLoadingLabel,
                            ),
                          ),
                        ] else if (selectedCategoryKey == 'ot') ...[
                          _buildOvertimeForm(
                            context: modalContext,
                            setModalState: setModalState,
                            reasons: otReasons,
                            selectedReason: selectedOtReason!,
                            onReasonChanged: (r) => setModalState(() => selectedOtReason = r),
                            descController: descController,
                            intervals: otIntervals,
                            nextDayRest: otNextDayRest,
                            onNextDayRestChanged: (v) => setModalState(() => otNextDayRest = v),
                            projects: linkableProjects,
                            selectedProject: selectedOtProject,
                            onProjectChanged: (p) => setModalState(() => selectedOtProject = p),
                            onClearError: () => setModalState(() => modalErrorMessage = null),
                          ),
                        ] else if (selectedCategoryKey == 'business_trip') ...[
                          _buildBusinessTripForm(
                            context: modalContext,
                            setModalState: setModalState,
                            reasons: tripReasons,
                            selectedReason: selectedTripReason!,
                            onReasonChanged: (r) => setModalState(() => selectedTripReason = r),
                            descController: descController,
                            intervals: tripIntervals,
                            tripScope: tripScope,
                            onTripScopeChanged: (s) => setModalState(() => tripScope = s),
                            locationCtrl: tripLocationCtrl,
                            deptCtrl: tripDeptCtrl,
                            transport: tripTransport,
                            onTransportChanged: (tr) => setModalState(() => tripTransport = tr),
                            externalVehicle: tripExternalVehicle,
                            onExternalVehicleChanged: (v) => setModalState(() => tripExternalVehicle = v),
                            projects: linkableProjects,
                            selectedProject: selectedTripProject,
                            onProjectChanged: (p) => setModalState(() => selectedTripProject = p),
                            onClearError: () => setModalState(() => modalErrorMessage = null),
                          ),
                        ] else if (selectedCategoryKey == 'correction') ...[
                          _buildCorrectionForm(
                            context: modalContext,
                            setModalState: setModalState,
                            reasons: correctionReasons,
                            selectedReason: selectedCorrectionReason!,
                            onReasonChanged: (r) => setModalState(() => selectedCorrectionReason = r),
                            descController: descController,
                            workDate: correctionDate,
                            onPickWorkDate: (d) => setModalState(() => correctionDate = d),
                            timeType: correctionTimeType,
                            onTimeTypeChanged: (t) => setModalState(() {
                              correctionTimeType = t;
                              if (t == 'Giờ ra' && correctionTime.hour < 12) {
                                correctionTime = const TimeOfDay(hour: 17, minute: 0);
                              } else if (t == 'Giờ vào' && correctionTime.hour >= 12) {
                                correctionTime = const TimeOfDay(hour: 7, minute: 30);
                              }
                            }),
                            correctionTime: correctionTime,
                            onPickTime: (t) => setModalState(() => correctionTime = t),
                          ),
                        ],

                        const SizedBox(height: 16),

                        // File Attachment Box (Common across forms)
                        _buildAttachmentSection(
                          selectedFileName: selectedFileName,
                          selectedFileSize: selectedFileSize,
                          onPickFile: () async {
                            final picked = await FilePicker.pickFile(type: FileType.any);
                            if (picked != null && modalContext.mounted) {
                              final bytes = await picked.readAsBytes();
                              if (!modalContext.mounted) return;
                              if (bytes.isEmpty) {
                                setModalState(() {
                                  modalErrorMessage = 'Tệp rỗng, vui lòng chọn tệp hợp lệ.';
                                });
                                return;
                              }
                              if (bytes.length > HrmAttendanceService.maxAttachmentBytes) {
                                setModalState(() {
                                  modalErrorMessage = 'Tệp vượt quá dung lượng tối đa 10 MB.';
                                });
                                return;
                              }
                              setModalState(() {
                                selectedFileName = picked.name;
                                selectedFileSize = bytes.length;
                                selectedFileBytes = bytes;
                                uploadedAttachmentFileId = null;
                                modalErrorMessage = null;
                              });
                            }
                          },
                          onRemoveFile: () {
                            setModalState(() {
                              selectedFileName = null;
                              selectedFileSize = null;
                              selectedFileBytes = null;
                              uploadedAttachmentFileId = null;
                            });
                          },
                        ),
                      ],
                    ),
                  ),
                ),

                // Pinned Error Banner above footer actions (always visible when scrolled)
                if (modalErrorMessage != null)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    decoration: const BoxDecoration(
                      color: WebPalette.danger50Xfef2f2,
                      border: Border(
                        top: BorderSide(color: WebPalette.danger100Xfecdd3),
                        bottom: BorderSide(color: WebPalette.danger100Xfecdd3),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(LucideIcons.circleAlert, color: WebPalette.danger500, size: 18),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            modalErrorMessage!,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: WebPalette.danger500,
                              height: 1.4,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        InkWell(
                          onTap: () => setModalState(() => modalErrorMessage = null),
                          child: const Icon(LucideIcons.x, color: WebPalette.danger700X991b1b, size: 16),
                        ),
                      ],
                    ),
                  ),

                // Modal Actions (Matching Web: Hủy | Gửi duyệt đơn)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    border: Border(top: BorderSide(color: WebPalette.neutral200)),
                  ),
                  // Chữ to / màn hẹp: hai nút xuống dòng thay vì tràn.
                  child: Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      // Nút Hủy
                      OutlinedButton(
                        onPressed: (isSubmitting || isSavingDraft) ? null : () => Navigator.pop(ctx),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                          side: const BorderSide(color: WebPalette.neutral300),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        child: const Text(
                          'Hủy',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: WebPalette.neutral600,
                          ),
                        ),
                      ),

                      // Nút Gửi duyệt đơn
                      ElevatedButton.icon(
                        onPressed: (isSubmitting || isSavingDraft)
                            ? null
                            : () async {
                                // Validation thời gian không hợp lệ (thời gian lẻ không khớp nửa ca / cả ca chuẩn Web ESS)
                                if (selectedCategoryKey == 'leave') {
                                  final errInterval = leaveIntervals.cast<TimeInterval?>().firstWhere(
                                    (it) => it?.error != null,
                                    orElse: () => null,
                                  );
                                  if (errInterval != null) {
                                    setModalState(() => modalErrorMessage = errInterval.error);
                                    return;
                                  }
                                }
                                if (selectedCategoryKey == 'ot') {
                                  final errInterval = otIntervals.cast<TimeInterval?>().firstWhere(
                                    (it) => it?.error != null,
                                    orElse: () => null,
                                  );
                                  if (errInterval != null) {
                                    setModalState(() => modalErrorMessage = errInterval.error);
                                    return;
                                  }
                                }
                                if (selectedCategoryKey == 'business_trip') {
                                  final errInterval = tripIntervals.cast<TimeInterval?>().firstWhere(
                                    (it) => it?.error != null,
                                    orElse: () => null,
                                  );
                                  if (errInterval != null) {
                                    setModalState(() => modalErrorMessage = errInterval.error);
                                    return;
                                  }
                                }

                                if (selectedCategoryKey == 'leave' && fundProblem != null) {
                                  setModalState(() => modalErrorMessage = fundProblem);
                                  return;
                                }
                                if (selectedCategoryKey == 'leave') {
                                  final reqDesc = selectedLeaveReason?.requiresDescription ?? false;
                                  if (reqDesc && descController.text.trim().isEmpty) {
                                    setModalState(() => modalErrorMessage = 'Vui lòng nhập mô tả chi tiết cho lý do này.');
                                    return;
                                  }
                                }
                                if (selectedCategoryKey == 'ot') {
                                  if (descController.text.trim().isEmpty) {
                                    setModalState(() => modalErrorMessage = 'Mô tả chi tiết lý do làm thêm là bắt buộc. Vui lòng nhập nội dung công việc làm thêm.');
                                    return;
                                  }
                                }
                                if (selectedCategoryKey == 'business_trip') {
                                  if (descController.text.trim().isEmpty) {
                                    setModalState(() => modalErrorMessage = 'Nội dung công việc là bắt buộc. Vui lòng mô tả chi tiết công việc thực hiện trong chuyến công tác.');
                                    return;
                                  }
                                }
                                if (selectedCategoryKey == 'correction') {
                                  final reqDesc = selectedCorrectionReason?.requiresDescription ?? false;
                                  if (reqDesc && descController.text.trim().isEmpty) {
                                    setModalState(() => modalErrorMessage = 'Vui lòng nhập mô tả chi tiết cho lý do này.');
                                    return;
                                  }
                                }

                                setModalState(() {
                                  isSubmitting = true;
                                  modalErrorMessage = null;
                                });

                                AttendanceCorrection? created;
                                try {
                                  // Tải tệp đính kèm thật lên kho lưu trữ HRM trước khi gửi đơn (1:1 với Web)
                                  if (selectedFileBytes != null &&
                                      selectedFileName != null &&
                                      (uploadedAttachmentFileId == null || uploadedAttachmentFileId!.isEmpty)) {
                                    uploadedAttachmentFileId = await service.uploadHrmAttachmentBytes(
                                      bytes: selectedFileBytes!,
                                      fileName: selectedFileName!,
                                      employeeId: attendanceContext?.employeeId,
                                    );
                                  }

                                  if (selectedCategoryKey == 'leave') {
                                    final reasonTag = selectedLeaveReason?.name ?? 'Nghỉ phép năm';
                                    final fullReason = '[$reasonTag] ${descController.text.trim()}'.trim();

                                    String? targetLeaveTypeId;
                                    if (selectedLeaveReason != null && selectedLeaveReason!.id.length > 20) {
                                      targetLeaveTypeId = selectedLeaveReason!.id;
                                    } else if (availableLeaveTypes.isNotEmpty) {
                                      for (final lt in availableLeaveTypes) {
                                        if (fullReason.toLowerCase().contains(lt.name.toLowerCase()) ||
                                            lt.name.toLowerCase().contains(fullReason.toLowerCase())) {
                                          targetLeaveTypeId = lt.id;
                                          break;
                                        }
                                      }
                                      targetLeaveTypeId ??= availableLeaveTypes.first.id;
                                    }

                                    // Gửi đơn nghỉ (Đồng bộ 1:1 với Web ESS: tạo đơn nhiều khoản trong 1 giao dịch qua extraRanges)
                                    final mainInterval = leaveIntervals.first;
                                    final mainFDate = '${mainInterval.fromDate.year}-${mainInterval.fromDate.month.toString().padLeft(2, '0')}-${mainInterval.fromDate.day.toString().padLeft(2, '0')}';
                                    final mainTDate = '${mainInterval.toDate.year}-${mainInterval.toDate.month.toString().padLeft(2, '0')}-${mainInterval.toDate.day.toString().padLeft(2, '0')}';

                                    List<Map<String, dynamic>>? extraRangesPayload;
                                    if (leaveIntervals.length > 1) {
                                      extraRangesPayload = leaveIntervals.sublist(1).map((extra) {
                                        final efDate = '${extra.fromDate.year}-${extra.fromDate.month.toString().padLeft(2, '0')}-${extra.fromDate.day.toString().padLeft(2, '0')}';
                                        final etDate = '${extra.toDate.year}-${extra.toDate.month.toString().padLeft(2, '0')}-${extra.toDate.day.toString().padLeft(2, '0')}';
                                        return {
                                          'fromDate': efDate,
                                          'toDate': etDate,
                                          'fromAt': _toUtcIso(extra.fromDate, extra.fromTime),
                                          'toAt': _toUtcIso(extra.toDate, extra.toTime),
                                          'duration': extra.days,
                                        };
                                      }).toList();
                                    }

                                    created = await service.createCorrection(
                                      employeeId: activeProxy?.employeeId ?? attendanceContext?.employeeId,
                                      onBehalfReason: activeProxy?.onBehalfReason,
                                      attendanceId: item?.id,
                                      leaveTypeId: targetLeaveTypeId,
                                      draftId: draftItem?.id,
                                      expectedUpdatedAt: draftItem?.createdAt,
                                      requestDate: mainFDate,
                                      fromDate: mainFDate,
                                      toDate: mainTDate,
                                      newCheckInAt: _toUtcIso(mainInterval.fromDate, mainInterval.fromTime),
                                      newCheckOutAt: _toUtcIso(mainInterval.toDate, mainInterval.toTime),
                                      reason: fullReason,
                                      duration: mainInterval.days,
                                      requestKind: 'LEAVE',
                                      extraRanges: extraRangesPayload,
                                      attachmentFileId: uploadedAttachmentFileId,
                                    );
                                  } else if (selectedCategoryKey == 'ot') {
                                    final reasonTag = selectedOtReason?.name ?? 'Làm thêm giờ (Overtime)';
                                    final fullReason = '[$reasonTag] ${descController.text.trim()}'.trim();
                                    final actualReasonId = (selectedOtReason != null && !selectedOtReason!.id.startsWith('ot_'))
                                        ? selectedOtReason!.id
                                        : null;

                                    // Đơn làm thêm nhiều khoản: MỘT yêu cầu kèm `extraRanges` (1:1 web `sendRanges`); máy chủ tạo cả
                                    // nhóm trong một giao dịch, cả nhóm được duyệt/từ chối cùng lúc. Không gọi tạo đơn từng khoản.
                                    for (final iv in otIntervals) {
                                      iv.syncOtOvernightDate();
                                    }
                                    final interval = otIntervals.first;
                                    final fDate = '${interval.fromDate.year}-${interval.fromDate.month.toString().padLeft(2, '0')}-${interval.fromDate.day.toString().padLeft(2, '0')}';
                                    final tDate = '${interval.toDate.year}-${interval.toDate.month.toString().padLeft(2, '0')}-${interval.toDate.day.toString().padLeft(2, '0')}';
                                    final otExtra = buildOtExtraRanges([
                                      for (final iv in otIntervals)
                                        OtRangeDraft(
                                          fromAt: _toUtcIso(iv.fromDate, iv.fromTime),
                                          toAt: _toUtcIso(iv.toDate, iv.toTime),
                                          nextDayRest: iv.nextDayRest,
                                        ),
                                    ]);

                                    created = await service.createCorrection(
                                      employeeId: activeProxy?.employeeId ?? attendanceContext?.employeeId,
                                      onBehalfReason: activeProxy?.onBehalfReason,
                                      attendanceId: item?.id,
                                      reasonId: actualReasonId,
                                      projectId: selectedOtProject?.id,
                                      projectCode: selectedOtProject?.code,
                                      projectName: selectedOtProject?.name,
                                      draftId: draftItem?.id,
                                      expectedUpdatedAt: draftItem?.createdAt,
                                      requestDate: fDate,
                                      fromDate: fDate,
                                      toDate: tDate,
                                      newCheckInAt: _toUtcIso(interval.fromDate, interval.fromTime),
                                      newCheckOutAt: _toUtcIso(interval.toDate, interval.toTime),
                                      reason: fullReason,
                                      duration: interval.hours,
                                      requestKind: 'OVERTIME',
                                      nextDayRest: interval.nextDayRest,
                                      extraRanges: otExtra,
                                      attachmentFileId: uploadedAttachmentFileId,
                                    );
                                  } else if (selectedCategoryKey == 'business_trip') {
                                    final reasonTag = selectedTripReason?.name ?? 'Đi công tác';
                                    final loc = tripLocationCtrl.text.trim().isNotEmpty ? ' tại ${tripLocationCtrl.text.trim()}' : '';
                                    final fullReason = '[$reasonTag$loc] Địa điểm: ${tripLocationCtrl.text.trim()}. Hình thức: $tripScope. Nhiệm vụ: ${descController.text.trim()}'.trim();
                                    final actualReasonId = (selectedTripReason != null && !selectedTripReason!.id.startsWith('trip_'))
                                        ? selectedTripReason!.id
                                        : null;

                                    String actualVehicle = '';
                                    if (tripTransport == 'Xe công ty') {
                                      actualVehicle = 'Xe công ty';
                                    } else if (tripTransport == 'Phương tiện ngoài (tự sắp xếp)') {
                                      actualVehicle = tripExternalVehicle;
                                    }

                                    String actualTripType = 'DOMESTIC';
                                    if (tripScope.contains('nước ngoài') || tripScope.contains('Quốc tế')) {
                                      actualTripType = 'OVERSEAS';
                                    } else if (tripScope.contains('liên chi nhánh')) {
                                      actualTripType = 'INTERSITE';
                                    }

                                    // Công tác luôn là MỘT khoảng (1:1 web): mỗi chuyến là một đơn riêng.
                                    {
                                      final interval = tripIntervals.first;
                                      final fDate = '${interval.fromDate.year}-${interval.fromDate.month.toString().padLeft(2, '0')}-${interval.fromDate.day.toString().padLeft(2, '0')}';
                                      final tDate = '${interval.toDate.year}-${interval.toDate.month.toString().padLeft(2, '0')}-${interval.toDate.day.toString().padLeft(2, '0')}';

                                      created = await service.createCorrection(
                                        employeeId: activeProxy?.employeeId ?? attendanceContext?.employeeId,
                                        onBehalfReason: activeProxy?.onBehalfReason,
                                        attendanceId: item?.id,
                                        reasonId: actualReasonId,
                                        projectId: selectedTripProject?.id,
                                        projectCode: selectedTripProject?.code,
                                        projectName: selectedTripProject?.name,
                                        draftId: draftItem?.id,
                                        expectedUpdatedAt: draftItem?.createdAt,
                                        requestDate: fDate,
                                        fromDate: fDate,
                                        toDate: tDate,
                                        newCheckInAt: _toUtcIso(interval.fromDate, interval.fromTime),
                                        newCheckOutAt: _toUtcIso(interval.toDate, interval.toTime),
                                        reason: fullReason,
                                        duration: interval.days,
                                        requestKind: 'BUSINESS_TRIP',
                                        businessTripType: actualTripType,
                                        destination: tripLocationCtrl.text.trim().isNotEmpty
                                            ? tripLocationCtrl.text.trim()
                                            : 'Công tác theo kế hoạch',
                                        workDepartment: tripDeptCtrl.text.trim(),
                                        vehicle: actualVehicle.isNotEmpty ? actualVehicle : null,
                                        attachmentFileId: uploadedAttachmentFileId,
                                      );
                                    }
                                  } else if (selectedCategoryKey == 'correction') {
                                    final reasonTag = selectedCorrectionReason?.name ?? 'Đơn giải trình / Bổ sung công';
                                    final timeStr = '${correctionTime.hour.toString().padLeft(2, '0')}:${correctionTime.minute.toString().padLeft(2, '0')}';
                                    final fullReason = '[$reasonTag - $correctionTimeType: $timeStr] ${descController.text.trim()}'.trim();
                                    final actualReasonId = (selectedCorrectionReason != null && !selectedCorrectionReason!.id.startsWith('cor_'))
                                        ? selectedCorrectionReason!.id
                                        : null;

                                    final fDate = '${correctionDate.year}-${correctionDate.month.toString().padLeft(2, '0')}-${correctionDate.day.toString().padLeft(2, '0')}';

                                    created = await service.createCorrection(
                                      employeeId: activeProxy?.employeeId ?? attendanceContext?.employeeId,
                                      onBehalfReason: activeProxy?.onBehalfReason,
                                      attendanceId: item?.id,
                                      reasonId: actualReasonId,
                                      draftId: draftItem?.id,
                                      expectedUpdatedAt: draftItem?.createdAt,
                                      requestDate: fDate,
                                      fromDate: fDate,
                                      toDate: fDate,
                                      newCheckInAt: correctionTimeType == 'Giờ vào'
                                          ? _toUtcIso(correctionDate, correctionTime)
                                          : _toUtcIso(correctionDate, const TimeOfDay(hour: 7, minute: 30)),
                                      newCheckOutAt: correctionTimeType == 'Giờ ra'
                                          ? _toUtcIso(correctionDate, correctionTime)
                                          : _toUtcIso(correctionDate, const TimeOfDay(hour: 17, minute: 0)),
                                      reason: fullReason,
                                      duration: 1.0,
                                      requestKind: 'ATTENDANCE_CORRECTION',
                                      attachmentFileId: uploadedAttachmentFileId,
                                    );
                                  }

                                  if (ctx.mounted) {
                                    Navigator.pop(ctx, created);
                                  }

                                  if (draftItem != null && !draftItem.id.startsWith('DFT-')) {
                                    service.deleteDraft(draftItem.id, expectedUpdatedAt: draftItem.createdAt);
                                  }

                                  await onSubmitSuccess(draftItem);

                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Row(
                                          children: [
                                            const Icon(LucideIcons.circleCheck, color: Colors.white, size: 20),
                                            const SizedBox(width: 8),
                                            Text('Đã gửi ${currentCategory.label} thành công!'),
                                          ],
                                        ),
                                        backgroundColor: WebPalette.success600X059669,
                                        behavior: SnackBarBehavior.floating,
                                      ),
                                    );
                                  }
                                } catch (e) {
                                  final rawMsg = e.toString().replaceFirst('Exception: ', '').trim();
                                  final parsedMsg = rawMsg.isNotEmpty
                                      ? rawMsg
                                      : ApiErrorHandler.parse(e, defaultMessage: 'Gửi duyệt đơn thất bại.');
                                  setModalState(() {
                                    isSubmitting = false;
                                    modalErrorMessage = parsedMsg;
                                  });
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Row(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            const Icon(LucideIcons.circleAlert, color: Colors.white, size: 20),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: Text(
                                                parsedMsg,
                                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.white),
                                              ),
                                            ),
                                          ],
                                        ),
                                        backgroundColor: WebPalette.danger500,
                                        behavior: SnackBarBehavior.floating,
                                        duration: const Duration(seconds: 6),
                                      ),
                                    );
                                  }
                                }
                              },
                        icon: isSubmitting
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2, color: WebPalette.neutral900),
                              )
                            : const Icon(LucideIcons.send, size: 16, color: WebPalette.neutral900),
                        label: Text(
                          isSubmitting ? 'Đang gửi...' : 'Gửi duyệt đơn',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: WebPalette.neutral900,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: WebPalette.warning500,
                          foregroundColor: WebPalette.neutral900,
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                          elevation: 0,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                      ),
                    ],
                  ),
                ),
                ],
              ],
            ),
            ),
          );
        },
      );
    },
  );
}

