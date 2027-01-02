import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

import '../../../chat/presentation/widgets/components/chat_info_kit.dart' show ChatInfoQuickAction;
import '../../../social/data/models/social_models.dart';
import '../../../social/presentation/widgets/components/social_user_avatar.dart';
import '../../data/api/connect_http.dart';
import '../../presentation/connect_style.dart';
import '../../presentation/partner/connect_partner_thread.dart' show openConnectPartnerThreadById;
import '../../presentation/settings/customer_profile_page.dart' show changeCustomerAvatar;
import '../data/personal_space_controller.dart';
import '../domain/personal_models.dart';
import 'personal_photo_sheet.dart';
import 'personal_social.dart';
import 'personal_thread.dart' show openPersonalConversation;

/// Nút tròn "Trang cá nhân" ở màn thông tin chat 1-1 cá nhân.
Widget personalProfileQuickAction(VoidCallback onTap) => ChatInfoQuickAction(
  key: const Key('quickProfile'),
  slot: MobileIconSlots.connectPortalProfileOpen,
  icon: LucideIcons.circleUser,
  label: 'Trang cá nhân',
  onTap: onTap,
);

/// Ảnh bìa đã chọn: nội dung, tên tệp, kiểu (JPG / PNG / WebP).
typedef PersonalCoverFile = ({Uint8List bytes, String name, String type});

/// Mở TRANG CÁ NHÂN của [accountId] (`me` = của mình) như Nhật ký Zalo (docs/connect-mang-xa-hoi.md mục 14): ảnh bìa, ảnh đại diện, tên, giới thiệu,
/// nút theo quan hệ, rồi bài của người đó. [name] / [avatarUrl] vẽ ngay khi chờ máy chủ.
Future<void> openPersonalProfile(
  BuildContext context,
  PersonalSpaceController controller,
  String accountId, {
  String? name,
  String? avatarUrl,
  PersonalFeedLook look = PersonalFeedLook.customer,
}) => Navigator.of(context).push<void>(
  look.route((_) => PersonalProfileScreen(controller: controller, accountId: accountId, name: name, avatarUrl: avatarUrl, look: look)),
);

class PersonalProfileScreen extends StatefulWidget {
  const PersonalProfileScreen({super.key, required this.controller, required this.accountId, this.name, this.avatarUrl, this.look = PersonalFeedLook.customer});

  final PersonalSpaceController controller;

  /// Mã tài khoản vùng Cá nhân của chủ trang; `me` = trang của mình.
  final String accountId;
  final String? name;
  final String? avatarUrl;
  final PersonalFeedLook look;

  /// Chọn ảnh bìa (chụp / thư viện). Test gán bản giả.
  static Future<PersonalCoverFile?> Function(BuildContext context, {required bool camera}) pickCover = _defaultPickCover;

  static Future<PersonalCoverFile?> _defaultPickCover(BuildContext context, {required bool camera}) async {
    final x = await ImagePicker().pickImage(source: camera ? ImageSource.camera : ImageSource.gallery, maxWidth: 2048, maxHeight: 2048, imageQuality: 86);
    if (x == null) return null;
    final bytes = await x.readAsBytes();
    final type = personalImageType(bytes);
    if (type == null) return (bytes: bytes, name: x.name, type: '');
    return (bytes: bytes, name: x.name.isEmpty ? 'anh-bia.${type.split('/').last}' : x.name, type: type);
  }

  @override
  State<PersonalProfileScreen> createState() => _PersonalProfileScreenState();
}

/// Kiểu ảnh theo nội dung tệp (JPG / PNG / WebP như máy chủ nhận); null = không nhận.
String? personalImageType(List<int> b) {
  if (b.length >= 3 && b[0] == 0xFF && b[1] == 0xD8 && b[2] == 0xFF) return 'image/jpeg';
  if (b.length >= 8 && b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E && b[3] == 0x47) return 'image/png';
  if (b.length >= 12 && b[0] == 0x52 && b[1] == 0x49 && b[2] == 0x46 && b[3] == 0x46 && b[8] == 0x57 && b[9] == 0x45 && b[10] == 0x42 && b[11] == 0x50) return 'image/webp';
  return null;
}

class _PersonalProfileScreenState extends State<PersonalProfileScreen> {
  PersonalProfile? _profile;
  bool _loading = true;
  bool _gone = false;
  bool _busy = false;

  /// Đổi mỗi lần ảnh bìa / ảnh đại diện mới tự thành bài: dựng lại danh sách bài.
  int _feedGen = 0;

  PersonalSpaceController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final p = await _c.api.profile(widget.accountId);
      if (!mounted) return;
      setState(() {
        _profile = p;
        _loading = false;
        _gone = false;
      });
    } on ConnectApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        // Người đã chặn mình / tài khoản không còn.
        _gone = e.status == 404;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _snack(String text) => ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(text), behavior: SnackBarBehavior.floating));

  Future<void> _run(Future<void> Function() work) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await work();
    } on ConnectApiException catch (e) {
      _snack((e.message ?? '').trim().isNotEmpty ? e.message!.trim() : 'Không thực hiện được');
    } catch (_) {
      _snack('Không thực hiện được');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _setRelation(PersonalProfileRelation r, {String? requestId}) {
    final p = _profile;
    if (p == null) return;
    setState(() => _profile = p.copyWith(relation: r, friendRequestId: requestId, clearFriendRequest: requestId == null));
    unawaited(_c.loadFriends());
  }

  Future<void> _addFriend() => _run(() async {
    final r = await _c.api.requestFriend(_profile!.id);
    _setRelation(r.status == AddFriendStatus.sent ? PersonalProfileRelation.outgoing : PersonalProfileRelation.friend, requestId: r.requestId);
    if (r.status != AddFriendStatus.sent) await _load();
  });

  Future<void> _cancelRequest(String id) => _run(() async {
    await _c.api.cancelRequest(id);
    _setRelation(PersonalProfileRelation.none);
  });

  Future<void> _accept(String id) => _run(() async {
    await _c.api.acceptRequest(id);
    _setRelation(PersonalProfileRelation.friend);
    await _load();
  });

  Future<void> _decline(String id) => _run(() async {
    await _c.api.declineRequest(id);
    _setRelation(PersonalProfileRelation.none);
  });

  /// Nhắn tin: chat 1-1 đã có, không thì mở / tạo qua `friends/:id/chat`.
  Future<void> _message() async {
    final p = _profile;
    if (p == null || _busy) return;
    var id = p.conversationId;
    if (id == null || id.isEmpty) {
      setState(() => _busy = true);
      try {
        id = await _c.api.friendChat(p.id);
      } on ConnectApiException catch (e) {
        _snack((e.message ?? '').trim().isNotEmpty ? e.message!.trim() : 'Không mở được chat');
      } catch (_) {
        _snack('Không mở được chat');
      } finally {
        if (mounted) setState(() => _busy = false);
      }
      if (id == null || !mounted) return;
    }
    if (_c.isBridge) {
      await openConnectPartnerThreadById(context, kPersonalTenantCode, id);
    } else {
      await openPersonalConversation(context, _c, id, fallbackTitle: p.displayName);
    }
  }

  Future<void> _editBio() async {
    final p = _profile;
    if (p == null) return;
    final text = await showDialog<String>(context: context, builder: (_) => _BioDialog(initial: p.bio ?? ''));
    if (text == null || !mounted) return;
    await _run(() async {
      final next = await _c.api.updateBio(text);
      if (mounted) setState(() => _profile = next);
    });
  }

  Future<void> _changeCover() async {
    final p = _profile;
    if (p == null || _busy) return;
    final pick = await showPersonalPhotoSheet(context, canRemove: p.coverUrl != null, removeLabel: 'Xoá ảnh bìa', removeSlot: MobileIconSlots.connectPortalProfileRemoveCover, offerPostToFeed: _c.isBridge || _c.socialEnabled);
    if (pick == null || !mounted) return;
    if (pick.action == PersonalPhotoAction.remove) {
      await _run(() async {
        final next = await _c.api.removeCover();
        if (mounted) setState(() => _profile = next);
      });
      return;
    }
    final file = await PersonalProfileScreen.pickCover(context, camera: pick.action == PersonalPhotoAction.camera);
    if (file == null || !mounted) return;
    if (file.type.isEmpty || file.bytes.length > kPersonalCoverMaxBytes) {
      _snack(file.type.isEmpty ? 'Chỉ nhận ảnh JPG, PNG, WebP' : 'Ảnh tối đa 8 MB');
      return;
    }
    await _run(() async {
      final next = await _c.api.setCover(file.bytes, fileName: file.name, contentType: file.type, postToFeed: pick.postToFeed);
      if (!mounted) return;
      setState(() {
        _profile = next;
        if (pick.postToFeed) _feedGen++;
      });
    });
  }

  /// Ảnh đại diện (khách; nhân viên lấy ảnh hồ sơ ERP nên không đổi ở đây).
  Future<void> _changeAvatar() async {
    final p = _profile;
    if (p == null || _busy || _c.isBridge) return;
    final r = await changeCustomerAvatar(context, hasAvatar: (p.avatarUrl ?? '').isNotEmpty, offerPostToFeed: _c.socialEnabled, onBusy: (v) {
      if (mounted) setState(() => _busy = v);
    });
    if (r == null || !mounted) return;
    if (r.error != null) {
      _snack(r.error!);
      return;
    }
    await _load();
    if (mounted) setState(() => _feedGen++);
  }

  @override
  Widget build(BuildContext context) {
    final look = widget.look;
    final p = _profile;
    final pal = ConnectPalette.of(context);
    final Widget body;
    if (p == null) {
      body = _loading
          ? ListView(children: [_header(pal, null), const SizedBox(height: 40), Center(child: CircularProgressIndicator(color: look.spinner))])
          : ListView(
              key: const Key('profileError'),
              children: [
                _header(pal, null),
                const SizedBox(height: 32),
                Center(child: Text(_gone ? 'Không xem được trang này' : 'Không tải được trang cá nhân', style: TextStyle(fontSize: 15, color: look.textSub))),
                if (!_gone) ...[
                  const SizedBox(height: 12),
                  Center(child: TextButton(key: const Key('profileRetry'), onPressed: () => unawaited(_load()), child: const Text('Thử lại'))),
                ],
              ],
            );
    } else {
      body = PersonalSocialFeed(
        key: ValueKey('profileFeed_${p.id}_$_feedGen'),
        controller: _c,
        authorId: p.id,
        authorName: p.displayName,
        look: look,
        own: p.isSelf,
        header: _header(pal, p),
        onRefresh: _load,
      );
    }
    return look.personalScope(
      _c,
      Scaffold(
        key: const Key('personalProfile'),
        backgroundColor: look.background,
        extendBodyBehindAppBar: true,
        body: Stack(
          children: [
            Positioned.fill(child: body),
            Positioned(top: 0, left: 0, child: SafeArea(child: _roundButton(const Key('profileBack'), MobileIconSlots.connectPortalBack, LucideIcons.arrowLeft, () => Navigator.of(context).maybePop()))),
          ],
        ),
      ),
      currentAuthorId: p?.id ?? (widget.accountId == 'me' ? null : widget.accountId),
    );
  }

  /// Nút tròn nền tối mờ trên ảnh bìa (quay lại, đổi ảnh bìa).
  Widget _roundButton(Key key, String slot, IconData icon, VoidCallback? onTap, {double size = 40}) => Padding(
    padding: const EdgeInsets.all(6),
    child: Material(
      color: const Color(0x66000000),
      shape: const CircleBorder(),
      child: InkWell(
        key: key,
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: size, height: size, child: Center(child: BrandSlotIcon.lucide(slot, icon, size: size * 0.5, color: Colors.white))),
      ),
    ),
  );

  Widget _header(ConnectPalette pal, PersonalProfile? p) {
    final look = widget.look;
    final mq = MediaQuery.of(context);
    final width = mq.size.width;
    final coverH = (width * 0.52).clamp(170.0, 260.0) + mq.padding.top;
    const avatarR = 44.0;
    final self = p?.isSelf ?? false;
    final name = (p?.displayName ?? widget.name ?? '').trim();
    final cover = p?.coverSrc;
    final coverUrl = cover == null ? null : _absolute(cover);
    final avatar = SocialUserAvatar(user: SocialUserRef(id: p?.id ?? widget.accountId, name: name, avatarUrl: p?.avatarUrl ?? widget.avatarUrl), radius: avatarR);
    final defaultCover = DecoratedBox(
      key: const Key('profileCoverDefault'),
      decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [pal.brand, Color.lerp(pal.brand, Colors.white, 0.55)!])),
    );
    return ColoredBox(
      key: const Key('profileHeader'),
      color: look.surface,
      child: Column(
        children: [
          SizedBox(
            height: coverH + avatarR + 4,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  height: coverH,
                  child: coverUrl == null
                      ? defaultCover
                      : Image.network(
                          coverUrl,
                          key: const Key('profileCover'),
                          fit: BoxFit.cover,
                          cacheWidth: (width * mq.devicePixelRatio).round(),
                          errorBuilder: (_, _, _) => defaultCover,
                        ),
                ),
                if (self)
                  Positioned(
                    right: 6,
                    top: coverH - 52,
                    child: _roundButton(const Key('profileCoverChange'), MobileIconSlots.connectPortalProfileCover, LucideIcons.camera, _busy ? null : () => unawaited(_changeCover()), size: 36),
                  ),
                Positioned(
                  left: 0,
                  right: 0,
                  top: coverH - avatarR,
                  child: Center(
                    child: GestureDetector(
                      key: const Key('profileAvatar'),
                      onTap: self && !_c.isBridge ? () => unawaited(_changeAvatar()) : null,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Container(padding: const EdgeInsets.all(3), decoration: BoxDecoration(color: look.surface, shape: BoxShape.circle), child: avatar),
                          if (self && !_c.isBridge)
                            Positioned(
                              right: 2,
                              bottom: 2,
                              child: Container(
                                width: 28,
                                height: 28,
                                decoration: BoxDecoration(color: pal.field, shape: BoxShape.circle, border: Border.all(color: look.surface, width: 2)),
                                child: Center(child: BrandSlotIcon.lucide(MobileIconSlots.connectPortalSettingsAvatarCamera, LucideIcons.camera, size: 14, color: pal.ink)),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              name,
              key: const Key('profileName'),
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: pal.ink),
            ),
          ),
          if ((p?.bio ?? '').isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
              child: Text(p!.bio!, key: const Key('profileBio'), textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: look.textSub, height: 1.35)),
            ),
          if (p != null) Padding(padding: const EdgeInsets.fromLTRB(12, 14, 12, 16), child: _actions(pal, p)),
          if (p == null) const SizedBox(height: 16),
        ],
      ),
    );
  }

  Widget _actions(ConnectPalette pal, PersonalProfile p) {
    final req = p.friendRequestId;
    final buttons = <Widget>[
      if (p.isSelf)
        _button(pal, 'profileEditBio', MobileIconSlots.connectPortalProfileEdit, LucideIcons.pencil, (p.bio ?? '').isEmpty ? 'Thêm giới thiệu' : 'Sửa giới thiệu', onTap: () => unawaited(_editBio()))
      else ...[
        _button(pal, 'profileMessage', MobileIconSlots.connectPortalProfileMessage, LucideIcons.messageCircle, 'Nhắn tin', primary: p.relation == PersonalProfileRelation.friend, onTap: () => unawaited(_message())),
        if (p.relation == PersonalProfileRelation.none)
          _button(pal, 'profileAddFriend', MobileIconSlots.connectPortalFriendAdd, LucideIcons.userPlus, 'Kết bạn', primary: true, onTap: () => unawaited(_addFriend())),
        if (p.relation == PersonalProfileRelation.outgoing && req != null)
          _button(pal, 'profileCancelRequest', MobileIconSlots.connectPortalFriendPending, LucideIcons.userCheck, 'Huỷ lời mời', onTap: () => unawaited(_cancelRequest(req))),
        if (p.relation == PersonalProfileRelation.incoming && req != null) ...[
          _button(pal, 'profileDecline', MobileIconSlots.connectPortalFriendDecline, LucideIcons.x, 'Từ chối', onTap: () => unawaited(_decline(req))),
          _button(pal, 'profileAccept', MobileIconSlots.connectPortalFriendAccept, LucideIcons.check, 'Đồng ý', primary: true, onTap: () => unawaited(_accept(req))),
        ],
      ],
    ];
    return Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: buttons);
  }

  /// Nút gọn (cao 38): chính = màu chủ đạo, phụ = nền xám nhạt.
  Widget _button(ConnectPalette pal, String key, String slot, IconData icon, String label, {bool primary = false, required VoidCallback onTap}) => FilledButton(
    key: Key(key),
    onPressed: _busy ? null : onTap,
    style: FilledButton.styleFrom(
      backgroundColor: primary ? pal.brand : pal.field,
      foregroundColor: primary ? pal.onBrand : pal.ink,
      disabledBackgroundColor: (primary ? pal.brand : pal.field).withValues(alpha: 0.5),
      minimumSize: const Size(0, 38),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(19)),
      textStyle: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, fontFamily: pal.family),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        BrandSlotIcon.lucide(slot, icon, size: 16),
        const SizedBox(width: 6),
        Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis)),
      ],
    ),
  );

  /// Ảnh của Connect có thể là đường tương đối: ghép với gốc API (như ảnh đại diện của Nhật ký).
  String _absolute(String url) {
    if (url.startsWith('http://') || url.startsWith('https://')) return url;
    final base = _c.social.origin ?? '';
    return '$base${url.startsWith('/') ? url : '/$url'}';
  }
}

/// Sửa giới thiệu (≤ 100 ký tự). Trả chữ mới ('' = xoá), null = bỏ.
class _BioDialog extends StatefulWidget {
  const _BioDialog({required this.initial});
  final String initial;

  @override
  State<_BioDialog> createState() => _BioDialogState();
}

class _BioDialogState extends State<_BioDialog> {
  late final TextEditingController _text = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Giới thiệu'),
    content: TextField(
      key: const Key('profileBioField'),
      controller: _text,
      autofocus: true,
      maxLength: kPersonalBioMax,
      maxLines: 3,
      minLines: 1,
      textCapitalization: TextCapitalization.sentences,
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Huỷ')),
      TextButton(key: const Key('profileBioSave'), onPressed: () => Navigator.pop(context, _text.text), child: const Text('Lưu')),
    ],
  );
}
