import 'package:flutter/material.dart';
import '../../../../shared/utils/search_match.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Searchable & Scrollable Dropdown Menu matching 1:1 Savina ERP Web
class SearchableDropdownField<T> extends StatefulWidget {
  final T? value;
  final List<T> items;
  final ValueChanged<T> onChanged;
  final String Function(T) itemLabel;
  final String? Function(T)? itemSubtitle;
  final String? hintText;
  final IconData? icon;
  final VoidCallback? onClear;
  final bool showClear;
  final double maxHeight;

  /// Ô chọn Dự án / Công việc: trường tìm theo luật chung (`compileSearch`/`searchScore`: khớp đầu từ, gõ có dấu thì so dấu, mã khớp
  /// mọi đoạn), kết quả liên quan nhất lên đầu. Không truyền thì tìm dạng %text% trên nhãn + dòng phụ như cũ.
  final Iterable<SearchField> Function(T item)? searchFields;

  const SearchableDropdownField({
    super.key,
    required this.value,
    required this.items,
    required this.onChanged,
    required this.itemLabel,
    this.itemSubtitle,
    this.hintText,
    this.icon = LucideIcons.search,
    this.onClear,
    this.showClear = true,
    this.maxHeight = 220,
    this.searchFields,
  });

  @override
  State<SearchableDropdownField<T>> createState() => _SearchableDropdownFieldState<T>();
}

class _SearchableDropdownFieldState<T> extends State<SearchableDropdownField<T>> {
  bool _isOpen = false;
  final TextEditingController _searchCtrl = TextEditingController();
  final ScrollController _listScrollCtrl = ScrollController();
  String _searchQuery = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    _listScrollCtrl.dispose();
    super.dispose();
  }

  void _toggleDropdown() {
    setState(() {
      _isOpen = !_isOpen;
      if (!_isOpen) {
        _searchQuery = '';
        _searchCtrl.clear();
      }
    });
  }

  void _selectItem(T item) {
    widget.onChanged(item);
    setState(() {
      _isOpen = false;
      _searchQuery = '';
      _searchCtrl.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final selectedText = widget.value != null ? widget.itemLabel(widget.value as T) : '';
    // Ô tìm dạng %text%: chứa chữ ở bất kỳ vị trí nào của tên/mã, không phân biệt hoa thường và dấu; nhiều từ thì đủ mọi từ.
    // Ô chọn Dự án / Công việc ([searchFields]) dùng luật chung khớp đầu từ và xếp kết quả liên quan lên đầu.
    // Chưa gõ gì thì hiện TOÀN BỘ danh sách được chọn (ListView.builder chỉ dựng các dòng đang nhìn thấy, lướt xuống là hiện tiếp).
    final fieldsOf = widget.searchFields;
    final filteredItems = fieldsOf != null
        ? rankBySearch(widget.items, compileSearch(_searchQuery), fieldsOf)
        : widget.items
            .where((item) => matchesSearch(_searchQuery, [widget.itemLabel(item), widget.itemSubtitle?.call(item)]))
            .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // Main Input Box (Matching Web Q [text] x ^)
        InkWell(
          onTap: _toggleDropdown,
          borderRadius: BorderRadius.circular(6),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(
                color: _isOpen ? WebPalette.info500 : WebPalette.neutral300,
                width: _isOpen ? 1.5 : 1.0,
              ),
              borderRadius: _isOpen
                  ? const BorderRadius.only(
                      topLeft: Radius.circular(6),
                      topRight: Radius.circular(6),
                    )
                  : BorderRadius.circular(6),
              boxShadow: _isOpen
                  ? [
                      BoxShadow(
                        color: WebPalette.info500.withValues(alpha: 0.12),
                        blurRadius: 4,
                        offset: const Offset(0, 1),
                      )
                    ]
                  : null,
            ),
            child: Row(
              children: [
                if (widget.icon != null) ...[
                  Icon(widget.icon, size: 16, color: WebPalette.neutral400),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Text(
                    selectedText.isNotEmpty ? selectedText : (widget.hintText ?? 'Chọn mục...'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: selectedText.isNotEmpty ? WebPalette.neutral900 : WebPalette.neutral400,
                      fontWeight: selectedText.isNotEmpty ? FontWeight.w500 : FontWeight.normal,
                    ),
                  ),
                ),
                if (widget.showClear && selectedText.isNotEmpty && widget.onClear != null)
                  InkWell(
                    onTap: () {
                      widget.onClear!();
                      setState(() {});
                    },
                    borderRadius: BorderRadius.circular(12),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 4),
                      child: Icon(LucideIcons.x, size: 14, color: WebPalette.neutral400),
                    ),
                  ),
                const SizedBox(width: 2),
                Icon(
                  _isOpen ? LucideIcons.chevronUp : LucideIcons.chevronDown,
                  size: 16,
                  color: WebPalette.neutral500,
                ),
              ],
            ),
          ),
        ),

        // Dropdown List Container (Matching Web)
        if (_isOpen)
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: WebPalette.info500, width: 1.5),
              borderRadius: const BorderRadius.only(
                bottomLeft: Radius.circular(6),
                bottomRight: Radius.circular(6),
              ),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x18000000),
                  blurRadius: 8,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Search Input inside dropdown
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: const BoxDecoration(
                    color: WebPalette.neutral50,
                    border: Border(
                      bottom: BorderSide(color: WebPalette.neutral200),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(LucideIcons.search, size: 14, color: WebPalette.neutral400),
                      const SizedBox(width: 6),
                      Expanded(
                        child: TextField(
                          controller: _searchCtrl,
                          autofocus: true,
                          onChanged: (q) => setState(() => _searchQuery = q.trim()),
                          style: const TextStyle(fontSize: 12.5),
                          decoration: InputDecoration(
                            isDense: true,
                            hintText: 'Gõ để tìm kiếm...',
                            hintStyle: const TextStyle(fontSize: 12, color: WebPalette.neutral400),
                            border: InputBorder.none,
                            contentPadding: const EdgeInsets.symmetric(vertical: 4),
                            suffixIcon: _searchQuery.isNotEmpty
                                ? InkWell(
                                    onTap: () {
                                      _searchCtrl.clear();
                                      setState(() => _searchQuery = '');
                                    },
                                    child: const Icon(LucideIcons.x, size: 14, color: WebPalette.neutral400),
                                  )
                                : null,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // Scrollable Item List
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: widget.maxHeight),
                  child: filteredItems.isEmpty
                      ? Container(
                          padding: const EdgeInsets.symmetric(vertical: 20),
                          alignment: Alignment.center,
                          child: const Text(
                            'Không tìm thấy kết quả',
                            style: TextStyle(fontSize: 12, color: WebPalette.neutral400),
                          ),
                        )
                      : Scrollbar(
                          controller: _listScrollCtrl,
                          thumbVisibility: true,
                          child: ListView.builder(
                            controller: _listScrollCtrl,
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            shrinkWrap: true,
                            itemCount: filteredItems.length,
                            itemBuilder: (context, index) {
                              final item = filteredItems[index];
                              final isSelected = widget.value != null && item == widget.value;
                              final label = widget.itemLabel(item);
                              final subtitle = widget.itemSubtitle?.call(item);

                              return InkWell(
                                onTap: () => _selectItem(item),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                  color: isSelected ? WebPalette.neutral100Xeff6ff : Colors.transparent,
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              label,
                                              style: TextStyle(
                                                fontSize: 12.5,
                                                fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                                                color: isSelected ? WebPalette.info500 : WebPalette.neutral900,
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                            if (subtitle != null && subtitle.isNotEmpty) ...[
                                              const SizedBox(height: 2),
                                              Text(
                                                subtitle,
                                                style: const TextStyle(
                                                  fontSize: 11,
                                                  color: WebPalette.neutral500,
                                                ),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                      if (isSelected)
                                        const Icon(LucideIcons.check, size: 16, color: WebPalette.info500),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
