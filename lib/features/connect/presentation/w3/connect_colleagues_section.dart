import 'package:flutter/material.dart';

import '../../../../core/lifecycle/polling_controller.dart';

import '../../data/api/connect_w3_api.dart';
import '../../domain/connect_w3_models.dart';
import 'connect_w3_look.dart';

const ConnectW3Side _side = ConnectW3Side.customer;

/// Danh bạ › người cùng công ty của tôi ở doanh nghiệp này (vỏ khách phần M1 gắn vào tab "Danh bạ"): cùng khách hàng CRM, người mình mời, người mời mình.
/// Chỉ tên và quan hệ (không số điện thoại). [onInvite]: nút "＋ Mời đồng nghiệp" (mở màn 5); [onOpen]: bấm một người (M1 tự quyết mở gì).
/// Dùng trong danh sách cuộn của tab (không tự cuộn).
class ConnectColleaguesSection extends StatefulWidget {
  const ConnectColleaguesSection({super.key, required this.api, this.onInvite, this.onOpen, this.refreshEvery = const Duration(minutes: 2)});

  final ConnectCustomerW3Api api;
  final VoidCallback? onInvite;
  final ValueChanged<ConnectColleague>? onOpen;
  final Duration refreshEvery;

  @override
  State<ConnectColleaguesSection> createState() => ConnectColleaguesSectionState();
}

class ConnectColleaguesSectionState extends State<ConnectColleaguesSection> {
  ConnectColleaguesResponse? _data;
  String? _error;
  PollingController? _timer;

  @override
  void initState() {
    super.initState();
    reload();
    _timer = PollingController(name: 'connect_w3_colleagues', interval: widget.refreshEvery, onTick: () => reload())..start();
  }

  @override
  void dispose() {
    _timer?.dispose();
    super.dispose();
  }

  /// Tải lại (vỏ khách gọi khi có tín hiệu realtime / kéo làm mới).
  Future<void> reload() async {
    try {
      final d = await widget.api.colleagues();
      if (mounted) {
        setState(() {
          _data = d;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = connectW3ErrorText(e, 'Không tải được đồng nghiệp.'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = W3Look.of(context, _side);
    final d = _data;
    return Padding(
      key: const Key('colleaguesSection'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Đồng nghiệp${(d?.companyName ?? '').isNotEmpty ? ' · ${d!.companyName}' : ''}', style: l.sectionStyle),
          if (_error != null) W3Message(side: _side, text: _error!, error: true),
          if (d == null && _error == null) Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text('Đang tải…', style: l.mutedStyle)),
          if (d != null && d.items.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text('Chưa có đồng nghiệp nào trong kênh. Mời người cùng công ty để cùng trao đổi với doanh nghiệp.', key: const Key('colleaguesEmpty'), style: l.mutedStyle),
            ),
          for (final c in d?.items ?? const <ConnectColleague>[])
            W3Row(
              key: Key('colleague_${c.id}'),
              side: _side,
              onTap: widget.onOpen == null ? null : () => widget.onOpen!(c),
              leading: W3Avatar(seed: c.id, name: c.displayName),
              trailing: W3Tag(c.relationLabel, blue: c.relation != 'same_company'),
              child: Text(c.displayName),
            ),
          if ((d?.canInvite ?? false) && widget.onInvite != null)
            W3Button(key: const Key('colleaguesInvite'), side: _side, outline: true, label: '＋ Mời đồng nghiệp', onPressed: widget.onInvite),
        ],
      ),
    );
  }
}

/// Khách vào bằng link mời đồng nghiệp đang CHỜ DUYỆT: thông báo vàng ở đầu danh sách trò chuyện (tự ẩn khi không chờ).
/// Hết chờ (được duyệt) thì gọi [onApproved] để vỏ khách tải lại danh sách.
class ConnectColleaguePendingNotice extends StatefulWidget {
  const ConnectColleaguePendingNotice({super.key, required this.api, this.onApproved, this.refreshEvery = const Duration(seconds: 30)});

  final ConnectCustomerW3Api api;
  final VoidCallback? onApproved;
  final Duration refreshEvery;

  @override
  State<ConnectColleaguePendingNotice> createState() => _ConnectColleaguePendingNoticeState();
}

class _ConnectColleaguePendingNoticeState extends State<ConnectColleaguePendingNotice> {
  MyColleagueRequestStatus? _status;
  PollingController? _timer;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = PollingController(name: 'connect_w3_colleague_pending', interval: widget.refreshEvery, onTick: () => _load())..start();
  }

  @override
  void dispose() {
    _timer?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final s = await widget.api.myColleagueStatus();
      if (!mounted) return;
      final wasPending = _status?.pending ?? false;
      setState(() => _status = s);
      if (wasPending && !s.pending) widget.onApproved?.call();
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final s = _status;
    if (s == null || !s.pending) return const SizedBox.shrink();
    return Padding(
      key: const Key('colleaguePendingNotice'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: W3Notice(
        side: _side,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Đang chờ duyệt vào kênh', style: TextStyle(fontWeight: FontWeight.w700)),
            Text('${(s.inviterName ?? '').isNotEmpty ? '${s.inviterName} hoặc doanh nghiệp' : 'Doanh nghiệp'} sẽ duyệt yêu cầu của bạn. Khi được duyệt, cuộc trò chuyện sẽ hiện ở đây.'),
          ],
        ),
      ),
    );
  }
}
