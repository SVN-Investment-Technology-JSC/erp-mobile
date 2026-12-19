import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Hệ số cỡ chữ đang áp dụng (>= 1 khi chữ to hơn mặc định: người dùng chọn chữ to hoặc công ty tăng thang chữ trên web).
/// Dùng cho bố cục có chiều cao cố định.
double textScaleOf(BuildContext context) => math.max(1.0, MediaQuery.textScalerOf(context).scale(14) / 14);

/// `childAspectRatio` cho lưới thẻ có chữ: ô cao thêm theo cỡ chữ để chữ to không bị cắt/tràn.
double scaledAspectRatio(BuildContext context, double ratio) => ratio / textScaleOf(context);

/// Chiều cao tối thiểu cho ô có chữ: giữ nguyên ở cỡ chữ thường, nở theo cỡ chữ khi chữ to.
double scaledExtent(BuildContext context, double extent) => extent * textScaleOf(context);
