part of 'request_form_dialog.dart';


Widget _buildDropdownContainer({
  required String value,
  required String hint,
  required List<String> items,
  required ValueChanged<String?> onChanged,
}) {
  return Container(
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
        value: items.contains(value) ? value : items.firstOrNull,
        hint: Text(hint, style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral400)),
        items: items.map((opt) {
          return DropdownMenuItem<String>(
            value: opt,
            child: Text(
              opt,
              style: const TextStyle(fontSize: 13, color: WebPalette.neutral800),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          );
        }).toList(),
        onChanged: onChanged,
      ),
    ),
  );
}

Widget _buildTextField({
  required TextEditingController controller,
  required String hint,
  int maxLines = 1,
}) {
  return TextField(
    controller: controller,
    maxLines: maxLines,
    style: const TextStyle(fontSize: 13, color: WebPalette.neutral900),
    decoration: InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(fontSize: 12, color: WebPalette.neutral400),
      filled: true,
      fillColor: WebPalette.neutral50,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: WebPalette.neutral300)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: WebPalette.neutral300)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: WebPalette.info500, width: 1.5)),
    ),
  );
}

/// Kích hoạt chọn ngày giờ kiểu Native 1-Tap Trigger (Khớp Chuẩn Rule 5.3 Unified Date Capsule)
void _showNativeDateTimePicker({
  required BuildContext context,
  required DateTime initialDate,
  required TimeOfDay initialTime,
  required void Function(DateTime date, TimeOfDay time) onSelected,
  DateTime? minDate,
}) {
  final isIOS = Theme.of(context).platform == TargetPlatform.iOS;
  DateTime tempDateTime = DateTime(
    initialDate.year,
    initialDate.month,
    initialDate.day,
    initialTime.hour,
    initialTime.minute,
  );

  if (isIOS) {
    showCupertinoModalPopup<void>(
      context: context,
      builder: (BuildContext ctx) {
        return Container(
          height: 310,
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              children: [
                // Thanh điều khiển Xong / Huỷ
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: const BoxDecoration(
                    border: Border(bottom: BorderSide(color: WebPalette.neutral200)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      CupertinoButton(
                        padding: EdgeInsets.zero,
                        onPressed: () => Navigator.of(ctx).pop(),
                        child: const Text('Huỷ', style: TextStyle(color: WebPalette.neutral500, fontSize: 15)),
                      ),
                      const Text(
                        'Chọn ngày & giờ',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: WebPalette.neutral900),
                      ),
                      CupertinoButton(
                        padding: EdgeInsets.zero,
                        onPressed: () {
                          onSelected(
                            DateTime(tempDateTime.year, tempDateTime.month, tempDateTime.day),
                            TimeOfDay(hour: tempDateTime.hour, minute: tempDateTime.minute),
                          );
                          Navigator.of(ctx).pop();
                        },
                        child: const Text('Xong', style: TextStyle(fontWeight: FontWeight.bold, color: WebPalette.info900X021e73, fontSize: 15)),
                      ),
                    ],
                  ),
                ),
                // Vòng xoay cuộn Native iOS (Cupertino wheel)
                Expanded(
                  child: CupertinoDatePicker(
                    initialDateTime: tempDateTime.isBefore(minDate ?? DateTime(2025)) ? (minDate ?? DateTime(2025)) : tempDateTime,
                    minimumDate: minDate,
                    maximumDate: DateTime(2028),
                    mode: CupertinoDatePickerMode.dateAndTime,
                    use24hFormat: true,
                    onDateTimeChanged: (DateTime newDt) {
                      tempDateTime = newDt;
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  } else {
    // Android: Chọn ngày -> chọn giờ
    showDatePicker(
      context: context,
      initialDate: initialDate.isBefore(minDate ?? DateTime(2025)) ? (minDate ?? DateTime(2025)) : initialDate,
      firstDate: minDate ?? DateTime(2025),
      lastDate: DateTime(2028),
    ).then((pickedDate) {
      if (pickedDate != null && context.mounted) {
        showTimePicker(
          context: context,
          initialTime: initialTime,
        ).then((pickedTime) {
          if (pickedTime != null) {
            onSelected(pickedDate, pickedTime);
          } else {
            onSelected(pickedDate, initialTime);
          }
        });
      }
    });
  }
}

/// Kích hoạt chọn giờ Native (Cupertino Time Wheel trên iOS - Rule 5.3)
Future<void> _showNativeTimeOnlyPicker({
  required BuildContext context,
  required TimeOfDay initialTime,
  required String timeType,
  required ValueChanged<TimeOfDay> onSelected,
}) async {
  final isIOS = Theme.of(context).platform == TargetPlatform.iOS;
  final now = DateTime.now();
  DateTime tempDateTime = DateTime(
    now.year,
    now.month,
    now.day,
    initialTime.hour,
    initialTime.minute,
  );

  if (isIOS) {
    showCupertinoModalPopup<void>(
      context: context,
      builder: (BuildContext ctx) {
        return Container(
          height: 290,
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              children: [
                // Thanh điều khiển Xong / Huỷ
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: const BoxDecoration(
                    border: Border(bottom: BorderSide(color: WebPalette.neutral200)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      CupertinoButton(
                        padding: EdgeInsets.zero,
                        onPressed: () => Navigator.of(ctx).pop(),
                        child: const Text('Huỷ', style: TextStyle(color: WebPalette.neutral500, fontSize: 15)),
                      ),
                      Text(
                        'Chọn $timeType',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: WebPalette.neutral900),
                      ),
                      CupertinoButton(
                        padding: EdgeInsets.zero,
                        onPressed: () {
                          onSelected(TimeOfDay(hour: tempDateTime.hour, minute: tempDateTime.minute));
                          Navigator.of(ctx).pop();
                        },
                        child: const Text('Xong', style: TextStyle(fontWeight: FontWeight.bold, color: WebPalette.info900X021e73, fontSize: 15)),
                      ),
                    ],
                  ),
                ),
                // Vòng xoay cuộn Native iOS (Cupertino time wheel)
                Expanded(
                  child: CupertinoDatePicker(
                    initialDateTime: tempDateTime,
                    mode: CupertinoDatePickerMode.time,
                    use24hFormat: true,
                    onDateTimeChanged: (DateTime newDt) {
                      tempDateTime = newDt;
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  } else {
    final picked = await showTimePicker(
      context: context,
      initialTime: initialTime,
      initialEntryMode: TimePickerEntryMode.input,
      helpText: 'CHỌN $timeType'.toUpperCase(),
    );
    if (picked != null) {
      onSelected(picked);
    }
  }
}

/// Kích hoạt chọn ngày Native (Cupertino Date Wheel trên iOS, DatePicker trên Android)
void _showNativeDateOnlyPicker({
  required BuildContext context,
  required DateTime initialDate,
  required ValueChanged<DateTime> onSelected,
  DateTime? minDate,
}) {
  final isIOS = Theme.of(context).platform == TargetPlatform.iOS;
  DateTime tempDate = initialDate;

  if (isIOS) {
    showCupertinoModalPopup<void>(
      context: context,
      builder: (BuildContext ctx) {
        return Container(
          height: 290,
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: const BoxDecoration(
                    border: Border(bottom: BorderSide(color: WebPalette.neutral200)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      CupertinoButton(
                        padding: EdgeInsets.zero,
                        onPressed: () => Navigator.of(ctx).pop(),
                        child: const Text('Huỷ', style: TextStyle(color: WebPalette.neutral500, fontSize: 15)),
                      ),
                      const Text(
                        'Chọn ngày',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: WebPalette.neutral900),
                      ),
                      CupertinoButton(
                        padding: EdgeInsets.zero,
                        onPressed: () {
                          onSelected(tempDate);
                          Navigator.of(ctx).pop();
                        },
                        child: const Text('Xong', style: TextStyle(fontWeight: FontWeight.bold, color: WebPalette.info900X021e73, fontSize: 15)),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: CupertinoDatePicker(
                    initialDateTime: initialDate.isBefore(minDate ?? DateTime(2025)) ? (minDate ?? DateTime(2025)) : initialDate,
                    minimumDate: minDate,
                    maximumDate: DateTime(2028),
                    mode: CupertinoDatePickerMode.date,
                    onDateTimeChanged: (DateTime newDt) {
                      tempDate = newDt;
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  } else {
    showDatePicker(
      context: context,
      initialDate: initialDate.isBefore(minDate ?? DateTime(2025)) ? (minDate ?? DateTime(2025)) : initialDate,
      firstDate: minDate ?? DateTime(2025),
      lastDate: DateTime(2028),
    ).then((pickedDate) {
      if (pickedDate != null) {
        onSelected(pickedDate);
      }
    });
  }
}

/// Hộp chọn ngày chuẩn Web (dd/MM/yyyy kèm icon lịch)
Widget _buildDateCapsule({
  required BuildContext context,
  required DateTime date,
  required ValueChanged<DateTime> onSelected,
  DateTime? minDate,
}) {
  final dateStr = '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';

  return InkWell(
    onTap: () => _showNativeDateOnlyPicker(
      context: context,
      initialDate: date,
      onSelected: onSelected,
      minDate: minDate,
    ),
    borderRadius: BorderRadius.circular(10),
    child: Container(
      height: scaledExtent(context, 42),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: WebPalette.neutral50,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: WebPalette.neutral300),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              dateStr,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: WebPalette.neutral900,
                letterSpacing: 0.2,
              ),
            ),
          ),
          const Icon(Icons.calendar_month_outlined, size: 18, color: WebPalette.neutral500),
        ],
      ),
    ),
  );
}

/// Hộp chọn giờ chuẩn Web (HH:mm kèm icon đồng hồ)
Widget _buildTimeCapsule({
  required BuildContext context,
  required TimeOfDay time,
  required String label,
  required ValueChanged<TimeOfDay> onSelected,
}) {
  final timeStr = '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';

  return InkWell(
    onTap: () => _showNativeTimeOnlyPicker(
      context: context,
      initialTime: time,
      timeType: label,
      onSelected: onSelected,
    ),
    borderRadius: BorderRadius.circular(10),
    child: Container(
      height: scaledExtent(context, 42),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: WebPalette.neutral50,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: WebPalette.neutral300),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              timeStr,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: WebPalette.neutral900,
                letterSpacing: 0.2,
              ),
            ),
          ),
          const Icon(Icons.access_time_rounded, size: 18, color: WebPalette.neutral500),
        ],
      ),
    ),
  );
}

/// Hộp chọn thời gian Unified Date Capsule theo chuẩn Rule 5.3
Widget _buildDateTimeCapsule({
  required BuildContext context,
  required DateTime date,
  required TimeOfDay time,
  required void Function(DateTime date, TimeOfDay time) onSelected,
  DateTime? minDate,
}) {
  final dateStr = '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
  final timeStr = '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';

  return InkWell(
    onTap: () => _showNativeDateTimePicker(
      context: context,
      initialDate: date,
      initialTime: time,
      onSelected: onSelected,
      minDate: minDate,
    ),
    borderRadius: BorderRadius.circular(10),
    child: Container(
      height: scaledExtent(context, 42),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: WebPalette.neutral50,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: WebPalette.neutral300),
      ),
      child: Row(
        children: [
          // Cyan glow dot (khớp Chuẩn Rule 5.3 Unified Date Capsule)
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              color: WebPalette.info600X0ea5e9,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: WebPalette.info600X0ea5e9.withValues(alpha: 0.5),
                  blurRadius: 4,
                  spreadRadius: 1,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          // Text thời gian
          Expanded(
            child: Text(
              '$timeStr  ·  $dateStr',
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: WebPalette.neutral900,
                letterSpacing: 0.2,
              ),
            ),
          ),
          // Đường chia cách dọc mỏng
          Container(
            width: 1,
            height: 20,
            color: WebPalette.neutral300,
          ),
          const SizedBox(width: 10),
          // Icon lịch
          const Icon(Icons.calendar_month_outlined, size: 18, color: WebPalette.neutral500),
        ],
      ),
    ),
  );
}

Widget _buildDateTimeRangeRow({
  required BuildContext context,
  required String fromLabel,
  required String toLabel,
  required DateTime fromDate,
  required DateTime toDate,
  required TimeOfDay fromTime,
  required TimeOfDay toTime,
  required ValueChanged<DateTime> onPickFromDate,
  required ValueChanged<DateTime> onPickToDate,
  required ValueChanged<TimeOfDay> onPickFromTime,
  required ValueChanged<TimeOfDay> onPickToTime,
  String? errorText,
}) {
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        fromLabel,
        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: WebPalette.neutral800),
      ),
      const SizedBox(height: 6),
      _buildDateTimeCapsule(
        context: context,
        date: fromDate,
        time: fromTime,
        onSelected: (d, t) {
          onPickFromDate(d);
          onPickFromTime(t);
          if (toDate.isBefore(d)) {
            onPickToDate(d);
          }
        },
      ),
      const SizedBox(height: 10),
      Text(
        toLabel,
        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: WebPalette.neutral800),
      ),
      const SizedBox(height: 6),
      _buildDateTimeCapsule(
        context: context,
        date: toDate,
        time: toTime,
        minDate: fromDate,
        onSelected: (d, t) {
          onPickToDate(d);
          onPickToTime(t);
        },
      ),
      if (errorText != null && errorText.isNotEmpty) ...[
        const SizedBox(height: 6),
        Text(
          errorText,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: WebPalette.danger500,
            height: 1.35,
          ),
        ),
      ],
    ],
  );
}

Widget _buildAttachmentSection({
  required String? selectedFileName,
  required int? selectedFileSize,
  required VoidCallback onPickFile,
  required VoidCallback onRemoveFile,
}) {
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text(
        'Tệp đính kèm (không bắt buộc)',
        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: WebPalette.neutral800),
      ),
      const SizedBox(height: 6),
      InkWell(
        onTap: onPickFile,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: BoxDecoration(
            color: WebPalette.neutral50,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: WebPalette.neutral300),
          ),
          child: selectedFileName != null
              ? Row(
                  children: [
                    const Icon(Icons.attach_file, color: WebPalette.info500, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '$selectedFileName (${((selectedFileSize ?? 0) / 1024).toStringAsFixed(1)} KB)',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: WebPalette.neutral900),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, size: 16, color: WebPalette.danger500),
                      onPressed: onRemoveFile,
                    ),
                  ],
                )
              : const Column(
                  children: [
                    Icon(Icons.upload_file_outlined, color: WebPalette.neutral500, size: 24),
                    SizedBox(height: 4),
                    Text(
                      'Kéo tệp vào đây hoặc chọn tệp',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: WebPalette.neutral800),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Hỗ trợ: PDF, DOC, DOCX, JPG, PNG (tối đa 10MB)',
                      style: TextStyle(fontSize: 11, color: WebPalette.neutral400),
                    ),
                  ],
                ),
        ),
      ),
    ],
  );
}
