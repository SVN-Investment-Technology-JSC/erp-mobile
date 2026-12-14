import 'package:flutter/material.dart';

import '../utils/search_match.dart';
import 'app_bottom_sheet.dart';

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
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Color(0xFF0F172A)),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Đóng',
                    icon: const Icon(Icons.close_rounded, size: 20),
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
                  prefixIcon: const Icon(Icons.search_rounded, size: 18),
                  isDense: true,
                  filled: true,
                  fillColor: const Color(0xFFF8FAFC),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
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
                        child: Text('Không có mục phù hợp.', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 13)),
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
          color: active ? const Color(0xFF1D4ED8) : const Color(0xFF0F172A),
        ),
      ),
      subtitle: subtitle == null || subtitle.isEmpty || subtitle == label
          ? null
          : Text(subtitle, style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B))),
      trailing: active ? const Icon(Icons.check_rounded, size: 18, color: Color(0xFF1D4ED8)) : null,
      onTap: () => Navigator.pop(context, SearchPickResult(value)),
    );
  }
}
