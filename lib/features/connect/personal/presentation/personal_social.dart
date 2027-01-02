import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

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
};

/// "Nhật ký" của khách ERP Connect (như Nhật ký của Zalo) trên nền Mạng nội bộ của vùng Cá nhân (docs/connect-mang-xa-hoi.md): bài của mình
/// + bài "Bạn bè" của bạn bè, đăng bài (chữ, ảnh, video; người xem Bạn bè / Chỉ mình tôi), cảm xúc, bình luận 2 cấp, lưu bài. Dùng lại thẻ bài,
/// bảng bình luận, ô soạn và trang bài của Mạng nội bộ qua [SocialScope] (đường `personal/social/*`, thẻ cá nhân).
/// [authorId]: trang Nhật ký của một người (Danh bạ › "Xem nhật ký"); [bookmarked]: bài đã lưu.
class PersonalSocialFeed extends StatefulWidget {
  const PersonalSocialFeed({super.key, required this.controller, this.authorId, this.authorName, this.bookmarked = false});

  final PersonalSpaceController controller;
  final String? authorId;
  final String? authorName;
  final bool bookmarked;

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

  Widget _scoped(Widget child) => SocialScope(service: _svc, accent: kPersonalSocialAccent, slots: kPersonalSocialSlots, child: child);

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
    final me = widget.controller.session?.accountId;
    return widget.isTab || (me != null && me == widget.authorId);
  }

  String get _title {
    if (widget.bookmarked) return 'Bài đã lưu';
    if (widget.isTab) return 'Nhật ký';
    final name = (widget.authorName ?? '').trim();
    return name.isEmpty ? 'Nhật ký' : name;
  }

  @override
  Widget build(BuildContext context) {
    return _scoped(
      Scaffold(
        backgroundColor: Cx.n100,
        appBar: CxTopBar(
          key: const Key('socialFeedBar'),
          title: _title,
          showBack: widget.isTab ? false : null,
          actions: [
            if (widget.isTab)
              IconButton(
                key: const Key('socialSavedOpen'),
                tooltip: 'Bài đã lưu',
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                icon: BrandSlotIcon.lucide(MobileIconSlots.connectPortalFeedSaved, LucideIcons.bookmark, size: 21, color: Cx.n600),
                onPressed: () => Navigator.of(context).push<void>(cxRoute((_) => PersonalSocialFeed(controller: widget.controller, bookmarked: true))),
              ),
          ],
        ),
        body: _body(),
      ),
    );
  }

  Widget _body() {
    if (_loading && _posts.isEmpty) return const Center(child: CircularProgressIndicator(color: Cx.accentStrong));
    if (_failed && _posts.isEmpty) {
      final text = switch (_errorCode) {
        'social_disabled' => 'Nhật ký đang tắt',
        'social_unavailable' => 'Nhật ký tạm thời chưa dùng được',
        _ => 'Không tải được Nhật ký',
      };
      return ListView(
        key: const Key('socialFeedError'),
        children: [
          const SizedBox(height: 120),
          Center(child: Text(text, style: const TextStyle(fontSize: 15, color: Cx.textSub))),
          if (_errorCode != 'social_disabled') ...[
            const SizedBox(height: 12),
            Center(child: SizedBox(width: 200, child: CxButton('Thử lại', key: const Key('socialFeedRetry'), outline: true, onPressed: () => unawaited(_load())))),
          ],
        ],
      );
    }
    final composer = widget.bookmarked || !_mine ? null : _composerCard();
    return RefreshIndicator(
      color: Cx.accentStrong,
      onRefresh: () => _load(quiet: true),
      child: ListView(
        key: const Key('socialFeedList'),
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(10, 10, 10, 24),
        children: [
          ?composer,
          if (_posts.isEmpty)
            Padding(
              key: const Key('socialFeedEmpty'),
              padding: const EdgeInsets.only(top: 48),
              child: Center(
                child: Text(
                  widget.bookmarked ? 'Chưa lưu bài nào' : (_mine ? 'Chưa có bài viết' : 'Chưa có bài viết nào bạn xem được'),
                  style: const TextStyle(fontSize: 14.5, color: Cx.textSub),
                ),
              ),
            ),
          for (final p in _posts)
            SocialPostCard(
              key: ValueKey('socialPost_${p.id}'),
              post: p,
              onCommentTap: () => unawaited(_comments(p)),
              onPostDeleted: () => setState(() => _posts.removeWhere((x) => x.id == p.id)),
              onPostUpdated: widget.bookmarked ? () => unawaited(_load(quiet: true)) : null,
            ),
          if (_loadingMore) const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator(strokeWidth: 2, color: Cx.accentStrong))),
        ],
      ),
    );
  }

  /// "Hôm nay bạn thế nào?" như Zalo: ảnh mình + ô bấm mở ô soạn.
  Widget _composerCard() {
    final s = widget.controller.session;
    return Container(
      key: const Key('socialComposerCard'),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(color: Cx.surface, borderRadius: BorderRadius.circular(14)),
      child: InkWell(
        key: const Key('socialComposeOpen'),
        borderRadius: BorderRadius.circular(12),
        onTap: () => unawaited(_compose()),
        child: Row(
          children: [
            SocialUserAvatar(user: SocialUserRef(id: s?.accountId ?? '', name: s?.displayName ?? ''), radius: 20),
            const SizedBox(width: 10),
            BrandSlotIcon.lucide(MobileIconSlots.connectPortalFeedCompose, LucideIcons.penLine, size: 16, color: Cx.muted),
            const SizedBox(width: 6),
            const Expanded(child: Text('Hôm nay bạn thế nào?', style: TextStyle(fontSize: 15, color: Cx.muted))),
            BrandSlotIcon.lucide(MobileIconSlots.connectPortalFeedImage, LucideIcons.image, size: 21, color: Cx.n500),
          ],
        ),
      ),
    );
  }
}

/// Mở một bài Nhật ký (thông báo đẩy `connect.social`, liên kết `/ca-nhan/nhat-ky/<bài>[/binh-luan/<bình luận>]`): trang bài, có bình luận thì
/// mở luôn bảng bình luận.
Future<void> openPersonalSocialPost(BuildContext context, PersonalSpaceController controller, String postId, {String? commentId}) =>
    Navigator.of(context).push<void>(
      cxRoute(
        (_) => SocialScope(
          service: controller.social,
          accent: kPersonalSocialAccent,
          slots: kPersonalSocialSlots,
          child: SocialPostScreen(postId: postId, openComments: commentId != null && commentId.isNotEmpty),
        ),
      ),
    );

/// Trang Nhật ký của một người (Danh bạ › menu ⋯ › "Xem nhật ký").
Future<void> openPersonalSocialOf(BuildContext context, PersonalSpaceController controller, {required String authorId, required String name}) =>
    Navigator.of(context).push<void>(cxRoute((_) => PersonalSocialFeed(controller: controller, authorId: authorId, authorName: name)));
