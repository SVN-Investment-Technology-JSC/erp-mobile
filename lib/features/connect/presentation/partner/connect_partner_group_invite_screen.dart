import 'package:flutter/material.dart';

import '../../../chat/presentation/thread/chat_search_rank.dart' show foldVietnamese;
import '../../data/api/connect_w3_api.dart' show ConnectW3Side, connectW3ErrorText;
import '../../domain/connect_partner.dart';
import '../w3/connect_w3_look.dart';

const ConnectW3Side _side = ConnectW3Side.customer;

/// Nhãn trạng thái một đồng nghiệp với nhóm (null = mời được).
String? partnerColleagueStatusLabel(ConnectPartnerColleagueStatus status) => switch (status) {
  ConnectPartnerColleagueStatus.available => null,
  ConnectPartnerColleagueStatus.invited => 'Đã mời',
  ConnectPartnerColleagueStatus.pending => 'Chờ duyệt',
  ConnectPartnerColleagueStatus.member => 'Trong nhóm',
};

/// Mở "Mời đồng nghiệp" cho nhóm [conversationId] của doanh nghiệp [tenantCode] (tài khoản ERP đang là khách ở đó).
Future<void> showConnectPartnerGroupInvite(BuildContext context, {required ConnectPartnerRepository repository, required String tenantCode, required String conversationId}) =>
    pushW3Screen<void>(context, ConnectPartnerGroupInviteScreen(repository: repository, tenantCode: tenantCode, conversationId: conversationId));

/// "Mời đồng nghiệp" (docs/connect-tai-khoan-erp.md mục 3.8, như web): chọn người trong danh bạ ERP công ty mình để mời vào một nhóm của doanh nghiệp mình
/// đang là khách. Máy chủ tạo link nhóm và báo chuông từng người; người được mời tự bấm nhận bằng tài khoản ERP. Người đã trong nhóm / chờ duyệt không chọn được.
class ConnectPartnerGroupInviteScreen extends StatefulWidget {
  const ConnectPartnerGroupInviteScreen({super.key, required this.repository, required this.tenantCode, required this.conversationId});

  final ConnectPartnerRepository repository;
  final String tenantCode;
  final String conversationId;

  @override
  State<ConnectPartnerGroupInviteScreen> createState() => _ConnectPartnerGroupInviteScreenState();
}

class _ConnectPartnerGroupInviteScreenState extends State<ConnectPartnerGroupInviteScreen> {
  final TextEditingController _query = TextEditingController();
  ConnectPartnerGroupInviteOptions? _options;
  final Set<String> _picked = {};
  bool _busy = false;
  ({String text, bool error})? _message;

  @override
  void initState() {
    super.initState();
    _query.addListener(() => setState(() {}));
    _load();
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final o = await widget.repository.groupInviteOptions(widget.tenantCode, widget.conversationId);
      if (mounted) setState(() => _options = o);
    } catch (e) {
      if (mounted) setState(() => _message = (text: connectW3ErrorText(e, 'Không tải được danh bạ.'), error: true));
    }
  }

  List<ConnectPartnerColleague> _shown(ConnectPartnerGroupInviteOptions o) {
    final needle = foldVietnamese(_query.text.trim());
    return [
      for (final c in o.colleagues)
        if (needle.isEmpty || foldVietnamese([c.displayName, c.jobTitle, c.unitName].whereType<String>().join(' ')).contains(needle)) c,
    ];
  }

  void _toggle(String userId, bool on) => setState(() {
    if (on && _picked.length < kPartnerGroupInviteMax) {
      _picked.add(userId);
    } else {
      _picked.remove(userId);
    }
  });

  Future<void> _send() async {
    if (_picked.isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final r = await widget.repository.groupInvite(widget.tenantCode, widget.conversationId, _picked.toList());
      if (!mounted) return;
      setState(() {
        _picked.clear();
        _message = (
          text: r.invited == 0 ? 'Không có ai cần mời.' : 'Đã gửi lời mời ${r.invited} người.${r.requireApproval ? ' Trưởng/phó nhóm sẽ duyệt.' : ''}',
          error: false,
        );
      });
      await _load();
    } catch (e) {
      if (mounted) setState(() => _message = (text: connectW3ErrorText(e, 'Không gửi được lời mời.'), error: true));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = W3Look.of(context, _side);
    final o = _options;
    return W3Scaffold(
      side: _side,
      title: 'Mời đồng nghiệp',
      action: _picked.isEmpty ? 'Mời' : 'Mời (${_picked.length})',
      actionKey: const Key('partnerGroupInviteSend'),
      onAction: _picked.isEmpty || _busy ? null : _send,
      children: [
        if (o == null && _message == null) Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('Đang tải…', style: l.mutedStyle))),
        if (o != null) Text('${o.companyName.isEmpty ? 'Công ty mình' : o.companyName} → ${o.groupTitle}', key: const Key('partnerGroupInviteHead'), style: l.mutedStyle),
        if (o != null && !o.canInvite) W3Notice(side: _side, child: const Text('Chỉ trưởng/phó nhóm mời được.', key: Key('partnerGroupInviteClosed'))),
        if (o != null && o.canInvite) ...[
          const SizedBox(height: 8),
          TextField(key: const Key('partnerGroupInviteSearch'), controller: _query, style: l.bodyStyle, decoration: l.input('Tìm')),
          if (o.requireApproval) Padding(padding: const EdgeInsets.only(top: 6), child: Text('Cần trưởng/phó nhóm duyệt', style: l.mutedStyle)),
          const SizedBox(height: 6),
          if (_shown(o).isEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Text('Không có', style: l.mutedStyle)),
          for (final c in _shown(o)) _row(l, c),
        ],
        if (_message != null) Padding(padding: const EdgeInsets.only(top: 10), child: W3Message(key: const Key('partnerGroupInviteMessage'), side: _side, text: _message!.text, error: _message!.error)),
      ],
    );
  }

  Widget _row(W3Look l, ConnectPartnerColleague c) {
    final tag = partnerColleagueStatusLabel(c.status);
    final sub = [c.jobTitle, c.unitName].whereType<String>().where((s) => s.trim().isNotEmpty).join(' · ');
    return W3Row(
      key: Key('partnerColleague_${c.userId}'),
      side: _side,
      leading: W3Check(
        key: Key('partnerColleagueCheck_${c.userId}'),
        side: _side,
        checked: _picked.contains(c.userId),
        onChanged: c.selectable ? (on) => _toggle(c.userId, on) : null,
      ),
      onTap: c.selectable ? () => _toggle(c.userId, !_picked.contains(c.userId)) : null,
      child: Row(
        children: [
          W3Avatar(seed: c.userId, name: c.displayName, size: 32),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 4,
                  children: [
                    Text(c.displayName, style: l.bodyStyle.copyWith(fontWeight: FontWeight.w600)),
                    if (tag != null) W3Tag(tag),
                  ],
                ),
                if (sub.isNotEmpty) Text(sub, maxLines: 2, overflow: TextOverflow.ellipsis, style: l.mutedStyle),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
