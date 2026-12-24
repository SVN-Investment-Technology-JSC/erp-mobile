import 'package:flutter/material.dart';

import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

/// Nhãn của một dòng hồ sơ: rộng theo chữ, tối đa nửa hàng (khung 320px, chữ to vẫn không tràn).
class ProfileRowLabel extends StatelessWidget {
  const ProfileRowLabel(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: width * 0.38),
      child: Text(label, style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral500)),
    );
  }
}
