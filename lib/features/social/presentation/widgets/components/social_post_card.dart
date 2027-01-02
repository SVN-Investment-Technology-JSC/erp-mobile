import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'package:flutter/material.dart';
import '../../../../../shared/widgets/in_app_file_viewer_screen.dart';
import '../../../../../shared/widgets/zoomable_image.dart';
import '../../../data/models/social_models.dart';
import '../../../../auth/presentation/providers/auth_provider.dart';
import '../../../data/services/social_service.dart';
import '../../social_scope.dart';
import '../sheets/social_create_post_sheet.dart';
import '../sheets/social_report_dialog.dart';
import 'social_user_avatar.dart';
import 'social_video_player.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class SocialPostCard extends StatefulWidget {
  final SocialPost post;
  final VoidCallback? onPostUpdated;
  final VoidCallback? onPostDeleted;
  final VoidCallback? onCommentTap;

  const SocialPostCard({
    super.key,
    required this.post,
    this.onPostUpdated,
    this.onPostDeleted,
    this.onCommentTap,
  });

  @override
  State<SocialPostCard> createState() => _SocialPostCardState();
}

class _SocialPostCardState extends State<SocialPostCard> {
  late SocialPost _post;
  bool _isReacting = false;
  bool _isBookmarking = false;
  bool _isExpanded = false;
  OverlayEntry? _reactionOverlay;

  static const List<(String, String)> _reactions = [
    ('like', '👍'),
    ('love', '❤️'),
    ('haha', '😂'),
    ('wow', '😮'),
    ('sad', '😢'),
    ('angry', '😡'),
  ];

  @override
  void initState() {
    super.initState();
    _post = widget.post;
  }

  @override
  void didUpdateWidget(covariant SocialPostCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.post != widget.post) {
      _post = widget.post;
    }
  }

  @override
  void dispose() {
    _dismissReactionOverlay();
    super.dispose();
  }

  void _dismissReactionOverlay() {
    _reactionOverlay?.remove();
    _reactionOverlay = null;
  }

  void _showReactionPicker(BuildContext context, Offset tapPosition) {
    _dismissReactionOverlay();

    final overlayState = Overlay.of(context);
    final screenSize = MediaQuery.of(context).size;

    const pickerWidth = 248.0;
    const pickerHeight = 46.0;

    double top = tapPosition.dy - pickerHeight - 12;
    if (top < MediaQuery.of(context).padding.top + 20) {
      top = tapPosition.dy + 24;
    }

    final left = (tapPosition.dx - 32).clamp(16.0, screenSize.width - pickerWidth - 16.0);

    _reactionOverlay = OverlayEntry(
      builder: (ctx) {
        return Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: _dismissReactionOverlay,
              ),
            ),
            Positioned(
              left: left,
              top: top,
              child: Material(
                color: Colors.transparent,
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0.75, end: 1.0),
                  duration: const Duration(milliseconds: 140),
                  curve: Curves.easeOutBack,
                  builder: (context, scale, child) {
                    return Transform.scale(
                      scale: scale,
                      alignment: Alignment.bottomLeft,
                      child: child,
                    );
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: WebPalette.neutral200),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x26000000),
                          blurRadius: 14,
                          offset: Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: _reactions.map((r) {
                        final isSelected = _post.myReaction == r.$1;
                        return GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            _dismissReactionOverlay();
                            _toggleLike(r.$1);
                          },
                          child: Container(
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                            decoration: isSelected
                                ? BoxDecoration(
                                    color: WebPalette.neutral100Xeff6ff,
                                    borderRadius: BorderRadius.circular(16),
                                  )
                                : null,
                            child: Text(
                              r.$2,
                              style: const TextStyle(fontSize: 22),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );

    overlayState.insert(_reactionOverlay!);
  }

  Future<void> _toggleLike([String? reactionType]) async {
    if (_isReacting) return;
    setState(() => _isReacting = true);

    final oldReaction = _post.myReaction;
    String? newReaction;

    if (reactionType != null) {
      newReaction = oldReaction == reactionType ? null : reactionType;
    } else {
      newReaction = oldReaction != null ? null : 'like';
    }

    if (oldReaction == newReaction) {
      if (mounted) setState(() => _isReacting = false);
      return;
    }

    // Optimistic update
    final newCounts = Map<String, int>.from(_post.reactionCounts);
    int newTotal = _post.reactionTotal;

    if (oldReaction != null) {
      final cur = newCounts[oldReaction] ?? 1;
      if (cur <= 1) {
        newCounts.remove(oldReaction);
      } else {
        newCounts[oldReaction] = cur - 1;
      }
      newTotal = (newTotal > 0) ? newTotal - 1 : 0;
    }

    if (newReaction != null) {
      newCounts[newReaction] = (newCounts[newReaction] ?? 0) + 1;
      newTotal += 1;
    }

    setState(() {
      _post = _post.copyWith(
        myReaction: newReaction,
        clearMyReaction: newReaction == null,
        reactionCounts: newCounts,
        reactionTotal: newTotal,
      );
    });

    final success = await SocialScope.read(context).setReaction(_post.id, newReaction);
    if (!success && mounted) {
      // Revert if failed
      setState(() => _post = widget.post);
    } else {
      widget.onPostUpdated?.call();
    }

    if (mounted) setState(() => _isReacting = false);
  }

  Future<void> _toggleBookmark() async {
    if (_isBookmarking) return;
    setState(() => _isBookmarking = true);

    final newBookmarked = !_post.bookmarked;
    setState(() {
      _post = _post.copyWith(bookmarked: newBookmarked);
    });

    final success = await SocialScope.read(context).setBookmark(_post.id, newBookmarked);
    if (!success && mounted) {
      setState(() => _post = _post.copyWith(bookmarked: !newBookmarked));
    } else {
      widget.onPostUpdated?.call();
    }

    if (mounted) setState(() => _isBookmarking = false);
  }

  Future<void> _handleMenuAction(String action) async {
    switch (action) {
      case 'detail':
        widget.onCommentTap?.call();
        break;

      case 'share':
        SocialScope.shareOf(context)?.call(context, _post);
        break;

      case 'pin':
        final nextPinned = !_post.pinned;
        setState(() => _post = _post.copyWith(pinned: nextPinned));
        final success = await SocialScope.read(context).pinPost(_post.id, nextPinned);
        if (!success && mounted) {
          setState(() => _post = _post.copyWith(pinned: !nextPinned));
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Không thể thay đổi trạng thái ghim bài viết.')),
          );
        } else if (mounted) {
          widget.onPostUpdated?.call();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(nextPinned ? 'Đã ghim bài viết.' : 'Đã bỏ ghim bài viết.')),
          );
        }
        break;

      case 'toggle_comments':
        final nextDisabled = !_post.commentsDisabled;
        setState(() => _post = _post.copyWith(commentsDisabled: nextDisabled));
        final success = await SocialScope.read(context).updatePost(_post.id, {'commentsDisabled': nextDisabled});
        if (!success && mounted) {
          setState(() => _post = _post.copyWith(commentsDisabled: !nextDisabled));
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Không thể thay đổi tính năng bình luận.')),
          );
        } else if (mounted) {
          widget.onPostUpdated?.call();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(nextDisabled ? 'Đã tắt tính năng bình luận.' : 'Đã bật tính năng bình luận.')),
          );
        }
        break;

      case 'edit':
        // Nhật ký của khách: ô soạn Nhật ký (đổi chữ và người xem Bạn bè / Chỉ mình tôi).
        if (SocialScope.read(context).personal) {
          await showAppModalBottomSheet<void>(
            context: context,
            isScrollControlled: true,
            backgroundColor: Colors.transparent,
            builder: (_) => SocialScope.wrap(
              context,
              SocialCreatePostSheet(
                topics: const [],
                editing: _post,
                onSaved: (saved) {
                  if (mounted) setState(() => _post = saved);
                  widget.onPostUpdated?.call();
                },
              ),
            ),
          );
        } else {
          await _showEditDialog();
        }
        break;

      case 'publish_now':
        try {
          final published = await SocialScope.read(context).publishPostNow(_post.id);
          if (!mounted) return;
          setState(() => _post = published);
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Đã đăng bài viết.')));
          widget.onPostUpdated?.call();
        } catch (e) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(SocialService.errorText(e, 'Không đăng được bài viết.'))),
          );
        }
        break;

      case 'report':
        await showSocialReportDialog(context, targetType: 'post', targetId: _post.id);
        break;

      case 'delete':
        final confirm = await showDialog<bool>(
          context: context,
          builder: (dCtx) => AlertDialog(
            title: const Text('Xác nhận xóa'),
            content: const Text('Bạn có chắc muốn xóa bài viết này không?'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(dCtx, false), child: const Text('Hủy')),
              TextButton(
                onPressed: () => Navigator.pop(dCtx, true),
                child: const Text('Xóa', style: TextStyle(color: Colors.red)),
              ),
            ],
          ),
        );
        if (confirm == true && mounted) {
          final deleted = await SocialScope.read(context).deletePost(_post.id);
          if (deleted && mounted) {
            widget.onPostDeleted?.call();
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Đã xóa bài viết.')),
            );
          }
        }
        break;
    }
  }

  Future<void> _showEditDialog() async {
    final textController = TextEditingController(text: _stripHtml(_post.bodyHtml));
    final updatedText = await showAppModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        return Padding(
          padding: EdgeInsets.only(
            left: 16,
            right: 16,
            top: 16,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 16,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Sửa bài viết', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  IconButton(
                    icon: const Icon(LucideIcons.x, size: 20),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: textController,
                maxLines: 5,
                minLines: 3,
                decoration: const InputDecoration(
                  hintText: 'Nhập nội dung bài viết...',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: () => Navigator.pop(ctx, textController.text.trim()),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                child: const Text('Lưu thay đổi'),
              ),
            ],
          ),
        );
      },
    );

    if (mounted && updatedText != null && updatedText.isNotEmpty && updatedText != _stripHtml(_post.bodyHtml)) {
      final success = await SocialScope.read(context).updatePost(_post.id, {'bodyHtml': updatedText});
      if (success && mounted) {
        setState(() => _post = _post.copyWith(bodyHtml: updatedText));
        widget.onPostUpdated?.call();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Đã cập nhật bài viết thành công.')),
        );
      }
    }
  }

  PopupMenuItem<String> _buildMenuItem({
    required String value,
    required IconData icon,
    required String title,
    bool isDanger = false,
    String? slot,
  }) {
    return PopupMenuItem<String>(
      key: Key('socialPostMenu_$value'),
      value: value,
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          BrandSlotIcon.lucide(
            slot,
            icon,
            size: 18,
            color: isDanger ? WebPalette.danger500 : WebPalette.neutral600,
          ),
          const SizedBox(width: 12),
          Text(
            title,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w400,
              color: isDanger ? WebPalette.danger500 : WebPalette.neutral800,
            ),
          ),
        ],
      ),
    );
  }

  Widget? _statusBadge() {
    final status = _post.status;
    final (String, Color)? badge = switch (status) {
      'pending' => ('Chờ duyệt', WebPalette.warning600Xd97706),
      'rejected' => ('Bị từ chối', WebPalette.danger500),
      'scheduled' => (
          _post.scheduledAt == null
              ? 'Hẹn giờ đăng'
              : 'Hẹn giờ đăng ${_post.scheduledAt!.day.toString().padLeft(2, '0')}/'
                  '${_post.scheduledAt!.month.toString().padLeft(2, '0')}/${_post.scheduledAt!.year} '
                  '${_post.scheduledAt!.hour.toString().padLeft(2, '0')}:${_post.scheduledAt!.minute.toString().padLeft(2, '0')}',
          WebPalette.success600X059669,
        ),
      _ => null,
    };
    if (badge == null) return null;
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: badge.$2.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(badge.$1, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: badge.$2)),
      ),
    );
  }

  String _stripHtml(String html) {
    return html
        .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'</p>', caseSensitive: false), '\n\n')
        .replaceAll(RegExp(r'<[^>]*>', multiLine: true, caseSensitive: false), '')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .trim();
  }

  String _formatTime(DateTime dt) {
    final now = DateTime.now();
    final diff = now.difference(dt);

    if (diff.inSeconds < 60) return 'Vừa xong';
    if (diff.inMinutes < 60) return '${diff.inMinutes} phút trước';
    if (diff.inHours < 24) return '${diff.inHours} giờ trước';
    if (diff.inDays < 7) return '${diff.inDays} ngày trước';

    return '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}';
  }

  Widget _buildReactionBadge() {
    String topReaction = 'like';
    int maxCount = -1;
    _post.reactionCounts.forEach((k, v) {
      if (v > maxCount) {
        maxCount = v;
        topReaction = k;
      }
    });

    Widget badgeIcon;
    final accent = SocialScope.accentOf(context);
    if (topReaction == 'like') {
      badgeIcon = Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: accent.fill,
          shape: BoxShape.circle,
        ),
        child: Icon(LucideIcons.thumbsUp, size: 9, color: accent.onFill),
      );
    } else if (topReaction == 'love') {
      badgeIcon = Container(
        padding: const EdgeInsets.all(2),
        decoration: const BoxDecoration(
          color: WebPalette.danger400Xef4444,
          shape: BoxShape.circle,
        ),
        child: const Icon(LucideIcons.heart, size: 10, color: Colors.white),
      );
    } else {
      final emoji = switch (topReaction) {
        'haha' => '😂',
        'wow' => '😮',
        'sad' => '😢',
        'angry' => '😡',
        _ => '👍',
      };
      badgeIcon = Text(emoji, style: const TextStyle(fontSize: 13));
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        badgeIcon,
        const SizedBox(width: 5),
        Text(
          '${_post.reactionTotal}',
          style: const TextStyle(fontSize: 12, color: WebPalette.neutral500),
        ),
      ],
    );
  }

  Widget _buildLikeButton() {
    final myReaction = _post.myReaction;
    Widget iconWidget;
    String label = 'Thích';
    Color textColor = WebPalette.neutral500;
    FontWeight fontWeight = FontWeight.w500;

    final likeSlot = SocialScope.slotOf(context, SocialSlot.like);
    if (myReaction == null) {
      iconWidget = BrandSlotIcon.lucide(likeSlot, LucideIcons.thumbsUp, size: 17, color: WebPalette.neutral500);
    } else if (myReaction == 'like') {
      final accent = SocialScope.accentOf(context).text;
      iconWidget = BrandSlotIcon.lucide(likeSlot, LucideIcons.thumbsUp, size: 17, color: accent);
      label = 'Thích';
      textColor = accent;
      fontWeight = FontWeight.w600;
    } else {
      final (emoji, l, color) = switch (myReaction) {
        'love' => ('❤️', 'Yêu thích', WebPalette.danger400Xef4444),
        'haha' => ('😂', 'Haha', WebPalette.warning500),
        'wow' => ('😮', 'Wow', WebPalette.warning500),
        'sad' => ('😢', 'Buồn', WebPalette.warning500),
        'angry' => ('😡', 'Phẫn nộ', WebPalette.warning500Xea580c),
        _ => ('👍', 'Thích', SocialScope.accentOf(context).text),
      };
      iconWidget = Text(emoji, style: const TextStyle(fontSize: 16));
      label = l;
      textColor = color;
      fontWeight = FontWeight.w600;
    }

    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _toggleLike(),
        onLongPressStart: (details) => _showReactionPicker(context, details.globalPosition),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              iconWidget,
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: fontWeight,
                    color: textColor,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildActivityAvatarPreview(SocialUserRef author) {
    final avatarUrl = SocialUserAvatar.resolveAvatarUrl(author, service: SocialScope.of(context));
    if (avatarUrl.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: GestureDetector(
        onTap: () {
          InAppFileViewerScreen.open(
            context,
            fileName: '${author.name}.jpg',
            url: avatarUrl,
            contentType: 'image/jpeg',
          );
        },
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: AspectRatio(
            aspectRatio: 1,
            child: Image.network(
              avatarUrl,
              width: double.infinity,
              fit: BoxFit.cover,
              headers: SocialUserAvatar.authHeaders(service: SocialScope.of(context)),
              errorBuilder: (_, _, _) => Container(
                color: WebPalette.neutral100,
                alignment: Alignment.center,
                child: SocialUserAvatar(user: author, radius: 48),
              ),
              loadingBuilder: (_, child, progress) {
                if (progress == null) return child;
                return Container(
                  color: WebPalette.neutral100,
                  alignment: Alignment.center,
                  child: const SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final author = _post.author;
    // Nhật ký của khách (vùng Cá nhân): không ghim, báo cáo, hẹn giờ, chuyên mục; dòng phụ ghi quyền xem "Bạn bè" / "Chỉ mình tôi".
    final personal = SocialScope.of(context).personal;
    final authorTap = SocialScope.authorTapOf(context);
    final share = SocialScope.shareOf(context);
    final topic = personal ? null : (_post.topic ?? (_post.topics.isNotEmpty ? _post.topics.first : null));
    final cleanText = _stripHtml(_post.bodyHtml);
    final isLongText = cleanText.length > 250;
    final displayText = (!isLongText || _isExpanded)
        ? cleanText
        : '${cleanText.substring(0, 240)}...';


    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: WebPalette.neutral100),
        boxShadow: const [
          BoxShadow(
            color: Color(0x06000000),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: Avatar, Name, Unit, Time, Menu
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 10, 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                GestureDetector(
                  key: Key('socialAuthorAvatar_${_post.id}'),
                  onTap: authorTap == null ? null : () => authorTap(context, author),
                  child: SocialUserAvatar(
                    user: author,
                    radius: 20,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: GestureDetector(
                              key: Key('socialAuthorName_${_post.id}'),
                              onTap: authorTap == null ? null : () => authorTap(context, author),
                              child: Text(
                                author.name,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: WebPalette.neutral900,
                                ),
                              ),
                            ),
                          ),
                          if (_post.pinned) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: WebPalette.primary100Xfef3c7,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(LucideIcons.pin, size: 10, color: WebPalette.warning600Xd97706),
                                  SizedBox(width: 2),
                                  Text(
                                    'Đã ghim',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w600,
                                      color: WebPalette.warning600Xd97706,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        [
                          if (author.position != null && author.position!.isNotEmpty) author.position!,
                          if (author.unitName != null && author.unitName!.isNotEmpty) author.unitName!,
                          _formatTime(_post.publishedAt),
                          if (personal && _post.visibility != null) socialPersonalVisibilityLabel(_post.visibility!),
                        ].join(' · '),
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: WebPalette.neutral500,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  key: Key('socialPostMenuButton_${_post.id}'),
                  icon: BrandSlotIcon.lucide(SocialScope.slotOf(context, SocialSlot.more), LucideIcons.ellipsis, color: WebPalette.neutral400, size: 20),
                  splashRadius: 20,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: const BorderSide(color: WebPalette.neutral200),
                  ),
                  color: Colors.white,
                  elevation: 6,
                  offset: const Offset(0, 32),
                  onSelected: _handleMenuAction,
                  itemBuilder: (ctx) {
                    final items = <PopupMenuEntry<String>>[];

                    // 1. Xem chi tiết (luôn có)
                    items.add(_buildMenuItem(
                      value: 'detail',
                      icon: LucideIcons.eye,
                      title: 'Xem chi tiết',
                    ));

                    // 1b. Chia sẻ vào chat (Nhật ký của vùng Cá nhân).
                    if (share != null && _post.status != 'scheduled' && _post.status != 'pending') {
                      items.add(_buildMenuItem(
                        value: 'share',
                        icon: LucideIcons.forward,
                        slot: SocialScope.slotOf(context, SocialSlot.share),
                        title: 'Chia sẻ',
                      ));
                    }

                    // 2. Ghim bài viết (khi canPin)
                    if (_post.canPin && !personal) {
                      items.add(_buildMenuItem(
                        value: 'pin',
                        icon: LucideIcons.pin,
                        title: _post.pinned ? 'Bỏ ghim bài viết' : 'Ghim bài viết',
                      ));
                    }

                    // 3. Tắt/Bật tính năng bình luận (khi canToggleComments)
                    if (_post.canToggleComments) {
                      items.add(_buildMenuItem(
                        value: 'toggle_comments',
                        icon: _post.commentsDisabled
                            ? LucideIcons.messageCircle
                            : LucideIcons.messageSquareOff,
                        title: _post.commentsDisabled ? 'Bật tính năng bình luận' : 'Tắt tính năng bình luận',
                      ));
                    }

                    // 4. Sửa bài viết (khi canEdit và activity == null)
                    if (_post.canEdit && _post.activity == null) {
                      items.add(_buildMenuItem(
                        value: 'edit',
                        icon: LucideIcons.pencil,
                        title: 'Sửa bài viết',
                      ));
                    }

                    // 4b. Đăng ngay bài hẹn giờ (canPublishNow, tác giả)
                    if (_post.canPublishNow && _post.status == 'scheduled' && !personal) {
                      items.add(_buildMenuItem(
                        value: 'publish_now',
                        icon: LucideIcons.send,
                        title: 'Đăng ngay',
                      ));
                    }

                    // 5. Báo cáo vi phạm (khi canReport: xem được bài, không phải tác giả)
                    if (_post.canReport && !personal) {
                      items.add(_buildMenuItem(
                        value: 'report',
                        icon: LucideIcons.flag,
                        title: 'Báo cáo vi phạm',
                      ));
                    }

                    // 6. Xóa bài viết (khi canDelete)
                    if (_post.canDelete) {
                      items.add(_buildMenuItem(
                        value: 'delete',
                        icon: LucideIcons.trash2,
                        title: 'Xóa bài viết',
                        isDanger: true,
                      ));
                    }

                    return items;
                  },
                ),
              ],
            ),
          ),

          // Trạng thái bài chưa đăng: chờ duyệt, hẹn giờ, bị từ chối (web `PostStatusBadges`)
          if (_statusBadge() != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 4),
              child: _statusBadge(),
            ),

          // Topic / Category badge (if present)
          if (topic != null && topic.name.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(
                  color: WebPalette.neutral100,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  topic.name,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: WebPalette.neutral600,
                  ),
                ),
              ),
            ),

          // Title (if present)
          if (_post.title != null && _post.title!.trim().isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 2),
              child: Text(
                _post.title!.trim(),
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: WebPalette.neutral900,
                  height: 1.35,
                ),
              ),
            ),

          // Activity (e.g. "Phạm Viết Quân đã cập nhật ảnh đại diện")
          if (_post.activity != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  RichText(
                    text: TextSpan(
                      style: const TextStyle(
                        fontSize: 14.5,
                        color: WebPalette.neutral900,
                        height: 1.4,
                      ),
                      children: [
                        TextSpan(
                          text: author.name,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        TextSpan(
                          text: ' ${_post.activity!.label}',
                          style: const TextStyle(fontWeight: FontWeight.w500, color: WebPalette.neutral700),
                        ),
                      ],
                    ),
                  ),
                  if (_post.activity!.type == 'avatar.updated') _buildActivityAvatarPreview(author),
                ],
              ),
            ),

          // Post Body
          if (cleanText.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    displayText,
                    style: const TextStyle(
                      fontSize: 13.5,
                      color: WebPalette.neutral700,
                      height: 1.45,
                    ),
                  ),
                  if (isLongText)
                    GestureDetector(
                      onTap: () => setState(() => _isExpanded = !_isExpanded),
                      child: Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          _isExpanded ? 'Thu gọn' : 'Xem thêm',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: SocialScope.accentOf(context).text,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),

          // Image / Media attachments
          if (_post.attachments.isNotEmpty)
            _buildAttachmentsGrid(_post.attachments),

          // Reaction & Comments Summary Bar
          if (_post.reactionTotal > 0 || _post.commentCount > 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 6),
              child: Row(
                children: [
                  if (_post.reactionTotal > 0) ...[
                    _buildReactionBadge(),
                  ],
                  const Spacer(),
                  if (_post.commentCount > 0)
                    GestureDetector(
                      onTap: widget.onCommentTap,
                      child: Text(
                        '${_post.commentCount} bình luận',
                        style: const TextStyle(fontSize: 12, color: WebPalette.neutral500),
                      ),
                    ),
                ],
              ),
            ),

          const Divider(height: 1, thickness: 1, color: WebPalette.neutral100),

          // Actions Row: Thích | Bình luận | Lưu bài
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            child: Row(
              children: [
                _buildLikeButton(),
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: widget.onCommentTap,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          BrandSlotIcon.lucide(SocialScope.slotOf(context, SocialSlot.comment), LucideIcons.messageCircle, size: 17, color: WebPalette.neutral500),
                          const SizedBox(width: 6),
                          // Màn hẹp / chữ to: nhãn cắt "…" thay vì tràn.
                          const Flexible(
                            child: Text(
                              'Bình luận',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                color: WebPalette.neutral500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: _toggleBookmark,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          BrandSlotIcon.lucide(
                            SocialScope.slotOf(context, SocialSlot.bookmark),
                            LucideIcons.bookmark,
                            size: 18,
                            color: _post.bookmarked ? WebPalette.warning500 : WebPalette.neutral500,
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              _post.bookmarked ? 'Đã lưu' : 'Lưu bài',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: _post.bookmarked ? FontWeight.w600 : FontWeight.w500,
                                color: _post.bookmarked ? WebPalette.warning500 : WebPalette.neutral500,
                              ),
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
        ],
      ),
    );
  }

  String _resolveUrl(String? rawUrl) {
    if (rawUrl == null || rawUrl.isEmpty) return '';
    if (rawUrl.startsWith('http://') || rawUrl.startsWith('https://')) return rawUrl;
    final base = AuthProvider.authBaseUrl;
    final clean = rawUrl.startsWith('/') ? rawUrl : '/$rawUrl';
    return '$base$clean';
  }

  Map<String, String> _getHeaders() {
    final cookies = AuthProvider.instance?.cookies;
    if (cookies != null && cookies.isNotEmpty) {
      return {'cookie': cookies};
    }
    return const {};
  }

  Widget _buildAttachmentsGrid(List<SocialAttachment> attachments) {
    final videos = attachments.where((a) => a.isVideo && (a.url != null || a.posterUrl != null)).toList();
    final images = attachments.where((a) => a.isImage && a.url != null).toList();
    final files = attachments.where((a) => !a.isVideo && !a.isImage && a.url != null).toList();

    if (videos.isEmpty && images.isEmpty && files.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 1. Video Attachments
        if (videos.isNotEmpty)
          ...videos.map((v) => Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: SocialVideoPlayer(attachment: v),
              )),

        // 2. Image Attachments
        if (images.isNotEmpty) _buildImagesGrid(images),

        // 3. Document / File Attachments (PDF, Excel, Word, ZIP...)
        if (files.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 4),
            child: Column(
              children: files.map((f) {
                final fileUrl = _resolveUrl(f.url);
                final sizeKb = f.sizeBytes > 0 ? '${(f.sizeBytes / 1024).toStringAsFixed(1)} KB' : '';
                return Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: InkWell(
                    onTap: () => InAppFileViewerScreen.open(
                      context,
                      fileName: f.fileName,
                      url: fileUrl,
                      contentType: f.contentType,
                    ),
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                      decoration: BoxDecoration(
                        color: WebPalette.neutral50,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: WebPalette.neutral200),
                      ),
                      child: Row(
                        children: [
                          const Icon(LucideIcons.file, size: 18, color: WebPalette.info500),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  f.fileName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: WebPalette.neutral900,
                                  ),
                                ),
                                if (sizeKb.isNotEmpty)
                                  Text(
                                    sizeKb,
                                    style: const TextStyle(fontSize: 11, color: WebPalette.neutral500),
                                  ),
                              ],
                            ),
                          ),
                          const Icon(LucideIcons.eye, size: 17, color: WebPalette.neutral500),
                        ],
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
      ],
    );
  }

  void _openImageViewer(List<SocialAttachment> images, int initialIndex) {
    if (images.isEmpty) return;
    if (images.length == 1) {
      final img = images.first;
      InAppFileViewerScreen.open(
        context,
        fileName: img.fileName,
        url: _resolveUrl(img.url),
        contentType: img.contentType.isNotEmpty ? img.contentType : 'image/jpeg',
      );
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _SocialImageGalleryScreen(
          images: images,
          initialIndex: initialIndex,
          resolveUrl: _resolveUrl,
          headers: _getHeaders(),
        ),
      ),
    );
  }

  Widget _buildImagesGrid(List<SocialAttachment> images) {
    if (images.length == 1) {
      final imgUrl = _resolveUrl(images.first.url);
      return GestureDetector(
        onTap: () => _openImageViewer(images, 0),
        child: Container(
          margin: const EdgeInsets.only(top: 8),
          constraints: const BoxConstraints(maxHeight: 280),
          width: double.infinity,
          decoration: const BoxDecoration(
            color: WebPalette.neutral50,
          ),
          child: Image.network(
            imgUrl,
            fit: BoxFit.cover,
            headers: _getHeaders(),
            errorBuilder: (_, error, stackTrace) => Container(
              height: 180,
              color: WebPalette.neutral100,
              child: const Center(
                child: Icon(LucideIcons.imageOff, color: WebPalette.neutral400),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.only(top: 8),
      height: 180,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        itemCount: images.length,
        separatorBuilder: (_, index) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final imgUrl = _resolveUrl(images[index].url);
          return GestureDetector(
            onTap: () => _openImageViewer(images, index),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.network(
                imgUrl,
                width: 220,
                height: 180,
                fit: BoxFit.cover,
                headers: _getHeaders(),
                errorBuilder: (_, error, stackTrace) => Container(
                  width: 220,
                  color: WebPalette.neutral100,
                  child: const Icon(LucideIcons.imageOff, color: WebPalette.neutral400),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _SocialImageGalleryScreen extends StatefulWidget {
  final List<SocialAttachment> images;
  final int initialIndex;
  final String Function(String?) resolveUrl;
  final Map<String, String> headers;

  const _SocialImageGalleryScreen({
    required this.images,
    required this.initialIndex,
    required this.resolveUrl,
    required this.headers,
  });

  @override
  State<_SocialImageGalleryScreen> createState() => _SocialImageGalleryScreenState();
}

class _SocialImageGalleryScreenState extends State<_SocialImageGalleryScreen> {
  late final PageController _pageController;
  late int _currentIndex;
  bool _downloading = false;
  bool _zoomed = false;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex.clamp(0, widget.images.length - 1);
    _pageController = PageController(initialPage: _currentIndex);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _onZoomChanged(bool zoomed) {
    if (!mounted || zoomed == _zoomed) return;
    setState(() => _zoomed = zoomed);
  }

  Future<void> _downloadCurrent() async {
    if (_downloading) return;
    final img = widget.images[_currentIndex];
    setState(() => _downloading = true);
    await InAppFileViewerScreen.downloadAndShare(
      context,
      fileName: img.fileName,
      url: widget.resolveUrl(img.url),
    );
    if (mounted) setState(() => _downloading = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: WebPalette.neutral900,
      appBar: AppBar(
        backgroundColor: WebPalette.neutral900,
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        title: Text(
          '${_currentIndex + 1} / ${widget.images.length}',
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
        actions: [
          IconButton(
            tooltip: 'Tải về / Chia sẻ',
            onPressed: _downloading ? null : _downloadCurrent,
            icon: _downloading
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(LucideIcons.download),
          ),
        ],
      ),
      body: PageView.builder(
        controller: _pageController,
        physics: _zoomed ? const NeverScrollableScrollPhysics() : const PageScrollPhysics(),
        itemCount: widget.images.length,
        onPageChanged: (i) => setState(() {
          _currentIndex = i;
          _zoomed = false;
        }),
        itemBuilder: (_, idx) {
          final imgUrl = widget.resolveUrl(widget.images[idx].url);
          return ZoomableImage(
            key: ValueKey('social-gallery-${widget.images[idx].url}-$idx'),
            onZoomChanged: idx == _currentIndex ? _onZoomChanged : null,
            child: Image.network(
              imgUrl,
              fit: BoxFit.contain,
              headers: widget.headers,
              errorBuilder: (_, _, _) => const Icon(LucideIcons.imageOff, color: WebPalette.neutral400, size: 48),
            ),
          );
        },
      ),
    );
  }
}

/// Nhãn quyền xem ở vùng Cá nhân ERP Connect: `company` = "Bạn bè", `private` = "Chỉ mình tôi" (không có "Công ty").
String socialPersonalVisibilityLabel(String visibility) => visibility == 'private' ? 'Chỉ mình tôi' : 'Bạn bè';
