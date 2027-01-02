import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../domain/connect_models.dart';
import '../../domain/connect_repositories.dart';
import '../connect_style.dart';
import 'connect_conversation_menu.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

/// "Quản lý nhóm" của nhóm kênh khách (trưởng/phó nhóm), cùng bố cục với màn "Quản lý nhóm" chat nội bộ: quyền của thành viên, phê duyệt
/// thành viên mới (duyệt / từ chối từng người), link tham gia nhóm (nhân viên); trưởng nhóm thêm "Giải tán nhóm".
/// [onChanged] chạy sau mỗi thay đổi (màn thông tin nhóm tải lại); [onDissolved] khi đã giải tán.
class ConnectGroupManageScreen extends StatefulWidget {
  const ConnectGroupManageScreen({super.key, required this.repository, required this.info, this.onChanged, this.onDissolved});
  final ConnectChatRepository repository;
  final ConnectGroupInfo info;
  final VoidCallback? onChanged;
  final VoidCallback? onDissolved;

  @override
  State<ConnectGroupManageScreen> createState() => _ConnectGroupManageScreenState();
}

class _ConnectGroupManageScreenState extends State<ConnectGroupManageScreen> {
  late ConnectGroupInfo _info = widget.info;
  bool _busy = false;

  String get _id => _info.id;

  void _snack(String text, {bool error = false}) => ScaffoldMessenger.maybeOf(context)
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text), backgroundColor: error ? Colors.redAccent : null, behavior: SnackBarBehavior.floating));

  Future<void> _reload() async {
    try {
      final i = await widget.repository.getGroup(_id);
      if (mounted) setState(() => _info = i);
    } catch (_) {}
  }

  Future<void> _run(Future<void> Function() call, {String? done}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await call();
      await _reload();
      widget.onChanged?.call();
      if (done != null) _snack(done);
    } catch (e) {
      _snack(ConnectConversationActions.errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _setting(String key, bool value) => _run(() async {
    final s = await widget.repository.updateGroupSettings(_id, {key: value});
    if (mounted) setState(() => _info = _info.copyWith(settings: s));
  });

  Future<void> _dissolve() async {
    final c = _info.conversation ?? ConnectConversation(id: _id, kind: ConnectConversationKind.group, title: _info.title, participants: _info.members, myRole: _info.myRole);
    if (!await ConnectConversationActions(widget.repository).dissolve(context, c) || !mounted) return;
    widget.onChanged?.call();
    Navigator.of(context).pop();
    widget.onDissolved?.call();
  }

  // Nền trắng trên Material riêng (không phải DecoratedBox có màu bọc ListTile, Flutter 3.50 báo lỗi): hiệu ứng chạm của dòng vẽ lên được.
  Widget _card(List<Widget> children) => Material(
    color: Colors.white,
    borderRadius: BorderRadius.circular(14),
    clipBehavior: Clip.antiAlias,
    child: Column(
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) const Divider(height: 1, indent: 16, color: WebPalette.neutral100),
          children[i],
        ],
      ],
    ),
  );

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
    child: Text(text, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: WebPalette.neutral500)),
  );

  Widget _switch(String key, String title, bool value, ValueChanged<bool> onChanged) => SwitchListTile.adaptive(
    key: Key(key),
    contentPadding: const EdgeInsets.symmetric(horizontal: 16),
    title: Text(title, style: const TextStyle(fontSize: 14.5, color: WebPalette.neutral900)),
    value: value,
    onChanged: _busy ? null : onChanged,
  );

  @override
  Widget build(BuildContext context) {
    final s = _info.settings;
    final caps = widget.repository.capabilities;
    final invite = _info.invite;
    final link = _info.inviteLink ?? invite?.link;
    return Scaffold(
      backgroundColor: WebPalette.neutral100Xf4f6fa,
      appBar: AppBar(
        backgroundColor: WebPalette.neutral100Xf4f6fa,
        foregroundColor: WebPalette.neutral900,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Text('connect.group.manage'.tr(), style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700, color: WebPalette.neutral900)),
      ),
      body: ListView(
        key: const Key('connectGroupManage'),
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
        children: [
          if (_busy) const LinearProgressIndicator(minHeight: 2),
          _label('connect.group.allow_members'.tr()),
          _card([
            _switch('manageEditInfo', 'connect.group.set_edit_info'.tr(), s.membersEditInfo, (v) => _setting('membersEditInfo', v)),
            _switch('managePin', 'connect.group.set_pin'.tr(), s.membersPin, (v) => _setting('membersPin', v)),
            _switch('managePost', 'connect.group.set_post'.tr(), s.membersPost, (v) => _setting('membersPost', v)),
          ]),
          _label('connect.group.new_members'.tr()),
          _card([
            _switch('manageApproval', 'connect.group.set_approval'.tr(), s.joinApproval, (v) => _setting('joinApproval', v)),
            if (_info.joinRequests.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'connect.group.requests'.tr(args: {'n': _info.joinRequests.length}),
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: WebPalette.neutral700),
                  ),
                ),
              ),
              for (final r in _info.joinRequests)
                ListTile(
                  key: Key('joinRequest-${r.participantId}'),
                  leading: ConnectAvatar(name: r.name, size: 36),
                  title: Text(r.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14)),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextButton(
                        key: Key('joinReject-${r.participantId}'),
                        onPressed: _busy ? null : () => _run(() => widget.repository.decideJoinRequest(_id, r.participantId, approve: false)),
                        child: Text('connect.group.reject'.tr(), style: const TextStyle(color: WebPalette.neutral500)),
                      ),
                      ElevatedButton(
                        key: Key('joinApprove-${r.participantId}'),
                        onPressed: _busy ? null : () => _run(() => widget.repository.decideJoinRequest(_id, r.participantId, approve: true), done: 'connect.group.approved'.tr(args: {'name': r.name})),
                        child: Text('connect.group.approve'.tr()),
                      ),
                    ],
                  ),
                ),
            ],
          ]),
          if (caps.groupInviteLink) ...[
            _label('connect.group.invite'.tr()),
            _card([
              _switch('manageLink', 'connect.group.invite'.tr(), invite != null || link != null, (v) => _run(() async {
                if (v) {
                  await widget.repository.createGroupInviteLink(_id);
                } else {
                  await widget.repository.revokeGroupInviteLink(_id);
                }
              })),
              if (link != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
                  child: Row(
                    children: [
                      Expanded(child: SelectableText(link, key: const Key('manageLinkText'), style: const TextStyle(fontSize: 12.5, color: WebPalette.info500))),
                      IconButton(
                        key: const Key('manageLinkCopy'),
                        icon: BrandSlotIcon.lucide(MobileIconSlots.connectActionCopyLink, LucideIcons.copy, size: 19),
                        tooltip: 'connect.invite.sheet.copy'.tr(),
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: link));
                          _snack('connect.group.link_copied'.tr());
                        },
                      ),
                    ],
                  ),
                )
              else if (invite != null)
                Padding(
                  key: const Key('manageLinkOther'),
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: Text('connect.group.link_other_device'.tr(args: {'hint': invite.hint ?? ''}), style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral500)),
                ),
              if (invite != null || link != null)
                ListTile(
                  key: const Key('manageLinkNew'),
                  dense: true,
                  leading: BrandSlotIcon.lucide(MobileIconSlots.connectGroupInviteLink, LucideIcons.refreshCw, size: 20),
                  title: Text('connect.group.link_new'.tr(), style: const TextStyle(fontSize: 14)),
                  onTap: _busy ? null : () => _run(() => widget.repository.createGroupInviteLink(_id), done: 'connect.group.link_created'.tr()),
                ),
            ]),
          ],
          if (_info.canDissolve && !_info.isDissolved) ...[
            _label('connect.group.role.owner'.tr()),
            _card([
              ListTile(
                key: const Key('manageDissolve'),
                leading: BrandSlotIcon.lucide(MobileIconSlots.connectGroupDissolve, LucideIcons.userX, color: Colors.redAccent),
                title: Text('connect.group.dissolve'.tr(), style: const TextStyle(fontSize: 14.5, color: Colors.redAccent)),
                onTap: _busy ? null : _dissolve,
              ),
            ]),
          ],
        ],
      ),
    );
  }
}
