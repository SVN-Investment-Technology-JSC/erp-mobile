import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/utils/vn_phone.dart';
import '../../../../shared/utils/search_match.dart' show foldSearchText;
import '../../../chat/presentation/thread/chat_contact_card.dart';
import '../../../chat/presentation/widgets/components/chat_info_kit.dart' show ChatInfoQuickAction, ChatInfoQuickActions;
import '../../../chat/presentation/widgets/sheets/contact_picker_sheet.dart';
import '../../data/api/connect_http.dart';
import '../../presentation/connect_style.dart';
import '../../presentation/customer/cx_theme.dart' show CxAvatar;
import '../data/personal_space_controller.dart';
import '../domain/personal_models.dart';
import 'personal_sheets.dart';

/// DANH BẠ + NHẮN BẰNG SỐ của vùng Cá nhân (docs/connect-chat-nhu-zalo.md): dùng chung cho KHÁCH (thẻ cá nhân) và NHÂN VIÊN ERP (cầu nối
/// `partner/ca-nhan/...`) — chỉ khác [PersonalSpaceController] (xem [PersonalSpaceController.bridge]).
///
/// Nhắn ai thì nhập số (hoặc chọn từ danh bạ máy) → "Nhắn tin" mở chat 1-1 NGAY; số chưa dùng ERP Connect → mời (Gửi SMS / Chia sẻ / Sao chép).

/// Đường dẫn đầy đủ của link mời (`/ca-nhan/moi/<mã>` → `https://<cổng khách>/ca-nhan/moi/<mã>`).
String personalInviteUrl(String path) => personalFullLink(path);

/// Câu mời gửi đi: `Chào <tên danh bạ>! <shareText>` + link ở dòng sau; không có tên thì bỏ lời chào.
String personalInviteText({required String name, required String shareText, required String url}) {
  final n = name.trim();
  final intro = n.isEmpty ? shareText.trim() : 'Chào $n! ${shareText.trim()}';
  return '$intro\n$url';
}

/// Link mở app Tin nhắn soạn sẵn tới [phone]: iPhone dùng `&body=`, máy khác `?body=`.
Uri personalSmsUri(String phone, String body, {required bool ios}) {
  final to = phone.replaceAll(RegExp(r'[^\d+]'), '');
  return Uri.parse('sms:$to${ios ? '&' : '?'}body=${Uri.encodeComponent(body)}');
}

/// Câu mời khi máy chủ chưa soạn sẵn `shareText`.
const String kPersonalInviteFallback = 'Mời bạn dùng ERP Connect để nhắn tin với mình.';

/// Cửa thay được khi test: mở Tin nhắn, bảng chia sẻ, danh bạ máy, nhận biết iPhone.
class PersonalInviteActions {
  PersonalInviteActions._();

  static Future<bool> Function(Uri uri) launchSms = _launch;
  static Future<void> Function(String text) share = _share;
  static Future<ChatContactCard?> Function(BuildContext context) pickContact = _pick;
  static bool Function() isIos = _ios;

  static Future<bool> _launch(Uri uri) => launchUrl(uri);
  static Future<void> _share(String text) async => SharePlus.instance.share(ShareParams(text: text));
  static Future<ChatContactCard?> _pick(BuildContext context) => showChatContactPicker(context, title: 'Chọn từ danh bạ');
  static bool _ios() {
    try {
      return Platform.isIOS;
    } catch (_) {
      return false;
    }
  }

  @visibleForTesting
  static void reset() {
    launchSms = _launch;
    share = _share;
    pickContact = _pick;
    isIos = _ios;
  }
}

/// Kết quả đóng sheet: mở chat, hay mở "QR của tôi".
class _SheetOutcome {
  const _SheetOutcome.opened(PersonalOpenResult this.result) : qr = false;
  const _SheetOutcome.qr() : result = null, qr = true;
  final PersonalOpenResult? result;
  final bool qr;
}

/// "Nhắn tin mới": ô số điện thoại + "Chọn từ danh bạ" + **Nhắn tin** (`contacts/open`); không thấy → khối mời dùng ERP Connect.
class PersonalNewChatSheet extends StatefulWidget {
  const PersonalNewChatSheet({super.key, required this.controller, this.initialPhone});
  final PersonalSpaceController controller;
  final String? initialPhone;

  /// Mở sheet; mở được chat thì đóng sheet rồi gọi [onOpen] (mã hội thoại, người vừa kết nối). "QR của tôi" mở [FriendInviteLinkSheet].
  static Future<void> show(
    BuildContext context,
    PersonalSpaceController controller, {
    required Future<void> Function(String conversationId, PersonalFriend? friend) onOpen,
    String? initialPhone,
  }) async {
    final out = await showModalBottomSheet<_SheetOutcome>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => PersonalNewChatSheet(controller: controller, initialPhone: initialPhone),
    );
    if (out == null || !context.mounted) return;
    if (out.qr) {
      await FriendInviteLinkSheet.show(context, controller);
      return;
    }
    final r = out.result;
    if (r != null && r.opened) {
      unawaited(controller.loadFriends());
      await onOpen(r.conversationId!, r.friend);
    }
  }

  @override
  State<PersonalNewChatSheet> createState() => _PersonalNewChatSheetState();
}

class _PersonalNewChatSheetState extends State<PersonalNewChatSheet> {
  late final TextEditingController _phone = TextEditingController(text: widget.initialPhone ?? '');
  String? _error;
  bool _busy = false;

  /// Tên trong danh bạ máy của số vừa chọn (bỏ khi sửa số).
  String _contactName = '';
  String? _contactPhone;

  /// Số vừa tra không có tài khoản: hiện khối mời (số dạng `0366820736`).
  String? _invitePhone;
  ConnectFriendInviteLink? _link;
  bool _linkLoading = false;
  String? _linkError;

  PersonalSpaceController get _c => widget.controller;

  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  void _onChanged(String v) {
    final local = localVnPhone(v);
    setState(() {
      _error = null;
      if (_invitePhone != null && local != _invitePhone) _invitePhone = null;
      if (_contactPhone != null && local != _contactPhone) {
        _contactPhone = null;
        _contactName = '';
      }
    });
  }

  Future<void> _pick() async {
    final card = await PersonalInviteActions.pickContact(context);
    if (card == null || !mounted) return;
    final local = localVnPhone(card.phone);
    _phone.text = local ?? card.phone.trim();
    setState(() {
      _error = local == null ? 'Số điện thoại không hợp lệ' : null;
      _invitePhone = null;
      _contactPhone = local;
      _contactName = card.name.trim() == card.phone.trim() ? '' : card.name.trim();
    });
  }

  Future<void> _submit() async {
    final local = localVnPhone(_phone.text);
    if (local == null) {
      setState(() => _error = 'Số điện thoại không hợp lệ');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
      _invitePhone = null;
    });
    try {
      if (!await _c.ensureSession()) {
        if (mounted) setState(() => _error = 'Chưa mở được danh bạ');
        return;
      }
      final r = await _c.api.openContact(local);
      if (!mounted) return;
      switch (r.status) {
        case PersonalOpenStatus.opened:
          Navigator.of(context).pop(_SheetOutcome.opened(r));
        case PersonalOpenStatus.notFound:
          setState(() => _invitePhone = local);
          unawaited(_ensureLink());
        case PersonalOpenStatus.blockedByMe:
          setState(() => _error = r.message ?? 'Bạn đang chặn người này. Bỏ chặn để nhắn.');
        case PersonalOpenStatus.rateLimited:
          setState(() => _error = 'Thử lại sau ít phút');
        case PersonalOpenStatus.invalid:
          setState(() => _error = r.message ?? 'Số điện thoại không hợp lệ');
      }
    } on ConnectApiException catch (e) {
      if (mounted) setState(() => _error = e.network ? 'Không có mạng' : (e.message ?? 'Không mở được chat'));
    } catch (_) {
      if (mounted) setState(() => _error = 'Không mở được chat');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Link mời dùng MỘT lần, hạn 7 ngày — tạo khi khối mời hiện (không tạo trước).
  Future<ConnectFriendInviteLink?> _ensureLink() async {
    if (_link != null) return _link;
    if (_linkLoading) return null;
    setState(() {
      _linkLoading = true;
      _linkError = null;
    });
    try {
      final link = await _c.api.createFriendInviteLink(expiresInHours: 168, maxUses: 1);
      if (mounted) setState(() => _link = link);
      return link;
    } on ConnectApiException catch (e) {
      if (mounted) setState(() => _linkError = e.message ?? 'Không tạo được lời mời');
      return null;
    } finally {
      if (mounted) setState(() => _linkLoading = false);
    }
  }

  String _inviteBody(ConnectFriendInviteLink link) =>
      personalInviteText(name: _contactName, shareText: (link.shareText ?? '').trim().isEmpty ? kPersonalInviteFallback : link.shareText!, url: personalInviteUrl(link.path));

  Future<void> _withLink(Future<void> Function(String body) run) async {
    final link = _link ?? await _ensureLink();
    if (link == null || !mounted) return;
    await run(_inviteBody(link));
  }

  Future<void> _sms() => _withLink((body) async {
    final ok = await PersonalInviteActions.launchSms(personalSmsUri(_invitePhone ?? _phone.text, body, ios: PersonalInviteActions.isIos()));
    if (!ok && mounted) setState(() => _linkError = 'Không mở được Tin nhắn');
  });

  Future<void> _share() => _withLink(PersonalInviteActions.share);

  Future<void> _copy() => _withLink((body) async {
    await Clipboard.setData(ClipboardData(text: body));
    if (mounted) ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(content: Text('Đã sao chép lời mời')));
  });

  @override
  Widget build(BuildContext context) {
    final p = ConnectPalette.of(context);
    final who = _contactName.isNotEmpty ? _contactName : (_invitePhone ?? '');
    return Container(
      decoration: BoxDecoration(
        color: p.bg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
      ),
      padding: EdgeInsets.fromLTRB(16, 10, 16, MediaQuery.of(context).viewInsets.bottom + 16),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            key: const Key('personalNewChat'),
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(color: p.line, borderRadius: BorderRadius.circular(2)),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Nhắn tin mới',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: p.ink),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('newChatPhone'),
                controller: _phone,
                keyboardType: TextInputType.phone,
                autofillHints: const [AutofillHints.telephoneNumber],
                textInputAction: TextInputAction.go,
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9+\s.\-()]'))],
                onChanged: _onChanged,
                onSubmitted: (_) => _busy ? null : _submit(),
                style: TextStyle(fontSize: 16, color: p.ink),
                decoration: p.input(
                  'Số điện thoại',
                  hint: '0366820736',
                  errorText: _error,
                  prefix: Icon(LucideIcons.phone, size: 18, color: p.muted),
                  suffix: IconButton(
                    key: const Key('newChatPickContact'),
                    tooltip: 'Chọn từ danh bạ',
                    onPressed: _busy ? null : _pick,
                    icon: Icon(LucideIcons.bookUser, size: 20, color: p.ink),
                  ),
                ),
              ),
              if (_contactName.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  _contactName,
                  key: const Key('newChatContactName'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: p.muted, fontSize: 13),
                ),
              ],
              const SizedBox(height: 12),
              FilledButton(
                key: const Key('newChatSubmit'),
                style: p.primary(height: 48),
                onPressed: _busy ? null : _submit,
                child: _busy ? SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: p.onBrand)) : const Text('Nhắn tin'),
              ),
              if (_invitePhone != null) ...[const SizedBox(height: 14), _inviteBlock(p, who)],
              const SizedBox(height: 6),
              TextButton.icon(
                key: const Key('newChatMyQr'),
                style: TextButton.styleFrom(foregroundColor: p.ink, minimumSize: const Size.fromHeight(44)),
                onPressed: () => Navigator.of(context).pop(const _SheetOutcome.qr()),
                icon: BrandSlotIcon.lucide(MobileIconSlots.connectPortalPersonalFriendQr, LucideIcons.qrCode, size: 18),
                label: const Text('QR của tôi'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _inviteBlock(ConnectPalette p, String who) => Container(
    key: const Key('newChatInvite'),
    padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
    decoration: BoxDecoration(color: p.field, borderRadius: BorderRadius.circular(14)),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Chưa có $who trên ERP Connect',
          key: const Key('newChatInviteTitle'),
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: p.ink),
        ),
        const SizedBox(height: 12),
        ChatInfoQuickActions(
          children: [
            ChatInfoQuickAction(key: const Key('newChatInviteSms'), icon: LucideIcons.messageSquareText, label: 'Gửi SMS', onTap: () => unawaited(_sms())),
            ChatInfoQuickAction(
              key: const Key('newChatInviteShare'),
              icon: LucideIcons.share2,
              slot: MobileIconSlots.connectPortalPersonalShareLink,
              label: 'Chia sẻ',
              onTap: () => unawaited(_share()),
            ),
            ChatInfoQuickAction(key: const Key('newChatInviteCopy'), icon: LucideIcons.copy, slot: MobileIconSlots.connectActionCopyLink, label: 'Sao chép lời mời', onTap: () => unawaited(_copy())),
          ],
        ),
        if (_linkLoading)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Center(
              child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: p.muted)),
            ),
          ),
        if (_linkError != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              _linkError!,
              key: const Key('newChatInviteError'),
              textAlign: TextAlign.center,
              style: TextStyle(color: p.danger, fontSize: 13),
            ),
          ),
      ],
    ),
  );
}

/// Chữ cái đầu để gom nhóm danh bạ (bỏ dấu; không phải chữ → `#`).
String personalContactLetter(String name) {
  final f = foldSearchText(name.trim());
  if (f.isEmpty) return '#';
  final c = f[0].toUpperCase();
  return RegExp(r'[A-Z]').hasMatch(c) ? c : '#';
}

/// Danh bạ theo chữ cái (bỏ dấu, không phân biệt hoa thường); `#` cuối.
List<PersonalFriend> sortPersonalContacts(Iterable<PersonalFriend> items, {String Function(PersonalFriend f)? nameOf}) {
  String name(PersonalFriend f) => (nameOf?.call(f) ?? f.displayName).trim();
  final list = items.toList();
  list.sort((a, b) {
    final la = personalContactLetter(name(a));
    final lb = personalContactLetter(name(b));
    if (la != lb) {
      if (la == '#') return 1;
      if (lb == '#') return -1;
      return la.compareTo(lb);
    }
    return foldSearchText(name(a)).compareTo(foldSearchText(name(b)));
  });
  return list;
}

/// Ô tìm danh bạ: tên, tên gợi nhớ (bỏ dấu) hoặc số (gõ 0912…, 912…, 84912… đều ra; từ 3 chữ số).
bool personalContactMatches(PersonalFriend f, String query, {String? alias}) {
  final q = query.trim();
  if (q.isEmpty) return true;
  final needle = foldSearchText(q);
  if ([f.displayName, alias ?? ''].any((n) => foldSearchText(n).contains(needle))) return true;
  final digits = q.replaceAll(RegExp(r'\D'), '');
  final phone = (f.phone ?? '').replaceAll(RegExp(r'\D'), '');
  if (digits.length < 3 || phone.isEmpty) return false;
  final local = phone.startsWith('84') ? '0${phone.substring(2)}' : phone;
  final typed = digits.startsWith('84') && digits.length > 3 ? '0${digits.substring(2)}' : digits;
  return local.contains(typed) || local.contains(digits);
}

/// Danh bạ vùng Cá nhân: ô tìm, "＋ Thêm" / "QR của tôi", lời mời cũ (app cũ) có Đồng ý / Từ chối, người đã kết nối theo chữ cái (bấm = mở
/// chat), đã chặn (Bỏ chặn). Không ghi công ty, không mục nhân viên / đồng nghiệp.
class PersonalContactsView extends StatefulWidget {
  const PersonalContactsView({super.key, required this.controller, required this.onOpenChat, this.aliasOf, this.header = const [], this.onAdd});
  final PersonalSpaceController controller;

  /// Mở chat 1-1 với người đó (mã hội thoại đã có hoặc vừa mở qua `friends/:id/chat`).
  final Future<void> Function(String conversationId, PersonalFriend friend) onOpenChat;

  /// Tên gợi nhớ mình đặt (theo hội thoại) — hiện thay tên thật, tìm được.
  final String? Function(PersonalFriend friend)? aliasOf;

  /// Phần trên ô tìm (nhân viên: số của tôi + công tắc cho tìm bằng số).
  final List<Widget> header;

  /// "＋ Thêm" (mặc định: [PersonalNewChatSheet] mở chat bằng [onOpenChat]).
  final VoidCallback? onAdd;

  @override
  State<PersonalContactsView> createState() => _PersonalContactsViewState();
}

class _PersonalContactsViewState extends State<PersonalContactsView> {
  final _search = TextEditingController();
  String _query = '';
  bool _busy = false;

  PersonalSpaceController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    _c.addListener(_onChange);
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_c.loadFriends()));
  }

  void _onChange() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _c.removeListener(_onChange);
    _search.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } on ConnectApiException catch (e) {
      if (mounted) ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(e.message ?? 'Thao tác thất bại')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _open(PersonalFriend f) async {
    var id = f.conversationId;
    if (id == null || id.isEmpty) {
      try {
        id = await _c.api.friendChat(f.id);
      } on ConnectApiException catch (e) {
        if (mounted) ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(e.message ?? 'Không mở được chat')));
        return;
      }
    }
    if (!mounted) return;
    await widget.onOpenChat(id, f);
  }

  void _add() {
    final custom = widget.onAdd;
    if (custom != null) return custom();
    unawaited(
      PersonalNewChatSheet.show(
        context,
        _c,
        onOpen: (id, friend) async {
          if (!mounted) return;
          await widget.onOpenChat(id, friend ?? PersonalFriend(id: '', displayName: '', conversationId: id));
        },
      ),
    );
  }

  Future<void> _menu(PersonalFriend f) async {
    final p = ConnectPalette.of(context);
    final pick = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: p.bg,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              key: const Key('contactMenuChat'),
              leading: Icon(LucideIcons.messageCircle, color: p.ink),
              title: const Text('Nhắn tin'),
              onTap: () => Navigator.pop(ctx, 'chat'),
            ),
            ListTile(
              key: const Key('contactMenuRemove'),
              leading: BrandSlotIcon.lucide(MobileIconSlots.connectPortalPersonalUnfriend, LucideIcons.userMinus, color: p.danger),
              title: Text('Xoá khỏi danh bạ', style: TextStyle(color: p.danger)),
              onTap: () => Navigator.pop(ctx, 'remove'),
            ),
            ListTile(
              key: const Key('contactMenuBlock'),
              leading: BrandSlotIcon.lucide(MobileIconSlots.connectPortalPersonalBlock, LucideIcons.ban, color: p.danger),
              title: Text('Chặn', style: TextStyle(color: p.danger)),
              onTap: () => Navigator.pop(ctx, 'block'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || pick == null) return;
    switch (pick) {
      case 'chat':
        await _open(f);
      case 'remove':
        await _run(() => _c.api.unfriend(f.id).then((_) => _c.loadFriends()));
      case 'block':
        await _run(() => _c.api.block(f.id).then((_) => _c.loadFriends()));
    }
  }

  String _nameOf(PersonalFriend f) {
    final alias = widget.aliasOf?.call(f)?.trim();
    return alias == null || alias.isEmpty ? f.displayName : alias;
  }

  @override
  Widget build(BuildContext context) {
    final p = ConnectPalette.of(context);
    final data = _c.friends;
    final all = data?.friends ?? const <PersonalFriend>[];
    final shown = sortPersonalContacts(all.where((f) => personalContactMatches(f, _query, alias: widget.aliasOf?.call(f))), nameOf: _nameOf);
    final incoming = data?.incoming ?? const <PersonalFriendRequest>[];
    final blocked = data?.blocked ?? const <PersonalFriend>[];
    final rows = <Widget>[
      ...widget.header,
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
        child: TextField(
          key: const Key('contactsSearch'),
          controller: _search,
          onChanged: (v) => setState(() => _query = v),
          textInputAction: TextInputAction.search,
          style: TextStyle(color: p.ink, fontSize: 15),
          decoration: p.search('Tìm tên, số điện thoại'),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 6),
        child: LayoutBuilder(
          builder: (context, box) {
            final add = FilledButton.icon(
              key: const Key('contactsAdd'),
              style: p.primary(height: 44),
              onPressed: _add,
              icon: BrandSlotIcon.lucide(MobileIconSlots.connectPortalPersonalAddFriend, LucideIcons.userPlus, size: 18, color: p.onBrand),
              label: const Text('Thêm', maxLines: 1),
            );
            final qr = OutlinedButton.icon(
              key: const Key('contactsMyQr'),
              style: p.secondary(height: 44),
              onPressed: () => unawaited(FriendInviteLinkSheet.show(context, _c)),
              icon: BrandSlotIcon.lucide(MobileIconSlots.connectPortalPersonalFriendQr, LucideIcons.qrCode, size: 18, color: p.ink),
              label: const Text('QR của tôi', maxLines: 1),
            );
            // Hẹp / chữ to: hai nút xếp dọc (320px, chữ 1.3–1.6x) thay vì cắt chữ.
            final narrow = box.maxWidth / MediaQuery.textScalerOf(context).scale(1) < 280;
            if (narrow) return Column(children: [add, const SizedBox(height: 8), qr]);
            return Row(
              children: [
                Expanded(child: add),
                const SizedBox(width: 8),
                Expanded(child: qr),
              ],
            );
          },
        ),
      ),
      if (incoming.isNotEmpty) ...[_head(p, 'Lời mời (${incoming.length})'), for (final r in incoming) _requestRow(p, r)],
      if (data == null)
        const Padding(
          padding: EdgeInsets.all(28),
          child: Center(child: CircularProgressIndicator()),
        )
      else if (all.isEmpty)
        Padding(
          key: const Key('contactsEmpty'),
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 12),
          child: Text(
            'Chưa có ai trong danh bạ',
            textAlign: TextAlign.center,
            style: TextStyle(color: p.muted),
          ),
        )
      else if (shown.isEmpty)
        Padding(
          key: const Key('contactsNoMatch'),
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 12),
          child: Text(
            'Không tìm thấy',
            textAlign: TextAlign.center,
            style: TextStyle(color: p.muted),
          ),
        )
      else
        ..._grouped(p, shown),
      if (blocked.isNotEmpty && _query.trim().isEmpty) ...[_head(p, 'Đã chặn (${blocked.length})'), for (final b in blocked) _blockedRow(p, b)],
      const SizedBox(height: 24),
    ];
    return RefreshIndicator(
      onRefresh: _c.loadFriends,
      child: ListView(key: const Key('personalContacts'), physics: const AlwaysScrollableScrollPhysics(), keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag, children: rows),
    );
  }

  List<Widget> _grouped(ConnectPalette p, List<PersonalFriend> list) {
    final out = <Widget>[];
    String? letter;
    for (final f in list) {
      final l = personalContactLetter(_nameOf(f));
      if (l != letter) {
        letter = l;
        out.add(
          Padding(
            key: Key('contactsLetter_$l'),
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
            child: Text(
              l,
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: p.muted),
            ),
          ),
        );
      }
      out.add(_contactRow(p, f));
    }
    return out;
  }

  Widget _head(ConnectPalette p, String text) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
    child: Text(
      text,
      style: TextStyle(fontWeight: FontWeight.w700, color: p.ink, fontSize: 14),
    ),
  );

  Widget _contactRow(ConnectPalette p, PersonalFriend f) {
    final name = _nameOf(f);
    final real = f.displayName.trim();
    return Material(
      color: p.card,
      child: InkWell(
        key: Key('contactRow_${f.id}'),
        onTap: _busy ? null : () => unawaited(_open(f)),
        onLongPress: _busy ? null : () => unawaited(_menu(f)),
        child: Container(
          constraints: const BoxConstraints(minHeight: 60),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              CxAvatar(seed: f.id, name: name, imageUrl: f.avatarUrl, size: 44),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontWeight: FontWeight.w600, color: p.ink, fontSize: 15.5),
                    ),
                    if (name != real && real.isNotEmpty)
                      Text(
                        real,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: p.muted, fontSize: 13),
                      ),
                  ],
                ),
              ),
              if (f.unreadCount > 0) ConnectCountBadge(f.unreadCount),
            ],
          ),
        ),
      ),
    );
  }

  // Tên trên, nút dưới (Wrap): 320px / chữ to không tràn.
  Widget _requestRow(ConnectPalette p, PersonalFriendRequest r) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
    child: Row(
      children: [
        CxAvatar(seed: r.id, name: r.displayName, size: 42),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                r.displayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontWeight: FontWeight.w600, color: p.ink),
              ),
              Wrap(
                spacing: 4,
                children: [
                  TextButton(
                    key: Key('acceptRequest_${r.id}'),
                    style: TextButton.styleFrom(foregroundColor: p.ok, minimumSize: const Size(48, 44)),
                    onPressed: _busy ? null : () => unawaited(_run(() => _c.api.acceptRequest(r.id).then((_) => _c.loadFriends()))),
                    child: const Text('Đồng ý'),
                  ),
                  TextButton(
                    key: Key('declineRequest_${r.id}'),
                    style: TextButton.styleFrom(foregroundColor: p.muted, minimumSize: const Size(48, 44)),
                    onPressed: _busy ? null : () => unawaited(_run(() => _c.api.declineRequest(r.id).then((_) => _c.loadFriends()))),
                    child: const Text('Từ chối'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _blockedRow(ConnectPalette p, PersonalFriend b) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
    child: Row(
      children: [
        CxAvatar(seed: b.id, name: b.displayName, size: 40),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            b.displayName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: p.muted),
          ),
        ),
        TextButton(
          key: Key('unblock_${b.id}'),
          style: TextButton.styleFrom(minimumSize: const Size(48, 44)),
          onPressed: _busy ? null : () => unawaited(_run(() => _c.api.unblock(b.id).then((_) => _c.loadFriends()))),
          child: const Text('Bỏ chặn'),
        ),
      ],
    ),
  );
}
