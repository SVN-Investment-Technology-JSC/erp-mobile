import 'package:flutter/material.dart';
import '../../../../../core/utils/app_toast.dart';
import '../../../data/models/social_models.dart';
import '../../../data/services/social_service.dart';
import '../../screens/social_group_screen.dart';
import '../../../../../core/theme/text_scale.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class SocialGroupsView extends StatefulWidget {
  final Function(String groupId, String groupName) onGroupSelected;

  const SocialGroupsView({
    super.key,
    required this.onGroupSelected,
  });

  @override
  State<SocialGroupsView> createState() => _SocialGroupsViewState();
}

class _SocialGroupsViewState extends State<SocialGroupsView> {
  String _tab = 'all'; // 'mine' | 'all'
  final List<SocialGroupSummary> _groups = [];
  bool _isLoading = true;
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadGroups();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadGroups() async {
    setState(() => _isLoading = true);
    final list = await SocialService().getGroups(
      scope: _tab,
      query: _searchQuery.isNotEmpty ? _searchQuery : null,
    );
    if (mounted) {
      setState(() {
        _groups.clear();
        _groups.addAll(list);
        _isLoading = false;
      });
    }
  }

  Future<void> _toggleJoin(SocialGroupSummary group) async {
    if (group.isMember) {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Rời khỏi nhóm'),
          content: Text('Bạn có chắc muốn rời khỏi nhóm "${group.name}" không?'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Huỷ')),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Rời nhóm', style: TextStyle(color: Colors.red)),
            ),
          ],
        ),
      );
      if (confirm == true) {
        await SocialService().leaveGroup(group.id);
        _loadGroups();
      }
    } else {
      // Nhóm công khai vào luôn; nhóm riêng tư cần gửi yêu cầu (màn nhóm có ô lời nhắn).
      if (group.privacy == 'private') {
        await _openGroup(group);
        return;
      }
      try {
        await SocialService().requestJoinGroup(group.id);
        if (mounted) AppToast.success(context, 'Bạn đã tham gia nhóm.');
      } catch (e) {
        if (mounted) AppToast.error(context, SocialService.errorText(e, 'Không tham gia được nhóm.'));
      }
      _loadGroups();
    }
  }

  /// Trang nhóm: bảng tin, thông báo, thành viên, yêu cầu tham gia, báo cáo vi phạm.
  Future<void> _openGroup(SocialGroupSummary group) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => SocialGroupScreen(groupId: group.id)));
    if (mounted) _loadGroups();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Search bar & Tabs
        Container(
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Column(
            children: [
              Container(
                height: scaledExtent(context, 36),
                decoration: BoxDecoration(
                  color: WebPalette.neutral100,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: TextField(
                  controller: _searchController,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (q) {
                    setState(() => _searchQuery = q.trim());
                    _loadGroups();
                  },
                  decoration: InputDecoration(
                    hintText: 'Tìm kiếm nhóm...',
                    hintStyle: const TextStyle(fontSize: 12.5, color: WebPalette.neutral400),
                    prefixIcon: const Icon(LucideIcons.search, size: 16, color: WebPalette.neutral400),
                    suffixIcon: _searchController.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(LucideIcons.x, size: 14, color: WebPalette.neutral400),
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _searchQuery = '');
                              _loadGroups();
                            },
                          )
                        : null,
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(vertical: 8),
                  ),
                  style: const TextStyle(fontSize: 13),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  ChoiceChip(
                    label: const Text('Tất cả nhóm'),
                    selected: _tab == 'all',
                    onSelected: (val) {
                      if (val && _tab != 'all') {
                        setState(() => _tab = 'all');
                        _loadGroups();
                      }
                    },
                    selectedColor: WebPalette.neutral100Xeff6ff,
                    labelStyle: TextStyle(
                      fontSize: 12.5,
                      fontWeight: _tab == 'all' ? FontWeight.bold : FontWeight.normal,
                      color: _tab == 'all' ? WebPalette.info500 : WebPalette.neutral600,
                    ),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: const Text('Nhóm của bạn'),
                    selected: _tab == 'mine',
                    onSelected: (val) {
                      if (val && _tab != 'mine') {
                        setState(() => _tab = 'mine');
                        _loadGroups();
                      }
                    },
                    selectedColor: WebPalette.neutral100Xeff6ff,
                    labelStyle: TextStyle(
                      fontSize: 12.5,
                      fontWeight: _tab == 'mine' ? FontWeight.bold : FontWeight.normal,
                      color: _tab == 'mine' ? WebPalette.info500 : WebPalette.neutral600,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),

        const Divider(height: 1, color: WebPalette.neutral200),

        // Groups List
        Expanded(
          child: RefreshIndicator(
            onRefresh: _loadGroups,
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _groups.isEmpty
                    ? Center(
                        child: Text(
                          _tab == 'mine' ? 'Bạn chưa tham gia nhóm nào.' : 'Chưa có nhóm nào được tạo.',
                          style: const TextStyle(fontSize: 13.5, color: WebPalette.neutral400),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(14, 14, 14, 80),
                        itemCount: _groups.length,
                        separatorBuilder: (_, index) => const SizedBox(height: 12),
                        itemBuilder: (context, index) {
                          final g = _groups[index];
                          final isPublic = g.privacy == 'public';

                          return Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: WebPalette.neutral200),
                              boxShadow: const [
                                BoxShadow(
                                  color: Color(0x04000000),
                                  blurRadius: 6,
                                  offset: Offset(0, 2),
                                ),
                              ],
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      width: 42,
                                      height: 42,
                                      decoration: BoxDecoration(
                                        color: WebPalette.neutral100Xeff6ff,
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: const Icon(LucideIcons.users, color: WebPalette.info500, size: 24),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            g.name,
                                            style: const TextStyle(
                                              fontSize: 14.5,
                                              fontWeight: FontWeight.bold,
                                              color: WebPalette.neutral900,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Row(
                                            children: [
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                                                decoration: BoxDecoration(
                                                  color: isPublic ? WebPalette.success50Xdcfce7 : WebPalette.primary100Xfef3c7,
                                                  borderRadius: BorderRadius.circular(4),
                                                ),
                                                child: Text(
                                                  isPublic ? 'Công khai' : 'Riêng tư',
                                                  style: TextStyle(
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.w600,
                                                    color: isPublic ? WebPalette.success500 : WebPalette.warning600Xd97706,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 6),
                                              Text(
                                                '${g.memberCount} thành viên · ${g.postCount} bài viết',
                                                style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                if (g.description != null && g.description!.isNotEmpty) ...[
                                  const SizedBox(height: 10),
                                  Text(
                                    g.description!,
                                    style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral600, height: 1.35),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                                const SizedBox(height: 12),
                                const Divider(height: 1, color: WebPalette.neutral100),
                                const SizedBox(height: 8),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.end,
                                  children: [
                                    if (g.isMember) ...[
                                      TextButton(
                                        onPressed: () => _toggleJoin(g),
                                        child: const Text('Rời nhóm', style: TextStyle(color: Colors.red, fontSize: 12.5)),
                                      ),
                                      TextButton(
                                        onPressed: () => _openGroup(g),
                                        child: Text(
                                          g.role == 'admin' ? 'Quản lý' : 'Chi tiết',
                                          style: const TextStyle(fontSize: 12.5),
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      ElevatedButton(
                                        onPressed: () => widget.onGroupSelected(g.id, g.name),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: WebPalette.info500,
                                          foregroundColor: Colors.white,
                                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                                          elevation: 0,
                                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                        ),
                                        child: const Text('Xem nhóm', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                                      ),
                                    ] else if (g.myJoinRequestId != null)
                                      OutlinedButton(
                                        onPressed: () => _openGroup(g),
                                        child: const Text('Đang chờ duyệt', style: TextStyle(fontSize: 12.5)),
                                      )
                                    else
                                      ElevatedButton(
                                        onPressed: () => _toggleJoin(g),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: WebPalette.success600X059669,
                                          foregroundColor: Colors.white,
                                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                                          elevation: 0,
                                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                        ),
                                        child: Text(g.privacy == 'private' ? 'Xin tham gia' : 'Tham gia', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          );
                        },
                      ),
          ),
        ),
      ],
    );
  }
}
