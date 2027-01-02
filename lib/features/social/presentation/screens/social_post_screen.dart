import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'package:flutter/material.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../data/models/social_models.dart';
import '../social_scope.dart';
import '../widgets/sheets/social_comments_sheet.dart';
import '../widgets/components/social_post_card.dart';

/// Một bài viết mở từ thông báo (web `/modules/social/posts/<id>[/comments/<id>]`): hiện bài, có link bình luận thì
/// mở luôn khung bình luận.
class SocialPostScreen extends StatefulWidget {
  final String postId;
  final bool openComments;

  const SocialPostScreen({super.key, required this.postId, this.openComments = false});

  @override
  State<SocialPostScreen> createState() => _SocialPostScreenState();
}

class _SocialPostScreenState extends State<SocialPostScreen> {
  SocialPost? _post;
  bool _loading = true;
  bool _commentsOpened = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final post = await SocialScope.read(context).getPost(widget.postId);
    if (!mounted) return;
    setState(() {
      _post = post;
      _loading = false;
    });
    if (post != null && widget.openComments && !_commentsOpened) {
      _commentsOpened = true;
      _openComments(post);
    }
  }

  void _openComments(SocialPost post) {
    showAppModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => SocialScope.wrap(context, SocialCommentsSheet(post: post, onCommentCountChanged: _load)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final post = _post;
    return Scaffold(
      // Nhật ký của khách (vùng Cá nhân): tiêu đề "Nhật ký".
      appBar: AppBar(title: Text(SocialScope.of(context).personal ? 'Nhật ký' : 'home_shell.nav.social'.tr())),
      body: _loading && post == null
          ? const Center(child: CircularProgressIndicator())
          : post == null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    // Nhật ký (vùng Cá nhân): bài đã xoá / không còn quyền xem (kể cả bài được chia sẻ vào chat).
                    child: Text(
                      SocialScope.of(context).personal ? 'Bài viết không còn xem được' : 'social.post_unavailable'.tr(),
                      key: const Key('socialPostGone'),
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    children: [
                      SocialPostCard(
                        key: ValueKey(post.id),
                        post: post,
                        onPostUpdated: _load,
                        onPostDeleted: () => Navigator.of(context).maybePop(),
                        onCommentTap: () => _openComments(post),
                      ),
                    ],
                  ),
                ),
    );
  }
}
