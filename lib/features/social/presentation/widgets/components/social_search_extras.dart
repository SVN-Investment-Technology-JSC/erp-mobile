import 'package:flutter/material.dart';

import '../../../data/models/social_models.dart';
import '../../../data/services/social_service.dart';
import 'social_user_avatar.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Kết quả tìm kiếm về người và nhóm, đặt phía trên danh sách bài khi đang tìm (web `search-view.tsx`: tìm tổng hợp
/// gồm bài, người, nhóm; bài do bảng tin hiển thị). Bấm người mở trang cá nhân, bấm nhóm mở trang nhóm.
class SocialSearchExtras extends StatefulWidget {
  final String query;
  final void Function(String userId) onOpenPerson;
  final void Function(String groupId) onOpenGroup;

  const SocialSearchExtras({
    super.key,
    required this.query,
    required this.onOpenPerson,
    required this.onOpenGroup,
  });

  @override
  State<SocialSearchExtras> createState() => _SocialSearchExtrasState();
}

class _SocialSearchExtrasState extends State<SocialSearchExtras> {
  List<SocialUserRef> _people = const [];
  List<SocialGroupSummary> _groups = const [];
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant SocialSearchExtras oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.query != widget.query) _load();
  }

  Future<void> _load() async {
    final mine = ++_generation;
    try {
      final overview = await SocialService().searchOverview(widget.query);
      if (!mounted || mine != _generation) return;
      setState(() {
        _people = overview.people;
        _groups = overview.groups;
      });
    } catch (_) {
      if (mounted && mine == _generation) {
        setState(() {
          _people = const [];
          _groups = const [];
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_people.isEmpty && _groups.isEmpty) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: WebPalette.neutral200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_people.isNotEmpty) ...[
            const _Heading('Mọi người'),
            for (final user in _people)
              ListTile(
                dense: true,
                leading: SocialUserAvatar(user: user, radius: 16),
                title: Text(user.name, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                subtitle: Text(
                  [
                    if ((user.position ?? '').isNotEmpty) user.position!,
                    if ((user.unitName ?? '').isNotEmpty) user.unitName!,
                  ].join(' · '),
                  style: const TextStyle(fontSize: 12, color: WebPalette.neutral500),
                ),
                onTap: user.id.isEmpty ? null : () => widget.onOpenPerson(user.id),
              ),
          ],
          if (_groups.isNotEmpty) ...[
            const _Heading('Nhóm'),
            for (final group in _groups)
              ListTile(
                dense: true,
                leading: const Icon(LucideIcons.users, color: WebPalette.info500),
                title: Text(group.name, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                subtitle: Text(
                  '${group.privacy == 'private' ? 'Riêng tư' : 'Công khai'} · ${group.memberCount} thành viên',
                  style: const TextStyle(fontSize: 12, color: WebPalette.neutral500),
                ),
                onTap: () => widget.onOpenGroup(group.id),
              ),
          ],
        ],
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  final String text;

  const _Heading(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
        child: Text(text, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: WebPalette.neutral600)),
      );
}
