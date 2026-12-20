import 'package:flutter/material.dart';
import '../../../core/theme/colors.dart';
import '../data/nas_link_service.dart';
import '../domain/shared_nas_link.dart';
import '../domain/shared_nas_models.dart' show nasNameOf;
import 'shared_nas_screen.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import '../../chat/presentation/thread/chat_mine_colors.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Thẻ liên kết Kho NAS trong tin chat, trao đổi công việc: biểu tượng thư mục/tệp, tên và đường dẫn rút gọn ("SAVINA › 01. HỢP ĐỒNG 2025");
/// bấm mở đúng tệp/thư mục trong màn Kho NAS của app. Người XEM không có quyền thì thẻ chỉ báo "(không có quyền xem)", không lộ tên.
/// Tin vẫn lưu nguyên URL (dán sang nơi khác vẫn dùng được).
class NasLinkCard extends StatefulWidget {
  final NasLinkTarget target;

  /// Tin của chính mình (nền xanh): chữ sáng.
  final bool isMe;
  const NasLinkCard({super.key, required this.target, this.isMe = false});

  /// Mở Kho NAS đúng đích (dùng chung cho thẻ và thông báo/deep link).
  static Future<void> open(BuildContext context, NasLinkTarget target) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => SharedNasScreen(initialLink: target)));

  @override
  State<NasLinkCard> createState() => _NasLinkCardState();
}

class _NasLinkCardState extends State<NasLinkCard> {
  NasLinkPreview? _preview;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  @override
  void didUpdateWidget(covariant NasLinkCard old) {
    super.didUpdateWidget(old);
    if (old.target != widget.target) {
      _preview = null;
      _loaded = false;
      _fetch();
    }
  }

  Future<void> _fetch() async {
    final target = widget.target;
    final r = await NasLinkService.instance.preview(target);
    if (!mounted || target != widget.target) return;
    setState(() {
      _preview = r;
      _loaded = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = _preview;
    var title = 'Liên kết Kho NAS';
    String? detail = _loaded ? null : 'Đang kiểm tra…';
    var icon = LucideIcons.folder;
    var dim = !_loaded;
    var warn = false;
    final last = widget.target.path.isEmpty ? '' : nasNameOf(widget.target.path);
    if (p != null && p.ok) {
      title = p.name ?? (last.isEmpty ? 'Kho NAS' : last);
      // Thư mục: các thư mục cha của chính nó; tệp: thư mục chứa nó.
      final folder = p.isDir ? nasLinkParent(p.folderPath ?? '') : (p.folderPath ?? '');
      detail = nasLinkTrail(p.shareLabel ?? widget.target.share, folder);
      icon = p.isDir ? LucideIcons.folder : LucideIcons.file;
    } else if (p != null && p.status == 'no_access') {
      title = 'Liên kết Kho NAS (không có quyền xem)';
      icon = LucideIcons.lock;
      dim = true;
    } else if (p != null && p.status == 'missing') {
      title = last.isEmpty ? 'Liên kết Kho NAS' : last;
      detail = 'Không còn ở vị trí cũ';
      warn = true;
    } else if (p != null) {
      detail = p.message;
      warn = true;
    }
    final fg = widget.isMe ? ChatMine.fg(context) : WebPalette.neutral800;
    final sub = widget.isMe ? ChatMine.sub(context) : AppColors.slate500;
    return Semantics(
      button: true,
      label: detail == null ? title : '$title, $detail',
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => NasLinkCard.open(context, widget.target),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 260),
          margin: const EdgeInsets.symmetric(vertical: 2),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: widget.isMe ? Colors.white.withValues(alpha: 0.16) : Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: warn ? WebPalette.primary400Xf0c36d : (widget.isMe ? ChatMine.fg(context).withValues(alpha: 0.25) : AppColors.slate200)),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 20, color: dim ? sub : (icon == LucideIcons.folder ? WebPalette.warning500 : fg)),
            const SizedBox(width: 8),
            Flexible(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: dim ? sub : fg)),
                if (detail != null && detail.isNotEmpty) Text(detail, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: sub)),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}
