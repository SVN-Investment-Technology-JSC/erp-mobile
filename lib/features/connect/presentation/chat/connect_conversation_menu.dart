import 'package:flutter/material.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../chat/presentation/widgets/components/chat_conversation_actions.dart';
import '../../data/api/connect_http.dart';
import '../../domain/connect_models.dart';
import '../../domain/connect_repositories.dart';

/// Mục nào của menu nhấn giữ (cùng bộ với chat nội bộ) được bật cho một hội thoại kênh khách. Không phụ thuộc giao diện để test.
class ConnectMenuSpec {
  const ConnectMenuSpec({
    required this.isUnread,
    required this.isPinned,
    required this.isMuted,
    this.muteNote,
    this.canSetAlias = false,
    this.canRenameGroup = false,
    this.canAddToGroup = false,
    this.canClearHistory = true,
    this.canLeaveGroup = false,
    this.canDissolveGroup = false,
  });
  final bool isUnread;
  final bool isPinned;
  final bool isMuted;

  /// "đến 14:30" / "vô thời hạn" khi đang tắt thông báo (như chat nội bộ).
  final String? muteNote;
  final bool canSetAlias;
  final bool canRenameGroup;
  final bool canAddToGroup;
  final bool canClearHistory;
  final bool canLeaveGroup;
  final bool canDissolveGroup;
}

/// Như menu nhấn giữ của chat nội bộ (docs/chat-thao-tac-chuan.md §4): ghim, đọc/chưa đọc, tên gợi nhớ (1-1), đổi tên nhóm (trưởng/phó hoặc
/// nhóm cho phép), thêm vào nhóm (CHỈ nhân viên, 1-1 với khách), tắt thông báo (có hạn), ẩn; nhóm đỏ: xoá lịch sử, rời nhóm (nhóm được
/// rời), giải tán (trưởng nhóm, nơi bật quản lý nhóm), xoá hội thoại. Nhóm đã giải tán không đổi tên / giải tán được.
ConnectMenuSpec connectConversationMenuSpec(ConnectConversation c, {required bool staffSide, bool canAddToGroup = false, bool groupManage = true, DateTime? now}) {
  final at = now ?? DateTime.now();
  final muted = c.isMutedAt(at);
  return ConnectMenuSpec(
    isUnread: c.unreadCount > 0 || c.markedUnread,
    isPinned: c.pinned,
    isMuted: muted,
    muteNote: muted ? chatMuteNote(c.mutedUntil?.toUtc().toIso8601String(), now: at) : null,
    canSetAlias: !c.isGroup,
    canRenameGroup: c.isGroup && !c.isDissolved && connectMayEditInfo(c.myRole, c.groupSettings),
    canAddToGroup: staffSide && !c.isGroup && canAddToGroup,
    canLeaveGroup: c.isGroup && c.canLeave,
    canDissolveGroup: c.isGroup && !c.isDissolved && groupManage && c.myRole == ConnectRole.owner,
  );
}

/// Thời điểm hết tắt thông báo từ lựa chọn của bảng chọn thời hạn (ISO) — null là vô thời hạn.
DateTime? connectMuteUntilOf(String? iso) => (iso ?? '').isEmpty ? null : DateTime.tryParse(iso!);

/// Thao tác chung với một hội thoại kênh khách (cả khách lẫn nhân viên), dùng ở menu nhấn giữ và các màn thông tin.
/// Mỗi hàm trả `true` khi đã đổi (người gọi tải lại danh sách); lỗi hiện câu của máy chủ (4xx) hoặc câu chung.
class ConnectConversationActions {
  ConnectConversationActions(this.repository);
  final ConnectChatRepository repository;

  /// Câu của máy chủ cho lỗi 4xx; 503 ("tính năng chưa sẵn sàng", vd. DB doanh nghiệp chưa có cột tên gợi nhớ) cũng là câu thân thiện của
  /// máy chủ. Lỗi khác (500, mạng) hiện câu chung.
  static String errorText(Object e) {
    if (e is! ConnectApiException || e.network) return 'connect.inbox.error'.tr();
    final status = e.status ?? 500;
    final message = (e.message ?? '').trim();
    if (message.isNotEmpty && (status < 500 || status == 503)) return message;
    if (status == 503) return 'connect.chat.feature_unavailable'.tr();
    return 'connect.inbox.error'.tr();
  }

  void _snack(ScaffoldMessengerState? m, String text, {bool error = false}) => m
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text), backgroundColor: error ? Colors.redAccent : null, behavior: SnackBarBehavior.floating));

  Future<bool> _try(ScaffoldMessengerState? m, Future<void> Function() call, {String? done}) async {
    try {
      await call();
      if (done != null) _snack(m, done);
      return true;
    } catch (e) {
      _snack(m, errorText(e), error: true);
      return false;
    }
  }

  Future<bool> _confirm(BuildContext context, {required String title, String? body, required String action, Key? key, bool danger = true}) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: body == null ? null : Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('connect.common.cancel'.tr())),
          ElevatedButton(
            key: key,
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: danger ? Colors.redAccent : null, foregroundColor: danger ? Colors.white : null),
            child: Text(action),
          ),
        ],
      ),
    );
    return ok == true;
  }

  /// Đang chưa đọc: đọc tới tin cuối (nếu có tin chưa đọc) và bỏ dấu "chưa đọc"; ngược lại đánh dấu chưa đọc.
  Future<void> toggleRead(ConnectConversation c) async {
    if (c.unreadCount > 0 || c.markedUnread) {
      final last = c.lastMessage;
      if (c.unreadCount > 0 && last != null && last.id.isNotEmpty) await repository.markRead(c.id, last.id);
      await repository.setConversationMarkedUnread(c.id, false);
    } else {
      await repository.setConversationMarkedUnread(c.id, true);
    }
  }

  /// Bật thông báo ngay; tắt thì hỏi thời hạn (1 giờ, 4 giờ, 8:00 sáng mai, đến khi mở lại) như chat nội bộ.
  Future<bool> toggleMute(BuildContext context, ConnectConversation c) async {
    final m = ScaffoldMessenger.maybeOf(context);
    if (c.isMutedNow) return _try(m, () => repository.setConversationMuted(c.id, false));
    final pick = await showMuteDurationSheet(context);
    if (!pick.selected) return false;
    return _try(m, () => repository.setConversationMuted(c.id, true, until: connectMuteUntilOf(pick.mutedUntil)));
  }

  Future<bool> togglePin(BuildContext context, ConnectConversation c) => _try(ScaffoldMessenger.maybeOf(context), () => repository.setConversationPinned(c.id, !c.pinned));

  /// Tên gợi nhớ (chỉ mình thấy, ≤ 60 ký tự); để trống là xoá. [personName] là tên thật để giải thích trong hộp thoại.
  /// Trả đã lưu chưa và tên gợi nhớ mới (null = đã xoá).
  Future<({bool saved, String? alias})> editAlias(BuildContext context, ConnectConversation c, {String? personName}) async {
    final res = await showChatAliasDialog(context, personName: personName ?? c.title, currentAlias: c.hasAlias ? c.alias : null);
    if (!res.saved || !context.mounted) return (saved: false, alias: null);
    final alias = res.alias;
    final ok = await _try(
      ScaffoldMessenger.maybeOf(context),
      () => repository.setConversationAlias(c.id, alias),
      done: alias == null ? 'connect.chat.alias_cleared'.tr() : 'connect.chat.alias_saved'.tr(args: {'name': alias}),
    );
    return (saved: ok, alias: alias);
  }

  Future<bool> renameGroup(BuildContext context, ConnectConversation c) async {
    final title = await showChatGroupRenameDialog(context, currentTitle: c.title);
    if (title == null || title.isEmpty || title == c.title || !context.mounted) return false;
    return _try(ScaffoldMessenger.maybeOf(context), () => repository.renameGroup(c.id, title), done: 'connect.chat.renamed'.tr(args: {'name': title}));
  }

  /// Ẩn khỏi danh sách (tin mới thì hiện lại). [confirm]: màn thông tin hỏi lại như chat nội bộ; menu nhấn giữ ẩn ngay.
  Future<bool> hide(BuildContext context, ConnectConversation c, {bool confirm = false}) async {
    if (confirm && !await _confirm(context, title: 'connect.chat.hide_title'.tr(), action: 'connect.chat.hide_confirm'.tr(), danger: false, key: const Key('confirmHideConversation'))) return false;
    if (!context.mounted) return false;
    return _try(ScaffoldMessenger.maybeOf(context), () => repository.hideConversation(c.id), done: 'connect.chat.hidden'.tr(args: {'name': c.displayTitle}));
  }

  Future<bool> clearHistory(BuildContext context, ConnectConversation c) async {
    if (!await _confirm(context, title: 'connect.chat.clear_title'.tr(), body: 'connect.chat.clear_body'.tr(), action: 'connect.chat.clear_confirm'.tr(), key: const Key('confirmClearHistory'))) return false;
    if (!context.mounted) return false;
    return _try(ScaffoldMessenger.maybeOf(context), () => repository.clearConversationHistory(c.id));
  }

  /// Xoá phía mình (xoá lịch sử + ẩn), hỏi lại như chat nội bộ.
  Future<bool> delete(BuildContext context, ConnectConversation c) async {
    final name = c.displayTitle;
    if (!await _confirm(context, title: 'connect.chat.delete_title'.tr(), body: 'connect.chat.delete_body'.tr(args: {'name': name}), action: 'connect.chat.delete_confirm'.tr(), key: const Key('confirmDeleteConversation'))) {
      return false;
    }
    if (!context.mounted) return false;
    return _try(ScaffoldMessenger.maybeOf(context), () => repository.deleteConversation(c.id), done: 'connect.chat.deleted'.tr(args: {'name': name}));
  }

  /// Rời nhóm, hỏi lại; máy chủ trả 409 kèm câu rõ (trưởng nhóm phải nhường quyền trước...) thì hiện đúng câu đó.
  Future<bool> leave(BuildContext context, ConnectConversation c) async {
    if (!await _confirm(context, title: 'connect.chat.leave_title'.tr(), body: 'connect.chat.leave_body'.tr(), action: 'connect.chat.leave'.tr(), key: const Key('confirmLeave'))) return false;
    if (!context.mounted) return false;
    return _try(ScaffoldMessenger.maybeOf(context), () => repository.leaveGroup(c.id));
  }

  /// Giải tán nhóm (chỉ trưởng nhóm), hỏi lại.
  Future<bool> dissolve(BuildContext context, ConnectConversation c) async {
    if (!await _confirm(context, title: 'connect.group.dissolve_title'.tr(), body: 'connect.group.dissolve_body'.tr(), action: 'connect.group.dissolve_confirm'.tr(), key: const Key('confirmDissolve'))) return false;
    if (!context.mounted) return false;
    return _try(ScaffoldMessenger.maybeOf(context), () => repository.dissolveGroup(c.id));
  }

  /// Chạy một mục của menu nhấn giữ. [onAddToGroup] (nhân viên) mở bảng thêm khách vào nhóm.
  Future<bool> run(BuildContext context, ConnectConversation c, ConversationMenuAction a, {String? personName, Future<bool> Function()? onAddToGroup}) async {
    switch (a) {
      case ConversationMenuAction.viewDetail:
        return false;
      case ConversationMenuAction.toggleRead:
        return _try(ScaffoldMessenger.maybeOf(context), () => toggleRead(c));
      case ConversationMenuAction.togglePin:
        return togglePin(context, c);
      case ConversationMenuAction.toggleMute:
        return toggleMute(context, c);
      case ConversationMenuAction.setAlias:
        return (await editAlias(context, c, personName: personName)).saved;
      case ConversationMenuAction.renameGroup:
        return renameGroup(context, c);
      case ConversationMenuAction.addToGroup:
        return await onAddToGroup?.call() ?? false;
      case ConversationMenuAction.hide:
        return hide(context, c);
      case ConversationMenuAction.clearHistory:
        return clearHistory(context, c);
      case ConversationMenuAction.leaveGroup:
        return leave(context, c);
      case ConversationMenuAction.dissolveGroup:
        return dissolve(context, c);
      case ConversationMenuAction.delete:
        return delete(context, c);
    }
  }
}

/// Menu nhấn giữ của hội thoại kênh khách: CÙNG mục, thứ tự, chữ, hộp thoại với chat nội bộ ([showMessengerConversationMenuWith]),
/// cộng nhóm mục [extras] (nhân viên: phụ trách, giao trao đổi, tạo nhóm, cấp lại link...) SAU "Ẩn trò chuyện", trước nhóm đỏ, chạy qua
/// [onExtra]. Trả `true` khi đã đổi gì.
Future<bool> showConnectConversationMenu<T>(
  BuildContext context, {
  required ConnectChatRepository repository,
  required ConnectConversation conversation,
  required bool staffSide,
  String? personName,
  bool canAddToGroup = false,
  Future<bool> Function()? onAddToGroup,
  List<ConversationMenuExtra<T>> extras = const [],
  String? extrasTitle,
  Future<bool> Function(T extra)? onExtra,
  Widget? subtitle,
  Key? sheetKey,
}) async {
  final c = conversation;
  final spec = connectConversationMenuSpec(c, staffSide: staffSide, canAddToGroup: canAddToGroup && onAddToGroup != null, groupManage: repository.capabilities.groupManage);
  final picked = await showMessengerConversationMenuWith<T>(
    context: context,
    title: c.displayTitle,
    subtitle: subtitle,
    isUnread: spec.isUnread,
    isPinned: spec.isPinned,
    isMuted: spec.isMuted,
    muteNote: spec.muteNote,
    canSetAlias: spec.canSetAlias,
    hasAlias: c.hasAlias,
    canRenameGroup: spec.canRenameGroup,
    canAddToGroup: spec.canAddToGroup,
    canClearHistory: spec.canClearHistory,
    canLeaveGroup: spec.canLeaveGroup,
    canDissolveGroup: spec.canDissolveGroup,
    extras: extras,
    extrasTitle: extrasTitle,
    sheetKey: sheetKey,
  );
  if (picked == null || !context.mounted) return false;
  final extra = picked.extra;
  if (extra != null) return await onExtra?.call(extra) ?? false;
  final action = picked.action;
  if (action == null) return false;
  return ConnectConversationActions(repository).run(context, c, action, personName: personName, onAddToGroup: onAddToGroup);
}
