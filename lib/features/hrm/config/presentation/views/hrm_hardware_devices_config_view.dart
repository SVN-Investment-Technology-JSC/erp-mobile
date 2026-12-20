import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'package:flutter/material.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../data/models/hrm_models.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Cấu hình Thiết bị chấm công (Hardware Devices Config View) - Chuẩn Web 1:1 Pixel-Perfect
class HrmHardwareDevicesConfigView extends StatelessWidget {
  final List<HrmIntegrationDevice> devices;
  final VoidCallback onSyncDevices;

  const HrmHardwareDevicesConfigView({
    super.key,
    required this.devices,
    required this.onSyncDevices,
  });

  @override
  Widget build(BuildContext context) {
    final devList = devices.isNotEmpty
        ? devices.map((d) => {
            'name': d.name,
            'location': d.location,
            'ip': d.ipAddress,
            'sync': 'hrm_config.hardware.status_line'.tr(args: {'status': d.status}),
            'status': d.status,
            'type': d.type,
          }).toList()
        : <Map<String, dynamic>>[];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Header
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'hrm_config.hardware.title'.tr(),
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'hrm_config.hardware.subtitle'.tr(),
                    style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500),
                  ),
                ],
              ),
            ),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: WebPalette.success50Xecfdf5,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: WebPalette.success200Xa7f3d0),
                  ),
                  child: Text(
                    'hrm_config.hardware.count_ready'.tr(args: {'count': devList.length}),
                    style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: WebPalette.success600X059669),
                  ),
                ),
                const SizedBox(width: 8),
                InkWell(
                  onTap: () => _showHardwareDevicesModal(context),
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    decoration: BoxDecoration(
                      color: WebPalette.primary500Xfbbf24,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(LucideIcons.plus, size: 14, color: WebPalette.warning800X78350f),
                        const SizedBox(width: 4),
                        Text(
                          'hrm_config.hardware.add_device'.tr(),
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: WebPalette.warning800X78350f),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Section 1: Danh sách thiết bị
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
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
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(LucideIcons.router, size: 18, color: WebPalette.info500X4f46e5),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('hrm_config.hardware.list.title'.tr(), style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold, color: WebPalette.neutral900)),
                        const SizedBox(height: 2),
                        Text('hrm_config.hardware.list.subtitle'.tr(), style: const TextStyle(fontSize: 11, color: WebPalette.neutral500)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: devList.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, i) {
                  final dev = devList[i];
                  return Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: WebPalette.neutral200),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: WebPalette.neutral100Xeef2ff,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Icon(LucideIcons.monitorSmartphone, size: 18, color: WebPalette.info500X4f46e5),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          dev['name']!,
                                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: WebPalette.success50Xecfdf5,
                                          borderRadius: BorderRadius.circular(4),
                                        ),
                                        child: Text(
                                          dev['status']!,
                                          style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: WebPalette.success600X059669),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    dev['location']!,
                                    style: const TextStyle(fontSize: 11, color: WebPalette.neutral500),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: WebPalette.neutral50,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: [
                                  const Icon(LucideIcons.server, size: 13, color: WebPalette.neutral500),
                                  const SizedBox(width: 4),
                                  Text(
                                    'IP: ${dev['ip']}',
                                    style: const TextStyle(fontSize: 11, color: WebPalette.neutral700, fontWeight: FontWeight.w500),
                                  ),
                                ],
                              ),
                              Text(
                                dev['sync']!,
                                style: const TextStyle(fontSize: 10.5, color: WebPalette.success600X059669, fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            OutlinedButton.icon(
                              icon: const Icon(LucideIcons.refreshCw, size: 13),
                              label: Text('hrm_config.hardware.test_ping'.tr(), style: const TextStyle(fontSize: 11)),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: WebPalette.info500,
                                side: const BorderSide(color: WebPalette.info200Xbfdbfe),
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              onPressed: () {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text('hrm_config.hardware.ping_ok'.tr(args: {'name': dev['name']})),
                                    backgroundColor: WebPalette.success600X059669,
                                  ),
                                );
                              },
                            ),
                            const SizedBox(width: 8),
                            OutlinedButton.icon(
                              icon: const Icon(LucideIcons.slidersHorizontal, size: 13),
                              label: Text('hrm_config.hardware.configure'.tr(), style: const TextStyle(fontSize: 11)),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: WebPalette.neutral600,
                                side: const BorderSide(color: WebPalette.neutral300),
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              onPressed: () {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text('hrm_config.hardware.open_config'.tr(args: {'name': dev['name']})),
                                    backgroundColor: WebPalette.neutral700,
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  icon: const Icon(LucideIcons.refreshCw, size: 16),
                  label: Text('hrm_config.hardware.sync_all'.tr(), style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: WebPalette.info500X4f46e5,
                    side: const BorderSide(color: WebPalette.info200Xc7d2fe),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  onPressed: onSyncDevices,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Section 2: Tóm tắt thông số tích hợp
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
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
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(LucideIcons.network, size: 18, color: WebPalette.info500X4f46e5),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('hrm_config.hardware.summary.title'.tr(), style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold, color: WebPalette.neutral900)),
                        const SizedBox(height: 2),
                        Text('hrm_config.hardware.summary.subtitle'.tr(), style: const TextStyle(fontSize: 11, color: WebPalette.neutral500)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              _buildSummaryRow(LucideIcons.cable, WebPalette.info500, 'hrm_config.hardware.summary.protocol.label'.tr(), 'hrm_config.hardware.summary.protocol.value'.tr()),
              const SizedBox(height: 8),
              _buildSummaryRow(LucideIcons.timer, WebPalette.success600X059669, 'hrm_config.hardware.summary.cycle.label'.tr(), 'hrm_config.hardware.summary.cycle.value'.tr()),
              const SizedBox(height: 8),
              _buildSummaryRow(LucideIcons.scanFace, const Color(0xFF7C3AED), 'hrm_config.hardware.summary.recog.label'.tr(), 'hrm_config.hardware.summary.recog.value'.tr()),
              const SizedBox(height: 8),
              _buildSummaryRow(LucideIcons.cloudOff, WebPalette.warning600Xd97706, 'hrm_config.hardware.summary.offline.label'.tr(), 'hrm_config.hardware.summary.offline.value'.tr()),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Section 3: Warning Box
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: WebPalette.primary50,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: WebPalette.primary300Xfde68a),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(LucideIcons.triangleAlert, size: 18, color: WebPalette.warning600Xd97706),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'hrm_config.hardware.warning'.tr(),
                  style: const TextStyle(fontSize: 11.5, color: WebPalette.warning800X92400e, height: 1.4),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSummaryRow(IconData icon, Color color, String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: WebPalette.neutral100),
      ),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 17, color: color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: const TextStyle(fontSize: 11, color: WebPalette.neutral500)),
                const SizedBox(height: 2),
                Text(value, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: WebPalette.neutral900)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _showHardwareDevicesModal(BuildContext context) {
    showAppModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => Container(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.75),
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    const Icon(LucideIcons.router, size: 20, color: WebPalette.info500),
                    const SizedBox(width: 8),
                    Text('hrm_config.hardware.modal.title'.tr(), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: WebPalette.neutral900)),
                  ],
                ),
                IconButton(icon: const Icon(LucideIcons.x, size: 20), onPressed: () => Navigator.pop(ctx)),
              ],
            ),
            const SizedBox(height: 16),
            Text('hrm_config.hardware.modal.hint'.tr(), style: const TextStyle(fontSize: 12, color: WebPalette.neutral500)),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                icon: const Icon(LucideIcons.search, size: 16),
                label: Text('hrm_config.hardware.modal.scan'.tr()),
                style: ElevatedButton.styleFrom(
                  backgroundColor: WebPalette.neutral900,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                onPressed: () {
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('hrm_config.hardware.modal.scanning'.tr()), backgroundColor: WebPalette.info500),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
