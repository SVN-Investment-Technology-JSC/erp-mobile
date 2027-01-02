import 'package:flutter/material.dart';

import '../../../chat/data/models/chat_models.dart';
import '../../domain/connect_crm_models.dart';
import '../../domain/connect_crm_repository.dart';
import 'connect_erp_card.dart';
import 'connect_erp_ref_picker.dart';

/// Nối THẺ ERP vào một khung chat Connect (`ConnectChatThreadBackend.erp`): phía đang xem, kho thẻ (cùng đường dẫn hai phía), quyền cổng của
/// khách và cách mở đường dẫn của thẻ ("Xem chi tiết · Theo dõi": khách → chi tiết đơn; nhân viên → bảng điều khiển của khách).
class ConnectErpChatBinding {
  const ConnectErpChatBinding({required this.side, required this.cards, this.portalPermissions, this.onOpenPath, this.allowsSource, this.hashRefs});

  /// `customer` | `staff`.
  final String side;
  final ConnectErpCardRepository cards;
  final List<String>? portalPermissions;
  final void Function(BuildContext context, String path)? onOpenPath;

  /// Phần mở rộng sở hữu nguồn thẻ có đang bật không (nhân viên: `capabilities.sales` / `work`); tắt thì thẻ chỉ còn TĨNH (không nút, không mở),
  /// như máy chủ. Null = luôn bật.
  final bool Function(String source)? allowsSource;

  /// "#" gắn chứng từ có dùng được không (nhân viên: phần Bán hàng bật). Null = có.
  final bool Function()? hashRefs;

  bool get customerSide => side == 'customer';

  bool get hashRefsEnabled => !customerSide && (hashRefs?.call() ?? true);

  /// Vẽ tin thẻ [message] của hội thoại [conversationId] (canh phải khi là thẻ mình gửi); null khi tin không có thẻ đọc được.
  Widget? buildCard(BuildContext context, String conversationId, ChatMessage message, {required bool isMe, required VoidCallback refresh}) {
    final parsed = ConnectErpCardData.tryParse(message.erpCard);
    if (parsed == null) return null;
    final live = allowsSource?.call(parsed.source) ?? true;
    final card = live ? parsed : (ConnectErpCardData.tryParse({...parsed.toJson(), 'actions': const <Object>[], 'links': const <String, Object>{}}) ?? parsed);
    final open = live ? onOpenPath : null;
    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Padding(
        padding: EdgeInsets.only(left: isMe ? 0 : 36, right: isMe ? 4 : 0),
        child: ConnectErpCard(
          key: ValueKey('erp-${message.id}'),
          card: card,
          side: side,
          portalPermissions: portalPermissions,
          onAction: (actionId, note) async {
            await cards.action(conversationId, message.id, actionId, note: note);
            refresh();
          },
          onOpen: open == null ? null : (path) => open(context, path),
        ),
      ),
    );
  }

  Future<bool> openPicker(BuildContext context, String conversationId, {String query = ''}) =>
      showConnectErpRefPicker(context, repository: cards, conversationId: conversationId, customerSide: customerSide, initialQuery: query);
}
