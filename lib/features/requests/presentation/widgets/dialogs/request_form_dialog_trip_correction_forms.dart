part of 'request_form_dialog.dart';

// ============================================================================
// 3. FORM ĐƠN CÔNG TÁC (HỖ TRỢ THÊM KHOẢNG CÔNG TÁC)
// ============================================================================
Widget _buildBusinessTripForm({
  required BuildContext context,
  required StateSetter setModalState,
  required List<HrmRequestReason> reasons,
  required HrmRequestReason selectedReason,
  required ValueChanged<HrmRequestReason> onReasonChanged,
  required TextEditingController descController,
  required List<TimeInterval> intervals,
  required String tripScope,
  required ValueChanged<String> onTripScopeChanged,
  required TextEditingController locationCtrl,
  required TextEditingController deptCtrl,
  required String transport,
  required ValueChanged<String> onTransportChanged,
  required String externalVehicle,
  required ValueChanged<String> onExternalVehicleChanged,
  required List<ProjectItem> projects,
  required ProjectItem? selectedProject,
  required ValueChanged<ProjectItem?> onProjectChanged,
  VoidCallback? onClearError,
}) {
  final scopeOptions = [
    'Công tác trong nước (Nội địa)',
    'Công tác nước ngoài (Quốc tế)',
    'Công tác nội bộ liên chi nhánh',
  ];

  // Mục 4 (2026-12-03): Gỡ chọn "Xe công ty" cũ ở đơn công tác (điều xe làm trong Lịch biểu).
  final transportOptions = [
    'Không cần phương tiện',
    'Phương tiện ngoài (tự sắp xếp)',
  ];

  final externalOptions = [
    'Taxi hoặc xe ngoài',
    'Máy bay',
    'Xe cá nhân',
    'Phương tiện khác',
  ];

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
        showPaid: false,
      ),
      const SizedBox(height: 14),

      // Nội dung công việc công tác * (bắt buộc 1:1 với Web `descriptionMandatoryFor('business_trip')`)
      const Text(
        'Nội dung công việc công tác *',
        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF1E293B)),
      ),
      const SizedBox(height: 6),
      _buildTextField(
        controller: descController,
        hint: 'Nhập chi tiết nhiệm vụ và nội dung công việc thực hiện trong chuyến công tác (bắt buộc)...',
        maxLines: 3,
      ),
      const SizedBox(height: 14),

      // Danh sách khoảng công tác
      for (int i = 0; i < intervals.length; i++) ...[
        if (i > 0) ...[
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Khoảng công tác ${i + 1}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Color(0xFF1E293B))),
              InkWell(
                onTap: () => setModalState(() => intervals.removeAt(i)),
                child: const Row(
                  children: [
                    Icon(Icons.delete_outline_rounded, size: 16, color: Color(0xFFDC2626)),
                    SizedBox(width: 3),
                    Text('Xoá', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFFDC2626))),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
        ],

        _buildDateTimeRangeRow(
          context: context,
          fromLabel: i == 0 ? 'Từ ngày giờ *' : 'Từ ngày giờ công tác *',
          toLabel: i == 0 ? 'Đến ngày giờ *' : 'Đến ngày giờ công tác *',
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
      ],
      const SizedBox(height: 10),

      // + Thêm khoảng công tác button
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
                kind: 'business_trip',
              ),
            );
          });
        },
        icon: const Icon(Icons.add_rounded, size: 16, color: Color(0xFF1E293B)),
        label: const Text('Thêm khoảng công tác', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF1E293B))),
        style: OutlinedButton.styleFrom(
          side: const BorderSide(color: Color(0xFFCBD5E1)),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        ),
      ),
      const SizedBox(height: 14),

      // Row: Hình thức công tác * | Phòng ban công tác / cử đi
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Hình thức công tác *', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF1E293B))),
                const SizedBox(height: 6),
                _buildDropdownContainer(
                  value: tripScope,
                  hint: 'Chọn hình thức...',
                  items: scopeOptions,
                  onChanged: (v) {
                    if (v != null) onTripScopeChanged(v);
                  },
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Phòng ban công tác / cử đi', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF1E293B))),
                const SizedBox(height: 6),
                _buildTextField(
                  controller: deptCtrl,
                  hint: 'Phòng ban cử đi...',
                  maxLines: 1,
                ),
              ],
            ),
          ),
        ],
      ),
      const SizedBox(height: 14),

      // Địa điểm công tác *
      const Text('Địa điểm công tác *', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF1E293B))),
      const SizedBox(height: 6),
      _buildTextField(
        controller: locationCtrl,
        hint: 'VD: Trạm biến áp 500kV Phố Nối, NM Đắc Sin 1...',
        maxLines: 1,
      ),
      const SizedBox(height: 14),

      // Phương tiện di chuyển
      const Text('Phương tiện di chuyển', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF1E293B))),
      const SizedBox(height: 6),
      _buildDropdownContainer(
        value: transport,
        hint: 'Không cần phương tiện',
        items: transportOptions,
        onChanged: (v) {
          if (v != null) onTransportChanged(v);
        },
      ),
      if (transport == 'Phương tiện ngoài (tự sắp xếp)') ...[
        const SizedBox(height: 10),
        const Text('Loại phương tiện *', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF1E293B))),
        const SizedBox(height: 6),
        _buildDropdownContainer(
          value: externalVehicle,
          hint: 'Chọn loại phương tiện...',
          items: externalOptions,
          onChanged: (v) {
            if (v != null) onExternalVehicleChanged(v);
          },
        ),
      ],
      const SizedBox(height: 14),

      // Card: Dự trù kinh phí & Phụ phí công tác
      Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.attach_money_rounded, size: 18, color: Color(0xFF059669)),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          'Dự trù kinh phí & Phụ phí công tác',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF1E293B)),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: () {},
                  icon: const Icon(Icons.add, size: 14, color: Color(0xFF1E293B)),
                  label: const Text('+ Thêm phụ phí', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF1E293B))),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Color(0xFFCBD5E1)),
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'Chưa có phụ phí dự trù. Bấm "Thêm phụ phí" để khai báo vé xe, khách sạn, tiền ăn...',
              style: TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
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

// ============================================================================
// 4. FORM ĐƠN GIẢI TRÌNH CHẤM CÔNG (MATCHING SCREENSHOT 5)
// ============================================================================
Widget _buildCorrectionForm({
  required BuildContext context,
  required StateSetter setModalState,
  required List<HrmRequestReason> reasons,
  required HrmRequestReason selectedReason,
  required ValueChanged<HrmRequestReason> onReasonChanged,
  required TextEditingController descController,
  required DateTime workDate,
  required ValueChanged<DateTime> onPickWorkDate,
  required String timeType,
  required ValueChanged<String> onTimeTypeChanged,
  required TimeOfDay correctionTime,
  required ValueChanged<TimeOfDay> onPickTime,
}) {
  final timeTypes = ['Giờ vào', 'Giờ ra'];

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
        showPaid: false,
      ),
      const SizedBox(height: 14),

      // Mô tả (nhập thêm chi tiết nếu cần)
      Text(
        selectedReason.requiresDescription
            ? 'Mô tả (bắt buộc khi chọn lý do này) *'
            : 'Mô tả (nhập thêm chi tiết nếu cần)',
        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF1E293B)),
      ),
      const SizedBox(height: 6),
      _buildTextField(
        controller: descController,
        hint: selectedReason.requiresDescription
            ? 'Nhập mô tả chi tiết giải trình (bắt buộc)...'
            : 'Nhập thêm chi tiết nếu cần (không bắt buộc)...',
        maxLines: 3,
      ),
      const SizedBox(height: 14),

      // Ngày phát sinh điều chỉnh *
      const Text('Ngày phát sinh điều chỉnh *', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF1E293B))),
      const SizedBox(height: 6),
      InkWell(
        onTap: () async {
          final picked = await showDatePicker(
            context: context,
            initialDate: workDate,
            firstDate: DateTime(2025),
            lastDate: DateTime(2027),
          );
          if (picked != null) onPickWorkDate(picked);
        },
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFCBD5E1)),
          ),
          child: Row(
            children: [
              Text(
                '${workDate.day.toString().padLeft(2, '0')}/${workDate.month.toString().padLeft(2, '0')}/${workDate.year}',
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF1E293B)),
              ),
              const Spacer(),
              const Icon(Icons.calendar_today_outlined, size: 16, color: Color(0xFF64748B)),
            ],
          ),
        ),
      ),
      const SizedBox(height: 16),

      // Giờ chấm công cần bổ sung
      const Text('Giờ chấm công cần bổ sung', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF1E293B))),
      const SizedBox(height: 4),
      const Text(
        'Chọn đây là giờ vào hay giờ ra rồi nhập giờ (gợi ý theo ca được gán). Mỗi đơn chỉ khai báo một mốc; quên chấm cả hai chiều thì tạo hai đơn. Giờ cùng loại đã chấm trong ngày sẽ được thay bằng giờ này, loại còn lại giữ nguyên.',
        style: TextStyle(fontSize: 11.5, color: Color(0xFF64748B), height: 1.4),
      ),
      const SizedBox(height: 10),

      // Row: Loại giờ & Giờ vào/ra *
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 4,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Loại giờ', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF1E293B))),
                const SizedBox(height: 6),
                _buildDropdownContainer(
                  value: timeType,
                  hint: 'Chọn loại...',
                  items: timeTypes,
                  onChanged: (v) {
                    if (v != null) {
                      onTimeTypeChanged(v);
                      if (v == 'Giờ ra' && correctionTime.hour < 12) {
                        onPickTime(const TimeOfDay(hour: 17, minute: 0));
                      } else if (v == 'Giờ vào' && correctionTime.hour >= 12) {
                        onPickTime(const TimeOfDay(hour: 7, minute: 30));
                      }
                    }
                  },
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 6,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('$timeType *', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF1E293B))),
                const SizedBox(height: 6),
                InkWell(
                  onTap: () => _showNativeTimeOnlyPicker(
                    context: context,
                    initialTime: correctionTime,
                    timeType: timeType,
                    onSelected: onPickTime,
                  ),
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFCBD5E1)),
                    ),
                    child: Row(
                      children: [
                        Text(
                          '${correctionTime.hour.toString().padLeft(2, '0')}:${correctionTime.minute.toString().padLeft(2, '0')}',
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF1E293B)),
                        ),
                        const Spacer(),
                        const Icon(Icons.access_time_rounded, size: 16, color: Color(0xFF64748B)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      const SizedBox(height: 8),

      // Mốc gợi ý nhanh đồng bộ 1:1 với Web TimeComboInput
      Wrap(
        spacing: 6,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          const Text(
            'Gợi ý:',
            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFF64748B)),
          ),
          ...((timeType == 'Giờ ra')
                  ? const [
                      TimeOfDay(hour: 17, minute: 0),
                      TimeOfDay(hour: 17, minute: 30),
                      TimeOfDay(hour: 18, minute: 0),
                      TimeOfDay(hour: 12, minute: 0),
                    ]
                  : const [
                      TimeOfDay(hour: 7, minute: 30),
                      TimeOfDay(hour: 8, minute: 0),
                      TimeOfDay(hour: 8, minute: 30),
                      TimeOfDay(hour: 13, minute: 0),
                    ])
              .map((suggested) {
            final isSelected =
                correctionTime.hour == suggested.hour && correctionTime.minute == suggested.minute;
            final label =
                '${suggested.hour.toString().padLeft(2, '0')}:${suggested.minute.toString().padLeft(2, '0')}';
            return InkWell(
              onTap: () => onPickTime(suggested),
              borderRadius: BorderRadius.circular(6),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: isSelected ? const Color(0xFFEFF6FF) : const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: isSelected ? const Color(0xFF2563EB) : const Color(0xFFCBD5E1),
                    width: isSelected ? 1.2 : 0.8,
                  ),
                ),
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                    color: isSelected ? const Color(0xFF2563EB) : const Color(0xFF334155),
                  ),
                ),
              ),
            );
          }),
        ],
      ),
      const SizedBox(height: 12),

      // Mở bảng công của tôi để đối chiếu (Link)
      InkWell(
        onTap: () => Navigator.pop(context),
        child: const Text(
          'Mở bảng công của tôi để đối chiếu',
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: Color(0xFFD97706),
          ),
        ),
      ),
    ],
  );
}

