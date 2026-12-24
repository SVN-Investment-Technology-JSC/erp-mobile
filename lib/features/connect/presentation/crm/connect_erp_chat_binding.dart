import 'package:flutter/material.dart';

import '../../../chat/data/models/chat_models.dart';
import '../../domain/connect_crm_models.dart';
import '../../domain/connect_crm_repository.dart';
import 'connect_erp_card.dart';
import 'connect_erp_ref_picker.dart';

/// Nối THẺ ERP vào một khung chat Connect (`ConnectChatThreadBackend.erp`): phía đang xem, kho thẻ (cùng đường dẫn hai phía), quyền cổng của
/// khách và cách mở đường dẫn của thẻ ("Xem chi tiết · Theo dõi": khách → chi tiết đơn; nhân viên → bảng điều khiển của khách).
class ConnectErpChatBinding {
  const ConnectErpChatBinding({required this.side, required this.cards, this.portalPermissions, this.onOpenPath});

  /// `customer` | `staff`.
  final String side;
  final ConnectErpCardRepository cards;
  final List<String>? portalPermissions;
  final void Function(BuildContext context, String path)? onOpenPath;

  bool get customerSide => side == 'customer';

  /// Gợi ý ô soạn đúng mẫu: khách "Nhắn tin, gõ # để gắn đơn…" (màn 4), nhân viên "Trả lời… (# để gắn chứng từ)" (màn 7).
  String get composerHint => customerSide ? 'Nhắn tin, gõ # để gắn đơn…' : 'Trả lời… (# để gắn chứng từ)';

  /// Vẽ tin thẻ [message] của hội thoại [conversationId] (canh phải khi là thẻ mình gửi); null khi tin không có thẻ đọc được.
  Widget? buildCard(BuildContext context, String conversationId, ChatMessage message, {required bool isMe, required VoidCallback refresh}) {
    final card = ConnectErpCardData.tryParse(message.erpCard);
    if (card == null) return null;
    final open = onOpenPath;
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
