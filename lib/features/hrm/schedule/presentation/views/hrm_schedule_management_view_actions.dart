part of 'hrm_schedule_management_view.dart';

extension _HrmScheduleManagementActionsExt on _HrmScheduleManagementViewState {
  // SUBMIT PHÂN CA (Gửi Preview payload chuẩn theo HRM-PHAN-CA-MOBILE.md Mục 3.2 & 3.3)
  Future<void> _handleConfirmScheduleAssignment() async {
    // 1. Validation (Mục 3.2)
    if (_scheduleScope == 'ONE_EMPLOYEE' && _scheduleSelectedEmployeeId == null) {
      _showErrorSnackBar('hrm_schedule.chon_mot_nhan_vien'.tr());
      return;
    }
    if (_scheduleScope == 'MULTI_EMPLOYEES' && _scheduleSelectedEmployeeIds.isEmpty) {
      _showErrorSnackBar('hrm_schedule.chon_it_nhat_mot_nhan_vien'.tr());
      return;
    }
    if (_scheduleScope == 'BY_DEPARTMENT' && _scheduleSelectedUnitId == null) {
      _showErrorSnackBar('hrm_schedule.chon_it_nhat_mot_don_vi'.tr());
      return;
    }
    if (!_scheduleIsOpenEnded) {
      if (_scheduleEndDate == null) {
        _showErrorSnackBar('hrm_schedule.nhap_day_du_tu_ngay_va_den_ngay'.tr());
        return;
      }
      if (_scheduleEffectiveDate.isAfter(_scheduleEndDate!)) {
        _showErrorSnackBar('hrm_schedule.tu_ngay_phai_truoc_hoac_bang_den_ngay'.tr());
        return;
      }
      if (_scheduleEndDate!.difference(_scheduleEffectiveDate).inDays > 366) {
        _showErrorSnackBar('hrm_schedule.khoang_ngay_toi_da_366_ngay'.tr());
        return;
      }
    }
    if (_scheduleUseTemplate) {
      if (_scheduleSelectedTemplateId == null || _scheduleSelectedTemplateId!.isEmpty) {
        _showErrorSnackBar('hrm_schedule.chon_mot_mau_lich_tuan'.tr());
        return;
      }
    } else {
      final defShift = _defaultShiftId;
      _scheduleWeeklyRules = _scheduleWeeklyRules.map((r) {
        if (r.dayType == 'SHIFT' && (r.shiftId == null || r.shiftId!.isEmpty)) {
          return HrmWeekdayRule(weekday: r.weekday, dayType: 'SHIFT', shiftId: defShift);
        }
        return r;
      }).toList();

      final allSkip = _scheduleWeeklyRules.every((r) => r.dayType == 'SKIP');
      if (allSkip) {
        _showErrorSnackBar('hrm_schedule.can_cau_hinh_it_nhat_mot_ngay_trong'.tr());
        return;
      }
      for (final r in _scheduleWeeklyRules) {
        if (r.dayType == 'SHIFT' && (r.shiftId == null || r.shiftId!.isEmpty)) {
          final wName = _weekdayName(r.weekday);
          _showErrorSnackBar('hrm_schedule.chon_ca_cho_2'.tr(args: {'wName': wName}));
          return;
        }
      }
    }

    // 2. Build HrmScheduleScope
    HrmScheduleScope scope;
    if (_scheduleScope == 'ONE_EMPLOYEE') {
      scope = HrmScheduleScope(type: 'EMPLOYEE', employeeIds: [_scheduleSelectedEmployeeId!]);
    } else if (_scheduleScope == 'MULTI_EMPLOYEES') {
      scope = HrmScheduleScope(type: 'EMPLOYEES', employeeIds: _scheduleSelectedEmployeeIds.toList());
    } else if (_scheduleScope == 'BY_DEPARTMENT') {
      scope = HrmScheduleScope(
        type: 'UNIT',
        unitIds: [_scheduleSelectedUnitId!],
        includeChildUnits: _scheduleIsOpenEnded ? false : _scheduleIncludeChildUnits,
      );
    } else {
      scope = const HrmScheduleScope(type: 'COMPANY');
    }

    final fromDateStr =
        '${_scheduleEffectiveDate.year}-${_scheduleEffectiveDate.month.toString().padLeft(2, '0')}-${_scheduleEffectiveDate.day.toString().padLeft(2, '0')}';
    final toDateStr = (!_scheduleIsOpenEnded && _scheduleEndDate != null)
        ? '${_scheduleEndDate!.year}-${_scheduleEndDate!.month.toString().padLeft(2, '0')}-${_scheduleEndDate!.day.toString().padLeft(2, '0')}'
        : null;

    final req = HrmApplyScheduleRequest(
      kind: 'ASSIGN',
      scope: scope,
      fromDate: fromDateStr,
      toDate: toDateStr,
      templateId: _scheduleUseTemplate ? _scheduleSelectedTemplateId : null,
      pattern: !_scheduleUseTemplate ? _scheduleWeeklyRules : null,
      conflictMode: _scheduleConflictMode,
      reason: _scheduleNoteCtrl.text.trim().isNotEmpty ? _scheduleNoteCtrl.text.trim() : null,
    );

    // 3. Call Preview API
    _setState(() => _isSubmittingSchedule = true);
    try {
      final preview = await _hrmService.previewSchedule(req);
      if (mounted) {
        _setState(() => _isSubmittingSchedule = false);
        _showSchedulePreviewModal(preview: preview, initialRequest: req);
      }
    } catch (e) {
      if (mounted) {
        _setState(() => _isSubmittingSchedule = false);
        final errText = e.toString().replaceFirst('Exception: ', '');
        _showErrorSnackBar(errText);
      }
    }
  }

  // MODAL: TỔNG QUAN NHẢ CA (Conforming to HRM-PHAN-CA-MOBILE.md Mục 4.2)
  void _showReleaseOverviewModal({required HrmCancelScheduleResult dryRun, required HrmCancelScheduleRequest req}) {
    bool isAgreed = false;
    bool isSubmitting = false;

    showAppModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return SafeArea(
              child: Container(
                padding: const EdgeInsets.all(16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'hrm_schedule.tong_quan_nha_ca'.tr(),
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                        ),
                        IconButton(icon: const Icon(LucideIcons.x, size: 20), onPressed: () => Navigator.pop(ctx)),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // Danger callout with impact summary
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: WebPalette.danger50Xfef2f2,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: WebPalette.danger100Xfecaca),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'hrm_schedule.se_huy_ngay_lich_cua_nhan_vien_trong'.tr(
                              args: {
                                'dayCount': dryRun.dayCount,
                                'employeeCount': dryRun.employeeCount,
                                'fromDate': req.fromDate,
                                'toDate': req.toDate,
                              },
                            ),
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.bold,
                              color: WebPalette.danger700X991b1b,
                            ),
                          ),
                          if (dryRun.keptProtected > 0) ...[
                            const SizedBox(height: 4),
                            Text(
                              'hrm_schedule.ngay_ngoai_le_hoac_ngay_le_duoc_giu'.tr(
                                args: {'keptProtected': dryRun.keptProtected},
                              ),
                              style: const TextStyle(fontSize: 11.5, color: WebPalette.danger600Xb91c1c),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Checkbox agreement
                    Row(
                      children: [
                        SizedBox(
                          width: 24,
                          height: 24,
                          child: Checkbox(
                            value: isAgreed,
                            activeColor: WebPalette.danger500, checkColor: Colors.white,
                            onChanged: (val) => setModalState(() => isAgreed = val ?? false),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'hrm_schedule.toi_da_xem_lai_pham_vi_va_dong_y_nha'.tr(),
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: WebPalette.neutral800),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        OutlinedButton(onPressed: () => Navigator.pop(ctx), child: Text('common.cancel'.tr())),
                        const SizedBox(width: 8),
                        ElevatedButton(
                          onPressed: (!isAgreed || isSubmitting || dryRun.dayCount == 0)
                              ? null
                              : () async {
                                  setModalState(() => isSubmitting = true);
                                  try {
                                    final finalReq = HrmCancelScheduleRequest(
                                      scope: req.scope,
                                      fromDate: req.fromDate,
                                      toDate: req.toDate,
                                      includeExceptions: req.includeExceptions,
                                      reason: req.reason,
                                      dryRun: false,
                                      confirm: true,
                                    );
                                    final messenger = ScaffoldMessenger.of(context);
                                    final finalResult = await _hrmService.cancelSchedule(finalReq);
                                    if (ctx.mounted) {
                                      Navigator.pop(ctx);
                                      messenger.showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            'hrm_schedule.da_huy_ngay_lich_cua_nhan_vien'.tr(
                                              args: {
                                                'dayCount': finalResult.dayCount,
                                                'employeeCount': finalResult.employeeCount,
                                              },
                                            ),
                                          ),
                                          backgroundColor: WebPalette.success600X059669,
                                          behavior: SnackBarBehavior.floating,
                                        ),
                                      );
                                      _refreshScheduleHistory();
                                    }
                                  } catch (e) {
                                    if (ctx.mounted) {
                                      setModalState(() => isSubmitting = false);
                                      final err = e.toString().replaceFirst('Exception: ', '');
                                      _showErrorSnackBar(err);
                                    }
                                  }
                                },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: WebPalette.danger500,
                            foregroundColor: Colors.white,
                          ),
                          child: isSubmitting
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                )
                              : Text('hrm_schedule.nha_ca'.tr(), style: TextStyle(fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  // SUBMIT NHẢ CA (Gửi dryRun=true theo HRM-PHAN-CA-MOBILE.md Mục 4.1)
  Future<void> _handleConfirmRelease() async {
    // 1. Validation
    if (_releaseScope == 'ONE_EMPLOYEE' && _releaseEmployeeId == null) {
      _showErrorSnackBar('hrm_schedule.chon_mot_nhan_vien'.tr());
      return;
    }
    if (_releaseScope == 'MULTI_EMPLOYEES' && _releaseEmployeeIds.isEmpty) {
      _showErrorSnackBar('hrm_schedule.chon_it_nhat_mot_nhan_vien'.tr());
      return;
    }
    if (_releaseScope == 'BY_DEPARTMENT' && _releaseUnitId == null) {
      _showErrorSnackBar('hrm_schedule.chon_it_nhat_mot_don_vi'.tr());
      return;
    }
    if (_releaseFromDate.isAfter(_releaseToDate)) {
      _showErrorSnackBar('hrm_schedule.tu_ngay_phai_truoc_hoac_bang_den_ngay'.tr());
      return;
    }
    if (_releaseToDate.difference(_releaseFromDate).inDays > 366) {
      _showErrorSnackBar('hrm_schedule.khoang_ngay_toi_da_366_ngay'.tr());
      return;
    }

    // 2. Build HrmScheduleScope
    HrmScheduleScope scope;
    if (_releaseScope == 'ONE_EMPLOYEE') {
      scope = HrmScheduleScope(type: 'EMPLOYEE', employeeIds: [_releaseEmployeeId!]);
    } else if (_releaseScope == 'MULTI_EMPLOYEES') {
      scope = HrmScheduleScope(type: 'EMPLOYEES', employeeIds: _releaseEmployeeIds.toList());
    } else if (_releaseScope == 'BY_DEPARTMENT') {
      scope = HrmScheduleScope(type: 'UNIT', unitIds: [_releaseUnitId!]);
    } else {
      scope = const HrmScheduleScope(type: 'COMPANY');
    }

    final fromStr =
        '${_releaseFromDate.year}-${_releaseFromDate.month.toString().padLeft(2, '0')}-${_releaseFromDate.day.toString().padLeft(2, '0')}';
    final toStr =
        '${_releaseToDate.year}-${_releaseToDate.month.toString().padLeft(2, '0')}-${_releaseToDate.day.toString().padLeft(2, '0')}';

    final req = HrmCancelScheduleRequest(
      scope: scope,
      fromDate: fromStr,
      toDate: toStr,
      includeExceptions: _releaseIncludeExceptions,
      reason: _releaseReasonCtrl.text.trim().isNotEmpty ? _releaseReasonCtrl.text.trim() : null,
      dryRun: true,
    );

    _setState(() => _isSubmittingRelease = true);
    try {
      final dryRunResult = await _hrmService.cancelSchedule(req);
      if (mounted) {
        _setState(() => _isSubmittingRelease = false);
        _showReleaseOverviewModal(dryRun: dryRunResult, req: req);
      }
    } catch (e) {
      if (mounted) {
        _setState(() => _isSubmittingRelease = false);
        final errText = e.toString().replaceFirst('Exception: ', '');
        _showErrorSnackBar(errText);
      }
    }
  }
}
