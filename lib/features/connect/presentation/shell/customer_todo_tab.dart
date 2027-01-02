import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../personal/data/personal_space_controller.dart';
import '../../personal/presentation/personal_todos.dart';
import '../connect_style.dart';
import '../customer/cx_theme.dart';
import 'customer_chat_tab.dart' show CustomerEmptyState;

/// Tab "To do" của khách (02/01/2027, thay Nhật ký): chip Tất cả | Hôm nay | Nhóm | Đã xong, ô thêm nhanh, danh sách việc (ô chọn, tên, hạn,
/// chip cuộc trò chuyện, ảnh người được giao), bấm để sửa.
class CustomerTodoTab extends StatelessWidget {
  const CustomerTodoTab({super.key, required this.personal, this.isGroup, this.onOpenChat});

  /// Vùng Cá nhân (null: chưa có tài khoản).
  final PersonalSpaceController? personal;
  final bool? Function(String conversationId)? isGroup;
  final Future<void> Function(String conversationId, String? title)? onOpenChat;

  @override
  Widget build(BuildContext context) {
    final c = personal;
    return Scaffold(
      backgroundColor: Cx.surface,
      appBar: const CxTopBar(key: Key('cxTodoBar'), title: 'To do', showBack: false),
      body: ConnectMaxWidth(
        maxWidth: 760,
        child: c == null
            ? const CustomerEmptyState(key: Key('cxTodoUnavailable'), icon: LucideIcons.listTodo, text: 'Chưa mở được To do')
            : PersonalTodoView(key: const Key('cxTodo'), controller: c, isGroup: isGroup, onOpenChat: onOpenChat),
      ),
    );
  }
}
