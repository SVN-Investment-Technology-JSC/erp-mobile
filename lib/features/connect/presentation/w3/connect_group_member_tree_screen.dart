import 'package:flutter/material.dart';

import '../../data/api/connect_w3_api.dart';
import '../../domain/connect_w3_models.dart';
import 'connect_w3_look.dart';

/// Mở màn 24 "Thành viên (n)" và cây người mời (hai phía).
Future<void> showConnectGroupMemberTree(BuildContext context, {required ConnectGroupW3Api api, required String conversationId, required String meId, VoidCallback? onChanged}) =>
    pushW3Screen<void>(context, ConnectGroupMemberTreeScreen(api: api, conversationId: conversationId, meId: meId, onChanged: onChanged));

/// Màn 24 "Thành viên (n)" và cây người mời (hai phía): người sáng lập ("Admin · Người sáng lập"), nhóm "Do X mời (n)", dòng "Qua QR · 02/12 · mời thêm 6 người",
/// "Qua link của Tuấn", người chờ duyệt kèm người mời [Duyệt] [Từ chối] (trưởng/phó), ⋯ → "Gỡ khỏi nhóm" (+ "Gỡ cả nhánh người X mời"), "Báo cáo spam" (truy ngược người mời).
class ConnectGroupMemberTreeScreen extends StatefulWidget {
  const ConnectGroupMemberTreeScreen({super.key, required this.api, required this.conversationId, required this.meId, this.onChanged});

  final ConnectGroupW3Api api;
  final String conversationId;
  final String meId;

  /// Thành viên đổi (gỡ, duyệt): màn thông tin nhóm phía sau tải lại.
  final VoidCallback? onChanged;

  @override
  State<ConnectGroupMemberTreeScreen> createState() => _ConnectGroupMemberTreeScreenState();
}

class _ConnectGroupMemberTreeScreenState extends State<ConnectGroupMemberTreeScreen> {
  ConnectMemberTree? _tree;
  ({String text, bool error})? _message;

  ConnectW3Side get _side => widget.api.side;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final t = await widget.api.tree(widget.conversationId);
      if (mounted) setState(() => _tree = t);
    } catch (e) {
      if (mounted) setState(() => _message = (text: connectW3ErrorText(e, 'Không tải được danh sách thành viên.'), error: true));
    }
  }

  Future<void> _run(Future<String> Function() action, String fallback) async {
    try {
      final text = await action();
      if (!mounted) return;
      setState(() => _message = (text: text, error: false));
      widget.onChanged?.call();
      await _load();
    } catch (e) {
      if (mounted) setState(() => _message = (text: connectW3ErrorText(e, fallback), error: true));
    }
  }

  bool _canRemove(ConnectTreeMember m) => (_tree?.canManage ?? false) && m.role != 'owner' && m.id != widget.meId && !(_side == ConnectW3Side.customer && m.isStaff);

  /// ⋯ của một thành viên: gỡ (kèm tuỳ chọn gỡ cả nhánh) và báo cáo spam.
  Future<void> _actions(ConnectTreeMember m) async {
    final picked = await showModalBottomSheet<_MemberAction>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _MemberActionsSheet(side: _side, member: m, canRemove: _canRemove(m)),
    );
    final branch = picked?.branch ?? false;
    final text = picked?.reason ?? '';
    if (!mounted || picked == null) return;
    if (picked!.remove) {
      await _run(() async {
        final n = await widget.api.remove(widget.conversationId, memberType: m.type, memberId: m.id, includeBranch: branch);
        return 'Đã gỡ $n người khỏi nhóm.';
      }, 'Không gỡ được thành viên.');
    } else {
      await _run(() async {
        final r = await widget.api.report(widget.conversationId, m.id, memberType: m.type, reason: text);
        return 'Đã báo cáo ${m.displayName}.${r.inviterChain.isNotEmpty ? ' Người mời: ${r.inviterChain.map((c) => c.name).join(' ← ')}.' : ''}';
      }, 'Không gửi được báo cáo.');
    }
  }

  Widget _row(ConnectTreeMember m, String? founderId) {
    final l = W3Look.of(context, _side);
    final line = m.line(founderId);
    final tag = m.roleTag;
    return W3Row(
      key: Key('treeMember_${m.type}_${m.id}'),
      side: _side,
      leading: W3Avatar(seed: m.id, name: m.displayName),
      trailing: m.id == widget.meId
          ? null
          : IconButton(
              key: Key('treeMore_${m.id}'),
              tooltip: 'Tuỳ chọn cho ${m.displayName}',
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              icon: Text('⋯', style: TextStyle(color: l.primary, fontSize: 20, fontWeight: FontWeight.w700)),
              onPressed: () => _actions(m),
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(m.id == widget.meId ? '${m.displayName} (bạn)' : m.displayName, style: TextStyle(fontWeight: m.founder ? FontWeight.w700 : FontWeight.w400)),
              if (tag != null) W3Tag(tag, blue: !m.founder),
              if (m.isStaff && _side == ConnectW3Side.customer) const W3Tag('Doanh nghiệp', blue: true),
            ],
          ),
          if (line.isNotEmpty) Text(line, style: l.mutedStyle),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = W3Look.of(context, _side);
    final t = _tree;
    final founderId = t?.founder?.id;
    return W3Scaffold(
      side: _side,
      title: 'Thành viên (${t?.total ?? '…'})',
      children: [
        if (_message != null) W3Message(side: _side, text: _message!.text, error: _message!.error),
        if (t == null && _message == null) Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('Đang tải…', style: l.mutedStyle))),
        if (t != null) ...[
          if (t.founder != null) _row(t.founder!, founderId),
          for (final g in t.groups) ...[
            Padding(padding: const EdgeInsets.only(top: 10, bottom: 2), child: Text(g.title, style: l.sectionStyle)),
            for (final m in g.members) _row(m, founderId),
          ],
          if (t.others.isNotEmpty) ...[
            Padding(padding: const EdgeInsets.only(top: 10, bottom: 2), child: Text('Thành viên khác (${t.others.length})', style: l.sectionStyle)),
            for (final m in t.others) _row(m, founderId),
          ],
          for (final p in t.pending)
            W3Row(
              key: Key('treePending_${p.customerId}'),
              side: _side,
              pending: true,
              leading: W3Avatar(seed: p.customerId, name: '?', text: '?'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Chờ duyệt: ${p.displayName}'),
                  Text(p.invitedBy != null ? 'Mời bởi ${connectShortName(p.invitedBy!.name)}' : 'Không rõ người mời', style: l.mutedStyle),
                  if (t.canManage)
                    Wrap(children: [
                      W3TextButton(
                        key: Key('treeApprove_${p.customerId}'),
                        side: _side,
                        label: '[Duyệt]',
                        onPressed: () => _run(() async {
                          await widget.api.decideJoin(widget.conversationId, p.customerId, approve: true);
                          return 'Đã duyệt ${p.displayName}.';
                        }, 'Không duyệt được.'),
                      ),
                      W3TextButton(
                        key: Key('treeReject_${p.customerId}'),
                        side: _side,
                        label: '[Từ chối]',
                        onPressed: () => _run(() async {
                          await widget.api.decideJoin(widget.conversationId, p.customerId, approve: false);
                          return 'Đã từ chối ${p.displayName}.';
                        }, 'Không từ chối được.'),
                      ),
                    ]),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text('Gỡ thành viên có thể kèm “gỡ cả nhánh người họ mời”. Báo cáo spam sẽ truy ngược người mời.', style: l.mutedStyle),
          ),
        ],
      ],
    );
  }
}

typedef _MemberAction = ({bool remove, bool branch, String reason});

/// Bảng ⋯ của một thành viên (giữ ô "Lý do" trong state riêng để không dùng controller đã huỷ khi bảng đang đóng).
class _MemberActionsSheet extends StatefulWidget {
  const _MemberActionsSheet({required this.side, required this.member, required this.canRemove});
  final ConnectW3Side side;
  final ConnectTreeMember member;
  final bool canRemove;

  @override
  State<_MemberActionsSheet> createState() => _MemberActionsSheetState();
}

class _MemberActionsSheetState extends State<_MemberActionsSheet> {
  final _reason = TextEditingController();
  bool _branch = false;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  void _done(bool remove) => Navigator.pop<_MemberAction>(context, (remove: remove, branch: _branch, reason: _reason.text));

  @override
  Widget build(BuildContext context) {
    final l = W3Look.of(context, widget.side);
    final m = widget.member;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(m.displayName, style: l.sectionStyle),
          const SizedBox(height: 8),
          if (widget.canRemove) ...[
            if (m.invitedCount > 0)
              W3Check(
                key: const Key('treeBranch'),
                side: widget.side,
                checked: _branch,
                label: 'Gỡ cả nhánh người ${connectShortName(m.displayName)} mời (${m.invitedCount}+)',
                onChanged: (v) => setState(() => _branch = v),
              ),
            W3Button(key: const Key('treeRemove'), side: widget.side, danger: true, label: 'Gỡ khỏi nhóm', onPressed: () => _done(true)),
            const SizedBox(height: 8),
          ],
          TextField(key: const Key('treeReason'), controller: _reason, maxLength: 500, decoration: l.input('Lý do (tuỳ chọn)').copyWith(counterText: '')),
          const SizedBox(height: 6),
          W3Button(key: const Key('treeReport'), side: widget.side, outline: true, label: 'Báo cáo spam', onPressed: () => _done(false)),
        ],
      ),
    );
  }
}
