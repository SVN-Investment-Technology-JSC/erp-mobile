import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/api/connect_w3_api.dart';
import '../../domain/connect_models.dart';
import 'connect_invite_colleagues_screen.dart';
import 'connect_new_customer_group_screen.dart';

/// Một mục của menu "＋" phía khách (mẫu màn 3).
class ConnectPlusMenuItem {
  const ConnectPlusMenuItem({required this.key, required this.label, required this.icon, required this.onSelect});

  /// `create-group` | `invite-colleagues` (cùng khoá với web `CustomerPlusMenuItem`).
  final String key;
  final String label;
  final IconData icon;
  final VoidCallback onSelect;
}

/// Hai mục của menu "＋" phía khách: "Tạo nhóm" (màn 6) và "Mời đồng nghiệp" (màn 5). Vỏ khách (phần M1) gắn các mục này vào menu ＋ của mình.
/// [api]: API khách của doanh nghiệp đang mở (`ConnectCustomerW3Api.forTenant(tenantCode)`); [orderPicker]: ô chọn đơn của phần M4.
/// Từ "Nhóm mới" bấm "＋ Mời thêm qua QR / link" mở màn mời (chồng lên, xong quay lại màn nhóm).
List<ConnectPlusMenuItem> connectCustomerPlusMenuItems(
  BuildContext context, {
  required ConnectCustomerW3Api api,
  required String meName,
  ValueChanged<ConnectConversation>? onGroupCreated,
  ConnectOrderPickerBuilder? orderPicker,
  ConnectW3Share? share,
}) => [
  ConnectPlusMenuItem(
    key: 'create-group',
    label: 'Tạo nhóm',
    icon: LucideIcons.users,
    onSelect: () => openConnectCreateGroup(context, api: api, meName: meName, onGroupCreated: onGroupCreated, orderPicker: orderPicker, share: share),
  ),
  ConnectPlusMenuItem(
    key: 'invite-colleagues',
    label: 'Mời đồng nghiệp',
    icon: LucideIcons.userPlus,
    onSelect: () => showConnectInviteColleagues(context, api: api, share: share),
  ),
];

/// "Tạo nhóm": màn 6, kèm lối "Mời thêm qua QR / link" sang màn 5. Tạo xong gọi [onGroupCreated] (vỏ khách mở chat nhóm mới).
Future<ConnectConversation?> openConnectCreateGroup(
  BuildContext context, {
  required ConnectCustomerW3Api api,
  required String meName,
  ValueChanged<ConnectConversation>? onGroupCreated,
  ConnectOrderPickerBuilder? orderPicker,
  ConnectW3Share? share,
}) async {
  final created = await showConnectNewCustomerGroup(
    context,
    api: api,
    meName: meName,
    orderPicker: orderPicker,
    onInviteMore: () => showConnectInviteColleagues(context, api: api, share: share),
  );
  if (created != null) onGroupCreated?.call(created);
  return created;
}

/// Nút "＋" vẽ sẵn (mở menu với hai mục trên) cho vỏ khách nào chưa có menu ＋ riêng.
class ConnectCustomerPlusButton extends StatelessWidget {
  const ConnectCustomerPlusButton({super.key, required this.api, required this.meName, this.onGroupCreated, this.orderPicker, this.color, this.share});

  final ConnectCustomerW3Api api;
  final String meName;
  final ValueChanged<ConnectConversation>? onGroupCreated;
  final ConnectOrderPickerBuilder? orderPicker;
  final Color? color;
  final ConnectW3Share? share;

  @override
  Widget build(BuildContext context) {
    final items = connectCustomerPlusMenuItems(context, api: api, meName: meName, onGroupCreated: onGroupCreated, orderPicker: orderPicker, share: share);
    return PopupMenuButton<String>(
      key: const Key('connectPlusMenu'),
      tooltip: 'Tạo mới',
      icon: Icon(LucideIcons.plus, color: color, size: 26),
      onSelected: (k) => items.firstWhere((i) => i.key == k).onSelect(),
      itemBuilder: (_) => [
        for (final i in items)
          PopupMenuItem<String>(
            key: Key('connectPlus_${i.key}'),
            value: i.key,
            child: Row(children: [Icon(i.icon, size: 20), const SizedBox(width: 10), Text(i.label)]),
          ),
      ],
    );
  }
}
