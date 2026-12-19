part of 'hrm_schedule_management_view.dart';

extension _HrmScheduleManagementReleaseExt on _HrmScheduleManagementViewState {
  // CARD 2: LỊCH SỬ PHÂN CA GẦN ĐÂY (Web 1:1 Image 2)
  Widget _buildScheduleRecentHistoryCard() {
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
          // Header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(color: WebPalette.primary100Xfef3c7, borderRadius: BorderRadius.circular(19)),
                    child: const Icon(Icons.schedule_rounded, size: 20, color: WebPalette.warning600Xd97706),
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'hrm_schedule.lich_su_phan_ca_gan_day'.tr(),
                        style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'hrm_schedule.hien_thi_cac_lan_phan_ca_gan_nhat'.tr(),
                        style: TextStyle(fontSize: 11.5, color: WebPalette.neutral500),
                      ),
                    ],
                  ),
                ],
              ),
              InkWell(
                onTap: _showScheduleHistoryBottomSheet,
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                  child: Text(
                    'hrm_schedule.xem_tat_ca'.tr(),
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: WebPalette.info500),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // History items list (Real data from backend API)
          if (_isLoadingScheduleHistory)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))),
            )
          else if (_recentScheduleHistory.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Center(
                child: Column(
                  children: [
                    Icon(Icons.history_toggle_off_rounded, size: 32, color: WebPalette.neutral300),
                    SizedBox(height: 6),
                    Text(
                      'hrm_schedule.chua_co_lich_su_phan_ca_nao'.tr(),
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: WebPalette.neutral500),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'hrm_schedule.cac_luot_phan_ca_thuc_te_tu_he_thong'.tr(),
                      style: TextStyle(fontSize: 11, color: WebPalette.neutral400),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            )
          else
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SizedBox(
                width: 680,
                child: Column(
                  children: [
                    // Table Header matching Web 1:1
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      decoration: const BoxDecoration(
                        color: WebPalette.neutral50,
                        border: Border(bottom: BorderSide(color: WebPalette.neutral200)),
                      ),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 105,
                            child: Text(
                              'hrm_schedule.ngay_hieu_luc_2'.tr(),
                              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: WebPalette.neutral600),
                            ),
                          ),
                          SizedBox(
                            width: 110,
                            child: Text(
                              'hrm_schedule.pham_vi'.tr(),
                              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: WebPalette.neutral600),
                            ),
                          ),
                          Expanded(
                            child: Text(
                              'hrm_schedule.shift'.tr(),
                              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: WebPalette.neutral600),
                            ),
                          ),
                          SizedBox(
                            width: 140,
                            child: Text(
                              'hrm_schedule.nguoi_thuc_hien'.tr(),
                              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: WebPalette.neutral600),
                            ),
                          ),
                          SizedBox(
                            width: 115,
                            child: Text(
                              'common.actions'.tr(),
                              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: WebPalette.neutral600),
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Table Rows matching Web 1:1
                    ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: _recentScheduleHistory.length,
                      separatorBuilder: (_, _) => const Divider(height: 1, color: WebPalette.neutral100),
                      itemBuilder: (context, i) {
                        final h = _recentScheduleHistory[i];
                        final actionLabel = (h['actionLabel'] ?? h['title'] ?? 'hrm_schedule.thay_lich_dinh_ky'.tr())
                            .toString();
                        return Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              // Col 1: Ngày hiệu lực (Từ 01/01/2026)
                              SizedBox(
                                width: 105,
                                child: Text(
                                  (h['effectiveDate'] ?? '').toString(),
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: WebPalette.neutral900,
                                  ),
                                ),
                              ),

                              // Col 2: Phạm vi (Toàn công ty / 1+ nhân viên)
                              SizedBox(
                                width: 110,
                                child: Text(
                                  (h['scopeText'] ?? h['scope'] ?? '').toString(),
                                  style: const TextStyle(fontSize: 12, color: WebPalette.neutral700),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),

                              // Col 3: Ca (T2-T6: HC; T7: HC-T7; CN: OFF)
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.only(right: 8),
                                  child: Text(
                                    (h['shiftPattern'] ?? h['shiftText'] ?? '').toString(),
                                    style: const TextStyle(fontSize: 12, color: WebPalette.neutral800),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),

                              // Col 4: Người thực hiện & thời điểm (Hà Nguyên Hoàng \n 11/10/2026 20:55)
                              SizedBox(
                                width: 140,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      (h['actorName'] ?? h['actor'] ?? 'hrm_schedule.quan_tri_vien'.tr()).toString(),
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w500,
                                        color: WebPalette.neutral800,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    const SizedBox(height: 1.5),
                                    Text(
                                      (h['createdAt'] ?? h['timestamp'] ?? '').toString(),
                                      style: const TextStyle(fontSize: 11, color: WebPalette.neutral500),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),

                              // Col 5: Thao tác (StatusPill badge Thay lịch định kỳ)
                              SizedBox(
                                width: 115,
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
                                    decoration: BoxDecoration(
                                      color: WebPalette.success100Xccfbf1,
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(color: WebPalette.info400X5eead4),
                                    ),
                                    child: Text(
                                      actionLabel,
                                      style: const TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.bold,
                                        color: WebPalette.info800X0f766e,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  // CARD TAB 2: NHẢ CA LÀM VIỆC (Conforming to HRM-PHAN-CA-MOBILE.md Mục 4)
  Widget _buildScheduleReleaseCard() {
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
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(color: WebPalette.danger50Xfef2f2, borderRadius: BorderRadius.circular(19)),
                child: const Icon(Icons.person_remove_alt_1_outlined, size: 20, color: WebPalette.danger500),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'hrm_schedule.nha_ca_lam_viec'.tr(),
                    style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'hrm_schedule.thu_hoi_hoac_go_lich_ca_da_phan_cong'.tr(),
                    style: TextStyle(fontSize: 11.5, color: WebPalette.neutral500),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),

          // 1. Phạm vi nhả ca *
          Text(
            'hrm_schedule.doi_tuong_ap_dung'.tr(),
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: WebPalette.neutral700),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _buildReleaseScopeTile(
                  keyId: 'ONE_EMPLOYEE',
                  title: 'hrm_schedule.mot_nhan_vien'.tr(),
                  desc: 'hrm_schedule.nha_ca_cho_mot_nhan_vien'.tr(),
                  icon: Icons.person_outline,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildReleaseScopeTile(
                  keyId: 'MULTI_EMPLOYEES',
                  title: 'hrm_schedule.nhieu_nhan_vien'.tr(),
                  desc: 'hrm_schedule.chon_danh_sach_nhan_vien'.tr(),
                  icon: Icons.group_outlined,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _buildReleaseScopeTile(
                  keyId: 'BY_DEPARTMENT',
                  title: 'hrm_schedule.theo_don_vi'.tr(),
                  desc: 'hrm_schedule.nha_ca_theo_phong_ban'.tr(),
                  icon: Icons.apartment_outlined,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildReleaseScopeTile(
                  keyId: 'ALL_EMPLOYEES',
                  title: 'hrm_schedule.toan_bo_nhan_vien'.tr(),
                  desc: 'hrm_schedule.nha_ca_toan_cong_ty'.tr(),
                  icon: Icons.badge_outlined,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Target input
          if (_releaseScope == 'ONE_EMPLOYEE') ...[
            Text(
              'hrm_schedule.nhan_vien'.tr(),
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: WebPalette.neutral700),
            ),
            const SizedBox(height: 6),
            InkWell(
              onTap: () => _showSelectSingleEmployeeSheet(isForRelease: true),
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
                        _getReleaseEmployeeDisplayName(),
                        style: TextStyle(
                          fontSize: 12.5,
                          color: _releaseEmployeeId != null ? WebPalette.neutral900 : WebPalette.neutral400,
                          fontWeight: _releaseEmployeeId != null ? FontWeight.w600 : FontWeight.normal,
                        ),
                      ),
                    ),
                    const Icon(Icons.arrow_drop_down, color: WebPalette.neutral500),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
          ] else if (_releaseScope == 'MULTI_EMPLOYEES') ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'hrm_schedule.danh_sach_nhan_vien_da_chon'.tr(args: {'length': _releaseEmployeeIds.length}),
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: WebPalette.neutral700),
                ),
                TextButton(
                  onPressed: () => _showSelectMultiEmployeesSheet(isForRelease: true),
                  style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: Size.zero),
                  child: Text(
                    'hrm_schedule.chon_nhan_vien'.tr(),
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            if (_releaseEmployeeIds.isEmpty)
              InkWell(
                onTap: () => _showSelectMultiEmployeesSheet(isForRelease: true),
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
                      'hrm_schedule.bam_de_chon_danh_sach_nhan_su_can_nha'.tr(),
                      style: TextStyle(fontSize: 12, color: WebPalette.neutral400),
                    ),
                  ),
                ),
              )
            else
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: _releaseEmployeeIds.map((id) {
                  final name = _getEmployeeNameById(id);
                  return Chip(
                    label: Text(name, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w500)),
                    backgroundColor: WebPalette.danger50Xfef2f2,
                    side: const BorderSide(color: WebPalette.danger100Xfecaca),
                    deleteIcon: const Icon(Icons.close, size: 13, color: WebPalette.danger500),
                    onDeleted: () => _setState(() => _releaseEmployeeIds.remove(id)),
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  );
                }).toList(),
              ),
            const SizedBox(height: 14),
          ] else if (_releaseScope == 'BY_DEPARTMENT') ...[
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
                  value: _releaseUnitId ?? (_scheduleShiftUnits.isNotEmpty ? _scheduleShiftUnits.first.id : null),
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
                    if (val != null) _setState(() => _releaseUnitId = val);
                  },
                ),
              ),
            ),
            const SizedBox(height: 14),
          ] else ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: WebPalette.danger50Xfef2f2,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: WebPalette.danger100Xfecaca),
              ),
              child: Row(
                children: [
                  Icon(Icons.warning_amber_rounded, size: 16, color: WebPalette.danger500),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'hrm_schedule.se_thu_hoi_lich_phan_ca_cua_toan_bo'.tr(),
                      style: TextStyle(fontSize: 12, color: WebPalette.danger700X991b1b),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],

          // 2. Từ ngày * & Đến ngày *
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'hrm_schedule.tu_ngay'.tr(),
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: WebPalette.neutral700),
                    ),
                    const SizedBox(height: 6),
                    InkWell(
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: _releaseFromDate,
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2035),
                        );
                        if (picked != null) _setState(() => _releaseFromDate = picked);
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
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '${_releaseFromDate.day.toString().padLeft(2, '0')}/${_releaseFromDate.month.toString().padLeft(2, '0')}/${_releaseFromDate.year}',
                              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                            ),
                            const Icon(Icons.calendar_today_outlined, size: 15, color: WebPalette.neutral500),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'hrm_schedule.den_ngay'.tr(),
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: WebPalette.neutral700),
                    ),
                    const SizedBox(height: 6),
                    InkWell(
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: _releaseToDate,
                          firstDate: _releaseFromDate,
                          lastDate: _releaseFromDate.add(const Duration(days: 366)),
                        );
                        if (picked != null) _setState(() => _releaseToDate = picked);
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
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '${_releaseToDate.day.toString().padLeft(2, '0')}/${_releaseToDate.month.toString().padLeft(2, '0')}/${_releaseToDate.year}',
                              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                            ),
                            const Icon(Icons.calendar_today_outlined, size: 15, color: WebPalette.neutral500),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Checkbox: Hủy cả ngày ngoại lệ
          InkWell(
            onTap: () => _setState(() => _releaseIncludeExceptions = !_releaseIncludeExceptions),
            borderRadius: BorderRadius.circular(6),
            child: Row(
              children: [
                SizedBox(
                  width: 22,
                  height: 22,
                  child: Checkbox(
                    value: _releaseIncludeExceptions,
                    activeColor: WebPalette.danger500, checkColor: Colors.white,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    onChanged: (val) => _setState(() => _releaseIncludeExceptions = val ?? false),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'hrm_schedule.huy_ca_ngay_ngoai_le_mac_dinh_giu_lai'.tr(),
                    style: TextStyle(fontSize: 12, color: WebPalette.neutral700),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // 3. Lý do nhả ca
          Text(
            'hrm_schedule.ly_do_nha_ca'.tr(),
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: WebPalette.neutral700),
          ),
          const SizedBox(height: 6),
          TextField(
            controller: _releaseReasonCtrl,
            maxLines: 2,
            maxLength: 500,
            decoration: InputDecoration(
              counterText: '',
              hintText: 'hrm_schedule.nhap_ly_do_thu_hoi_lich_ca_khong_bat'.tr(),
              hintStyle: const TextStyle(fontSize: 12, color: WebPalette.neutral400),
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: WebPalette.neutral300),
              ),
            ),
          ),
          const SizedBox(height: 16),

          Align(
            alignment: Alignment.centerRight,
            child: ElevatedButton(
              onPressed: _isSubmittingRelease ? null : _handleConfirmRelease,
              style: ElevatedButton.styleFrom(
                backgroundColor: WebPalette.danger500,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 11),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                elevation: 0,
              ),
              child: _isSubmittingRelease
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : Text(
                      'hrm_schedule.xac_nhan_nha_ca'.tr(),
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReleaseScopeTile({
    required String keyId,
    required String title,
    required String desc,
    required IconData icon,
  }) {
    final isSelected = _releaseScope == keyId;
    return InkWell(
      onTap: () => _setState(() => _releaseScope = keyId),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: isSelected ? WebPalette.danger50Xfef2f2 : Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isSelected ? WebPalette.danger500 : WebPalette.neutral300,
            width: isSelected ? 1.5 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 16, color: isSelected ? WebPalette.danger500 : WebPalette.neutral500),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: isSelected ? WebPalette.danger700X991b1b : WebPalette.neutral900,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 3),
            Text(
              desc,
              style: const TextStyle(fontSize: 10, color: WebPalette.neutral500),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  // CARD TAB 3: LỊCH LÀM VIỆC ROSTER (Web 1:1)
  Widget _buildScheduleCalendarRosterCard() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: WebPalette.neutral200),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(color: WebPalette.neutral100Xeff6ff, borderRadius: BorderRadius.circular(19)),
                    child: const Icon(Icons.calendar_month_outlined, size: 20, color: WebPalette.info500),
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'hrm_schedule.lich_lam_viec_phan_ca'.tr(),
                        style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'hrm_schedule.theo_doi_ca_lam_viec_thuc_te_thang_10'.tr(),
                        style: TextStyle(fontSize: 11.5, color: WebPalette.neutral500),
                      ),
                    ],
                  ),
                ],
              ),
              ElevatedButton.icon(
                onPressed: _showCreateExceptionModal,
                icon: const Icon(Icons.flash_on_outlined, size: 14),
                label: Text(
                  'hrm_schedule.thiet_lap_ngoai_le'.tr(),
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: WebPalette.info500,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                  elevation: 0,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Employee list with assigned shifts
          if (_employees.isNotEmpty) ...[
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _employees.length.clamp(0, 8),
              separatorBuilder: (_, _) => const Divider(height: 12, color: WebPalette.neutral100),
              itemBuilder: (context, idx) {
                final emp = _employees[idx];
                final shiftLabel = idx % 2 == 0
                    ? 'T2-T6: Ca HC; T7: HC-T7; CN: OFF'
                    : 'hrm_schedule.t2_t7_ca_sang_ca1_cn_off'.tr();
                return Row(
                  children: [
                    UserAvatar(
                      userId: emp.userId,
                      name: emp.fullName,
                      size: 32,
                      fontSize: 12,
                      background: WebPalette.neutral100Xeff6ff,
                      foreground: WebPalette.info500,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            emp.fullName,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.bold,
                              color: WebPalette.neutral900,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'hrm_schedule.text'.tr(
                              args: {
                                'code': emp.code,
                                'arg2': emp.department.isNotEmpty ? emp.department : 'hrm_schedule.nhan_su'.tr(),
                              },
                            ),
                            style: const TextStyle(fontSize: 10.5, color: WebPalette.neutral500),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: WebPalette.neutral50,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: WebPalette.neutral200),
                      ),
                      child: Text(
                        shiftLabel,
                        style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: WebPalette.info500),
                      ),
                    ),
                  ],
                );
              },
            ),
          ] else ...[
            Center(
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Text(
                  'hrm_schedule.dang_tai_danh_sach_lich_lam_viec'.tr(),
                  style: TextStyle(fontSize: 12, color: WebPalette.neutral500),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
