import 'package:flutter/material.dart';

import '../../../../../core/theme/app_colors.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

/// Tên người làm đơn và đơn vị trong dòng "Đơn từ" ở trang chủ. Xếp DỌC, mỗi dòng cắt chữ riêng: để cạnh nhau thì đơn vị dài
/// ("Văn phòng Đại diện Tây Nguyên") chiếm hết bề rộng và tên bị ép còn một chữ cái mỗi dòng.
class PendingRequestHeading extends StatelessWidget {
  const PendingRequestHeading({super.key, required this.name, this.department = ''});

  final String name;
  final String department;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          name,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: WebPalette.neutral900),
        ),
        if (department.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Text(
              department,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11.5, color: AppColors.slate500),
            ),
          ),
      ],
    );
  }
}
