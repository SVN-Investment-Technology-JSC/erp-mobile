import 'package:flutter/material.dart';

import '../../data/models/social_extra_models.dart';
import '../../data/services/social_service.dart';
import '../widgets/components/social_common_widgets.dart';
import '../widgets/components/social_user_avatar.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

const _kMuted = WebPalette.neutral500;
const _kText = WebPalette.neutral900;
const _kBg = WebPalette.neutral100;

/// Sinh nhật sắp tới nhóm theo tháng (web trang `/birthday`, `birthday-view.tsx`; API `GET /birthdays/upcoming`).
/// Lọc theo tên hoặc đơn vị, chọn số tháng tính từ tháng hiện tại.
class SocialBirthdaysScreen extends StatefulWidget {
  const SocialBirthdaysScreen({super.key});

  @override
  State<SocialBirthdaysScreen> createState() => _SocialBirthdaysScreenState();
}

class _SocialBirthdaysScreenState extends State<SocialBirthdaysScreen> {
  static const _monthOptions = [1, 3, 6, 12];

  final TextEditingController _search = TextEditingController();
  SocialBirthdaysUpcoming? _data;
  int _months = 3;
  bool _loading = true;
  String? _error;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final mine = ++_generation;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await SocialService().getBirthdaysUpcoming(months: _months, query: _search.text);
      if (!mounted || mine != _generation) return;
      setState(() {
        _data = data;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || mine != _generation) return;
      setState(() {
        _error = SocialService.errorText(e, 'Không tải được danh sách sinh nhật.');
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    return Scaffold(
      backgroundColor: _kBg,
      appBar: AppBar(title: const Text('Sinh nhật')),
      body: Column(
        children: [
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            child: Column(
              children: [
                TextField(
                  controller: _search,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => _load(),
                  decoration: InputDecoration(
                    hintText: 'Tìm theo tên hoặc đơn vị',
                    prefixIcon: const Icon(LucideIcons.search, size: 18),
                    isDense: true,
                    filled: true,
                    fillColor: _kBg,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    for (final months in _monthOptions) ...[
                      ChoiceChip(
                        label: Text(months == 12 ? 'Cả năm' : '$months tháng', style: const TextStyle(fontSize: 12.5)),
                        selected: _months == months,
                        onSelected: (_) {
                          if (_months == months) return;
                          setState(() => _months = months);
                          _load();
                        },
                      ),
                      const SizedBox(width: 6),
                    ],
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: _loading && data == null
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: _load,
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
                      children: [
                        if (_error != null) SocialErrorView(message: _error!, onRetry: _load, compact: true),
                        if (_error == null && data != null && data.groups.isEmpty)
                          const SocialEmptyLine('Không có sinh nhật nào trong khoảng thời gian này.'),
                        if (data != null)
                          for (final group in data.groups) ...[
                            Padding(
                              padding: const EdgeInsets.fromLTRB(4, 8, 4, 6),
                              child: Text(
                                'Tháng ${group.month}/${group.year}',
                                style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: _kText),
                              ),
                            ),
                            for (final entry in group.items) _BirthdayTile(entry: entry),
                          ],
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _BirthdayTile extends StatelessWidget {
  final SocialBirthdayEntry entry;

  const _BirthdayTile({required this.entry});

  @override
  Widget build(BuildContext context) {
    final day = '${entry.day.toString().padLeft(2, '0')}/${entry.month.toString().padLeft(2, '0')}';
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(
        color: entry.isToday ? WebPalette.warning50Xfff7ed : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: entry.isToday ? Border.all(color: WebPalette.warning200Xfed7aa) : null,
      ),
      child: ListTile(
        dense: true,
        leading: SocialUserAvatar(user: entry.user, radius: 18),
        title: Text(entry.user.name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
        subtitle: Text(
          [
            if ((entry.user.unitName ?? '').isNotEmpty) entry.user.unitName!,
            if (entry.age != null) 'Tròn ${entry.age} tuổi',
          ].join(' · '),
          style: const TextStyle(fontSize: 12, color: _kMuted),
        ),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(day, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: _kText)),
            Text(
              socialBirthdayWhen(entry),
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: entry.isToday ? FontWeight.w700 : FontWeight.w400,
                color: entry.isToday ? WebPalette.warning500Xea580c : _kMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
