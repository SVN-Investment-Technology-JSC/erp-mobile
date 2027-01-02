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
import '../../../call/domain/call_models.dart' show CallMedia;
import '../data/personal_contact_sync.dart';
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
                  prefix: BrandSlotIcon.lucide(MobileIconSlots.connectPortalNewchatPhone, LucideIcons.smartphone, size: 18, color: p.muted),
                  suffix: IconButton(
                    key: const Key('newChatPickContact'),
                    tooltip: 'Chọn từ danh bạ',
                    onPressed: _busy ? null : _pick,
                    icon: BrandSlotIcon.lucide(MobileIconSlots.connectPortalContactsDevice, LucideIcons.bookUser, size: 20, color: p.ink),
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
            ChatInfoQuickAction(key: const Key('newChatInviteSms'), icon: LucideIcons.messageSquareText, slot: MobileIconSlots.connectPortalInviteSms, label: 'Gửi SMS', onTap: () => unawaited(_sms())),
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

/// "Mời" một số trong danh bạ máy chưa dùng ERP Connect: link mời dùng MỘT lần (hạn 7 ngày) gửi bằng SMS / Chia sẻ / Sao chép.
class PersonalInviteSheet extends StatefulWidget {
  const PersonalInviteSheet({super.key, required this.controller, required this.phone, this.name = ''});
  final PersonalSpaceController controller;
  final String phone;
  final String name;

  static Future<void> show(BuildContext context, PersonalSpaceController controller, {required String phone, String name = ''}) => showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => PersonalInviteSheet(controller: controller, phone: phone, name: name),
  );

  @override
  State<PersonalInviteSheet> createState() => _PersonalInviteSheetState();
}

class _PersonalInviteSheetState extends State<PersonalInviteSheet> {
  ConnectFriendInviteLink? _link;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _ensure();
  }

  Future<ConnectFriendInviteLink?> _ensure() async {
    if (_link != null) return _link;
    if (_loading) return null;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (!await widget.controller.ensureSession()) throw const ConnectApiException(code: 'no-session', message: 'Chưa mở được danh bạ');
      final link = await widget.controller.api.createFriendInviteLink(expiresInHours: 168, maxUses: 1);
      if (mounted) setState(() => _link = link);
      return link;
    } on ConnectApiException catch (e) {
      if (mounted) setState(() => _error = e.message ?? 'Không tạo được lời mời');
      return null;
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _body(ConnectFriendInviteLink link) => personalInviteText(
    name: widget.name == widget.phone ? '' : widget.name,
    shareText: (link.shareText ?? '').trim().isEmpty ? kPersonalInviteFallback : link.shareText!,
    url: personalInviteUrl(link.path),
  );

  Future<void> _with(Future<void> Function(String body) run) async {
    final link = _link ?? await _ensure();
    if (link == null || !mounted) return;
    await run(_body(link));
  }

  @override
  Widget build(BuildContext context) {
    final p = ConnectPalette.of(context);
    final who = widget.name.trim().isEmpty ? vnPhoneLabel(widget.phone) : widget.name.trim();
    return Container(
      decoration: BoxDecoration(color: p.bg, borderRadius: const BorderRadius.vertical(top: Radius.circular(18))),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
      child: SafeArea(
        top: false,
        child: Column(
          key: const Key('personalInvite'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: p.line, borderRadius: BorderRadius.circular(2)))),
            const SizedBox(height: 12),
            Text('Mời $who', maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: p.ink)),
            const SizedBox(height: 14),
            ChatInfoQuickActions(
              children: [
                ChatInfoQuickAction(
                  key: const Key('inviteSms'),
                  icon: LucideIcons.messageSquareText,
                  slot: MobileIconSlots.connectPortalInviteSms,
                  label: 'Gửi SMS',
                  onTap: () => unawaited(_with((body) async {
                    final ok = await PersonalInviteActions.launchSms(personalSmsUri(widget.phone, body, ios: PersonalInviteActions.isIos()));
                    if (!ok && mounted) setState(() => _error = 'Không mở được Tin nhắn');
                  })),
                ),
                ChatInfoQuickAction(
                  key: const Key('inviteShare'),
                  icon: LucideIcons.share2,
                  slot: MobileIconSlots.connectPortalPersonalShareLink,
                  label: 'Chia sẻ',
                  onTap: () => unawaited(_with(PersonalInviteActions.share)),
                ),
                ChatInfoQuickAction(
                  key: const Key('inviteCopy'),
                  icon: LucideIcons.copy,
                  slot: MobileIconSlots.connectActionCopyLink,
                  label: 'Sao chép lời mời',
                  onTap: () {
                    final messenger = ScaffoldMessenger.maybeOf(context);
                    unawaited(_with((body) async {
                      await Clipboard.setData(ClipboardData(text: body));
                      messenger?.showSnackBar(const SnackBar(content: Text('Đã sao chép lời mời')));
                    }));
                  },
                ),
              ],
            ),
            if (_loading)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Center(child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: p.muted))),
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(_error!, key: const Key('inviteError'), textAlign: TextAlign.center, style: TextStyle(color: p.danger, fontSize: 13)),
              ),
          ],
        ),
      ),
    );
  }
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

/// Một dòng Danh bạ: người quen đã kết nối ([friend]) hoặc người trong danh bạ máy đang dùng ERP Connect ([match]).
class _ContactEntry {
  _ContactEntry.friend(PersonalFriend this.friend, {required this.name}) : match = null;
  _ContactEntry.match(PersonalContactMatch this.match) : friend = null, name = match.displayName;
  final PersonalFriend? friend;
  final PersonalContactMatch? match;
  final String name;

  String get id => friend?.id ?? 'm:${match!.phone}';
  String? get avatarUrl => friend?.avatarUrl ?? match?.avatarUrl;

  /// Dòng phụ: tên thật (khi có tên gợi nhớ) / tên trong danh bạ máy (khi khác tên trên ERP Connect).
  String? get secondary {
    final f = friend;
    if (f != null) return f.displayName.trim() != name.trim() && f.displayName.trim().isNotEmpty ? f.displayName.trim() : null;
    final book = (match!.bookName ?? '').trim();
    return book.isNotEmpty && book.toLowerCase() != name.trim().toLowerCase() ? book : null;
  }
}

/// Phần hiện của [PersonalContactsView]: [all] = người quen + người trong danh bạ máy đang dùng ERP Connect (phía nhân viên, bản cũ); [friends] =
/// "Bạn bè" (người đã kết nối, lời mời, đã chặn); [phoneBook] = "Danh bạ máy" (mọi số trong máy: đang dùng ERP Connect → Nhắn tin, chưa → Mời).
enum PersonalContactsMode { all, friends, phoneBook }

/// Danh bạ vùng Cá nhân kiểu Zalo: người đã kết nối + người trong danh bạ máy đang dùng ERP Connect (đồng bộ danh bạ), theo chữ cái; mỗi dòng ảnh
/// tròn + tên, bên phải nút gọi thoại / video (khi gọi được). Bấm là mở chat. Lời mời cũ (app cũ) Đồng ý / Từ chối, Đã chặn (Bỏ chặn).
/// Chưa cho phép đọc danh bạ máy: dòng "Cho phép truy cập danh bạ". Không ghi công ty, không mục nhân viên / đồng nghiệp.
class PersonalContactsView extends StatefulWidget {
  const PersonalContactsView({
    super.key,
    required this.controller,
    required this.onOpenChat,
    this.aliasOf,
    this.header = const [],
    this.query,
    this.onCall,
    this.syncContacts = true,
    this.syncOwner,
    this.mode = PersonalContactsMode.all,
    this.onAlias,
    this.onViewDiary,
  });
  final PersonalSpaceController controller;

  /// "Trang cá nhân" ở menu của một người bạn (Nhật ký bật); null = ẩn mục đó.
  final void Function(PersonalFriend friend)? onViewDiary;

  /// Phần hiện (mặc định bản gộp cũ).
  final PersonalContactsMode mode;

  /// "Đặt tên gợi nhớ" ở menu của một người (Bạn bè); null = ẩn mục đó.
  final Future<void> Function(PersonalFriend friend)? onAlias;

  /// Mở chat 1-1 (mã hội thoại đã có / vừa mở qua `friends/:id/chat` hoặc `contacts/open`).
  final Future<void> Function(String conversationId, PersonalFriend? friend) onOpenChat;

  /// Tên gợi nhớ mình đặt (theo hội thoại) — hiện thay tên thật, tìm được.
  final String? Function(PersonalFriend friend)? aliasOf;

  /// Phần trên danh sách (nhân viên: số của tôi + công tắc cho tìm bằng số).
  final List<Widget> header;

  /// Chuỗi tìm ở thanh đầu (kiểu Zalo); null = ô tìm nằm trong danh sách.
  final String? query;

  /// Gọi thoại / video người đó (null = ẩn nút gọi).
  final Future<void> Function(String conversationId, String name, CallMedia media)? onCall;

  /// Đồng bộ danh bạ máy (`personal/contacts/match`).
  final bool syncContacts;

  /// Khoá chủ cho kết quả đồng bộ lưu trên máy (mặc định: mã tài khoản cá nhân).
  final String? Function()? syncOwner;

  /// "Thêm" (nút người + ở thanh đầu): nhập số / chọn danh bạ → Nhắn tin; không thấy → mời.
  static Future<void> add(BuildContext context, PersonalSpaceController controller, {required Future<void> Function(String conversationId, PersonalFriend? friend) onOpenChat}) =>
      PersonalNewChatSheet.show(context, controller, onOpen: onOpenChat);

  @override
  State<PersonalContactsView> createState() => _PersonalContactsViewState();
}

class _PersonalContactsViewState extends State<PersonalContactsView> {
  final _search = TextEditingController();
  String _query = '';
  bool _busy = false;
  PersonalContactSync? _sync;

  PersonalSpaceController get _c => widget.controller;
  String get _q => widget.query ?? _query;

  @override
  void initState() {
    super.initState();
    _c.addListener(_onChange);
    if (widget.syncContacts && widget.mode != PersonalContactsMode.friends) {
      _sync = PersonalContactSync(
        api: () => _c.api,
        ensure: _c.ensureSession,
        owner: widget.syncOwner ?? () => _c.session?.accountId,
        keepBook: widget.mode == PersonalContactsMode.phoneBook,
      )..addListener(_onChange);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _c.loadFriends();
      await _sync?.load();
    });
  }

  void _onChange() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _c.removeListener(_onChange);
    _sync?.removeListener(_onChange);
    _sync?.dispose();
    _search.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    await _c.loadFriends();
    await _sync?.sync(force: true);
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

  /// Mã hội thoại 1-1 của một dòng: người quen → có sẵn / `friends/:id/chat`; người trong danh bạ máy → `contacts/open` (kết nối luôn).
  Future<({String id, PersonalFriend? friend})?> _conversationOf(_ContactEntry e) async {
    try {
      final f = e.friend;
      if (f != null) {
        final id = (f.conversationId ?? '').isNotEmpty ? f.conversationId! : await _c.api.friendChat(f.id);
        return (id: id, friend: f);
      }
      if (!await _c.ensureSession()) return null;
      final r = await _c.api.openContact(e.match!.phone);
      if (r.opened) {
        unawaited(_c.loadFriends());
        return (id: r.conversationId!, friend: r.friend);
      }
      if (mounted) {
        final text = r.status == PersonalOpenStatus.blockedByMe ? (r.message ?? 'Bạn đang chặn người này. Bỏ chặn để nhắn.') : (r.message ?? 'Không mở được chat');
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(text)));
      }
    } on ConnectApiException catch (err) {
      if (mounted) ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(err.message ?? 'Không mở được chat')));
    }
    return null;
  }

  Future<void> _open(_ContactEntry e) async {
    final target = await _conversationOf(e);
    if (target == null || !mounted) return;
    await widget.onOpenChat(target.id, target.friend);
  }

  Future<void> _call(_ContactEntry e, CallMedia media) async {
    final call = widget.onCall;
    if (call == null) return;
    final target = await _conversationOf(e);
    if (target == null || !mounted) return;
    await call(target.id, e.name, media);
  }

  /// Hỏi lại trước khi xoá kết nối / chặn (mục "Bạn bè").
  Future<bool> _confirm(String title, String action, Key key) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Huỷ')),
          TextButton(key: key, onPressed: () => Navigator.pop(ctx, true), child: Text(action)),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _menu(PersonalFriend f) async {
    final p = ConnectPalette.of(context);
    final friendsMode = widget.mode == PersonalContactsMode.friends;
    final pick = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: p.bg,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(key: const Key('contactMenuChat'), leading: BrandSlotIcon.lucide(MobileIconSlots.connectPortalContactsMessage, LucideIcons.messageCircle, color: p.ink), title: const Text('Nhắn tin'), onTap: () => Navigator.pop(ctx, 'chat')),
            if (widget.onViewDiary != null)
              ListTile(key: const Key('contactMenuDiary'), leading: BrandSlotIcon.lucide(MobileIconSlots.connectPortalContactsDiary, LucideIcons.clock3, color: p.ink), title: const Text('Trang cá nhân'), onTap: () => Navigator.pop(ctx, 'diary')),
            if (widget.onAlias != null)
              ListTile(key: const Key('contactMenuAlias'), leading: BrandSlotIcon.lucide(MobileIconSlots.connectPortalRename, LucideIcons.idCard, color: p.ink), title: const Text('Đặt tên gợi nhớ'), onTap: () => Navigator.pop(ctx, 'alias')),
            ListTile(
              key: const Key('contactMenuRemove'),
              leading: BrandSlotIcon.lucide(MobileIconSlots.connectPortalContactsUnfriend, LucideIcons.userMinus, color: p.danger),
              title: Text(friendsMode ? 'Xoá kết nối' : 'Xoá khỏi danh bạ', style: TextStyle(color: p.danger)),
              onTap: () => Navigator.pop(ctx, 'remove'),
            ),
            ListTile(
              key: const Key('contactMenuBlock'),
              leading: BrandSlotIcon.lucide(MobileIconSlots.connectPortalBlock, LucideIcons.ban, color: p.danger),
              title: Text('Chặn', style: TextStyle(color: p.danger)),
              onTap: () => Navigator.pop(ctx, 'block'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || pick == null) return;
    final name = _nameOf(f);
    switch (pick) {
      case 'chat':
        await _open(_ContactEntry.friend(f, name: name));
      case 'diary':
        widget.onViewDiary?.call(f);
      case 'alias':
        await widget.onAlias?.call(f);
      case 'remove':
        if (friendsMode && !await _confirm('Xoá kết nối với $name?', 'Xoá', const Key('confirmUnfriend'))) return;
        await _run(() => _c.api.unfriend(f.id).then((_) => _c.loadFriends()));
      case 'block':
        if (friendsMode && !await _confirm('Chặn $name?', 'Chặn', const Key('confirmBlock'))) return;
        await _run(() => _c.api.block(f.id).then((_) => _c.loadFriends()));
    }
  }

  String _nameOf(PersonalFriend f) {
    final alias = widget.aliasOf?.call(f)?.trim();
    return alias == null || alias.isEmpty ? f.displayName : alias;
  }

  List<_ContactEntry> _entries() {
    final friends = _c.friends?.friends ?? const <PersonalFriend>[];
    final q = _q.trim();
    final out = <_ContactEntry>[
      for (final f in friends)
        if (personalContactMatches(f, q, alias: widget.aliasOf?.call(f))) _ContactEntry.friend(f, name: _nameOf(f)),
      if (widget.mode == PersonalContactsMode.all)
        for (final m in personalNewMatches(friends, _sync?.matches ?? const []))
          if (personalContactMatches(PersonalFriend(id: m.phone, displayName: m.displayName, phone: m.phone), q, alias: m.bookName)) _ContactEntry.match(m),
    ];
    out.sort((a, b) {
      final la = personalContactLetter(a.name);
      final lb = personalContactLetter(b.name);
      if (la != lb) {
        if (la == '#') return 1;
        if (lb == '#') return -1;
        return la.compareTo(lb);
      }
      return foldSearchText(a.name).compareTo(foldSearchText(b.name));
    });
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final p = ConnectPalette.of(context);
    if (widget.mode == PersonalContactsMode.phoneBook) return _phoneBook(p);
    final data = _c.friends;
    final shown = _entries();
    final incoming = data?.incoming ?? const <PersonalFriendRequest>[];
    final blocked = data?.blocked ?? const <PersonalFriend>[];
    final sync = _sync;
    final total = (data?.friends.length ?? 0) + (sync == null ? 0 : personalNewMatches(data?.friends ?? const [], sync.matches).length);
    // Dựng LƯỜI từng dòng (danh bạ vài trăm người chỉ dựng phần đang thấy): mỗi phần tử là hàm dựng một dòng.
    final rows = <Widget Function()>[
      for (final h in widget.header) () => h,
      if (widget.query == null)
        () => Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
          child: TextField(
            key: const Key('contactsSearch'),
            controller: _search,
            onChanged: (v) => setState(() => _query = v),
            textInputAction: TextInputAction.search,
            style: TextStyle(color: p.ink, fontSize: 15),
            decoration: p.search('Tìm kiếm'),
          ),
        ),
      if (sync != null && sync.access != null && sync.access != PersonalBookAccess.granted) () => _allowRow(p, sync),
      if (sync != null && sync.syncing) () => LinearProgressIndicator(key: const Key('contactsSyncing'), minHeight: 2, color: p.brand, backgroundColor: p.field),
      if (sync?.error != null) () => Padding(padding: const EdgeInsets.fromLTRB(16, 6, 16, 0), child: Text(sync!.error!, key: const Key('contactsSyncError'), style: TextStyle(color: p.muted, fontSize: 13))),
      if (incoming.isNotEmpty) ...[
        () => _head(p, 'Lời mời (${incoming.length})'),
        for (final r in incoming) () => _requestRow(p, r),
      ],
      if (data == null)
        () => const Padding(padding: EdgeInsets.all(28), child: Center(child: CircularProgressIndicator()))
      else if (total == 0)
        () => Padding(key: const Key('contactsEmpty'), padding: const EdgeInsets.fromLTRB(24, 28, 24, 12), child: Text('Chưa có ai trong danh bạ', textAlign: TextAlign.center, style: TextStyle(color: p.muted)))
      else if (shown.isEmpty)
        () => Padding(key: const Key('contactsNoMatch'), padding: const EdgeInsets.fromLTRB(24, 28, 24, 12), child: Text('Không tìm thấy', textAlign: TextAlign.center, style: TextStyle(color: p.muted)))
      else
        ..._grouped(p, shown),
      if (blocked.isNotEmpty && _q.trim().isEmpty) ...[
        () => _head(p, 'Đã chặn (${blocked.length})'),
        for (final b in blocked) () => _blockedRow(p, b),
      ],
      () => const SizedBox(height: 24),
    ];
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView.builder(
        key: const Key('personalContacts'),
        physics: const AlwaysScrollableScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        itemCount: rows.length,
        itemBuilder: (_, i) => rows[i](),
      ),
    );
  }

  /// "Cho phép truy cập danh bạ" (như Zalo): tìm người trong danh bạ máy đang dùng ERP Connect.
  Widget _allowRow(ConnectPalette p, PersonalContactSync sync) => Material(
        color: p.card,
        child: InkWell(
          key: const Key('contactsAllow'),
          onTap: () => unawaited(sync.allow()),
          child: Container(
            constraints: const BoxConstraints(minHeight: 56),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(color: p.brandSoft, shape: BoxShape.circle),
                  alignment: Alignment.center,
                  child: BrandSlotIcon.lucide(MobileIconSlots.connectPortalContactsDevice, LucideIcons.bookUser, size: 21, color: p.ink),
                ),
                const SizedBox(width: 12),
                Expanded(child: Text('Cho phép truy cập danh bạ', style: TextStyle(fontWeight: FontWeight.w600, color: p.ink, fontSize: 15))),
                BrandSlotIcon.lucide(MobileIconSlots.connectPortalCommonChevron, LucideIcons.chevronRight, size: 18, color: p.muted),
              ],
            ),
          ),
        ),
      );

  /// Dòng chữ cái + dòng người, dựng lười (xem `build`).
  List<Widget Function()> _grouped(ConnectPalette p, List<_ContactEntry> list) {
    final out = <Widget Function()>[];
    String? letter;
    for (final e in list) {
      final l = personalContactLetter(e.name);
      if (l != letter) {
        letter = l;
        out.add(() => Padding(key: Key('contactsLetter_$l'), padding: const EdgeInsets.fromLTRB(16, 8, 16, 2), child: Text(l, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: p.muted))));
      }
      out.add(() => _contactRow(p, e));
    }
    return out;
  }

  Widget _head(ConnectPalette p, String text) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
        child: Text(text, style: TextStyle(fontWeight: FontWeight.w700, color: p.ink, fontSize: 14)),
      );

  Widget _contactRow(ConnectPalette p, _ContactEntry e) {
    final secondary = e.secondary;
    final f = e.friend;
    // "Bạn bè": Nhắn tin / Gọi / Video / ⋯ — nút hẹp hơn để tên đủ chỗ ở 320px.
    final btn = widget.mode == PersonalContactsMode.friends ? 38.0 : 44.0;
    return Material(
      color: p.card,
      child: InkWell(
        key: Key('contactRow_${e.id}'),
        onTap: _busy ? null : () => unawaited(_open(e)),
        onLongPress: _busy || f == null ? null : () => unawaited(_menu(f)),
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.fromLTRB(16, 6, 4, 6),
          child: Row(
            children: [
              CxAvatar(seed: f?.id ?? e.match!.phone, name: e.name, imageUrl: e.avatarUrl, size: 44),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(e.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w600, color: p.ink, fontSize: 15.5)),
                    if (secondary != null) Text(secondary, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.muted, fontSize: 13)),
                  ],
                ),
              ),
              if ((f?.unreadCount ?? 0) > 0) Padding(padding: const EdgeInsets.only(right: 4), child: ConnectCountBadge(f!.unreadCount)),
              if (widget.mode == PersonalContactsMode.friends)
                IconButton(
                  key: Key('contactChat_${e.id}'),
                  tooltip: 'Nhắn tin',
                  constraints: BoxConstraints(minWidth: btn, minHeight: 44),
                  padding: EdgeInsets.zero,
                  onPressed: _busy ? null : () => unawaited(_open(e)),
                  icon: BrandSlotIcon.lucide(MobileIconSlots.connectPortalContactsMessage, LucideIcons.messageCircle, size: 21, color: p.muted),
                ),
              if (widget.onCall != null) ...[
                IconButton(
                  key: Key('contactCall_${e.id}'),
                  tooltip: 'Gọi thoại',
                  constraints: BoxConstraints(minWidth: btn, minHeight: 44),
                  padding: btn < 44 ? EdgeInsets.zero : null,
                  onPressed: _busy ? null : () => unawaited(_call(e, CallMedia.audio)),
                  icon: BrandSlotIcon.lucide(MobileIconSlots.connectPortalCall, LucideIcons.phone, size: 21, color: p.muted),
                ),
                IconButton(
                  key: Key('contactVideo_${e.id}'),
                  tooltip: 'Gọi video',
                  constraints: BoxConstraints(minWidth: btn, minHeight: 44),
                  padding: btn < 44 ? EdgeInsets.zero : null,
                  onPressed: _busy ? null : () => unawaited(_call(e, CallMedia.video)),
                  icon: BrandSlotIcon.lucide(MobileIconSlots.connectPortalVideo, LucideIcons.video, size: 22, color: p.muted),
                ),
              ],
              if (widget.mode == PersonalContactsMode.friends && f != null)
                IconButton(
                  key: Key('contactMenu_${e.id}'),
                  tooltip: 'Thêm',
                  constraints: const BoxConstraints(minWidth: 36, minHeight: 44),
                  padding: EdgeInsets.zero,
                  onPressed: _busy ? null : () => unawaited(_menu(f)),
                  icon: BrandSlotIcon.lucide(MobileIconSlots.connectPortalContactsMore, LucideIcons.ellipsisVertical, size: 20, color: p.muted),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// Một dòng "Danh bạ máy": số trong máy + tên danh bạ; [match] khác null = đang dùng ERP Connect.
  List<({String phone, String name, PersonalContactMatch? match})> _bookEntries() {
    final sync = _sync;
    if (sync == null) return const [];
    final byPhone = {for (final m in sync.matches) m.phone: m};
    final q = _q.trim();
    final out = <({String phone, String name, PersonalContactMatch? match})>[
      for (final e in sync.book.entries)
        if (personalContactMatches(PersonalFriend(id: e.key, displayName: e.value.isEmpty ? e.key : e.value, phone: e.key), q, alias: byPhone[e.key]?.displayName))
          (phone: e.key, name: e.value.isEmpty ? (byPhone[e.key]?.displayName ?? e.key) : e.value, match: byPhone[e.key]),
    ];
    out.sort((a, b) {
      final la = personalContactLetter(a.name);
      final lb = personalContactLetter(b.name);
      if (la != lb) {
        if (la == '#') return 1;
        if (lb == '#') return -1;
        return la.compareTo(lb);
      }
      return foldSearchText(a.name).compareTo(foldSearchText(b.name));
    });
    return out;
  }

  /// "Danh bạ máy": cho phép truy cập (chưa có quyền), rồi mọi số trong máy theo chữ cái; đang dùng ERP Connect → "Nhắn tin", chưa → "Mời"
  /// (link mời dùng một lần qua SMS / Chia sẻ / Sao chép).
  Widget _phoneBook(ConnectPalette p) {
    final sync = _sync;
    final entries = _bookEntries();
    final head = <Widget>[
      if (widget.query == null)
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
          child: TextField(
            key: const Key('contactsSearch'),
            controller: _search,
            onChanged: (v) => setState(() => _query = v),
            textInputAction: TextInputAction.search,
            style: TextStyle(color: p.ink, fontSize: 15),
            decoration: p.search('Tìm kiếm'),
          ),
        ),
      if (sync != null && sync.access != null && sync.access != PersonalBookAccess.granted) _allowRow(p, sync),
      if (sync != null && sync.syncing) LinearProgressIndicator(key: const Key('contactsSyncing'), minHeight: 2, color: p.brand, backgroundColor: p.field),
      if (sync?.error != null) Padding(padding: const EdgeInsets.fromLTRB(16, 6, 16, 0), child: Text(sync!.error!, key: const Key('contactsSyncError'), style: TextStyle(color: p.muted, fontSize: 13))),
      if (sync?.access == PersonalBookAccess.granted && entries.isEmpty && !(sync?.syncing ?? false))
        Padding(
          key: const Key('bookEmpty'),
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 12),
          child: Text(_q.trim().isEmpty ? 'Danh bạ máy trống' : 'Không tìm thấy', textAlign: TextAlign.center, style: TextStyle(color: p.muted)),
        ),
    ];
    return RefreshIndicator(
      onRefresh: () async => _sync?.sync(force: true),
      child: ListView.builder(
        key: const Key('personalPhoneBook'),
        physics: const AlwaysScrollableScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.only(bottom: 24),
        itemCount: head.length + entries.length,
        itemBuilder: (context, i) => i < head.length ? head[i] : _bookRow(p, entries[i - head.length]),
      ),
    );
  }

  /// Số đã gửi lời mời kết bạn từ Danh bạ máy trong lần mở này (nút thành "Đã mời").
  final Set<String> _requested = {};

  Future<void> _befriend(PersonalContactMatch m) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    await _run(() async {
      try {
        final r = await _c.api.addFriendByPhone(m.phone);
        final text = switch (r.status) {
          AddFriendStatus.sent => 'Đã gửi lời mời kết bạn',
          AddFriendStatus.accepted || AddFriendStatus.alreadyFriends => 'Đã là bạn bè',
          AddFriendStatus.blockedByMe => 'Bạn đang chặn người này',
          AddFriendStatus.notFound => 'Không gửi được lời mời',
        };
        if (r.status == AddFriendStatus.sent && mounted) setState(() => _requested.add(m.phone));
        messenger?.showSnackBar(SnackBar(content: Text(text), behavior: SnackBarBehavior.floating));
        if (r.status != AddFriendStatus.sent) unawaited(_c.loadFriends());
      } on ConnectApiException catch (e) {
        // 403 `friend_requests_off`: câu của máy chủ.
        messenger?.showSnackBar(SnackBar(content: Text(e.message ?? 'Không gửi được lời mời'), behavior: SnackBarBehavior.floating));
      }
    });
  }

  Widget _bookRow(ConnectPalette p, ({String phone, String name, PersonalContactMatch? match}) e) {
    final m = e.match;
    final secondary = m != null && m.displayName.trim().toLowerCase() != e.name.trim().toLowerCase() ? m.displayName : vnPhoneLabel(e.phone);
    // Có dùng ERP Connect mà chưa là bạn: nút "Kết bạn", bấm dòng để nhắn (như Zalo).
    final stranger = m != null && !m.friend;
    final requested = _requested.contains(e.phone);
    return Material(
      color: p.card,
      child: InkWell(
        key: Key('bookTap_${e.phone}'),
        onTap: stranger && !_busy ? () => unawaited(_open(_ContactEntry.match(m))) : null,
        child: Container(
        key: Key('bookRow_${e.phone}'),
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsets.fromLTRB(16, 6, 12, 6),
        child: Row(
          children: [
            CxAvatar(seed: e.phone, name: e.name, imageUrl: m?.avatarUrl, size: 42),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(e.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w600, color: p.ink, fontSize: 15)),
                  Text(secondary, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.muted, fontSize: 12.5)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (stranger)
              FilledButton(
                key: Key('bookAdd_${e.phone}'),
                style: FilledButton.styleFrom(
                  backgroundColor: requested ? p.field : p.brand,
                  foregroundColor: requested ? p.muted : p.onBrand,
                  disabledBackgroundColor: p.field,
                  disabledForegroundColor: p.muted,
                  minimumSize: const Size(76, 36),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                  textStyle: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, fontFamily: p.family),
                ),
                onPressed: _busy || requested ? null : () => unawaited(_befriend(m)),
                child: Text(requested ? 'Đã mời' : 'Kết bạn'),
              )
            else if (m != null)
              FilledButton(
                key: Key('bookChat_${e.phone}'),
                style: FilledButton.styleFrom(
                  backgroundColor: p.brand,
                  foregroundColor: p.onBrand,
                  minimumSize: const Size(76, 36),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                  textStyle: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, fontFamily: p.family),
                ),
                onPressed: _busy ? null : () => unawaited(_open(_ContactEntry.match(m))),
                child: const Text('Nhắn tin'),
              )
            else
              OutlinedButton(
                key: Key('bookInvite_${e.phone}'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: p.ink,
                  side: BorderSide(color: p.line),
                  minimumSize: const Size(64, 36),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                  textStyle: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, fontFamily: p.family),
                ),
                onPressed: () => unawaited(PersonalInviteSheet.show(context, _c, phone: e.phone, name: e.name)),
                child: const Text('Mời'),
              ),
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
                  Text(r.displayName, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w600, color: p.ink)),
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
            Expanded(child: Text(b.displayName, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.muted))),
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
