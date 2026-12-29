part of 'request_form_dialog.dart';

// ============================================================================
// 1. FORM ĐƠN XIN NGHỈ (MATCHING SCREENSHOT 1, 2, 3 1:1)
// ============================================================================
Widget _buildLeaveForm({
  required BuildContext context,
  required StateSetter setModalState,
  required List<HrmRequestReason> reasons,
  required HrmRequestReason selectedReason,
  required ValueChanged<HrmRequestReason> onReasonChanged,
  required TextEditingController descController,
  required List<TimeInterval> intervals,
  VoidCallback? onClearError,
  Widget? fundSummary,
}) {
  // Compute total days across all intervals
  final totalDays = intervals.fold<double>(0.0, (acc, item) => acc + item.days);

  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      // Lý do * (Đồng bộ 1:1 với Web ESS - Có lương / Không lương / Trừ quỹ phép năm)
      _buildReasonSelectorField(
        context: context,
        label: 'Lý do *',
        reasons: reasons,
        selectedReason: selectedReason,
        onReasonChanged: onReasonChanged,
        showPaid: true,
        isLeave: true,
      ),
      if (fundSummary != null) ...[
        const SizedBox(height: 8),
        fundSummary,
      ],
      const SizedBox(height: 14),

      // Mô tả (nhập thêm chi tiết nếu cần)
      const Text('Mô tả (nhập thêm chi tiết nếu cần)', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: WebPalette.neutral800)),
      const SizedBox(height: 6),
      _buildTextField(
        controller: descController,
        hint: 'Nhập thêm chi tiết nếu cần (không bắt buộc)...',
        maxLines: 3,
      ),
      const SizedBox(height: 14),

      // ==========================================
      // DANH SÁCH CÁC KHOẢNG NGHỈ (KHOẢNG 1, KHOẢNG 2...)
      // ==========================================
      for (int i = 0; i < intervals.length; i++) ...[
        if (intervals.length > 1) ...[
          if (i > 0) const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Khoảng nghỉ ${i + 1}',
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: WebPalette.neutral800),
              ),
              if (i > 0)
                InkWell(
                  onTap: () {
                    setModalState(() {
                      intervals.removeAt(i);
                    });
                  },
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                    child: Row(
                      children: [
                        Icon(LucideIcons.trash2, size: 16, color: WebPalette.danger500),
                        SizedBox(width: 3),
                        Text(
                          'Xoá',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: WebPalette.danger500),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
        ] else if (i > 0) ...[
          const SizedBox(height: 14),
        ],

        _buildDateTimeRangeRow(
          context: context,
          fromLabel: intervals.length > 1 ? 'Từ ngày giờ nghỉ *' : 'Từ ngày giờ *',
          toLabel: intervals.length > 1 ? 'Đến ngày giờ nghỉ *' : 'Đến ngày giờ *',
          fromDate: intervals[i].fromDate,
          toDate: intervals[i].toDate,
          fromTime: intervals[i].fromTime,
          toTime: intervals[i].toTime,
          errorText: intervals[i].error,
          onPickFromDate: (d) => setModalState(() {
            intervals[i].fromDate = d;
            if (intervals[i].toDate.isBefore(d)) intervals[i].toDate = d;
            onClearError?.call();
          }),
          onPickToDate: (d) => setModalState(() {
            intervals[i].toDate = d;
            onClearError?.call();
          }),
          onPickFromTime: (t) => setModalState(() {
            intervals[i].fromTime = t;
            onClearError?.call();
          }),
          onPickToTime: (t) => setModalState(() {
            intervals[i].toTime = t;
            onClearError?.call();
          }),
        ),
        if (i < intervals.length - 1) const SizedBox(height: 14),
      ],
      const SizedBox(height: 12),

      // Nút Thêm khoảng nghỉ & helper text bên dưới
      OutlinedButton.icon(
        onPressed: () {
          setModalState(() {
            final last = intervals.last;
            final nextDate = last.toDate.add(const Duration(days: 1));
            intervals.add(
              TimeInterval(
                fromDate: nextDate,
                toDate: nextDate,
                fromTime: const TimeOfDay(hour: 7, minute: 30),
                toTime: const TimeOfDay(hour: 17, minute: 0),
                kind: 'leave',
              ),
            );
          });
        },
        icon: const Icon(LucideIcons.plus, size: 16, color: WebPalette.neutral800),
        label: const Text('Thêm khoảng nghỉ', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: WebPalette.neutral800)),
        style: OutlinedButton.styleFrom(
          side: const BorderSide(color: WebPalette.neutral300),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        ),
      ),
      if (intervals.length > 1) ...[
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(top: 2),
              child: Icon(LucideIcons.info, size: 14, color: WebPalette.neutral500),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                'Đơn nghỉ nhiều khoản: tạo trong một giao dịch (${intervals.length} khoản), duyệt/hủy cùng nhau.',
                style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500, height: 1.35),
              ),
            ),
          ],
        ),
      ],
      const SizedBox(height: 16),

      // ==========================================
      // THẺ TÍNH TOÁN SỐ NGÀY NGHỈ & BẢNG KHOẢN (MATCHING SCREENSHOT 3)
      // ==========================================
      Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: WebPalette.neutral50,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: WebPalette.neutral200),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 8,
              runSpacing: 2,
              children: [
                const Text('Số ngày nghỉ tính toán', style: TextStyle(fontSize: 11.5, color: WebPalette.neutral500)),
                if (intervals.length > 1)
                  Text(
                    '${totalDays.toStringAsFixed(totalDays % 1 == 0 ? 0 : 1)} ngày (${intervals.length} khoảng)',
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: WebPalette.info700X1e40af),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            if (intervals.length == 1) ...[
              Text(
                '${totalDays.toStringAsFixed(totalDays % 1 == 0 ? 0 : 1)} ngày (Trọn ${totalDays.toStringAsFixed(totalDays % 1 == 0 ? 0 : 1)} ngày công)',
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: WebPalette.info700X1e40af),
              ),
              if (intervals[0].error != null) ...[
                const SizedBox(height: 4),
                Text(
                  intervals[0].error!,
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: WebPalette.danger500),
                ),
              ],
            ] else ...[
              const SizedBox(height: 8),
              // Bảng chi tiết từng khoảng (Matching Screenshot 3)
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: WebPalette.neutral200),
                ),
                child: Column(
                  children: [
                    // Table Header
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                      decoration: const BoxDecoration(
                        color: WebPalette.primary200Xfef9c3, // Light yellow matching Web
                        borderRadius: BorderRadius.vertical(top: Radius.circular(7)),
                      ),
                      child: const Row(
                        children: [
                          Expanded(flex: 3, child: Text('Khoản', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: WebPalette.warning800X854d0e))),
                          Expanded(flex: 5, child: Text('Thời gian', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: WebPalette.warning800X854d0e))),
                          Expanded(flex: 2, child: Text('Số ngày', textAlign: TextAlign.right, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: WebPalette.warning800X854d0e))),
                        ],
                      ),
                    ),
                    // Table Rows
                    for (int i = 0; i < intervals.length; i++) ...[
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(flex: 3, child: Text('Khoảng nghỉ ${i + 1}', style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral700))),
                            Expanded(
                              flex: 5,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${intervals[i].fromDate.day}/${intervals[i].fromDate.month} ${_formatTime(intervals[i].fromTime)} - ${intervals[i].toDate.day}/${intervals[i].toDate.month} ${_formatTime(intervals[i].toTime)}',
                                    style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral700),
                                  ),
                                  if (intervals[i].error != null) ...[
                                    const SizedBox(height: 3),
                                    Text(
                                      intervals[i].error!,
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: WebPalette.danger500,
                                        height: 1.3,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            Expanded(
                              flex: 2,
                              child: Text(
                                '${intervals[i].days.toStringAsFixed(intervals[i].days % 1 == 0 ? 0 : 1)} ngày',
                                textAlign: TextAlign.right,
                                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: WebPalette.neutral900),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (i < intervals.length - 1) const Divider(height: 1, color: WebPalette.neutral100),
                    ],
                    // Table Footer: Tổng cộng
                    const Divider(height: 1, color: WebPalette.neutral200),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                      decoration: const BoxDecoration(
                        color: WebPalette.neutral50,
                        borderRadius: BorderRadius.vertical(bottom: Radius.circular(7)),
                      ),
                      child: Row(
                        children: [
                          const Expanded(flex: 8, child: Text('Tổng cộng', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: WebPalette.neutral900))),
                          Expanded(
                            flex: 2,
                            child: Text(
                              '${totalDays.toStringAsFixed(totalDays % 1 == 0 ? 0 : 1)} ngày',
                              textAlign: TextAlign.right,
                              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: WebPalette.info700X1e40af),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    ],
  );
}

// ============================================================================
// 2. FORM ĐƠN TĂNG CA (HỖ TRỢ THÊM KHOẢNG LÀM THÊM)
// ============================================================================
Widget _buildOvertimeForm({
  required BuildContext context,
  required StateSetter setModalState,
  required List<HrmRequestReason> reasons,
  required HrmRequestReason selectedReason,
  required ValueChanged<HrmRequestReason> onReasonChanged,
  required TextEditingController descController,
  required List<TimeInterval> intervals,
  String nextDayRest = 'NONE',
  ValueChanged<String>? onNextDayRestChanged,
  required List<ProjectItem> projects,
  required ProjectItem? selectedProject,
  required ValueChanged<ProjectItem?> onProjectChanged,
  VoidCallback? onClearError,
}) {
  final totalHours = intervals.fold<double>(0.0, (acc, item) => acc + item.hours);

  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      // Lý do * (Chọn từ danh mục request_reasons - Đồng bộ 1:1 với Web ESS)
      _buildReasonSelectorField(
        context: context,
        label: 'Lý do *',
        reasons: reasons,
        selectedReason: selectedReason,
        onReasonChanged: onReasonChanged,
        showPaid: true,
      ),
      const SizedBox(height: 14),

      // Mô tả nội dung công việc làm thêm (bắt buộc 1:1 với Web `descriptionMandatoryFor('ot')`)
      const Text(
        'Mô tả nội dung công việc làm thêm *',
        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: WebPalette.neutral800),
      ),
      const SizedBox(height: 6),
      _buildTextField(
        controller: descController,
        hint: 'Nhập mô tả chi tiết công việc và lý do làm thêm (bắt buộc)...',
        maxLines: 3,
      ),
      const SizedBox(height: 14),

      // Danh sách khoảng làm thêm
      for (int i = 0; i < intervals.length; i++) ...[
        if (i > 0) ...[
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Khoảng làm thêm ${i + 1}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: WebPalette.neutral800)),
              InkWell(
                onTap: () => setModalState(() => intervals.removeAt(i)),
                child: const Row(
                  children: [
                    Icon(LucideIcons.trash2, size: 16, color: WebPalette.danger500),
                    SizedBox(width: 3),
                    Text('Xoá', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: WebPalette.danger500)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
        ],

        // 1. Ngày làm thêm (Chỉ chọn 1 ngày duy nhất cho mỗi khoảng, đồng bộ 1:1 với Web)
        Text(
          i == 0 ? 'Ngày làm thêm *' : 'Ngày làm thêm (khoảng ${i + 1}) *',
          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: WebPalette.neutral800),
        ),
        const SizedBox(height: 6),
        _buildDateCapsule(
          context: context,
          date: intervals[i].fromDate,
          onSelected: (d) => setModalState(() {
            intervals[i].fromDate = d;
            intervals[i].syncOtOvernightDate();
            onClearError?.call();
          }),
        ),
        const SizedBox(height: 10),

        // 2. Từ giờ & Đến giờ (Đặt cạnh nhau trên 1 hàng như Web)
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Từ giờ *',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: WebPalette.neutral800),
                  ),
                  const SizedBox(height: 6),
                  _buildTimeCapsule(
                    context: context,
                    time: intervals[i].fromTime,
                    label: 'giờ bắt đầu',
                    onSelected: (t) => setModalState(() {
                      intervals[i].fromTime = t;
                      intervals[i].syncOtOvernightDate();
                      onClearError?.call();
                    }),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Đến giờ *',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: WebPalette.neutral800),
                  ),
                  const SizedBox(height: 6),
                  _buildTimeCapsule(
                    context: context,
                    time: intervals[i].toTime,
                    label: 'giờ kết thúc',
                    onSelected: (t) => setModalState(() {
                      intervals[i].toTime = t;
                      intervals[i].syncOtOvernightDate();
                      onClearError?.call();
                    }),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (intervals[i].error != null && intervals[i].error!.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            intervals[i].error!,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: WebPalette.danger500,
              height: 1.35,
            ),
          ),
        ],
        const SizedBox(height: 10),

        // Sáng hôm sau (Khớp 1:1 với Web: Làm việc bình thường / Nghỉ nửa ngày / Nghỉ cả ngày)
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Sáng hôm sau',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: WebPalette.neutral800),
            ),
            const SizedBox(height: 6),
            _buildDropdownContainer(
              value: intervals[i].nextDayRest == 'HALF'
                  ? 'Nghỉ nửa ngày'
                  : (intervals[i].nextDayRest == 'FULL' ? 'Nghỉ cả ngày' : 'Làm việc bình thường'),
              hint: 'Làm việc bình thường',
              items: const ['Làm việc bình thường', 'Nghỉ nửa ngày', 'Nghỉ cả ngày'],
              onChanged: (v) {
                setModalState(() {
                  if (v == 'Nghỉ nửa ngày') {
                    intervals[i].nextDayRest = 'HALF';
                  } else if (v == 'Nghỉ cả ngày') {
                    intervals[i].nextDayRest = 'FULL';
                  } else {
                    intervals[i].nextDayRest = 'NONE';
                  }
                });
              },
            ),
          ],
        ),
      ],
      const SizedBox(height: 12),

      // + Thêm khoảng làm thêm button
      OutlinedButton.icon(
        onPressed: () {
          setModalState(() {
            final last = intervals.last;
            final nextDate = last.toDate.add(const Duration(days: 1));
            intervals.add(
              TimeInterval(
                fromDate: nextDate,
                toDate: nextDate,
                fromTime: const TimeOfDay(hour: 17, minute: 30),
                toTime: const TimeOfDay(hour: 20, minute: 30),
                kind: 'ot',
                nextDayRest: 'NONE',
              ),
            );
          });
        },
        icon: const Icon(LucideIcons.plus, size: 16, color: WebPalette.neutral800),
        label: const Text('Thêm khoảng làm thêm', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: WebPalette.neutral800)),
        style: OutlinedButton.styleFrom(
          side: const BorderSide(color: WebPalette.neutral300),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        ),
      ),
      const SizedBox(height: 14),

      // Bảng chi tiết từng khoảng làm thêm (Đồng bộ 1:1 với Web ESS)
      Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: WebPalette.neutral200),
        ),
        child: Column(
          children: [
            // Table Header
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: const BoxDecoration(
                color: WebPalette.primary200Xfef9c3, // Light yellow matching Web
                borderRadius: BorderRadius.vertical(top: Radius.circular(7)),
              ),
              child: const Row(
                children: [
                  Expanded(flex: 3, child: Text('Khoản', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: WebPalette.warning800X854d0e))),
                  Expanded(flex: 5, child: Text('Thời gian', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: WebPalette.warning800X854d0e))),
                  Expanded(flex: 2, child: Text('Số giờ', textAlign: TextAlign.right, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: WebPalette.warning800X854d0e))),
                ],
              ),
            ),
            // Table Rows
            for (int i = 0; i < intervals.length; i++) ...[
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 3, child: Text('Khoảng làm thêm ${i + 1}', style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral700))),
                    Expanded(
                      flex: 5,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            intervals[i].fromDate.year == intervals[i].toDate.year &&
                                    intervals[i].fromDate.month == intervals[i].toDate.month &&
                                    intervals[i].fromDate.day == intervals[i].toDate.day
                                ? '${intervals[i].fromDate.day.toString().padLeft(2, '0')}/${intervals[i].fromDate.month.toString().padLeft(2, '0')} ${_formatTime(intervals[i].fromTime)} - ${_formatTime(intervals[i].toTime)}'
                                : '${intervals[i].fromDate.day.toString().padLeft(2, '0')}/${intervals[i].fromDate.month.toString().padLeft(2, '0')} ${_formatTime(intervals[i].fromTime)} - ${intervals[i].toDate.day.toString().padLeft(2, '0')}/${intervals[i].toDate.month.toString().padLeft(2, '0')} ${_formatTime(intervals[i].toTime)}',
                            style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral700),
                          ),
                          if (intervals[i].nextDayRest != 'NONE') ...[
                            const SizedBox(height: 2),
                            Text(
                              'Sáng hôm sau: ${intervals[i].nextDayRest == 'HALF' ? 'Nghỉ nửa ngày' : 'Nghỉ cả ngày'}',
                              style: const TextStyle(fontSize: 10.5, color: WebPalette.neutral500),
                            ),
                          ],
                          if (intervals[i].error != null) ...[
                            const SizedBox(height: 3),
                            Text(
                              intervals[i].error!,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: WebPalette.danger500,
                                height: 1.3,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text(
                        '${intervals[i].hours.toStringAsFixed(intervals[i].hours % 1 == 0 ? 0 : 1)} giờ',
                        textAlign: TextAlign.right,
                        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: WebPalette.neutral900),
                      ),
                    ),
                  ],
                ),
              ),
              if (i < intervals.length - 1) const Divider(height: 1, color: WebPalette.neutral100),
            ],
            // Table Footer: Tổng cộng
            const Divider(height: 1, color: WebPalette.neutral200),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: const BoxDecoration(
                color: WebPalette.neutral50,
                borderRadius: BorderRadius.vertical(bottom: Radius.circular(7)),
              ),
              child: Row(
                children: [
                  const Expanded(flex: 8, child: Text('Tổng cộng', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: WebPalette.neutral900))),
                  Expanded(
                    flex: 2,
                    child: Text(
                      '${totalHours.toStringAsFixed(totalHours % 1 == 0 ? 0 : 1)} giờ',
                      textAlign: TextAlign.right,
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: WebPalette.info700X1e40af),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 14),

      // Dự án liên quan (Workspace)
      _buildProjectSelectorField(
        context: context,
        projects: projects,
        selectedProject: selectedProject,
        onProjectChanged: onProjectChanged,
        label: 'Dự án liên quan (Workspace)',
      ),
    ],
  );
}

