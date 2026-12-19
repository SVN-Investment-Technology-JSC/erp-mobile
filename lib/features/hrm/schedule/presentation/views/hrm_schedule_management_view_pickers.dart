part of 'hrm_schedule_management_view.dart';

extension _HrmScheduleManagementPickersExt on _HrmScheduleManagementViewState {
  String _getScheduleSelectedEmployeeDisplayName() {
    if (_scheduleSelectedEmployeeId == null) {
      return 'hrm_schedule.tim_theo_ma_hoac_ten_nhan_vien'.tr();
    }
    return _getEmployeeNameById(_scheduleSelectedEmployeeId!);
  }

  // BOTTOM SHEET: CHỌN MỘT NHÂN VIÊN
  void _showSelectSingleEmployeeSheet({bool isForRelease = false}) {
    String query = '';
    showAppModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final hasOptions = _scheduleEmployeeOptions.isNotEmpty;
            final count = hasOptions ? _scheduleEmployeeOptions.length : _employees.length;

            final filteredIndices = <int>[];
            for (int i = 0; i < count; i++) {
              final name = hasOptions ? _scheduleEmployeeOptions[i].fullName : _employees[i].fullName;
              final code = hasOptions ? _scheduleEmployeeOptions[i].employeeCode : _employees[i].code;
              if (query.isEmpty ||
                  name.toLowerCase().contains(query.toLowerCase()) ||
                  code.toLowerCase().contains(query.toLowerCase())) {
                filteredIndices.add(i);
              }
            }

            return Container(
              height: MediaQuery.of(ctx).size.height * 0.7,
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        isForRelease
                            ? 'hrm_schedule.chon_nhan_vien_can_nha_ca'.tr()
                            : 'hrm_schedule.chon_nhan_vien_ap_dung'.tr(),
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                      ),
                      IconButton(icon: const Icon(LucideIcons.x, size: 20), onPressed: () => Navigator.pop(ctx)),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    onChanged: (val) => setModalState(() => query = val),
                    decoration: InputDecoration(
                      hintText: 'hrm_schedule.tim_theo_ma_hoac_ten_nhan_vien'.tr(),
                      prefixIcon: const Icon(LucideIcons.search, size: 18),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: ListView.separated(
                      itemCount: filteredIndices.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (ctx, i) {
                        final idx = filteredIndices[i];
                        final empId = hasOptions ? _scheduleEmployeeOptions[idx].employeeId : _employees[idx].id;
                        final empName = hasOptions ? _scheduleEmployeeOptions[idx].fullName : _employees[idx].fullName;
                        final empCode = hasOptions ? _scheduleEmployeeOptions[idx].employeeCode : _employees[idx].code;
                        final dept = hasOptions
                            ? (_scheduleEmployeeOptions[idx].department ?? 'hrm_schedule.nhan_su'.tr())
                            : (_employees[idx].department.isNotEmpty
                                  ? _employees[idx].department
                                  : 'hrm_schedule.nhan_su'.tr());

                        final isSelected = isForRelease
                            ? empId == _releaseEmployeeId
                            : empId == _scheduleSelectedEmployeeId;
                        return ListTile(
                          onTap: () {
                            _setState(() {
                              if (isForRelease) {
                                _releaseEmployeeId = empId;
                              } else {
                                _scheduleSelectedEmployeeId = empId;
                              }
                            });
                            Navigator.pop(ctx);
                          },
                          leading: UserAvatar(
                            userId: hasOptions ? null : _employees[idx].userId,
                            name: empName,
                            size: 40,
                            background: isForRelease ? WebPalette.danger50Xfef2f2 : WebPalette.neutral100Xeff6ff,
                            foreground: isForRelease ? WebPalette.danger500 : WebPalette.info500,
                          ),
                          title: Text(empName, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                          subtitle: Text('$empCode • $dept', style: const TextStyle(fontSize: 11)),
                          trailing: isSelected
                              ? Icon(
                                  LucideIcons.circleCheck,
                                  color: isForRelease ? WebPalette.danger500 : WebPalette.info500,
                                )
                              : null,
                        );
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  // BOTTOM SHEET: CHỌN NHIỀU NHÂN VIÊN
  void _showSelectMultiEmployeesSheet({bool isForRelease = false}) {
    String query = '';
    showAppModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final hasOptions = _scheduleEmployeeOptions.isNotEmpty;
            final count = hasOptions ? _scheduleEmployeeOptions.length : _employees.length;

            final filteredIndices = <int>[];
            for (int i = 0; i < count; i++) {
              final name = hasOptions ? _scheduleEmployeeOptions[i].fullName : _employees[i].fullName;
              final code = hasOptions ? _scheduleEmployeeOptions[i].employeeCode : _employees[i].code;
              if (query.isEmpty ||
                  name.toLowerCase().contains(query.toLowerCase()) ||
                  code.toLowerCase().contains(query.toLowerCase())) {
                filteredIndices.add(i);
              }
            }

            final currentSelection = isForRelease ? _releaseEmployeeIds : _scheduleSelectedEmployeeIds;

            return Container(
              height: MediaQuery.of(ctx).size.height * 0.75,
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'hrm_schedule.chon_nhieu_nhan_vien_da_chon'.tr(args: {'length': currentSelection.length}),
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                      ),
                      IconButton(icon: const Icon(LucideIcons.x, size: 20), onPressed: () => Navigator.pop(ctx)),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    onChanged: (val) => setModalState(() => query = val),
                    decoration: InputDecoration(
                      hintText: 'hrm_schedule.tim_theo_ma_hoac_ten_nhan_vien'.tr(),
                      prefixIcon: const Icon(LucideIcons.search, size: 18),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: ListView.separated(
                      itemCount: filteredIndices.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (ctx, i) {
                        final idx = filteredIndices[i];
                        final empId = hasOptions ? _scheduleEmployeeOptions[idx].employeeId : _employees[idx].id;
                        final empName = hasOptions ? _scheduleEmployeeOptions[idx].fullName : _employees[idx].fullName;
                        final empCode = hasOptions ? _scheduleEmployeeOptions[idx].employeeCode : _employees[idx].code;
                        final dept = hasOptions
                            ? (_scheduleEmployeeOptions[idx].department ?? 'hrm_schedule.nhan_su'.tr())
                            : (_employees[idx].department.isNotEmpty
                                  ? _employees[idx].department
                                  : 'hrm_schedule.nhan_su'.tr());

                        final isSelected = currentSelection.contains(empId);
                        return CheckboxListTile(
                          value: isSelected,
                          activeColor: isForRelease ? WebPalette.danger500 : WebPalette.info500, checkColor: Colors.white,
                          onChanged: (val) {
                            setModalState(() {
                              if (val == true) {
                                currentSelection.add(empId);
                              } else {
                                currentSelection.remove(empId);
                              }
                            });
                            _setState(() {});
                          },
                          title: Text(empName, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                          subtitle: Text('$empCode • $dept', style: const TextStyle(fontSize: 11)),
                          controlAffinity: ListTileControlAffinity.trailing,
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () => Navigator.pop(ctx),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: isForRelease ? WebPalette.danger500 : WebPalette.warning500,
                        foregroundColor: isForRelease ? Colors.white : WebPalette.neutral800,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      child: Text(
                        'hrm_schedule.hoan_tat_chon'.tr(args: {'length': currentSelection.length}),
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  // BOTTOM SHEET: LỊCH SỬ THAY ĐỔI PHÂN CA (Real backend data / 1:1 Web)
  void _showScheduleHistoryBottomSheet() {
    showAppModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) {
        return FutureBuilder<List<Map<String, dynamic>>>(
          future: _hrmService.getScheduleHistory(limit: 50),
          builder: (ctx, snapshot) {
            final isLoading = snapshot.connectionState == ConnectionState.waiting;
            final records = (snapshot.data != null && snapshot.data!.isNotEmpty)
                ? snapshot.data!
                : _recentScheduleHistory;

            return SafeArea(
              child: Container(
                height: MediaQuery.of(ctx).size.height * 0.85,
                padding: const EdgeInsets.all(16),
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
                              Text(
                                'hrm_schedule.lich_su_thay_doi_phan_ca'.tr(),
                                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                              ),
                              SizedBox(height: 2),
                              Text(
                                'hrm_schedule.cac_dot_phan_ca_huy_va_sao_chep_gan'.tr(),
                                style: TextStyle(fontSize: 11.5, color: WebPalette.neutral500),
                              ),
                            ],
                          ),
                        ),
                        IconButton(icon: const Icon(LucideIcons.x, size: 20), onPressed: () => Navigator.pop(ctx)),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Expanded(
                      child: isLoading
                          ? const Center(
                              child: SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 2)),
                            )
                          : records.isEmpty
                          ? Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(LucideIcons.history, size: 48, color: WebPalette.neutral300),
                                  SizedBox(height: 10),
                                  Text(
                                    'hrm_schedule.chua_co_lich_su_thay_doi_phan_ca'.tr(),
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.bold,
                                      color: WebPalette.neutral600,
                                    ),
                                  ),
                                  SizedBox(height: 4),
                                  Text(
                                    'hrm_schedule.khi_co_dot_phan_ca_huy_hoac_sao_chep'.tr(),
                                    style: TextStyle(fontSize: 12, color: WebPalette.neutral400),
                                    textAlign: TextAlign.center,
                                  ),
                                ],
                              ),
                            )
                          : ListView.separated(
                              itemCount: records.length,
                              separatorBuilder: (_, _) => const SizedBox(height: 14),
                              itemBuilder: (ctx, i) {
                                final item = records[i];
                                final beforeRaw = item['before'];
                                final List<String> beforeList = beforeRaw is List
                                    ? beforeRaw.map((e) => e.toString()).toList()
                                    : (beforeRaw != null && beforeRaw.toString().isNotEmpty
                                          ? [beforeRaw.toString()]
                                          : []);
                                return Container(
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: WebPalette.neutral200),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(alpha: 0.02),
                                        blurRadius: 4,
                                        offset: const Offset(0, 1),
                                      ),
                                    ],
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Text(
                                            (item['title'] ?? 'hrm_schedule.thay_lich_dinh_ky'.tr()).toString(),
                                            style: const TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.bold,
                                              color: WebPalette.neutral900,
                                            ),
                                          ),
                                          Text(
                                            (item['timestamp'] ?? '').toString(),
                                            style: const TextStyle(fontSize: 11, color: WebPalette.neutral500),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        (item['sub'] ?? item['scope'] ?? '').toString(),
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w600,
                                          color: WebPalette.warning600Xd97706,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        'hrm_schedule.nguoi_thuc_hien_2'.tr(
                                          args: {'arg1': item['actor'] ?? 'hrm_schedule.quan_tri_vien'.tr()},
                                        ),
                                        style: const TextStyle(fontSize: 11, color: WebPalette.neutral500),
                                      ),
                                      const SizedBox(height: 10),
                                      const Divider(height: 1, color: WebPalette.neutral100),
                                      const SizedBox(height: 10),
                                      Row(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Expanded(
                                            flex: 3,
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  'hrm_schedule.truoc'.tr(),
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.bold,
                                                    color: WebPalette.neutral500,
                                                  ),
                                                ),
                                                const SizedBox(height: 4),
                                                if (beforeList.isEmpty)
                                                  Text(
                                                    'common.none'.tr(),
                                                    style: TextStyle(fontSize: 11, color: WebPalette.neutral400),
                                                  )
                                                else
                                                  ...beforeList.map(
                                                    (b) => Padding(
                                                      padding: const EdgeInsets.only(bottom: 2),
                                                      child: Text(
                                                        b,
                                                        style: const TextStyle(fontSize: 11, color: WebPalette.neutral700),
                                                      ),
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          ),
                                          Expanded(
                                            flex: 2,
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  'hrm_schedule.after'.tr(),
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.bold,
                                                    color: WebPalette.neutral500,
                                                  ),
                                                ),
                                                const SizedBox(height: 4),
                                                Text(
                                                  (item['after'] ?? 'common.none'.tr()).toString(),
                                                  style: const TextStyle(fontSize: 11, color: WebPalette.neutral400),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                );
                              },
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

  void _showPickerForWeekdayShift(int weekday) {
    String searchShift = '';
    showAppModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final allShifts = [
              ..._shifts.map(
                (s) => {
                  'id': s.id,
                  'code': s.code.isNotEmpty ? s.code : 'CA',
                  'name': s.name,
                  'time': '${s.startTime}-${s.endTime}',
                },
              ),
              if (_shifts.isEmpty) ...[
                {'id': 'HC_STANDARD', 'code': 'HC', 'name': 'Ca Hành Chính', 'time': '07:30:00-17:00:00'},
                {'id': 'HC_T7', 'code': 'HC-T7', 'name': 'HC SÁNG T7', 'time': '07:30:00-11:30:00'},
              ],
            ];

            final seenCodes = <String>{};
            final uniqueShifts = allShifts.where((it) {
              final c = it['code'] as String;
              if (seenCodes.contains(c)) return false;
              seenCodes.add(c);
              return true;
            }).toList();

            final filtered = uniqueShifts.where((s) {
              if (searchShift.isEmpty) return true;
              final q = searchShift.toLowerCase();
              return (s['name'] as String).toLowerCase().contains(q) || (s['code'] as String).toLowerCase().contains(q);
            }).toList();

            final currentRule = _scheduleWeeklyRules.firstWhere(
              (r) => r.weekday == weekday,
              orElse: () => HrmWeekdayRule(weekday: weekday, dayType: 'SHIFT'),
            );
            final currentShiftId = currentRule.shiftId ?? _scheduleSelectedShiftId;

            return Container(
              height: MediaQuery.of(ctx).size.height * 0.55,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'hrm_schedule.chon_ca_cho'.tr(args: {'arg1': _weekdayName(weekday)}),
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                      ),
                      IconButton(icon: const Icon(LucideIcons.x, size: 20), onPressed: () => Navigator.pop(ctx)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    onChanged: (val) => setModalState(() => searchShift = val),
                    decoration: InputDecoration(
                      hintText: 'hrm_schedule.tim_theo_ma_hoac_ten_ca'.tr(),
                      prefixIcon: const Icon(LucideIcons.search, size: 18, color: WebPalette.neutral500),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: const BorderSide(color: WebPalette.info400X3b82f6),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: ListView.separated(
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) => const Divider(height: 1, color: WebPalette.neutral100),
                      itemBuilder: (ctx, i) {
                        final item = filtered[i];
                        final isSelected = item['id'] == currentShiftId;

                        return ListTile(
                          onTap: () {
                            _setState(() {
                              _scheduleWeeklyRules = _scheduleWeeklyRules.map((r) {
                                if (r.weekday == weekday) {
                                  return HrmWeekdayRule(
                                    weekday: weekday,
                                    dayType: 'SHIFT',
                                    shiftId: item['id'] as String,
                                  );
                                }
                                return r;
                              }).toList();
                            });
                            Navigator.pop(ctx);
                          },
                          dense: true,
                          title: Text(
                            '${item['code']} - ${item['name']}',
                            style: TextStyle(
                              fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                              color: isSelected ? WebPalette.info500 : WebPalette.neutral900,
                            ),
                          ),
                          subtitle: Text(item['time'] as String, style: const TextStyle(fontSize: 11)),
                          trailing: isSelected ? const Icon(LucideIcons.check, size: 18, color: WebPalette.info500) : null,
                        );
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  String _getEmployeeNameById(String id) {
    for (final opt in _scheduleEmployeeOptions) {
      if (opt.employeeId == id) return opt.displayName;
    }
    for (final emp in _employees) {
      if (emp.id == id) return '${emp.fullName} (${emp.code})';
    }
    return id;
  }

  String _weekdayName(int weekday) => 'hrm_schedule.weekday_$weekday'.tr();

  String _getReleaseEmployeeDisplayName() {
    if (_releaseEmployeeId == null) return 'hrm_schedule.tim_theo_ma_hoac_ten_nhan_vien'.tr();
    return _getEmployeeNameById(_releaseEmployeeId!);
  }

  String _getShiftDisplayNameById(String? shiftId) {
    if (shiftId == null || shiftId.isEmpty) return 'hrm_schedule.chon_ca'.tr();
    if (shiftId == 'HC_STANDARD') return 'HC - Ca Hành Chính (07:30-17:00)';
    if (shiftId == 'HC_T7') return 'HC-T7 - HC SÁNG T7 (07:30-11:30)';
    for (final s in _shifts) {
      if (s.id == shiftId) {
        final code = s.code.isNotEmpty ? s.code : 'CA';
        return '$code - ${s.name} (${s.startTime}-${s.endTime})';
      }
    }
    return shiftId;
  }
}
