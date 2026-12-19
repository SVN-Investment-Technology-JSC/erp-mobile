import 'package:flutter/material.dart';
import '../components/chat_search_clear_button.dart';
import '../../thread/chat_names.dart';
import '../../thread/chat_search_rank.dart';
import '../../../data/models/chat_models.dart';
import '../../../data/services/chat_service.dart';
import '../../../../../core/theme/colors.dart';
import '../../../../../shared/widgets/user_avatar.dart';
import '../../../../../core/theme/text_scale.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class CreateGroupDialog extends StatefulWidget {
  final List<ChatPerson> people;
  final void Function(ChatConversation created) onCreated;

  /// Thành viên chọn sẵn (vd. "Tạo nhóm mới" từ chat 1-1).
  final List<String> initialMemberIds;

  const CreateGroupDialog({super.key, required this.people, required this.onCreated, this.initialMemberIds = const []});

  @override
  State<CreateGroupDialog> createState() => _CreateGroupDialogState();
}

class _CreateGroupDialogState extends State<CreateGroupDialog> {
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  late final Set<String> _selectedUserIds = {...widget.initialMemberIds};
  List<ChatOrgUnit> _orgUnits = const [];
  String? _selectedUnitId;
  String _searchQuery = '';
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    ChatService().getPeopleOrganization().then((units) {
      if (mounted && units.isNotEmpty) {
        setState(() => _orgUnits = units);
      }
    });
  }

  @override
  void dispose() {
    _titleController.dispose();
    _searchController.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Vui lòng nhập tên nhóm chat')));
      return;
    }
    if (_selectedUserIds.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Vui lòng chọn ít nhất 1 thành viên')));
      return;
    }

    setState(() => _isSubmitting = true);
    final conv = await ChatService().createGroupChat(title, _selectedUserIds.toList());
    if (mounted) {
      setState(() => _isSubmitting = false);
      if (conv != null) {
        _titleController.clear();
        _searchController.clear();
        _selectedUserIds.clear();
        Navigator.of(context).pop();
        widget.onCreated(conv);
      } else {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Tạo nhóm thất bại. Vui lòng thử lại.')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final selectedUnit = _selectedUnitId == null ? null : _orgUnits.where((u) => u.id == _selectedUnitId).firstOrNull;
    final unitMemberSet = selectedUnit?.memberIds.map((e) => e.toLowerCase()).toSet();

    final filteredPeople = rankedSearch<ChatPerson>(
      widget.people.where((p) => unitMemberSet == null || unitMemberSet.contains(p.id.toLowerCase())),
      _searchQuery,
      names: (p) => [ChatNames.searchText(p.id, p.fullName), p.email],
    );

    final allFilteredSelected =
        filteredPeople.isNotEmpty && filteredPeople.every((p) => _selectedUserIds.contains(p.id));

    return AlertDialog(
      title: const Text('Tạo nhóm chat mới', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
      content: SizedBox(
        width: double.maxFinite,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _titleController,
              decoration: InputDecoration(
                labelText: 'Tên nhóm',
                hintText: 'Ví dụ: Ban dự án A',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              ),
            ),
            const SizedBox(height: 12),
            if (_orgUnits.isNotEmpty) ...[
              SizedBox(
                height: scaledExtent(context, 32),
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: const Text('Tất cả', style: TextStyle(fontSize: 11.5)),
                        selected: _selectedUnitId == null,
                        onSelected: (_) => setState(() => _selectedUnitId = null),
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                    ..._orgUnits.map(
                      (u) => Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text(u.name, style: const TextStyle(fontSize: 11.5)),
                          selected: _selectedUnitId == u.id,
                          onSelected: (_) => setState(() => _selectedUnitId = u.id),
                          visualDensity: VisualDensity.compact,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
            ],
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Thành viên (${_selectedUserIds.length}/${widget.people.length})',
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
                if (filteredPeople.isNotEmpty)
                  TextButton(
                    onPressed: () {
                      setState(() {
                        if (allFilteredSelected) {
                          for (final p in filteredPeople) {
                            _selectedUserIds.remove(p.id);
                          }
                        } else {
                          for (final p in filteredPeople) {
                            _selectedUserIds.add(p.id);
                          }
                        }
                      });
                    },
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      foregroundColor: AppColors.emerald,
                    ),
                    child: Text(
                      allFilteredSelected ? 'Bỏ chọn tất cả' : 'Chọn tất cả',
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Container(
              height: scaledExtent(context, 38),
              decoration: BoxDecoration(color: WebPalette.neutral100, borderRadius: BorderRadius.circular(10)),
              child: TextField(
                controller: _searchController,
                focusNode: _searchFocus,
                onChanged: (val) => setState(() => _searchQuery = val.trim()),
                decoration: InputDecoration(
                  prefixIcon: const Icon(LucideIcons.search, size: 18, color: WebPalette.neutral400),
                  suffixIcon: _searchQuery.isNotEmpty
                      ? ChatSearchClearButton(
                          controller: _searchController,
                          focusNode: _searchFocus,
                          onCleared: () => setState(() => _searchQuery = ''),
                        )
                      : null,
                  hintText: 'Tìm theo tên hoặc email...',
                  hintStyle: const TextStyle(fontSize: 12.5, color: WebPalette.neutral400),
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 9),
                ),
              ),
            ),
            const SizedBox(height: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 240),
              child: filteredPeople.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.symmetric(vertical: 20),
                      child: Center(
                        child: Text(
                          'Không tìm thấy nhân sự phù hợp',
                          style: TextStyle(fontSize: 13, color: WebPalette.neutral400),
                        ),
                      ),
                    )
                  : Scrollbar(
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: filteredPeople.length,
                        itemBuilder: (context, index) {
                          final person = filteredPeople[index];
                          final isSelected = _selectedUserIds.contains(person.id);
                          return CheckboxListTile(
                            value: isSelected,
                            activeColor: AppColors.emerald, checkColor: Colors.white,
                            onChanged: (val) {
                              setState(() {
                                if (val == true) {
                                  _selectedUserIds.add(person.id);
                                } else {
                                  _selectedUserIds.remove(person.id);
                                }
                              });
                            },
                            title: Text(person.fullName, style: const TextStyle(fontSize: 13.5)),
                            subtitle: Text(person.email, style: const TextStyle(fontSize: 11.5)),
                            secondary: UserAvatar(
                              userId: person.id,
                              name: person.fullName,
                              size: 28,
                              background: AppColors.emerald,
                              foreground: Colors.white,
                              fontSize: 11,
                            ),
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                          );
                        },
                      ),
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Hủy')),
        ElevatedButton(
          onPressed: _isSubmitting ? null : _submit,
          style: ElevatedButton.styleFrom(backgroundColor: AppColors.emerald, foregroundColor: Colors.white),
          child: _isSubmitting
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                )
              : const Text('Tạo nhóm'),
        ),
      ],
    );
  }
}
