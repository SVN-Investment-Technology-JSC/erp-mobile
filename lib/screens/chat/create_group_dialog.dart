import 'package:flutter/material.dart';
import '../../models/chat_models.dart';
import '../../services/chat_service.dart';
import '../../theme/colors.dart';
import '../../widgets/user_avatar.dart';

class CreateGroupDialog extends StatefulWidget {
  final List<ChatPerson> people;
  final void Function(ChatConversation created) onCreated;

  const CreateGroupDialog({
    super.key,
    required this.people,
    required this.onCreated,
  });

  @override
  State<CreateGroupDialog> createState() => _CreateGroupDialogState();
}

class _CreateGroupDialogState extends State<CreateGroupDialog> {
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _searchController = TextEditingController();
  final Set<String> _selectedUserIds = {};
  String _searchQuery = '';
  bool _isSubmitting = false;

  @override
  void dispose() {
    _titleController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Vui lòng nhập tên nhóm chat')),
      );
      return;
    }
    if (_selectedUserIds.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Vui lòng chọn ít nhất 1 thành viên')),
      );
      return;
    }

    setState(() => _isSubmitting = true);
    final conv = await ChatService().createGroupChat(
      title,
      _selectedUserIds.toList(),
    );
    if (mounted) {
      setState(() => _isSubmitting = false);
      if (conv != null) {
        _titleController.clear();
        _searchController.clear();
        _selectedUserIds.clear();
        Navigator.of(context).pop();
        widget.onCreated(conv);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Tạo nhóm thất bại. Vui lòng thử lại.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = _searchQuery.toLowerCase();
    final filteredPeople = q.isEmpty
        ? widget.people
        : widget.people
            .where((p) =>
                p.fullName.toLowerCase().contains(q) ||
                p.email.toLowerCase().contains(q))
            .toList(growable: false);

    final allFilteredSelected = filteredPeople.isNotEmpty &&
        filteredPeople.every((p) => _selectedUserIds.contains(p.id));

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
              height: 38,
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(10),
              ),
              child: TextField(
                controller: _searchController,
                onChanged: (val) => setState(() => _searchQuery = val.trim()),
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search, size: 18, color: Color(0xFF94A3B8)),
                  suffixIcon: _searchQuery.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear, size: 16, color: Color(0xFF94A3B8)),
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _searchQuery = '');
                          },
                        )
                      : null,
                  hintText: 'Tìm theo tên hoặc email...',
                  hintStyle: const TextStyle(fontSize: 12.5, color: Color(0xFF94A3B8)),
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
                          style: TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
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
                            activeColor: AppColors.emerald,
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
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.emerald,
            foregroundColor: Colors.white,
          ),
          child: _isSubmitting
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
              : const Text('Tạo nhóm'),
        ),
      ],
    );
  }
}

