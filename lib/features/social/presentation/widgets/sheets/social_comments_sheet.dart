import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import '../../../../../core/utils/user_resolver.dart';
import '../../../data/models/social_models.dart';
import '../../social_scope.dart';
import '../../../../auth/presentation/providers/auth_provider.dart';
import '../components/social_user_avatar.dart';
import 'social_report_dialog.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class SocialCommentsSheet extends StatefulWidget {
  final SocialPost post;
  final VoidCallback? onCommentCountChanged;

  const SocialCommentsSheet({
    super.key,
    required this.post,
    this.onCommentCountChanged,
  });

  @override
  State<SocialCommentsSheet> createState() => _SocialCommentsSheetState();
}

class _SocialCommentsSheetState extends State<SocialCommentsSheet> {
  final List<SocialComment> _comments = [];
  bool _isLoading = true;
  bool _isSending = false;
  SocialComment? _replyingTo;
  final TextEditingController _textController = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  final ScrollController _scrollController = ScrollController();
  OverlayEntry? _reactionOverlay;

  // @mention state (đồng bộ web comment-section.tsx)
  final List<SocialUserRef> _selectedMentions = [];
  ({String query, int start})? _activeMention;
  int? _dismissedMentionStart;
  List<SocialUserRef> _mentionSuggestions = [];
  bool _mentionLoading = false;
  Timer? _mentionDebounce;
  int _mentionRequestSeq = 0;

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
    _scrollController.addListener(_dismissReactionOverlay);
    _textController.addListener(_onComposerChanged);
    UserResolver.changeNotifier.addListener(_onUsersResolved);
    UserResolver.ensureLoaded();
    _loadComments();
  }

  @override
  void dispose() {
    _mentionDebounce?.cancel();
    UserResolver.changeNotifier.removeListener(_onUsersResolved);
    _textController.removeListener(_onComposerChanged);
    _dismissReactionOverlay();
    _scrollController.dispose();
    _textController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _onUsersResolved() {
    if (mounted) setState(() {});
  }

  void _onComposerChanged() {
    final text = _textController.text;
    final selection = _textController.selection;
    final caret = selection.isValid && selection.baseOffset >= 0 ? selection.baseOffset : text.length;
    final found = activeSocialMentionQuery(text, caret);

    if (found == null || isSocialMentionComplete(found.query, _selectedMentions)) {
      _mentionDebounce?.cancel();
      if (_activeMention != null || _mentionSuggestions.isNotEmpty || _mentionLoading) {
        setState(() {
          _activeMention = null;
          _mentionSuggestions = [];
          _mentionLoading = false;
        });
      }
      if (found == null) _dismissedMentionStart = null;
      return;
    }

    if (_dismissedMentionStart != null && _dismissedMentionStart == found.start) {
      return;
    }
    _dismissedMentionStart = null;

    final prevQuery = _activeMention?.query;
    setState(() {
      _activeMention = found;
    });

    if (prevQuery == found.query && (_mentionSuggestions.isNotEmpty || _mentionLoading)) {
      return;
    }

    _mentionDebounce?.cancel();
    setState(() => _mentionLoading = true);
    final reqSeq = ++_mentionRequestSeq;
    _mentionDebounce = Timer(const Duration(milliseconds: 200), () async {
      final results = await SocialScope.read(context).searchPeople(query: found.query, limit: 12);
      if (!mounted || reqSeq != _mentionRequestSeq) return;
      setState(() {
        _mentionSuggestions = results;
        _mentionLoading = false;
      });
    });
  }

  void _pickMention(SocialUserRef user) {
    final mention = _activeMention;
    if (mention == null) return;
    final text = _textController.text;
    final selection = _textController.selection;
    final caret = selection.isValid && selection.baseOffset >= 0 ? selection.baseOffset : text.length;
    final safeStart = mention.start.clamp(0, text.length);
    final safeCaret = caret.clamp(safeStart, text.length);
    final insert = '@${user.name} ';
    final nextText = '${text.substring(0, safeStart)}$insert${text.substring(safeCaret)}';
    final nextCaret = safeStart + insert.length;

    if (!_selectedMentions.any((m) => m.id == user.id)) {
      _selectedMentions.add(user);
    }
    _mentionDebounce?.cancel();
    setState(() {
      _activeMention = null;
      _mentionSuggestions = [];
      _mentionLoading = false;
    });
    _textController.value = TextEditingValue(
      text: nextText,
      selection: TextSelection.collapsed(offset: nextCaret),
    );
    _focusNode.requestFocus();
  }

  void _startReply(SocialComment comment) {
    final prevAuthor = _replyingTo?.author;
    final author = comment.author;
    var currentText = _textController.text;

    if (prevAuthor != null && prevAuthor.id != author.id && prevAuthor.name.isNotEmpty) {
      final prevTagWithSpace = '@${prevAuthor.name} ';
      final prevTag = '@${prevAuthor.name}';
      if (currentText.startsWith(prevTagWithSpace)) {
        currentText = currentText.substring(prevTagWithSpace.length);
      } else if (currentText == prevTag) {
        currentText = '';
      }
    }

    String nextText = currentText;
    if (author.id.isNotEmpty && author.name.isNotEmpty) {
      if (!_selectedMentions.any((m) => m.id == author.id)) {
        _selectedMentions.add(author);
      }
      final tag = '@${author.name}';
      if (!currentText.contains(tag)) {
        nextText = currentText.isEmpty ? '$tag ' : '$tag $currentText';
      }
    }

    _mentionDebounce?.cancel();
    setState(() {
      _replyingTo = comment;
      _activeMention = null;
      _mentionSuggestions = [];
      _mentionLoading = false;
    });

    if (nextText != _textController.text) {
      _textController.value = TextEditingValue(
        text: nextText,
        selection: TextSelection.collapsed(offset: nextText.length),
      );
    }
    _focusNode.requestFocus();
  }

  void _cancelReply() {
    final prevAuthor = _replyingTo?.author;
    if (prevAuthor != null && prevAuthor.name.isNotEmpty) {
      final trimmed = _textController.text.trim();
      if (trimmed == '@${prevAuthor.name}') {
        _textController.clear();
      }
    }
    setState(() => _replyingTo = null);
  }

  void _dismissReactionOverlay() {
    _reactionOverlay?.remove();
    _reactionOverlay = null;
  }

  void _showReactionPicker(BuildContext context, Offset tapPosition, SocialComment comment) {
    _dismissReactionOverlay();

    final overlayState = Overlay.of(context);
    final screenSize = MediaQuery.of(context).size;

    const pickerWidth = 248.0;
    const pickerHeight = 46.0;

    // Position floating above the tap position
    double top = tapPosition.dy - pickerHeight - 12;
    if (top < MediaQuery.of(context).padding.top + 20) {
      top = tapPosition.dy + 24; // Fallback below if too high
    }

    final left = (tapPosition.dx - 32).clamp(12.0, screenSize.width - pickerWidth - 12.0);

    _reactionOverlay = OverlayEntry(
      builder: (ctx) {
        return Stack(
          children: [
            // Barrier dismiss on tap outside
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
                        final isSelected = comment.myReaction == r.$1;
                        return GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            _dismissReactionOverlay();
                            _toggleReaction(comment, r.$1);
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

  Future<void> _loadComments() async {
    setState(() => _isLoading = true);
    final list = await SocialScope.read(context).getComments(widget.post.id);

    // Automatically load nested replies for comments with replyCount > 0
    final enriched = await Future.wait(list.map((c) async {
      if (c.replyCount > 0) {
        final replies = await SocialScope.read(context).getComments(widget.post.id, parentId: c.id);
        return c.copyWith(replies: replies);
      }
      return c;
    }));

    if (mounted) {
      setState(() {
        _comments.clear();
        _comments.addAll(enriched);
        _isLoading = false;
      });
    }
  }

  Future<void> _sendComment() async {
    final text = _textController.text.trim();
    if (text.isEmpty || _isSending) return;

    setState(() => _isSending = true);
    final encoded = encodeSocialMentions(text, _selectedMentions);
    final parentId = _replyingTo != null ? (_replyingTo!.parentId ?? _replyingTo!.id) : null;
    final newComment = await SocialScope.read(context).createComment(
      widget.post.id,
      encoded.body,
      parentId: parentId,
      mentionUserIds: encoded.userIds,
    );

    if (mounted) {
      if (newComment != null) {
        final hydrated = newComment.mentions.isEmpty && encoded.userIds.isNotEmpty
            ? newComment.copyWith(
                mentions: _selectedMentions.where((m) => encoded.userIds.contains(m.id)).toList(),
              )
            : newComment;
        setState(() {
          if (parentId != null) {
            final parentIdx = _comments.indexWhere((c) => c.id == parentId);
            if (parentIdx != -1) {
              final parent = _comments[parentIdx];
              final updatedReplies = [...parent.replies, hydrated];
              _comments[parentIdx] = parent.copyWith(
                replies: updatedReplies,
                replyCount: parent.replyCount + 1,
              );
            } else {
              _comments.add(hydrated);
            }
          } else {
            _comments.add(hydrated);
          }
          _textController.clear();
          _selectedMentions.clear();
          _activeMention = null;
          _mentionSuggestions = [];
          _replyingTo = null;
        });
        widget.onCommentCountChanged?.call();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Không thể gửi bình luận. Vui lòng thử lại.')),
        );
      }
      setState(() => _isSending = false);
    }
  }

  Future<void> _toggleReaction(SocialComment comment, [String? reactionType]) async {
    final oldReaction = comment.myReaction;
    String? newType;

    if (reactionType != null) {
      newType = oldReaction == reactionType ? null : reactionType;
    } else {
      newType = oldReaction != null ? null : 'like';
    }

    if (oldReaction == newType) return;

    // Optimistic update
    final newCounts = Map<String, int>.from(comment.reactionCounts);
    int newTotal = comment.reactionTotal;

    if (oldReaction != null) {
      final cur = newCounts[oldReaction] ?? 1;
      if (cur <= 1) {
        newCounts.remove(oldReaction);
      } else {
        newCounts[oldReaction] = cur - 1;
      }
      newTotal = newTotal > 0 ? newTotal - 1 : 0;
    }

    if (newType != null) {
      newCounts[newType] = (newCounts[newType] ?? 0) + 1;
      newTotal += 1;
    }

    final updated = comment.copyWith(
      myReaction: newType,
      clearMyReaction: newType == null,
      reactionCounts: newCounts,
      reactionTotal: newTotal,
    );

    setState(() {
      _updateCommentInList(updated);
    });

    await SocialScope.read(context).setCommentReaction(comment.id, newType);
  }

  void _updateCommentInList(SocialComment updated) {
    if (updated.parentId == null) {
      final idx = _comments.indexWhere((c) => c.id == updated.id);
      if (idx != -1) _comments[idx] = updated;
    } else {
      for (int i = 0; i < _comments.length; i++) {
        final parent = _comments[i];
        final replyIdx = parent.replies.indexWhere((r) => r.id == updated.id);
        if (replyIdx != -1) {
          final newReplies = [...parent.replies];
          newReplies[replyIdx] = updated;
          _comments[i] = parent.copyWith(replies: newReplies);
          break;
        }
      }
    }
  }

  /// Báo cáo được bình luận của người khác (máy chủ từ chối bình luận của chính mình).
  bool _canReportComment(SocialComment comment) {
    // Nhật ký của khách (vùng Cá nhân): không có báo cáo vi phạm.
    if (SocialScope.read(context).personal) return false;
    final me = AuthProvider.instance?.userId;
    return comment.id.isNotEmpty && comment.author.id.isNotEmpty && comment.author.id != me;
  }

  Future<void> _deleteComment(SocialComment comment) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xác nhận xoá'),
        content: const Text('Bạn có chắc muốn xoá bình luận này không?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Huỷ')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Xoá', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (confirm == true && mounted) {
      final success = await SocialScope.read(context).deleteComment(comment.id);
      if (success && mounted) {
        setState(() {
          if (comment.parentId == null) {
            _comments.removeWhere((c) => c.id == comment.id);
          } else {
            for (int i = 0; i < _comments.length; i++) {
              final parent = _comments[i];
              if (parent.replies.any((r) => r.id == comment.id)) {
                final newReplies = parent.replies.where((r) => r.id != comment.id).toList();
                _comments[i] = parent.copyWith(
                  replies: newReplies,
                  replyCount: (parent.replyCount > 0 ? parent.replyCount - 1 : 0),
                );
                break;
              }
            }
          }
        });
        widget.onCommentCountChanged?.call();
      }
    }
  }

  String _formatTime(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inSeconds < 60) return 'Vừa xong';
    if (diff.inMinutes < 60) return '${diff.inMinutes}p';
    if (diff.inHours < 24) return '${diff.inHours}h';
    return '${dt.day}/${dt.month}';
  }

  String _stripHtml(String html) {
    return html
        .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'<[^>]*>', multiLine: true, caseSensitive: false), '')
        .trim();
  }

  String _reactionEmoji(String? type) {
    switch (type) {
      case 'love':
        return '❤️';
      case 'haha':
        return '😂';
      case 'wow':
        return '😮';
      case 'sad':
        return '😢';
      case 'angry':
        return '😡';
      case 'like':
      default:
        return '👍';
    }
  }

  String _topReactionEmoji(Map<String, int> counts) {
    if (counts.isEmpty) return '👍';
    String topKey = 'like';
    int maxCount = -1;
    counts.forEach((k, v) {
      if (v > maxCount) {
        maxCount = v;
      }
    });
    return _reactionEmoji(topKey);
  }

  Widget _buildCommentBody(String cleanBody, List<SocialUserRef> mentions) {
    final parts = parseSocialCommentBody(cleanBody, mentions);
    if (parts.isEmpty) return const SizedBox.shrink();
    // Text.rich (không RichText): theo font của app (DefaultTextStyle), chữ to của người dùng.
    return Text.rich(
      TextSpan(
        style: const TextStyle(
          fontSize: 13.5,
          color: WebPalette.neutral800,
          height: 1.35,
        ),
        children: parts.map((p) {
          if (p.isMention) {
            return TextSpan(
              text: p.text,
              style: TextStyle(
                color: SocialScope.accentOf(context).text,
                fontWeight: FontWeight.w600,
              ),
            );
          }
          return TextSpan(text: p.text);
        }).toList(),
      ),
    );
  }

  Widget _buildMentionSuggestionsPanel() {
    return Container(
      constraints: const BoxConstraints(maxHeight: 200),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: WebPalette.neutral200)),
        boxShadow: [
          BoxShadow(
            color: WebPalette.neutral900A14,
            blurRadius: 10,
            offset: Offset(0, -3),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 8, 4),
            child: Row(
              children: [
                Icon(LucideIcons.atSign, size: 14, color: SocialScope.accentOf(context).text),
                const SizedBox(width: 6),
                const Expanded(
                  child: Text(
                    'Nhắc tên đồng nghiệp',
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: WebPalette.neutral500),
                  ),
                ),
                InkWell(
                  onTap: () {
                    setState(() {
                      _dismissedMentionStart = _activeMention?.start;
                      _activeMention = null;
                      _mentionSuggestions = [];
                      _mentionLoading = false;
                    });
                  },
                  borderRadius: BorderRadius.circular(12),
                  child: const Padding(
                    padding: EdgeInsets.all(4),
                    child: Icon(LucideIcons.x, size: 16, color: WebPalette.neutral500),
                  ),
                ),
              ],
            ),
          ),
          if (_mentionLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 14),
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else if (_mentionSuggestions.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text(
                'Không tìm thấy tài khoản phù hợp',
                style: TextStyle(fontSize: 12.5, color: WebPalette.neutral400),
              ),
            )
          else
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.only(bottom: 6),
                itemCount: _mentionSuggestions.length,
                separatorBuilder: (_, _) => const Divider(height: 1, indent: 52, color: WebPalette.neutral100),
                itemBuilder: (_, idx) {
                  final u = _mentionSuggestions[idx];
                  final sub = [
                    if (u.position != null && u.position!.isNotEmpty) u.position!,
                    if (u.unitName != null && u.unitName!.isNotEmpty) u.unitName!,
                  ].join(' · ');
                  return InkWell(
                    onTap: () => _pickMention(u),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                      child: Row(
                        children: [
                          SocialUserAvatar(user: u, radius: 15),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  u.name,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: WebPalette.neutral900,
                                  ),
                                ),
                                if (sub.isNotEmpty)
                                  Text(
                                    sub,
                                    style: const TextStyle(fontSize: 11, color: WebPalette.neutral500),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildCommentRow(SocialComment comment, {bool isReply = false}) {
    final cleanBody = _stripHtml(comment.contentHtml);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SocialUserAvatar(
          user: comment.author,
          radius: isReply ? 14 : 17,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Bubble
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
                decoration: BoxDecoration(
                  color: WebPalette.neutral100,
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Tên dài / màn hẹp: cắt "…" thay vì tràn (giờ luôn còn chỗ).
                        Flexible(
                          child: Text(
                            comment.author.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.bold,
                              color: WebPalette.neutral900,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '· ${_formatTime(comment.publishedAt)}',
                          style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral400),
                        ),
                      ],
                    ),
                    if (cleanBody.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      _buildCommentBody(cleanBody, comment.mentions),
                    ],
                  ],
                ),
              ),

              // Action row below bubble
              Padding(
                padding: const EdgeInsets.only(left: 4, top: 4),
                child: Row(
                  children: [
                    // Reaction button (outline thumb when unreacted, emoji when reacted)
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _toggleReaction(comment),
                      onLongPressStart: (details) => _showReactionPicker(context, details.globalPosition, comment),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                        child: comment.myReaction != null
                            ? Text(
                                _reactionEmoji(comment.myReaction),
                                style: const TextStyle(fontSize: 14),
                              )
                            : BrandSlotIcon.lucide(SocialScope.slotOf(context, SocialSlot.like), LucideIcons.thumbsUp, size: 14, color: WebPalette.neutral500),
                      ),
                    ),
                    const SizedBox(width: 10),
                    // Reply Button (màn hẹp / chữ to: co lại, cắt "…")
                    Flexible(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => _startReply(comment),
                        child: Padding(
                          padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                          child: Text(
                            'Trả lời',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: SocialScope.accentOf(context).text,
                            ),
                          ),
                        ),
                      ),
                    ),
                    // Reaction Summary Badge
                    if (comment.reactionTotal > 0) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: WebPalette.neutral200),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x06000000),
                              blurRadius: 4,
                              offset: Offset(0, 1),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _topReactionEmoji(comment.reactionCounts),
                              style: const TextStyle(fontSize: 11),
                            ),
                            const SizedBox(width: 3),
                            Text(
                              '${comment.reactionTotal}',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: WebPalette.neutral700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    if (_canReportComment(comment) || comment.canDelete) const Spacer(),
                    if (_canReportComment(comment))
                      GestureDetector(
                        onTap: () => showSocialReportDialog(context, targetType: 'comment', targetId: comment.id),
                        child: const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                          child: Text(
                            'Báo cáo',
                            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w500, color: WebPalette.neutral500),
                          ),
                        ),
                      ),
                    if (comment.canDelete) ...[
                      GestureDetector(
                        onTap: () => _deleteComment(comment),
                        child: const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                          child: Text(
                            'Xoá',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w500,
                              color: Colors.red,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCommentThread(SocialComment comment) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildCommentRow(comment),
        if (comment.replies.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(left: 14, top: 6),
            child: Column(
              children: comment.replies.map((reply) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // L-shaped branch connector
                      Container(
                        width: 16,
                        height: 20,
                        margin: const EdgeInsets.only(right: 8, top: 2),
                        decoration: const BoxDecoration(
                          border: Border(
                            left: BorderSide(color: WebPalette.neutral300, width: 1.5),
                            bottom: BorderSide(color: WebPalette.neutral300, width: 1.5),
                          ),
                          borderRadius: BorderRadius.only(bottomLeft: Radius.circular(8)),
                        ),
                      ),
                      Expanded(child: _buildCommentRow(reply, isReply: true)),
                    ],
                  ),
                );
              }).toList(),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      height: MediaQuery.of(context).size.height * 0.78,
      padding: EdgeInsets.only(bottom: bottomInset),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        children: [
          // Drag handle
          Container(
            margin: const EdgeInsets.symmetric(vertical: 10),
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: WebPalette.neutral300,
              borderRadius: BorderRadius.circular(2),
            ),
          ),

          // Header
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    'Bình luận (${_comments.length})',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: WebPalette.neutral900,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(LucideIcons.x, size: 20, color: WebPalette.neutral500),
                  onPressed: () => Navigator.pop(context),
                  splashRadius: 20,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: WebPalette.neutral100),

          // Comments List
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _comments.isEmpty
                    ? const Center(
                        child: Text(
                          'Chưa có bình luận nào.\nHãy là người đầu tiên bình luận!',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: WebPalette.neutral400, fontSize: 13.5),
                        ),
                      )
                    : ListView.separated(
                        controller: _scrollController,
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        itemCount: _comments.length,
                        separatorBuilder: (_, index) => const SizedBox(height: 14),
                        itemBuilder: (context, index) {
                          final c = _comments[index];
                          return _buildCommentThread(c);
                        },
                      ),
          ),

          // Mention suggestion panel (above reply banner & input bar)
          if (_activeMention != null) _buildMentionSuggestionsPanel(),

          // Active reply banner (if replying to someone)
          if (_replyingTo != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              color: SocialScope.accentOf(context).soft,
              child: Row(
                children: [
                  Icon(LucideIcons.reply, size: 16, color: SocialScope.accentOf(context).onSoft),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Đang trả lời ${_replyingTo!.author.name}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: SocialScope.accentOf(context).onSoft,
                      ),
                    ),
                  ),
                  GestureDetector(
                    onTap: _cancelReply,
                    child: const Icon(LucideIcons.x, size: 16, color: WebPalette.neutral500),
                  ),
                ],
              ),
            ),

          // Bottom Input Bar
          Container(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: WebPalette.neutral100)),
            ),
            child: SafeArea(
              child: TextFieldTapRegion(child: Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      decoration: BoxDecoration(
                        color: WebPalette.neutral50,
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(color: WebPalette.neutral200),
                      ),
                      child: TextField(
                        controller: _textController,
                        focusNode: _focusNode,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _sendComment(),
                        decoration: InputDecoration(
                          hintText: _replyingTo != null
                              ? 'Trả lời ${_replyingTo!.author.name}...'
                              : 'Viết bình luận...',
                          hintStyle: const TextStyle(fontSize: 13, color: WebPalette.neutral400),
                          border: InputBorder.none,
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(vertical: 10),
                        ),
                        style: const TextStyle(fontSize: 13.5),
                        minLines: 1,
                        maxLines: 4,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  InkWell(
                    onTap: _isSending ? null : _sendComment,
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      key: const Key('socialCommentSend'),
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: _isSending ? WebPalette.neutral400 : SocialScope.accentOf(context).fill,
                        shape: BoxShape.circle,
                      ),
                      child: _isSending
                          ? const Center(
                              child: SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              ),
                            )
                          : BrandSlotIcon.lucide(SocialScope.slotOf(context, SocialSlot.send), LucideIcons.send, color: SocialScope.accentOf(context).onFill, size: 18),
                    ),
                  ),
                ],
              )),
            ),
          ),
        ],
      ),
    );
  }
}
