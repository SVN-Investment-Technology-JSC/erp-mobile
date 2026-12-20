part of 'hrm_payroll_views.dart';

extension _HrmPayrollViewStateSheets on _HrmPayrollViewState {
  // --- MODAL: CẤU HÌNH LƯƠNG / OT ---
  void _showPayrollConfigBottomSheet() {
    showAppModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) {
        return Padding(
          padding: EdgeInsets.only(left: 20, right: 20, top: 20, bottom: MediaQuery.of(ctx).viewInsets.bottom + 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'hrm_ops.payroll.config.title'.tr(),
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                  ),
                  IconButton(
                    icon: const Icon(LucideIcons.x, size: 20, color: WebPalette.neutral500),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text('hrm_ops.payroll.config.subtitle'.tr(), style: TextStyle(fontSize: 11.5, color: WebPalette.neutral500)),
              const SizedBox(height: 16),
              _buildConfigAttributeRow(
                'hrm_ops.payroll.config.std_days'.tr(),
                'hrm_ops.payroll.config.std_days_val'.tr(),
              ),
              _buildConfigAttributeRow(
                'hrm_ops.payroll.config.ot_weekday'.tr(),
                'hrm_ops.payroll.config.ot_weekday_val'.tr(),
              ),
              _buildConfigAttributeRow(
                'hrm_ops.payroll.config.ot_weekend'.tr(),
                'hrm_ops.payroll.config.ot_weekend_val'.tr(),
              ),
              _buildConfigAttributeRow(
                'hrm_ops.payroll.config.ot_holiday'.tr(),
                'hrm_ops.payroll.config.ot_holiday_val'.tr(),
              ),
              _buildConfigAttributeRow('hrm_ops.payroll.config.night'.tr(), 'hrm_ops.payroll.config.night_val'.tr()),
              _buildConfigAttributeRow(
                'hrm_ops.payroll.config.insurance'.tr(),
                'hrm_ops.payroll.config.insurance_val'.tr(),
              ),
              _buildConfigAttributeRow(
                'hrm_ops.payroll.config.self_deduction'.tr(),
                'hrm_ops.payroll.config.self_deduction_val'.tr(),
              ),
              _buildConfigAttributeRow(
                'hrm_ops.payroll.config.dependent_deduction'.tr(),
                'hrm_ops.payroll.config.dependent_deduction_val'.tr(),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    widget.onNavigateToView('config');
                  },
                  icon: const Icon(LucideIcons.slidersHorizontal, size: 16),
                  label: Text('hrm_ops.payroll.config.goto_center'.tr()),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: WebPalette.neutral900,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // --- HELPER: REQUIRED FIELD LABEL WITH RED ASTERISK (1:1 WEB) ---
  Widget _buildRequiredLabel(String text) {
    return RichText(
      text: TextSpan(
        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: WebPalette.neutral700),
        children: [
          TextSpan(text: text),
          const TextSpan(
            text: ' *',
            style: TextStyle(color: WebPalette.danger400Xef4444, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }

  // --- MODAL: TẠO KỲ LƯƠNG MỚI (MATCHING WEB 1:1) ---
  void _showCreatePayrollPeriodDialog() {
    final now = DateTime.now();
    final codeCtrl = TextEditingController();
    String? selectedTimesheetCode;
    String? selectedTimesheetName;
    DateTime? paymentDate;
    bool isSubmitting = false;

    final lockedOptions = [
      {'code': 'KC-2026-10', 'name': 'hrm_ops.payroll.create.ts1'.tr()},
      {'code': 'KC-2026-09', 'name': 'hrm_ops.payroll.create.ts2'.tr()},
      {'code': 'KC-2026-08', 'name': 'hrm_ops.payroll.create.ts3'.tr()},
    ];

    showAppModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (modalCtx, setModalState) {
            return Padding(
              padding: EdgeInsets.only(left: 20, right: 20, top: 20, bottom: MediaQuery.of(ctx).viewInsets.bottom + 20),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'hrm_ops.payroll.create.title'.tr(),
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                        ),
                        IconButton(
                          icon: const Icon(LucideIcons.x, size: 20, color: WebPalette.neutral500),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),

                    // 1. Mã kỳ (VD: KL-2026-09) *
                    _buildRequiredLabel('hrm_ops.payroll.create.code_label'.tr()),
                    const SizedBox(height: 8),
                    TextField(
                      controller: codeCtrl,
                      style: const TextStyle(fontSize: 13, color: WebPalette.neutral900),
                      decoration: InputDecoration(
                        filled: true,
                        fillColor: Colors.white,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: const BorderSide(color: WebPalette.neutral300),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: const BorderSide(color: WebPalette.neutral300),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: const BorderSide(color: WebPalette.info500, width: 1.5),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // 2. Bảng công đã khóa *
                    _buildRequiredLabel('hrm_ops.payroll.create.timesheet_label'.tr()),
                    const SizedBox(height: 8),
                    InkWell(
                      onTap: () {
                        _showSelectLockedTimesheetSheet(
                          context: ctx,
                          options: lockedOptions,
                          currentSelected: selectedTimesheetCode,
                          onSelected: (code, name) {
                            setModalState(() {
                              selectedTimesheetCode = code;
                              selectedTimesheetName = name;
                            });
                          },
                        );
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: WebPalette.neutral300),
                        ),
                        child: Row(
                          children: [
                            const Icon(LucideIcons.search, size: 17, color: WebPalette.neutral400),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                selectedTimesheetName ?? 'hrm_ops.payroll.create.timesheet_hint'.tr(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: selectedTimesheetName != null
                                      ? WebPalette.neutral900
                                      : WebPalette.neutral400,
                                ),
                              ),
                            ),
                            const Icon(LucideIcons.chevronDown, size: 18, color: WebPalette.neutral500),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // 3. Ngày trả lương dự kiến *
                    _buildRequiredLabel('hrm_ops.payroll.create.pay_date_label'.tr()),
                    const SizedBox(height: 8),
                    InkWell(
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: paymentDate ?? DateTime(now.year, now.month + 1, 5),
                          firstDate: DateTime(2025),
                          lastDate: DateTime(2030),
                        );
                        if (picked != null) {
                          setModalState(() => paymentDate = picked);
                        }
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: WebPalette.neutral300),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              paymentDate != null
                                  ? '${paymentDate!.day.toString().padLeft(2, '0')}/${paymentDate!.month.toString().padLeft(2, '0')}/${paymentDate!.year}'
                                  : 'dd/mm/yyyy',
                              style: TextStyle(
                                fontSize: 13,
                                color: paymentDate != null ? WebPalette.neutral900 : WebPalette.neutral400,
                              ),
                            ),
                            const Icon(LucideIcons.calendar, size: 16, color: WebPalette.neutral400),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Actions Footer (Hủy | Xác nhận) matching Web 1:1
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        OutlinedButton(
                          onPressed: () => Navigator.pop(ctx),
                          style: OutlinedButton.styleFrom(
                            backgroundColor: WebPalette.neutral50,
                            foregroundColor: WebPalette.neutral700,
                            side: const BorderSide(color: WebPalette.neutral300),
                            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 11),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                          child: Text(
                            'common.cancel'.tr(),
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                          ),
                        ),
                        const SizedBox(width: 10),
                        ElevatedButton(
                          onPressed: isSubmitting
                              ? null
                              : () async {
                                  final code = codeCtrl.text.trim();
                                  if (code.isEmpty) {
                                    ScaffoldMessenger.of(
                                      context,
                                    ).showSnackBar(SnackBar(content: Text('hrm_ops.payroll.create.err_code'.tr())));
                                    return;
                                  }
                                  if (selectedTimesheetName == null) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text('hrm_ops.payroll.create.err_timesheet'.tr())),
                                    );
                                    return;
                                  }
                                  if (paymentDate == null) {
                                    ScaffoldMessenger.of(
                                      context,
                                    ).showSnackBar(SnackBar(content: Text('hrm_ops.payroll.create.err_pay_date'.tr())));
                                    return;
                                  }

                                  setModalState(() => isSubmitting = true);
                                  final paymentDateIso =
                                      '${paymentDate!.year}-${paymentDate!.month.toString().padLeft(2, '0')}-${paymentDate!.day.toString().padLeft(2, '0')}';

                                  final payload = {
                                    'periodCode': code,
                                    'code': code,
                                    'name': 'hrm_ops.payroll.create.default_name'.tr(args: {'code': code}),
                                    'timesheetPeriodId': selectedTimesheetName,
                                    'paymentDate': paymentDateIso,
                                  };

                                  final ok = await widget.hrmService.createPayrollPeriod(payload);
                                  if (ok) {
                                    await widget.onRefreshData();
                                  }

                                  if (ctx.mounted) Navigator.pop(ctx);
                                  if (!mounted) return;
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        ok
                                            ? 'hrm_ops.payroll.create.success'.tr(args: {'code': code})
                                            : 'Không thể tạo kỳ lương. Vui lòng kiểm tra lại kỳ công đã chốt.',
                                      ),
                                      backgroundColor: ok ? WebPalette.success600X059669 : Colors.redAccent,
                                    ),
                                  );
                                },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: WebPalette.primary600Xeab308, // Web yellow
                            foregroundColor: WebPalette.neutral900,
                            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 11),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            elevation: 0,
                          ),
                          child: isSubmitting
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: WebPalette.neutral900),
                                )
                              : Text(
                                  'common.confirm'.tr(),
                                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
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

  // --- BOTTOM SHEET: CHỌN BẢNG CÔNG ĐÃ KHÓA (TÌM KIẾM HỖ TRỢ TIẾNG VIỆT) ---
  void _showSelectLockedTimesheetSheet({
    required BuildContext context,
    required List<Map<String, String>> options,
    required String? currentSelected,
    required void Function(String code, String name) onSelected,
  }) {
    String search = '';
    final searchCtrl = TextEditingController();

    showAppModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (pickerCtx) {
        return StatefulBuilder(
          builder: (pCtx, setPickerState) {
            final filtered = options.where((o) {
              if (search.isEmpty) return true;
              final q = search.toLowerCase();
              final code = (o['code'] ?? '').toLowerCase();
              final name = (o['name'] ?? '').toLowerCase();
              return code.contains(q) || name.contains(q);
            }).toList();

            return Padding(
              padding: EdgeInsets.only(
                left: 16,
                right: 16,
                top: 16,
                bottom: MediaQuery.of(pickerCtx).viewInsets.bottom + 20,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'hrm_ops.payroll.picker.title'.tr(),
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                      ),
                      IconButton(
                        icon: const Icon(LucideIcons.x, size: 20, color: WebPalette.neutral500),
                        onPressed: () => Navigator.pop(pickerCtx),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: searchCtrl,
                    onChanged: (v) => setPickerState(() => search = v.trim()),
                    style: const TextStyle(fontSize: 13),
                    decoration: InputDecoration(
                      hintText: 'hrm_ops.payroll.picker.search_hint'.tr(),
                      prefixIcon: const Icon(LucideIcons.search, size: 18, color: WebPalette.neutral500),
                      filled: true,
                      fillColor: WebPalette.neutral50,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: const BorderSide(color: WebPalette.neutral300),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: const BorderSide(color: WebPalette.neutral300),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 250),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) => const Divider(height: 1, color: WebPalette.neutral100),
                      itemBuilder: (context, i) {
                        final item = filtered[i];
                        final isChosen = item['code'] == currentSelected;
                        return ListTile(
                          contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          title: Text(
                            item['name'] ?? '',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: isChosen ? FontWeight.bold : FontWeight.w500,
                              color: isChosen ? WebPalette.info500 : WebPalette.neutral900,
                            ),
                          ),
                          subtitle: Text(
                            'hrm_ops.payroll.picker.code'.tr(args: {'code': item['code']}),
                            style: const TextStyle(fontSize: 11, color: WebPalette.neutral500),
                          ),
                          trailing: isChosen ? const Icon(LucideIcons.check, size: 18, color: WebPalette.info500) : null,
                          onTap: () {
                            onSelected(item['code']!, item['name']!);
                            Navigator.pop(pickerCtx);
                          },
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

  // --- MODAL: CHI TIẾT KỲ LƯƠNG ---
  void _showPayrollPeriodDetailBottomSheet(Map<String, dynamic> p) {
    showAppModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) {
        return Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    p['name'] ?? 'hrm_ops.payroll.detail.default_title'.tr(),
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                  ),
                  IconButton(
                    icon: const Icon(LucideIcons.x, size: 20, color: WebPalette.neutral500),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _buildConfigAttributeRow('hrm_ops.payroll.detail.code'.tr(), p['code']?.toString() ?? 'N/A'),
              _buildConfigAttributeRow(
                'hrm_ops.payroll.detail.timesheet'.tr(),
                p['timesheetPeriod']?.toString() ?? 'hrm_ops.payroll.detail.timesheet_default'.tr(),
              ),
              _buildConfigAttributeRow(
                'hrm_ops.payroll.detail.pay_date'.tr(),
                p['paymentDate']?.toString() ?? '05/11/2026',
              ),
              _buildConfigAttributeRow(
                'hrm_ops.payroll.detail.employees'.tr(),
                'hrm_ops.payroll.detail.employees_val'.tr(args: {'count': p['employeeCount'] ?? 12}),
              ),
              _buildConfigAttributeRow(
                'hrm_ops.payroll.detail.gross'.tr(),
                widget.formatCurrency((p['totalGross'] as num?)?.toDouble() ?? 125000000.0),
              ),
              _buildConfigAttributeRow(
                'hrm_ops.payroll.detail.net'.tr(),
                widget.formatCurrency((p['totalNet'] as num?)?.toDouble() ?? 108500000.0),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(ctx),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  child: Text('common.close'.tr()),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildConfigAttributeRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 150,
            child: Text(
              label,
              style: const TextStyle(fontSize: 12, color: WebPalette.neutral500, fontWeight: FontWeight.w500),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 12, color: WebPalette.neutral900, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
