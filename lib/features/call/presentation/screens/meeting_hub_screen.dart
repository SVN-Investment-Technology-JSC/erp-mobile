import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/app_toast.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/meeting_api_client.dart';
import '../../domain/meeting_api.dart';
import '../../domain/meeting_logic.dart';
import '../call_service.dart';
import '../widgets/meeting_share.dart';

const _green = AppColors.emerald600;
const _greenStrong = AppColors.emerald700;
const _line = AppColors.slate300;
const _soft = AppColors.slate50;
const _danger = Color(0xFFDC2626);

/// Màn "Họp trực tuyến" (một màn, cùng bố cục với web): người tổ chức, tên + thời gian bắt đầu, khung "Đường dẫn phòng họp" (Tạo cuộc họp →
/// Sao chép / Mời = chia sẻ / Vào họp ngay, biểu tượng làm mới = tạo cuộc họp khác), ô "Cho phép khách tham gia cuộc họp", và khung
/// "Danh sách phòng họp" (tham gia bằng link/mã; bảng Tên | Link | Chi tiết, menu "…": Vào họp, Sao chép, Mời, khách, Thu hồi).
class MeetingHubScreen extends StatefulWidget {
  const MeetingHubScreen({super.key, this.api, this.me, this.organizer});

  /// Cho thử nghiệm truyền API giả.
  final MeetingApi? api;
  final String? me;

  /// Tên người tổ chức (mặc định: người đang đăng nhập); rỗng thì ẩn ô.
  final String? organizer;

  @override
  State<MeetingHubScreen> createState() => _MeetingHubScreenState();
}

enum _Sort { none, titleAsc, titleDesc, linkAsc, linkDesc }

enum _Action { join, copy, share, guests, guestShare, guestCopy, revoke }

class _MeetingHubScreenState extends State<MeetingHubScreen> {
  late final MeetingApi _api = widget.api ?? MeetingApiClient();
  final _link = TextEditingController();
  final _title = TextEditingController();
  final _description = TextEditingController();
  List<MeetingInfo> _items = const [];
  bool _loading = true;
  String? _loadError;
  String? _joinError;
  _Sort _sort = _Sort.none;

  DateTime? _scheduledAt;
  bool _describing = false;
  bool _allowGuests = false;
  bool _saving = false;
  bool _toggling = false;
  String? _error;
  MeetingInfo? _created;

  String get _me => widget.me ?? CallService.instance.controller.value?.me ?? '';
  String get _organizer => (widget.organizer ?? AuthProvider.instance?.fullName ?? '').trim();

  @override
  void initState() {
    super.initState();
    _title.addListener(_onTitle);
    unawaited(_load());
  }

  void _onTitle() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _title.removeListener(_onTitle);
    _link.dispose();
    _title.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final list = await _api.mine();
      if (mounted) setState(() => _items = sortMeetings(list, DateTime.now()));
    } on MeetingApiException catch (e) {
      if (mounted) setState(() => _loadError = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _joinByLink() async {
    final code = parseMeetingCode(_link.text);
    if (code == null) {
      setState(() => _joinError = 'meeting.hub.invalid_link'.tr());
      return;
    }
    setState(() => _joinError = null);
    final ok = await CallService.instance.openMeeting(code);
    if (ok && mounted) _link.clear();
  }

  // ---------------------------------------------------------------- tạo cuộc họp

  Future<void> _pickTime() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _scheduledAt ?? now,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_scheduledAt ?? now.add(const Duration(hours: 1))));
    if (time == null || !mounted) return;
    setState(() => _scheduledAt = DateTime(date.year, date.month, date.day, time.hour, time.minute));
  }

  Future<void> _submit() async {
    if (_saving || _created != null) return;
    final problem = validateMeetingTitle(_title.text);
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final info = await _api.create(title: _title.text, scheduledAt: _scheduledAt, description: _description.text, allowGuests: _allowGuests);
      if (!mounted) return;
      setState(() {
        _created = info;
        _items = [info, ..._items.where((e) => e.id != info.id)];
      });
    } on MeetingApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Tạo cuộc họp khác: xoá form, bỏ link vừa tạo.
  void _reset() {
    setState(() {
      _created = null;
      _title.clear();
      _description.clear();
      _describing = false;
      _scheduledAt = null;
      _allowGuests = false;
      _error = null;
    });
  }

  Future<void> _openMeeting(MeetingInfo info) async {
    await CallService.instance.openMeeting(info.code, knownTitle: info.title);
  }

  void _replace(MeetingInfo updated) {
    setState(() {
      _items = [for (final e in _items) e.id == updated.id ? updated : e];
      if (_created?.id == updated.id) _created = updated;
    });
  }

  Future<void> _setGuests(MeetingInfo m, bool allow) async {
    try {
      final updated = await _api.setGuests(m.id, allow);
      if (!mounted) return;
      _replace(updated);
      AppToast.show(context, (allow ? 'meeting.guest.enabled' : 'meeting.guest.disabled').tr());
    } on MeetingApiException catch (e) {
      if (mounted) AppToast.show(context, e.message.isNotEmpty ? e.message : 'meeting.guest.toggle_failed'.tr(), isError: true);
    }
  }

  /// Ô khách: trước khi tạo là tuỳ chọn khi tạo; tạo xong thì đổi thẳng cuộc họp vừa tạo (cùng thao tác bật/tắt khách của danh sách).
  Future<void> _changeGuests(bool value) async {
    final created = _created;
    if (created == null) {
      setState(() => _allowGuests = value);
      return;
    }
    if (_toggling) return;
    setState(() => _toggling = true);
    await _setGuests(created, value);
    if (mounted) setState(() => _toggling = false);
  }

  Future<void> _revoke(MeetingInfo m) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('meeting.delete_confirm_title'.tr()),
        content: Text('meeting.delete_confirm_body'.tr(args: {'title': m.title})),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Huỷ')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: _danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('meeting.delete'.tr()),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _api.delete(m.id);
      if (!mounted) return;
      setState(() {
        _items = _items.where((e) => e.id != m.id).toList();
        if (_created?.id == m.id) _created = null;
      });
      AppToast.show(context, 'meeting.deleted'.tr());
    } on MeetingApiException catch (e) {
      if (mounted) AppToast.show(context, e.message, isError: true);
    }
  }

  // ---------------------------------------------------------------- giao diện

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(title: Text('meeting.hub.title'.tr()), backgroundColor: Colors.white, surfaceTintColor: Colors.transparent, elevation: 0.5),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              if (_organizer.isNotEmpty) ...[_label('meeting.setup.organizer'.tr()), _readOnlyBox(_organizer), const SizedBox(height: 12)],
              _nameAndTime(),
              const SizedBox(height: 12),
              _linkBox(),
              const SizedBox(height: 6),
              _guestToggle(),
              const SizedBox(height: 6),
              _listBox(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _label(String text, {Widget? trailing}) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Row(
      children: [
        Expanded(
          child: Text(
            text,
            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: AppColors.slate700),
          ),
        ),
        ?trailing,
      ],
    ),
  );

  Widget _readOnlyBox(String text) => Container(
    height: 44,
    alignment: Alignment.center,
    padding: const EdgeInsets.symmetric(horizontal: 12),
    decoration: BoxDecoration(
      color: _soft,
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: _line),
    ),
    child: Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(color: AppColors.slate600, fontSize: 14.5),
    ),
  );

  InputDecoration _decoration({String? hint, Widget? suffix, bool locked = false}) => InputDecoration(
    hintText: hint,
    isDense: true,
    counterText: '',
    filled: true,
    fillColor: locked ? _soft : Colors.white,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    suffixIcon: suffix,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: const BorderSide(color: _line),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: const BorderSide(color: _line),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: const BorderSide(color: _green, width: 1.5),
    ),
  );

  Widget _nameAndTime() {
    final created = _created;
    final locked = created != null || _saving;
    final when = created != null ? created.scheduledAt : _scheduledAt;
    final name = TextField(
      key: const Key('meetingTitle'),
      controller: _title,
      readOnly: locked,
      maxLength: 120,
      textCapitalization: TextCapitalization.sentences,
      textInputAction: TextInputAction.done,
      onSubmitted: (_) => unawaited(_submit()),
      decoration: _decoration(hint: 'meeting.setup.name_hint'.tr(), locked: locked),
    );
    final time = InkWell(
      key: const Key('meetingTime'),
      onTap: locked ? null : _pickTime,
      borderRadius: BorderRadius.circular(8),
      child: InputDecorator(
        isEmpty: when == null,
        decoration: _decoration(
          hint: 'meeting.setup.start'.tr(),
          locked: locked,
          suffix: when != null && !locked
              ? IconButton(
                  tooltip: 'meeting.create.clear_time'.tr(),
                  icon: const Icon(Icons.close_rounded, size: 20),
                  onPressed: () => setState(() => _scheduledAt = null),
                )
              : const Icon(Icons.calendar_month_rounded, size: 20, color: AppColors.primary),
        ),
        child: Text(when == null ? '' : formatMeetingTime(when), style: const TextStyle(fontSize: 14.5)),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _label(
          'meeting.setup.name_time'.tr(),
          trailing: created == null ? Text('${_title.text.length}/120', style: const TextStyle(fontSize: 12, color: AppColors.slate500)) : null,
        ),
        LayoutBuilder(
          builder: (context, box) => box.maxWidth >= 480
              ? Row(
                  children: [
                    Expanded(child: name),
                    const SizedBox(width: 8),
                    SizedBox(width: 210, child: time),
                  ],
                )
              : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [name, const SizedBox(height: 8), time]),
        ),
        if (created == null)
          _describing
              ? Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: TextField(
                    key: const Key('meetingDescription'),
                    controller: _description,
                    autofocus: true,
                    minLines: 2,
                    maxLines: 4,
                    maxLength: 1000,
                    decoration: _decoration(hint: 'meeting.create.description'.tr()),
                  ),
                )
              : Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 2), minimumSize: const Size(0, 34)),
                    onPressed: () => setState(() => _describing = true),
                    child: Text('meeting.setup.add_description'.tr(), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  ),
                ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(_error!, style: const TextStyle(color: _danger, fontSize: 13)),
          ),
      ],
    );
  }

  ButtonStyle get _primaryStyle => FilledButton.styleFrom(
    backgroundColor: _green,
    foregroundColor: Colors.white,
    disabledBackgroundColor: _green.withValues(alpha: 0.5),
    minimumSize: const Size(96, 44),
    padding: const EdgeInsets.symmetric(horizontal: 14),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
  );

  ButtonStyle get _secondaryStyle => OutlinedButton.styleFrom(
    foregroundColor: AppColors.slate700,
    side: const BorderSide(color: _line),
    minimumSize: const Size(96, 44),
    padding: const EdgeInsets.symmetric(horizontal: 14),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
  );

  Widget _box({required String title, required List<Widget> children}) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: AppColors.slate200),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          title,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.slate800),
        ),
        const SizedBox(height: 10),
        ...children,
      ],
    ),
  );

  /// Ô link chỉ đọc (chữ nghiêng như mẫu), bấm giữ để chọn; [leading] là nhãn "Khách", [trailing] là nút làm mới / sao chép.
  Widget _linkField(String text, {String? placeholder, Widget? leading, Widget? trailing, Key? key}) => Container(
    key: key,
    height: 44,
    padding: EdgeInsets.only(left: 12, right: trailing == null ? 12 : 2),
    decoration: BoxDecoration(
      color: _soft,
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: _line),
    ),
    child: Row(
      children: [
        if (leading != null) ...[leading, const SizedBox(width: 6)],
        Expanded(
          child: text.isEmpty
              ? Text(
                  placeholder ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: AppColors.slate400, fontStyle: FontStyle.italic, fontSize: 13.5),
                )
              : SelectableText(
                  text,
                  maxLines: 1,
                  style: const TextStyle(color: AppColors.slate800, fontStyle: FontStyle.italic, fontSize: 13.5),
                ),
        ),
        ?trailing,
      ],
    ),
  );

  Widget _guestTag(String text) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
    decoration: BoxDecoration(color: AppColors.emerald50, borderRadius: BorderRadius.circular(99)),
    child: Text(
      text,
      style: const TextStyle(color: _greenStrong, fontSize: 11, fontWeight: FontWeight.w700),
    ),
  );

  Widget _linkBox() {
    final created = _created;
    return _box(
      title: 'meeting.setup.link'.tr(),
      children: [
        _fieldAndButton(
          _linkField(
            created?.link ?? '',
            key: const Key('meetingLink'),
            placeholder: 'meeting.setup.link_placeholder'.tr(),
            trailing: created == null
                ? null
                : IconButton(
                    tooltip: 'meeting.setup.another'.tr(),
                    visualDensity: VisualDensity.compact,
                    onPressed: _reset,
                    icon: const Icon(Icons.refresh_rounded, color: AppColors.primary),
                  ),
          ),
          created == null
              ? FilledButton(
                  key: const Key('meetingSubmit'),
                  style: _primaryStyle,
                  onPressed: _saving ? null : () => unawaited(_submit()),
                  child: _saving
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : Text('meeting.create.submit'.tr()),
                )
              : FilledButton.icon(
                  key: const Key('meetingCopy'),
                  style: _primaryStyle,
                  onPressed: () => unawaited(copyMeetingLink(context, created.link)),
                  icon: const Icon(Icons.copy_rounded, size: 18),
                  label: Text('meeting.setup.copy'.tr()),
                ),
        ),
        if (created != null && created.guestUrl.isNotEmpty) ...[
          const SizedBox(height: 8),
          _fieldAndButton(
            _linkField(
              created.guestUrl,
              leading: _guestTag('meeting.setup.guest_tag'.tr()),
              trailing: IconButton(
                tooltip: 'meeting.guest.copy'.tr(),
                visualDensity: VisualDensity.compact,
                onPressed: () => unawaited(copyMeetingLink(context, created.guestUrl)),
                icon: const Icon(Icons.copy_rounded, size: 18, color: AppColors.primary),
              ),
            ),
            OutlinedButton.icon(
              key: const Key('meetingGuestShare'),
              style: _secondaryStyle,
              onPressed: () => unawaited(shareGuestMeeting(context, created)),
              icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
              label: Text('meeting.setup.invite_guest'.tr()),
            ),
            minRow: 330,
          ),
        ],
        if (created != null) ...[
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (context, box) {
              final join = OutlinedButton.icon(
                style: _secondaryStyle,
                onPressed: () => unawaited(_openMeeting(created)),
                icon: const Icon(Icons.videocam_rounded, size: 18),
                label: Text('meeting.join_now'.tr()),
              );
              final invite = FilledButton.icon(
                key: const Key('meetingInvite'),
                style: _primaryStyle,
                onPressed: () => unawaited(shareMeeting(context, created)),
                icon: const Icon(Icons.send_rounded, size: 18),
                label: Text('meeting.setup.invite'.tr()),
              );
              // Hẹp quá thì hai nút xếp dọc, kín bề ngang (không bóp chữ "Vào họp ngay").
              if (box.maxWidth < 330) {
                return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [invite, const SizedBox(height: 8), join]);
              }
              return Row(
                children: [
                  Expanded(child: join),
                  const SizedBox(width: 8),
                  Expanded(child: invite),
                ],
              );
            },
          ),
        ],
      ],
    );
  }

  /// Ô + nút trên một hàng; khung hẹp hơn [minRow] thì nút xuống dưới, kín bề ngang.
  Widget _fieldAndButton(Widget field, Widget button, {double minRow = 280}) => LayoutBuilder(
    builder: (context, box) => box.maxWidth < minRow
        ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [field, const SizedBox(height: 8), button])
        : Row(
            children: [
              Expanded(child: field),
              const SizedBox(width: 8),
              button,
            ],
          ),
  );

  Widget _guestToggle() {
    final created = _created;
    final value = created != null ? created.allowGuests : _allowGuests;
    final disabled = _saving || _toggling;
    return Row(
      children: [
        Checkbox(
          key: const Key('meetingAllowGuests'),
          value: value,
          activeColor: _green,
          onChanged: disabled ? null : (v) => unawaited(_changeGuests(v ?? false)),
        ),
        Flexible(
          child: GestureDetector(
            onTap: disabled ? null : () => unawaited(_changeGuests(!value)),
            child: Text(
              'meeting.guest.allow_full'.tr(),
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.slate800),
            ),
          ),
        ),
        Tooltip(
          message: 'meeting.guest.allow_hint'.tr(),
          triggerMode: TooltipTriggerMode.tap,
          child: const Padding(
            padding: EdgeInsets.all(6),
            child: Icon(Icons.help_outline_rounded, size: 18, color: AppColors.slate400),
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------- danh sách phòng họp

  List<MeetingInfo> get _sorted {
    final list = [..._items];
    int by(String a, String b) => a.toLowerCase().compareTo(b.toLowerCase());
    switch (_sort) {
      case _Sort.none:
        return list;
      case _Sort.titleAsc:
        return list..sort((a, b) => by(a.title, b.title));
      case _Sort.titleDesc:
        return list..sort((a, b) => by(b.title, a.title));
      case _Sort.linkAsc:
        return list..sort((a, b) => by(a.link, b.link));
      case _Sort.linkDesc:
        return list..sort((a, b) => by(b.link, a.link));
    }
  }

  void _toggleSort(bool title) {
    setState(() {
      final asc = title ? _Sort.titleAsc : _Sort.linkAsc;
      final desc = title ? _Sort.titleDesc : _Sort.linkDesc;
      _sort = _sort == asc ? desc : (_sort == desc ? _Sort.none : asc);
    });
  }

  Widget _listBox() {
    return _box(
      title: 'meeting.list.title'.tr(),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextField(
                key: const Key('meetingJoinField'),
                controller: _link,
                keyboardType: TextInputType.url,
                autocorrect: false,
                textInputAction: TextInputAction.go,
                onSubmitted: (_) => unawaited(_joinByLink()),
                decoration: _decoration(hint: 'meeting.hub.join_hint'.tr()).copyWith(errorText: _joinError),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              style: _secondaryStyle.copyWith(minimumSize: const WidgetStatePropertyAll(Size(0, 44))),
              onPressed: _joinByLink,
              child: Text('meeting.hub.join_button'.tr()),
            ),
          ],
        ),
        const SizedBox(height: 10),
        ..._listBody(),
      ],
    );
  }

  Widget _head(String text, {bool? title}) {
    final label = Text(
      text,
      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.slate600),
    );
    if (title == null) return label;
    final asc = title ? _Sort.titleAsc : _Sort.linkAsc;
    final desc = title ? _Sort.titleDesc : _Sort.linkDesc;
    final active = _sort == asc || _sort == desc;
    return InkWell(
      onTap: () => _toggleSort(title),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(child: label),
          Icon(_sort == desc ? Icons.arrow_drop_down_rounded : Icons.arrow_drop_up_rounded, size: 18, color: active ? AppColors.primary : AppColors.slate300),
        ],
      ),
    );
  }

  List<Widget> _listBody() {
    if (_loading && _items.isEmpty) {
      return const [
        Padding(
          padding: EdgeInsets.all(24),
          child: Center(child: CircularProgressIndicator()),
        ),
      ];
    }
    if (_loadError != null && _items.isEmpty) {
      return [
        Text(_loadError!, style: const TextStyle(color: _danger)),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(onPressed: _load, child: Text('meeting.hub.retry'.tr())),
        ),
      ];
    }
    return [
      Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppColors.slate200),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              color: _soft,
              padding: const EdgeInsets.fromLTRB(10, 8, 4, 8),
              child: Row(
                children: [
                  Expanded(flex: 5, child: _head('meeting.list.name'.tr(), title: true)),
                  const SizedBox(width: 8),
                  Expanded(flex: 5, child: _head('meeting.list.link'.tr(), title: false)),
                  SizedBox(width: 52, child: Center(child: _head('meeting.list.detail'.tr()))),
                ],
              ),
            ),
            if (_items.isEmpty)
              Padding(
                padding: const EdgeInsets.all(18),
                child: Text(
                  'meeting.list.empty'.tr(),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.slate500),
                ),
              ),
            for (final m in _sorted) _row(m),
          ],
        ),
      ),
    ];
  }

  Widget _row(MeetingInfo meeting) {
    final mine = meeting.isMine(_me);
    final status = meeting.statusAt(DateTime.now());
    final usable = status != MeetingStatus.revoked && status != MeetingStatus.expired;
    final (label, color) = switch (status) {
      MeetingStatus.now => ('meeting.status.now'.tr(), const Color(0xFF059669)),
      MeetingStatus.upcoming => ('meeting.status.upcoming'.tr(), const Color(0xFF2563EB)),
      MeetingStatus.open => ('meeting.status.open'.tr(), const Color(0xFF64748B)),
      MeetingStatus.expired => ('meeting.status.expired'.tr(), const Color(0xFF94A3B8)),
      MeetingStatus.revoked => ('meeting.status.revoked'.tr(), const Color(0xFF94A3B8)),
    };
    final highlight = _created?.id == meeting.id;
    return Container(
      key: Key('meetingRow-${meeting.id}'),
      decoration: BoxDecoration(
        color: highlight ? AppColors.emerald50 : Colors.white,
        border: const Border(top: BorderSide(color: AppColors.slate100)),
      ),
      padding: const EdgeInsets.fromLTRB(10, 8, 4, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 5,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  meeting.title,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.slate900),
                ),
                const SizedBox(height: 2),
                Text(
                  meeting.scheduledAt != null ? '$label · ${formatMeetingTime(meeting.scheduledAt!)}' : label,
                  style: TextStyle(color: color, fontSize: 11.5, fontWeight: FontWeight.w600),
                ),
                if (meeting.allowGuests) ...[const SizedBox(height: 3), _guestTag('meeting.setup.has_guests'.tr())],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 5,
            child: Text(meeting.link, style: const TextStyle(color: AppColors.slate600, fontSize: 12.5)),
          ),
          SizedBox(
            width: 52,
            child: PopupMenuButton<_Action>(
              key: Key('meetingMenu-${meeting.id}'),
              tooltip: 'meeting.list.detail'.tr(),
              icon: const Icon(Icons.more_horiz_rounded, color: AppColors.primary),
              onSelected: (action) => unawaited(_onAction(meeting, action)),
              itemBuilder: (_) => [
                if (usable) _item(_Action.join, Icons.videocam_rounded, 'meeting.join'.tr()),
                _item(_Action.copy, Icons.copy_rounded, 'meeting.copy_link'.tr()),
                _item(_Action.share, Icons.send_rounded, 'meeting.setup.invite_share'.tr()),
                if (mine && usable)
                  CheckedPopupMenuItem<_Action>(
                    key: Key('meetingGuests-${meeting.id}'),
                    value: _Action.guests,
                    checked: meeting.allowGuests,
                    child: Text('meeting.guest.allow'.tr()),
                  ),
                if (mine && meeting.allowGuests && meeting.guestUrl.isNotEmpty) ...[
                  _item(_Action.guestShare, Icons.person_add_alt_1_rounded, 'meeting.guest.share'.tr()),
                  _item(_Action.guestCopy, Icons.copy_all_rounded, 'meeting.guest.copy'.tr()),
                ],
                if (mine) _item(_Action.revoke, Icons.link_off_rounded, 'meeting.delete'.tr(), color: _danger),
              ],
            ),
          ),
        ],
      ),
    );
  }

  PopupMenuItem<_Action> _item(_Action value, IconData icon, String text, {Color? color}) => PopupMenuItem<_Action>(
    value: value,
    height: 42,
    child: Row(
      children: [
        Icon(icon, size: 19, color: color ?? AppColors.slate600),
        const SizedBox(width: 10),
        Flexible(
          child: Text(text, style: TextStyle(color: color ?? AppColors.slate800, fontSize: 14)),
        ),
      ],
    ),
  );

  Future<void> _onAction(MeetingInfo meeting, _Action action) async {
    switch (action) {
      case _Action.join:
        await _openMeeting(meeting);
      case _Action.copy:
        await copyMeetingLink(context, meeting.link);
      case _Action.share:
        await shareMeeting(context, meeting);
      case _Action.guests:
        await _setGuests(meeting, !meeting.allowGuests);
      case _Action.guestShare:
        await shareGuestMeeting(context, meeting);
      case _Action.guestCopy:
        await copyMeetingLink(context, meeting.guestUrl);
      case _Action.revoke:
        await _revoke(meeting);
    }
  }
}
