import 'package:flutter/material.dart';
import '../../../data/models/social_extra_models.dart';
import '../../../data/models/social_models.dart';
import '../../../data/services/social_service.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Hộp soạn bài (đăng mới) hoặc sửa bài.
///
/// [editing] khác null là chế độ sửa: nạp lại nội dung cũ rồi `PATCH /posts/:id`. Với bài bị từ chối đó là
/// "Sửa và gửi lại": máy chủ tự đưa bài về chờ duyệt (hoặc đăng luôn khi không còn cần duyệt). [groupId] đăng bài vào
/// nhóm (bài nhóm không có chuyên mục). [onSaved] nhận bài sau khi sửa.
class SocialCreatePostSheet extends StatefulWidget {
  final List<SocialTopic> topics;
  final VoidCallback? onPostCreated;
  final SocialPost? editing;
  final String? groupId;

  /// Loại bài mở sẵn khi đăng mới: `announcement` (thông báo).
  final String? initialKind;
  final void Function(SocialPost saved)? onSaved;

  const SocialCreatePostSheet({
    super.key,
    required this.topics,
    this.onPostCreated,
    this.editing,
    this.groupId,
    this.initialKind,
    this.onSaved,
  });

  @override
  State<SocialCreatePostSheet> createState() => _SocialCreatePostSheetState();
}

class _SocialCreatePostSheetState extends State<SocialCreatePostSheet> {
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _contentController = TextEditingController();
  String? _selectedTopicId;
  String _selectedKind = 'post'; // 'post' | 'announcement'
  bool _isSubmitting = false;
  String? _error;

  bool get _isEdit => widget.editing != null;
  bool get _isResubmit => widget.editing?.status == 'rejected';
  bool get _inGroup => (widget.groupId ?? widget.editing?.groupId) != null;

  String _originalText = '';
  String _originalTitle = '';
  String? _originalTopicId;
  bool _topicTouched = false;

  /// Bài gốc có định dạng (liên kết, in đậm, danh sách, ảnh nhúng...) mà ô chữ thuần không giữ được.
  bool _hasRichFormatting = false;

  @override
  void initState() {
    super.initState();
    final post = widget.editing;
    if (post != null) {
      _originalText = socialHtmlToPlain(post.bodyHtml);
      _originalTitle = post.title?.trim() ?? '';
      _originalTopicId = post.topic?.id ?? (post.topics.isNotEmpty ? post.topics.first.id : null);
      _titleController.text = _originalTitle;
      _contentController.text = _originalText;
      _selectedKind = post.kind == 'announcement' ? 'announcement' : 'post';
      _selectedTopicId = _originalTopicId;
      _hasRichFormatting = RegExp(r'<(a|strong|b|em|i|u|ul|ol|li|img|h[1-6]|blockquote|span)\b', caseSensitive: false)
          .hasMatch(post.bodyHtml);
    } else {
      if (widget.initialKind == 'announcement') _selectedKind = 'announcement';
      if (widget.topics.isNotEmpty && !_inGroup) _selectedTopicId = widget.topics.first.id;
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _contentController.dispose();
    super.dispose();
  }

  /// Sửa bài / gửi lại bài bị từ chối: chỉ gửi trường đã đổi (nội dung gốc có định dạng được giữ nếu không sửa chữ).
  Future<void> _submitEdit() async {
    final post = widget.editing!;
    final content = _contentController.text.trim();
    if (content.isEmpty) {
      setState(() => _error = 'Vui lòng nhập nội dung bài viết.');
      return;
    }
    final title = _titleController.text.trim();
    final patch = <String, dynamic>{};
    if (content != _originalText) patch['bodyHtml'] = socialPlainToHtml(content);
    if (title != _originalTitle) patch['title'] = title.isEmpty ? null : title;
    if (!_inGroup && _topicTouched && _selectedTopicId != _originalTopicId) {
      patch['topicIds'] = _selectedTopicId == null ? <String>[] : [_selectedTopicId];
    }
    setState(() {
      _isSubmitting = true;
      _error = null;
    });
    try {
      final saved = await SocialService().patchPost(post.id, patch);
      if (!mounted) return;
      final message = _isResubmit
          ? (saved.status == 'pending' ? 'Đã gửi lại, bài đang chờ duyệt.' : 'Đã gửi lại, bài đã được đăng.')
          : 'Đã cập nhật bài viết.';
      final messenger = ScaffoldMessenger.of(context);
      Navigator.pop(context);
      messenger.showSnackBar(SnackBar(content: Text(message)));
      widget.onSaved?.call(saved);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _error = SocialService.errorText(e, _isResubmit ? 'Không gửi lại được bài.' : 'Không lưu được bài viết.');
      });
    }
  }

  Future<void> _submit() async {
    if (_isEdit) {
      if (!_isSubmitting) await _submitEdit();
      return;
    }
    final content = _contentController.text.trim();
    if (content.isEmpty || _isSubmitting) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Vui lòng nhập nội dung bài viết.')),
      );
      return;
    }

    setState(() {
      _isSubmitting = true;
      _error = null;
    });
    final title = _titleController.text.trim();
    try {
      final newPost = await SocialService().createPostOrThrow(
        bodyHtml: socialPlainToHtml(content),
        title: title.isNotEmpty ? title : null,
        topicId: _selectedTopicId,
        kind: _selectedKind,
        groupId: widget.groupId,
      );
      if (!mounted) return;
      final message = switch (newPost.status) {
        'pending' => 'Bài viết đã gửi, đang chờ duyệt.',
        'scheduled' => 'Đã hẹn giờ đăng bài viết.',
        _ => 'Đã đăng bài viết thành công!',
      };
      final messenger = ScaffoldMessenger.of(context);
      Navigator.pop(context);
      messenger.showSnackBar(SnackBar(content: Text(message)));
      widget.onPostCreated?.call();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _error = SocialService.errorText(e, 'Không thể đăng bài viết. Vui lòng thử lại.');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      height: MediaQuery.of(context).size.height * 0.85,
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
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    _isResubmit ? 'Sửa và gửi lại' : (_isEdit ? 'Sửa bài viết' : 'Tạo bài viết mới'),
                    style: TextStyle(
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

          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_isResubmit && (widget.editing?.rejectReason ?? '').isNotEmpty) ...[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: WebPalette.danger50Xfef2f2,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: WebPalette.danger100Xfecaca),
                      ),
                      child: Text(
                        'Lý do từ chối: ${widget.editing!.rejectReason}',
                        style: const TextStyle(fontSize: 12.5, color: WebPalette.danger600Xb91c1c),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (_isEdit && _hasRichFormatting) ...[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: WebPalette.primary50,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: WebPalette.primary300Xfde68a),
                      ),
                      child: const Text(
                        'Bài có định dạng (liên kết, chữ đậm, danh sách...). Nếu sửa chữ ở đây, định dạng sẽ mất; '
                        'không sửa chữ thì giữ nguyên.',
                        style: TextStyle(fontSize: 12.5, color: WebPalette.warning800X92400e),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  // Kind selector (Bài viết vs Thông báo); sửa bài không đổi loại bài.
                  if (!_isEdit) Row(
                    children: [
                      ChoiceChip(
                        label: const Text('Bài viết'),
                        selected: _selectedKind == 'post',
                        onSelected: (selected) {
                          if (selected) setState(() => _selectedKind = 'post');
                        },
                        selectedColor: WebPalette.neutral100Xeff6ff,
                        labelStyle: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: _selectedKind == 'post' ? WebPalette.info500 : WebPalette.neutral500,
                        ),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: const Text('Thông báo'),
                        selected: _selectedKind == 'announcement',
                        onSelected: (selected) {
                          if (selected) setState(() => _selectedKind = 'announcement');
                        },
                        selectedColor: WebPalette.primary100Xfef3c7,
                        labelStyle: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: _selectedKind == 'announcement' ? WebPalette.warning600Xd97706 : WebPalette.neutral500,
                        ),
                      ),
                    ],
                  ),

                  if (!_isEdit) const SizedBox(height: 14),

                  // Topic selector (bài nhóm không có chuyên mục)
                  if (widget.topics.isNotEmpty && !_inGroup) ...[
                    const Text(
                      'Chuyên mục',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: WebPalette.neutral600),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: WebPalette.neutral50,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: WebPalette.neutral200),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          value: widget.topics.any((t) => t.id == _selectedTopicId) ? _selectedTopicId : null,
                          isExpanded: true,
                          hint: const Text('Chọn chuyên mục', style: TextStyle(fontSize: 13)),
                          items: widget.topics.map((t) {
                            return DropdownMenuItem<String>(
                              value: t.id,
                              child: Text(t.name, style: const TextStyle(fontSize: 13)),
                            );
                          }).toList(),
                          onChanged: (val) => setState(() {
                            _selectedTopicId = val;
                            _topicTouched = true;
                          }),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],

                  // Title input (optional)
                  const Text(
                    'Tiêu đề (tuỳ chọn)',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: WebPalette.neutral600),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _titleController,
                    decoration: InputDecoration(
                      hintText: 'Nhập tiêu đề...',
                      hintStyle: const TextStyle(fontSize: 13, color: WebPalette.neutral400),
                      filled: true,
                      fillColor: WebPalette.neutral50,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: WebPalette.neutral200),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: WebPalette.neutral200),
                      ),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      isDense: true,
                    ),
                    style: const TextStyle(fontSize: 13.5),
                  ),

                  const SizedBox(height: 14),

                  // Content input (required)
                  const Text(
                    'Nội dung bài viết *',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: WebPalette.neutral600),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _contentController,
                    maxLines: 7,
                    decoration: InputDecoration(
                      hintText: 'Bạn muốn chia sẻ điều gì với đồng nghiệp?...',
                      hintStyle: const TextStyle(fontSize: 13, color: WebPalette.neutral400),
                      filled: true,
                      fillColor: WebPalette.neutral50,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: WebPalette.neutral200),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: WebPalette.neutral200),
                      ),
                      contentPadding: const EdgeInsets.all(14),
                    ),
                    style: const TextStyle(fontSize: 13.5, height: 1.4),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 10),
                    Text(_error!, style: const TextStyle(fontSize: 12.5, color: WebPalette.danger500)),
                  ],
                ],
              ),
            ),
          ),

          // Bottom Action Bar
          Container(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: WebPalette.neutral100)),
            ),
            child: SafeArea(
              child: SizedBox(
                width: double.infinity,
                height: 44,
                child: ElevatedButton(
                  onPressed: _isSubmitting ? null : _submit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: WebPalette.info500,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    elevation: 0,
                  ),
                  child: _isSubmitting
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : Text(
                          _isResubmit ? 'Gửi lại để duyệt' : (_isEdit ? 'Lưu thay đổi' : 'Đăng bài ngay'),
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                        ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

