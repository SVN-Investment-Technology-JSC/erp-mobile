part of 'hrm_schedule_management_view.dart';

extension _HrmScheduleManagementAssignExt on _HrmScheduleManagementViewState {
  Widget _buildScheduleTabPill({required String id, required String label, required IconData icon}) {
    final isSelected = _scheduleActiveTab == id;
    return InkWell(
      onTap: () => _setState(() => _scheduleActiveTab = id),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? WebPalette.primary500Xfbbf24 : Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: isSelected ? WebPalette.warning500 : WebPalette.neutral300, width: 1.2),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: WebPalette.warning500.withValues(alpha: 0.2),
                    blurRadius: 4,
                    offset: const Offset(0, 1),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: isSelected ? WebPalette.neutral800 : WebPalette.neutral500),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                color: isSelected ? WebPalette.neutral800 : WebPalette.neutral600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // CARD 1: THÔNG TIN PHÂN CA (Conforming 100% to HRM-PHAN-CA-MOBILE.md)
  Widget _buildScheduleAssignCard() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: WebPalette.neutral200),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.02), blurRadius: 6, offset: const Offset(0, 2))],
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header inside card
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(color: WebPalette.neutral100Xeff6ff, borderRadius: BorderRadius.circular(19)),
                child: const Icon(Icons.person_outline, size: 20, color: WebPalette.info500),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'hrm_schedule.thong_tin_phan_ca'.tr(),
                      style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'hrm_schedule.thiet_lap_pham_vi_ca_lam_viec_va_ngay'.tr(),
                      style: TextStyle(fontSize: 11.5, color: WebPalette.neutral500),
                    ),
                  ],
                ),
              ),
              if (_isLoadingScheduleLookups)
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2, color: WebPalette.info500),
                ),
            ],
          ),
          const SizedBox(height: 16),

          // 1. Phạm vi áp dụng *
          Text(
            'hrm_schedule.doi_tuong_ap_dung'.tr(),
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: WebPalette.neutral700),
          ),
          const SizedBox(height: 8),

          // 4 Scope Selection Cards (2x2 Grid)
          Row(
            children: [
              Expanded(
                child: _buildScheduleScopeTile(
                  keyId: 'ONE_EMPLOYEE',
                  title: 'hrm_schedule.mot_nhan_vien'.tr(),
                  desc: 'hrm_schedule.ap_dung_cho_dung_mot_nhan_vien'.tr(),
                  icon: Icons.person_outline,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildScheduleScopeTile(
                  keyId: 'MULTI_EMPLOYEES',
                  title: 'hrm_schedule.nhieu_nhan_vien'.tr(),
                  desc: 'hrm_schedule.chon_danh_sach_nhieu_nhan_vien'.tr(),
                  icon: Icons.group_outlined,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _buildScheduleScopeTile(
                  keyId: 'BY_DEPARTMENT',
                  title: 'hrm_schedule.theo_don_vi'.tr(),
                  desc: 'hrm_schedule.ap_dung_theo_phong_ban_don_vi'.tr(),
                  icon: Icons.apartment_outlined,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildScheduleScopeTile(
                  keyId: 'ALL_EMPLOYEES',
                  title: 'hrm_schedule.toan_bo_nhan_vien'.tr(),
                  desc: 'hrm_schedule.ap_dung_cho_toan_cong_ty'.tr(),
                  icon: Icons.badge_outlined,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Scope-specific Target Input
          if (_scheduleScope == 'ONE_EMPLOYEE') ...[
            Text(
              'hrm_schedule.nhan_vien'.tr(),
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: WebPalette.neutral700),
            ),
            const SizedBox(height: 6),
            InkWell(
              onTap: () => _showSelectSingleEmployeeSheet(isForRelease: false),
              borderRadius: BorderRadius.circular(8),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: WebPalette.neutral300),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.search, size: 16, color: WebPalette.neutral400),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _getScheduleSelectedEmployeeDisplayName(),
                        style: TextStyle(
                          fontSize: 12.5,
                          color: _scheduleSelectedEmployeeId != null
                              ? WebPalette.neutral900
                              : WebPalette.neutral400,
                          fontWeight: _scheduleSelectedEmployeeId != null ? FontWeight.w600 : FontWeight.normal,
                        ),
                      ),
                    ),
                    const Icon(Icons.arrow_drop_down, color: WebPalette.neutral500),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
          ] else if (_scheduleScope == 'MULTI_EMPLOYEES') ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'hrm_schedule.danh_sach_nhan_vien_da_chon'.tr(args: {'length': _scheduleSelectedEmployeeIds.length}),
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: WebPalette.neutral700),
                ),
                TextButton(
                  onPressed: _showSelectMultiEmployeesSheet,
                  style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: Size.zero),
                  child: Text(
                    'hrm_schedule.chon_nhan_vien'.tr(),
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            if (_scheduleSelectedEmployeeIds.isEmpty)
              InkWell(
                onTap: _showSelectMultiEmployeesSheet,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                  decoration: BoxDecoration(
                    color: WebPalette.neutral50,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: WebPalette.neutral200),
                  ),
                  child: Center(
                    child: Text(
                      'hrm_schedule.bam_de_chon_danh_sach_nhan_su_ap_dung'.tr(),
                      style: TextStyle(fontSize: 12, color: WebPalette.neutral400),
                    ),
                  ),
                ),
              )
            else
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: _scheduleSelectedEmployeeIds.map((id) {
                  final name = _getEmployeeNameById(id);
                  return Chip(
                    label: Text(name, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w500)),
                    backgroundColor: WebPalette.neutral100Xeff6ff,
                    side: const BorderSide(color: WebPalette.info200Xbfdbfe),
                    deleteIcon: const Icon(Icons.close, size: 13, color: WebPalette.info500),
                    onDeleted: () {
                      _setState(() => _scheduleSelectedEmployeeIds.remove(id));
                    },
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  );
                }).toList(),
              ),
            const SizedBox(height: 14),
          ] else if (_scheduleScope == 'BY_DEPARTMENT') ...[
            Text(
              'hrm_schedule.don_vi_ap_dung'.tr(),
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: WebPalette.neutral700),
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: WebPalette.neutral300),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  isExpanded: true,
                  menuMaxHeight: 280,
                  borderRadius: BorderRadius.circular(10),
                  value:
                      _scheduleSelectedUnitId ?? (_scheduleShiftUnits.isNotEmpty ? _scheduleShiftUnits.first.id : null),
                  hint: Text(
                    'hrm_schedule.chon_don_vi_phong_ban'.tr(),
                    style: TextStyle(fontSize: 12.5, color: WebPalette.neutral400),
                  ),
                  items: _scheduleShiftUnits.isNotEmpty
                      ? _scheduleShiftUnits
                            .map(
                              (u) => DropdownMenuItem(
                                value: u.id,
                                child: Text('${u.name} (${u.code})', style: const TextStyle(fontSize: 12.5)),
                              ),
                            )
                            .toList()
                      : ['Ban Giám Đốc', 'Phòng Kỹ Thuật', 'Phòng Kinh Doanh', 'Phòng Kế Toán', 'Khối Vận Hành']
                            .map(
                              (d) => DropdownMenuItem(
                                value: d,
                                child: Text(d, style: const TextStyle(fontSize: 12.5)),
                              ),
                            )
                            .toList(),
                  onChanged: (val) {
                    if (val != null) _setState(() => _scheduleSelectedUnitId = val);
                  },
                ),
              ),
            ),
            if (!_scheduleIsOpenEnded) ...[
              const SizedBox(height: 4),
              Row(
                children: [
                  Checkbox(
                    value: _scheduleIncludeChildUnits,
                    activeColor: WebPalette.info500, checkColor: Colors.white,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    onChanged: (val) => _setState(() => _scheduleIncludeChildUnits = val ?? true),
                  ),
                  Text(
                    'hrm_schedule.bao_gom_cac_don_vi_con'.tr(),
                    style: TextStyle(fontSize: 12, color: WebPalette.neutral700),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 14),
          ] else ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: WebPalette.neutral100Xf0fdf4,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: WebPalette.success100Xbbf7d0),
              ),
              child: Row(
                children: [
                  Icon(Icons.check_circle_outline, size: 16, color: WebPalette.success500),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'hrm_schedule.se_ap_dung_cho_toan_bo_nhan_su_dang'.tr(),
                      style: TextStyle(fontSize: 12, color: WebPalette.success700X166534),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],

          // 2. Ngày hiệu lực * & Không có ngày kết thúc
          Text(
            'hrm_schedule.ngay_hieu_luc'.tr(),
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: WebPalette.neutral700),
          ),
          const SizedBox(height: 6),
          InkWell(
            onTap: () async {
              final picked = await showDatePicker(
                context: context,
                initialDate: _scheduleEffectiveDate,
                firstDate: DateTime(2020),
                lastDate: DateTime(2035),
              );
              if (picked != null) {
                _setState(() => _scheduleEffectiveDate = picked);
              }
            },
            borderRadius: BorderRadius.circular(8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: WebPalette.neutral300),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '${_scheduleEffectiveDate.day.toString().padLeft(2, '0')}/${_scheduleEffectiveDate.month.toString().padLeft(2, '0')}/${_scheduleEffectiveDate.year}',
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: WebPalette.neutral900),
                  ),
                  const Icon(Icons.calendar_today_outlined, size: 15, color: WebPalette.neutral500),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),

          // 3. Checkbox "Không có ngày kết thúc (lịch định kỳ)"
          InkWell(
            onTap: () {
              _setState(() {
                _scheduleIsOpenEnded = !_scheduleIsOpenEnded;
                if (_scheduleIsOpenEnded) {
                  _scheduleEndDate = null;
                } else {
                  _scheduleEndDate = _scheduleEffectiveDate.add(const Duration(days: 30));
                }
              });
            },
            borderRadius: BorderRadius.circular(6),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  SizedBox(
                    width: 22,
                    height: 22,
                    child: Checkbox(
                      value: _scheduleIsOpenEnded,
                      activeColor: WebPalette.info500, checkColor: Colors.white,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      onChanged: (val) {
                        _setState(() {
                          _scheduleIsOpenEnded = val ?? true;
                          if (_scheduleIsOpenEnded) {
                            _scheduleEndDate = null;
                          } else {
                            _scheduleEndDate = _scheduleEffectiveDate.add(const Duration(days: 30));
                          }
                        });
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'hrm_schedule.khong_co_ngay_ket_thuc_lich_dinh_ky'.tr(),
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: WebPalette.neutral800),
                  ),
                ],
              ),
            ),
          ),

          // Nếu có ngày kết thúc: hiện ô Đến ngày (tối đa 366 ngày)
          if (!_scheduleIsOpenEnded) ...[
            const SizedBox(height: 10),
            Text(
              'hrm_schedule.den_ngay_toi_da_366_ngay'.tr(),
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: WebPalette.neutral700),
            ),
            const SizedBox(height: 6),
            InkWell(
              onTap: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: _scheduleEndDate ?? _scheduleEffectiveDate.add(const Duration(days: 30)),
                  firstDate: _scheduleEffectiveDate,
                  lastDate: _scheduleEffectiveDate.add(const Duration(days: 366)),
                );
                if (picked != null) {
                  _setState(() => _scheduleEndDate = picked);
                }
              },
              borderRadius: BorderRadius.circular(8),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: WebPalette.neutral300),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      _scheduleEndDate != null
                          ? '${_scheduleEndDate!.day.toString().padLeft(2, '0')}/${_scheduleEndDate!.month.toString().padLeft(2, '0')}/${_scheduleEndDate!.year}'
                          : 'hrm_schedule.chon_den_ngay'.tr(),
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: _scheduleEndDate != null ? WebPalette.neutral900 : WebPalette.neutral400,
                      ),
                    ),
                    const Icon(Icons.calendar_today_outlined, size: 15, color: WebPalette.neutral500),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 14),

          // 4. Ghi chú (tối đa 500 ký tự)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'common.note'.tr(),
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: WebPalette.neutral700),
              ),
              Text(
                '${_scheduleNoteCtrl.text.length}/500',
                style: const TextStyle(fontSize: 10.5, color: WebPalette.neutral400),
              ),
            ],
          ),
          const SizedBox(height: 6),
          TextField(
            controller: _scheduleNoteCtrl,
            maxLines: 2,
            maxLength: 500,
            onChanged: (_) => _setState(() {}),
            decoration: InputDecoration(
              counterText: '',
              hintText: 'hrm_schedule.nhap_ghi_chu_khong_bat_buoc'.tr(),
              hintStyle: const TextStyle(fontSize: 12, color: WebPalette.neutral400),
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: WebPalette.neutral300),
              ),
            ),
          ),
          const SizedBox(height: 14),

          // 5. Ca làm việc: Cấu hình lịch tuần vs Dùng mẫu lịch đã lưu
          Container(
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
                      'hrm_schedule.ca_lam_viec'.tr(),
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                    ),
                    Row(
                      children: [
                        ChoiceChip(
                          label: Text('hrm_schedule.lich_tuan'.tr(), style: TextStyle(fontSize: 11)),
                          selected: !_scheduleUseTemplate,
                          selectedColor: WebPalette.neutral100Xeff6ff,
                          side: BorderSide(
                            color: !_scheduleUseTemplate ? WebPalette.info400X3b82f6 : WebPalette.neutral300,
                          ),
                          onSelected: (val) => _setState(() => _scheduleUseTemplate = !val),
                        ),
                        const SizedBox(width: 6),
                        ChoiceChip(
                          label: Text('hrm_schedule.mau_lich'.tr(), style: TextStyle(fontSize: 11)),
                          selected: _scheduleUseTemplate,
                          selectedColor: WebPalette.neutral100Xeff6ff,
                          side: BorderSide(
                            color: _scheduleUseTemplate ? WebPalette.info400X3b82f6 : WebPalette.neutral300,
                          ),
                          onSelected: (val) => _setState(() => _scheduleUseTemplate = val),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                if (_scheduleUseTemplate) ...[
                  // Dùng mẫu lịch đã lưu
                  Text(
                    'hrm_schedule.chon_mau_lich_tuan'.tr(),
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: WebPalette.neutral700),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: WebPalette.neutral300),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        isExpanded: true,
                        menuMaxHeight: 280,
                        borderRadius: BorderRadius.circular(10),
                        value: _scheduleSelectedTemplateId,
                        hint: Text(
                          'hrm_schedule.chon_mau_lich_tuan_da_luu'.tr(),
                          style: TextStyle(fontSize: 12, color: WebPalette.neutral400),
                        ),
                        items: _scheduleTemplates.map((t) {
                          return DropdownMenuItem(
                            value: t.id,
                            child: Text('${t.name} (${t.code})', style: const TextStyle(fontSize: 12.5)),
                          );
                        }).toList(),
                        onChanged: (val) => _setState(() => _scheduleSelectedTemplateId = val),
                      ),
                    ),
                  ),
                ] else ...[
                  // Cấu hình lịch tuần (7 dòng T2 - CN)
                  // Shortcuts
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      ActionChip(
                        avatar: const Icon(Icons.flash_on, size: 14, color: WebPalette.info500),
                        label: Text(
                          'hrm_schedule.t2_t6_cung_ca'.tr(),
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: WebPalette.info500),
                        ),
                        backgroundColor: WebPalette.neutral100Xeff6ff,
                        side: const BorderSide(color: WebPalette.info200Xbfdbfe),
                        onPressed: () {
                          _setState(() {
                            final shiftId =
                                _scheduleWeeklyRules.firstWhere((r) => r.weekday == 1).shiftId ??
                                _scheduleSelectedShiftId;
                            _scheduleWeeklyRules = _scheduleWeeklyRules.map((r) {
                              if (r.weekday >= 1 && r.weekday <= 5) {
                                return HrmWeekdayRule(weekday: r.weekday, dayType: 'SHIFT', shiftId: shiftId);
                              }
                              return r;
                            }).toList();
                          });
                        },
                      ),
                      ActionChip(
                        label: Text(
                          'hrm_schedule.t7_nghi'.tr(),
                          style: TextStyle(fontSize: 11, color: WebPalette.neutral600),
                        ),
                        backgroundColor: Colors.white,
                        side: const BorderSide(color: WebPalette.neutral300),
                        onPressed: () {
                          _setState(() {
                            _scheduleWeeklyRules = _scheduleWeeklyRules.map((r) {
                              if (r.weekday == 6) {
                                return const HrmWeekdayRule(weekday: 6, dayType: 'OFF');
                              }
                              return r;
                            }).toList();
                          });
                        },
                      ),
                      ActionChip(
                        label: Text(
                          'hrm_schedule.cn_nghi'.tr(),
                          style: TextStyle(fontSize: 11, color: WebPalette.neutral600),
                        ),
                        backgroundColor: Colors.white,
                        side: const BorderSide(color: WebPalette.neutral300),
                        onPressed: () {
                          _setState(() {
                            _scheduleWeeklyRules = _scheduleWeeklyRules.map((r) {
                              if (r.weekday == 7) {
                                return const HrmWeekdayRule(weekday: 7, dayType: 'OFF');
                              }
                              return r;
                            }).toList();
                          });
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // 7 dòng Thứ trong tuần
                  ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: 7,
                    separatorBuilder: (_, _) => const Divider(height: 12, color: WebPalette.neutral200),
                    itemBuilder: (ctx, idx) {
                      final weekday = idx + 1; // 1 = T2 ... 7 = CN
                      final rule = _scheduleWeeklyRules.firstWhere(
                        (r) => r.weekday == weekday,
                        orElse: () => HrmWeekdayRule(weekday: weekday, dayType: weekday <= 5 ? 'SHIFT' : 'OFF'),
                      );
                      final dayLabel = _weekdayName(weekday);

                      return Row(
                        children: [
                          SizedBox(
                            width: 65,
                            child: Text(
                              dayLabel,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: weekday == 7 ? WebPalette.danger500 : WebPalette.neutral800,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),

                          // Toggle 3 modes: SHIFT, OFF, SKIP
                          Container(
                            decoration: BoxDecoration(
                              color: WebPalette.neutral100,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            padding: const EdgeInsets.all(2),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _buildWeekdayTypeBtn(
                                  weekday,
                                  'SHIFT',
                                  'hrm_schedule.shift'.tr(),
                                  rule.dayType == 'SHIFT',
                                ),
                                _buildWeekdayTypeBtn(weekday, 'OFF', 'hrm_schedule.nghi'.tr(), rule.dayType == 'OFF'),
                                _buildWeekdayTypeBtn(
                                  weekday,
                                  'SKIP',
                                  'hrm_schedule.bo_qua'.tr(),
                                  rule.dayType == 'SKIP',
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),

                          // Shift Picker if SHIFT
                          if (rule.dayType == 'SHIFT')
                            Expanded(
                              child: InkWell(
                                onTap: () => _showPickerForWeekdayShift(weekday),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(color: WebPalette.neutral300),
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          _getShiftDisplayNameById(rule.shiftId ?? _scheduleSelectedShiftId),
                                          style: const TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color: WebPalette.neutral900,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      const Icon(Icons.arrow_drop_down, size: 16, color: WebPalette.neutral500),
                                    ],
                                  ),
                                ),
                              ),
                            )
                          else
                            Expanded(
                              child: Text(
                                rule.dayType == 'OFF'
                                    ? 'hrm_schedule.ngay_nghi'.tr()
                                    : 'hrm_schedule.khong_thay_doi_ngay_nay'.tr(),
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: WebPalette.neutral400,
                                  fontStyle: FontStyle.italic,
                                ),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Action Buttons: Hủy & Xác nhận phân ca
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              OutlinedButton(
                onPressed: () {
                  _setState(() {
                    _scheduleScope = 'ONE_EMPLOYEE';
                    _scheduleSelectedEmployeeId = _scheduleEmployeeOptions.isNotEmpty
                        ? _scheduleEmployeeOptions.first.employeeId
                        : null;
                    _scheduleSelectedEmployeeIds.clear();
                    _scheduleNoteCtrl.clear();
                    _scheduleIsOpenEnded = true;
                    _scheduleEndDate = null;
                  });
                },
                style: OutlinedButton.styleFrom(
                  foregroundColor: WebPalette.neutral500,
                  side: const BorderSide(color: WebPalette.neutral300),
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                ),
                child: Text('common.cancel'.tr(), style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
              ),
              const SizedBox(width: 10),
              ElevatedButton(
                onPressed: _isSubmittingSchedule ? null : _handleConfirmScheduleAssignment,
                style: ElevatedButton.styleFrom(
                  backgroundColor: WebPalette.warning500, // Web Yellow / Amber
                  foregroundColor: WebPalette.neutral800,
                  disabledBackgroundColor: WebPalette.neutral200,
                  padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                  elevation: 0,
                ),
                child: _isSubmittingSchedule
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2, color: WebPalette.neutral800),
                      )
                    : Text(
                        'hrm_schedule.xac_nhan_phan_ca'.tr(),
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: WebPalette.neutral800),
                      ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildWeekdayTypeBtn(int weekday, String type, String label, bool isSelected) {
    return InkWell(
      onTap: () {
        _setState(() {
          _scheduleWeeklyRules = _scheduleWeeklyRules.map((r) {
            if (r.weekday == weekday) {
              return HrmWeekdayRule(
                weekday: weekday,
                dayType: type,
                shiftId: type == 'SHIFT' ? (r.shiftId ?? _scheduleSelectedShiftId) : null,
              );
            }
            return r;
          }).toList();
        });
      },
      borderRadius: BorderRadius.circular(4),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: isSelected ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(4),
          boxShadow: isSelected
              ? [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 2, offset: const Offset(0, 1))]
              : null,
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
            color: isSelected ? WebPalette.neutral900 : WebPalette.neutral500,
          ),
        ),
      ),
    );
  }

  // SCOPE SELECTION TILE (Một nhân viên / Nhiều nhân viên / Theo đơn vị / Toàn bộ)
  Widget _buildScheduleScopeTile({
    required String keyId,
    required String title,
    required String desc,
    required IconData icon,
  }) {
    final isSelected = _scheduleScope == keyId;
    return InkWell(
      onTap: () => _setState(() => _scheduleScope = keyId),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        height: 72,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? WebPalette.primary50 : Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isSelected ? WebPalette.warning500 : WebPalette.neutral200,
            width: isSelected ? 1.5 : 1.0,
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: isSelected ? WebPalette.warning500 : WebPalette.neutral400, width: 1.5),
                color: Colors.white,
              ),
              child: isSelected
                  ? Center(
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(shape: BoxShape.circle, color: WebPalette.warning500),
                      ),
                    )
                  : null,
            ),
            const SizedBox(width: 8),
            Icon(icon, size: 18, color: isSelected ? WebPalette.warning600Xd97706 : WebPalette.neutral500),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: isSelected ? WebPalette.neutral900 : WebPalette.neutral700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    desc,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 10, color: WebPalette.neutral500, height: 1.2),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
