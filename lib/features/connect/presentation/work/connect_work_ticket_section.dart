import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../chat/presentation/widgets/components/chat_info_kit.dart';
import '../../data/connect_work_api.dart';
import '../../domain/connect_work.dart';
import '../connect_icon_names.dart';
import 'connect_work_flow.dart';
import 'connect_work_style.dart';
import 'connect_work_thread.dart';

/// Mục "Hồ sơ ERP" ở màn Thông tin khách của NHÂN VIÊN (mẫu màn 7, web `WorkTicketSection`): số bản ghi tạo từ cuộc chat này theo loại
/// ("🛠 Ticket: 1"), chip mở từng bản ghi, nút viền "Tạo ticket từ chat" mở hộp chọn Maintenance / Support cho cả hội thoại (tin khách gần
/// nhất làm tin gốc). Không có quyền → ẩn hẳn.
class ConnectWorkTicketSection extends StatefulWidget {
  const ConnectWorkTicketSection({super.key, required this.conversationId, this.onOpenConversation, this.repository});

  final String conversationId;
  final Future<void> Function(String conversationId)? onOpenConversation;
  final ConnectWorkRepository? repository;

  @override
  State<ConnectWorkTicketSection> createState() => _ConnectWorkTicketSectionState();
}

class _ConnectWorkTicketSectionState extends State<ConnectWorkTicketSection> {
  ConnectWorkRepository get _repo => widget.repository ?? ConnectWork.repository;
  ConnectWorkCapabilities? _caps;
  List<ConnectWorkLinkView> _links = const [];

  @override
  void initState() {
    super.initState();
    ConnectWork.linksVersion.addListener(_reload);
    unawaited(_init());
  }

  @override
  void dispose() {
    ConnectWork.linksVersion.removeListener(_reload);
    super.dispose();
  }

  Future<void> _init() async {
    final caps = await ConnectWork.capabilities();
    if (!mounted) return;
    setState(() => _caps = caps);
    _reload();
  }

  void _reload() {
    if (_caps == null) return;
    _repo.conversationLinks(widget.conversationId).then((l) {
      if (mounted) setState(() => _links = l);
    }).catchError((Object _) {
      if (mounted) setState(() => _links = const []);
    });
  }

  @override
  Widget build(BuildContext context) {
    final caps = _caps;
    if (caps == null) return const SizedBox.shrink();
    final canTicket = caps.allowedKinds(connectTicketKinds).isNotEmpty;
    if (!canTicket && _links.isEmpty) return const SizedBox.shrink();
    final counts = [
      for (final k in ConnectWorkKind.values)
        if (_links.where((l) => l.kind == k).isNotEmpty) (kind: k, n: _links.where((l) => l.kind == k).length),
    ];
    return Padding(
      key: const Key('workTicketSection'),
      padding: const EdgeInsets.only(bottom: 14),
      child: ChatInfoCollapsible(
        toggleKey: const Key('infoWork-toggle'),
        title: 'connect.work.erp_profile'.tr(),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (counts.isNotEmpty)
                Wrap(spacing: 12, runSpacing: 4, children: [
                  for (final c in counts)
                    Text.rich(
                      TextSpan(children: [
                        ...connectIconPrefixSpans(workKindInfo(c.kind).icon, size: 14, color: ConnectWorkStyle.ink),
                        TextSpan(text: workCountLabel(c.kind, c.n)),
                      ]),
                      key: Key('workCount-${c.kind.name}'),
                      style: const TextStyle(fontSize: 13, color: ConnectWorkStyle.ink),
                    ),
                ]),
              if (_links.isNotEmpty)
                ConnectWorkLinkChips(
                  links: _links.take(6).toList(),
                  onOpen: (link) => openConnectWorkLink(context, link, currentConversationId: widget.conversationId, onOpenConversation: widget.onOpenConversation),
                ),
              if (canTicket) ...[
                const SizedBox(height: 10),
                OutlinedButton(
                  key: const Key('workTicketButton'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: ConnectWorkStyle.blue,
                    side: const BorderSide(color: ConnectWorkStyle.blue),
                    minimumSize: const Size.fromHeight(46),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  onPressed: () => showConnectWorkFlow(
                    context,
                    caps: caps,
                    conversationId: widget.conversationId,
                    only: connectTicketKinds,
                    onOpenConversation: widget.onOpenConversation,
                    repository: widget.repository,
                  ),
                  child: Text('connect.work.create_ticket'.tr(), style: const TextStyle(fontWeight: FontWeight.w600)),
                ),
              ],
            ]),
          ),
        ],
      ),
    );
  }
}
