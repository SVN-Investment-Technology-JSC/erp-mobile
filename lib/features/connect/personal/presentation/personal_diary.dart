import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

import '../../data/api/connect_http.dart';
import '../../presentation/connect_style.dart';
import '../data/personal_space_controller.dart';
import '../domain/personal_models.dart';

/// Nhật ký cá nhân: "👥 Cộng đồng" (bài của bạn bè + của tôi) / "📔 Của tôi". Viết (chữ, phạm vi Riêng tư / Cộng đồng), thích, bình luận.
class PersonalDiary extends StatefulWidget {
  const PersonalDiary({super.key, required this.controller, this.embedded = false});
  final PersonalSpaceController controller;
  final bool embedded;

  @override
  State<PersonalDiary> createState() => _PersonalDiaryState();
}

class _PersonalDiaryState extends State<PersonalDiary> with SingleTickerProviderStateMixin {
  PersonalSpaceController get _c => widget.controller;
  late final TabController _tabs = TabController(length: 2, vsync: this)..addListener(_onTab);
  final Map<String, List<ConnectDiaryPost>> _byScope = {};
  String? _error;
  bool _loading = false;

  String get _scope => _tabs.index == 0 ? 'feed' : 'mine';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  void _onTab() {
    if (!_tabs.indexIsChanging) _load();
  }

  @override
  void dispose() {
    _tabs.removeListener(_onTab);
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (!await _c.ensureSession()) {
        if (mounted) setState(() => _error = 'Chưa mở được vùng Cá nhân.');
        return;
      }
      final page = await _c.api.diary(scope: _scope);
      if (mounted) setState(() => _byScope[_scope] = page.items);
    } on ConnectApiException catch (e) {
      if (mounted) setState(() => _error = e.message ?? 'Không tải được nhật ký.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _toggleLike(ConnectDiaryPost post) async {
    final list = _byScope[_scope];
    if (list == null) return;
    final want = !post.liked;
    try {
      final updated = await _c.api.likeDiary(post.id, want);
      final i = list.indexWhere((x) => x.id == post.id);
      if (i >= 0 && mounted) setState(() => list[i] = updated);
    } on ConnectApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message ?? 'Không thích được.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = ConnectPalette.of(context);
    final list = _byScope[_scope];
    final body = Column(
      children: [
        TabBar(
          controller: _tabs,
          labelColor: p.brand,
          unselectedLabelColor: p.muted,
          indicatorColor: p.brand,
          tabs: const [Tab(text: '👥 Cộng đồng'), Tab(text: '📔 Của tôi')],
        ),
        Expanded(
          child: _error != null
              ? Center(child: Text(_error!, style: TextStyle(color: p.danger)))
              : list == null || (_loading && list.isEmpty)
                  ? const Center(child: CircularProgressIndicator())
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView(
                        key: const Key('diaryList'),
                        padding: const EdgeInsets.fromLTRB(14, 10, 14, 24),
                        children: [
                          if (list.isEmpty)
                            Padding(padding: const EdgeInsets.symmetric(vertical: 30), child: Text('Chưa có bài viết nào.', textAlign: TextAlign.center, style: TextStyle(color: p.muted)))
                          else
                            for (final post in list) _postCard(p, post),
                        ],
                      ),
                    ),
        ),
      ],
    );
    final fab = FloatingActionButton(
      key: const Key('diaryCompose'),
      backgroundColor: p.brand,
      onPressed: _compose,
      child: BrandSlotIcon.lucide(MobileIconSlots.connectPortalPersonalDiaryCompose, LucideIcons.penLine, color: Colors.white),
    );
    if (widget.embedded) {
      return Stack(children: [body, Positioned(right: 16, bottom: 16, child: fab)]);
    }
    return Scaffold(
      backgroundColor: p.bg,
      appBar: AppBar(title: Text('Nhật ký', style: TextStyle(color: p.ink)), backgroundColor: p.card, foregroundColor: p.ink, elevation: 0),
      body: body,
      floatingActionButton: fab,
    );
  }

  Widget _postCard(ConnectPalette p, ConnectDiaryPost post) => Container(
        key: Key('diaryPost_${post.id}'),
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: p.card, borderRadius: BorderRadius.circular(14), border: Border.all(color: p.line)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ConnectAvatar(name: post.authorName, size: 36),
                const SizedBox(width: 10),
                Expanded(child: Text(post.authorName, style: TextStyle(fontWeight: FontWeight.w700, color: p.ink))),
                BrandSlotIcon.lucide(post.visibility == DiaryVisibility.private ? MobileIconSlots.connectPortalPersonalVisibilityPrivate : MobileIconSlots.connectPortalPersonalVisibilityFriends, post.visibility == DiaryVisibility.private ? LucideIcons.lock : LucideIcons.users, size: 14, color: p.muted),
                const SizedBox(width: 4),
                Text(connectShortTime(post.createdAt), style: TextStyle(fontSize: 11, color: p.muted)),
              ],
            ),
            if (post.body.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(post.body, style: TextStyle(color: p.ink, height: 1.4))),
            if (post.media.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final m in post.media)
                      if ((m.url ?? '').startsWith('https://'))
                        ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.network(m.url!, width: 92, height: 92, fit: BoxFit.cover)),
                  ],
                ),
              ),
            const SizedBox(height: 6),
            Row(
              children: [
                TextButton.icon(
                  key: Key('diaryLike_${post.id}'),
                  onPressed: () => _toggleLike(post),
                  icon: BrandSlotIcon.lucide(MobileIconSlots.connectPortalPersonalDiaryLike, post.liked ? LucideIcons.heart : LucideIcons.heart, size: 16, color: post.liked ? p.danger : p.muted),
                  label: Text('${post.likeCount}', style: TextStyle(color: p.muted)),
                ),
                TextButton.icon(
                  key: Key('diaryComment_${post.id}'),
                  onPressed: () => _openComments(post),
                  icon: BrandSlotIcon.lucide(MobileIconSlots.connectPortalPersonalDiaryComment, LucideIcons.messageCircle, size: 16, color: p.muted),
                  label: Text('${post.commentCount}', style: TextStyle(color: p.muted)),
                ),
              ],
            ),
          ],
        ),
      );

  Future<void> _compose() async {
    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _DiaryComposeSheet(controller: _c),
    );
    if (created == true) await _load();
  }

  Future<void> _openComments(ConnectDiaryPost post) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _DiaryCommentsSheet(controller: _c, post: post),
    );
    await _load();
  }
}

class _DiaryComposeSheet extends StatefulWidget {
  const _DiaryComposeSheet({required this.controller});
  final PersonalSpaceController controller;

  @override
  State<_DiaryComposeSheet> createState() => _DiaryComposeSheetState();
}

class _DiaryComposeSheetState extends State<_DiaryComposeSheet> {
  final _body = TextEditingController();
  DiaryVisibility _visibility = DiaryVisibility.byPrivacy;
  bool _posting = false;
  String? _error;

  @override
  void dispose() {
    _body.dispose();
    super.dispose();
  }

  Future<void> _post() async {
    final text = _body.text.trim();
    if (text.isEmpty) {
      setState(() => _error = 'Nhập nội dung.');
      return;
    }
    setState(() {
      _posting = true;
      _error = null;
    });
    try {
      if (!await widget.controller.ensureSession()) return;
      await widget.controller.api.createDiaryPost(body: text, visibility: _visibility);
      if (mounted) Navigator.of(context).pop(true);
    } on ConnectApiException catch (e) {
      if (mounted) setState(() => _error = e.message ?? 'Không đăng được.');
    } finally {
      if (mounted) setState(() => _posting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = ConnectPalette.of(context);
    Widget vChip(DiaryVisibility v, String label) => ChoiceChip(
          label: Text(label),
          selected: _visibility == v,
          onSelected: (_) => setState(() => _visibility = v),
          selectedColor: p.brandSoft,
          labelStyle: TextStyle(color: _visibility == v ? p.brand : p.ink, fontSize: 12.5),
        );
    return Container(
      decoration: BoxDecoration(color: p.bg, borderRadius: const BorderRadius.vertical(top: Radius.circular(18))),
      padding: EdgeInsets.fromLTRB(20, 10, 20, MediaQuery.of(context).viewInsets.bottom + 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: p.line, borderRadius: BorderRadius.circular(2)))),
          const SizedBox(height: 14),
          Text('Viết nhật ký', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: p.ink)),
          const SizedBox(height: 12),
          TextField(
            key: const Key('diaryBody'),
            controller: _body,
            maxLines: 5,
            minLines: 3,
            decoration: p.input('Bạn đang nghĩ gì?'),
          ),
          const SizedBox(height: 12),
          Wrap(spacing: 8, children: [
            vChip(DiaryVisibility.private, '🔒 Riêng tư'),
            vChip(DiaryVisibility.community, '👥 Cộng đồng'),
            vChip(DiaryVisibility.byPrivacy, 'Theo cài đặt riêng tư'),
          ]),
          if (_error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, style: TextStyle(color: p.danger))),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton(key: const Key('diaryPost'), style: p.primary(), onPressed: _posting ? null : _post, child: Text(_posting ? 'Đang đăng…' : 'Đăng')),
          ),
        ],
      ),
    );
  }
}

class _DiaryCommentsSheet extends StatefulWidget {
  const _DiaryCommentsSheet({required this.controller, required this.post});
  final PersonalSpaceController controller;
  final ConnectDiaryPost post;

  @override
  State<_DiaryCommentsSheet> createState() => _DiaryCommentsSheetState();
}

class _DiaryCommentsSheetState extends State<_DiaryCommentsSheet> {
  final _input = TextEditingController();
  List<DiaryComment>? _comments;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final list = await widget.controller.api.listComments(widget.post.id);
      if (mounted) setState(() => _comments = list);
    } catch (_) {
      if (mounted) setState(() => _comments = const []);
    }
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty) return;
    setState(() => _sending = true);
    try {
      final list = await widget.controller.api.addComment(widget.post.id, text);
      _input.clear();
      if (mounted) setState(() => _comments = list);
    } on ConnectApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message ?? 'Không gửi được.')));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = ConnectPalette.of(context);
    final comments = _comments;
    return Container(
      decoration: BoxDecoration(color: p.bg, borderRadius: const BorderRadius.vertical(top: Radius.circular(18))),
      padding: EdgeInsets.fromLTRB(16, 10, 16, MediaQuery.of(context).viewInsets.bottom + 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 40, height: 4, decoration: BoxDecoration(color: p.line, borderRadius: BorderRadius.circular(2))),
          const SizedBox(height: 10),
          Text('Bình luận', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: p.ink)),
          const SizedBox(height: 8),
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.4),
            child: comments == null
                ? const Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator())
                : comments.isEmpty
                    ? Padding(padding: const EdgeInsets.all(16), child: Text('Chưa có bình luận.', style: TextStyle(color: p.muted)))
                    : ListView(
                        shrinkWrap: true,
                        children: [
                          for (final c in comments)
                            ListTile(
                              dense: true,
                              leading: ConnectAvatar(name: c.authorName, size: 32),
                              title: Text(c.authorName, style: TextStyle(color: p.ink, fontSize: 13, fontWeight: FontWeight.w600)),
                              subtitle: Text(c.body, style: TextStyle(color: p.muted)),
                            ),
                        ],
                      ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(child: TextField(key: const Key('commentInput'), controller: _input, decoration: p.input('Viết bình luận…'))),
              const SizedBox(width: 8),
              IconButton(
                key: const Key('commentSend'),
                onPressed: _sending ? null : _send,
                icon: BrandSlotIcon.lucide(MobileIconSlots.connectPortalPersonalCommentSend, LucideIcons.send, color: p.brand),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
