import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

import '../../../chat/presentation/widgets/components/chat_info_kit.dart';
import '../../data/api/connect_w3_api.dart';
import '../../domain/connect_w3_models.dart';
import 'connect_group_events.dart';
import 'connect_group_invite_link_screen.dart';
import 'connect_group_member_tree_screen.dart';

/// Phần W3 trong màn "Thông tin nhóm" (hai phía; gắn ở `ConnectGroupInfoScreen`): gắn đơn, nhóm đã lưu trữ, "Thành viên & cây người mời" (màn 24),
/// "Mời vào nhóm (QR / link)" (màn 20), "📅 Lịch nhóm & sự kiện" (màn 22–23), thiết lập của trưởng/phó (ẩn lịch sử với người mới, thành viên tạo mã mời,
/// lưu trữ khi đóng đơn) và (nhân viên quản trị nhóm) "Báo cáo spam (n)". Dựng bằng khối giao diện của màn thông tin (`chat_info_kit`).
class ConnectGroupW3Sections extends StatefulWidget {
  const ConnectGroupW3Sections({
    super.key,
    required this.api,
    required this.conversationId,
    required this.groupTitle,
    required this.meId,
    required this.meName,
    this.dissolved = false,
    this.canCreateEvent = true,
    this.showCalendar = true,
    this.onChanged,
  });

  final ConnectGroupW3Api api;
  final String conversationId;
  final String groupTitle;
  final String meId;
  final String meName;
  final bool dissolved;

  /// Tạo sự kiện được (trưởng/phó, hoặc thành viên khi nhóm cho ghim/tạo bình chọn); nhân viên quản lý nhóm luôn được (đọc từ `group-meta`).
  final bool canCreateEvent;

  /// Dòng "Lịch nhóm & sự kiện" (false khi màn thông tin đã có khối "Lịch" riêng: [ConnectGroupEventsInfoCard]).
  final bool showCalendar;
  final VoidCallback? onChanged;

  @override
  State<ConnectGroupW3Sections> createState() => _ConnectGroupW3SectionsState();
}

class _ConnectGroupW3SectionsState extends State<ConnectGroupW3Sections> {
  ConnectGroupMeta? _meta;
  List<ConnectMemberReportView> _reports = const [];
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final m = await widget.api.meta(widget.conversationId);
      if (!mounted) return;
      setState(() {
        _meta = m;
        _error = null;
      });
      if (widget.api.side == ConnectW3Side.staff && m.canManage) {
        final r = await widget.api.memberReports(widget.conversationId).catchError((_) => const <ConnectMemberReportView>[]);
        if (mounted) setState(() => _reports = r);
      }
    } catch (_) {
      // Máy chủ chưa có phần W3 (CSDL chưa cập nhật): ẩn cả mục, không làm vỡ màn thông tin.
      if (mounted) setState(() => _error = 'hidden');
    }
  }

  Future<void> _patch({bool? hideHistoryForNew, bool? membersInvite, bool? archiveOnOrderClose}) async {
    try {
      final m = await widget.api.updateMeta(widget.conversationId, hideHistoryForNew: hideHistoryForNew, membersInvite: membersInvite, archiveOnOrderClose: archiveOnOrderClose);
      if (mounted) setState(() => _meta = m);
      widget.onChanged?.call();
    } catch (e) {
      if (mounted) setState(() => _error = connectW3ErrorText(e, 'Không lưu được.'));
    }
  }

  Widget _switch(String key, String label, bool value, ValueChanged<bool> onChanged) => SwitchListTile(
    key: Key(key),
    dense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14),
    title: Text(label, style: const TextStyle(fontSize: 14)),
    value: value,
    onChanged: onChanged,
  );

  @override
  Widget build(BuildContext context) {
    final m = _meta;
    if (m == null && _error == 'hidden') return const SizedBox.shrink();
    final api = widget.api;
    final id = widget.conversationId;
    return Column(
      key: const Key('groupW3Sections'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (m?.linkedOrderId != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text.rich(
              key: const Key('groupLinkedOrder'),
              TextSpan(children: [const TextSpan(text: 'Gắn với: '), TextSpan(text: 'Đơn ${m!.linkedOrderCode ?? ''}', style: const TextStyle(fontWeight: FontWeight.w700))]),
              style: const TextStyle(fontSize: 13, color: WebPalette.neutral600),
            ),
          ),
        if (m?.archivedAt != null)
          ChatInfoNotice('Đã lưu trữ · ${connectDayMonth(m!.archivedAt)}', key: const Key('groupArchivedNotice'), alert: true),
        ChatInfoCard(
          children: [
            ChatInfoTile(
              key: const Key('infoMemberTree'),
              slot: MobileIconSlots.connectGroupMemberTree,
              icon: LucideIcons.network,
              title: 'Thành viên & cây người mời',
              onTap: () => showConnectGroupMemberTree(context, api: api, conversationId: id, meId: widget.meId, onChanged: () {
                widget.onChanged?.call();
                unawaited(_load());
              }),
            ),
            if (m?.canInvite ?? false)
              ChatInfoTile(
                key: const Key('infoGroupInviteLink'),
                slot: MobileIconSlots.connectGroupInviteQr,
                icon: LucideIcons.qrCode,
                title: 'Mời vào nhóm (QR / link)',
                onTap: () => showConnectGroupInviteLink(context, api: api, conversationId: id, groupTitle: widget.groupTitle, meName: widget.meName),
              ),
            if (widget.showCalendar)
              ChatInfoTile(
                key: const Key('infoGroupCalendar'),
                slot: MobileIconSlots.connectGroupCalendar,
                icon: LucideIcons.calendarDays,
                title: 'Lịch nhóm & sự kiện',
                onTap: () => showConnectGroupCalendar(context, api: api, conversationId: id, groupTitle: widget.groupTitle, canCreate: !widget.dissolved && widget.canCreateEvent),
              ),
          ],
        ),
        if (m != null && m.canManage && !widget.dissolved && m.archivedAt == null) ...[
          const SizedBox(height: 10),
          ChatInfoCard(
            children: [
              _switch('groupHideHistory', 'Ẩn lịch sử với người mới', m.hideHistoryForNew, (v) => _patch(hideHistoryForNew: v)),
              _switch('groupMembersInvite', 'Thành viên tạo mã mời', m.membersInvite, (v) => _patch(membersInvite: v)),
              if (m.hasLinkedOrder) _switch('groupArchiveOnClose', 'Lưu trữ khi đóng đơn', m.archiveOnOrderClose, (v) => _patch(archiveOnOrderClose: v)),
            ],
          ),
        ],
        if (_reports.isNotEmpty) ...[
          const SizedBox(height: 10),
          ChatInfoCollapsible(
            toggleKey: const Key('groupReports-toggle'),
            title: 'Báo cáo spam (${_reports.length})',
            children: [
              for (final r in _reports)
                ChatInfoTile(
                  key: Key('groupReport_${r.id}'),
                  slot: MobileIconSlots.connectGroupSpamReport,
                  icon: LucideIcons.flag,
                  showChevron: false,
                  title: '${r.reporter.name} báo cáo ${r.reported.name}${r.reason.isNotEmpty ? ': ${r.reason}' : ''}',
                  subtitle: '${r.inviterChain.isNotEmpty ? 'Người mời: ${r.inviterChain.map((c) => c.name).join(' ← ')}' : 'Không rõ người mời'} · ${connectDayMonth(r.createdAt)}',
                ),
            ],
          ),
        ],
        if (_error != null && _error != 'hidden')
          Padding(padding: const EdgeInsets.only(top: 6), child: Text(_error!, key: const Key('groupW3Error'), style: const TextStyle(color: Colors.redAccent, fontSize: 13))),
      ],
    );
  }
}
