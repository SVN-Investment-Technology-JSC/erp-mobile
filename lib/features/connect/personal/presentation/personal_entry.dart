import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../domain/connect_links.dart';
import '../../presentation/connect_style.dart';
import '../data/personal_space_controller.dart';
import '../domain/personal_models.dart';
import 'personal_invite_landing.dart';
import 'personal_space.dart';
import 'personal_thread.dart';

/// Màn vỏ của vùng Cá nhân khi chưa có vỏ W1: ô tìm + [PersonalSpace]. Cũng là đích của đẩy `/ca-nhan/chat/<id>`.
class PersonalPortalPage extends StatefulWidget {
  const PersonalPortalPage({super.key, this.controller, this.initialConversationId, this.initialInviteCode});

  /// Dùng controller sẵn (vỏ W1); null thì trang tự tạo và huỷ.
  final PersonalSpaceController? controller;
  final String? initialConversationId;
  final String? initialInviteCode;

  @override
  State<PersonalPortalPage> createState() => _PersonalPortalPageState();
}

class _PersonalPortalPageState extends State<PersonalPortalPage> {
  late final bool _ownsController = widget.controller == null;
  late final PersonalSpaceController _c = widget.controller ?? PersonalSpaceController();
  final _search = TextEditingController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    final code = widget.initialInviteCode;
    if (code != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.of(context).push(MaterialPageRoute(builder: (_) => PersonalInviteLanding(controller: _c, code: code)));
      });
    }
  }

  @override
  void dispose() {
    _search.dispose();
    if (_ownsController) _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = ConnectPalette.of(context);
    return Scaffold(
      backgroundColor: p.bg,
      appBar: AppBar(
        backgroundColor: p.card,
        foregroundColor: p.ink,
        elevation: 0,
        title: Text('Cá nhân', style: TextStyle(color: p.ink)),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: TextField(
              controller: _search,
              decoration: p.search('Tìm nhóm, bạn bè'),
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
          Expanded(child: PersonalSpace(controller: _c, query: _query, initialConversationId: widget.initialConversationId)),
        ],
      ),
    );
  }
}

/// Dữ liệu một liên kết/đẩy thuộc vùng Cá nhân (`tenantCode == 'ca-nhan'`).
class PersonalLink {
  const PersonalLink({this.inviteCode, this.conversationId, this.isGroupInvite = false});
  final String? inviteCode;
  final String? conversationId;
  final bool isGroupInvite;

  bool get isInvite => (inviteCode ?? '').isNotEmpty;

  /// Nhận biết [ConnectLink] của vùng cá nhân. Trả null nếu không phải.
  static PersonalLink? tryFrom(ConnectLink link) {
    if (!PersonalSpaceController.isPersonalTenant(link.tenantCode)) return null;
    return PersonalLink(inviteCode: link.inviteCode, conversationId: link.conversationId, isGroupInvite: link.isGroupLink);
  }
}

/// Mở vùng Cá nhân cho một [PersonalLink] (từ deep link `/ca-nhan/...` hoặc đẩy `tenantCode='ca-nhan'`).
Future<void> openPersonalLink(BuildContext context, PersonalLink link, {PersonalSpaceController? controller}) async {
  final c = controller ?? PersonalSpaceController.instance ?? PersonalSpaceController();
  if (link.isInvite) {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => PersonalInviteLanding(controller: c, code: link.inviteCode!)));
    return;
  }
  if (link.conversationId != null) {
    await openPersonalConversation(context, c, link.conversationId!);
    return;
  }
  await Navigator.of(context).push(MaterialPageRoute(builder: (_) => PersonalPortalPage(controller: controller)));
}

/// TẠM — lối vào vùng Cá nhân để tự kiểm thử khi vỏ W1 chưa gộp. Người gộp XOÁ tile này (vỏ W1 có tab "Cá nhân").
class PersonalTempEntryTile extends StatelessWidget {
  const PersonalTempEntryTile({super.key});

  @override
  Widget build(BuildContext context) {
    final p = ConnectPalette.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(color: p.card, borderRadius: BorderRadius.circular(16), border: Border.all(color: p.line)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: const Key('personalSpaceTempEntry'),
        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PersonalPortalPage())),
        child: Container(
          constraints: const BoxConstraints(minHeight: 60),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            children: [
              Container(width: 40, height: 40, decoration: BoxDecoration(color: p.brandSoft, borderRadius: BorderRadius.circular(12)), child: Icon(LucideIcons.usersRound, color: p.brand)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Cá nhân (TẠM)', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: p.ink)),
                    Text('Lối vào thử vùng $kPersonalTenantName; người gộp xoá khi có tab Cá nhân', style: TextStyle(fontSize: 12.5, color: p.muted)),
                  ],
                ),
              ),
              Icon(LucideIcons.chevronRight, color: p.muted),
            ],
          ),
        ),
      ),
    );
  }
}
