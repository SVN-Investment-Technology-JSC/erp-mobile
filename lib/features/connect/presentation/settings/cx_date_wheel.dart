import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../connect_customer_theme.dart' show ConnectCustomerTheme;
import '../customer/cx_theme.dart';

/// Ngày `YYYY-MM-DD` → `dd/mm/yyyy` để hiện; sai dạng → chuỗi rỗng.
String cxDateLabel(String? ymd) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(ymd ?? '');
  return m == null ? '' : '${m.group(3)}/${m.group(2)}/${m.group(1)}';
}

String _ymd(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Chọn ngày sinh kiểu app (bảng dưới, ba cột cuộn Ngày · Tháng · Năm, nút Xong), giống nhau trên Android / iPhone — không dùng lịch hệ thống.
/// Năm 1900 → năm nay, không chọn được ngày ở tương lai. Trả `YYYY-MM-DD`, null khi đóng.
Future<String?> showCxDateWheel(BuildContext context, {String? initial, String title = 'Ngày sinh'}) {
  final now = DateTime.now();
  final init = DateTime.tryParse(initial ?? '') ?? DateTime(now.year - 25, 1, 1);
  var day = init.day;
  var month = init.month;
  var year = init.year.clamp(1900, now.year);
  int daysIn(int y, int m) => DateTime(y, m + 1, 0).day;
  return showModalBottomSheet<String>(
    context: context,
    backgroundColor: Cx.surface,
    showDragHandle: true,
    builder: (ctx) => cxThemed(
      ctx,
      StatefulBuilder(
        builder: (ctx, setSheet) {
          final maxDay = daysIn(year, month);
          final family = ConnectCustomerTheme.fontFamily ?? Theme.of(ctx).textTheme.bodyMedium?.fontFamily;
          if (day > maxDay) day = maxDay;
          Widget wheel(String key, int count, int selected, String Function(int i) label, ValueChanged<int> onPick) => Expanded(
            child: CupertinoPicker(
              key: Key(key),
              itemExtent: 38,
              scrollController: FixedExtentScrollController(initialItem: selected),
              onSelectedItemChanged: (i) => setSheet(() => onPick(i)),
              // Chữ theo font của app (ô cuộn của Cupertino mặc định dùng font hệ thống).
              children: [for (var i = 0; i < count; i++) Center(child: Text(label(i), style: TextStyle(fontSize: 17, color: Cx.text, fontFamily: family)))],
            ),
          );
          final picked = DateTime(year, month, day);
          final future = picked.isAfter(now);
          return SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Cx.text)),
                  SizedBox(
                    height: 190,
                    child: Row(
                      children: [
                        wheel('cxDateDay', maxDay, day - 1, (i) => '${i + 1}', (i) => day = i + 1),
                        wheel('cxDateMonth', 12, month - 1, (i) => 'Tháng ${i + 1}', (i) => month = i + 1),
                        wheel('cxDateYear', now.year - 1900 + 1, year - 1900, (i) => '${1900 + i}', (i) => year = 1900 + i),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  CxButton('Xong', key: const Key('cxDateDone'), onPressed: future ? null : () => Navigator.pop(ctx, _ymd(picked))),
                ],
              ),
            ),
          );
        },
      ),
    ),
  );
}
