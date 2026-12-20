import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../../core/lifecycle/polling_controller.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/connect_inbox_access.dart';
import '../../data/connect_services.dart';
import '../../domain/connect_models.dart';
import '../../domain/connect_repositories.dart';
import '../connect_list_tile.dart';
import '../connect_style.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Khách CỦA MÌNH trong tab chat "Nội bộ" (web: danh sách Tin nhắn): hội thoại riêng với khách mình mời/phụ trách, hội thoại mình là thành viên
/// (`GET chat-list`). Chỉ chạy khi đủ quyền (`connect.inbox.view` hoặc `connect.invite.manage`) VÀ máy chủ bật tính năng. Tải lại khi có sự kiện
/// realtime của kênh khách (gom nhịp) và theo chu kỳ dự phòng; lỗi mạng giữ danh sách cũ.
class ConnectChatListController extends ChangeNotifier {
  ConnectChatListController({ConnectInboxRepository? inbox, ConnectChatRepository? chat, this.pollInterval = const Duration(seconds: 60)})
    : _inboxOverride = inbox,
      _chatOverride = chat;

  final ConnectInboxRepository? _inboxOverride;
  final ConnectChatRepository? _chatOverride;
  final Duration pollInterval;

  /// Tổng tin chưa đọc của khách (cộng vào huy hiệu tab Nội bộ).
  static final ValueNotifier<int> unread = ValueNotifier<int>(0);

  List<ConnectInboxItem> _items = const [];
  List<ConnectInboxItem> get items => _items;
  bool _enabled = false;
  bool get enabled => _enabled;
  bool _canInvite = false;

  /// Nút "Mời khách" ở thanh công cụ (đã bật tính năng và có quyền mời).
  bool get canInvite => _enabled && _canInvite;

  StreamSubscription<ConnectEvent>? _sub;
  PollingController? _poll;
  Timer? _debounce;
  bool _disposed = false;
  int _seq = 0;

  ConnectInboxRepository get _inbox => _inboxOverride ?? (ConnectServices.instance..ensureReady()).inbox;
  ConnectChatRepository get _chat => _chatOverride ?? (ConnectServices.instance..ensureReady()).staffChat;
  ConnectInboxRepository get inbox => _inbox;
  ConnectChatRepository get chat => _chat;

  /// Bật theo quyền của [auth]; không đủ quyền thì không gọi máy chủ.
  Future<void> start(AuthProvider auth) async {
    // Số chưa đọc là chung toàn app (huy hiệu tab Nội bộ): không giữ số của phiên/người dùng trước.
    unread.value = 0;
    if (!ConnectInboxAccess.canChat(auth)) return;
    _canInvite = ConnectInboxAccess.canInvite(auth);
    final known = ConnectInboxAccess.cachedChat(auth);
    final ok = known ?? await ConnectInboxAccess.resolveChat(auth, repository: _inboxOverride);
    if (_disposed || !ok) return;
    _enabled = true;
    notifyListeners();
    _sub = _chat.events().listen((_) {
      _debounce?.cancel();
      _debounce = Timer(const Duration(milliseconds: 400), reload);
    }, onError: (_) {});
    _poll = PollingController(name: 'connect_chat_list', interval: pollInterval, onTick: reload)..start();
    await reload();
  }

  Future<void> reload() async {
    if (!_enabled || _disposed) return;
    final seq = ++_seq;
    try {
      final list = await _inbox.chatList();
      if (_disposed || seq != _seq) return;
      _items = list;
      unread.value = list.where((i) => !i.conversation.muted).fold<int>(0, (n, i) => n + i.conversation.unreadCount);
      notifyListeners();
    } catch (_) {
      // giữ danh sách cũ
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _sub?.cancel();
    _poll?.dispose();
    _debounce?.cancel();
    super.dispose();
  }
}

/// Giữ số tin chưa đọc của KHÁCH ([ConnectChatListController.unread]) cập nhật cho cả app (bong bóng chat, huy hiệu), kể cả khi chưa
/// mở màn Chat: một bộ đếm nền theo người dùng/doanh nghiệp đang đăng nhập; đăng xuất hoặc đổi người thì dừng và về 0.
class ConnectUnreadWatcher {
  ConnectUnreadWatcher._();

  static ConnectChatListController? _controller;
  static String? _key;

  static void bind(AuthProvider auth) {
    final key = auth.isLoggedIn && !auth.isCustomerSession ? '${auth.tenantId ?? auth.tenantSlug ?? ''}|${auth.userId ?? ''}' : null;
    if (key == _key) return;
    unbind();
    if (key == null) return;
    _key = key;
    _controller = ConnectChatListController(pollInterval: const Duration(seconds: 45));
    unawaited(_controller!.start(auth));
  }

  static void unbind() {
    _controller?.dispose();
    _controller = null;
    _key = null;
    ConnectChatListController.unread.value = 0;
  }
}

/// Mốc xếp thứ tự của hội thoại khách: tin cuối, chưa có tin thì lúc mời (tạo khách).
DateTime? connectChatActivityAt(ConnectInboxItem item) => (item.conversation.lastMessageAt ?? item.customer?.joinedAt)?.toUtc();

/// Dòng phụ: tin cuối ("Bạn: ..."), chưa có tin thì trạng thái lời mời.
String connectChatListPreview(ConnectInboxItem item, {required String selfId}) {
  final text = connectPreviewText(item.conversation, selfId: selfId);
  if (text.isNotEmpty) return text;
  return item.customer?.pending == true ? 'connect.chat.list_pending'.tr() : 'connect.chat.list_joined'.tr();
}

/// Dòng hội thoại khách trong tab Nội bộ: cùng khung với dòng chat nội bộ, có nhãn "Khách".
class ConnectChatListRow extends StatelessWidget {
  const ConnectChatListRow({super.key, required this.item, required this.selfId, required this.onTap, this.timeText});
  final ConnectInboxItem item;
  final String selfId;
  final VoidCallback onTap;

  /// Giờ đã định dạng như dòng chat nội bộ (truyền từ danh sách để giống hệt).
  final String? timeText;

  @override
  Widget build(BuildContext context) {
    final p = ConnectPalette.of(context);
    final c = item.conversation;
    final unread = c.unreadCount > 0 || c.markedUnread;
    return Container(
      key: Key('connectChatRow_${c.id}'),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: WebPalette.neutral100),
      ),
      child: ListTile(
        onTap: onTap,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        leading: ConnectAvatar(name: c.title, size: 40),
        title: Row(
          children: [
            Flexible(
              child: Text(
                c.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 14, fontWeight: unread ? FontWeight.w800 : FontWeight.w600, color: WebPalette.neutral900),
              ),
            ),
            const SizedBox(width: 6),
            Container(
              key: const Key('connectChatTag'),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
              decoration: BoxDecoration(color: p.brandSoft, borderRadius: BorderRadius.circular(6)),
              child: Text('connect.chat.list_tag'.tr(), style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: p.dark ? p.ink : WebPalette.info800X0f766e)),
            ),
            if (c.muted)
              const Padding(
                padding: EdgeInsets.only(left: 4),
                child: Icon(LucideIcons.bellOff, size: 13.5, color: WebPalette.neutral400),
              ),
          ],
        ),
        subtitle: Text(
          connectChatListPreview(item, selfId: selfId),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 12, color: unread ? WebPalette.neutral900 : WebPalette.neutral500, fontWeight: unread ? FontWeight.w600 : FontWeight.normal),
        ),
        trailing: unread
            ? Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(color: Colors.redAccent, borderRadius: BorderRadius.circular(10)),
                child: Text('${c.unreadCount > 0 ? c.unreadCount : 1}', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
              )
            : (timeText == null || timeText!.isEmpty ? null : Text(timeText!, style: const TextStyle(fontSize: 11, color: WebPalette.neutral400))),
      ),
    );
  }
}
