import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/app_toast.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../../shared/widgets/app_bottom_sheet.dart';
import '../../../calendar/data/calendar_service.dart';
import '../../../calendar/domain/calendar_models.dart';
import '../../data/meeting_api_client.dart';
import '../../data/meeting_chat_gateway.dart';
import '../../domain/meeting_api.dart';
import '../../domain/meeting_chat_share.dart';
import '../../domain/meeting_logic.dart';
import '../../domain/meeting_people.dart';
import '../call_service.dart';
import '../widgets/meeting_chat_share_sheet.dart';
import '../widgets/meeting_people_sheet.dart';
import '../widgets/meeting_share.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

const _green = AppColors.emerald600;
const _greenStrong = AppColors.emerald700;
const _line = AppColors.slate300;
const _soft = AppColors.slate50;
const _danger = WebPalette.danger500;

/// Màn "Họp trực tuyến" (một màn, cùng bố cục với web theo mẫu): Người tổ chức, Chức danh/Phòng ban CỦA NGƯỜI TỔ CHỨC (theo cây phòng ban của
/// Lịch biểu; không có thì ẩn), tên + giờ BẮT ĐẦU (không có giờ kết thúc), khung "Đường dẫn phòng họp" (Tạo cuộc họp; hàng "N thành viên" + nút
/// "Mời" chọn người hàng loạt, chip gọn bên dưới), ô "Cho phép khách tham gia cuộc họp", và khung "Danh sách phòng họp" (phòng mình tạo + phòng
/// được mời; mỗi phòng một thẻ: tên, giờ · N thành viên · vai, Link của tôi, Link khách, menu "…": Xem chi tiết, Vào họp, Sao chép, Chia sẻ vào
/// chat; riêng chủ phòng thêm khách và Thu hồi).
class MeetingHubScreen extends StatefulWidget {
  const MeetingHubScreen({super.key, this.api, this.me, this.organizer, this.loadPeopleTree, this.pickDateTime, this.chatGateway});

  /// Cho thử nghiệm truyền API giả.
  final MeetingApi? api;
  final String? me;

  /// Tên người tổ chức (mặc định: người đang đăng nhập); rỗng thì ẩn ô.
  final String? organizer;

  /// Nguồn người để mời: cây phòng ban của Lịch biểu (mặc định `GET calendar/people-tree`, có chức danh và phòng ban).
  final Future<CalendarPeopleTree> Function()? loadPeopleTree;

  /// Chọn ngày giờ (mặc định: lịch rồi đồng hồ của hệ thống). Cho thử nghiệm truyền bản giả.
  final Future<DateTime?> Function(BuildContext context, DateTime initial)? pickDateTime;

  /// Chat để "Chia sẻ vào chat" (mặc định: chat nội bộ thật). Cho thử nghiệm truyền bản giả.
  final MeetingChatGateway? chatGateway;

  @override
  State<MeetingHubScreen> createState() => _MeetingHubScreenState();
}

enum _Sort { none, titleAsc, titleDesc, linkAsc, linkDesc }

enum _Action { details, join, copy, share, guests, guestShare, guestCopy, revoke }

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

  /// Chip người được mời: hiện/ẩn (bấm "N thành viên") và hiện hết hay vài chip đầu.
  bool _showChips = true;
  bool _allChips = false;

  /// Người đã chọn (id; có thể gồm chính mình khi tích cả phòng, lúc gửi sẽ bỏ).
  Set<String> _selected = const {};

  /// Danh bạ theo cây phòng ban (tải khi mở màn để có chức danh/phòng ban của người tổ chức, hoặc lần đầu bấm "Mời").
  MeetingPeopleDirectory? _directory;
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

  @override
  void initState() {
    super.initState();
    _title.addListener(_onTitle);
    unawaited(_load());
    // App thật (hoặc thử nghiệm có nguồn cây phòng ban): tải sẵn danh bạ để hiện chức danh/phòng ban của người tổ chức; lỗi thì im lặng.
    if (widget.api == null || widget.loadPeopleTree != null) unawaited(_loadDirectory(quiet: true));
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

  /// Chọn ngày giờ bắt đầu (không có giờ kết thúc).
  Future<void> _pickStart() async {
    final picked = await _pickDateTime(_scheduledAt ?? DateTime.now().add(const Duration(hours: 1)));
    if (picked == null || !mounted) return;
    setState(() {
      _scheduledAt = picked;
      _error = null;
    });
  }

  /// Tải danh bạ cây phòng ban một lần; [quiet] = không báo lỗi (tải sẵn khi mở màn).
  Future<MeetingPeopleDirectory?> _loadDirectory({bool quiet = false}) async {
    final existing = _directory;
    if (existing != null) return existing;
    if (_peopleLoading) return null;
    setState(() {
      _peopleLoading = true;
      _peopleError = null;
    });
    MeetingPeopleDirectory? loaded;
    try {
      final tree = await (widget.loadPeopleTree ?? () => CalendarService().getPeopleTree())();
      loaded = MeetingPeopleDirectory.fromTree(tree);
    } catch (e) {
      debugPrint('[Meeting] load people tree failed: $e');
    }
    if (!mounted) return null;
    final ok = loaded != null && !loaded.isEmpty;
    setState(() {
      _peopleLoading = false;
      if (ok) {
        _directory = loaded;
      } else if (!quiet) {
        _peopleError = 'meeting.setup.participants_failed'.tr();
      }
    });
    return ok ? loaded : null;
  }

  Future<void> _pickPeople() async {
    final directory = _directory ?? await _loadDirectory();
    if (directory == null || !mounted) return;
    final result = await showMeetingPeopleSheet(context, directory: directory, initial: _selected, me: _myUserId);
    if (result == null || !mounted) return;
    setState(() {
      _selected = result;
      _showChips = true;
    });
  }

  /// Chức danh · phòng ban của người tổ chức (chính mình) theo cây phòng ban; chưa có thì rỗng (ẩn ô).
  String get _organizerRole => _myUserId.isEmpty ? '' : (_directory?.detailOf(_myUserId) ?? '');

  /// Danh sách mời thật sự: đã mở rộng thành từng người, bỏ trùng, bỏ chính mình.
  List<String> get _invitees => meetingInvitees(_directory, _selected, _myUserId);

  void _removePeople(Iterable<String> ids) => setState(() => _selected = {..._selected}..removeAll(ids));

  /// Bấm chip nhóm: danh sách thành viên để bớt từng người, hoặc bỏ cả nhóm.
  Future<void> _openGroup(MeetingPeopleGroup group) async {
    final dir = _directory;
    await showAppModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          final members = group.ids.where(_selected.contains).toList();
          return ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.75),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
                  child: Text(
                    '${group.name} · ${'meeting.people_count'.tr(args: {'n': members.length})}',
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.slate800),
                  ),
                ),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final id in members)
                        ListTile(
                          dense: true,
                          title: Text(dir?.nameOf(id) ?? id),
                          subtitle: (dir?.detailOf(id) ?? '').isEmpty ? null : Text(dir!.detailOf(id)),
                          trailing: IconButton(
                            key: Key('meetingGroupMemberRemove-$id'),
                            tooltip: 'meeting.setup.participant_remove'.tr(),
                            icon: const Icon(LucideIcons.x, size: 18),
                            onPressed: () {
                              _removePeople([id]);
                              setSheet(() {});
                              if (members.length <= 1) Navigator.pop(ctx);
                            },
                          ),
                        ),
                    ],
                  ),
                ),
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
                    child: OutlinedButton.icon(
                      key: const Key('meetingGroupRemoveAll'),
                      style: OutlinedButton.styleFrom(foregroundColor: _danger),
                      icon: BrandSlotIcon.lucide(MobileIconSlots.callMeetingRemoveGroup, LucideIcons.userMinus, size: 18),
                      label: Text('meeting.people.remove_group'.tr()),
                      onPressed: () {
                        _removePeople(members);
                        Navigator.pop(ctx);
                      },
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _submit() async {
    if (_saving) return;
    final problem = validateMeetingTitle(_title.text);
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    // Mời quá số người tối đa: lỗi đã hiện ngay tại hàng mời, không gửi (không âm thầm cắt bớt).
    final invitees = _invitees;
    if (meetingInviteeLimitError(invitees.length) != null) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    MeetingInfo info;
    try {
      info = await _api.create(
        title: _title.text,
        scheduledAt: _scheduledAt,
        description: _description.text,
        allowGuests: _allowGuests,
        participantUserIds: invitees,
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
      _selected = const {};
      _allChips = false;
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
            style: FilledButton.styleFrom(backgroundColor: _danger, foregroundColor: Colors.white),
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
              if (_organizerRole.isNotEmpty) ...[
                _label('meeting.setup.organizer_role'.tr()),
                _readOnlyBox(_organizerRole, key: const Key('meetingOrganizerRole')),
                const SizedBox(height: 12),
              ],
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

  Widget _readOnlyBox(String text, {Key? key}) => Container(
    key: key,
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
              ? IconButton(tooltip: 'meeting.create.clear_time'.tr(), icon: const Icon(LucideIcons.x, size: 20), onPressed: onClear)
              : BrandSlotIcon.lucide(MobileIconSlots.callMeetingSchedule, LucideIcons.calendarDays, size: 20, color: AppColors.primary),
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
      onClear: () => setState(() => _scheduledAt = null),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _label(
          'meeting.setup.name_time'.tr(),
          trailing: Text('${_title.text.length}/120', style: const TextStyle(fontSize: 12, color: AppColors.slate500)),
        ),
        LayoutBuilder(
          builder: (context, box) {
            if (box.maxWidth >= 560) {
              return Row(
                children: [
                  Expanded(child: name),
                  const SizedBox(width: 8),
                  SizedBox(width: 230, child: start),
                ],
              );
            }
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [name, const SizedBox(height: 8), start]);
          },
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

  /// Số chip hiện sẵn dưới hàng mời; nhiều hơn thì "Xem thêm" (form không dài ra khi mời đông).
  static const _chipPreview = 4;

  /// Hàng mời trong khung "Đường dẫn phòng họp" (theo mẫu): icon nhóm người + "N thành viên" (N = số người sẽ mời: bỏ trùng, bỏ mình) hoặc
  /// "Chưa mời ai" (bấm để ẩn/hiện chip, chưa mời thì mở bảng chọn) và nút xanh "Mời" (bảng chọn hàng loạt). Bên dưới là chip gọn theo nhóm
  /// (bấm chip nhóm để bớt từng người, x bỏ cả nhóm), tối đa vài chip rồi "Xem thêm".
  Widget _inviteRow() {
    final locked = _saving;
    final invitees = _invitees;
    final limit = meetingInviteeLimitError(invitees.length);
    final groups = groupMeetingInvitees(_directory, invitees, _myUserId);
    final shown = _allChips ? groups : groups.take(_chipPreview).toList();
    final count = invitees.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: InkWell(
                key: const Key('meetingMembers'),
                borderRadius: BorderRadius.circular(8),
                onTap: locked || _peopleLoading ? null : () => count > 0 ? setState(() => _showChips = !_showChips) : unawaited(_pickPeople()),
                child: Container(
                  height: 44,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: _soft,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: _line),
                  ),
                  child: Row(
                    children: [
                      BrandSlotIcon.lucide(MobileIconSlots.callMeetingParticipants, LucideIcons.users, size: 24, color: AppColors.primary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          count > 0 ? 'meeting.setup.members'.tr(args: {'n': count}) : 'meeting.setup.no_members'.tr(),
                          key: const Key('meetingMembersText'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 14, fontStyle: FontStyle.italic, color: AppColors.slate600),
                        ),
                      ),
                      if (_peopleLoading) const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton.icon(
              key: const Key('meetingParticipants'),
              style: _primaryStyle.copyWith(minimumSize: const WidgetStatePropertyAll(Size(88, 44))),
              onPressed: locked || _peopleLoading ? null : () => unawaited(_pickPeople()),
              icon: BrandSlotIcon.lucide(MobileIconSlots.callMeetingInvite, LucideIcons.userPlus, size: 18),
              label: Text('meeting.setup.invite'.tr()),
            ),
          ],
        ),
        if (_peopleError != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(_peopleError!, style: const TextStyle(color: _danger, fontSize: 13)),
          ),
        if (limit != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              limit,
              key: const Key('meetingParticipantsLimit'),
              style: const TextStyle(color: _danger, fontSize: 13),
            ),
          ),
        if (groups.isNotEmpty && _showChips) ...[
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: LayoutBuilder(
              builder: (context, box) => Wrap(spacing: 6, runSpacing: 6, children: [for (final g in shown) _groupChip(g, locked, box.maxWidth)]),
            ),
          ),
          if (groups.length > _chipPreview)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                key: const Key('meetingChipsMore'),
                style: TextButton.styleFrom(minimumSize: const Size(0, 44), padding: const EdgeInsets.symmetric(horizontal: 4)),
                onPressed: () => setState(() => _allChips = !_allChips),
                child: Text(_allChips ? 'meeting.setup.less'.tr() : 'meeting.setup.more_groups'.tr(args: {'n': groups.length - _chipPreview})),
              ),
            ),
        ],
      ],
    );
  }

  Widget _groupChip(MeetingPeopleGroup group, bool locked, double maxWidth) {
    final isGroup = group.kind != MeetingPeopleGroupKind.person;
    final detail = isGroup ? '' : (_directory?.detailOf(group.ids.first) ?? '');
    final icon = switch (group.kind) {
      MeetingPeopleGroupKind.unit || MeetingPeopleGroupKind.unitPart => LucideIcons.building2,
      MeetingPeopleGroupKind.position => LucideIcons.idCard,
      MeetingPeopleGroupKind.person => LucideIcons.user,
    };
    final slot = switch (group.kind) {
      MeetingPeopleGroupKind.unit || MeetingPeopleGroupKind.unitPart => MobileIconSlots.callMeetingGroupUnit,
      MeetingPeopleGroupKind.position => MobileIconSlots.callMeetingGroupPosition,
      MeetingPeopleGroupKind.person => MobileIconSlots.callMeetingGroupPerson,
    };
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: Material(
        color: isGroup ? AppColors.emerald50 : _soft,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: isGroup ? AppColors.emerald200 : AppColors.slate200),
        ),
        child: InkWell(
          key: Key('meetingChip-${group.key}'),
          borderRadius: BorderRadius.circular(18),
          onTap: locked || !isGroup ? null : () => unawaited(_openGroup(group)),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 4, 0, 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                BrandSlotIcon.lucide(slot, icon, size: 16, color: isGroup ? _greenStrong : AppColors.slate500),
                const SizedBox(width: 6),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        group.label,
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: isGroup ? _greenStrong : AppColors.slate800),
                      ),
                      if (detail.isNotEmpty) Text(detail, style: const TextStyle(fontSize: 11.5, color: AppColors.slate500)),
                    ],
                  ),
                ),
                IconButton(
                  key: Key('meetingChipRemove-${group.key}'),
                  tooltip: (isGroup ? 'meeting.people.remove_group' : 'meeting.setup.participant_remove').tr(),
                  // Vùng chạm đủ 44 × 44 (không dùng mật độ gọn: nó thu nút còn 40).
                  constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                  padding: EdgeInsets.zero,
                  icon: const Icon(LucideIcons.x, size: 16, color: AppColors.slate500),
                  onPressed: locked ? null : () => _removePeople(group.ids),
                ),
              ],
            ),
          ),
        ),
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
        const SizedBox(height: 10),
        _inviteRow(),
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
          activeColor: _green, checkColor: Colors.white,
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
          child: Padding(
            padding: EdgeInsets.all(6),
            child: BrandSlotIcon.lucide(MobileIconSlots.callMeetingGuestHelp, LucideIcons.circleHelp, size: 18, color: AppColors.slate400),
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
          Icon(_sort == desc ? LucideIcons.chevronDown : LucideIcons.chevronUp, size: 18, color: active ? AppColors.primary : AppColors.slate300),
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

  /// Một link trên thẻ: nhãn nhỏ, link đầy đủ (tự xuống dòng) và nút sao chép nhỏ (vùng chạm 44).
  Widget _linkLine(String label, String link, {required Key key, required Key copyKey}) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: AppColors.slate500),
              ),
              const SizedBox(height: 2),
              Text(
                link,
                key: key,
                style: const TextStyle(color: AppColors.slate700, fontSize: 13),
              ),
            ],
          ),
        ),
        IconButton(
          key: copyKey,
          tooltip: 'meeting.copy_link'.tr(),
          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          icon: BrandSlotIcon.lucide(MobileIconSlots.callMeetingCopyLink, LucideIcons.copy, size: 18, color: AppColors.slate500),
          onPressed: () => unawaited(copyMeetingLink(context, link)),
        ),
      ],
    ),
  );

  String _roleText(MeetingInfo meeting) => switch (meeting.roleFor(_me)) {
    MeetingRole.owner => 'meeting.list.owner'.tr(),
    MeetingRole.invited =>
      meeting.creatorName.trim().isNotEmpty ? 'meeting.list.invited_by'.tr(args: {'name': meeting.creatorName.trim()}) : 'meeting.list.invited'.tr(),
    MeetingRole.link => 'meeting.list.by_link'.tr(),
  };

  String _membersText(MeetingInfo m) =>
      m.participants.isEmpty ? 'meeting.setup.no_members'.tr() : 'meeting.setup.members'.tr(args: {'n': m.participants.length});

  /// Thẻ phòng (theo cột mẫu Tên phòng họp | Link | Chi tiết): tên đậm; dòng phụ giờ bắt đầu · N thành viên · vai · Có khách; Link của tôi và
  /// Link khách (chỉ phòng mình đang bật khách) đầy đủ, mỗi link có nút sao chép; "…" mở menu. Người tham gia xem ở "Xem chi tiết".
  Widget _row(MeetingInfo meeting) {
    final mine = meeting.isMine(_me);
    final role = meeting.roleFor(_me);
    final status = meeting.statusAt(DateTime.now());
    final usable = status != MeetingStatus.revoked && status != MeetingStatus.expired;
    final (label, color) = switch (status) {
      MeetingStatus.now => ('meeting.status.now'.tr(), WebPalette.success600X059669),
      MeetingStatus.upcoming => ('meeting.status.upcoming'.tr(), WebPalette.info500),
      MeetingStatus.open => ('meeting.status.open'.tr(), WebPalette.neutral500),
      MeetingStatus.expired => ('meeting.status.expired'.tr(), WebPalette.neutral400),
      MeetingStatus.revoked => ('meeting.status.revoked'.tr(), WebPalette.neutral400),
    };
    final at = meeting.scheduledAt;
    final showGuestLink = mine && meeting.allowGuests && meeting.guestUrl.isNotEmpty;
    final highlight = _lastCreated == meeting.id;
    const meta = TextStyle(color: AppColors.slate600, fontSize: 12.5);
    return Container(
      key: Key('meetingRow-${meeting.id}'),
      margin: const EdgeInsets.only(top: 8),
      decoration: BoxDecoration(
        color: highlight ? AppColors.emerald50 : Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: highlight ? AppColors.emerald200 : AppColors.slate200),
      ),
      padding: const EdgeInsets.fromLTRB(12, 10, 2, 6),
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
                  key: Key('meetingMeta-${meeting.id}'),
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (at != null) Text(formatMeetingTime(at), key: Key('meetingTimeText-${meeting.id}'), style: meta),
                    Text(_membersText(meeting), key: Key('meetingMembers-${meeting.id}'), style: meta),
                    _tag(
                      _roleText(meeting),
                      key: Key('meetingRole-${meeting.id}'),
                      color: role == MeetingRole.owner ? _greenStrong : WebPalette.info600X1d4ed8,
                      background: role == MeetingRole.owner ? AppColors.emerald50 : WebPalette.neutral100Xeff6ff,
                    ),
                    _tag(label, color: color, background: color.withValues(alpha: 0.1)),
                    if (meeting.allowGuests) _guestTag('meeting.setup.has_guests'.tr()),
                  ],
                ),
                _linkLine('meeting.list.my_link'.tr(), meeting.link, key: Key('meetingLinkText-${meeting.id}'), copyKey: Key('meetingCopyLink-${meeting.id}')),
                if (showGuestLink)
                  _linkLine(
                    'meeting.list.guest_link'.tr(),
                    meeting.guestUrl,
                    key: Key('meetingGuestLink-${meeting.id}'),
                    copyKey: Key('meetingCopyGuest-${meeting.id}'),
                  ),
              ],
            ),
          ),
          SizedBox(
            width: 44,
            child: PopupMenuButton<_Action>(
              key: Key('meetingMenu-${meeting.id}'),
              tooltip: 'meeting.list.detail'.tr(),
              icon: BrandSlotIcon.lucide(MobileIconSlots.callMeetingMenu, LucideIcons.ellipsis, color: AppColors.primary),
              onSelected: (action) => unawaited(_onAction(meeting, action)),
              itemBuilder: (_) => [
                _item(_Action.details, LucideIcons.info, 'meeting.list.view_details'.tr(), slot: MobileIconSlots.callMeetingDetails),
                if (usable) _item(_Action.join, LucideIcons.video, 'meeting.join'.tr(), slot: MobileIconSlots.callMeetingJoin),
                _item(_Action.copy, LucideIcons.copy, 'meeting.copy_link'.tr(), slot: MobileIconSlots.callMeetingCopyLink),
                _item(_Action.share, LucideIcons.share2, 'meeting.share.title'.tr(), slot: MobileIconSlots.callMeetingShareChat),
                // Người được mời: xem chi tiết, vào họp, sao chép, chia sẻ link của mình; khách và thu hồi chỉ chủ phòng.
                if (mine && usable)
                  CheckedPopupMenuItem<_Action>(
                    key: Key('meetingGuests-${meeting.id}'),
                    value: _Action.guests,
                    checked: meeting.allowGuests,
                    child: Text('meeting.guest.allow'.tr()),
                  ),
                if (showGuestLink) ...[
                  _item(_Action.guestShare, LucideIcons.userPlus, 'meeting.guest.share'.tr(), slot: MobileIconSlots.callMeetingGuestInvite),
                  _item(_Action.guestCopy, LucideIcons.copy, 'meeting.guest.copy'.tr(), slot: MobileIconSlots.callMeetingGuestCopy),
                ],
                if (mine) _item(_Action.revoke, LucideIcons.unlink, 'meeting.delete'.tr(), color: _danger, slot: MobileIconSlots.callMeetingRevoke),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// "Xem chi tiết": giờ bắt đầu, hai link (link khách chỉ chủ phòng), đủ người tham gia kèm chức danh · phòng ban, nút Vào họp.
  Future<void> _openDetails(MeetingInfo meeting) async {
    final mine = meeting.isMine(_me);
    final at = meeting.scheduledAt;
    await showAppModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) => ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.85),
        child: Column(
          key: const Key('meetingDetails'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    meeting.title,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.slate900),
                  ),
                  const SizedBox(height: 2),
                  Text(_roleText(meeting), style: const TextStyle(fontSize: 12.5, color: AppColors.slate500)),
                ],
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(16, 4, 4, 8),
                children: [
                  _info('meeting.list.start'.tr(), [
                    Text(
                      at == null ? 'meeting.create.scheduled_none'.tr() : formatMeetingTime(at),
                      style: const TextStyle(color: AppColors.slate700, fontSize: 13.5),
                    ),
                  ]),
                  _linkLine('meeting.list.my_link'.tr(), meeting.link, key: const Key('meetingDetailsLink'), copyKey: const Key('meetingDetailsCopy')),
                  if (mine && meeting.guestUrl.isNotEmpty)
                    _linkLine(
                      'meeting.list.guest_link'.tr(),
                      meeting.guestUrl,
                      key: const Key('meetingDetailsGuest'),
                      copyKey: const Key('meetingDetailsCopyGuest'),
                    ),
                  _info('${'meeting.list.participants'.tr()} (${meeting.participants.length})', [
                    if (meeting.participants.isEmpty) Text('meeting.setup.no_members'.tr(), style: const TextStyle(color: AppColors.slate500, fontSize: 13)),
                    for (final p in meeting.participants)
                      Padding(
                        key: Key('meetingPerson-${meeting.id}-${p.userId}'),
                        padding: const EdgeInsets.only(top: 4, right: 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              p.name,
                              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: AppColors.slate800),
                            ),
                            if (p.detail.isNotEmpty) Text(p.detail, style: const TextStyle(fontSize: 12, color: AppColors.slate500)),
                          ],
                        ),
                      ),
                  ]),
                ],
              ),
            ),
            const Divider(height: 1),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      key: const Key('meetingDetailsClose'),
                      style: TextButton.styleFrom(minimumSize: const Size(64, 44)),
                      onPressed: () => Navigator.pop(ctx),
                      child: Text('meeting.share.close'.tr()),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.icon(
                      style: _primaryStyle,
                      onPressed: () {
                        Navigator.pop(ctx);
                        unawaited(_openMeeting(meeting));
                      },
                      icon: BrandSlotIcon.lucide(MobileIconSlots.callMeetingJoin, LucideIcons.video, size: 18),
                      label: Text('meeting.join'.tr()),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _shareToChat(MeetingInfo meeting) async {
    await showMeetingChatShareSheet(
      context,
      meeting: meeting,
      mine: meeting.isMine(_me),
      gateway: widget.chatGateway ?? ChatServiceMeetingGateway(),
      directory: _directory,
      me: _myUserId,
    );
  }

  PopupMenuItem<_Action> _item(_Action value, IconData icon, String text, {Color? color, String? slot}) => PopupMenuItem<_Action>(
    value: value,
    height: 42,
    child: Row(
      children: [
        BrandSlotIcon.lucide(slot, icon, size: 19, color: color ?? AppColors.slate600),
        const SizedBox(width: 10),
        Flexible(
          child: Text(text, style: TextStyle(color: color ?? AppColors.slate800, fontSize: 14)),
        ),
      ],
    ),
  );

  Future<void> _onAction(MeetingInfo meeting, _Action action) async {
    switch (action) {
      case _Action.details:
        await _openDetails(meeting);
      case _Action.join:
        await _openMeeting(meeting);
      case _Action.copy:
        await copyMeetingLink(context, meeting.link);
      case _Action.share:
        await _shareToChat(meeting);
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
