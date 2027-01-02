import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../call/domain/call_models.dart' show CallMedia;
import '../../../call/domain/call_source.dart' show partnerCallSourceId;
import '../../../call/presentation/call_service.dart';
import '../../../profile_income/presentation/screens/profile_income_screen.dart';
import '../../data/api/connect_http.dart';
import '../../data/connect_partner_push.dart';
import '../../data/connect_services.dart';
import '../../domain/connect_partner.dart';
import '../../personal/data/personal_space_controller.dart';
import '../../personal/presentation/personal_contacts.dart';
import '../connect_style.dart';
import '../../personal/presentation/personal_profile.dart' show openPersonalProfile;
import '../../personal/presentation/personal_social.dart' show PersonalFeedLook;
import '../../personal/presentation/staff_feed.dart' show StaffFeedAccess;
import 'connect_partner_merge.dart';
import 'connect_partner_thread.dart';

/// Mở "Danh bạ" người quen của NHÂN VIÊN ERP (Tin nhắn › Khách hàng, nút cạnh bộ lọc — docs/connect-chat-nhu-zalo.md mục 4–5): số của mình
/// (số di động trong Hồ sơ cá nhân) + công tắc "Cho người khác tìm tôi bằng số", ô tìm, người đã kết nối, "＋ Thêm" (nhập số / danh bạ máy →
/// Nhắn tin; không thấy → mời). Mọi lời gọi đi cầu nối `partner/ca-nhan/...` bằng phiên ERP; chat mở bằng khung chat cầu nối.
Future<void> openConnectPartnerContacts(BuildContext context, {ConnectPartnerRepository? repository, VoidCallback? onChanged}) =>
    Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => ConnectPartnerContactsScreen(repository: repository, onChanged: onChanged)));

class ConnectPartnerContactsScreen extends StatefulWidget {
  const ConnectPartnerContactsScreen({super.key, this.repository, this.onChanged, this.openProfile});
  final ConnectPartnerRepository? repository;

  /// Danh sách chat tải lại (vừa nhắn người mới).
  final VoidCallback? onChanged;

  /// Mở Hồ sơ cá nhân để thêm số (mặc định: màn Hồ sơ & thu nhập). Thay được khi test.
  final Future<void> Function(BuildContext context)? openProfile;

  @override
  State<ConnectPartnerContactsScreen> createState() => _ConnectPartnerContactsScreenState();
}

class _ConnectPartnerContactsScreenState extends State<ConnectPartnerContactsScreen> {
  late final ConnectPartnerRepository _repo = widget.repository ?? (ConnectServices.instance..ensureReady()).partner;
  late final PersonalSpaceController _c = PersonalSpaceController.bridge(partner: () => _repo);
  ConnectPartnerPersonalProfile? _profile;
  bool _profileFailed = false;
  bool _saving = false;
  String _query = '';

  @override
  void initState() {
    super.initState();
    unawaited(_loadProfile());
    // Lần đầu dùng vùng Cá nhân: máy chủ tự tạo liên kết + tài khoản cá nhân; đăng ký thiết bị để nhận thông báo tin người quen.
    unawaited(ConnectPartnerPush.instance.registerTenant(kConnectPersonalTenant, tenantName: 'Cá nhân'));
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Future<void> _loadProfile() async {
    try {
      final p = await _repo.personalProfile();
      if (!mounted) return;
      setState(() {
        _profile = p;
        _profileFailed = false;
      });
    } catch (_) {
      if (mounted) setState(() => _profileFailed = true);
    }
  }

  Future<void> _setDiscoverable(bool v) async {
    final before = _profile;
    setState(() {
      _saving = true;
      _profile = before?.copyWith(discoverableByPhone: v);
    });
    try {
      final next = await _repo.setPersonalDiscoverable(v);
      if (mounted) setState(() => _profile = next);
    } on ConnectApiException catch (e) {
      if (!mounted) return;
      setState(() => _profile = before);
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(e.message ?? 'Không lưu được')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _openProfile() async {
    final open = widget.openProfile;
    if (open != null) {
      await open(context);
    } else {
      await Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => const ProfileIncomeScreen()));
    }
    if (mounted) await _loadProfile();
  }

  Future<void> _merge() async {
    if (await openConnectPartnerMerge(context, partner: _repo)) {
      widget.onChanged?.call();
      if (mounted) await _loadProfile();
    }
  }

  bool get _feedOn {
    final auth = AuthProvider.instance;
    return auth != null && StaffFeedAccess.cached(auth) == true;
  }

  Future<void> _openChat(String conversationId) async {
    widget.onChanged?.call();
    await openConnectPartnerThreadById(context, kConnectPersonalTenant, conversationId, repository: _repo, onChanged: widget.onChanged);
  }

  Widget _myNumber(ConnectPalette p) {
    final profile = _profile;
    final phone = profile?.phone;
    // Material (không DecoratedBox) để công tắc / nút có hiệu ứng chạm.
    return Padding(
      key: const Key('partnerContactsMe'),
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 2),
      child: Material(
        color: p.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: p.line)),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 8, 6),
          child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(LucideIcons.phone, size: 18, color: p.muted),
              const SizedBox(width: 10),
              Expanded(
                child: profile == null && !_profileFailed
                    ? Text('Số của tôi', style: TextStyle(color: p.muted))
                    : phone == null
                        ? Text('Chưa có số — thêm ở Hồ sơ cá nhân', key: const Key('partnerContactsNoPhone'), style: TextStyle(color: p.ink, fontSize: 14))
                        : Text(phone, key: const Key('partnerContactsPhone'), style: TextStyle(color: p.ink, fontSize: 16, fontWeight: FontWeight.w700)),
              ),
              if (profile != null && phone == null)
                TextButton(key: const Key('partnerContactsAddPhone'), onPressed: _openProfile, child: const Text('Hồ sơ')),
            ],
          ),
          if (profile != null)
            SwitchListTile(
              key: const Key('partnerContactsDiscoverable'),
              contentPadding: const EdgeInsets.only(left: 28, right: 6),
              dense: true,
              value: profile.discoverableByPhone,
              onChanged: _saving ? null : (v) => unawaited(_setDiscoverable(v)),
              activeThumbColor: p.brand,
              title: Text('Cho người khác tìm tôi bằng số', style: TextStyle(color: p.ink, fontSize: 14)),
            ),
          if (profile?.conflict == true)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: const Key('partnerContactsMerge'),
                onPressed: _merge,
                icon: const Icon(LucideIcons.merge, size: 16),
                label: const Text('Gộp tài khoản'),
              ),
            ),
        ],
          ),
        ),
      ),
    );
  }

  /// Gọi thoại / video người quen qua nguồn cuộc gọi cầu nối `connect-partner/ca-nhan/calls`; chưa gọi được thì mở chat.
  Future<void> _call(String conversationId, String name, CallMedia media) async {
    final source = partnerCallSourceId(kConnectPersonalTenant);
    if (CallService.instance.sourceEnabled(source) && CallService.instance.startCallTo(conversationId, media, name, sourceId: source)) return;
    await _openChat(conversationId);
  }

  @override
  Widget build(BuildContext context) {
    final p = ConnectPalette.of(context);
    // Thanh đầu kiểu Zalo: ô "Tìm kiếm" + thêm người.
    return Scaffold(
      backgroundColor: p.card,
      appBar: AppBar(
        key: const Key('partnerContactsBar'),
        backgroundColor: p.card,
        foregroundColor: p.ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleSpacing: 0,
        title: TextField(
          key: const Key('partnerContactsSearch'),
          onChanged: (v) => setState(() => _query = v),
          textInputAction: TextInputAction.search,
          style: TextStyle(color: p.ink, fontSize: 15),
          decoration: p.search('Tìm kiếm'),
        ),
        actions: [
          IconButton(
            key: const Key('contactsAdd'),
            tooltip: 'Thêm bạn',
            onPressed: () => PersonalContactsView.add(context, _c, onOpenChat: (id, _) => _openChat(id)),
            icon: BrandSlotIcon.lucide(MobileIconSlots.connectPortalPersonalAddFriend, LucideIcons.userPlus, size: 21, color: p.ink),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: ConnectMaxWidth(
        maxWidth: 760,
        child: PersonalContactsView(
          controller: _c,
          query: _query,
          header: [_myNumber(p)],
          onOpenChat: (id, _) => _openChat(id),
          onCall: _call,
          // Nhật ký của nhân viên bật (`capabilities.staffFeed`): "Trang cá nhân" mở trang cá nhân của người đó.
          onViewDiary: _feedOn ? (f) => unawaited(openPersonalProfile(context, _c, f.id, name: f.displayName, avatarUrl: f.avatarUrl, look: PersonalFeedLook.staffErp)) : null,
          syncOwner: () => 'erp:${AuthProvider.instance?.tenantId ?? AuthProvider.instance?.tenantSlug ?? ''}:${AuthProvider.instance?.userId ?? ''}',
        ),
      ),
    );
  }
}

/// Nút "Danh bạ" gọn cạnh bộ lọc của tab Khách hàng (mở [ConnectPartnerContactsScreen]).
class ConnectPartnerContactsChip extends StatelessWidget {
  const ConnectPartnerContactsChip({super.key, this.repository, this.onChanged});
  final ConnectPartnerRepository? repository;
  final VoidCallback? onChanged;

  @override
  Widget build(BuildContext context) {
    final p = ConnectPalette.of(context);
    return Padding(
      padding: const EdgeInsets.only(left: 2, right: 5),
      child: ActionChip(
        key: const Key('partnerContactsOpen'),
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 6),
        backgroundColor: p.field,
        side: BorderSide.none,
        shape: const StadiumBorder(),
        visualDensity: VisualDensity.compact,
        labelPadding: const EdgeInsets.symmetric(horizontal: 2),
        materialTapTargetSize: MaterialTapTargetSize.padded,
        avatar: Icon(LucideIcons.bookUser, size: 15, color: p.ink),
        label: Text('Danh bạ', maxLines: 1, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: p.ink)),
        onPressed: () => unawaited(openConnectPartnerContacts(context, repository: repository, onChanged: onChanged)),
      ),
    );
  }
}
