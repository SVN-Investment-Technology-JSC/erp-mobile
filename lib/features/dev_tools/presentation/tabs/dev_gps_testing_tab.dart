import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import '../../../../core/config/app_environment.dart';
import '../../../../core/location/device_location_service.dart';
import '../../../attendance/data/services/hrm_attendance_service.dart';
import '../../../../core/utils/error_handler.dart';
import '../../data/dev_toolkit_controller.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Tab 1 của Developer Toolkit:
/// - Chuyển đổi Real GPS / Mock GPS
/// - Cấu hình tọa độ mô phỏng và gọi luồng chấm công thật qua `HrmAttendanceService`
class DevGpsTestingTab extends StatefulWidget {
  const DevGpsTestingTab({super.key});

  @override
  State<DevGpsTestingTab> createState() => _DevGpsTestingTabState();
}

class _DevGpsTestingTabState extends State<DevGpsTestingTab> {
  final DevToolkitController _dev = DevToolkitController.instance;
  final HrmAttendanceService _attendanceService = HrmAttendanceService();

  late final TextEditingController _mockLabelCtrl;
  late final TextEditingController _mockLatCtrl;
  late final TextEditingController _mockLngCtrl;

  DeviceLocationFix? _realFix;
  bool _loadingRealGps = false;
  bool _submittingPunch = false;
  String? _livePunchResult;
  bool _livePunchIsError = false;

  @override
  void initState() {
    super.initState();
    _mockLabelCtrl = TextEditingController();
    _mockLatCtrl = TextEditingController(text: _dev.mockLat.toStringAsFixed(6));
    _mockLngCtrl = TextEditingController(text: _dev.mockLng.toStringAsFixed(6));
    _dev.addListener(_onDevChanged);
    _dev.loadPersistedMockState().then((_) {
      if (!mounted) return;
      _mockLatCtrl.text = _dev.mockLat.toStringAsFixed(6);
      _mockLngCtrl.text = _dev.mockLng.toStringAsFixed(6);
      setState(() {});
    });
  }

  @override
  void dispose() {
    _dev.removeListener(_onDevChanged);
    _mockLabelCtrl.dispose();
    _mockLatCtrl.dispose();
    _mockLngCtrl.dispose();
    super.dispose();
  }

  void _onDevChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _readRealGps() async {
    setState(() => _loadingRealGps = true);
    final fix = await DeviceLocationService.getRealFix(requestPermission: true);
    if (!mounted) return;
    setState(() {
      _realFix = fix;
      _loadingRealGps = false;
    });
    _dev.log(
      fix.isOk ? 'INFO' : 'WARN',
      fix.isOk
          ? 'Real GPS: ${fix.latitude!.toStringAsFixed(6)}, ${fix.longitude!.toStringAsFixed(6)} (±${fix.accuracy!.toStringAsFixed(1)}m)'
          : 'Không đọc được Real GPS: ${fix.status.name}',
    );
  }

  Future<void> _applyMockCoords() async {
    final lat = double.tryParse(_mockLatCtrl.text.trim());
    final lng = double.tryParse(_mockLngCtrl.text.trim());
    if (lat == null || lng == null || lat < -90 || lat > 90 || lng < -180 || lng > 180) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Tọa độ mô phỏng không hợp lệ (Lat: -90..90, Lng: -180..180)'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    await _dev.updateMockPosition(
      latitude: lat,
      longitude: lng,
      label: _mockLabelCtrl.text.trim(),
      addToHistory: true,
    );
    if (!mounted) return;
    _mockLabelCtrl.clear();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          _dev.rememberMockPosition
              ? 'Đã lưu & ghi nhớ tọa độ mock: ${lat.toStringAsFixed(6)}, ${lng.toStringAsFixed(6)}'
              : 'Đã lưu tọa độ mock: ${lat.toStringAsFixed(6)}, ${lng.toStringAsFixed(6)}',
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _selectSavedLocation(DevMockLocationItem item) async {
    _mockLatCtrl.text = item.latitude.toStringAsFixed(6);
    _mockLngCtrl.text = item.longitude.toStringAsFixed(6);
    await _dev.updateMockPosition(
      latitude: item.latitude,
      longitude: item.longitude,
      label: item.label,
      addToHistory: false,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Đã chọn "${item.label}" (${item.latitude.toStringAsFixed(6)}, ${item.longitude.toStringAsFixed(6)})'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  /// Thực thi luồng chấm công thật qua `HrmAttendanceService.checkIn/checkOut()`.
  /// Luôn cho phép gọi API thật bằng cả Mock GPS (khi bật) hoặc Real GPS trên mọi môi trường.
  Future<void> _executeRealAttendancePunch(bool isCheckIn) async {
    if (_submittingPunch) return;

    setState(() {
      _submittingPunch = true;
      _livePunchResult = null;
      _livePunchIsError = false;
    });

    final actionLabel = isCheckIn ? 'CHECK-IN THẬT (API)' : 'CHECK-OUT THẬT (API)';
    try {
      // 1. Lấy ngữ cảnh chấm công giống AttendanceScreen (employeeId, requireGps)
      final ctx = await _attendanceService.getAttendanceContext();

      // 2. Lấy vị trí qua getToolkitTestFix() để giữ đúng tọa độ Mock khi bật (không bị ép về Real GPS)
      final fix = await DeviceLocationService.getToolkitTestFix(requestPermission: true);
      if (!mounted) return;

      if (!fix.isOk && (ctx?.requireGps ?? true)) {
        final msg = '[$actionLabel • BỊ CHẶN]\nChính sách yêu cầu GPS nhưng không đọc được vị trí (${fix.status.name}).';
        _dev.log('ERROR', msg);
        setState(() {
          _submittingPunch = false;
          _livePunchIsError = true;
          _livePunchResult = msg;
        });
        return;
      }

      if (!fix.isSimulated && fix.isOk) {
        _realFix = fix;
      }

      // 3. Gọi đúng service chấm công hiện có (endpoint, auth, headers, schema giữ nguyên 100%)
      final record = isCheckIn
          ? await _attendanceService.checkIn(
              employeeId: ctx?.employeeId,
              latitude: fix.latitude,
              longitude: fix.longitude,
              accuracy: fix.accuracy,
            )
          : await _attendanceService.checkOut(
              employeeId: ctx?.employeeId,
              latitude: fix.latitude,
              longitude: fix.longitude,
              accuracy: fix.accuracy,
            );

      _dev.markAttendanceMutated();
      if (!mounted) return;
      final sourceLabel = fix.isSimulated ? 'MOCK GPS (${AppEnvironment.name.toUpperCase()})' : 'REAL GPS';
      final recordedAt = isCheckIn ? (record.firstCheckInAt ?? '—') : (record.lastCheckOutAt ?? '—');
      final siteName = (record.matchedSiteName ?? '').trim().isNotEmpty ? record.matchedSiteName!.trim() : '—';
      final msg = '[$actionLabel • THÀNH CÔNG]\n'
          '• Nguồn GPS: $sourceLabel\n'
          '• Tọa độ đã gửi: ${fix.latitude?.toStringAsFixed(6) ?? 'null'}, ${fix.longitude?.toStringAsFixed(6) ?? 'null'}\n'
          '• Ngày công: ${record.workDate} | Trạng thái: ${record.status}\n'
          '• Thời gian ghi nhận: $recordedAt\n'
          '• Điểm chấm công khớp: $siteName';
      _dev.log('INFO', msg);
      setState(() {
        _submittingPunch = false;
        _livePunchIsError = false;
        _livePunchResult = msg;
      });
    } catch (e) {
      if (!mounted) return;
      final statusCode = e is DioException ? e.response?.statusCode : null;
      final userMsg = ApiErrorHandler.parse(
        e,
        defaultMessage: isCheckIn ? 'Check-in thất bại từ máy chủ.' : 'Check-out thất bại từ máy chủ.',
      );
      final msg = '[$actionLabel • LỖI API${statusCode != null ? ' ($statusCode)' : ''}]\n$userMsg';
      _dev.log('ERROR', msg);
      setState(() {
        _submittingPunch = false;
        _livePunchIsError = true;
        _livePunchResult = msg;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final useMock = _dev.mockGpsEnabled;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Environment Banner
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppEnvironment.isPointingToProduction ? WebPalette.primary50 : WebPalette.success50Xecfdf5,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: AppEnvironment.isPointingToProduction ? WebPalette.primary300Xfde68a : WebPalette.success200Xa7f3d0,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Môi trường: ${AppEnvironment.name.toUpperCase()} • ${AppEnvironment.apiBaseUrl}',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: WebPalette.neutral900),
                ),
                const SizedBox(height: 4),
                Text(
                  AppEnvironment.isPointingToProduction
                      ? 'Đang trỏ vào máy chủ Production: Mock GPS vẫn được phép gửi lên API chấm công thật.'
                      : 'Mock GPS sẵn sàng cho môi trường Dev/Staging và gọi API chấm công thật.',
                  style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral600),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // 2. Toggle Developer Mode & Real vs Mock GPS
          _card(
            title: 'Chế độ Developer & Nguồn vị trí',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Bật Developer Mode', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                  subtitle: Text(
                    _dev.devModeEnabled
                        ? 'Đang bật (API Inspector & Mock GPS testing sẵn sàng)'
                        : 'Đang tắt (dùng GPS thật, không ghi API log)',
                    style: const TextStyle(fontSize: 12, color: WebPalette.neutral500),
                  ),
                  value: _dev.devModeEnabled,
                  onChanged: (v) => _dev.setDevModeEnabled(v),
                ),
                const Divider(height: 12),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Bật Mock GPS (Mô phỏng)', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                  subtitle: Text(
                    !_dev.devModeEnabled
                        ? 'Hãy bật Developer Mode trước để dùng Mock GPS'
                        : (useMock ? 'Đang dùng MockLocationProvider' : 'Đang dùng RealLocationProvider (GPS thật)'),
                    style: const TextStyle(fontSize: 12, color: WebPalette.neutral500),
                  ),
                  value: useMock,
                  onChanged: _dev.devModeEnabled ? (v) => _dev.setMockGpsEnabled(v) : null,
                ),
                const Divider(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _realFix?.isOk == true
                            ? 'GPS thật: ${_realFix!.latitude!.toStringAsFixed(6)}, ${_realFix!.longitude!.toStringAsFixed(6)}'
                            : 'GPS thật: Chưa đọc',
                        style: const TextStyle(fontSize: 12, color: WebPalette.neutral700),
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: _loadingRealGps ? null : _readRealGps,
                      icon: _loadingRealGps
                          ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(LucideIcons.locateFixed, size: 15),
                      label: const Text('Đọc GPS thật', style: TextStyle(fontSize: 12)),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // 3. Mock Coordinates + Ghi nhớ + Lịch sử 5 địa điểm
          _card(
            title: 'Tọa độ mô phỏng',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _numField(_mockLabelCtrl, 'Tên địa điểm (tuỳ chọn)', isNumber: false),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(child: _numField(_mockLatCtrl, 'Mock Lat')),
                    const SizedBox(width: 8),
                    Expanded(child: _numField(_mockLngCtrl, 'Mock Lng')),
                  ],
                ),
                const SizedBox(height: 6),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: const Text(
                    'Ghi nhớ tọa độ khi tắt/mở lại app',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: WebPalette.neutral700),
                  ),
                  value: _dev.rememberMockPosition,
                  onChanged: (v) => _dev.setRememberMockPosition(v ?? false),
                ),
                const SizedBox(height: 4),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _applyMockCoords,
                    icon: const Icon(LucideIcons.save, size: 16),
                    label: const Text('Lưu tọa độ mock', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: WebPalette.info500,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                    ),
                  ),
                ),
                if (_dev.mockHistory.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  const Text(
                    'Địa điểm đã lưu gần đây (tối đa 5)',
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: WebPalette.neutral600),
                  ),
                  const SizedBox(height: 6),
                  ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: _dev.mockHistory.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 6),
                    itemBuilder: (_, idx) {
                      final item = _dev.mockHistory[idx];
                      final isSelected = item.latitude.toStringAsFixed(6) == _dev.mockLat.toStringAsFixed(6) &&
                          item.longitude.toStringAsFixed(6) == _dev.mockLng.toStringAsFixed(6);
                      return InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => _selectSavedLocation(item),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          decoration: BoxDecoration(
                            color: isSelected ? WebPalette.neutral100Xeff6ff : WebPalette.neutral50,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: isSelected ? WebPalette.info300X93c5fd : WebPalette.neutral200,
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                LucideIcons.mapPin,
                                size: 16,
                                color: isSelected ? WebPalette.info500 : WebPalette.neutral500,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      item.label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: isSelected ? WebPalette.info600X1d4ed8 : WebPalette.neutral900,
                                      ),
                                    ),
                                    Text(
                                      '${item.latitude.toStringAsFixed(6)}, ${item.longitude.toStringAsFixed(6)}',
                                      style: const TextStyle(fontSize: 11, color: WebPalette.neutral500),
                                    ),
                                  ],
                                ),
                              ),
                              InkWell(
                                borderRadius: BorderRadius.circular(12),
                                onTap: () => _dev.removeMockHistoryAt(idx),
                                child: const Padding(
                                  padding: EdgeInsets.all(4),
                                  child: Icon(LucideIcons.x, size: 15, color: WebPalette.neutral400),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),

          // 4. Real Attendance Flow (Gọi thẳng HrmAttendanceService.checkIn / checkOut)
          () {
            final canCallRealApi = !_submittingPunch;
            final modeLabel = useMock
                ? 'Gọi API THẬT (${AppEnvironment.name.toUpperCase()}) qua DeviceLocationService + HrmAttendanceService (dùng Mock GPS)'
                : 'Gọi API THẬT (${AppEnvironment.name.toUpperCase()}) qua DeviceLocationService + HrmAttendanceService (dùng GPS thật)';

            return _card(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: WebPalette.neutral100Xeff6ff,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: WebPalette.info200Xbfdbfe),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          LucideIcons.cloudUpload,
                          size: 16,
                          color: WebPalette.info600X1d4ed8,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            modeLabel,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: WebPalette.info800X1e3a8a,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: canCallRealApi ? () => _executeRealAttendancePunch(true) : null,
                          icon: _submittingPunch
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                )
                              : const Icon(LucideIcons.logIn, size: 16),
                          label: const Text('Check-in thật (API)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: WebPalette.success600X059669,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(vertical: 11),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: canCallRealApi ? () => _executeRealAttendancePunch(false) : null,
                          icon: _submittingPunch
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                )
                              : const Icon(LucideIcons.logOut, size: 16),
                          label: const Text('Check-out thật (API)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: WebPalette.info500,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(vertical: 11),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (_livePunchResult != null) ...[
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: _livePunchIsError ? WebPalette.danger50Xfef2f2 : WebPalette.success50Xecfdf5,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: _livePunchIsError ? WebPalette.danger200Xfca5a5 : WebPalette.success200Xa7f3d0,
                        ),
                      ),
                      child: SelectableText(
                        _livePunchResult!,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: _livePunchIsError ? WebPalette.danger700X991b1b : WebPalette.success800X065f46,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            );
          }(),
        ],
      ),
    );
  }

  Widget _card({String? title, required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: WebPalette.neutral200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null && title.isNotEmpty) ...[
            Text(title, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: WebPalette.neutral900)),
            const SizedBox(height: 10),
          ],
          child,
        ],
      ),
    );
  }

  Widget _numField(TextEditingController ctrl, String label, {bool isNumber = true}) {
    return TextField(
      controller: ctrl,
      keyboardType: isNumber ? const TextInputType.numberWithOptions(decimal: true, signed: true) : TextInputType.text,
      style: const TextStyle(fontSize: 12.5),
      decoration: InputDecoration(
        labelText: label,
        isDense: true,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      ),
    );
  }
}