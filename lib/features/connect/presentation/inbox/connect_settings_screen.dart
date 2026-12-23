import 'package:flutter/material.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../call/connect_staff_goi_hop.dart';
import '../../data/connect_services.dart';
import '../../domain/connect_models.dart';
import '../../domain/connect_repositories.dart';
import '../connect_style.dart';
import 'connect_staff_widgets.dart';
import '../../data/api/connect_w3_api.dart';
import '../w3/connect_staff_w3.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Cài đặt Khách hàng của công ty (`GET|PUT settings`, chỉ quản trị): mức chia sẻ mặc định của khách mới và vài công tắc.
/// Mặc định đã chạy được; mỗi lần đổi lưu ngay, lỗi thì trả về giá trị cũ.
class ConnectSettingsScreen extends StatefulWidget {
  const ConnectSettingsScreen({super.key, this.inbox, this.w3Api});
  final ConnectInboxRepository? inbox;

  /// API cài đặt mời/nhóm/sự kiện (phần W3); mặc định phiên ERP.
  final ConnectStaffW3Api? w3Api;

  @override
  State<ConnectSettingsScreen> createState() => _ConnectSettingsScreenState();
}

class _ConnectSettingsScreenState extends State<ConnectSettingsScreen> {
  late final ConnectInboxRepository _inbox = widget.inbox ?? (ConnectServices.instance..ensureReady()).inbox;
  late final ConnectStaffW3Api _w3 = widget.w3Api ?? ConnectStaffW3Api.standard();
  ConnectCompanySettings? _value;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final v = await _inbox.companySettings();
      if (mounted) setState(() { _value = v; _error = null; });
    } catch (_) {
      if (mounted) setState(() => _error = 'connect.settings.load_failed'.tr());
    }
  }

  Future<void> _save(Map<String, Object?> patch) async {
    setState(() { _saving = true; _error = null; });
    try {
      final v = await _inbox.saveCompanySettings(patch);
      if (mounted) setState(() => _value = v);
    } catch (_) {
      if (mounted) setState(() => _error = 'connect.settings.save_failed'.tr());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _help() => showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    backgroundColor: Colors.white,
    builder: (_) => Padding(padding: const EdgeInsets.fromLTRB(20, 8, 20, 24), child: Text('connect.settings.help'.tr(), key: const Key('settingsHelpText'), style: const TextStyle(fontSize: 15, height: 1.45))),
  );

  @override
  Widget build(BuildContext context) {
    final v = _value;
    return Scaffold(
      backgroundColor: ConnectStyle.surface,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: ConnectStyle.ink,
        elevation: 0.5,
        title: Text('connect.settings.title'.tr(), style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.bold)),
        actions: [IconButton(key: const Key('settingsHelp'), tooltip: '?', constraints: const BoxConstraints(minWidth: 48, minHeight: 48), icon: const Icon(LucideIcons.circleHelp), onPressed: _help)],
      ),
      body: v == null
          ? Center(
              child: _error == null
                  ? const CircularProgressIndicator(color: ConnectStyle.brand)
                  : Column(mainAxisSize: MainAxisSize.min, children: [
                      Text(_error!, key: const Key('settingsError'), style: const TextStyle(color: ConnectStyle.muted)),
                      TextButton(style: TextButton.styleFrom(minimumSize: const Size(48, 48)), onPressed: _load, child: Text('connect.common.retry'.tr())),
                    ]),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              children: [
                if (_error != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(_error!, key: const Key('settingsError'), style: const TextStyle(color: ConnectStyle.danger, fontSize: 13))),
                Text('connect.settings.default_share'.tr(), style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                SegmentedButton<ConnectShareLevel>(
                  key: const Key('settingsShare'),
                  showSelectedIcon: false,
                  style: SegmentedButton.styleFrom(minimumSize: const Size(48, 44), padding: const EdgeInsets.symmetric(horizontal: 6)),
                  segments: [
                    for (final l in ConnectShareLevel.values) ButtonSegment(value: l, label: Text(shareLevelLabel(l), maxLines: 1, overflow: TextOverflow.ellipsis)),
                  ],
                  selected: {v.defaultShareLevel},
                  onSelectionChanged: _saving ? null : (s) => _save({'defaultShareLevel': s.first.name}),
                ),
                const SizedBox(height: 8),
                _toggle('settingsOwnersChange', 'connect.settings.owners_change', v.ownersMayChangeShare, 'ownersMayChangeShare'),
                _toggle('settingsGroupDm', 'connect.settings.group_dm', v.allowGroupDm, 'allowGroupDm'),
                _toggle('settingsNotifyOwner', 'connect.settings.notify_owner', v.notifyOwnerOnDm, 'notifyOwnerOnDm'),
                _toggle('settingsPreview', 'connect.settings.push_preview', v.customerPushPreview, 'customerPushPreview'),
                // Phần W3: khách mời đồng nghiệp, tạo nhóm, sự kiện (mọi bật/tắt, hạn, số lượt theo công ty).
                ConnectInviteGroupSettingsBox(api: _w3),
                // Cuộc gọi & họp online với khách (đợt 23/12): gọi nhóm, khách thêm người, họp online, nhắc giờ, biên bản, CRM.
                const ConnectStaffCallSettingsSection(),
              ],
            ),
    );
  }

  Widget _toggle(String key, String label, bool value, String field) => SwitchListTile(
    key: Key(key),
    contentPadding: EdgeInsets.zero,
    title: Text(label.tr(), style: const TextStyle(fontSize: 14.5)),
    value: value,
    onChanged: _saving ? null : (on) => _save({field: on}),
  );
}
