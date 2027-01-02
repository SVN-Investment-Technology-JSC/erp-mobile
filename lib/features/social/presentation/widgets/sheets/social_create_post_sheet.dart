import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../../data/models/social_extra_models.dart';
import '../../../data/models/social_models.dart';
import '../../../data/services/social_service.dart';
import '../../../data/services/social_upload.dart';
import '../../social_scope.dart';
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

  /// Chọn ảnh (nhiều) / một video từ máy cho Nhật ký của khách; thay được trong test.
  static Future<List<XFile>> Function({required bool video}) pickMedia = _pickFromGallery;

  static Future<List<XFile>> _pickFromGallery({required bool video}) async {
    final picker = ImagePicker();
    if (video) {
      final v = await picker.pickVideo(source: ImageSource.gallery);
      return v == null ? const [] : [v];
    }
    return picker.pickMultiImage(imageQuality: 88, limit: 10);
  }

  @override
  State<SocialCreatePostSheet> createState() => _SocialCreatePostSheetState();
}

/// Ảnh / video đã chọn ở ô soạn Nhật ký: đang tải ([progress]), xong ([attachment]) hoặc lỗi ([error]).
class _PickedMedia {
  _PickedMedia(this.file, {required this.video});
  final XFile file;
  final bool video;
  double progress = 0;
  SocialAttachment? attachment;
  String? error;
  bool get busy => attachment == null && error == null;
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

  /// Nhật ký của khách (vùng Cá nhân): không loại bài / chuyên mục / tiêu đề; chọn người xem "Bạn bè" / "Chỉ mình tôi"; kèm ảnh, video.
  late final bool _personal = SocialScope.read(context).personal;
  String _visibility = 'company';
  String _originalVisibility = 'company';
  final List<_PickedMedia> _media = [];
  bool get _mediaBusy => _media.any((m) => m.busy);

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
      _visibility = _originalVisibility = post.visibility == 'private' ? 'private' : 'company';
      _hasRichFormatting = RegExp(r'<(a|strong|b|em|i|u|ul|ol|li|img|h[1-6]|blockquote|span)\b', caseSensitive: false)
          .hasMatch(post.bodyHtml);
    } else {
      if (widget.initialKind == 'announcement') _selectedKind = 'announcement';
      if (widget.topics.isNotEmpty && !_inGroup) _selectedTopicId = widget.topics.first.id;
    }
  }

  @override
  void dispose() {
    // Đóng ô soạn khi chưa đăng: bỏ tệp đã tải mà chưa gắn bài (máy chủ cũng tự dọn sau 24 giờ).
    if (!_posted) {
      final service = _service;
      for (final m in _media) {
        final id = m.attachment?.id;
        if (id != null && service != null) unawaited(service.discardAttachment(id));
      }
    }
    _titleController.dispose();
    _contentController.dispose();
    super.dispose();
  }

  bool _posted = false;
  SocialService? _service;

  Future<void> _pickMedia({required bool video}) async {
    final service = _service ??= SocialScope.read(context);
    final files = await SocialCreatePostSheet.pickMedia(video: video);
    if (!mounted || files.isEmpty) return;
    final picked = [for (final f in files.take(10 - _media.length)) _PickedMedia(f, video: video)];
    setState(() => _media.addAll(picked));
    for (final m in picked) {
      unawaited(() async {
        try {
          final a = await uploadSocialFile(
            service,
            path: m.file.path,
            fileName: m.file.name,
            mimeType: m.file.mimeType,
            onProgress: (v) {
              if (mounted) setState(() => m.progress = v);
            },
          );
          if (mounted) setState(() => m.attachment = a);
        } catch (e) {
          if (mounted) setState(() => m.error = e is StateError ? e.message : SocialService.errorText(e, 'Không tải được tệp.'));
        }
      }());
    }
  }

  void _removeMedia(_PickedMedia m) {
    final id = m.attachment?.id;
    setState(() => _media.remove(m));
    if (id != null) unawaited((_service ?? SocialScope.read(context)).discardAttachment(id));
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
    if (_personal && _visibility != _originalVisibility) patch['visibility'] = _visibility;
    setState(() {
      _isSubmitting = true;
      _error = null;
    });
    try {
      final saved = await SocialScope.read(context).patchPost(post.id, patch);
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
    final readyMedia = [for (final m in _media) ?m.attachment?.id];
    if (_isSubmitting || _mediaBusy) return;
    if (content.isEmpty && (!_personal || readyMedia.isEmpty)) {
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
      final newPost = _personal
          ? await SocialScope.read(context).createPostOrThrow(
              bodyHtml: content.isEmpty ? '' : socialPlainToHtml(content),
              kind: 'post',
              visibility: _visibility,
              attachmentIds: readyMedia,
            )
          : await SocialScope.read(context).createPostOrThrow(
              bodyHtml: socialPlainToHtml(content),
              title: title.isNotEmpty ? title : null,
              topicId: _selectedTopicId,
              kind: _selectedKind,
              groupId: widget.groupId,
            );
      _posted = true;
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
    if (_personal) return _buildPersonal(context);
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
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    elevation: 0,
                  ),
                  child: _isSubmitting
                      ? SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Theme.of(context).colorScheme.onPrimary),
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


  /// Ô soạn Nhật ký (vùng Cá nhân, như Zalo): chọn người xem, ô "Bạn đang nghĩ gì?", ảnh/video đã chọn, nút Ảnh · Video, nút Đăng.
  Widget _buildPersonal(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    // Màu nhấn của vỏ khách / doanh nghiệp (không phải xanh của Mạng nội bộ).
    final accent = SocialScope.accentOf(context);
    // Nhật ký của nhân viên: "Nhật ký cá nhân · Bạn bè" để khỏi nhầm với Mạng nội bộ của công ty (web `personalTitle`).
    final personalTitle = SocialScope.personalTitleOf(context);
    Widget audience(String value, String slotKey, IconData icon, String label) {
      final on = _visibility == value;
      return ChoiceChip(
        key: Key('socialAudience_$value'),
        avatar: BrandSlotIcon.lucide(SocialScope.slotOf(context, slotKey), icon, size: 15, color: on ? accent.onSoft : WebPalette.neutral600),
        label: Text(label),
        selected: on,
        showCheckmark: false,
        onSelected: (_) => setState(() => _visibility = value),
        selectedColor: accent.soft,
        backgroundColor: Colors.white,
        labelStyle: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: on ? accent.onSoft : WebPalette.neutral700),
        side: BorderSide(color: on ? accent.soft : WebPalette.neutral200),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      );
    }

    // Màn hẹp / chữ to: nút co lại, nhãn cắt "…" (nút Đăng luôn đủ chỗ).
    Widget tool(String key, String slotKey, IconData icon, String label, VoidCallback? onTap) => Flexible(
      child: TextButton.icon(
        key: Key(key),
        onPressed: onTap,
        icon: BrandSlotIcon.lucide(SocialScope.slotOf(context, slotKey), icon, size: 20),
        label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
        style: TextButton.styleFrom(foregroundColor: WebPalette.neutral700, minimumSize: const Size(44, 44), padding: const EdgeInsets.symmetric(horizontal: 8)),
      ),
    );

    final canAdd = !_isEdit && _media.length < 10 && !_isSubmitting;
    final hasVideo = _media.any((m) => m.video);
    return Container(
      height: MediaQuery.of(context).size.height * 0.85,
      padding: EdgeInsets.only(bottom: bottomInset),
      decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      child: Column(
        children: [
          Container(
            margin: const EdgeInsets.symmetric(vertical: 10),
            width: 40,
            height: 4,
            decoration: BoxDecoration(color: WebPalette.neutral300, borderRadius: BorderRadius.circular(2)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 8, 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    personalTitle != null ? '$personalTitle · ${_visibility == 'private' ? 'Chỉ mình tôi' : 'Bạn bè'}' : (_isEdit ? 'Sửa bài viết' : 'Tạo bài viết'),
                    key: const Key('socialComposeTitle'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: WebPalette.neutral900),
                  ),
                ),
                IconButton(
                  key: const Key('socialComposeClose'),
                  icon: const Icon(LucideIcons.x, size: 20, color: WebPalette.neutral500),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Wrap(
                spacing: 8,
                children: [
                  audience('company', SocialSlot.audienceFriends, LucideIcons.users, 'Bạn bè'),
                  audience('private', SocialSlot.audiencePrivate, LucideIcons.lock, 'Chỉ mình tôi'),
                ],
              ),
            ),
          ),
          const Divider(height: 17, color: WebPalette.neutral100),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              children: [
                TextField(
                  key: const Key('socialComposeBody'),
                  controller: _contentController,
                  autofocus: !_isEdit,
                  minLines: 4,
                  maxLines: null,
                  decoration: const InputDecoration(
                    hintText: 'Bạn đang nghĩ gì?',
                    hintStyle: TextStyle(fontSize: 17, color: WebPalette.neutral400),
                    border: InputBorder.none,
                  ),
                  style: const TextStyle(fontSize: 17, height: 1.4, color: WebPalette.neutral900),
                ),
                if (_media.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  GridView.count(
                    key: const Key('socialComposeMedia'),
                    crossAxisCount: 3,
                    mainAxisSpacing: 6,
                    crossAxisSpacing: 6,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    children: [for (final m in _media) _mediaTile(m)],
                  ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 10),
                  Text(_error!, style: const TextStyle(fontSize: 12.5, color: WebPalette.danger500)),
                ],
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(8, 6, 16, 12),
            decoration: const BoxDecoration(border: Border(top: BorderSide(color: WebPalette.neutral100))),
            child: SafeArea(
              top: false,
              child: Row(
                children: [
                  // Hai nút chia nhau phần còn lại (không chia thêm cho khoảng trống): 320 vẫn đủ chữ "Ảnh", "Video".
                  Expanded(
                    child: Row(
                      children: [
                        if (!_isEdit) ...[
                          tool('socialComposeImage', SocialSlot.image, LucideIcons.image, 'Ảnh', canAdd && !hasVideo ? () => unawaited(_pickMedia(video: false)) : null),
                          tool('socialComposeVideo', SocialSlot.video, LucideIcons.video, 'Video', canAdd && _media.isEmpty ? () => unawaited(_pickMedia(video: true)) : null),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    key: const Key('socialComposeSubmit'),
                    onPressed: _isSubmitting || _mediaBusy ? null : _submit,
                    style: FilledButton.styleFrom(
                      backgroundColor: accent.fill,
                      foregroundColor: accent.onFill,
                      disabledBackgroundColor: accent.fill.withValues(alpha: 0.45),
                      disabledForegroundColor: accent.onFill.withValues(alpha: 0.7),
                      minimumSize: const Size(84, 44),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    child: _isSubmitting
                        ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: accent.onFill))
                        : Text(_isEdit ? 'Lưu' : 'Đăng', style: const TextStyle(fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _mediaTile(_PickedMedia m) {
    final thumb = m.video
        ? Container(color: WebPalette.neutral800, alignment: Alignment.center, child: const Icon(LucideIcons.play, color: Colors.white, size: 26))
        : Image.file(File(m.file.path), fit: BoxFit.cover, errorBuilder: (_, _, _) => Container(color: WebPalette.neutral100));
    return ClipRRect(
      key: Key('socialComposeMedia_${m.file.name}'),
      borderRadius: BorderRadius.circular(10),
      child: Stack(
        fit: StackFit.expand,
        children: [
          thumb,
          if (m.busy)
            Container(
              color: Colors.black38,
              alignment: Alignment.center,
              child: SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white, value: m.progress > 0 && m.progress < 1 ? m.progress : null)),
            ),
          if (m.error != null)
            Container(
              color: Colors.black54,
              padding: const EdgeInsets.all(6),
              alignment: Alignment.center,
              child: Text(m.error!, maxLines: 3, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 11)),
            ),
          Positioned(
            top: 4,
            right: 4,
            child: InkWell(
              key: Key('socialComposeRemove_${m.file.name}'),
              onTap: () => _removeMedia(m),
              customBorder: const CircleBorder(),
              child: Container(
                padding: const EdgeInsets.all(3),
                decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                child: BrandSlotIcon.lucide(SocialScope.slotOf(context, SocialSlot.remove), LucideIcons.x, size: 14, color: Colors.white),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
