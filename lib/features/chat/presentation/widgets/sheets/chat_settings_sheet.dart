import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../../shared/widgets/app_bottom_sheet.dart';
import '../../providers/chat_provider.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

/// "Cài đặt chat": ẩn trạng thái đã xem, ẩn trạng thái hoạt động (như Zalo). Gạt là lưu ngay; lỗi thì công tắc trả về như cũ.
Future<void> showChatSettingsSheet(BuildContext context) {
  final chat = context.read<ChatProvider>();
  // Làm mới giá trị từ máy chủ mỗi lần mở (thiết bị khác có thể đã đổi).
  chat.loadSettings();
  return showAppModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (ctx) => ChangeNotifierProvider<ChatProvider>.value(value: chat, child: const ChatSettingsSheet()),
  );
}

class ChatSettingsSheet extends StatelessWidget {
  const ChatSettingsSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final hide = context.select<ChatProvider, bool>((c) => c.hideReadReceipts);
    final hidePresence = context.select<ChatProvider, bool>((c) => c.hidePresence);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        // Material (không phải Container có nền) để hiệu ứng chạm của công tắc hiện được.
        child: Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(18, 16, 18, 4),
                child: Text(
                  'Cài đặt chat',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: WebPalette.neutral900),
                ),
              ),
              SwitchListTile(
                key: const Key('hideReadReceiptsSwitch'),
                value: hide,
                onChanged: (v) async {
                  final messenger = ScaffoldMessenger.maybeOf(context);
                  final ok = await context.read<ChatProvider>().setHideReadReceipts(v);
                  if (!ok) {
                    messenger?.showSnackBar(
                      const SnackBar(
                        content: Text('Không lưu được cài đặt, vui lòng thử lại.'),
                        backgroundColor: Colors.redAccent,
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  }
                },
                title: const Text(
                  'Ẩn trạng thái đã xem',
                  style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w500, color: WebPalette.neutral900),
                ),
                contentPadding: const EdgeInsets.symmetric(horizontal: 18),
              ),
              SwitchListTile(
                key: const Key('hidePresenceSwitch'),
                value: hidePresence,
                onChanged: (v) async {
                  final messenger = ScaffoldMessenger.maybeOf(context);
                  final ok = await context.read<ChatProvider>().setHidePresence(v);
                  if (!ok) {
                    messenger?.showSnackBar(
                      const SnackBar(
                        content: Text('Không lưu được cài đặt, vui lòng thử lại.'),
                        backgroundColor: Colors.redAccent,
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  }
                },
                title: const Text(
                  'Ẩn trạng thái hoạt động',
                  style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w500, color: WebPalette.neutral900),
                ),
                contentPadding: const EdgeInsets.symmetric(horizontal: 18),
              ),
              const SizedBox(height: 6),
            ],
          ),
        ),
      ),
    );
  }
}
