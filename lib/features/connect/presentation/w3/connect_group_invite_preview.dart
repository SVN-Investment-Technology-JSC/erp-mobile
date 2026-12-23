import 'package:flutter/material.dart';

import '../../data/api/connect_w3_api.dart';
import '../../domain/connect_w3_models.dart';
import 'connect_w3_look.dart';

const ConnectW3Side _side = ConnectW3Side.customer;

/// Màn 21 "Lời mời tham gia nhóm" (người được mời mở link nhóm `/<mã-dn>/nhom/<mã>`): ảnh/tên nhóm, "n thành viên", thẻ "Được mời bởi X · Quản trị viên nhóm · mã …",
/// lời nhắc riêng tư, [Xin tham gia] [Từ chối]. "Xin tham gia" chạy đường vào sẵn có của màn mời ([onJoin]); nhóm cần duyệt thì sau đó chờ trưởng/phó duyệt.
/// [nameField]: ô "Tên của bạn" của màn mời (cần cho `guest/start`), đặt ngay trên nút.
class ConnectGroupInvitePreviewView extends StatefulWidget {
  const ConnectGroupInvitePreviewView({
    super.key,
    required this.api,
    required this.tenantCode,
    required this.invitationCode,
    required this.onJoin,
    required this.onDecline,
    this.nameField,
    this.busy = false,
    this.error,
    this.joinEnabled = true,
  });

  final ConnectCustomerW3Api api;
  final String tenantCode;
  final String invitationCode;
  final VoidCallback onJoin;
  final VoidCallback onDecline;
  final Widget? nameField;
  final bool busy;
  final String? error;
  final bool joinEnabled;

  @override
  State<ConnectGroupInvitePreviewView> createState() => _ConnectGroupInvitePreviewViewState();
}

class _ConnectGroupInvitePreviewViewState extends State<ConnectGroupInvitePreviewView> {
  ConnectGroupInvitePreview? _preview;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final p = await widget.api.invitePreview(widget.tenantCode, widget.invitationCode);
      if (mounted) setState(() => _preview = p);
    } catch (e) {
      if (mounted) setState(() => _loadError = connectW3ErrorText(e, 'Lời mời không còn hiệu lực.'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = W3Look.of(context, _side);
    final p = _preview;
    if (_loadError != null) return W3Message(side: _side, text: _loadError!, error: true);
    if (p == null) return Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('Đang mở lời mời…', style: l.mutedStyle)));
    final meta = [p.inviterRoleLabel, if (p.code.isNotEmpty) 'mã ${p.code}'].whereType<String>().where((s) => s.isNotEmpty).join(' · ');
    return ClipRRect(
      key: const Key('groupInvitePreview'),
      borderRadius: BorderRadius.circular(14),
      child: DecoratedBox(
        decoration: BoxDecoration(color: l.surface, border: Border.all(color: l.border), borderRadius: BorderRadius.circular(14)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              color: l.topBg,
              padding: const EdgeInsets.all(14),
              child: Text('Lời mời tham gia nhóm', style: TextStyle(color: l.topFg, fontWeight: FontWeight.w600, fontSize: 15)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(child: Padding(padding: const EdgeInsets.symmetric(vertical: 14), child: W3Avatar(seed: p.groupTitle, name: p.groupTitle, size: 80))),
                  Text(p.groupTitle, key: const Key('groupInviteTitle'), textAlign: TextAlign.center, style: TextStyle(color: l.text, fontSize: 18, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Text('${p.memberCount} thành viên', textAlign: TextAlign.center, style: l.mutedStyle),
                  if ((p.inviterName ?? '').isNotEmpty)
                    W3Card(
                      side: _side,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Được mời bởi ${p.inviterName}', key: const Key('groupInviteInviter'), style: const TextStyle(fontWeight: FontWeight.w700)),
                          if (meta.isNotEmpty) Text(meta, style: l.mutedStyle),
                        ],
                      ),
                    ),
                  Text('Khi tham gia, thành viên trong nhóm sẽ thấy tên, ảnh của bạn. Bạn không chia sẻ dữ liệu công việc.', textAlign: TextAlign.center, style: l.mutedStyle),
                  const SizedBox(height: 10),
                  ?widget.nameField,
                  if (widget.error != null) W3Message(side: _side, text: widget.error!, error: true),
                  W3Button(key: const Key('groupInviteJoin'), side: _side, label: widget.busy ? 'Đang gửi…' : 'Xin tham gia', onPressed: widget.joinEnabled && !widget.busy ? widget.onJoin : null),
                  W3Button(key: const Key('groupInviteDecline'), side: _side, outline: true, label: 'Từ chối', onPressed: widget.busy ? null : widget.onDecline),
                  const SizedBox(height: 4),
                  Text(
                    '${p.requireApproval ? 'Quản trị viên nhóm${(p.inviterName ?? '').isNotEmpty ? ' (${connectShortName(p.inviterName!)})' : ''} sẽ duyệt trước khi bạn vào. ' : ''}Không có mã mời → không thể vào nhóm.',
                    textAlign: TextAlign.center,
                    style: l.mutedStyle,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
