import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'package:flutter/material.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../data/models/hrm_models.dart';
import '../../../../attendance/data/models/hrm_attendance_models.dart';
import '../../../data/models/hrm_work_schedule_models.dart';
import '../../../data/services/hrm_service.dart';
import '../../../../../shared/widgets/user_avatar.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

part 'hrm_schedule_management_view_assign.dart';
part 'hrm_schedule_management_view_release.dart';
part 'hrm_schedule_management_view_pickers.dart';
part 'hrm_schedule_management_view_exception.dart';
part 'hrm_schedule_management_view_actions.dart';

/// Quản lý Phân ca, Nhả ca & Lịch làm việc (Web 1:1 ?view=schedules) - Chuẩn Web 1:1 Pixel-Perfect
class HrmScheduleManagementView extends StatefulWidget {
  final HrmService hrmService;
  final List<HrmShift> shifts;
  final List<HrmEmployeeItem> employees;

  const HrmScheduleManagementView({super.key, required this.hrmService, required this.shifts, required this.employees});

  @override
  State<HrmScheduleManagementView> createState() => _HrmScheduleManagementViewState();
}

class _HrmScheduleManagementViewState extends State<HrmScheduleManagementView> {
  HrmService get _hrmService => widget.hrmService;
  List<HrmShift> get _shifts => widget.shifts;
  List<HrmEmployeeItem> get _employees => widget.employees;

  // Schedule / Shift Assignment State (Conforming to HRM-PHAN-CA-MOBILE.md)
  String _scheduleActiveTab = 'ASSIGN'; // 'ASSIGN' (Phân ca), 'RELEASE' (Nhả ca), 'CALENDAR' (Lịch làm việc)
  String _scheduleScope = 'ONE_EMPLOYEE'; // 'ONE_EMPLOYEE', 'MULTI_EMPLOYEES', 'BY_DEPARTMENT', 'ALL_EMPLOYEES'
  String? _scheduleSelectedEmployeeId;
  final Set<String> _scheduleSelectedEmployeeIds = {};
  String? _scheduleSelectedUnitId;
  bool _scheduleIncludeChildUnits = true;
  final String _scheduleSelectedShiftId = 'HC_STANDARD';
  String? _scheduleSelectedTemplateId;
  bool _scheduleUseTemplate = false;
  DateTime _scheduleEffectiveDate = DateTime.now();
  bool _scheduleIsOpenEnded = true; // Checkbox "Không có ngày kết thúc (lịch định kỳ)", default true
  DateTime? _scheduleEndDate;
  final TextEditingController _scheduleNoteCtrl = TextEditingController();
  String _scheduleConflictMode = 'REPORT'; // 'REPORT', 'SKIP_EXISTING', 'OVERWRITE_KEEP_EXCEPTIONS', 'OVERWRITE_ALL'
  bool _isSubmittingSchedule = false;

  // Release Tab State (Nhả ca)
  String _releaseScope = 'ONE_EMPLOYEE';
  String? _releaseEmployeeId;
  final Set<String> _releaseEmployeeIds = {};
  String? _releaseUnitId;
  DateTime _releaseFromDate = DateTime.now();
  DateTime _releaseToDate = DateTime.now().add(const Duration(days: 6));
  final TextEditingController _releaseReasonCtrl = TextEditingController();
  bool _releaseIncludeExceptions = false;
  bool _isSubmittingRelease = false;

  // Lookup data from APIs
  List<HrmScheduleEmployeeOption> _scheduleEmployeeOptions = [];
  List<HrmShiftUnit> _scheduleShiftUnits = [];
  List<HrmScheduleTemplate> _scheduleTemplates = [];
  bool _isLoadingScheduleLookups = false;

  // Weekly pattern: 7 rules for T2..CN (weekday 1..7)
  List<HrmWeekdayRule> _scheduleWeeklyRules = [
    const HrmWeekdayRule(weekday: 1, dayType: 'SHIFT', shiftId: 'HC_STANDARD'),
    const HrmWeekdayRule(weekday: 2, dayType: 'SHIFT', shiftId: 'HC_STANDARD'),
    const HrmWeekdayRule(weekday: 3, dayType: 'SHIFT', shiftId: 'HC_STANDARD'),
    const HrmWeekdayRule(weekday: 4, dayType: 'SHIFT', shiftId: 'HC_STANDARD'),
    const HrmWeekdayRule(weekday: 5, dayType: 'SHIFT', shiftId: 'HC_STANDARD'),
    const HrmWeekdayRule(weekday: 6, dayType: 'OFF'),
    const HrmWeekdayRule(weekday: 7, dayType: 'OFF'),
  ];

  String get _defaultShiftId {
    if (_shifts.isNotEmpty) {
      final realHc = _shifts.firstWhere(
        (s) => s.code.toUpperCase() == 'HC' || s.name.toLowerCase().contains('hành chính'),
        orElse: () => _shifts.first,
      );
      return realHc.id;
    }
    return _scheduleSelectedShiftId.isNotEmpty ? _scheduleSelectedShiftId : 'HC_STANDARD';
  }

  // Real shift assignment history loaded from backend API (ZERO mock data)
  List<Map<String, dynamic>> _recentScheduleHistory = [];
  bool _isLoadingScheduleHistory = false;

  @override
  void initState() {
    super.initState();
    _refreshScheduleHistory();
    _refreshScheduleLookups();
  }

  @override
  void dispose() {
    _scheduleNoteCtrl.dispose();
    _releaseReasonCtrl.dispose();
    super.dispose();
  }

  Future<void> _refreshScheduleHistory() async {
    setState(() => _isLoadingScheduleHistory = true);
    try {
      final list = await _hrmService.getScheduleHistory();
      if (mounted) {
        setState(() {
          _recentScheduleHistory = list;
          _isLoadingScheduleHistory = false;
        });
      }
    } catch (e) {
      debugPrint('[HrmScheduleManagementView] _refreshScheduleHistory error: $e');
      if (mounted) setState(() => _isLoadingScheduleHistory = false);
    }
  }

  Future<void> _refreshScheduleLookups() async {
    setState(() => _isLoadingScheduleLookups = true);
    try {
      final results = await Future.wait([
        _hrmService.getScheduleEmployeeOptions(),
        _hrmService.getShiftUnits(),
        _hrmService.getWorkScheduleTemplates(),
      ]);
      if (mounted) {
        setState(() {
          _scheduleEmployeeOptions = results[0] as List<HrmScheduleEmployeeOption>;
          _scheduleShiftUnits = results[1] as List<HrmShiftUnit>;
          _scheduleTemplates = results[2] as List<HrmScheduleTemplate>;
          _isLoadingScheduleLookups = false;

          if (_scheduleEmployeeOptions.isNotEmpty && _scheduleSelectedEmployeeId == null) {
            _scheduleSelectedEmployeeId = _scheduleEmployeeOptions.first.employeeId;
          }
          if (_scheduleShiftUnits.isNotEmpty && _scheduleSelectedUnitId == null) {
            _scheduleSelectedUnitId = _scheduleShiftUnits.first.id;
          }
        });
      }
    } catch (e) {
      debugPrint('[HrmScheduleManagementView] _refreshScheduleLookups error: $e');
      if (mounted) setState(() => _isLoadingScheduleLookups = false);
    }
  }

  void _showErrorSnackBar(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: WebPalette.danger500, behavior: SnackBarBehavior.floating),
    );
  }

  // 10. QUẢN LÝ PHÂN CA & LỊCH LÀM VIỆC (Web 1:1 ?view=schedules)
  // ==========================================
  void _setState(VoidCallback fn) => setState(fn);

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 1. TOP HEADER & ACTION BUTTONS (Web 1:1)
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'hrm_schedule.phan_ca'.tr(),
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: WebPalette.neutral900,
                      letterSpacing: -0.3,
                    ),
                  ),
                  SizedBox(height: 3),
                  Text(
                    'hrm_schedule.phan_cong_hoac_nha_ca_lam_viec_cho'.tr(),
                    style: TextStyle(fontSize: 11.5, color: WebPalette.neutral500, height: 1.3),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Row(
              children: [
                OutlinedButton.icon(
                  onPressed: () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('hrm_schedule.cong_cu_tu_dong_xep_lich_xuat_excel'.tr()),
                        duration: Duration(seconds: 2),
                      ),
                    );
                  },
                  icon: const Icon(LucideIcons.slidersHorizontal, size: 13),
                  label: Text('hrm_schedule.cong_cu'.tr(), style: TextStyle(fontSize: 11)),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: WebPalette.neutral700,
                    side: const BorderSide(color: WebPalette.neutral300),
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                  ),
                ),
                const SizedBox(width: 6),
                OutlinedButton.icon(
                  onPressed: _showScheduleHistoryBottomSheet,
                  icon: const Icon(LucideIcons.history, size: 13),
                  label: Text('hrm_schedule.lich_su'.tr(), style: TextStyle(fontSize: 11)),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: WebPalette.neutral700,
                    side: const BorderSide(color: WebPalette.neutral300),
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 14),

        // 2. MODE SWITCHER TABS (3 Pills: Phân ca | Nhả ca | Lịch làm việc)
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _buildScheduleTabPill(
                id: 'ASSIGN',
                label: 'hrm_schedule.phan_ca'.tr(),
                icon: LucideIcons.userPlus,
              ),
              const SizedBox(width: 8),
              _buildScheduleTabPill(
                id: 'RELEASE',
                label: 'hrm_schedule.nha_ca'.tr(),
                icon: LucideIcons.userMinus,
              ),
              const SizedBox(width: 8),
              _buildScheduleTabPill(
                id: 'CALENDAR',
                label: 'hrm_schedule.lich_lam_viec'.tr(),
                icon: LucideIcons.calendarDays,
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 3. TAB VIEWS
        if (_scheduleActiveTab == 'ASSIGN') ...[
          _buildScheduleAssignCard(),
          const SizedBox(height: 16),
          _buildScheduleRecentHistoryCard(),
        ] else if (_scheduleActiveTab == 'RELEASE') ...[
          _buildScheduleReleaseCard(),
        ] else ...[
          _buildScheduleCalendarRosterCard(),
        ],
      ],
    );
  }
}
