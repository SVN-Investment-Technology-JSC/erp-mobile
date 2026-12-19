import 'package:flutter/material.dart';

import '../utils/search_match.dart';
import 'app_bottom_sheet.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Một lựa chọn trong [showSearchPickSheet].
class SearchPickItem {
  final String value;
  final String label;

  /// Dòng phụ (vd đường dẫn đơn vị "Công ty / Khối KD / Phòng A"), cũng dùng để tìm.
  final String? subtitle;

  const SearchPickItem({required this.value, required this.label, this.subtitle});
}

/// Kết quả chọn: [value] null nghĩa là chọn "Tất cả" (bỏ lọc). Đóng sheet không chọn thì hàm trả về null.
class SearchPickResult {
  final String? value;
  const SearchPickResult(this.value);
}

/// Sheet chọn một mục có ô tìm (không dấu), dòng đầu là [allLabel] để bỏ lọc. Bấm ra ngoài thì đóng.
Future<SearchPickResult?> showSearchPickSheet(
  BuildContext context, {
  required String title,
  required List<SearchPickItem> items,
  String? selected,
  String allLabel = 'Tất cả',
  String searchHint = 'Tìm...',
}) {
  return showAppModalBottomSheet<SearchPickResult>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
    builder: (_) =>
        _SearchPickSheet(title: title, items: items, selected: selected, allLabel: allLabel, searchHint: searchHint),
  );
}

class _SearchPickSheet extends StatefulWidget {
  final String title;
  final List<SearchPickItem> items;
  final String? selected;
  final String allLabel;
  final String searchHint;

  const _SearchPickSheet({
    required this.title,
    required this.items,
    required this.selected,
    required this.allLabel,
    required this.searchHint,
  });

  @override
  State<_SearchPickSheet> createState() => _SearchPickSheetState();
}

class _SearchPickSheetState extends State<_SearchPickSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final visible = widget.items.where((it) => matchesSearch(_query, [it.label, it.subtitle])).toList();
    final height = MediaQuery.of(context).size.height * 0.75;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: height,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 8, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.title,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: WebPalette.neutral900),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Đóng',
                    icon: const Icon(LucideIcons.x, size: 20),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                autofocus: false,
                onChanged: (v) => setState(() => _query = v),
                decoration: InputDecoration(
                  hintText: widget.searchHint,
                  prefixIcon: const Icon(LucideIcons.search, size: 18),
                  isDense: true,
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
                ),
              ),
            ),
            const SizedBox(height: 6),
            Expanded(
              child: ListView(
                children: [
                  if (_query.trim().isEmpty) _tile(null, widget.allLabel, null),
                  for (final it in visible) _tile(it.value, it.label, it.subtitle),
                  if (visible.isEmpty && _query.trim().isNotEmpty)
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(
                        child: Text('Không có mục phù hợp.', style: TextStyle(color: WebPalette.neutral400, fontSize: 13)),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tile(String? value, String label, String? subtitle) {
    final active = value == widget.selected;
    return ListTile(
      dense: true,
      title: Text(
        label,
        style: TextStyle(
          fontSize: 13.5,
          fontWeight: active ? FontWeight.w700 : FontWeight.w500,
          color: active ? WebPalette.info600X1d4ed8 : WebPalette.neutral900,
        ),
      ),
      subtitle: subtitle == null || subtitle.isEmpty || subtitle == label
          ? null
          : Text(subtitle, style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500)),
      trailing: active ? const Icon(LucideIcons.check, size: 18, color: WebPalette.info600X1d4ed8) : null,
      onTap: () => Navigator.pop(context, SearchPickResult(value)),
    );
  }
}

/// Sheet chọn NHIỀU mục có ô tìm (không dấu). Mỗi lần bấm một dòng gọi [onChanged] với danh sách đang chọn (giữ thứ tự
/// chọn), nên bấm ra ngoài để đóng vẫn giữ những gì đã chọn. Nút "Xong" chỉ để đóng.
Future<void> showSearchMultiPickSheet(
  BuildContext context, {
  required String title,
  required List<SearchPickItem> items,
  required List<String> selected,
  required ValueChanged<List<String>> onChanged,
  String searchHint = 'Tìm...',
}) {
  return showAppModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
    builder: (_) => _SearchMultiPickSheet(
      title: title,
      items: items,
      selected: selected,
      onChanged: onChanged,
      searchHint: searchHint,
    ),
  );
}

class _SearchMultiPickSheet extends StatefulWidget {
  final String title;
  final List<SearchPickItem> items;
  final List<String> selected;
  final ValueChanged<List<String>> onChanged;
  final String searchHint;

  const _SearchMultiPickSheet({
    required this.title,
    required this.items,
    required this.selected,
    required this.onChanged,
    required this.searchHint,
  });

  @override
  State<_SearchMultiPickSheet> createState() => _SearchMultiPickSheetState();
}

class _SearchMultiPickSheetState extends State<_SearchMultiPickSheet> {
  String _query = '';
  late final List<String> _picked = [...widget.selected];

  void _toggle(String value) {
    setState(() => _picked.contains(value) ? _picked.remove(value) : _picked.add(value));
    widget.onChanged(List.unmodifiable(_picked));
  }

  @override
  Widget build(BuildContext context) {
    final visible = widget.items.where((it) => matchesSearch(_query, [it.label, it.subtitle])).toList();
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.75,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 8, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _picked.isEmpty ? widget.title : '${widget.title} (${_picked.length})',
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: WebPalette.neutral900),
                    ),
                  ),
                  TextButton(
                    key: const Key('searchMultiPickDone'),
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Xong', style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                onChanged: (v) => setState(() => _query = v),
                decoration: InputDecoration(
                  hintText: widget.searchHint,
                  prefixIcon: const Icon(LucideIcons.search, size: 18),
                  isDense: true,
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
                ),
              ),
            ),
            const SizedBox(height: 6),
            Expanded(
              child: visible.isEmpty
                  ? const Center(
                      child: Text('Không có mục phù hợp.', style: TextStyle(color: WebPalette.neutral400, fontSize: 13)),
                    )
                  : ListView.builder(
                      itemCount: visible.length,
                      itemBuilder: (_, i) {
                        final it = visible[i];
                        final on = _picked.contains(it.value);
                        return CheckboxListTile(
                          dense: true,
                          value: on,
                          controlAffinity: ListTileControlAffinity.leading,
                          activeColor: WebPalette.info600X1d4ed8,
                          title: Text(
                            it.label,
                            style: TextStyle(fontSize: 13.5, fontWeight: on ? FontWeight.w700 : FontWeight.w500),
                          ),
                          subtitle: it.subtitle == null || it.subtitle!.isEmpty
                              ? null
                              : Text(it.subtitle!, style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500)),
                          onChanged: (_) => _toggle(it.value),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
