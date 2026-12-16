import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/app_toast.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../workspace/data/models/workspace_models.dart';
import '../../../workspace/data/services/workspace_service.dart';
import '../../../workspace/presentation/widgets/tabs/calendar/calendar_people_picker.dart';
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

/// Màn "Họp trực tuyến" (một màn, cùng bố cục với web): người tổ chức, tên + giờ bắt đầu/kết thúc, người tham gia (mỗi người nhận thông
/// báo mời), khung "Đường dẫn phòng họp" (Tạo cuộc họp → tạo xong form tự xoá, link tự sao chép, phòng mới lên đầu danh sách), ô "Cho phép
/// khách tham gia cuộc họp", và khung "Danh sách phòng họp" (phòng mình tạo + phòng được mời; mỗi phòng một thẻ: tên, thời gian, vai, link
/// đầy đủ, link khách, người tham gia, menu "…": Vào họp, Sao chép, Mời; riêng chủ phòng thêm khách và Thu hồi).
class MeetingHubScreen extends StatefulWidget {
  const MeetingHubScreen({super.key, this.api, this.me, this.organizer, this.loadPeople, this.pickDateTime});

  /// Cho thử nghiệm truyền API giả.
  final MeetingApi? api;
  final String? me;

  /// Tên người tổ chức (mặc định: người đang đăng nhập); rỗng thì ẩn ô.
  final String? organizer;

  /// Nguồn người để mời (mặc định: danh bạ công ty như ô chọn người tham dự của lịch, kèm chức danh/phòng ban).
  final Future<List<CalendarPerson>> Function()? loadPeople;

  /// Chọn ngày giờ (mặc định: lịch rồi đồng hồ của hệ thống). Cho thử nghiệm truyền bản giả.
  final Future<DateTime?> Function(BuildContext context, DateTime initial)? pickDateTime;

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
  DateTime? _endAt;
  bool _describing = false;

  /// Người được mời (id), theo thứ tự chọn.
  List<String> _participantIds = const [];

  /// Danh bạ để chọn người; tải lần đầu bấm ô "Người tham gia".
  List<CalendarPerson>? _people;
  bool _peopleLoading = false;
  String? _peopleError;
  bool _allowGuests = false;
  bool _saving = false;
  String? _error;

  /// Phòng vừa tạo: tô sáng dòng đó trong danh sách (form đã xoá để tạo tiếp).
  String? _lastCreated;

  String get _me => widget.me ?? CallService.instance.controller.value?.me ?? '';
  String get _organizer => (widget.organizer ?? AuthProvider.instance?.fullName ?? '').trim();
  String get _myUserId => _me.isNotEmpty ? _me : (AuthProvider.instance?.userId ?? '');

  /// Danh bạ công ty (cùng nguồn với ô chọn người tham dự của lịch): tên + chức danh · phòng ban, không có thì email.
  static Future<List<CalendarPerson>> _loadDirectoryPeople() async {
    final directory = await WorkspaceService().getDirectory();
    final people = [
      for (final p in directory?.people ?? const <WorkspaceDirectoryPerson>[])
        if (p.userId.isNotEmpty) CalendarPerson(userId: p.userId, name: p.displayName, subtitle: _personDetail(p)),
    ];
    people.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return people;
  }

  static String? _personDetail(WorkspaceDirectoryPerson p) {
    final parts = [p.positionName?.trim() ?? '', p.unitNames.join(', ').trim()].where((e) => e.isNotEmpty).toList();
    if (parts.isNotEmpty) return parts.join(' · ');
    final email = p.email?.trim() ?? '';
    return email.isEmpty ? null : email;
  }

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

  Future<DateTime?> _pickDateTime(DateTime initial) async {
    final custom = widget.pickDateTime;
    if (custom != null) return custom(context, initial);
    final now = DateTime.now();
    final first = DateTime(now.year, now.month, now.day);
    final last = now.add(const Duration(days: 365));
    final date = await showDatePicker(
      context: context,
      initialDate: initial.isBefore(first) ? first : (initial.isAfter(last) ? last : initial),
      firstDate: first,
      lastDate: last,
    );
    if (date == null || !mounted) return null;
    final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(initial));
    if (time == null) return null;
    return DateTime(date.year, date.month, date.day, time.hour, time.minute);
  }

  /// Chọn giờ bắt đầu; chưa có giờ kết thúc thì tự đặt kết thúc sau 60 phút.
  Future<void> _pickStart() async {
    final picked = await _pickDateTime(_scheduledAt ?? DateTime.now().add(const Duration(hours: 1)));
    if (picked == null || !mounted) return;
    setState(() {
      _scheduledAt = picked;
      _endAt = meetingEndAfterStartPicked(picked, _endAt);
      _error = null;
    });
  }

  Future<void> _pickEnd() async {
    final start = _scheduledAt;
    if (start == null) {
      setState(() => _error = validateMeetingRange(null, DateTime.now()));
      return;
    }
    final picked = await _pickDateTime(_endAt ?? meetingEndAfterStartPicked(start, null));
    if (picked == null || !mounted) return;
    setState(() {
      _endAt = picked;
      _error = null;
    });
  }

  /// Lỗi giờ (kết thúc không sau bắt đầu), hiện ngay dưới hai ô giờ.
  String? get _rangeError => validateMeetingRange(_scheduledAt, _endAt);

  Future<void> _pickPeople() async {
    var people = _people;
    if (people == null) {
      setState(() {
        _peopleLoading = true;
        _peopleError = null;
      });
      List<CalendarPerson> loaded = const [];
      try {
        loaded = await (widget.loadPeople ?? _loadDirectoryPeople)();
      } catch (e) {
        debugPrint('[Meeting] load people failed: $e');
      }
      if (!mounted) return;
      setState(() {
        _peopleLoading = false;
        if (loaded.isEmpty) {
          _peopleError = 'meeting.setup.participants_failed'.tr();
        } else {
          _people = loaded;
        }
      });
      if (loaded.isEmpty) return;
      people = loaded;
    }
    final me = _myUserId.toLowerCase();
    final result = await showCalendarPeopleSheet(context, people: people.where((p) => p.userId.toLowerCase() != me).toList(), initial: _participantIds);
    if (result == null || !mounted) return;
    final unique = result.toSet().toList();
    setState(() => _participantIds = unique.take(kMeetingParticipantsMax).toList());
    if (unique.length > kMeetingParticipantsMax) {
      AppToast.show(context, 'meeting.setup.participants_max'.tr(args: {'n': kMeetingParticipantsMax}), isError: true);
    }
  }

  CalendarPerson? _personOf(String id) => _people?.where((p) => p.userId == id).firstOrNull;

  Future<void> _submit() async {
    if (_saving) return;
    final problem = validateMeetingTitle(_title.text);
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    // Giờ kết thúc không sau giờ bắt đầu: lỗi đã hiện ngay dưới hai ô giờ, không gửi.
    if (_rangeError != null) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    MeetingInfo info;
    try {
      info = await _api.create(
        title: _title.text,
        scheduledAt: _scheduledAt,
        endAt: _scheduledAt == null ? null : _endAt,
        description: _description.text,
        allowGuests: _allowGuests,
        participantUserIds: _participantIds,
      );
    } on MeetingApiException catch (e) {
      // Lỗi: giữ nguyên dữ liệu form để sửa.
      if (mounted) setState(() => _error = e.message);
      return;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
    if (!mounted) return;
    // Tạo xong: phòng mới lên đầu danh sách (tô sáng), form trống để tạo tiếp ngay, link tự sao chép.
    setState(() {
      _lastCreated = info.id;
      _items = [info, ..._items.where((e) => e.id != info.id)];
      _title.clear();
      _description.clear();
      _describing = false;
      _scheduledAt = null;
      _endAt = null;
      _participantIds = const [];
      _allowGuests = false;
      _error = null;
    });
    var copied = false;
    try {
      await Clipboard.setData(ClipboardData(text: info.link));
      copied = true;
    } catch (_) {
      copied = false;
    }
    if (mounted) AppToast.show(context, (copied ? 'meeting.setup.created_copied' : 'meeting.setup.created').tr());
  }

  Future<void> _openMeeting(MeetingInfo info) async {
    await CallService.instance.openMeeting(info.code, knownTitle: info.title);
  }

  void _replace(MeetingInfo updated) {
    setState(() {
      _items = [for (final e in _items) e.id == updated.id ? updated : e];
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
              _participantsField(),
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

  Widget _timeField({
    required Key key,
    required String hint,
    required DateTime? value,
    required bool locked,
    required VoidCallback onTap,
    required VoidCallback onClear,
  }) {
    return InkWell(
      key: key,
      onTap: locked ? null : onTap,
      borderRadius: BorderRadius.circular(8),
      child: InputDecorator(
        isEmpty: value == null,
        decoration: _decoration(
          hint: hint,
          locked: locked,
          suffix: value != null && !locked
              ? IconButton(tooltip: 'meeting.create.clear_time'.tr(), icon: const Icon(Icons.close_rounded, size: 20), onPressed: onClear)
              : const Icon(Icons.calendar_month_rounded, size: 20, color: AppColors.primary),
        ),
        child: Text(value == null ? '' : formatMeetingTime(value), style: const TextStyle(fontSize: 14.5)),
      ),
    );
  }

  Widget _nameAndTime() {
    final locked = _saving;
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
    final start = _timeField(
      key: const Key('meetingTime'),
      hint: 'meeting.setup.start'.tr(),
      value: _scheduledAt,
      locked: locked,
      onTap: () => unawaited(_pickStart()),
      // Bỏ giờ bắt đầu thì bỏ luôn giờ kết thúc (kết thúc cần có bắt đầu).
      onClear: () => setState(() {
        _scheduledAt = null;
        _endAt = null;
      }),
    );
    final end = _timeField(
      key: const Key('meetingEndTime'),
      hint: 'meeting.setup.end'.tr(),
      value: _endAt,
      locked: locked,
      onTap: () => unawaited(_pickEnd()),
      onClear: () => setState(() => _endAt = null),
    );
    final rangeError = _rangeError;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _label(
          'meeting.setup.name_time'.tr(),
          trailing: Text('${_title.text.length}/120', style: const TextStyle(fontSize: 12, color: AppColors.slate500)),
        ),
        LayoutBuilder(
          builder: (context, box) {
            final times = box.maxWidth >= 400
                ? Row(
                    children: [
                      Expanded(child: start),
                      const SizedBox(width: 8),
                      Expanded(child: end),
                    ],
                  )
                : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [start, const SizedBox(height: 8), end]);
            if (box.maxWidth >= 760) {
              return Row(
                children: [
                  Expanded(child: name),
                  const SizedBox(width: 8),
                  SizedBox(width: 400, child: times),
                ],
              );
            }
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [name, const SizedBox(height: 8), times]);
          },
        ),
        if (rangeError != null)
          Padding(
            key: const Key('meetingRangeError'),
            padding: const EdgeInsets.only(top: 6),
            child: Text(rangeError, style: const TextStyle(color: _danger, fontSize: 13)),
          ),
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

  /// Ô "Người tham gia": bấm mở bảng chọn người của lịch (tìm theo tên/chức danh); người đã chọn hiện từng dòng tên + chức danh · phòng
  /// ban, bỏ được từng người.
  Widget _participantsField() {
    final locked = _saving;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _label(
          'meeting.setup.participants'.tr(),
          trailing: _participantIds.isEmpty
              ? null
              : Text(
                  'meeting.people_count'.tr(args: {'n': _participantIds.length}),
                  style: const TextStyle(fontSize: 12, color: AppColors.slate500),
                ),
        ),
        InkWell(
          key: const Key('meetingParticipants'),
          onTap: locked || _peopleLoading ? null : () => unawaited(_pickPeople()),
          borderRadius: BorderRadius.circular(8),
          child: InputDecorator(
            isEmpty: true,
            decoration: _decoration(
              hint: 'meeting.setup.participants_hint'.tr(),
              locked: locked,
              suffix: _peopleLoading
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                    )
                  : const Icon(Icons.person_add_alt_1_rounded, size: 20, color: AppColors.primary),
            ),
            child: const SizedBox.shrink(),
          ),
        ),
        if (_peopleError != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(_peopleError!, style: const TextStyle(color: _danger, fontSize: 13)),
          ),
        for (final id in _participantIds) _selectedPerson(id, locked),
      ],
    );
  }

  Widget _selectedPerson(String id, bool locked) {
    final person = _personOf(id);
    final detail = person?.subtitle?.trim() ?? '';
    return Container(
      key: Key('meetingParticipant-$id'),
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.fromLTRB(10, 4, 0, 4),
      decoration: BoxDecoration(
        color: _soft,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.slate200),
      ),
      child: Row(
        children: [
          const Icon(Icons.person_rounded, size: 18, color: AppColors.slate500),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  person?.name ?? id,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.slate800),
                ),
                if (detail.isNotEmpty) Text(detail, style: const TextStyle(fontSize: 12.5, color: AppColors.slate500)),
              ],
            ),
          ),
          IconButton(
            key: Key('meetingParticipantRemove-$id'),
            tooltip: 'meeting.setup.participant_remove'.tr(),
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.close_rounded, size: 18, color: AppColors.slate500),
            onPressed: locked ? null : () => setState(() => _participantIds = _participantIds.where((e) => e != id).toList()),
          ),
        ],
      ),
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

  /// Ô link mờ của khung "Đường dẫn phòng họp" (phòng sắp tạo chưa có link; phòng đã tạo nằm ở danh sách bên dưới).
  Widget _linkField(String placeholder, {Key? key}) => Container(
    key: key,
    height: 44,
    padding: const EdgeInsets.symmetric(horizontal: 12),
    alignment: Alignment.centerLeft,
    decoration: BoxDecoration(
      color: _soft,
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: _line),
    ),
    child: Text(
      placeholder,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(color: AppColors.slate400, fontStyle: FontStyle.italic, fontSize: 13.5),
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
    return _box(
      title: 'meeting.setup.link'.tr(),
      children: [
        _fieldAndButton(
          _linkField('meeting.setup.link_placeholder'.tr(), key: const Key('meetingLink')),
          FilledButton(
            key: const Key('meetingSubmit'),
            style: _primaryStyle,
            onPressed: _saving ? null : () => unawaited(_submit()),
            child: _saving
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : Text('meeting.create.submit'.tr()),
          ),
        ),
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
    final value = _allowGuests;
    final disabled = _saving;
    return Row(
      children: [
        Checkbox(
          key: const Key('meetingAllowGuests'),
          value: value,
          activeColor: _green,
          onChanged: disabled ? null : (v) => setState(() => _allowGuests = v ?? false),
        ),
        Flexible(
          child: GestureDetector(
            onTap: disabled ? null : () => setState(() => _allowGuests = !value),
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
      // Thanh sắp xếp (Tên / Link); mỗi phòng một thẻ xếp dọc để link đầy đủ và người tham gia không tràn ngang ở màn hẹp.
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(color: _soft, borderRadius: BorderRadius.circular(8)),
        child: Row(
          children: [
            Flexible(child: _head('meeting.list.name'.tr(), title: true)),
            const SizedBox(width: 16),
            Flexible(child: _head('meeting.list.link'.tr(), title: false)),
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
    ];
  }

  Widget _tag(String text, {Color color = AppColors.slate600, Color background = AppColors.slate100, Key? key}) => Container(
    key: key,
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
    decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(99)),
    child: Text(
      text,
      style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700),
    ),
  );

  /// Một mục thông tin của thẻ phòng: nhãn nhỏ ở trên, nội dung (đầy đủ, tự xuống dòng) ở dưới.
  Widget _info(String label, List<Widget> value) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: AppColors.slate500),
        ),
        const SizedBox(height: 2),
        ...value,
      ],
    ),
  );

  Widget _row(MeetingInfo meeting) {
    final mine = meeting.isMine(_me);
    final role = meeting.roleFor(_me);
    final status = meeting.statusAt(DateTime.now());
    final usable = status != MeetingStatus.revoked && status != MeetingStatus.expired;
    final (label, color) = switch (status) {
      MeetingStatus.now => ('meeting.status.now'.tr(), const Color(0xFF059669)),
      MeetingStatus.upcoming => ('meeting.status.upcoming'.tr(), const Color(0xFF2563EB)),
      MeetingStatus.open => ('meeting.status.open'.tr(), const Color(0xFF64748B)),
      MeetingStatus.expired => ('meeting.status.expired'.tr(), const Color(0xFF94A3B8)),
      MeetingStatus.revoked => ('meeting.status.revoked'.tr(), const Color(0xFF94A3B8)),
    };
    final roleText = switch (role) {
      MeetingRole.owner => 'meeting.list.owner'.tr(),
      MeetingRole.invited =>
        meeting.creatorName.trim().isNotEmpty ? 'meeting.list.invited_by'.tr(args: {'name': meeting.creatorName.trim()}) : 'meeting.list.invited'.tr(),
      MeetingRole.link => 'meeting.list.by_link'.tr(),
    };
    final at = meeting.scheduledAt;
    final showGuestLink = mine && meeting.allowGuests && meeting.guestUrl.isNotEmpty;
    final highlight = _lastCreated == meeting.id;
    const valueStyle = TextStyle(color: AppColors.slate700, fontSize: 13);
    return Container(
      key: Key('meetingRow-${meeting.id}'),
      margin: const EdgeInsets.only(top: 8),
      decoration: BoxDecoration(
        color: highlight ? AppColors.emerald50 : Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: highlight ? AppColors.emerald200 : AppColors.slate200),
      ),
      padding: const EdgeInsets.fromLTRB(12, 10, 2, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  meeting.title,
                  style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: AppColors.slate900),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    _tag(label, color: color, background: color.withValues(alpha: 0.1)),
                    _tag(
                      roleText,
                      key: Key('meetingRole-${meeting.id}'),
                      color: role == MeetingRole.owner ? _greenStrong : const Color(0xFF1D4ED8),
                      background: role == MeetingRole.owner ? AppColors.emerald50 : const Color(0xFFEFF6FF),
                    ),
                    if (meeting.allowGuests) _guestTag('meeting.setup.has_guests'.tr()),
                  ],
                ),
                _info('meeting.list.time'.tr(), [
                  Text(
                    at == null ? 'meeting.create.scheduled_none'.tr() : formatMeetingRange(at, meeting.endAt),
                    key: Key('meetingTimeText-${meeting.id}'),
                    style: valueStyle,
                  ),
                ]),
                _info('meeting.list.my_link'.tr(), [Text(meeting.link, key: Key('meetingLinkText-${meeting.id}'), style: valueStyle)]),
                if (showGuestLink)
                  _info('meeting.list.guest_link'.tr(), [Text(meeting.guestUrl, key: Key('meetingGuestLink-${meeting.id}'), style: valueStyle)]),
                if (meeting.participants.isNotEmpty)
                  _info('${'meeting.list.participants'.tr()} (${meeting.participants.length})', [
                    for (final p in meeting.participants)
                      Text(
                        p.detail.isEmpty ? '• ${p.name}' : '• ${p.name} — ${p.detail}',
                        key: Key('meetingPerson-${meeting.id}-${p.userId}'),
                        style: valueStyle,
                      ),
                  ]),
              ],
            ),
          ),
          SizedBox(
            width: 44,
            child: PopupMenuButton<_Action>(
              key: Key('meetingMenu-${meeting.id}'),
              tooltip: 'meeting.list.detail'.tr(),
              icon: const Icon(Icons.more_horiz_rounded, color: AppColors.primary),
              onSelected: (action) => unawaited(_onAction(meeting, action)),
              itemBuilder: (_) => [
                if (usable) _item(_Action.join, Icons.videocam_rounded, 'meeting.join'.tr()),
                _item(_Action.copy, Icons.copy_rounded, 'meeting.copy_link'.tr()),
                _item(_Action.share, Icons.send_rounded, 'meeting.setup.invite_share'.tr()),
                // Người được mời chỉ vào họp, sao chép, chia sẻ; khách và thu hồi chỉ chủ phòng.
                if (mine && usable)
                  CheckedPopupMenuItem<_Action>(
                    key: Key('meetingGuests-${meeting.id}'),
                    value: _Action.guests,
                    checked: meeting.allowGuests,
                    child: Text('meeting.guest.allow'.tr()),
                  ),
                if (showGuestLink) ...[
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
