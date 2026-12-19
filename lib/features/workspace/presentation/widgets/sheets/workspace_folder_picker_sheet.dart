import 'dart:async';
import '../../../../../core/i18n/app_i18n.dart';
import 'package:flutter/material.dart';
import '../../../../../shared/widgets/app_bottom_sheet.dart';
import '../../../domain/models/document_explorer_models.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Hàm tìm thư mục ở máy chủ (`folders/search`) theo chữ đang gõ.
typedef FolderSearchFn = Future<List<DocFolderHit>> Function(String text);

/// Thư mục đã chọn; [isRoot] là lựa chọn "Gốc" (không thư mục cha).
class FolderPick {
  final String id;
  final String path;
  final String? projectId;
  const FolderPick({required this.id, required this.path, this.projectId});
  const FolderPick.root(String label)
      : id = '',
        path = label,
        projectId = null;
  bool get isRoot => id.isEmpty;
}

/// Hộp chọn thư mục bằng tìm kiếm ở máy chủ: gõ để tìm (debounce 300ms), mỗi lần vài chục kết quả,
/// không nạp cả cây (web `RemoteChoice`). Trả [FolderPick] hoặc null khi đóng.
Future<FolderPick?> showWorkspaceFolderPickerSheet(
  BuildContext context, {
  required FolderSearchFn search,
  String? title,
  String? rootLabel,
}) {
  return showAppModalBottomSheet<FolderPick>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => _FolderPickerSheet(search: search, title: title, rootLabel: rootLabel),
  );
}

class _FolderPickerSheet extends StatefulWidget {
  final FolderSearchFn search;
  final String? title;
  final String? rootLabel;
  const _FolderPickerSheet({required this.search, this.title, this.rootLabel});

  @override
  State<_FolderPickerSheet> createState() => _FolderPickerSheetState();
}

class _FolderPickerSheetState extends State<_FolderPickerSheet> {
  final TextEditingController _text = TextEditingController();
  Timer? _debounce;
  int _seq = 0;
  List<DocFolderHit> _hits = const [];
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _run('');
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _text.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () => _run(value.trim()));
  }

  Future<void> _run(String text) async {
    final seq = ++_seq;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final hits = await widget.search(text);
      if (!mounted || seq != _seq) return;
      setState(() {
        _hits = hits;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || seq != _seq) return;
      setState(() {
        _hits = const [];
        _loading = false;
        _failed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final root = widget.rootLabel;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.75),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                widget.title ?? 'workspace.docs.pick_folder'.tr(),
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                key: const ValueKey('folder-picker-search'),
                controller: _text,
                autofocus: true,
                onChanged: _onChanged,
                decoration: InputDecoration(
                  isDense: true,
                  prefixIcon: const Icon(LucideIcons.search, size: 18),
                  hintText: 'workspace.docs.pick_folder_hint'.tr(),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  if (root != null)
                    ListTile(
                      dense: true,
                      leading: const Icon(LucideIcons.house, size: 18),
                      title: Text(root, style: const TextStyle(fontSize: 13.5)),
                      onTap: () => Navigator.of(context).pop(FolderPick.root(root)),
                    ),
                  if (_loading)
                    const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator(strokeWidth: 2)))
                  else if (_failed)
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text('workspace.docs.pick_folder_failed'.tr(), style: const TextStyle(color: WebPalette.neutral500)),
                    )
                  else if (_hits.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text('workspace.docs.pick_folder_empty'.tr(), style: const TextStyle(color: WebPalette.neutral500)),
                    )
                  else
                    for (final h in _hits)
                      ListTile(
                        key: ValueKey('folder-hit-${h.id}'),
                        dense: true,
                        leading: const Icon(LucideIcons.folder, size: 18),
                        title: Text(h.path, style: const TextStyle(fontSize: 13.5)),
                        onTap: () => Navigator.of(context).pop(FolderPick(id: h.id, path: h.path, projectId: h.projectId)),
                      ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
