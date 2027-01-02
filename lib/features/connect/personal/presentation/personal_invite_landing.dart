import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

import '../../data/api/connect_http.dart';
import '../../presentation/connect_style.dart';
import '../data/personal_space_controller.dart';
import '../domain/personal_models.dart';
import 'personal_thread.dart';

/// Màn 21: người được mời xem lời mời cá nhân (`/ca-nhan/moi|nhom/<mã>`). Xem trước (công khai) → "Xin tham gia" / "Kết bạn".
///
/// Khác doanh nghiệp: đã có tài khoản dùng chung nên app nhận lời mời bằng thẻ tài khoản (không OTP). Chưa đăng nhập thì báo cần đăng nhập.
class PersonalInviteLanding extends StatefulWidget {
  const PersonalInviteLanding({super.key, required this.controller, required this.code});
  final PersonalSpaceController controller;
  final String code;

  @override
  State<PersonalInviteLanding> createState() => _PersonalInviteLandingState();
}

class _PersonalInviteLandingState extends State<PersonalInviteLanding> {
  ConnectPersonalInvitePreview? _preview;
  String? _error;
  bool _loading = true;
  bool _accepting = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final preview = await widget.controller.previewInvite(widget.code);
      if (!mounted) return;
      if (preview == null) {
        setState(() => _error = 'Lời mời không còn hiệu lực.');
      } else {
        setState(() => _preview = preview);
      }
    } on ConnectApiException catch (e) {
      if (mounted) setState(() => _error = e.message ?? 'Không mở được lời mời.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _accept() async {
    final preview = _preview;
    if (preview == null) return;
    if (widget.controller.accountToken == null) {
      setState(() => _error = 'Cần đăng nhập tài khoản để nhận lời mời.');
      return;
    }
    setState(() {
      _accepting = true;
      _error = null;
    });
    try {
      final res = await widget.controller.acceptInvite(widget.code);
      if (!mounted) return;
      if (res.kind == PersonalInviteKind.group && res.conversationId != null && !res.pending) {
        Navigator.of(context).pop();
        await openPersonalConversation(context, widget.controller, res.conversationId!, fallbackTitle: preview.title);
      } else {
        final msg = res.pending ? 'Đã gửi yêu cầu tham gia, chờ quản trị viên duyệt.' : 'Hai bạn đã là bạn bè.';
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
        Navigator.of(context).pop();
      }
    } on ConnectApiException catch (e) {
      if (mounted) setState(() => _error = e.message ?? 'Không nhận được lời mời.');
    } finally {
      if (mounted) setState(() => _accepting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = ConnectPalette.of(context);
    final preview = _preview;
    final isGroup = preview?.kind == PersonalInviteKind.group;
    return Scaffold(
      backgroundColor: p.bg,
      appBar: AppBar(
        title: Text(isGroup ? 'Lời mời tham gia nhóm' : 'Lời mời kết bạn', style: TextStyle(color: p.ink)),
        backgroundColor: p.card,
        foregroundColor: p.ink,
        elevation: 0,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(
              child: ConnectMaxWidth(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    children: [
                      if (preview != null) ...[
                        ConnectAvatar(name: preview.title ?? '?', size: 84, group: isGroup),
                        const SizedBox(height: 14),
                        Text(preview.title ?? '', textAlign: TextAlign.center, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: p.ink)),
                        if (isGroup && preview.memberCount != null)
                          Padding(padding: const EdgeInsets.only(top: 4), child: Text('${preview.memberCount} thành viên', style: TextStyle(color: p.muted))),
                        const SizedBox(height: 16),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(color: p.card, borderRadius: BorderRadius.circular(12), border: Border.all(color: p.line)),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Được mời bởi ${preview.inviterName ?? 'người dùng'}', style: TextStyle(fontWeight: FontWeight.w700, color: p.ink)),
                              const SizedBox(height: 2),
                              Text('mã ${preview.code}', style: TextStyle(color: p.muted, fontSize: 12.5)),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Khi tham gia, mọi người trong nhóm sẽ thấy tên, ảnh của bạn. Bạn không chia sẻ dữ liệu công việc.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: p.muted, fontSize: 12.5, height: 1.4),
                        ),
                      ],
                      if (_error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_error!, key: const Key('inviteError'), style: TextStyle(color: p.danger))),
                      const Spacer(),
                      if (preview != null)
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            key: const Key('inviteAccept'),
                            style: p.primary(),
                            onPressed: _accepting ? null : _accept,
                            icon: BrandSlotIcon.lucide(isGroup ? MobileIconSlots.connectPortalPersonalJoinGroup : MobileIconSlots.connectPortalPersonalBefriend, isGroup ? LucideIcons.userPlus : LucideIcons.handshake),
                            label: Text(_accepting ? 'Đang xử lý…' : (isGroup ? 'Xin tham gia' : 'Kết bạn')),
                          ),
                        ),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton(style: p.secondary(), onPressed: () => Navigator.of(context).maybePop(), child: const Text('Từ chối')),
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}
