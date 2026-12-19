part of 'hrm_schedule_management_view.dart';

extension _HrmScheduleManagementExceptionExt on _HrmScheduleManagementViewState {
  // MODAL: THIẾT LẬP NGOẠI LỆ (Conforming 100% to HRM-PHAN-CA-MOBILE.md Mục 5)
  void _showCreateExceptionModal() {
    String scopeType = 'EMPLOYEE';
    String? employeeId = _employees.isNotEmpty ? _employees.first.id : null;
    final Set<String> employeeIds = {};
    String? unitId = _scheduleShiftUnits.isNotEmpty ? _scheduleShiftUnits.first.id : null;
    bool includeChildUnits = true;

    String exceptionType = 'OFF'; // 'OFF' (Nghỉ) hoặc 'SHIFT' (Làm theo ca)
    String? shiftId = _shifts.isNotEmpty ? _shifts.first.id : null;

    DateTime fromDate = DateTime.now();
    DateTime toDate = DateTime.now().add(const Duration(days: 29));
    final reasonCtrl = TextEditingController(text: 'hrm_schedule.nghi_theo_yeu_cau'.tr());
    String conflictMode = 'OVERWRITE_KEEP_EXCEPTIONS'; // Mặc định Mục 5.2
    bool isPreviewing = false;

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
                height: MediaQuery.of(ctx).size.height * 0.88,
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Header
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: WebPalette.neutral100Xeff6ff,
                                borderRadius: BorderRadius.circular(18),
                              ),
                              child: const Icon(Icons.flash_on_outlined, size: 20, color: WebPalette.info500),
                            ),
                            const SizedBox(width: 10),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'hrm_schedule.thiet_lap_ngoai_le_ca'.tr(),
                                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                                ),
                                SizedBox(height: 2),
                                Text(
                                  'hrm_schedule.gan_ngay_nghi_hoac_doi_ca_dot_xuat'.tr(),
                                  style: TextStyle(fontSize: 11, color: WebPalette.neutral500),
                                ),
                              ],
                            ),
                          ],
                        ),
                        IconButton(icon: const Icon(Icons.close, size: 20), onPressed: () => Navigator.pop(ctx)),
                      ],
                    ),
                    const SizedBox(height: 12),
                    const Divider(height: 1),
                    const SizedBox(height: 12),

                    // Body scrollable
                    Expanded(
                      child: SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // BƯỚC 1: PHẠM VI ÁP DỤNG
                            Text(
                              'hrm_schedule.1_doi_tuong_ap_dung'.tr(),
                              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: WebPalette.neutral700),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: _buildScopeOptionChip(
                                    label: 'hrm_schedule.mot_nv'.tr(),
                                    isSelected: scopeType == 'EMPLOYEE',
                                    onTap: () => setModalState(() => scopeType = 'EMPLOYEE'),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: _buildScopeOptionChip(
                                    label: 'hrm_schedule.nhieu_nv'.tr(),
                                    isSelected: scopeType == 'EMPLOYEES',
                                    onTap: () => setModalState(() => scopeType = 'EMPLOYEES'),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: _buildScopeOptionChip(
                                    label: 'hrm_schedule.don_vi'.tr(),
                                    isSelected: scopeType == 'UNIT',
                                    onTap: () => setModalState(() => scopeType = 'UNIT'),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: _buildScopeOptionChip(
                                    label: 'hrm_schedule.toan_cty'.tr(),
                                    isSelected: scopeType == 'COMPANY',
                                    onTap: () => setModalState(() => scopeType = 'COMPANY'),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),

                            // Employee / Unit Picker
                            if (scopeType == 'EMPLOYEE') ...[
                              InkWell(
                                onTap: () {
                                  _showSelectSingleEmployeeSheet();
                                  setModalState(() {
                                    employeeId = _scheduleSelectedEmployeeId;
                                  });
                                },
                                borderRadius: BorderRadius.circular(8),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: WebPalette.neutral300),
                                  ),
                                  child: Row(
                                    children: [
                                      const Icon(Icons.person_search_outlined, size: 16, color: WebPalette.neutral500),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          employeeId != null
                                              ? _getEmployeeNameById(employeeId!)
                                              : 'hrm_schedule.chon_nhan_vien_ap_dung_2'.tr(),
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            color: employeeId != null
                                                ? WebPalette.neutral900
                                                : WebPalette.neutral400,
                                            fontWeight: employeeId != null ? FontWeight.w600 : FontWeight.normal,
                                          ),
                                        ),
                                      ),
                                      const Icon(Icons.arrow_drop_down, color: WebPalette.neutral500),
                                    ],
                                  ),
                                ),
                              ),
                            ] else if (scopeType == 'EMPLOYEES') ...[
                              InkWell(
                                onTap: () {
                                  _showSelectMultiEmployeesSheet();
                                  setModalState(() {
                                    employeeIds.clear();
                                    employeeIds.addAll(_scheduleSelectedEmployeeIds);
                                  });
                                },
                                borderRadius: BorderRadius.circular(8),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: WebPalette.neutral300),
                                  ),
                                  child: Row(
                                    children: [
                                      const Icon(Icons.groups_outlined, size: 16, color: WebPalette.neutral500),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          _scheduleSelectedEmployeeIds.isNotEmpty
                                              ? 'hrm_schedule.da_chon_nhan_vien'.tr(
                                                  args: {'length': _scheduleSelectedEmployeeIds.length},
                                                )
                                              : 'hrm_schedule.bam_de_chon_danh_sach_nhan_vien'.tr(),
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            color: _scheduleSelectedEmployeeIds.isNotEmpty
                                                ? WebPalette.neutral900
                                                : WebPalette.neutral400,
                                            fontWeight: _scheduleSelectedEmployeeIds.isNotEmpty
                                                ? FontWeight.w600
                                                : FontWeight.normal,
                                          ),
                                        ),
                                      ),
                                      const Icon(Icons.arrow_drop_down, color: WebPalette.neutral500),
                                    ],
                                  ),
                                ),
                              ),
                            ] else if (scopeType == 'UNIT') ...[
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: WebPalette.neutral300),
                                ),
                                child: DropdownButtonHideUnderline(
                                  child: DropdownButton<String>(
                                    value: unitId,
                                    isExpanded: true,
                                    menuMaxHeight: 280,
                                    borderRadius: BorderRadius.circular(10),
                                    items: _scheduleShiftUnits.map((u) {
                                      return DropdownMenuItem(
                                        value: u.id,
                                        child: Text(u.name, style: const TextStyle(fontSize: 12.5)),
                                      );
                                    }).toList(),
                                    onChanged: (val) => setModalState(() => unitId = val),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: Checkbox(
                                      value: includeChildUnits,
                                      activeColor: WebPalette.info500, checkColor: Colors.white,
                                      onChanged: (v) => setModalState(() => includeChildUnits = v ?? true),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    'hrm_schedule.bao_gom_cac_don_vi_truc_thuoc'.tr(),
                                    style: TextStyle(fontSize: 11.5, color: WebPalette.neutral600),
                                  ),
                                ],
                              ),
                            ] else ...[
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: WebPalette.neutral100Xeff6ff,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: WebPalette.info200Xbfdbfe),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(Icons.info_outline, size: 16, color: WebPalette.info500),
                                    const SizedBox(width: 8),
                                    Text(
                                      'hrm_schedule.ap_dung_ngoai_le_cho_tat_ca_nhan_vien'.tr(
                                        args: {'length': _employees.length},
                                      ),
                                      style: const TextStyle(fontSize: 11.5, color: WebPalette.info700X1e40af),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                            const SizedBox(height: 16),

                            // BƯỚC 2: CA NGOẠI LỆ (Nghỉ / Làm theo ca)
                            Text(
                              'hrm_schedule.2_ca_ngoai_le'.tr(),
                              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: WebPalette.neutral700),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: InkWell(
                                    onTap: () => setModalState(() => exceptionType = 'OFF'),
                                    borderRadius: BorderRadius.circular(8),
                                    child: Container(
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        color: exceptionType == 'OFF' ? WebPalette.danger50Xfef2f2 : Colors.white,
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: exceptionType == 'OFF'
                                              ? WebPalette.danger500
                                              : WebPalette.neutral300,
                                          width: exceptionType == 'OFF' ? 1.5 : 1,
                                        ),
                                      ),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Icon(
                                                Icons.beach_access_outlined,
                                                size: 16,
                                                color: exceptionType == 'OFF'
                                                    ? WebPalette.danger500
                                                    : WebPalette.neutral500,
                                              ),
                                              const SizedBox(width: 6),
                                              Text(
                                                'hrm_schedule.nghi_off'.tr(),
                                                style: TextStyle(
                                                  fontSize: 12.5,
                                                  fontWeight: FontWeight.bold,
                                                  color: exceptionType == 'OFF'
                                                      ? WebPalette.danger700X991b1b
                                                      : WebPalette.neutral900,
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            'hrm_schedule.cac_ngay_trong_khoang_thanh_ngay_nghi'.tr(),
                                            style: TextStyle(fontSize: 10, color: WebPalette.neutral500),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: InkWell(
                                    onTap: () => setModalState(() => exceptionType = 'SHIFT'),
                                    borderRadius: BorderRadius.circular(8),
                                    child: Container(
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        color: exceptionType == 'SHIFT' ? WebPalette.neutral100Xeff6ff : Colors.white,
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: exceptionType == 'SHIFT'
                                              ? WebPalette.info500
                                              : WebPalette.neutral300,
                                          width: exceptionType == 'SHIFT' ? 1.5 : 1,
                                        ),
                                      ),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Icon(
                                                Icons.schedule_outlined,
                                                size: 16,
                                                color: exceptionType == 'SHIFT'
                                                    ? WebPalette.info500
                                                    : WebPalette.neutral500,
                                              ),
                                              const SizedBox(width: 6),
                                              Text(
                                                'hrm_schedule.lam_theo_ca'.tr(),
                                                style: TextStyle(
                                                  fontSize: 12.5,
                                                  fontWeight: FontWeight.bold,
                                                  color: exceptionType == 'SHIFT'
                                                      ? WebPalette.info700X1e40af
                                                      : WebPalette.neutral900,
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            'hrm_schedule.gan_mot_ca_lam_viec_cu_the'.tr(),
                                            style: TextStyle(fontSize: 10, color: WebPalette.neutral500),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),

                            if (exceptionType == 'SHIFT') ...[
                              const SizedBox(height: 10),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: WebPalette.neutral300),
                                ),
                                child: DropdownButtonHideUnderline(
                                  child: DropdownButton<String>(
                                    value: shiftId,
                                    isExpanded: true,
                                    menuMaxHeight: 280,
                                    borderRadius: BorderRadius.circular(10),
                                    hint: Text(
                                      'hrm_schedule.chon_ca_cho_ngoai_le'.tr(),
                                      style: TextStyle(fontSize: 12),
                                    ),
                                    items: _shifts.map((s) {
                                      final code = s.code.isNotEmpty ? s.code : 'CA';
                                      return DropdownMenuItem(
                                        value: s.id,
                                        child: Text(
                                          '$code - ${s.name} (${s.startTime}-${s.endTime})',
                                          style: const TextStyle(fontSize: 12),
                                        ),
                                      );
                                    }).toList(),
                                    onChanged: (val) => setModalState(() => shiftId = val),
                                  ),
                                ),
                              ),
                            ],
                            const SizedBox(height: 16),

                            // BƯỚC 3: THỜI GIAN VÀ XỬ LÝ XUNG ĐỘT
                            Text(
                              'hrm_schedule.3_thoi_gian_xung_dot'.tr(),
                              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: WebPalette.neutral700),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: InkWell(
                                    onTap: () async {
                                      final p = await showDatePicker(
                                        context: context,
                                        initialDate: fromDate,
                                        firstDate: DateTime(2020),
                                        lastDate: DateTime(2035),
                                      );
                                      if (p != null) setModalState(() => fromDate = p);
                                    },
                                    borderRadius: BorderRadius.circular(8),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(color: WebPalette.neutral300),
                                      ),
                                      child: Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Text(
                                            'hrm_schedule.tu'.tr(
                                              args: {
                                                'arg1': fromDate.day.toString().padLeft(2, '0'),
                                                'arg2': fromDate.month.toString().padLeft(2, '0'),
                                                'year': fromDate.year,
                                              },
                                            ),
                                            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                                          ),
                                          const Icon(Icons.calendar_today_outlined, size: 14, color: WebPalette.neutral500),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: InkWell(
                                    onTap: () async {
                                      final p = await showDatePicker(
                                        context: context,
                                        initialDate: toDate,
                                        firstDate: fromDate,
                                        lastDate: fromDate.add(const Duration(days: 366)),
                                      );
                                      if (p != null) setModalState(() => toDate = p);
                                    },
                                    borderRadius: BorderRadius.circular(8),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(color: WebPalette.neutral300),
                                      ),
                                      child: Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Text(
                                            'hrm_schedule.den'.tr(
                                              args: {
                                                'arg1': toDate.day.toString().padLeft(2, '0'),
                                                'arg2': toDate.month.toString().padLeft(2, '0'),
                                                'year': toDate.year,
                                              },
                                            ),
                                            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                                          ),
                                          const Icon(Icons.calendar_today_outlined, size: 14, color: WebPalette.neutral500),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),

                            TextField(
                              controller: reasonCtrl,
                              maxLines: 2,
                              maxLength: 500,
                              decoration: InputDecoration(
                                counterText: '',
                                hintText: 'hrm_schedule.ly_do_thiet_lap_ngoai_le_vi_du_nghi'.tr(),
                                hintStyle: const TextStyle(fontSize: 11.5, color: WebPalette.neutral400),
                                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(8),
                                  borderSide: const BorderSide(color: WebPalette.neutral300),
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),

                            // Chế độ xung đột (mặc định OVERWRITE_KEEP_EXCEPTIONS)
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: WebPalette.neutral50,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: WebPalette.neutral200),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.shield_outlined, size: 16, color: WebPalette.info500),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'hrm_schedule.che_do_xu_ly_xung_dot'.tr(),
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.bold,
                                            color: WebPalette.neutral800,
                                          ),
                                        ),
                                        Text(
                                          'hrm_schedule.ghi_de_lich_thuong_giu_lai_ngoai_le'.tr(),
                                          style: TextStyle(fontSize: 10.5, color: WebPalette.neutral500),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: 12),
                    // Action button: Xem trước
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: isPreviewing
                            ? null
                            : () async {
                                if (exceptionType == 'SHIFT' && (shiftId == null || shiftId!.isEmpty)) {
                                  _showErrorSnackBar('hrm_schedule.chon_ca_cho_ngoai_le_2'.tr());
                                  return;
                                }
                                if (scopeType == 'EMPLOYEE' && employeeId == null) {
                                  _showErrorSnackBar('hrm_schedule.vui_long_chon_nhan_vien_ap_dung'.tr());
                                  return;
                                }
                                if (scopeType == 'EMPLOYEES' &&
                                    employeeIds.isEmpty &&
                                    _scheduleSelectedEmployeeIds.isEmpty) {
                                  _showErrorSnackBar('hrm_schedule.vui_long_chon_it_nhat_1_nhan_vien'.tr());
                                  return;
                                }

                                final actualEmployeeIds = scopeType == 'EMPLOYEE'
                                    ? [employeeId!]
                                    : (employeeIds.isNotEmpty
                                          ? employeeIds.toList()
                                          : _scheduleSelectedEmployeeIds.toList());

                                final scope = HrmScheduleScope(
                                  type: scopeType,
                                  employeeIds: (scopeType == 'EMPLOYEE' || scopeType == 'EMPLOYEES')
                                      ? actualEmployeeIds
                                      : const [],
                                  unitIds: scopeType == 'UNIT' && unitId != null ? [unitId!] : const [],
                                  includeChildUnits: scopeType == 'UNIT' ? includeChildUnits : false,
                                );

                                // Tạo pattern đủ 7 ngày giống hệt nhau (Mục 5.3)
                                final pattern = List.generate(
                                  7,
                                  (i) => HrmWeekdayRule(
                                    weekday: i + 1,
                                    dayType: exceptionType == 'OFF' ? 'OFF' : 'SHIFT',
                                    shiftId: exceptionType == 'SHIFT' ? shiftId : null,
                                  ),
                                );

                                final fromStr =
                                    '${fromDate.year}-${fromDate.month.toString().padLeft(2, '0')}-${fromDate.day.toString().padLeft(2, '0')}';
                                final toStr =
                                    '${toDate.year}-${toDate.month.toString().padLeft(2, '0')}-${toDate.day.toString().padLeft(2, '0')}';

                                final req = HrmApplyScheduleRequest(
                                  kind: 'EXCEPTION',
                                  scope: scope,
                                  fromDate: fromStr,
                                  toDate: toStr,
                                  pattern: pattern,
                                  conflictMode: conflictMode,
                                  reason: reasonCtrl.text.trim().isNotEmpty ? reasonCtrl.text.trim() : null,
                                );

                                setModalState(() => isPreviewing = true);
                                try {
                                  final preview = await _hrmService.previewSchedule(req);
                                  if (ctx.mounted) {
                                    setModalState(() => isPreviewing = false);
                                    Navigator.pop(ctx);
                                    _showSchedulePreviewModal(preview: preview, initialRequest: req);
                                  }
                                } catch (e) {
                                  if (ctx.mounted) {
                                    setModalState(() => isPreviewing = false);
                                    _showErrorSnackBar(e.toString().replaceFirst('Exception: ', ''));
                                  }
                                }
                              },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: WebPalette.info500,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          elevation: 0,
                        ),
                        child: isPreviewing
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : Text(
                                'hrm_schedule.xem_truoc_ngoai_le_luu'.tr(),
                                style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                              ),
                      ),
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

  Widget _buildScopeOptionChip({required String label, required bool isSelected, required VoidCallback onTap}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 7),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isSelected ? WebPalette.neutral100Xeff6ff : WebPalette.neutral50,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: isSelected ? WebPalette.info500 : WebPalette.neutral200,
            width: isSelected ? 1.4 : 1,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
            color: isSelected ? WebPalette.info500 : WebPalette.neutral500,
          ),
        ),
      ),
    );
  }

  // MODAL: XEM TRƯỚC KẾT QUẢ & XỬ LÝ XUNG ĐỘT (Conforming 100% to HRM-PHAN-CA-MOBILE.md Mục 3.4 & 3.5)
  void _showSchedulePreviewModal({
    required HrmSchedulePreviewResult preview,
    required HrmApplyScheduleRequest initialRequest,
  }) {
    HrmSchedulePreviewResult currentPreview = preview;
    HrmApplyScheduleRequest currentRequest = initialRequest;
    bool isRePreviewing = false;
    bool isAgreed = false;
    bool isSaving = false;

    showAppModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final isOpenEnded = currentRequest.toDate == null;

            // Re-preview helper
            Future<void> triggerRePreview(String newConflictMode) async {
              setModalState(() {
                isRePreviewing = true;
                _scheduleConflictMode = newConflictMode;
                currentRequest = HrmApplyScheduleRequest(
                  kind: currentRequest.kind,
                  scope: currentRequest.scope,
                  fromDate: currentRequest.fromDate,
                  toDate: currentRequest.toDate,
                  templateId: currentRequest.templateId,
                  pattern: currentRequest.pattern,
                  conflictMode: newConflictMode,
                  reason: currentRequest.reason,
                );
                isAgreed = false; // Reset agreement on conflict mode change per web spec
              });

              try {
                final newPrev = await _hrmService.previewSchedule(currentRequest);
                if (ctx.mounted) {
                  setModalState(() {
                    currentPreview = newPrev;
                    isRePreviewing = false;
                  });
                }
              } catch (e) {
                if (ctx.mounted) {
                  setModalState(() => isRePreviewing = false);
                  _showErrorSnackBar('hrm_schedule.loi_xem_truoc'.tr(args: {'e': e}));
                }
              }
            }

            // Save apply helper
            Future<void> triggerSave() async {
              setModalState(() => isSaving = true);
              try {
                final reqToSave = HrmApplyScheduleRequest(
                  kind: currentRequest.kind,
                  scope: currentRequest.scope,
                  fromDate: currentRequest.fromDate,
                  toDate: currentRequest.toDate,
                  templateId: currentRequest.templateId,
                  pattern: currentRequest.pattern,
                  conflictMode: currentRequest.conflictMode,
                  reason: currentRequest.reason,
                  confirm: currentPreview.requiresConfirmation || currentRequest.scope.type == 'COMPANY',
                );

                final messenger = ScaffoldMessenger.of(context);
                final res = await _hrmService.applySchedule(reqToSave);
                if (ctx.mounted) {
                  setModalState(() => isSaving = false);
                  if (res.isSuccess) {
                    Navigator.pop(ctx);
                    messenger.showSnackBar(
                      SnackBar(
                        content: Text(
                          res.message.isNotEmpty ? res.message : 'hrm_schedule.luu_phan_ca_thanh_cong'.tr(),
                        ),
                        backgroundColor: WebPalette.success600X059669,
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                    _refreshScheduleHistory();
                  } else {
                    _showErrorSnackBar(res.message);
                  }
                }
              } catch (e) {
                if (ctx.mounted) {
                  setModalState(() => isSaving = false);
                  final err = e.toString().replaceFirst('Exception: ', '');
                  _showErrorSnackBar(err);
                }
              }
            }

            final canSave = currentPreview.canSave && isAgreed && !isSaving && !isRePreviewing;

            return SafeArea(
              child: Container(
                height: MediaQuery.of(ctx).size.height * 0.9,
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Header
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: WebPalette.primary50,
                            borderRadius: BorderRadius.circular(17),
                          ),
                          child: const Icon(Icons.visibility_outlined, size: 18, color: WebPalette.warning600Xd97706),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'hrm_schedule.xem_truoc_ket_qua'.tr(),
                                style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                              ),
                              SizedBox(height: 1),
                              Text(
                                'hrm_schedule.kiem_tra_pham_vi_anh_huong_xung_dot'.tr(),
                                style: TextStyle(fontSize: 10.5, color: WebPalette.neutral500),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        OutlinedButton(
                          onPressed: isRePreviewing ? null : () => triggerRePreview(currentRequest.conflictMode),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            side: const BorderSide(color: WebPalette.neutral300),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                          ),
                          child: isRePreviewing
                              ? const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 2))
                              : Text(
                                  'hrm_schedule.xem_truoc_lai'.tr(),
                                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: WebPalette.neutral700),
                                ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // Pill Banner: Lịch tuần sẽ lưu
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: WebPalette.neutral50,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: WebPalette.neutral200),
                      ),
                      child: Text(
                        currentRequest.kind == 'EXCEPTION'
                            ? 'hrm_schedule.ngoai_le_tu_den'.tr(
                                args: {
                                  'arg1':
                                      currentRequest.pattern != null &&
                                          currentRequest.pattern!.isNotEmpty &&
                                          currentRequest.pattern!.first.dayType == 'OFF'
                                      ? 'hrm_schedule.nghi_off'.tr()
                                      : 'hrm_schedule.lam_theo_ca_2'.tr(
                                          args: {
                                            'arg1': _getShiftDisplayNameById(
                                              currentRequest.pattern?.isNotEmpty == true
                                                  ? currentRequest.pattern!.first.shiftId
                                                  : null,
                                            ),
                                          },
                                        ),
                                  'fromDate': currentRequest.fromDate,
                                  'toDate': currentRequest.toDate,
                                },
                              )
                            : 'hrm_schedule.lich_tuan_se_luu_t2_t6_ap_dung_tu'.tr(
                                args: {
                                  'arg1': _getShiftDisplayNameById(_scheduleSelectedShiftId),
                                  'fromDate': currentRequest.fromDate,
                                  'arg3': currentRequest.toDate != null
                                      ? 'hrm_schedule.den_2'.tr(args: {'toDate': currentRequest.toDate})
                                      : 'hrm_schedule.lich_dinh_ky'.tr(),
                                },
                              ),
                        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: WebPalette.neutral900),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // 6 KPI Metric Cards
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: isOpenEnded
                            ? [
                                _buildPreviewMetricCard(
                                  currentPreview.ruleCount.toString(),
                                  'hrm_schedule.quy_tac_ap_dung'.tr(),
                                ),
                                const SizedBox(width: 8),
                                _buildPreviewMetricCard(
                                  currentPreview.changedRules.toString(),
                                  'hrm_schedule.quy_tac_thay_doi'.tr(),
                                ),
                                const SizedBox(width: 8),
                                _buildPreviewMetricCard(
                                  currentPreview.employeeCount.toString(),
                                  'hrm_schedule.nhan_vien_2'.tr(),
                                ),
                                const SizedBox(width: 8),
                                _buildPreviewMetricCard(
                                  currentPreview.conflictTotal.toString(),
                                  'hrm_schedule.xung_dot'.tr(),
                                ),
                                const SizedBox(width: 8),
                                _buildPreviewMetricCard(
                                  currentPreview.skippedTargets.toString(),
                                  'hrm_schedule.bo_qua'.tr(),
                                ),
                                const SizedBox(width: 8),
                                _buildPreviewMetricCard(
                                  currentPreview.dayCount.toString(),
                                  'hrm_schedule.tong_so_ngay'.tr(),
                                ),
                              ]
                            : [
                                _buildPreviewMetricCard(
                                  currentPreview.insertCount.toString(),
                                  'hrm_schedule.ngay_them_moi'.tr(),
                                ),
                                const SizedBox(width: 8),
                                _buildPreviewMetricCard(
                                  currentPreview.replaceCount.toString(),
                                  'hrm_schedule.ngay_thay_the'.tr(),
                                ),
                                const SizedBox(width: 8),
                                _buildPreviewMetricCard(
                                  currentPreview.sameCount.toString(),
                                  'hrm_schedule.ngay_trung_khop'.tr(),
                                ),
                                const SizedBox(width: 8),
                                _buildPreviewMetricCard(
                                  currentPreview.conflicts.length.toString(),
                                  'hrm_schedule.xung_dot'.tr(),
                                ),
                                const SizedBox(width: 8),
                                _buildPreviewMetricCard(
                                  currentPreview.employeeCount.toString(),
                                  'hrm_schedule.nhan_vien_2'.tr(),
                                ),
                                const SizedBox(width: 8),
                                _buildPreviewMetricCard(
                                  currentPreview.dayCount.toString(),
                                  'hrm_schedule.tong_so_ngay'.tr(),
                                ),
                              ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Scrollable section for Conflict Options & Details
                    Expanded(
                      child: SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'hrm_schedule.cach_xu_ly_khi_trung_hoac_xung_dot'.tr(),
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                            ),
                            const SizedBox(height: 6),

                            // Option 1: REPORT
                            _buildPreviewConflictOption(
                              title: 'hrm_schedule.chi_bao_xung_dot_khong_ghi'.tr(),
                              value: 'REPORT',
                              groupValue: currentRequest.conflictMode,
                              onChanged: (val) => triggerRePreview(val),
                            ),
                            const SizedBox(height: 6),

                            // Option 2: SKIP_EXISTING
                            _buildPreviewConflictOption(
                              title: isOpenEnded
                                  ? 'hrm_schedule.bo_qua_pham_vi_da_co_lich_dinh_ky'.tr()
                                  : 'hrm_schedule.chi_gan_ngay_chua_co_lich'.tr(),
                              value: 'SKIP_EXISTING',
                              groupValue: currentRequest.conflictMode,
                              onChanged: (val) => triggerRePreview(val),
                            ),
                            const SizedBox(height: 6),

                            // Option 3: OVERWRITE_KEEP_EXCEPTIONS
                            _buildPreviewConflictOption(
                              title: isOpenEnded
                                  ? 'hrm_schedule.ghi_de_theo_thoi_gian_lich_moi_thay'.tr()
                                  : 'hrm_schedule.thay_lich_thuong_bang_lich_moi_giu'.tr(),
                              value: 'OVERWRITE_KEEP_EXCEPTIONS',
                              groupValue: currentRequest.conflictMode,
                              onChanged: (val) => triggerRePreview(val),
                            ),

                            // Option 4: OVERWRITE_ALL (chỉ khi có ngày kết thúc)
                            if (!isOpenEnded) ...[
                              const SizedBox(height: 6),
                              _buildPreviewConflictOption(
                                title: 'hrm_schedule.ghi_de_tat_ca_ke_ca_ngoai_le'.tr(),
                                value: 'OVERWRITE_ALL',
                                groupValue: currentRequest.conflictMode,
                                onChanged: (val) => triggerRePreview(val),
                              ),
                            ],
                            const SizedBox(height: 10),

                            // Conflict Warnings if any
                            if (currentPreview.conflicts.isNotEmpty) ...[
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: WebPalette.danger50Xfef2f2,
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: WebPalette.danger100Xfecaca),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        const Icon(Icons.error_outline, size: 16, color: WebPalette.danger500),
                                        const SizedBox(width: 6),
                                        Text(
                                          'hrm_schedule.phat_hien_xung_dot_lich'.tr(
                                            args: {'length': currentPreview.conflicts.length},
                                          ),
                                          style: const TextStyle(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.bold,
                                            color: WebPalette.danger700X991b1b,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    ...currentPreview.conflicts
                                        .take(5)
                                        .map(
                                          (c) => Padding(
                                            padding: const EdgeInsets.only(bottom: 2),
                                            child: Text(
                                              'hrm_schedule.text_2'.tr(
                                                args: {
                                                  'arg1':
                                                      (c['employeeName'] ??
                                                      c['employeeId'] ??
                                                      'hrm_schedule.nhan_vien_2'.tr()),
                                                  'arg2':
                                                      (c['message'] ??
                                                      c['reason'] ??
                                                      'hrm_schedule.xung_dot_lich'.tr()),
                                                },
                                              ),
                                              style: const TextStyle(fontSize: 10.5, color: WebPalette.danger600Xb91c1c),
                                            ),
                                          ),
                                        ),
                                    if (currentPreview.conflicts.length > 5)
                                      Text(
                                        'hrm_schedule.va_xung_dot_khac'.tr(
                                          args: {'arg1': currentPreview.conflicts.length - 5},
                                        ),
                                        style: const TextStyle(
                                          fontSize: 10,
                                          fontStyle: FontStyle.italic,
                                          color: WebPalette.danger600Xb91c1c,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 10),
                            ],

                            // Agreement Checkbox
                            InkWell(
                              onTap: () => setModalState(() => isAgreed = !isAgreed),
                              borderRadius: BorderRadius.circular(6),
                              child: Row(
                                children: [
                                  SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: Checkbox(
                                      value: isAgreed,
                                      activeColor: WebPalette.warning500, checkColor: Colors.white,
                                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                      onChanged: (val) => setModalState(() => isAgreed = val ?? false),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'hrm_schedule.toi_da_xem_lai_pham_vi_va_dong_y_ap'.tr(),
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                        color: WebPalette.neutral800,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    // Bottom Buttons: Hủy & Lưu phân ca
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        OutlinedButton(
                          onPressed: () => Navigator.pop(ctx),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: WebPalette.neutral500,
                            side: const BorderSide(color: WebPalette.neutral300),
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                          ),
                          child: Text(
                            'common.cancel'.tr(),
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                          ),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton(
                          onPressed: canSave ? triggerSave : null,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: WebPalette.warning500,
                            foregroundColor: WebPalette.neutral800,
                            disabledBackgroundColor: WebPalette.neutral200,
                            disabledForegroundColor: WebPalette.neutral400,
                            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                            elevation: 0,
                          ),
                          child: isSaving
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: WebPalette.neutral800),
                                )
                              : Text(
                                  !currentPreview.canSave
                                      ? 'hrm_schedule.khong_the_luu_co_xung_dot'.tr()
                                      : 'hrm_schedule.luu_phan_ca'.tr(),
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                                ),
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

  Widget _buildPreviewMetricCard(String count, String label) {
    return Container(
      width: 95,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: WebPalette.neutral200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            count,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(fontSize: 9.5, color: WebPalette.neutral500, height: 1.2),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _buildPreviewConflictOption({
    required String title,
    required String value,
    required String groupValue,
    required ValueChanged<String> onChanged,
  }) {
    final isSelected = value == groupValue;
    return InkWell(
      onTap: () => onChanged(value),
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: isSelected ? WebPalette.warning500 : WebPalette.neutral200,
            width: isSelected ? 1.5 : 1.0,
          ),
        ),
        child: Row(
          children: [
            Icon(
              isSelected ? Icons.radio_button_checked : Icons.radio_button_off,
              size: 16,
              color: isSelected ? WebPalette.warning600Xd97706 : WebPalette.neutral400,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                  color: WebPalette.neutral800,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
