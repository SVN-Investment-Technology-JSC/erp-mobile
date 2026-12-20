import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../shared/widgets/app_bottom_sheet.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../chat/data/services/chat_service.dart';
import '../../../chat/presentation/screens/chat_thread_screen.dart';
import '../../data/models/social_directory_models.dart';
import '../../data/models/social_models.dart';
import '../../data/services/social_service.dart';
import '../widgets/components/social_common_widgets.dart';
import '../widgets/components/social_user_avatar.dart';
import '../../../../core/theme/text_scale.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

const _kMuted = WebPalette.neutral500;
const _kText = WebPalette.neutral900;
const _kBg = WebPalette.neutral100;
const _kBlue = WebPalette.info500;
const _kGreen = WebPalette.success500;

/// Tải danh bạ; `force` bỏ qua bộ nhớ (kéo để làm mới). Tách ra để test thay bằng dữ liệu giả.
typedef SocialDirectoryLoader = Future<SocialDirectory> Function({bool force});

/// Mở một đường dẫn ngoài app (tel:, sms:, mailto:); false nếu không mở được.
typedef SocialDirectoryLauncher = Future<bool> Function(Uri uri);

/// Nhắn chat nội bộ với người trong danh bạ.
typedef SocialDirectoryChatOpener = Future<void> Function(BuildContext context, SocialDirectoryPerson person);

Future<bool> _defaultLauncher(Uri uri) async {
  try {
    return await launchUrl(uri);
  } catch (_) {
    return false;
  }
}

Future<void> _defaultChatOpener(BuildContext context, SocialDirectoryPerson person) async {
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context);
  final conversation = await ChatService().createDirectChat(person.userId);
  if (conversation == null) {
    messenger.showSnackBar(const SnackBar(content: Text('Không mở được cuộc trò chuyện.')));
    return;
  }
  await navigator.push<void>(
    MaterialPageRoute(builder: (_) => ChatThreadScreen(conversation: conversation, title: person.name)),
  );
}

/// Danh bạ nhân viên của Mạng nội bộ (web trang danh bạ; API `GET /directory`): tra số điện thoại, phòng ban, chức danh nhanh nhất.
/// Tìm tức thì ở máy (bỏ dấu tiếng Việt), lọc theo phòng ban, nhóm theo phòng ban hoặc A–Z; bấm một người để gọi, nhắn, sao chép.
class SocialDirectoryScreen extends StatefulWidget {
  final SocialDirectoryLoader? loader;
  final SocialDirectoryLauncher? launcher;
  final SocialDirectoryChatOpener? chatOpener;

  const SocialDirectoryScreen({super.key, this.loader, this.launcher, this.chatOpener});

  @override
  State<SocialDirectoryScreen> createState() => _SocialDirectoryScreenState();
}

class _SocialDirectoryScreenState extends State<SocialDirectoryScreen> {
  final TextEditingController _search = TextEditingController();
  SocialDirectory? _data;
  bool _loading = true;
  bool _refreshing = false;
  String? _error;
  String? _unit;
  SocialDirectoryGrouping _grouping = SocialDirectoryGrouping.unit;
  int _generation = 0;

  SocialDirectoryLoader get _loader => widget.loader ?? ({bool force = false}) => SocialService().getDirectory(force: force);
  SocialDirectoryLauncher get _launcher => widget.launcher ?? _defaultLauncher;
  SocialDirectoryChatOpener get _chatOpener => widget.chatOpener ?? _defaultChatOpener;

  @override
  void initState() {
    super.initState();
    // Đã tải rồi thì hiện ngay bản trong bộ nhớ (kể cả hết hạn), rồi làm mới nền.
    final cached = widget.loader == null ? SocialService().cachedDirectory : null;
    if (cached != null) {
      _data = cached;
      _loading = false;
    }
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load({bool force = false}) async {
    final mine = ++_generation;
    setState(() {
      _error = null;
      if (_data == null) _loading = true;
      _refreshing = _data != null;
    });
    try {
      final data = await _loader(force: force);
      if (!mounted || mine != _generation) return;
      setState(() {
        _data = data;
        _loading = false;
        _refreshing = false;
        // Phòng ban đang lọc không còn trong dữ liệu mới: bỏ lọc.
        if (_unit != null && !data.people.any((p) => p.unitLabel == _unit)) _unit = null;
      });
    } catch (e) {
      if (!mounted || mine != _generation) return;
      setState(() {
        _loading = false;
        _refreshing = false;
        // Có dữ liệu cũ thì giữ nguyên và chỉ báo nhẹ; chưa có gì thì hiện lỗi kèm Thử lại.
        if (_data == null) _error = SocialService.errorText(e, 'Không tải được danh bạ.');
      });
      if (_data != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Không làm mới được danh bạ.')));
      }
    }
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text), duration: const Duration(seconds: 2)));
  }

  Future<void> _open(Uri uri, String failure) async {
    final ok = await _launcher(uri);
    if (!ok) _snack(failure);
  }

  Future<void> _call(SocialDirectoryPerson person) =>
      _open(Uri(scheme: 'tel', path: person.dialNumber), 'Không mở được ứng dụng gọi điện.');

  Future<void> _copy(SocialDirectoryPerson person) async {
    await Clipboard.setData(ClipboardData(text: person.dialNumber));
    _snack('Đã sao chép số điện thoại');
  }

  void _showPerson(SocialDirectoryPerson person) {
    final myId = AuthProvider.instance?.userId ?? '';
    showAppModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (sheet) => _PersonSheet(
        person: person,
        canChat: person.userId.isNotEmpty && person.userId.toLowerCase() != myId.toLowerCase(),
        onCall: () {
          Navigator.pop(sheet);
          _call(person);
        },
        onSms: () {
          Navigator.pop(sheet);
          _open(Uri(scheme: 'sms', path: person.dialNumber), 'Không mở được ứng dụng nhắn tin.');
        },
        onCopy: () {
          Navigator.pop(sheet);
          _copy(person);
        },
        onEmail: () {
          Navigator.pop(sheet);
          _open(Uri(scheme: 'mailto', path: person.email), 'Không mở được ứng dụng email.');
        },
        onChat: () {
          Navigator.pop(sheet);
          _chatOpener(context, person);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    final people = data?.people ?? const <SocialDirectoryPerson>[];
    final query = _search.text;
    // Đếm theo ô tìm hiện tại (chưa tính phòng ban đang chọn) để chip luôn cho biết bấm vào sẽ còn bao nhiêu người.
    final searched = socialDirectoryFilter(people, query: query);
    final unitCounts = socialDirectoryUnitCounts(searched);
    final shown = _unit == null ? searched : searched.where((p) => p.unitLabel == _unit).toList();
    final groups = socialDirectoryGroups(shown, _grouping);

    return Scaffold(
      backgroundColor: _kBg,
      appBar: AppBar(title: const Text(socialDirectoryTitle)),
      body: Column(
        children: [
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  key: const Key('directorySearch'),
                  controller: _search,
                  textInputAction: TextInputAction.search,
                  onChanged: (_) => setState(() {}),
                  style: const TextStyle(fontSize: 15),
                  decoration: InputDecoration(
                    hintText: 'Tìm tên, số điện thoại, phòng ban, chức danh',
                    hintStyle: const TextStyle(fontSize: 13.5, color: WebPalette.neutral400),
                    prefixIcon: const Icon(LucideIcons.search, size: 22),
                    suffixIcon: query.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Xoá tìm kiếm',
                            icon: const Icon(LucideIcons.x, size: 18),
                            onPressed: () => setState(_search.clear),
                          ),
                    isDense: true,
                    filled: true,
                    fillColor: _kBg,
                    contentPadding: const EdgeInsets.symmetric(vertical: 13),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                  ),
                ),
                const SizedBox(height: 8),
                if (data != null) _unitChips(searched.length, unitCounts),
                if (data != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2, bottom: 6),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: Text(
                            _refreshing ? '${shown.length} người · đang cập nhật…' : '${shown.length} người',
                            style: const TextStyle(fontSize: 12.5, color: _kMuted, fontWeight: FontWeight.w500),
                          ),
                        ),
                        // Chữ hệ thống phóng to thì nút nhóm co lại thay vì tràn dòng.
                        Flexible(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerRight, child: _groupToggle())),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const Divider(height: 1, color: WebPalette.neutral200),
          Expanded(child: _body(data, groups)),
        ],
      ),
    );
  }

  Widget _unitChips(int total, List<MapEntry<String, int>> counts) {
    return SizedBox(
      height: scaledExtent(context, 38),
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          _chip('Tất cả', total, _unit == null, () => setState(() => _unit = null)),
          for (final entry in counts)
            if (entry.value > 0 || entry.key == _unit)
              _chip(entry.key, entry.value, _unit == entry.key, () => setState(() => _unit = entry.key)),
        ],
      ),
    );
  }

  Widget _chip(String label, int count, bool selected, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: ChoiceChip(
        label: Text('$label · $count', style: TextStyle(fontSize: 12.5, color: selected ? Colors.white : _kText)),
        selected: selected,
        showCheckmark: false,
        selectedColor: _kBlue,
        backgroundColor: WebPalette.neutral50,
        side: BorderSide(color: selected ? _kBlue : WebPalette.neutral200),
        visualDensity: VisualDensity.compact,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        onSelected: (_) => onTap(),
      ),
    );
  }

  Widget _groupToggle() {
    Widget option(String label, IconData icon, SocialDirectoryGrouping value) {
      final selected = _grouping == value;
      return InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => setState(() => _grouping = value),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          decoration: BoxDecoration(
            color: selected ? WebPalette.info100Xdbeafe : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: selected ? _kBlue : _kMuted),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: selected ? _kBlue : _kMuted),
              ),
            ],
          ),
        ),
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        option('Phòng ban', LucideIcons.building2, SocialDirectoryGrouping.unit),
        const SizedBox(width: 2),
        option('A–Z', LucideIcons.arrowDownAZ, SocialDirectoryGrouping.letter),
      ],
    );
  }

  Widget _body(SocialDirectory? data, List<SocialDirectoryGroup> groups) {
    if (_loading && data == null) return const Center(child: CircularProgressIndicator());
    if (data == null) {
      return SocialErrorView(message: _error ?? 'Không tải được danh bạ.', onRetry: () => _load(force: true));
    }
    return RefreshIndicator(
      onRefresh: () => _load(force: true),
      child: groups.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                SocialEmptyLine(
                  data.people.isEmpty ? 'Chưa có nhân viên nào trong danh bạ.' : 'Không tìm thấy ai phù hợp.',
                ),
              ],
            )
          : CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              slivers: [
                for (final group in groups)
                  SliverMainAxisGroup(
                    slivers: [
                      SliverPersistentHeader(pinned: true, delegate: _GroupHeader(group.title, group.people.length)),
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
                        sliver: SliverList.builder(
                          itemCount: group.people.length,
                          itemBuilder: (_, i) => _PersonTile(
                            person: group.people[i],
                            showUnit: _grouping != SocialDirectoryGrouping.unit,
                            onTap: () => _showPerson(group.people[i]),
                            onCall: () => _call(group.people[i]),
                          ),
                        ),
                      ),
                    ],
                  ),
                const SliverToBoxAdapter(child: SizedBox(height: 24)),
              ],
            ),
    );
  }
}

class _GroupHeader extends SliverPersistentHeaderDelegate {
  final String title;
  final int count;

  const _GroupHeader(this.title, this.count);

  @override
  double get minExtent => 34;

  @override
  double get maxExtent => 34;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    return Container(
      color: _kBg,
      alignment: Alignment.centerLeft,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Flexible(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: _kText),
            ),
          ),
          const SizedBox(width: 6),
          Text('$count', style: const TextStyle(fontSize: 12, color: _kMuted, fontWeight: FontWeight.w500)),
        ],
      ),
    );
  }

  @override
  bool shouldRebuild(covariant _GroupHeader old) => old.title != title || old.count != count;
}

class _PersonTile extends StatelessWidget {
  final SocialDirectoryPerson person;

  /// Khi nhóm theo A–Z thì dòng cần ghi cả phòng ban; nhóm theo phòng ban thì chỉ ghi chức danh.
  final bool showUnit;
  final VoidCallback onTap;
  final VoidCallback onCall;

  const _PersonTile({required this.person, required this.showUnit, required this.onTap, required this.onCall});

  @override
  Widget build(BuildContext context) {
    final sub = showUnit ? person.subtitle : (person.position ?? '');
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: WebPalette.neutral200Xe8edf3),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
            child: Row(
              children: [
                SocialUserAvatar(user: SocialUserRef(id: person.userId, name: person.name), radius: 22),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        person.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: _kText),
                      ),
                      if (sub.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 1),
                          child: Text(
                            sub,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12, color: _kMuted),
                          ),
                        ),
                      const SizedBox(height: 4),
                      person.hasPhone
                          ? Row(
                              children: [
                                const Icon(LucideIcons.phone, size: 13, color: _kGreen),
                                const SizedBox(width: 5),
                                Flexible(
                                  child: Text(
                                    person.phone!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: _kText),
                                  ),
                                ),
                              ],
                            )
                          : const Text(
                              'Chưa cập nhật số điện thoại',
                              style: TextStyle(fontSize: 12, fontStyle: FontStyle.italic, color: WebPalette.neutral400),
                            ),
                    ],
                  ),
                ),
                IconButton(
                  key: Key('call-${person.userId}'),
                  tooltip: 'Gọi ${person.name}',
                  onPressed: person.hasPhone ? onCall : null,
                  style: IconButton.styleFrom(
                    backgroundColor: person.hasPhone ? WebPalette.success50Xdcfce7 : WebPalette.neutral100,
                    foregroundColor: _kGreen,
                    disabledForegroundColor: WebPalette.neutral300,
                  ),
                  icon: const Icon(LucideIcons.phone, size: 20),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Thẻ chi tiết một người: avatar lớn, thông tin đầy đủ, hành động gọi / nhắn / sao chép / email / chat.
class _PersonSheet extends StatelessWidget {
  final SocialDirectoryPerson person;
  final bool canChat;
  final VoidCallback onCall;
  final VoidCallback onSms;
  final VoidCallback onCopy;
  final VoidCallback onEmail;
  final VoidCallback onChat;

  const _PersonSheet({
    required this.person,
    required this.canChat,
    required this.onCall,
    required this.onSms,
    required this.onCopy,
    required this.onEmail,
    required this.onChat,
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(color: WebPalette.neutral200, borderRadius: BorderRadius.circular(2)),
            ),
            const SizedBox(height: 18),
            SocialUserAvatar(user: SocialUserRef(id: person.userId, name: person.name), radius: 38),
            const SizedBox(height: 12),
            Text(
              person.name,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: _kText),
            ),
            if (person.subtitle.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(
                  person.subtitle,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 13, color: _kMuted),
                ),
              ),
            if (person.employeeCode != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  decoration: BoxDecoration(color: _kBg, borderRadius: BorderRadius.circular(20)),
                  child: Text(
                    'Mã nhân viên ${person.employeeCode}',
                    style: const TextStyle(fontSize: 11.5, color: _kMuted, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            const SizedBox(height: 16),
            _InfoRow(
              icon: LucideIcons.phone,
              color: _kGreen,
              label: 'Điện thoại',
              value: person.hasPhone ? person.phone! : 'Chưa cập nhật',
              muted: !person.hasPhone,
            ),
            if (person.email != null)
              _InfoRow(icon: LucideIcons.mail, color: _kBlue, label: 'Email', value: person.email!),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                key: const Key('sheetCall'),
                onPressed: person.hasPhone ? onCall : null,
                style: FilledButton.styleFrom(
                  backgroundColor: _kGreen,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                icon: const Icon(LucideIcons.phone, size: 20),
                label: Text(person.hasPhone ? 'Gọi ${person.phone}' : 'Chưa có số để gọi'),
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                _ActionChip(key: const Key('sheetSms'), icon: LucideIcons.messageSquareMore, label: 'Nhắn SMS', onTap: person.hasPhone ? onSms : null),
                _ActionChip(key: const Key('sheetCopy'), icon: LucideIcons.copy, label: 'Sao chép số', onTap: person.hasPhone ? onCopy : null),
                if (person.email != null)
                  _ActionChip(key: const Key('sheetEmail'), icon: LucideIcons.mail, label: 'Gửi email', onTap: onEmail),
                if (canChat)
                  _ActionChip(key: const Key('sheetChat'), icon: LucideIcons.messageCircle, label: 'Chat nội bộ', onTap: onChat),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final String value;
  final bool muted;

  const _InfoRow({required this.icon, required this.color, required this.label, required this.value, this.muted = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(color: WebPalette.neutral50, borderRadius: BorderRadius.circular(12)),
      child: Row(
        children: [
          Icon(icon, size: 20, color: muted ? WebPalette.neutral300 : color),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: const TextStyle(fontSize: 11.5, color: _kMuted)),
                const SizedBox(height: 1),
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    fontStyle: muted ? FontStyle.italic : FontStyle.normal,
                    color: muted ? WebPalette.neutral400 : _kText,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  const _ActionChip({super.key, required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return ActionChip(
      avatar: Icon(icon, size: 17, color: onTap == null ? WebPalette.neutral300 : _kBlue),
      label: Text(label, style: TextStyle(fontSize: 13, color: onTap == null ? WebPalette.neutral400 : _kText)),
      onPressed: onTap,
      backgroundColor: Colors.white,
      side: const BorderSide(color: WebPalette.neutral200),
    );
  }
}
