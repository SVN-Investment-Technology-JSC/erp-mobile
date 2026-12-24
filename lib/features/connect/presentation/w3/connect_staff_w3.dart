import 'package:flutter/material.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

import '../../data/api/connect_w3_api.dart';
import '../../domain/connect_w3_models.dart';
import 'connect_w3_look.dart';

const ConnectW3Side _side = ConnectW3Side.staff;

/// NHÂN VIÊN, thông tin khách (1-1): dòng "Người mời: X · Qua QR · 02/12", những người khách này đã mời ("Đã mời: …"), yêu cầu đồng nghiệp chờ duyệt [Duyệt] [Từ chối]
/// ("Ai mời ai"). Ẩn khi không có gì để hiện (hoặc máy chủ chưa có phần W3 / ngoài phạm vi xem).
class ConnectStaffInviteTrace extends StatefulWidget {
  const ConnectStaffInviteTrace({super.key, required this.api, required this.customerId, this.onChanged, this.frame});

  final ConnectStaffW3Api api;
  final String customerId;
  final VoidCallback? onChanged;

  /// Khung bọc ngoài khi có nội dung (vd. dòng "Người mời" của màn thông tin khách); không có gì thì không vẽ khung.
  final Widget Function(Widget child)? frame;

  @override
  State<ConnectStaffInviteTrace> createState() => _ConnectStaffInviteTraceState();
}

class _ConnectStaffInviteTraceState extends State<ConnectStaffInviteTrace> {
  StaffCustomerInviteTrace? _trace;
  ({String text, bool error})? _message;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant ConnectStaffInviteTrace old) {
    super.didUpdateWidget(old);
    if (old.customerId != widget.customerId) _load();
  }

  Future<void> _load() async {
    try {
      final t = await widget.api.inviteTrace(widget.customerId);
      if (mounted) setState(() => _trace = t);
    } catch (_) {
      if (mounted) setState(() => _trace = null);
    }
  }

  Future<void> _decide(ColleagueRequestView r, bool approve) async {
    try {
      await widget.api.decideColleague(r.id, approve: approve);
      if (!mounted) return;
      setState(() => _message = (text: approve ? 'Đã duyệt ${r.displayName}.' : 'Đã từ chối ${r.displayName}.', error: false));
      widget.onChanged?.call();
      await _load();
    } catch (e) {
      if (mounted) setState(() => _message = (text: connectW3ErrorText(e, 'Không xử lý được.'), error: true));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = _trace;
    if (t == null || (t.isEmpty && _message == null)) return const SizedBox.shrink();
    const muted = TextStyle(fontSize: 12.5, color: WebPalette.neutral500);
    final content = Column(
      key: const Key('staffInviteTrace'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Một dòng trong khối thông tin (nhãn "Người mời" nằm ở cột trái): tên · cách mời · ngày; hẹp thì cắt "…".
        if (t.invitedBy != null)
          Text.rich(
            key: const Key('staffInvitedBy'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            TextSpan(children: [
              TextSpan(text: t.invitedBy!.name, style: const TextStyle(fontWeight: FontWeight.w600)),
              for (final part in [if (t.via != null) connectViaLabel(t.via), if (t.invitedAt != null) connectDayMonth(t.invitedAt)]) TextSpan(text: ' · $part', style: muted),
            ]),
          ),
        if (t.invited.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text('Đã mời: ${t.invited.map((i) => '${i.displayName}${i.pending ? ' (chờ duyệt)' : ''}').join(', ')}', key: const Key('staffInvited'), style: muted),
          ),
        for (final r in t.pendingRequests)
          W3Row(
            key: Key('staffColleagueRequest_${r.id}'),
            side: _side,
            pending: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(TextSpan(children: [const TextSpan(text: 'Chờ duyệt: '), TextSpan(text: r.displayName, style: const TextStyle(fontWeight: FontWeight.w700))])),
                Text('Mời bởi ${connectShortName(r.invitedBy.name)} · ${connectViaLabel(r.via)} · ${connectDayMonth(r.createdAt)}', style: muted),
                Wrap(children: [
                  W3TextButton(key: Key('staffColleagueApprove_${r.id}'), side: _side, label: 'Duyệt', onPressed: () => _decide(r, true)),
                  W3TextButton(key: Key('staffColleagueReject_${r.id}'), side: _side, danger: true, label: 'Từ chối', onPressed: () => _decide(r, false)),
                ]),
              ],
            ),
          ),
        if (_message != null) W3Message(side: _side, text: _message!.text, error: _message!.error),
      ],
    );
    return widget.frame?.call(content) ?? content;
  }
}

/// Cài đặt Khách hàng (quản trị) › "Khách mời đồng nghiệp, tạo nhóm, sự kiện": mọi bật/tắt, hạn, số lượt theo công ty (không cứng trong code).
/// Ẩn khi máy chủ chưa có phần W3 hoặc không có quyền.
class ConnectInviteGroupSettingsBox extends StatefulWidget {
  const ConnectInviteGroupSettingsBox({super.key, required this.api});
  final ConnectStaffW3Api api;

  @override
  State<ConnectInviteGroupSettingsBox> createState() => _ConnectInviteGroupSettingsBoxState();
}

class _ConnectInviteGroupSettingsBoxState extends State<ConnectInviteGroupSettingsBox> {
  ConnectInviteGroupSettings? _value;
  String? _error;
  bool _hidden = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    widget.api.settings().then((v) {
      if (mounted) setState(() => _value = v);
    }).catchError((Object _) {
      if (mounted) setState(() => _hidden = true);
    });
  }

  Future<void> _save(Map<String, Object?> patch) async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final v = await widget.api.saveSettings(patch);
      if (mounted) setState(() => _value = v);
    } catch (e) {
      if (mounted) setState(() => _error = connectW3ErrorText(e, 'Không lưu được.'));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _toggle(String key, String label) => SwitchListTile(
    key: Key('w3Setting_$key'),
    contentPadding: EdgeInsets.zero,
    title: Text(label, style: const TextStyle(fontSize: 14.5)),
    value: _value!.flag(key),
    onChanged: _saving ? null : (on) => _save({key: on}),
  );

  Widget _number(String key, String label, String unit) => _NumberSetting(
    key: Key('w3Setting_$key'),
    label: label,
    unit: unit,
    value: _value!.number(key),
    enabled: !_saving,
    onSubmitted: (n) {
      if (n != _value!.number(key)) _save({key: n});
    },
  );

  @override
  Widget build(BuildContext context) {
    if (_hidden) return const SizedBox.shrink();
    final v = _value;
    return Column(
      key: const Key('inviteGroupSettings'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Padding(padding: EdgeInsets.only(top: 12, bottom: 4), child: Text('Khách mời đồng nghiệp, tạo nhóm, sự kiện', style: TextStyle(fontWeight: FontWeight.w700))),
        if (v == null && _error == null) const Padding(padding: EdgeInsets.all(8), child: Center(child: CircularProgressIndicator(strokeWidth: 2))),
        if (v != null) ...[
          _toggle('customerColleagueInvite', 'Cho khách mời đồng nghiệp'),
          _toggle('colleagueApprovalDefault', 'Duyệt trước khi vào (bật sẵn)'),
          _toggle('colleagueApprovalRequired', 'Bắt buộc duyệt (khách không tắt được)'),
          _number('colleagueInviteDefaultHours', 'Hạn link mời đồng nghiệp mặc định', 'giờ'),
          _number('colleagueInviteMaxHours', 'Hạn dài nhất', 'giờ'),
          _number('colleagueInviteMaxUses', 'Số lượt tối đa của link mời đồng nghiệp', 'lượt'),
          _toggle('customerCreateGroups', 'Cho khách tạo nhóm'),
          _number('customerGroupMaxMembers', 'Số thành viên tối đa của nhóm do khách tạo', 'người'),
          _number('groupLinkDefaultHours', 'Hạn link mời vào nhóm mặc định', 'giờ'),
          _number('groupLinkDefaultUses', 'Số lượt mặc định của link nhóm', 'lượt'),
          _number('groupLinkMaxUses', 'Số lượt tối đa của link nhóm', 'lượt'),
          _toggle('groupEvents', 'Sự kiện trong nhóm (sinh nhật, gặp mặt, nhắc giờ)'),
        ],
        if (_error != null) Text(_error!, key: const Key('inviteGroupSettingsError'), style: const TextStyle(color: WebPalette.danger500, fontSize: 13)),
      ],
    );
  }
}

/// Ô số lưu khi rời ô / bấm xong.
class _NumberSetting extends StatefulWidget {
  const _NumberSetting({super.key, required this.label, required this.unit, required this.value, required this.enabled, required this.onSubmitted});
  final String label;
  final String unit;
  final int value;
  final bool enabled;
  final ValueChanged<int> onSubmitted;

  @override
  State<_NumberSetting> createState() => _NumberSettingState();
}

class _NumberSettingState extends State<_NumberSetting> {
  late final _ctl = TextEditingController(text: '${widget.value}');
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) _submit();
    });
  }

  @override
  void didUpdateWidget(covariant _NumberSetting old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value && !_focus.hasFocus) _ctl.text = '${widget.value}';
  }

  @override
  void dispose() {
    _ctl.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _submit() {
    final n = int.tryParse(_ctl.text.trim());
    if (n != null && n > 0) {
      widget.onSubmitted(n);
    } else {
      _ctl.text = '${widget.value}';
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        Expanded(child: Text(widget.label, style: const TextStyle(fontSize: 14))),
        const SizedBox(width: 8),
        SizedBox(
          width: 86,
          child: TextField(
            controller: _ctl,
            focusNode: _focus,
            enabled: widget.enabled,
            keyboardType: TextInputType.number,
            textAlign: TextAlign.right,
            decoration: const InputDecoration(isDense: true, border: OutlineInputBorder(), contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 10)),
            onSubmitted: (_) => _submit(),
          ),
        ),
        const SizedBox(width: 6),
        Text(widget.unit, style: const TextStyle(fontSize: 13, color: WebPalette.neutral500)),
      ],
    ),
  );
}
