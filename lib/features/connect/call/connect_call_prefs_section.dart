import 'dart:async';

import 'package:flutter/material.dart';

import '../../auth/presentation/providers/auth_provider.dart';
import 'connect_call_colors.dart';
import 'connect_goi_hop.dart';
import 'connect_goi_hop_api.dart';

/// Phần "📞 Cuộc gọi & họp online" trong Cài đặt của KHÁCH (trang Cài đặt của phần M1 gắn widget này): "Nhận cuộc gọi đến" và thiết bị mặc định
/// khi vào cuộc gọi/cuộc họp (`GET|PUT /api/connect/v1/me/call-prefs`, lưu theo tài khoản ở doanh nghiệp [tenantCode], mặc định doanh nghiệp đang mở).
/// Mỗi lần đổi lưu ngay; lỗi trả về giá trị cũ và báo.
class ConnectCustomerCallPrefsSection extends StatefulWidget {
  const ConnectCustomerCallPrefsSection({super.key, this.tenantCode, this.api});

  final String? tenantCode;
  final ConnectCustomerGoiHopApi? api;

  @override
  State<ConnectCustomerCallPrefsSection> createState() => _ConnectCustomerCallPrefsSectionState();
}

class _ConnectCustomerCallPrefsSectionState extends State<ConnectCustomerCallPrefsSection> {
  late final ConnectCustomerGoiHopApi? _api = widget.api ?? ConnectGoiHop.customer(widget.tenantCode ?? AuthProvider.instance?.customerSession?.tenantCode);
  ConnectCustomerCallPrefs? _value;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final api = _api;
    if (api == null) {
      setState(() => _value = const ConnectCustomerCallPrefs());
      return;
    }
    final v = await api.prefs();
    if (mounted) setState(() => _value = v);
  }

  Future<void> _set(String field, bool on, ConnectCustomerCallPrefs next) async {
    final before = _value;
    setState(() {
      _value = next;
      _saving = true;
      _error = null;
    });
    try {
      final saved = await _api!.savePrefs({field: on});
      if (mounted) setState(() => _value = saved);
    } catch (e) {
      if (mounted) {
        setState(() {
          _value = before;
          _error = connectGoiHopError(e, 'Không lưu được.');
        });
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _row(String key, String emoji, String label, bool value, void Function(bool) onChanged, {String? hint}) => SwitchListTile(
    key: Key(key),
    contentPadding: const EdgeInsets.symmetric(horizontal: 4),
    activeThumbColor: Colors.white,
    activeTrackColor: ConnectCallColors.primary,
    secondary: Text(emoji, style: const TextStyle(fontSize: 18)),
    title: Text(label, style: const TextStyle(fontSize: 14.5, color: ConnectCallColors.text)),
    subtitle: hint == null ? null : Text(hint, style: const TextStyle(fontSize: 12, color: ConnectCallColors.muted)),
    value: value,
    onChanged: _saving || _api == null ? null : onChanged,
  );

  @override
  Widget build(BuildContext context) {
    final v = _value;
    if (v == null) return const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator(color: ConnectCallColors.primary)));
    return Column(
      key: const Key('connectCallPrefs'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _row('callPrefsRing', '🔔', 'Nhận cuộc gọi đến', v.ringEnabled, (on) => unawaited(_set('ringEnabled', on, v.copyWith(ringEnabled: on))),
            hint: v.ringEnabled ? null : 'Doanh nghiệp không gọi được cho bạn; bạn chỉ nhận thẻ "cuộc gọi nhỡ" trong chat.'),
        _row('callPrefsMic', '🎤', 'Bật micro khi vào cuộc gọi, cuộc họp', v.micOn, (on) => unawaited(_set('micOn', on, v.copyWith(micOn: on)))),
        _row('callPrefsCamera', '📹', 'Bật camera khi vào cuộc họp', v.cameraOn, (on) => unawaited(_set('cameraOn', on, v.copyWith(cameraOn: on)))),
        _row('callPrefsSpeaker', '🔊', 'Loa ngoài mặc định', v.speakerOn, (on) => unawaited(_set('speakerOn', on, v.copyWith(speakerOn: on)))),
        _row('callPrefsNoise', '🎧', 'Lọc tiếng ồn', v.noiseSuppression, (on) => unawaited(_set('noiseSuppression', on, v.copyWith(noiseSuppression: on)))),
        if (_error != null) Padding(padding: const EdgeInsets.fromLTRB(4, 6, 4, 0), child: Text(_error!, key: const Key('callPrefsError'), style: const TextStyle(color: ConnectCallColors.danger, fontSize: 13))),
        const Padding(
          padding: EdgeInsets.fromLTRB(4, 8, 4, 0),
          child: Text('Lịch sử gọi được lưu vào hồ sơ khách hàng ERP', style: TextStyle(color: ConnectCallColors.muted, fontSize: 12)),
        ),
      ],
    );
  }
}
