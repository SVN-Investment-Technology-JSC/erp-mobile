import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

import '../../../../shared/widgets/app_bottom_sheet.dart';
import '../../../social/data/models/social_models.dart';
import '../../../social/data/services/social_service.dart';
import '../../../social/presentation/screens/social_post_screen.dart';
import '../../../social/presentation/social_scope.dart';
import '../../../social/presentation/widgets/components/social_post_card.dart';
import '../../../social/presentation/widgets/components/social_user_avatar.dart';
import '../../../social/presentation/widgets/sheets/social_comments_sheet.dart';
import '../../../social/presentation/widgets/sheets/social_create_post_sheet.dart';
import '../../presentation/customer/cx_theme.dart';
import '../data/personal_space_controller.dart';
import 'personal_profile.dart';
import 'personal_share_post.dart';

/// Màu nhấn của Nhật ký: màu chủ đạo của vỏ khách / doanh nghiệp (nút Đăng, gửi bình luận, người xem đang chọn), chữ nhấn trên nền trắng
/// theo `primary-900` của công ty — không dùng xanh của Mạng nội bộ.
const SocialAccent kPersonalSocialAccent = SocialAccent(fill: Cx.accent, onFill: Cx.onAccent, text: Cx.tileInk, soft: Cx.tileBg, onSoft: Cx.tileInk);

/// Vị trí icon của Nhật ký (web đăng ký `connect.portal.feed.*`) cho thẻ bài, bình luận, ô soạn dùng lại của Mạng nội bộ.
const Map<String, String> kPersonalSocialSlots = {
  SocialSlot.like: MobileIconSlots.connectPortalFeedLike,
  SocialSlot.comment: MobileIconSlots.connectPortalFeedComment,
  SocialSlot.bookmark: MobileIconSlots.connectPortalFeedBookmark,
  SocialSlot.more: MobileIconSlots.connectPortalFeedMore,
  SocialSlot.send: MobileIconSlots.connectPortalFeedSend,
  SocialSlot.compose: MobileIconSlots.connectPortalFeedCompose,
  SocialSlot.image: MobileIconSlots.connectPortalFeedImage,
  SocialSlot.video: MobileIconSlots.connectPortalFeedVideo,
  SocialSlot.remove: MobileIconSlots.connectPortalFeedRemoveMedia,
  SocialSlot.audienceFriends: MobileIconSlots.connectPortalFeedAudienceFriends,
  SocialSlot.audiencePrivate: MobileIconSlots.connectPortalFeedAudiencePrivate,
  SocialSlot.saved: MobileIconSlots.connectPortalFeedSaved,
  SocialSlot.share: MobileIconSlots.connectPortalMessageForward,
};

/// Giao diện của Nhật ký theo nơi mở: vỏ khách ([customer], màu doanh nghiệp, thanh `CxTopBar`) hoặc app ERP của nhân viên ([staff], màu ERP,
/// `AppBar` thường, ô soạn "Nhật ký cá nhân · Bạn bè" để khỏi nhầm với Mạng nội bộ).
class PersonalFeedLook {
  const PersonalFeedLook._({
    required this.staff,
    required this.background,
    required this.surface,
    required this.textSub,
    required this.muted,
    required this.icon,
    required this.barIcon,
    required this.spinner,
    required this.accent,
    this.personalTitle,
  });

  final bool staff;
  final Color background;
  final Color surface;
  final Color textSub;
  final Color muted;
  final Color icon;
  final Color barIcon;
  final Color spinner;
  final SocialAccent accent;

  /// Tiêu đề ô soạn (xem [SocialScope.personalTitle]).
  final String? personalTitle;

  static const PersonalFeedLook customer = PersonalFeedLook._(
    staff: false,
    background: Cx.n100,
    surface: Cx.surface,
    textSub: Cx.textSub,
    muted: Cx.muted,
    icon: Cx.n500,
    barIcon: Cx.n600,
    spinner: Cx.accentStrong,
    accent: kPersonalSocialAccent,
  );

  static const PersonalFeedLook staffErp = PersonalFeedLook._(
    staff: true,
    background: WebPalette.neutral100,
    surface: Color(0xFFFFFFFF),
    textSub: WebPalette.neutral500,
    muted: WebPalette.neutral400,
    icon: WebPalette.neutral500,
    barIcon: WebPalette.neutral600,
    spinner: WebPalette.info500,
    accent: SocialAccent.erp,
    personalTitle: 'Nhật ký cá nhân',
  );

  Route<T> route<T>(WidgetBuilder builder) => staff ? MaterialPageRoute<T>(builder: builder) : cxRoute<T>(builder);

  Widget scope(SocialService service, Widget child) =>
      SocialScope(service: service, accent: accent, slots: kPersonalSocialSlots, personalTitle: personalTitle, child: child);

  /// Scope của Nhật ký kèm thao tác của vùng Cá nhân: bấm tác giả → trang cá nhân, "Chia sẻ" → chọn chat ([controller]). [currentAuthorId]: đang ở
  /// trang của người này (bấm tên họ không mở lại).
  Widget personalScope(PersonalSpaceController controller, Widget child, {String? currentAuthorId}) => SocialScope(
    service: controller.social,
    accent: accent,
    slots: kPersonalSocialSlots,
    personalTitle: personalTitle,
    onAuthorTap: (ctx, author) {
      if (author.id.isEmpty || author.id == currentAuthorId) return;
      unawaited(openPersonalProfile(ctx, controller, author.id, name: author.name, avatarUrl: author.avatarUrl, look: this));
    },
    onShare: (ctx, post) => unawaited(sharePersonalPost(ctx, controller, post, look: this)),
    child: child,
  );
}

/// "Nhật ký" của khách ERP Connect (như Nhật ký của Zalo) trên nền Mạng nội bộ của vùng Cá nhân (docs/connect-mang-xa-hoi.md): bài của mình
/// + bài "Bạn bè" của bạn bè, đăng bài (chữ, ảnh, video; người xem Bạn bè / Chỉ mình tôi), cảm xúc, bình luận 2 cấp, lưu bài. Dùng lại thẻ bài,
/// bảng bình luận, ô soạn và trang bài của Mạng nội bộ qua [SocialScope] (đường `personal/social/*`, thẻ cá nhân).
/// [authorId]: bài của một người (trang cá nhân, [header]); [bookmarked]: bài đã lưu.
class PersonalSocialFeed extends StatefulWidget {
  const PersonalSocialFeed({
    super.key,
    required this.controller,
    this.authorId,
    this.authorName,
    this.bookmarked = false,
    this.look = PersonalFeedLook.customer,
    this.embedded = false,
    this.selfName,
    this.header,
    this.onRefresh,
    this.own,
  });

  /// Phần đầu danh sách, tràn hết bề ngang (trang cá nhân: ảnh bìa, ảnh, tên, nút). Có thì không vẽ thanh tiêu đề riêng.
  final Widget? header;

  /// Kéo để tải lại: chạy thêm việc này (trang cá nhân tải lại thông tin người đó).
  final Future<void> Function()? onRefresh;

  /// Bài của chính mình (ô đăng bài); null = tự suy từ [authorId].
  final bool? own;

  final PersonalSpaceController controller;
  final String? authorId;
  final String? authorName;
  final bool bookmarked;
  final PersonalFeedLook look;

  /// Nằm trong khung có thanh tiêu đề riêng (tab "Nhật ký" ở khu Chat của app ERP): không vẽ thanh tiêu đề, nút "Bài đã lưu" ở hàng đầu.
  final bool embedded;

  /// Tên của mình khi chưa có phiên vùng Cá nhân (nhân viên lần đầu: máy chủ tự tạo tài khoản).
  final String? selfName;

  /// Tab của thanh dưới (không nút quay lại).
  bool get isTab => authorId == null && !bookmarked;

  @override
  State<PersonalSocialFeed> createState() => _PersonalSocialFeedState();
}

class _PersonalSocialFeedState extends State<PersonalSocialFeed> {
  final List<SocialPost> _posts = [];
  final ScrollController _scroll = ScrollController();
  String? _cursor;
  bool _loading = true;
  bool _loadingMore = false;
  String? _errorCode;
  bool _failed = false;

  SocialService get _svc => widget.controller.social;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    unawaited(_load());
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scroll.hasClients || _loadingMore || _cursor == null) return;
    if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 300) unawaited(_loadMore());
  }

  Future<void> _load({bool quiet = false}) async {
    if (!quiet) setState(() => _loading = true);
    try {
      final page = await _svc.getFeedOrThrow(authorId: widget.authorId, bookmarked: widget.bookmarked);
      if (!mounted) return;
      setState(() {
        _posts
          ..clear()
          ..addAll(page.items);
        _cursor = page.nextCursor;
        _loading = false;
        _failed = false;
        _errorCode = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = true;
        _errorCode = SocialService.socialErrorCode(e);
      });
    }
  }

  Future<void> _loadMore() async {
    final cursor = _cursor;
    if (cursor == null) return;
    setState(() => _loadingMore = true);
    try {
      final page = await _svc.getFeedOrThrow(cursor: cursor, authorId: widget.authorId, bookmarked: widget.bookmarked);
      if (!mounted) return;
      setState(() {
        final seen = {for (final p in _posts) p.id};
        _posts.addAll(page.items.where((p) => !seen.contains(p.id)));
        _cursor = page.nextCursor;
      });
    } catch (_) {
      // Giữ danh sách; kéo xuống lần nữa để thử lại.
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  PersonalFeedLook get _look => widget.look;

  Widget _scoped(Widget child) => _look.personalScope(widget.controller, child, currentAuthorId: widget.authorId);

  Future<void> _compose() => showAppModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _scoped(SocialCreatePostSheet(topics: const [], onPostCreated: () => unawaited(_load(quiet: true)))),
  );

  Future<void> _comments(SocialPost post) => showAppModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _scoped(SocialCommentsSheet(post: post, onCommentCountChanged: () => unawaited(_load(quiet: true)))),
  );

  bool get _mine {
    if (widget.own != null) return widget.own!;
    final me = widget.controller.session?.accountId;
    return widget.isTab || (me != null && me == widget.authorId);
  }

  String get _title {
    if (widget.bookmarked) return 'Bài đã lưu';
    if (widget.isTab) return _look.personalTitle ?? 'Nhật ký';
    final name = (widget.authorName ?? '').trim();
    return name.isEmpty ? 'Nhật ký' : name;
  }

  Widget _savedButton() => IconButton(
    key: const Key('socialSavedOpen'),
    tooltip: 'Bài đã lưu',
    constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
    icon: BrandSlotIcon.lucide(MobileIconSlots.connectPortalFeedSaved, LucideIcons.bookmark, size: 21, color: _look.barIcon),
    onPressed: () => Navigator.of(context).push<void>(_look.route((_) => PersonalSocialFeed(controller: widget.controller, bookmarked: true, look: _look, selfName: widget.selfName))),
  );

  @override
  Widget build(BuildContext context) {
    if (widget.embedded || widget.header != null) return _scoped(ColoredBox(color: _look.background, child: _body()));
    final actions = [if (widget.isTab) _savedButton()];
    return _scoped(
      Scaffold(
        backgroundColor: _look.background,
        appBar: _look.staff
            ? AppBar(
                key: const Key('socialFeedBar'),
                title: Text(_title, maxLines: 1, overflow: TextOverflow.ellipsis),
                backgroundColor: Colors.white,
                surfaceTintColor: Colors.transparent,
                elevation: 0.5,
                actions: actions,
              )
            : CxTopBar(key: const Key('socialFeedBar'), title: _title, showBack: widget.isTab ? false : null, actions: actions),
        body: _body(),
      ),
    );
  }

  Future<void> _refresh() async {
    await Future.wait([_load(quiet: true), ?widget.onRefresh?.call()]);
  }

  Widget _body() {
    final header = widget.header;
    if (_loading && _posts.isEmpty) {
      final spinner = Center(child: CircularProgressIndicator(color: _look.spinner));
      if (header == null) return spinner;
      return ListView(children: [header, const SizedBox(height: 40), spinner]);
    }
    if (_failed && _posts.isEmpty) {
      final text = switch (_errorCode) {
        // Nhân viên: công ty tắt Nhật ký (404 `feature_disabled`) / đã nghỉ việc (403 `staff_left`).
        'social_disabled' || 'feature_disabled' => 'Nhật ký đang tắt',
        'staff_left' => 'Tài khoản đã nghỉ việc',
        'social_unavailable' => 'Nhật ký tạm thời chưa dùng được',
        _ => 'Không tải được Nhật ký',
      };
      final terminal = _errorCode == 'social_disabled' || _errorCode == 'feature_disabled' || _errorCode == 'staff_left';
      return ListView(
        key: const Key('socialFeedError'),
        children: [
          ?header,
          SizedBox(height: header == null ? 120 : 32),
          Center(child: Text(text, key: const Key('socialFeedErrorText'), style: TextStyle(fontSize: 15, color: _look.textSub))),
          if (!terminal) ...[
            const SizedBox(height: 12),
            Center(
              child: SizedBox(
                width: 200,
                child: _look.staff
                    ? OutlinedButton(key: const Key('socialFeedRetry'), onPressed: () => unawaited(_load()), child: const Text('Thử lại'))
                    : CxButton('Thử lại', key: const Key('socialFeedRetry'), outline: true, onPressed: () => unawaited(_load())),
              ),
            ),
          ],
        ],
      );
    }
    final composer = widget.bookmarked || !_mine ? null : _composerCard();
    // Có phần đầu tràn bề ngang (trang cá nhân): lề ngang đặt cho từng phần còn lại.
    Widget pad(Widget child) => header == null ? child : Padding(padding: const EdgeInsets.symmetric(horizontal: 10), child: child);
    return RefreshIndicator(
      color: _look.spinner,
      onRefresh: _refresh,
      child: ListView(
        key: const Key('socialFeedList'),
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: header == null ? const EdgeInsets.fromLTRB(10, 10, 10, 24) : const EdgeInsets.only(bottom: 24),
        children: [
          ?header,
          if (header != null) const SizedBox(height: 10),
          if (widget.embedded && widget.isTab) _embeddedHeader(),
          if (composer != null) pad(composer),
          if (_posts.isEmpty)
            Padding(
              key: const Key('socialFeedEmpty'),
              padding: EdgeInsets.only(top: header == null ? 48 : 24, bottom: 24),
              child: Center(
                child: Text(
                  widget.bookmarked ? 'Chưa lưu bài nào' : (_mine ? 'Chưa có bài viết' : 'Chưa có bài viết nào bạn xem được'),
                  style: TextStyle(fontSize: 14.5, color: _look.textSub),
                ),
              ),
            ),
          for (final p in _posts)
            pad(
              SocialPostCard(
                key: ValueKey('socialPost_${p.id}'),
                post: p,
                onCommentTap: () => unawaited(_comments(p)),
                onPostDeleted: () => setState(() => _posts.removeWhere((x) => x.id == p.id)),
                onPostUpdated: widget.bookmarked ? () => unawaited(_load(quiet: true)) : null,
              ),
            ),
          if (_loadingMore) Padding(padding: const EdgeInsets.all(16), child: Center(child: CircularProgressIndicator(strokeWidth: 2, color: _look.spinner))),
        ],
      ),
    );
  }

  /// Hàng đầu của tab Nhật ký trong khu Chat (app ERP): tên mục + nút "Bài đã lưu" (không có thanh tiêu đề riêng).
  Widget _embeddedHeader() => Padding(
    key: const Key('socialFeedHeader'),
    padding: const EdgeInsets.only(left: 4, bottom: 2),
    child: Row(
      children: [
        Expanded(
          child: Text(
            _look.personalTitle ?? 'Nhật ký',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: WebPalette.neutral900),
          ),
        ),
        _savedButton(),
      ],
    ),
  );

  /// "Hôm nay bạn thế nào?" như Zalo: ảnh mình + ô bấm mở ô soạn.
  Widget _composerCard() {
    final s = widget.controller.session;
    final name = (s?.displayName ?? '').isNotEmpty ? s!.displayName : (widget.selfName ?? '');
    return Container(
      key: const Key('socialComposerCard'),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(color: _look.surface, borderRadius: BorderRadius.circular(14)),
      child: InkWell(
        key: const Key('socialComposeOpen'),
        borderRadius: BorderRadius.circular(12),
        onTap: () => unawaited(_compose()),
        child: Row(
          children: [
            // Ảnh của mình: mở trang cá nhân (không có khi đang ở đó).
            GestureDetector(
              key: const Key('socialComposerAvatar'),
              onTap: widget.header != null ? null : () => unawaited(openPersonalProfile(context, widget.controller, 'me', name: name, look: _look)),
              child: SocialUserAvatar(user: SocialUserRef(id: s?.accountId ?? '', name: name), radius: 20),
            ),
            const SizedBox(width: 10),
            BrandSlotIcon.lucide(MobileIconSlots.connectPortalFeedCompose, LucideIcons.penLine, size: 16, color: _look.muted),
            const SizedBox(width: 6),
            Expanded(child: Text('Hôm nay bạn thế nào?', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, color: _look.muted))),
            BrandSlotIcon.lucide(MobileIconSlots.connectPortalFeedImage, LucideIcons.image, size: 21, color: _look.icon),
          ],
        ),
      ),
    );
  }
}

/// Mở một bài Nhật ký (thông báo đẩy `connect.social`, liên kết `/ca-nhan/nhat-ky/<bài>[/binh-luan/<bình luận>]`): trang bài, có bình luận thì
/// mở luôn bảng bình luận.
Future<void> openPersonalSocialPost(
  BuildContext context,
  PersonalSpaceController controller,
  String postId, {
  String? commentId,
  PersonalFeedLook look = PersonalFeedLook.customer,
}) => Navigator.of(context).push<void>(
  look.route((_) => look.personalScope(controller, SocialPostScreen(postId: postId, openComments: commentId != null && commentId.isNotEmpty))),
);
