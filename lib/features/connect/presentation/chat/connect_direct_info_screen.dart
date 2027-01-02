import 'package:flutter/material.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../chat/presentation/thread/chat_thread_control.dart';
import '../../../chat/presentation/widgets/components/chat_info_kit.dart';
import '../../../chat/presentation/widgets/components/chat_info_pins.dart';
import '../../domain/connect_models.dart';
import '../../domain/connect_repositories.dart';
import '../connect_style.dart';
import 'connect_chat_sheets.dart';
import 'connect_conversation_info_parts.dart';
import 'connect_conversation_menu.dart';
import 'connect_shared_media.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

/// "Thông tin hội thoại" 1-1 của kênh khách (bấm tên ở đầu khung chat), như màn của chat nội bộ: ảnh + tên (bấm tên để đặt tên gợi nhớ,
/// chỉ mình thấy), nút nhanh tắt thông báo (có hạn) / ghim, Ảnh/Video - Tệp - Liên kết, ẩn, xoá lịch sử, xoá hội thoại phía mình.
/// [conversation] là trạng thái lúc mở; màn tự tải lại sau mỗi thao tác qua [reload]. Trả `true` khi đã ẩn / xoá (khung chat đóng).
class ConnectDirectInfoScreen extends StatefulWidget {
  const ConnectDirectInfoScreen({
    super.key,
    required this.repository,
    required this.conversation,
    required this.personName,
    this.subtitle,
    this.reload,
    this.onConversationChanged,
    this.control,
    this.extras,
    this.customer = false,
  });

  /// Phần thêm của nơi mở ("Tạo nhóm với …", Chặn).
  final ConnectInfoExtrasBuilder? extras;

  /// Màn "Tuỳ chọn" kiểu Zalo của vỏ khách: ảnh, tên (bút sửa tên gợi nhớ), nút tròn Tìm tin nhắn · Tắt thông báo · Ghim, dòng Ảnh, file, link
  /// (dải ảnh), Nhắc hẹn, mục menu khung chat (Tin nhắn đã lưu, Họp online), Ẩn hội thoại, rồi vùng đỏ Chặn · Xoá lịch sử · Xoá hội thoại.
  final bool customer;

  /// Khung chat đang mở phía sau: có thì thêm "Tìm tin nhắn" và mục "Tin đã ghim" (tới tin, bỏ ghim).
  final ChatThreadControl? control;

  final ConnectChatRepository repository;
  final ConnectConversation conversation;

  /// Tên thật của người bên kia (khách: nhân viên phụ trách / doanh nghiệp).
  final String personName;
  final String? subtitle;

  /// Tải lại hội thoại sau thao tác (danh sách của nguồn); null là chỉ cập nhật tại chỗ.
  final Future<ConnectConversation?> Function()? reload;
  final ValueChanged<ConnectConversation>? onConversationChanged;

  @override
  State<ConnectDirectInfoScreen> createState() => _ConnectDirectInfoScreenState();
}

class _ConnectDirectInfoScreenState extends State<ConnectDirectInfoScreen> {
  late ConnectConversation _c = widget.conversation;
  bool _busy = false;

  ConnectConversationActions get _actions => ConnectConversationActions(widget.repository);

  Future<void> _refresh(ConnectConversation Function(ConnectConversation c) optimistic) async {
    var next = optimistic(_c);
    try {
      next = await widget.reload?.call() ?? next;
    } catch (_) {}
    if (!mounted) return;
    setState(() => _c = next);
    widget.onConversationChanged?.call(next);
  }

  Future<void> _alias() async {
    if (_busy) return;
    setState(() => _busy = true);
    final res = await _actions.editAlias(context, _c, personName: widget.personName);
    if (!mounted) return;
    setState(() => _busy = false);
    if (res.saved) await _refresh((x) => res.alias == null ? x.copyWith(clearAlias: true) : x.copyWith(alias: res.alias));
  }

  Future<void> _do(Future<bool> Function() action, ConnectConversation Function(ConnectConversation c) optimistic, {bool close = false}) async {
    if (_busy) return;
    setState(() => _busy = true);
    final changed = await action();
    if (!mounted) return;
    setState(() => _busy = false);
    if (!changed) return;
    if (close) {
      Navigator.of(context).pop(true);
      return;
    }
    await _refresh(optimistic);
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    final muteNote = connectMuteNote(c);
    final extras = widget.extras?.call(context, c) ?? ConnectInfoExtras.none;
    if (widget.customer) return _customerBuild(c, muteNote, extras);
    return ChatInfoScaffold(
      title: 'connect.chat.info_title'.tr(),
      children: [
        ChatInfoHero(
          avatar: ConnectAvatar(name: widget.personName, size: 84),
          onAvatarTap: extras.onAvatarTap,
          title: c.hasAlias ? c.alias!.trim() : widget.personName,
          titleTextKey: const Key('directTitle'),
          titleKey: const Key('directAlias'),
          titleEditable: true,
          titleEditSlot: MobileIconSlots.connectConversationAlias,
          onTitleTap: _busy ? null : _alias,
          subtitle: c.hasAlias ? widget.personName : widget.subtitle,
        ),
        const SizedBox(height: 18),
        ChatInfoQuickActions(
          children: [
            ...connectPrefsQuickActions(
              c,
              onMute: _busy ? null : () => _do(() => _actions.toggleMute(context, c), (x) => x.copyWith(muted: !x.isMutedNow)),
              onPin: _busy ? null : () => _do(() => _actions.togglePin(context, c), (x) => x.copyWith(pinned: !x.pinned, pinnedAt: x.pinned ? null : DateTime.now())),
            ),
            ?connectSearchQuickAction(widget.control),
            ...extras.quickActions,
          ],
        ),
        ?muteNote,
        const SizedBox(height: 8),
        if (widget.control != null)
          ChatInfoPinnedSection(
            control: widget.control!,
            nameOf: (id) => c.participants.where((p) => p.id == id).map((p) => p.displayName).firstOrNull ?? widget.personName,
          ),
        ConnectRemindersInfoCard(repository: widget.repository, conversationId: c.id),
        const SizedBox(height: 14),
        ConnectSharedMediaCard(repository: widget.repository, conversationId: c.id, people: c.participants),
        const SizedBox(height: 18),
        ChatInfoSectionLabel('connect.chat.settings_section'.tr()),
        ChatInfoCard(
          children: [
            ChatInfoTile(
              key: const Key('infoAlias'),
              slot: MobileIconSlots.connectConversationAlias,
              icon: LucideIcons.idCard,
              title: c.hasAlias ? 'connect.chat.alias_edit'.tr() : 'connect.chat.alias_set'.tr(),
              onTap: _busy ? null : _alias,
            ),
            ...extras.dangerTiles,
            ...connectPrefsTiles(
              onHide: _busy ? null : () => _do(() => _actions.hide(context, c, confirm: true), (x) => x, close: true),
              onClear: _busy ? null : () => _do(() => _actions.clearHistory(context, c), (x) => x),
              onDelete: _busy ? null : () => _do(() => _actions.delete(context, c), (x) => x, close: true),
            ),
          ],
        ),
      ],
    );
  }

  Widget _customerBuild(ConnectConversation c, Widget? muteNote, ConnectInfoExtras extras) {
    final menuTiles = connectMenuActionTiles(widget.control);
    final reminders = widget.repository.capabilities.reminders;
    return ChatInfoScaffold(
      title: 'Tuỳ chọn',
      children: [
        ChatInfoHero(
          avatar: ConnectAvatar(name: widget.personName, size: 84),
          onAvatarTap: extras.onAvatarTap,
          title: c.hasAlias ? c.alias!.trim() : widget.personName,
          titleTextKey: const Key('directTitle'),
          titleKey: const Key('directAlias'),
          titleEditable: true,
          titleEditSlot: MobileIconSlots.connectPortalRename,
          onTitleTap: _busy ? null : _alias,
          subtitle: c.hasAlias ? widget.personName : widget.subtitle,
        ),
        const SizedBox(height: 18),
        ChatInfoQuickActions(
          children: [
            ?connectSearchQuickAction(widget.control, customer: true),
            ...extras.quickActions,
            ...connectPrefsQuickActions(
              c,
              customer: true,
              onMute: _busy ? null : () => _do(() => _actions.toggleMute(context, c), (x) => x.copyWith(muted: !x.isMutedNow)),
              onPin: _busy
                  ? null
                  : () => _do(() => _actions.togglePin(context, c), (x) => x.copyWith(pinned: !x.pinned, pinnedAt: x.pinned ? null : DateTime.now())),
            ),
          ],
        ),
        ?muteNote,
        const SizedBox(height: 18),
        ConnectSharedMediaStrip(repository: widget.repository, conversationId: c.id, people: c.participants),
        if (widget.control != null)
          ChatInfoPinnedSection(
            control: widget.control!,
            nameOf: (id) => c.participants.where((p) => p.id == id).map((p) => p.displayName).firstOrNull ?? widget.personName,
          ),
        if (reminders || menuTiles.isNotEmpty || extras.rows.isNotEmpty) ...[
          const SizedBox(height: 14),
          ChatInfoCard(
            children: [
              if (reminders)
                ChatInfoTile(
                  key: const Key('infoReminders'),
                  slot: MobileIconSlots.connectPortalInfoReminders,
                  icon: LucideIcons.alarmClock,
                  title: 'Nhắc hẹn',
                  onTap: () => showConnectRemindersSheet(context, repository: widget.repository, conversationId: c.id),
                ),
              ...extras.rows,
              ...menuTiles,
            ],
          ),
        ],
        // Tên gợi nhớ: bút cạnh tên (không lặp dòng riêng).
        const SizedBox(height: 14),
        ChatInfoCard(
          children: [
            connectCustomerHideTile(onHide: _busy ? null : () => _do(() => _actions.hide(context, c, confirm: true), (x) => x, close: true)),
          ],
        ),
        const SizedBox(height: 14),
        ChatInfoCard(
          key: const Key('infoDanger'),
          children: [
            ...extras.dangerTiles,
            ...connectCustomerDangerTiles(
              onClear: _busy ? null : () => _do(() => _actions.clearHistory(context, c), (x) => x),
              onDelete: _busy ? null : () => _do(() => _actions.delete(context, c), (x) => x, close: true),
            ),
          ],
        ),
      ],
    );
  }
}
