import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../../../core/utils/user_resolver.dart';
import '../../../../../shared/widgets/user_avatar.dart';
import '../../../../auth/presentation/providers/auth_provider.dart';
import '../../../data/models/chat_group_models.dart';
import '../../../data/services/chat_group_service.dart';
import '../../../domain/chat_group_logic.dart';
import '../../providers/chat_provider.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

/// Màn "Quản lý nhóm" (trưởng/phó nhóm): quyền của thành viên, phê duyệt thành viên mới, link tham gia nhóm; trưởng nhóm thêm
/// chuyển quyền trưởng nhóm và giải tán nhóm.
class GroupManageScreen extends StatefulWidget {
  final String conversationId;
  final String myUserId;
  final ChatGroupInfo info;
  final ValueChanged<ChatGroupInfo> onInfoChanged;

  /// Giải tán nhóm xong: màn thông tin đóng và về danh sách.
  final VoidCallback onDissolved;

  /// Nhóm chung toàn công ty: tên/ảnh chỉ người có quyền quản lý cuộc chung hoặc trưởng nhóm đổi, nên không có công tắc cho thành viên.
  final bool companyWide;

  const GroupManageScreen({
    super.key,
    required this.conversationId,
    required this.myUserId,
    required this.info,
    required this.onInfoChanged,
    required this.onDissolved,
    this.companyWide = false,
  });

  @override
  State<GroupManageScreen> createState() => _GroupManageScreenState();
}

class _GroupManageScreenState extends State<GroupManageScreen> {
  final _service = ChatGroupService.instance;
  late ChatGroupInfo _info = widget.info;
  bool _busy = false;

  bool get _isOwner => _info.roleOf(widget.myUserId) == 'owner';

  String _name(String userId) {
    final p = context.read<ChatProvider>().personById(userId);
    if (p != null && p.fullName.isNotEmpty) return p.fullName;
    final r = UserResolver.resolveName(userId, fallback: '');
    return r.isNotEmpty && !UserResolver.isUuid(r) ? r : 'Người dùng';
  }

  void _snack(String text, {bool error = false}) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(text), backgroundColor: error ? Colors.redAccent : null, behavior: SnackBarBehavior.floating));
  }

  Future<void> _apply(Future<GroupResult<ChatGroupInfo>> Function() action, {String? done}) async {
    if (_busy) return;
    setState(() => _busy = true);
    final res = await action();
    if (!mounted) return;
    setState(() => _busy = false);
    if (res.ok && res.data != null) {
      setState(() => _info = res.data!);
      widget.onInfoChanged(res.data!);
      if (done != null) _snack(done);
    } else {
      _snack(res.error ?? 'Không thực hiện được.', error: true);
    }
  }

  Future<void> _setting(String key, bool value) => _apply(() => _service.updateSettings(widget.conversationId, {key: value}));

  String get _link => '${AuthProvider.authBaseUrl}${chatInviteLink(_info.inviteToken ?? '')}';

  Future<void> _transfer() async {
    final candidates = [
      for (final m in _info.members)
        if (m.userId.toLowerCase() != widget.myUserId.toLowerCase()) m,
    ];
    final picked = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Chuyển quyền trưởng nhóm', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        children: [
          SizedBox(
            width: double.maxFinite,
            height: 320,
            child: ListView(
              children: [
                for (final m in candidates)
                  ListTile(
                    key: Key('transferTo-${m.userId}'),
                    leading: UserAvatar(userId: m.userId, name: _name(m.userId), size: 34, fontSize: 12),
                    title: Text(_name(m.userId)),
                    subtitle: chatRoleLabel(m.role) == null ? null : Text(chatRoleLabel(m.role)!),
                    onTap: () => Navigator.pop(ctx, m.userId),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
    if (picked == null || !mounted) return;
    final name = _name(picked);
    final ok = await _confirm('Nhường quyền trưởng nhóm cho $name?', 'Chuyển quyền');
    if (!ok || !mounted) return;
    await _apply(() => _service.transferOwner(widget.conversationId, picked), done: 'Đã nhường quyền trưởng nhóm cho $name');
  }

  Future<void> _dissolve() async {
    if (!await _confirm('Giải tán nhóm?', 'Giải tán') || !mounted) return;
    setState(() => _busy = true);
    final res = await _service.dissolve(widget.conversationId);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!res.ok) return _snack(res.error!, error: true);
    Navigator.of(context).pop();
    widget.onDissolved();
  }

  Future<bool> _confirm(String title, String action) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Hủy')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent, foregroundColor: Colors.white),
            child: Text(action),
          ),
        ],
      ),
    );
    return ok == true;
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
    child: Text(
      text,
      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: WebPalette.neutral500),
    ),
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
    final linkOn = _info.inviteToken != null;
    return Scaffold(
      backgroundColor: WebPalette.neutral100Xf4f6fa,
      appBar: AppBar(
        backgroundColor: WebPalette.neutral100Xf4f6fa,
        foregroundColor: WebPalette.neutral900,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: const Text('Quản lý nhóm', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
        children: [
          if (_busy) const LinearProgressIndicator(minHeight: 2),
          _label('Cho phép thành viên'),
          _card([
            if (!widget.companyWide)
              _switch('manageEditInfo', 'Thay đổi tên và ảnh nhóm', s.membersEditInfo, (v) => _setting('membersEditInfo', v)),
            _switch('managePin', 'Ghim tin nhắn, ghi chú, bình chọn', s.membersPin, (v) => _setting('membersPin', v)),
            _switch('managePost', 'Gửi tin nhắn', s.membersPost, (v) => _setting('membersPost', v)),
          ]),
          _label('Thành viên mới'),
          _card([
            _switch('manageApproval', 'Chế độ phê duyệt thành viên mới', s.joinApproval, (v) => _setting('joinApproval', v)),
            if (_info.joinRequests.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Chờ duyệt (${_info.joinRequests.length})',
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: WebPalette.neutral700),
                  ),
                ),
              ),
              for (final r in _info.joinRequests)
                ListTile(
                  key: Key('joinRequest-${r.userId}'),
                  leading: UserAvatar(userId: r.userId, name: _name(r.userId), size: 36, fontSize: 12),
                  title: Text(_name(r.userId), style: const TextStyle(fontSize: 14)),
                  subtitle: r.requestedBy.toLowerCase() == r.userId.toLowerCase()
                      ? null
                      : Text('Thêm bởi ${_name(r.requestedBy)}', style: const TextStyle(fontSize: 12)),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextButton(
                        onPressed: _busy ? null : () => _apply(() => _service.rejectRequest(widget.conversationId, r.userId)),
                        child: const Text('Từ chối', style: TextStyle(color: WebPalette.neutral500)),
                      ),
                      ElevatedButton(
                        onPressed: _busy
                            ? null
                            : () => _apply(
                                () => _service.approveRequest(widget.conversationId, r.userId),
                                done: 'Đã duyệt ${_name(r.userId)}',
                              ),
                        child: const Text('Duyệt'),
                      ),
                    ],
                  ),
                ),
            ],
          ]),
          _label('Link tham gia nhóm'),
          _card([
            _switch(
              'manageLink',
              'Link tham gia nhóm',
              linkOn,
              (v) => _apply(() => v ? _service.createInvite(widget.conversationId) : _service.revokeInvite(widget.conversationId)),
            ),
            if (linkOn) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: SelectableText(
                        _link,
                        key: const Key('manageLinkText'),
                        style: const TextStyle(fontSize: 12.5, color: WebPalette.info500),
                      ),
                    ),
                    IconButton(
                      key: const Key('manageLinkCopy'),
                      icon: BrandSlotIcon.lucide(MobileIconSlots.chatGroupInviteCopy, LucideIcons.copy, size: 19),
                      tooltip: 'Sao chép link',
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: _link));
                        _snack('Đã sao chép link');
                      },
                    ),
                  ],
                ),
              ),
              ListTile(
                dense: true,
                leading: BrandSlotIcon.lucide(MobileIconSlots.chatGroupInviteRenew, LucideIcons.refreshCw, size: 20),
                title: const Text('Tạo link mới', style: TextStyle(fontSize: 14)),
                onTap: _busy ? null : () => _apply(() => _service.createInvite(widget.conversationId), done: 'Đã tạo link mới'),
              ),
            ],
          ]),
          if (_isOwner) ...[
            _label('Trưởng nhóm'),
            _card([
              ListTile(
                key: const Key('manageTransfer'),
                leading: BrandSlotIcon.lucide(MobileIconSlots.chatGroupTransferOwner, LucideIcons.arrowLeftRight, color: WebPalette.neutral700),
                title: const Text('Chuyển quyền trưởng nhóm', style: TextStyle(fontSize: 14.5)),
                trailing: const Icon(LucideIcons.chevronRight, color: WebPalette.neutral400),
                onTap: _busy ? null : _transfer,
              ),
              // Nhóm chung công ty không giải tán được (máy chủ cũng chặn).
              if (!widget.companyWide)
                ListTile(
                  key: const Key('manageDissolve'),
                  leading: BrandSlotIcon.lucide(MobileIconSlots.chatGroupDissolve, LucideIcons.userX, color: Colors.redAccent),
                  title: const Text('Giải tán nhóm', style: TextStyle(fontSize: 14.5, color: Colors.redAccent)),
                  onTap: _busy ? null : _dissolve,
                ),
            ]),
          ],
        ],
      ),
    );
  }
}
