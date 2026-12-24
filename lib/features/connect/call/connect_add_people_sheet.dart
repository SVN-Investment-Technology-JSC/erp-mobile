import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../shared/widgets/app_bottom_sheet.dart';
import '../../call/domain/call_controller.dart';
import '../../call/presentation/call_service.dart';
import 'connect_call_colors.dart';
import 'connect_goi_hop.dart';
import 'connect_goi_hop_api.dart';

/// Hỏi người mời thêm được vào cuộc gọi Connect của [controller] (null = không có cổng / không phải cuộc gọi Connect).
Future<ConnectCallCandidates> Function(String? query)? connectCandidatesLoader(CallController controller, {bool? customerSide}) {
  final call = controller.call;
  final info = call?.connect;
  if (call == null || info == null || call.isMeeting) return null;
  final customer = customerSide ?? CallService.instance.isCustomer;
  if (customer) {
    final api = ConnectGoiHop.customer(info.tenantCode.isNotEmpty ? info.tenantCode : null);
    return api == null ? null : (_) => api.candidates(info.conversationId);
  }
  final api = ConnectGoiHop.staff();
  return api == null ? null : (q) => api.candidates(info.conversationId, query: q);
}

/// "👥 Thêm người" của cuộc gọi Connect đang diễn ra: chọn khách khác của hội thoại / nhân viên (khách chỉ thấy người của chính hội thoại,
/// nhân viên tìm được đồng nghiệp từ 2 ký tự), mời vào cuộc (cuộc thành cuộc nhóm). Trả `true` nếu đã mời.
Future<bool> showConnectAddPeopleSheet(BuildContext context, CallController controller, {bool? customerSide, Future<ConnectCallCandidates> Function(String? query)? load}) async {
  final customer = customerSide ?? CallService.instance.isCustomer;
  final loader = load ?? connectCandidatesLoader(controller, customerSide: customer);
  if (loader == null) return false;
  final ok = await showAppModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
    builder: (_) => FractionallySizedBox(
      heightFactor: 0.8,
      child: ConnectAddPeoplePanel(
        load: loader,
        searchable: !customer,
        busyIds: connectCallBusyIds(controller.call),
        onInvite: (picked) => controller.addConnectPeople(
          userIds: [for (final p in picked) if (!p.isCustomer) p.id],
          customerIds: [for (final p in picked) if (p.isCustomer) p.id],
        ),
        errorOf: () => controller.error,
      ),
    ),
  );
  return ok == true;
}

/// Danh sách chọn người (dùng chung khách / nhân viên). Tách khỏi bottom sheet để thử nghiệm.
class ConnectAddPeoplePanel extends StatefulWidget {
  const ConnectAddPeoplePanel({super.key, required this.load, required this.busyIds, required this.onInvite, this.searchable = false, this.errorOf});

  final Future<ConnectCallCandidates> Function(String? query) load;
  final Set<String> busyIds;
  final Future<bool> Function(List<ConnectCallCandidate> picked) onInvite;
  final bool searchable;

  /// Câu lỗi sau khi mời hỏng (lỗi của bộ điều khiển cuộc gọi).
  final String? Function()? errorOf;

  @override
  State<ConnectAddPeoplePanel> createState() => _ConnectAddPeoplePanelState();
}

class _ConnectAddPeoplePanelState extends State<ConnectAddPeoplePanel> {
  ConnectCallCandidates? _list;
  final Map<String, ConnectCallCandidate> _picked = {};
  bool _sending = false;
  String? _error;
  Timer? _debounce;
  final TextEditingController _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    unawaited(_reload(null));
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _reload(String? q) async {
    try {
      final list = await widget.load(q);
      if (mounted) setState(() => _list = list);
    } catch (e) {
      if (mounted) setState(() => _error = connectGoiHopError(e, 'Không tải được danh sách người.'));
    }
  }

  int get _room {
    final list = _list;
    if (list == null) return 0;
    final left = list.maxParticipants - widget.busyIds.length;
    return left < 0 ? 0 : left;
  }

  void _toggle(ConnectCallCandidate c) {
    setState(() {
      if (_picked.remove(c.id) == null && _picked.length < _room) _picked[c.id] = c;
    });
  }

  Future<void> _submit() async {
    setState(() {
      _sending = true;
      _error = null;
    });
    final ok = await widget.onInvite(_picked.values.toList());
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _sending = false;
      _error = widget.errorOf?.call() ?? 'Chưa mời thêm được, vui lòng thử lại.';
    });
  }

  Widget _section(String title, List<ConnectCallCandidate> list) {
    if (list.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Text(title, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: ConnectCallColors.muted)),
        ),
        for (final c in list) _row(c),
      ],
    );
  }

  Widget _row(ConnectCallCandidate c) {
    final inCall = widget.busyIds.contains(c.id.toLowerCase());
    final on = _picked.containsKey(c.id);
    return ListTile(
      key: Key('connectAddPerson_${c.id}'),
      enabled: !inCall && !_sending,
      onTap: () => _toggle(c),
      leading: CircleAvatar(
        backgroundColor: ConnectCallColors.avatarBg,
        child: Text(connectCallInitials(c.name), style: const TextStyle(color: ConnectCallColors.avatarText, fontWeight: FontWeight.w700, fontSize: 13)),
      ),
      title: Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: inCall ? const Text('Đang trong cuộc gọi') : (c.subtitle == null ? null : Text(c.subtitle!, maxLines: 1, overflow: TextOverflow.ellipsis)),
      trailing: on ? const Icon(LucideIcons.circleCheck, color: ConnectCallColors.link) : const Icon(LucideIcons.circle, color: ConnectCallColors.cardBorder),
    );
  }

  @override
  Widget build(BuildContext context) {
    final list = _list;
    final all = list?.all ?? const <ConnectCallCandidate>[];
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 4, 4),
          child: Row(
            children: [
              const Expanded(child: Text('Thêm người', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: ConnectCallColors.text))),
              IconButton(tooltip: 'Đóng', onPressed: () => Navigator.of(context).maybePop(false), icon: const Icon(LucideIcons.x)),
            ],
          ),
        ),
        if (widget.searchable)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
            child: TextField(
              key: const Key('connectAddPeopleSearch'),
              controller: _search,
              decoration: InputDecoration(
                isDense: true,
                prefixIcon: const Icon(LucideIcons.search, size: 18),
                hintText: 'Tìm đồng nghiệp (từ 2 ký tự)',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onChanged: (q) {
                _debounce?.cancel();
                _debounce = Timer(const Duration(milliseconds: 300), () => _reload(q));
              },
            ),
          ),
        const Divider(height: 1),
        Expanded(
          child: list == null
              ? Center(
                  child: _error == null
                      ? const CircularProgressIndicator(color: ConnectCallColors.primary)
                      : Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: ConnectCallColors.danger)),
                )
              : !list.enabled
              ? const Center(child: Padding(padding: EdgeInsets.all(24), child: Text('Công ty chưa bật thêm người vào cuộc gọi.', textAlign: TextAlign.center)))
              : all.isEmpty
              ? const Center(
                  child: Padding(padding: EdgeInsets.all(24), child: Text('Không còn ai trong cuộc trò chuyện để mời.', textAlign: TextAlign.center, style: TextStyle(color: ConnectCallColors.muted))),
                )
              : ListView(
                  children: [
                    _section('Khách trong cuộc trò chuyện', list.customers),
                    _section('Nhân viên', list.staff),
                  ],
                ),
        ),
        if (_error != null && list != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
            child: Text(_error!, key: const Key('connectAddPeopleError'), style: const TextStyle(color: ConnectCallColors.danger, fontSize: 13)),
          ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: FilledButton(
              key: const Key('connectAddPeopleSubmit'),
              style: FilledButton.styleFrom(backgroundColor: ConnectCallColors.primary, foregroundColor: ConnectCallColors.onPrimary, minimumSize: const Size.fromHeight(48)),
              onPressed: _picked.isEmpty || _sending ? null : _submit,
              child: Text(_sending ? 'Đang mời…' : 'Mời${_picked.isEmpty ? '' : ' (${_picked.length})'}'),
            ),
          ),
        ),
      ],
    );
  }
}
