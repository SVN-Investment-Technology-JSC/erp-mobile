import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../shared/widgets/app_bottom_sheet.dart';
import '../../domain/meeting_people.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Bảng chọn người tham gia họp HÀNG LOẠT: theo cây phòng ban (tích phòng = mọi người trong phòng và phòng con, mở/thu nhánh), theo chức
/// danh (tích chức danh = mọi người giữ chức danh), tìm không dấu, "Chọn tất cả" kết quả đang thấy, "Bỏ chọn tất cả", đếm số đã chọn.
/// Dữ liệu là cây phòng ban của Lịch biểu ([MeetingPeopleDirectory]). Trả tập id đã chọn, `null` nếu đóng không bấm Xong.
Future<Set<String>?> showMeetingPeopleSheet(
  BuildContext context, {
  required MeetingPeopleDirectory directory,
  required Set<String> initial,
  required String me,
}) {
  return showAppModalBottomSheet<Set<String>>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
    builder: (_) => MeetingPeopleSheet(directory: directory, initial: initial, me: me),
  );
}

class MeetingPeopleSheet extends StatefulWidget {
  const MeetingPeopleSheet({super.key, required this.directory, required this.initial, required this.me});

  final MeetingPeopleDirectory directory;
  final Set<String> initial;
  final String me;

  @override
  State<MeetingPeopleSheet> createState() => _MeetingPeopleSheetState();
}

class _MeetingPeopleSheetState extends State<MeetingPeopleSheet> {
  final _search = TextEditingController();
  late final Set<String> _selected = {...widget.initial};
  final Set<String> _open = {};
  bool _byPosition = false;

  MeetingPeopleDirectory get _dir => widget.directory;
  String get _query => foldMeetingSearch(_search.text.trim());

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool _isMe(String id) => id.toLowerCase() == widget.me.trim().toLowerCase();

  /// Người đang thấy: có tìm thì người khớp, không thì cả danh bạ.
  List<String> get _visible => [
    for (final id in _dir.people.keys)
      if (_dir.matches(id, _query)) id,
  ];

  void _toggleAll(Iterable<String> ids, bool add) => setState(() => add ? _selected.addAll(ids) : _selected.removeAll(ids));

  /// Ô tích ba trạng thái: đủ / một phần / chưa.
  bool? _state(Set<String> ids) {
    if (ids.isEmpty) return false;
    final n = ids.where(_selected.contains).length;
    if (n == ids.length) return true;
    return n == 0 ? false : null;
  }

  @override
  Widget build(BuildContext context) {
    final query = _query;
    final visible = _visible;
    // Bàn phím ảo mở (gõ tìm): `showAppModalBottomSheet` đã nâng bảng lên trên bàn phím nên chỗ còn lại là giới hạn của khung cha;
    // bảng không cao quá chỗ đó, thanh Huỷ/Xong luôn thấy, chỉ danh sách giữa cuộn.
    return LayoutBuilder(
      builder: (context, box) {
        final height = math.min(MediaQuery.of(context).size.height * 0.85, box.maxHeight.isFinite ? box.maxHeight : double.infinity);
        // Đủ cao: ô tìm + tab + Chọn/Bỏ chọn tất cả đứng yên phía trên, chỉ danh sách cuộn. Thấp (bàn phím mở trên máy 320–360px): phần đầu
        // cuộn cùng danh sách để còn chỗ, thanh Huỷ/Xong vẫn cố định ở đáy.
        final pinHeader = height >= 440;
        final header = <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
            child: TextField(
              key: const Key('meetingPeopleSearch'),
              controller: _search,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                isDense: true,
                prefixIcon: const Icon(LucideIcons.search, size: 18),
                hintText: 'meeting.people.search'.tr(),
                border: const OutlineInputBorder(),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Wrap(
              spacing: 6,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ChoiceChip(
                  key: const Key('meetingPeopleTabUnits'),
                  label: Text('meeting.people.by_unit'.tr()),
                  selected: !_byPosition,
                  onSelected: (_) => setState(() => _byPosition = false),
                ),
                ChoiceChip(
                  key: const Key('meetingPeopleTabPositions'),
                  label: Text('meeting.people.by_position'.tr()),
                  selected: _byPosition,
                  onSelected: (_) => setState(() => _byPosition = true),
                ),
                TextButton(
                  key: const Key('meetingPeopleSelectAll'),
                  onPressed: visible.isEmpty ? null : () => _toggleAll(visible, true),
                  child: Text('meeting.people.select_all'.tr(args: {'n': visible.length})),
                ),
                TextButton(
                  key: const Key('meetingPeopleClear'),
                  onPressed: _selected.isEmpty ? null : () => setState(_selected.clear),
                  child: Text('meeting.people.clear_all'.tr()),
                ),
              ],
            ),
          ),
        ];
        final rows = <Widget>[const Divider(height: 1), if (query.isNotEmpty) ..._flatRows(visible) else ...(_byPosition ? _positionRows() : _unitRows())];
        return SizedBox(
          height: height,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (pinHeader) ...header,
              // Mỗi tab một danh sách riêng (key khác nhau): đổi tab thì về đầu danh sách; gõ tìm KHÔNG đổi danh sách nên ô tìm giữ tiêu điểm.
              Expanded(
                child: ListView(
                  key: ValueKey(_byPosition ? 'meetingPeopleListPositions' : 'meetingPeopleListUnits'),
                  padding: const EdgeInsets.only(bottom: 8),
                  children: [if (!pinHeader) ...header, ...rows],
                ),
              ),
              const Divider(height: 1),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          // Số đã chọn và số sẽ mời thật (bỏ chính mình, bỏ trùng) — khớp danh sách gửi máy chủ.
                          'meeting.setup.participants_count'.tr(args: {'n': _selected.length, 'm': meetingInvitees(_dir, _selected, widget.me).length}),
                          key: const Key('meetingPeopleCount'),
                          style: const TextStyle(fontWeight: FontWeight.w600, color: AppColors.slate700),
                        ),
                      ),
                      TextButton(
                        key: const Key('meetingPeopleCancel'),
                        style: TextButton.styleFrom(minimumSize: const Size(56, 44)),
                        onPressed: () => Navigator.pop(context),
                        child: Text('meeting.people.cancel'.tr()),
                      ),
                      const SizedBox(width: 6),
                      FilledButton(
                        style: FilledButton.styleFrom(minimumSize: const Size(72, 44)),
                        key: const Key('meetingPeopleDone'),
                        onPressed: () => Navigator.pop(context, {..._selected}),
                        child: Text('meeting.people.done'.tr()),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  List<Widget> _flatRows(List<String> ids) {
    if (ids.isEmpty) {
      return [
        Padding(
          padding: const EdgeInsets.all(24),
          child: Center(child: Text('workspace.calendar.people_empty'.tr())),
        ),
      ];
    }
    return [for (final id in ids) _personRow(id, keyPrefix: 'flat', indent: 0)];
  }

  Widget _personRow(String id, {required String keyPrefix, required double indent, bool showUnit = true}) {
    final person = _dir.people[id];
    final detail = showUnit ? _dir.detailOf(id) : (person?.positionName ?? '');
    final name = _isMe(id) ? '${_dir.nameOf(id)} ${'meeting.people.me'.tr()}' : _dir.nameOf(id);
    return InkWell(
      key: Key('meetingPersonRow-$keyPrefix-$id'),
      onTap: () => _toggleAll([id], !_selected.contains(id)),
      child: Padding(
        padding: EdgeInsets.fromLTRB(8 + indent, 2, 12, 2),
        child: Row(
          children: [
            Checkbox(value: _selected.contains(id), onChanged: (v) => _toggleAll([id], v == true)),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: const TextStyle(fontSize: 14, color: AppColors.slate800)),
                  if (detail.isNotEmpty) Text(detail, style: const TextStyle(fontSize: 12, color: AppColors.slate500)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Một dòng nhóm (phòng ban / chức danh): nút mở-thu, ô tích ba trạng thái, tên, số người.
  Widget _groupRow({required String key, required String name, required Set<String> ids, required double indent, required bool expandable}) {
    final open = _open.contains(key);
    final state = _state(ids);
    return Padding(
      padding: EdgeInsets.only(left: indent),
      child: Row(
        children: [
          SizedBox(
            width: 44,
            child: expandable
                ? IconButton(
                    key: Key('meetingGroupToggle-$key'),
                    icon: Icon(open ? LucideIcons.chevronDown : LucideIcons.chevronRight),
                    onPressed: () => setState(() => open ? _open.remove(key) : _open.add(key)),
                  )
                : null,
          ),
          Checkbox(key: Key('meetingGroupCheck-$key'), tristate: true, value: state, onChanged: ids.isEmpty ? null : (_) => _toggleAll(ids, state != true)),
          Expanded(
            child: GestureDetector(
              onTap: expandable ? () => setState(() => open ? _open.remove(key) : _open.add(key)) : null,
              child: Text(
                '$name (${ids.length})',
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.slate800),
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _unitRows() {
    final rows = <Widget>[];
    void add(String unitId, int depth) {
      final unit = _dir.units[unitId];
      if (unit == null) return;
      final key = 'u:$unitId';
      // Cây nhiều tầng: thụt lề tối đa 5 tầng để tên vẫn còn chỗ ở màn hẹp.
      final indent = (depth > 5 ? 5 : depth) * 14.0;
      rows.add(
        _groupRow(
          key: key,
          name: unit.name,
          ids: _dir.membersOfUnit(unitId),
          indent: indent,
          expandable: unit.childIds.isNotEmpty || unit.directIds.isNotEmpty,
        ),
      );
      if (!_open.contains(key)) return;
      for (final c in unit.childIds) {
        add(c, depth + 1);
      }
      for (final id in unit.directIds) {
        rows.add(_personRow(id, keyPrefix: unitId, indent: indent + 28, showUnit: false));
      }
    }

    for (final root in _dir.rootUnitIds) {
      add(root, 0);
    }
    final loose = _dir.unassignedIds.toSet();
    if (loose.isNotEmpty) {
      const key = 'u:_none';
      rows.add(_groupRow(key: key, name: 'meeting.people.unassigned'.tr(), ids: loose, indent: 0, expandable: true));
      if (_open.contains(key)) {
        for (final id in _dir.unassignedIds) {
          rows.add(_personRow(id, keyPrefix: '_none', indent: 28));
        }
      }
    }
    return rows;
  }

  List<Widget> _positionRows() {
    final rows = <Widget>[];
    for (final position in _dir.positions) {
      final key = 'c:$position';
      final holders = _dir.holdersOf(position);
      rows.add(_groupRow(key: key, name: position, ids: holders, indent: 0, expandable: true));
      if (_open.contains(key)) {
        for (final id in _dir.people.keys.where(holders.contains)) {
          rows.add(_personRow(id, keyPrefix: key, indent: 28));
        }
      }
    }
    if (rows.isEmpty) {
      rows.add(
        Padding(
          padding: const EdgeInsets.all(24),
          child: Center(child: Text('meeting.people.no_positions'.tr())),
        ),
      );
    }
    return rows;
  }
}
