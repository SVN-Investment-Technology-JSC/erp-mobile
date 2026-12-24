import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

import '../../../../core/config/app_environment.dart';
import '../../data/api/connect_http.dart';
import '../../presentation/connect_style.dart';
import '../data/personal_space_controller.dart';
import '../domain/personal_models.dart';

String _fullLink(String path) {
  final base = AppEnvironment.connectBaseUrl;
  return path.startsWith('http') ? path : '$base${path.startsWith('/') ? '' : '/'}$path';
}

/// Màn 20: Mời bạn bè qua QR / link kết bạn. Hiện QR, link, sao chép, chia sẻ (Zalo/Messenger/SMS), hạn & số lượt, truy vết người mời.
class FriendInviteLinkSheet extends StatefulWidget {
  const FriendInviteLinkSheet({super.key, required this.controller});
  final PersonalSpaceController controller;

  static Future<void> show(BuildContext context, PersonalSpaceController controller) => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: Colors.transparent,
        builder: (_) => FriendInviteLinkSheet(controller: controller),
      );

  @override
  State<FriendInviteLinkSheet> createState() => _FriendInviteLinkSheetState();
}

class _FriendInviteLinkSheetState extends State<FriendInviteLinkSheet> {
  ConnectFriendInviteLink? _link;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _create();
  }

  Future<void> _create() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (!await widget.controller.ensureSession()) {
        if (mounted) setState(() => _error = 'Chưa mở được vùng Cá nhân.');
        return;
      }
      final link = await widget.controller.api.createFriendInviteLink(expiresInHours: 7 * 24, maxUses: 50);
      if (mounted) setState(() => _link = link);
    } on ConnectApiException catch (e) {
      if (mounted) setState(() => _error = e.message ?? 'Không tạo được link kết bạn.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = ConnectPalette.of(context);
    final link = _link;
    final url = link == null ? '' : _fullLink(link.path);
    return Container(
      decoration: BoxDecoration(color: p.bg, borderRadius: const BorderRadius.vertical(top: Radius.circular(18))),
      padding: EdgeInsets.fromLTRB(20, 10, 20, MediaQuery.of(context).viewInsets.bottom + 20),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(width: 40, height: 4, decoration: BoxDecoration(color: p.line, borderRadius: BorderRadius.circular(2))),
            const SizedBox(height: 14),
            Text('Mời bạn bè', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: p.ink)),
            const SizedBox(height: 16),
            if (_loading) const Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator())
            else if (_error != null) Text(_error!, key: const Key('friendInviteError'), style: TextStyle(color: p.danger))
            else if (link != null) ...[
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
                child: QrImageView(key: const Key('friendInviteQr'), data: url, size: 180, backgroundColor: Colors.white),
              ),
              const SizedBox(height: 10),
              SelectableText(url, textAlign: TextAlign.center, style: TextStyle(color: p.muted, fontSize: 13)),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  key: const Key('friendInviteCopy'),
                  style: p.primary(),
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: url));
                    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Đã sao chép link')));
                  },
                  icon: BrandSlotIcon.lucide(MobileIconSlots.connectActionCopyLink, LucideIcons.link),
                  label: const Text('Sao chép link'),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  key: const Key('friendInviteShare'),
                  style: p.secondary(),
                  onPressed: () => SharePlus.instance.share(ShareParams(text: url, subject: 'Kết bạn trên ERP Connect')),
                  icon: BrandSlotIcon.lucide(MobileIconSlots.connectPortalPersonalShareLink, LucideIcons.share2),
                  label: const Text('Chia sẻ Zalo / Messenger / SMS'),
                ),
              ),
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: p.card, borderRadius: BorderRadius.circular(12), border: Border.all(color: p.line)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [Icon(LucideIcons.search, size: 15, color: p.ink), const SizedBox(width: 6), Text('Truy vết người mời', style: TextStyle(fontWeight: FontWeight.w700, color: p.ink))]),
                    const SizedBox(height: 6),
                    Text(
                      'Mã này do ${link.inviterName ?? 'bạn'} tạo. Ai vào bằng mã này đều ghi nhận "Mời bởi ${link.inviterName ?? 'bạn'}".',
                      style: TextStyle(fontSize: 12.5, color: p.muted, height: 1.4),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Hết hạn: 7 ngày · Số lượt: ${link.maxUses ?? 50}',
                      style: TextStyle(fontSize: 12.5, color: p.muted),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Màn 20: Thêm bạn bè — chọn "Số điện thoại" hoặc "QR / link".
class AddFriendSheet extends StatefulWidget {
  const AddFriendSheet({super.key, required this.controller, this.onChanged});
  final PersonalSpaceController controller;
  final VoidCallback? onChanged;

  static Future<void> show(BuildContext context, PersonalSpaceController controller, {VoidCallback? onChanged}) => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: Colors.transparent,
        builder: (_) => AddFriendSheet(controller: controller, onChanged: onChanged),
      );

  @override
  State<AddFriendSheet> createState() => _AddFriendSheetState();
}

class _AddFriendSheetState extends State<AddFriendSheet> {
  final _phone = TextEditingController();
  final _message = TextEditingController();
  String? _result;
  bool _sending = false;

  @override
  void dispose() {
    _phone.dispose();
    _message.dispose();
    super.dispose();
  }

  Future<void> _sendByPhone() async {
    final phone = _phone.text.trim();
    if (phone.isEmpty) return;
    setState(() {
      _sending = true;
      _result = null;
    });
    try {
      if (!await widget.controller.ensureSession()) return;
      final res = await widget.controller.api.addFriendByPhone(phone, message: _message.text.trim());
      final text = switch (res.status) {
        AddFriendStatus.sent => 'Đã gửi lời mời kết bạn.',
        AddFriendStatus.accepted => 'Hai bạn đã là bạn bè.',
        AddFriendStatus.alreadyFriends => 'Các bạn đã là bạn bè.',
        AddFriendStatus.notFound => 'Không tìm thấy người dùng với số này.',
        AddFriendStatus.blockedByMe => 'Bạn đang chặn người này.',
      };
      widget.onChanged?.call();
      if (mounted) setState(() => _result = text);
    } on ConnectApiException catch (e) {
      if (mounted) setState(() => _result = e.message ?? 'Không gửi được lời mời.');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = ConnectPalette.of(context);
    return DefaultTabController(
      length: 2,
      child: Container(
        decoration: BoxDecoration(color: p.bg, borderRadius: const BorderRadius.vertical(top: Radius.circular(18))),
        padding: EdgeInsets.fromLTRB(20, 10, 20, MediaQuery.of(context).viewInsets.bottom + 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(width: 40, height: 4, decoration: BoxDecoration(color: p.line, borderRadius: BorderRadius.circular(2))),
            const SizedBox(height: 10),
            Text('Thêm bạn bè', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: p.ink)),
            const SizedBox(height: 10),
            TabBar(
              labelColor: p.brand,
              unselectedLabelColor: p.muted,
              indicatorColor: p.brand,
              tabs: const [Tab(text: '📞 Số điện thoại'), Tab(text: '🔳 QR / link')],
            ),
            SizedBox(
              height: 300,
              child: TabBarView(
                children: [
                  // Số điện thoại
                  SingleChildScrollView(
                    padding: const EdgeInsets.only(top: 16),
                    child: Column(
                      children: [
                        TextField(key: const Key('addFriendPhone'), controller: _phone, keyboardType: TextInputType.phone, decoration: p.input('Số điện thoại')),
                        const SizedBox(height: 10),
                        TextField(controller: _message, decoration: p.input('Lời nhắn (tuỳ chọn)')),
                        const SizedBox(height: 14),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            key: const Key('addFriendSend'),
                            style: p.primary(),
                            onPressed: _sending ? null : _sendByPhone,
                            child: Text(_sending ? 'Đang gửi…' : 'Gửi lời mời'),
                          ),
                        ),
                        if (_result != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_result!, key: const Key('addFriendResult'), style: TextStyle(color: p.ink))),
                      ],
                    ),
                  ),
                  // QR / link
                  Padding(
                    padding: const EdgeInsets.only(top: 24),
                    child: Column(
                      children: [
                        Text('Tạo QR / link kết bạn để chia sẻ.', style: TextStyle(color: p.muted)),
                        const SizedBox(height: 16),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            key: const Key('addFriendOpenLink'),
                            style: p.primary(),
                            onPressed: () {
                              Navigator.of(context).pop();
                              FriendInviteLinkSheet.show(context, widget.controller);
                            },
                            icon: BrandSlotIcon.lucide(MobileIconSlots.connectPortalPersonalFriendQr, LucideIcons.qrCode),
                            label: const Text('QR / link kết bạn'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Màn 20/24: Tạo nhóm cá nhân — chọn bạn bè để thêm thẳng; người khác vào bằng link nhóm (W3).
class CreatePersonalGroupSheet extends StatefulWidget {
  const CreatePersonalGroupSheet({super.key, required this.controller, required this.friends, this.onCreated});
  final PersonalSpaceController controller;
  final List<PersonalFriend> friends;

  /// Gọi với mã hội thoại nhóm mới.
  final void Function(String conversationId)? onCreated;

  static Future<void> show(BuildContext context, PersonalSpaceController controller, List<PersonalFriend> friends, {void Function(String)? onCreated}) =>
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: Colors.transparent,
        builder: (_) => CreatePersonalGroupSheet(controller: controller, friends: friends, onCreated: onCreated),
      );

  @override
  State<CreatePersonalGroupSheet> createState() => _CreatePersonalGroupSheetState();
}

class _CreatePersonalGroupSheetState extends State<CreatePersonalGroupSheet> {
  final _title = TextEditingController();
  final _selected = <String>{};
  bool _joinApproval = true;
  bool _creating = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final title = _title.text.trim();
    if (title.isEmpty) {
      setState(() => _error = 'Nhập tên nhóm.');
      return;
    }
    setState(() {
      _creating = true;
      _error = null;
    });
    try {
      if (!await widget.controller.ensureSession()) return;
      final id = await widget.controller.api.createGroup(title: title, friendIds: _selected.toList(), joinApproval: _joinApproval);
      if (!mounted) return;
      Navigator.of(context).pop();
      widget.onCreated?.call(id);
    } on ConnectApiException catch (e) {
      if (mounted) setState(() => _error = e.message ?? 'Không tạo được nhóm.');
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = ConnectPalette.of(context);
    return Container(
      decoration: BoxDecoration(color: p.bg, borderRadius: const BorderRadius.vertical(top: Radius.circular(18))),
      padding: EdgeInsets.fromLTRB(20, 10, 20, MediaQuery.of(context).viewInsets.bottom + 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: p.line, borderRadius: BorderRadius.circular(2)))),
          const SizedBox(height: 14),
          Text('Tạo nhóm', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: p.ink)),
          const SizedBox(height: 12),
          TextField(key: const Key('groupTitle'), controller: _title, decoration: p.input('Tên nhóm')),
          const SizedBox(height: 12),
          Text('Thêm bạn bè', style: TextStyle(fontWeight: FontWeight.w700, color: p.ink)),
          const SizedBox(height: 6),
          if (widget.friends.isEmpty)
            Text('Chưa có bạn bè. Dùng link nhóm để mời người khác.', style: TextStyle(color: p.muted))
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 220),
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final f in widget.friends)
                    CheckboxListTile(
                      value: _selected.contains(f.id),
                      onChanged: (v) => setState(() => v == true ? _selected.add(f.id) : _selected.remove(f.id)),
                      title: Text(f.displayName, style: TextStyle(color: p.ink)),
                      activeColor: p.brand,
                      controlAffinity: ListTileControlAffinity.leading,
                      contentPadding: EdgeInsets.zero,
                    ),
                ],
              ),
            ),
          SwitchListTile(
            value: _joinApproval,
            onChanged: (v) => setState(() => _joinApproval = v),
            title: Text('Admin duyệt trước khi vào', style: TextStyle(color: p.ink, fontSize: 14)),
            activeThumbColor: p.brand,
            contentPadding: EdgeInsets.zero,
          ),
          if (_error != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(_error!, style: TextStyle(color: p.danger))),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              key: const Key('groupCreate'),
              style: p.primary(),
              onPressed: _creating ? null : _create,
              child: Text(_creating ? 'Đang tạo…' : 'Tạo nhóm'),
            ),
          ),
        ],
      ),
    );
  }
}
