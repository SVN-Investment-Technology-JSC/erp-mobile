import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../data/api/connect_http.dart';
import '../../domain/connect_models.dart';
import '../../domain/connect_repositories.dart';
import '../../../chat/presentation/thread/chat_thread_control.dart';
import '../../../chat/presentation/widgets/components/chat_info_kit.dart';
import '../../../chat/presentation/widgets/components/chat_info_pins.dart';
import '../../../chat/presentation/widgets/sheets/group_board_screens.dart';
import '../connect_style.dart';
import 'connect_chat_sheets.dart';
import 'connect_conversation_info_parts.dart';
import 'connect_conversation_menu.dart';
import 'connect_group_avatar.dart';
import 'connect_group_manage_screen.dart';
import 'connect_shared_media.dart';
import '../../data/api/connect_w3_api.dart';
import '../w3/connect_group_events.dart' show ConnectGroupEventsInfoCard;
import '../w3/connect_group_w3_sections.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

/// Thông tin nhóm của kênh khách, có VAI TRÒ như nhóm chat nội bộ: trưởng nhóm / phó nhóm / thành viên.
/// - Trưởng & phó: đổi tên/ảnh, thêm/bớt thành viên, link mời nhóm, "Quản lý nhóm" (quyền thành viên, duyệt người mới). Chỉ trưởng nhóm:
///   bổ nhiệm/gỡ phó nhóm, nhường quyền, giải tán nhóm. Nhóm cho phép thì thành viên cũng đổi được tên/ảnh, tạo ghi chú/bình chọn.
/// - Mọi người: tắt thông báo (có hạn), ghim, bảng tin nhóm (ghi chú, bình chọn), Ảnh/Video - Tệp - Liên kết, ẩn, xoá lịch sử, xoá hội
///   thoại phía mình, rời nhóm (trưởng nhóm phải nhường quyền trước). Chỉ TÊN HIỂN THỊ, không có số điện thoại.
/// - Nhóm đã giải tán: chỉ xem lại (không đổi tên/ảnh/thành viên).
/// Dựng bằng khối giao diện của "Thông tin hội thoại" chat nội bộ (`chat_info_kit.dart`). Trả `true` khi đã rời / giải tán (màn chat đóng).
class ConnectGroupInfoScreen extends StatefulWidget {
  const ConnectGroupInfoScreen({super.key, required this.repository, required this.conversationId, required this.selfId, this.onConversationChanged, this.w3Api, this.control, this.extras, this.customer = false});
  final ConnectChatRepository repository;

  /// Phần thêm của nơi mở (dòng chức năng, dòng đỏ).
  final ConnectInfoExtrasBuilder? extras;

  /// Màn "Tuỳ chọn" kiểu Zalo của vỏ khách: nút tròn Tìm tin nhắn · Tắt thông báo · Ghim · Thêm thành viên, dòng Ảnh, file, link (dải ảnh),
  /// Lịch nhóm, Quản lý nhóm, Nhắc hẹn, Thành viên…, rồi vùng đỏ Xoá lịch sử · Xoá hội thoại · Rời nhóm · Giải tán.
  final bool customer;

  /// Khung chat đang mở phía sau (mở từ khung chat): có thì thêm "Tìm tin nhắn" và mục "Tin đã ghim" (tới tin, bỏ ghim).
  final ChatThreadControl? control;

  /// API phần W3 (cây người mời, link nhóm có truy vết, lịch nhóm); mặc định theo [repository]. Null (nguồn không hỗ trợ) thì ẩn.
  final ConnectGroupW3Api? w3Api;
  final String conversationId;
  final String selfId;

  /// Hội thoại vừa đổi (tắt thông báo, ghim, tên, giải tán, thiết lập): khung chat phía sau cập nhật đầu khung / ô soạn.
  final ValueChanged<ConnectConversation>? onConversationChanged;

  @override
  State<ConnectGroupInfoScreen> createState() => _ConnectGroupInfoScreenState();
}

class _ConnectGroupInfoScreenState extends State<ConnectGroupInfoScreen> {
  ConnectGroupInfo? _info;
  String? _error;
  bool _busy = false;

  ConnectConversationActions get _actions => ConnectConversationActions(widget.repository);
  late final ConnectGroupW3Api? _w3 = widget.w3Api ?? ConnectGroupW3Api.forRepository(widget.repository);

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Hội thoại để vẽ nút nhanh (nguồn cũ không trả kèm thì dựng tối thiểu từ thông tin nhóm).
  ConnectConversation _convOf(ConnectGroupInfo i) =>
      i.conversation ??
      ConnectConversation(id: i.id, kind: ConnectConversationKind.group, title: i.title, participants: i.members, myRole: i.myRole, groupSettings: i.settings, avatarVersion: i.avatarVersion, dissolvedAt: i.dissolvedAt);

  Future<void> _load() async {
    try {
      final i = await widget.repository.getGroup(widget.conversationId);
      if (!mounted) return;
      setState(() {
        _info = i;
        _error = null;
      });
      widget.onConversationChanged?.call(_convOf(i));
    } catch (_) {
      if (mounted) setState(() => _error = 'connect.inbox.error'.tr());
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    try {
      await action();
      await _load();
    } catch (e) {
      if (mounted) setState(() => _error = ConnectConversationActions.errorText(e));
    }
  }

  /// Thao tác chung (tắt tiếng, ghim, ẩn, xoá...) đã tự báo lỗi: thành công thì tải lại.
  Future<void> _pref(Future<bool> Function(ConnectConversation c) action) async {
    final info = _info;
    if (info == null || _busy) return;
    setState(() => _busy = true);
    final changed = await action(_convOf(info));
    if (mounted) setState(() => _busy = false);
    if (changed) await _load();
  }

  Future<void> _rename() async {
    final ctl = TextEditingController(text: _info?.title ?? '');
    final v = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('connect.group.rename'.tr()),
        content: TextField(key: const Key('renameField'), controller: ctl, autofocus: true, maxLength: 120, decoration: ConnectStyle.field('connect.group.name'.tr())),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text('connect.common.cancel'.tr())),
          TextButton(key: const Key('renameOk'), onPressed: () => Navigator.pop(ctx, ctl.text.trim()), child: Text('connect.common.continue'.tr())),
        ],
      ),
    );
    if (v != null && v.isNotEmpty) await _run(() => widget.repository.renameGroup(widget.conversationId, v));
  }

  Future<void> _changeAvatar() async {
    if (_busy) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      final v = await pickAndSetConnectGroupAvatar(context, repository: widget.repository, conversationId: widget.conversationId);
      if (v != null) {
        messenger?.showSnackBar(SnackBar(content: Text('connect.group.avatar_updated'.tr()), behavior: SnackBarBehavior.floating));
        await _load();
      }
    } catch (e) {
      messenger?.showSnackBar(SnackBar(content: Text(connectAvatarErrorText(e)), backgroundColor: Colors.redAccent, behavior: SnackBarBehavior.floating));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _removeAvatar() async {
    await _run(() async {
      await widget.repository.removeGroupAvatar(widget.conversationId);
      ConnectConversationAvatar.forget(widget.conversationId);
    });
  }

  Future<void> _addMembers() async {
    List<ConnectParticipant> contacts;
    try {
      contacts = await widget.repository.listAddableContacts(widget.conversationId);
    } catch (_) {
      return;
    }
    if (!mounted) return;
    final picked = <String>{};
    final ids = await showDialog<Set<String>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text('connect.group.add'.tr()),
          content: SizedBox(
            width: double.maxFinite,
            child: contacts.isEmpty
                ? Text('connect.group.no_contacts'.tr())
                : ListView(shrinkWrap: true, children: [
                    for (final c in contacts)
                      CheckboxListTile(
                        key: Key('addable_${c.id}'),
                        value: picked.contains(c.id),
                        title: Text(c.displayName),
                        onChanged: (v) => setS(() => v == true ? picked.add(c.id) : picked.remove(c.id)),
                      ),
                  ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text('connect.common.cancel'.tr())),
            TextButton(key: const Key('addOk'), onPressed: () => Navigator.pop(ctx, picked), child: Text('connect.common.continue'.tr())),
          ],
        ),
      ),
    );
    if (ids != null && ids.isNotEmpty) await _run(() => widget.repository.addGroupMembers(widget.conversationId, ids.toList()));
  }

  Future<void> _leave() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('connect.chat.leave_title'.tr()),
        content: Text('connect.chat.leave_body'.tr()),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('connect.common.cancel'.tr())),
          TextButton(key: const Key('confirmLeave'), onPressed: () => Navigator.pop(ctx, true), child: Text('connect.chat.leave'.tr())),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await widget.repository.leaveGroup(widget.conversationId);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      // Máy chủ trả 409 kèm câu rõ ràng (trưởng nhóm phải nhường quyền trước, không phải thành viên, hội thoại 1-1...): hiện đúng câu đó.
      // Không có câu (máy chủ cũ) mà mình là trưởng nhóm thật thì nhắc nhường quyền.
      if (!mounted) return;
      final serverText = e is ConnectApiException && !e.network && (e.message ?? '').trim().isNotEmpty;
      setState(() => _error = !serverText && _info?.canDissolve == true ? 'connect.group.owner_leave'.tr() : ConnectConversationActions.errorText(e));
    }
  }

  Future<void> _dissolve() async {
    final info = _info;
    if (info == null) return;
    if (!await _actions.dissolve(context, _convOf(info)) || !mounted) return;
    Navigator.pop(context, true);
  }

  Future<void> _openManage() async {
    final info = _info;
    if (info == null) return;
    var dissolved = false;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => ConnectGroupManageScreen(repository: widget.repository, info: info, onChanged: _load, onDissolved: () => dissolved = true)),
    );
    if (!mounted) return;
    if (dissolved) {
      Navigator.pop(context, true);
    } else {
      await _load();
    }
  }

  String _nameOf(String id) {
    for (final m in _info?.members ?? const <ConnectParticipant>[]) {
      if (m.id == id) return m.displayName;
    }
    return 'connect.group.someone'.tr();
  }

  void _openNotes(ConnectGroupInfo info) => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => GroupNotesScreen(
        conversationId: info.id,
        myUserId: widget.selfId,
        canWrite: !info.isDissolved && connectMayPin(info.myRole, info.settings),
        isAdmin: info.canManage,
        api: widget.repository.groupBoard(info.id),
        nameOf: _nameOf,
      ),
    ),
  );

  void _openPolls(ConnectGroupInfo info) => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => GroupPollsScreen(
        conversationId: info.id,
        myUserId: widget.selfId,
        canCreate: !info.isDissolved && connectMayPin(info.myRole, info.settings),
        isAdmin: info.canManage,
        api: widget.repository.groupBoard(info.id),
        nameOf: _nameOf,
      ),
    ),
  );

  String _roleLabel(ConnectRole r) => switch (r) {
    ConnectRole.owner => 'connect.group.role.owner'.tr(),
    ConnectRole.deputy => 'connect.group.role.deputy'.tr(),
    ConnectRole.member => 'connect.group.role.member'.tr(),
  };

  @override
  Widget build(BuildContext context) {
    final info = _info;
    if (info == null) {
      return ChatInfoScaffold(
        title: 'connect.group.title'.tr(),
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 48),
            child: _error == null ? const CircularProgressIndicator(color: ConnectStyle.brand) : Text(_error!),
          ),
        ],
      );
    }
    final conv = _convOf(info);
    final live = !info.isDissolved;
    final isOwner = info.myRole == ConnectRole.owner;
    final caps = widget.repository.capabilities;
    final isOwnerCan = isOwner && caps.groupManage && live;
    // Giải tán: chỉ trưởng nhóm THẬT (máy chủ 403 với người khác, kể cả nhân viên quản lý nhóm).
    final canDissolve = info.canDissolve && caps.groupManage && live;
    final canManage = info.canManage && caps.groupManage && live;
    final canEditInfo = caps.groupManage && live && connectMayEditInfo(info.myRole, info.settings);
    final canAvatar = canEditInfo && caps.groupAvatar;
    final canMembers = canManage && caps.groupMembers;
    final canLink = info.canManage && caps.groupInviteLink && live;
    final link = info.inviteLink ?? info.invite?.link;
    final muteNote = connectMuteNote(conv);
    final staffSide = info.members.any((m) => m.id == widget.selfId && m.isStaff);
    final extras = widget.extras?.call(context, conv) ?? ConnectInfoExtras.none;
    if (widget.customer) {
      return _customerBuild(info, conv, live: live, isOwnerCan: isOwnerCan, canDissolve: canDissolve, canManage: canManage, canEditInfo: canEditInfo, canAvatar: canAvatar, canMembers: canMembers, canLink: canLink, link: link, muteNote: muteNote, staffSide: staffSide, extras: extras);
    }
    return ChatInfoScaffold(
      title: 'connect.group.title'.tr(),
      children: [
        ChatInfoHero(
          avatar: ConnectConversationAvatar(name: info.title, conversationId: info.id, group: true, avatarVersion: info.avatarVersion ?? conv.avatarVersion, repository: widget.repository, size: 84),
          avatarEditable: canAvatar,
          onAvatarTap: canAvatar && !_busy ? _changeAvatar : null,
          title: info.title,
          titleTextKey: const Key('groupTitle'),
          titleKey: canEditInfo ? const Key('renameButton') : null,
          titleEditable: canEditInfo,
          onTitleTap: canEditInfo ? _rename : null,
          subtitle: 'connect.group.members'.tr(args: {'n': info.members.length}),
        ),
        const SizedBox(height: 18),
        ChatInfoQuickActions(
          children: [
            ...connectPrefsQuickActions(conv, onMute: _busy ? null : () => _pref((c) => _actions.toggleMute(context, c)), onPin: _busy ? null : () => _pref((c) => _actions.togglePin(context, c))),
            if (canMembers) ChatInfoQuickAction(key: const Key('addMembersButton'), slot: MobileIconSlots.connectGroupAddMember, icon: LucideIcons.userPlus, label: 'connect.group.add'.tr(), onTap: _addMembers),
            ?connectSearchQuickAction(widget.control),
            if (canManage) ChatInfoQuickAction(key: const Key('quickManage'), slot: MobileIconSlots.connectGroupManage, icon: LucideIcons.settings, label: 'connect.group.manage'.tr(), onTap: _openManage),
          ],
        ),
        ?muteNote,
        if (info.isDissolved) ...[const SizedBox(height: 14), ChatInfoNotice('connect.group.dissolved_notice'.tr(), key: const Key('groupDissolvedNotice'), alert: true)],
        // Lịch của nhóm: sự kiện sắp tới (RSVP), tạo sự kiện, xem lịch nhóm — trong màn thông tin, không giữa khung chat.
        if (_w3 != null)
          ConnectGroupEventsInfoCard(
            key: ValueKey('groupEvents_${info.id}'),
            api: _w3,
            conversationId: info.id,
            groupTitle: info.title,
            canCreate: live && connectMayPin(info.myRole, info.settings),
          ),
        if (canManage && info.joinRequests.isNotEmpty) ...[
          const SizedBox(height: 14),
          ChatInfoCard(
            children: [
              ChatInfoTile(
                key: const Key('infoJoinRequests'),
                slot: MobileIconSlots.connectGroupJoinRequests,
                icon: LucideIcons.userCheck,
                title: 'connect.group.requests'.tr(args: {'n': info.joinRequests.length}),
                onTap: _openManage,
              ),
            ],
          ),
        ],
        const SizedBox(height: 22),

        ..._membersAndW3(info, isOwnerCan: isOwnerCan, canMembers: canMembers, staffSide: staffSide),

        if (canLink) ...[
          const SizedBox(height: 14),
          _inviteSection(info, link),
        ],

        ..._boardSection(info, caps),
        // Tin đã ghim (tới tin, bỏ ghim theo quyền ghim của nhóm).
        if (widget.control != null) ChatInfoPinnedSection(control: widget.control!, nameOf: _nameOf, canUnpin: live && connectMayPin(info.myRole, info.settings)),
        ConnectRemindersInfoCard(repository: widget.repository, conversationId: widget.conversationId),
        const SizedBox(height: 14),

        // Ảnh/Video, Tệp, Liên kết
        ConnectSharedMediaCard(
          repository: widget.repository,
          conversationId: widget.conversationId,
          isGroup: true,
          people: info.members,
          canSetGroupAvatar: canAvatar,
          selfId: widget.selfId,
          onAvatarChanged: _load,
        ),

        ?_errorText(),
        const SizedBox(height: 18),

        // Thiết lập + vùng nguy hiểm (như chat nội bộ): ẩn, gỡ ảnh, xoá lịch sử, xoá phía mình, rời nhóm, giải tán (trưởng nhóm).
        ChatInfoSectionLabel('connect.chat.settings_section'.tr()),
        ChatInfoCard(
          children: [
            ...connectPrefsTiles(
              onHide: _busy ? null : () => _pref((c) async => await _actions.hide(context, c, confirm: true) && _close()),
              onClear: _busy ? null : () => _pref((c) => _actions.clearHistory(context, c)),
              onDelete: _busy ? null : () => _pref((c) async => await _actions.delete(context, c) && _close()),
            ),
            ?_removeAvatarTile(info, conv, canAvatar),
            ...extras.dangerTiles,
            _leaveTile(MobileIconSlots.connectGroupLeave),
            if (canDissolve) _dissolveTile(MobileIconSlots.connectGroupDissolve),
          ],
        ),
      ],
    );
  }

  /// Thành viên + vai trò (như "Thành viên nhóm" của chat nội bộ): chỉ TÊN HIỂN THỊ, không số điện thoại. Rồi phần W3: cây người mời, mời
  /// vào nhóm (QR / link có truy vết), thiết lập của trưởng/phó.
  List<Widget> _membersAndW3(ConnectGroupInfo info, {required bool isOwnerCan, required bool canMembers, required bool staffSide}) => [
    ChatInfoCollapsible(
      toggleKey: const Key('groupMembers-toggle'),
      title: '${'connect.inbox.members'.tr()} (${info.members.length})',
      children: [for (final m in info.members) _memberTile(m, isOwnerCan: isOwnerCan, canMembers: canMembers, staffSide: staffSide)],
    ),
    if (_w3 != null) ...[
      const SizedBox(height: 14),
      ConnectGroupW3Sections(
        api: _w3,
        conversationId: info.id,
        groupTitle: info.title,
        meId: widget.selfId,
        meName: info.members.where((m) => m.id == widget.selfId).map((m) => m.displayName).firstOrNull ?? 'Bạn',
        dissolved: info.isDissolved,
        canCreateEvent: connectMayPin(info.myRole, info.settings),
        showCalendar: false,
        onChanged: _load,
      ),
    ],
  ];

  Widget _inviteSection(ConnectGroupInfo info, String? link) => ChatInfoCollapsible(
        toggleKey: const Key('groupInvite-toggle'),
        title: 'connect.group.invite'.tr(),
        children: [
          if (link != null)
            _linkTile(link)
          else if (info.invite != null)
            Padding(
              key: const Key('groupInviteOther'),
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
              child: Text('connect.group.link_other_device'.tr(args: {'hint': info.invite!.hint ?? ''}), style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral500)),
            ),
          if (link == null)
            ChatInfoTile(
              key: const Key('createLink'),
              slot: MobileIconSlots.connectGroupInviteLink,
              icon: LucideIcons.link2,
              title: info.invite == null ? 'connect.group.invite_create'.tr() : 'connect.group.link_new'.tr(),
              onTap: () => _run(() => widget.repository.createGroupInviteLink(widget.conversationId)),
            ),
          if (link != null || info.invite != null)
            ChatInfoTile(
              key: const Key('revokeLink'),
              slot: MobileIconSlots.connectGroupInviteRevoke,
              icon: LucideIcons.unlink,
              title: 'connect.group.revoke'.tr(),
              isDanger: true,
              showChevron: false,
              onTap: () => _run(() => widget.repository.revokeGroupInviteLink(widget.conversationId)),
            ),
        ],
      );

  /// Bảng tin nhóm: ghi chú, bình chọn (cùng màn với chat nội bộ, dữ liệu qua API kênh khách).
  List<Widget> _boardSection(ConnectGroupInfo info, ConnectChatCapabilities caps) => [
    if (caps.groupBoard) ...[
      const SizedBox(height: 14),
      ChatInfoCollapsible(
        toggleKey: const Key('infoBoard-toggle'),
        title: 'connect.group.board'.tr(),
        children: [
          ChatInfoTile(key: const Key('infoNotes'), slot: MobileIconSlots.connectGroupNotes, icon: LucideIcons.stickyNote, title: 'connect.group.notes'.tr(), onTap: () => _openNotes(info)),
          ChatInfoTile(key: const Key('infoPolls'), slot: MobileIconSlots.connectGroupPolls, icon: LucideIcons.chartColumn, title: 'connect.group.polls'.tr(), onTap: () => _openPolls(info)),
        ],
      ),
    ],
  ];

  Widget? _errorText() => _error == null
      ? null
      : Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text(_error!, key: const Key('groupError'), style: const TextStyle(color: ConnectStyle.danger, fontSize: 13)),
        );

  Widget? _removeAvatarTile(ConnectGroupInfo info, ConnectConversation conv, bool canAvatar) => canAvatar && (info.avatarVersion ?? conv.avatarVersion) != null
      ? ChatInfoTile(key: const Key('removeGroupAvatar'), slot: MobileIconSlots.connectGroupAvatarRemove, icon: LucideIcons.imageOff, title: 'connect.group.avatar_remove'.tr(), onTap: _busy ? null : _removeAvatar)
      : null;

  Widget _leaveTile(String slot) =>
      ChatInfoTile(key: const Key('leaveGroupButton'), slot: slot, icon: LucideIcons.logOut, title: 'connect.chat.leave'.tr(), isDanger: true, showChevron: false, onTap: _leave);

  Widget _dissolveTile(String slot) => ChatInfoTile(
    key: const Key('infoDissolve'),
    slot: slot,
    icon: LucideIcons.userX,
    title: 'connect.group.dissolve'.tr(),
    isDanger: true,
    showChevron: false,
    onTap: _busy ? null : _dissolve,
  );

  /// Kiểu Zalo (vỏ khách): ảnh + tên, nút tròn có nhãn, dòng có icon, vùng đỏ cuối. Icon qua vị trí `connect.portal.info.*` (nút tròn, dòng
  /// riêng của màn Tuỳ chọn) hoặc vị trí sẵn có của nhóm (ghi chú, bình chọn, link mời…).
  Widget _customerBuild(
    ConnectGroupInfo info,
    ConnectConversation conv, {
    required bool live,
    required bool isOwnerCan,
    required bool canDissolve,
    required bool canManage,
    required bool canEditInfo,
    required bool canAvatar,
    required bool canMembers,
    required bool canLink,
    required String? link,
    required Widget? muteNote,
    required bool staffSide,
    required ConnectInfoExtras extras,
  }) {
    final caps = widget.repository.capabilities;
    final rows = <Widget>[
      if (canManage) ChatInfoTile(key: const Key('quickManage'), slot: MobileIconSlots.connectPortalInfoManage, icon: LucideIcons.settings, title: 'connect.group.manage'.tr(), onTap: _openManage),
      if (canManage && info.joinRequests.isNotEmpty)
        ChatInfoTile(
          key: const Key('infoJoinRequests'),
          slot: MobileIconSlots.connectGroupJoinRequests,
          icon: LucideIcons.userCheck,
          title: 'connect.group.requests'.tr(args: {'n': info.joinRequests.length}),
          onTap: _openManage,
        ),
      if (caps.reminders)
        ChatInfoTile(
          key: const Key('infoReminders'),
          slot: MobileIconSlots.connectPortalInfoReminders,
          icon: LucideIcons.alarmClock,
          title: 'Nhắc hẹn',
          onTap: () => showConnectRemindersSheet(context, repository: widget.repository, conversationId: widget.conversationId),
        ),
      ...extras.rows,
      ...connectMenuActionTiles(widget.control),
    ];
    return ChatInfoScaffold(
      title: 'Tuỳ chọn',
      children: [
        ChatInfoHero(
          avatar: ConnectConversationAvatar(name: info.title, conversationId: info.id, group: true, avatarVersion: info.avatarVersion ?? conv.avatarVersion, repository: widget.repository, size: 84),
          avatarEditable: canAvatar,
          onAvatarTap: canAvatar && !_busy ? _changeAvatar : null,
          title: info.title,
          titleTextKey: const Key('groupTitle'),
          titleKey: canEditInfo ? const Key('renameButton') : null,
          titleEditable: canEditInfo,
          titleEditSlot: MobileIconSlots.connectPortalRename,
          onTitleTap: canEditInfo ? _rename : null,
          subtitle: 'connect.group.members'.tr(args: {'n': info.members.length}),
        ),
        const SizedBox(height: 18),
        ChatInfoQuickActions(
          children: [
            ?connectSearchQuickAction(widget.control, customer: true),
            ...connectPrefsQuickActions(conv, customer: true, onMute: _busy ? null : () => _pref((c) => _actions.toggleMute(context, c)), onPin: _busy ? null : () => _pref((c) => _actions.togglePin(context, c))),
            if (canMembers) ChatInfoQuickAction(key: const Key('addMembersButton'), slot: MobileIconSlots.connectPortalInfoAddMember, icon: LucideIcons.userPlus, label: 'connect.group.add'.tr(), onTap: _addMembers),
          ],
        ),
        ?muteNote,
        if (info.isDissolved) ...[const SizedBox(height: 14), ChatInfoNotice('connect.group.dissolved_notice'.tr(), key: const Key('groupDissolvedNotice'), alert: true)],
        const SizedBox(height: 18),
        ConnectSharedMediaStrip(
          repository: widget.repository,
          conversationId: widget.conversationId,
          isGroup: true,
          people: info.members,
          canSetGroupAvatar: canAvatar,
          selfId: widget.selfId,
          onAvatarChanged: _load,
        ),
        // Lịch nhóm: dòng gọn (sự kiện sắp tới, RSVP, tạo sự kiện, xem lịch nhóm).
        if (_w3 != null)
          ConnectGroupEventsInfoCard(
            key: ValueKey('groupEvents_${info.id}'),
            api: _w3,
            conversationId: info.id,
            groupTitle: info.title,
            canCreate: live && connectMayPin(info.myRole, info.settings),
          ),
        if (rows.isNotEmpty) ...[const SizedBox(height: 14), ChatInfoCard(children: rows)],
        if (widget.control != null) ChatInfoPinnedSection(control: widget.control!, nameOf: _nameOf, canUnpin: live && connectMayPin(info.myRole, info.settings)),
        const SizedBox(height: 14),
        ..._membersAndW3(info, isOwnerCan: isOwnerCan, canMembers: canMembers, staffSide: staffSide),
        if (canLink) ...[const SizedBox(height: 14), _inviteSection(info, link)],
        ..._boardSection(info, caps),
        ?_errorText(),
        const SizedBox(height: 14),
        ChatInfoCard(
          children: [
            connectCustomerHideTile(onHide: _busy ? null : () => _pref((c) async => await _actions.hide(context, c, confirm: true) && _close())),
            ?_removeAvatarTile(info, conv, canAvatar),
          ],
        ),
        const SizedBox(height: 14),
        ChatInfoCard(
          key: const Key('infoDanger'),
          children: [
            ...extras.dangerTiles,
            ...connectCustomerDangerTiles(
              onClear: _busy ? null : () => _pref((c) => _actions.clearHistory(context, c)),
              onDelete: _busy ? null : () => _pref((c) async => await _actions.delete(context, c) && _close()),
            ),
            _leaveTile(MobileIconSlots.connectPortalInfoLeave),
            if (canDissolve) _dissolveTile(MobileIconSlots.connectPortalInfoDissolve),
          ],
        ),
      ],
    );
  }

  /// Đã ẩn / xoá phía mình: đóng màn thông tin, khung chat phía sau đóng theo (như chat nội bộ).
  bool _close() {
    if (mounted) Navigator.pop(context, true);
    return false;
  }

  /// Nhãn vai trò nhỏ dưới tên. Phía nhân viên (mình là nhân viên) đánh dấu thêm "Khách" cho người ngoài công ty.
  String _memberSubtitle(ConnectParticipant m, {required bool staffSide}) {
    final role = _roleLabel(m.role);
    if (!staffSide || m.isStaff) return role;
    return m.role == ConnectRole.member ? 'connect.group.role.customer'.tr() : '$role · ${'connect.group.role.customer'.tr()}';
  }

  /// Một thành viên: ảnh + tên MỘT dòng (cắt "…") + nhãn vai trò nhỏ + một nút "⋯" gom các thao tác (làm/bỏ phó, nhường trưởng nhóm,
  /// mời ra khỏi nhóm). Không có thao tác nào thì không có nút.
  Widget _memberTile(ConnectParticipant m, {required bool isOwnerCan, required bool canMembers, required bool staffSide}) {
    final other = m.id != widget.selfId && m.role != ConnectRole.owner;
    final canRole = isOwnerCan && other;
    final canRemove = canMembers && other;
    return ChatInfoTile(
      key: Key('member_${m.id}'),
      leading: ConnectAvatar(name: m.displayName, size: 36),
      title: m.id == widget.selfId ? '${m.displayName} (${'connect.group.you'.tr()})' : m.displayName,
      titleMaxLines: 1,
      subtitle: _memberSubtitle(m, staffSide: staffSide),
      showChevron: false,
      trailing: canRole || canRemove ? _memberMenu(m, canRole: canRole, canRemove: canRemove) : null,
    );
  }

  Widget _memberMenu(ConnectParticipant m, {required bool canRole, required bool canRemove}) {
    final id = widget.conversationId;
    final deputy = m.role == ConnectRole.deputy;
    PopupMenuItem<VoidCallback> item(String key, IconData icon, String label, VoidCallback run, {bool danger = false, String? slot}) {
      final color = danger ? Colors.redAccent : WebPalette.neutral900;
      return PopupMenuItem<VoidCallback>(
        key: Key(key),
        value: run,
        child: Row(
          children: [
            BrandSlotIcon.lucide(slot, icon, size: 19, color: danger ? Colors.redAccent : WebPalette.neutral700),
            const SizedBox(width: 12),
            Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14.5, color: color))),
          ],
        ),
      );
    }

    return PopupMenuButton<VoidCallback>(
      key: Key('memberMenu_${m.id}'),
      tooltip: 'connect.group.member_actions'.tr(),
      icon: BrandSlotIcon.lucide(MobileIconSlots.connectMemberMenu, LucideIcons.ellipsis, size: 20, color: WebPalette.neutral600),
      constraints: const BoxConstraints(minWidth: 180),
      position: PopupMenuPosition.under,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      color: Colors.white,
      onSelected: (run) => run(),
      itemBuilder: (_) => [
        if (canRole)
          item(
            'role_${m.id}',
            deputy ? LucideIcons.userMinus : LucideIcons.userCog,
            deputy ? 'connect.group.demote'.tr() : 'connect.group.promote'.tr(),
            () => _run(() => widget.repository.setGroupMemberRole(id, m.id, deputy ? ConnectRole.member : ConnectRole.deputy)),
            slot: MobileIconSlots.connectMemberDeputy,
          ),
        if (canRole) item('transfer_${m.id}', LucideIcons.award, 'connect.group.transfer'.tr(), () => _run(() => widget.repository.transferGroupOwner(id, m.id)), slot: MobileIconSlots.connectMemberTransferOwner),
        if (canRemove)
          item('remove_${m.id}', LucideIcons.userX, 'connect.group.remove'.tr(), () => _run(() => widget.repository.removeGroupMember(id, m.id, isStaff: m.isStaff)), danger: true, slot: MobileIconSlots.connectMemberRemove),
      ],
    );
  }

  /// Dòng link mời như "Link tham gia nhóm" của chat nội bộ: biểu tượng, link (chọn được) và nút sao chép.
  Widget _linkTile(String link) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 4, 8),
      child: Row(
        children: [
          BrandSlotIcon.lucide(MobileIconSlots.connectGroupInviteLink, LucideIcons.link2, size: 22, color: WebPalette.neutral700),
          const SizedBox(width: 14),
          Expanded(child: SelectableText(link, key: const Key('groupInviteLink'), maxLines: 2, style: const TextStyle(fontSize: 12.5, color: WebPalette.info500))),
          IconButton(
            key: const Key('copyInviteLink'),
            icon: BrandSlotIcon.lucide(MobileIconSlots.connectActionCopyLink, LucideIcons.copy, size: 19),
            tooltip: 'connect.invite.sheet.copy'.tr(),
            onPressed: () => Clipboard.setData(ClipboardData(text: link)),
          ),
        ],
      ),
    );
  }
}
