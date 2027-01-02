import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../../core/utils/avatar_image.dart';
import '../../../../shared/widgets/avatar_crop_screen.dart';
import '../../../../shared/widgets/in_app_file_viewer_screen.dart';
import '../../domain/connect_models.dart';
import '../../domain/connect_repositories.dart';
import '../connect_style.dart';

/// Ảnh đại diện của hội thoại kênh khách: nhóm có ảnh ([ConnectConversation.avatarVersion]) thì tải ảnh qua URL ký của máy chủ
/// (`GET chat/conversations/:id/group-avatar`), không có / lỗi thì chữ cái hoặc biểu tượng nhóm như [ConnectAvatar].
class ConnectConversationAvatar extends StatefulWidget {
  const ConnectConversationAvatar({super.key, required this.name, required this.conversationId, this.group = false, this.avatarVersion, this.repository, this.size = 44, this.online = false});
  final String name;
  final String conversationId;
  final bool group;
  final int? avatarVersion;
  final ConnectChatRepository? repository;
  final double size;
  final bool online;

  @override
  State<ConnectConversationAvatar> createState() => _ConnectConversationAvatarState();

  /// URL ảnh theo (nhóm, phiên bản) dùng chung giữa các dòng/màn (danh sách vẽ lại không gọi máy chủ lại). URL do máy chủ ký chỉ sống
  /// ~120 giây (`GET group-avatar`), nên chỉ dùng lại trong 90 giây rồi xin URL mới.
  static final Map<String, ({Future<String?> url, DateTime at})> _urls = {};
  static const Duration _urlTtl = Duration(seconds: 90);

  static Future<String?> _urlOf(ConnectChatRepository repo, String id, int version) {
    final key = '$id:$version';
    if (_urls.length > 300) _urls.clear();
    final cached = _urls[key];
    if (cached != null && DateTime.now().difference(cached.at) < _urlTtl) return cached.url;
    final url = repo.groupAvatarUrl(id).catchError((Object _) => null);
    _urls[key] = (url: url, at: DateTime.now());
    return url;
  }

  /// Đổi/gỡ ảnh: quên URL cũ của nhóm.
  static void forget(String conversationId) => _urls.removeWhere((k, _) => k.startsWith('$conversationId:'));
}

class _ConnectConversationAvatarState extends State<ConnectConversationAvatar> {
  Future<String?>? _url;

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  @override
  void didUpdateWidget(covariant ConnectConversationAvatar old) {
    super.didUpdateWidget(old);
    if (old.avatarVersion != widget.avatarVersion || old.conversationId != widget.conversationId) _resolve();
  }

  void _resolve() {
    final repo = widget.repository;
    final v = widget.avatarVersion;
    _url = widget.group && repo != null && v != null ? ConnectConversationAvatar._urlOf(repo, widget.conversationId, v) : null;
  }

  @override
  Widget build(BuildContext context) {
    final fallback = ConnectAvatar(name: widget.name, group: widget.group, size: widget.size, online: widget.online);
    final url = _url;
    if (url == null) return fallback;
    return FutureBuilder<String?>(
      future: url,
      builder: (context, snap) {
        final u = snap.data;
        if (u == null || u.isEmpty) return fallback;
        return ClipOval(
          child: Image.network(
            u,
            key: Key('groupAvatarImage_${widget.conversationId}'),
            width: widget.size,
            height: widget.size,
            // Ảnh nhóm đã cắt vuông khi tải lên.
            cacheWidth: connectCachePx(context, widget.size, max: 256),
            cacheHeight: connectCachePx(context, widget.size, max: 256),
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => fallback,
          ),
        );
      },
    );
  }
}

/// Chọn ảnh, cắt tròn (như đổi ảnh nhóm chat nội bộ), nén JPEG rồi tải lên chính nhóm và đặt làm ảnh nhóm. Trả phiên bản ảnh mới;
/// null nếu huỷ. Lỗi ném lên cho người gọi hiện câu.
Future<int?> pickAndSetConnectGroupAvatar(BuildContext context, {required ConnectChatRepository repository, required String conversationId}) async {
  final files = await FilePicker.pickFiles(type: FileType.image);
  if (files.isEmpty || !context.mounted) return null;
  final source = await files.first.readAsBytes();
  if (source.isEmpty || !context.mounted) return null;
  final crop = await showAvatarCropScreen(context, source);
  if (crop == null || !context.mounted) return null;
  final bytes = await prepareAvatarImage(source, crop: crop);
  final att = await repository.uploadAttachment(conversationId: conversationId, bytes: bytes, fileName: 'group-avatar.jpg', contentType: 'image/jpeg');
  final v = await repository.setGroupAvatar(conversationId, att.id);
  ConnectConversationAvatar.forget(conversationId);
  return v ?? 1;
}

/// Tải nội dung một tệp theo URL ký (thay được khi test).
typedef ConnectBytesFetcher = Future<Uint8List?> Function(String url);

/// Đặt một ảnh ĐÃ GỬI trong hội thoại làm ảnh nhóm (từ menu tin, màn xem ảnh, kho lưu trữ), như web: ảnh do chính mình tải lên thì đặt
/// thẳng; ảnh người khác gửi (máy chủ chỉ nhận ảnh do người đặt tải lên) thì tải ảnh về rồi tải lên lại như "Đổi ảnh nhóm". [mine] null =
/// chưa biết người gửi: thử đặt thẳng trước, máy chủ từ chối thì tải lại. Trả phiên bản ảnh mới; lỗi ném lên cho người gọi hiện câu.
Future<int> setConnectGroupAvatarFromAttachment({
  required ConnectChatRepository repository,
  required String conversationId,
  required String attachmentId,
  String fileName = 'group-avatar.jpg',
  String contentType = 'image/jpeg',
  bool? mine,
  ConnectBytesFetcher? fetchBytes,
}) async {
  int? version;
  var done = false;
  if (mine != false) {
    try {
      version = await repository.setGroupAvatar(conversationId, attachmentId);
      done = true;
    } catch (_) {
      done = false;
    }
  }
  if (!done) {
    final url = await repository.attachmentUrl(attachmentId, download: true);
    if (url == null || url.isEmpty) throw StateError('no url');
    final bytes = await (fetchBytes ?? InAppFileViewerScreen.fetchFileBytes)(url);
    if (bytes == null || bytes.isEmpty) throw StateError('no bytes');
    final type = contentType.startsWith('image/') ? contentType : 'image/jpeg';
    final att = await repository.uploadAttachment(conversationId: conversationId, bytes: bytes, fileName: fileName.trim().isEmpty ? 'group-avatar.jpg' : fileName, contentType: type);
    version = await repository.setGroupAvatar(conversationId, att.id);
  }
  ConnectConversationAvatar.forget(conversationId);
  return version ?? 1;
}

/// Câu lỗi khi không xử lý được ảnh (ảnh hỏng, định dạng lạ).
String connectAvatarErrorText(Object e) => e is AvatarImageException ? 'connect.group.avatar_bad'.tr() : 'connect.group.avatar_failed'.tr();

/// Chấm xanh "đang trực tuyến" ở góc ảnh (như ảnh chat nội bộ 1-1): đầu khung và dòng 1-1 của tab Khách hàng.
class ConnectOnlineDot extends StatelessWidget {
  const ConnectOnlineDot({super.key, required this.online, required this.child, this.size = 40});
  final bool online;
  final Widget child;
  final double size;

  @override
  Widget build(BuildContext context) {
    if (!online) return child;
    final dot = (size * 0.3).clamp(10.0, 14.0);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        child,
        Positioned(
          right: -1,
          bottom: -1,
          child: Container(
            key: const Key('connectOnlineDot'),
            width: dot,
            height: dot,
            decoration: BoxDecoration(
              color: WebPalette.success500X10b981,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2),
            ),
          ),
        ),
      ],
    );
  }
}
