/// Danh bạ chọn người tham gia họp (logic thuần, thử nghiệm được): cây phòng ban của Lịch biểu (`GET calendar/people-tree`),
/// mở rộng phòng ban (kèm phòng con) / chức danh thành từng người, và gom người đã chọn thành nhóm gọn cho form.
library;

import '../../calendar/domain/calendar_models.dart';
import 'meeting_logic.dart';

/// Bỏ dấu tiếng Việt + chữ thường để tìm kiếm.
String foldMeetingSearch(String text) => text
    .toLowerCase()
    .replaceAll(RegExp(r'[àáạảãâầấậẩẫăằắặẳẵ]'), 'a')
    .replaceAll(RegExp(r'[èéẹẻẽêềếệểễ]'), 'e')
    .replaceAll(RegExp(r'[ìíịỉĩ]'), 'i')
    .replaceAll(RegExp(r'[òóọỏõôồốộổỗơờớợởỡ]'), 'o')
    .replaceAll(RegExp(r'[ùúụủũưừứựửữ]'), 'u')
    .replaceAll(RegExp(r'[ỳýỵỷỹ]'), 'y')
    .replaceAll('đ', 'd');

class MeetingPerson {
  const MeetingPerson({required this.userId, required this.name, this.positionName, this.unitIds = const []});

  final String userId;
  final String name;
  final String? positionName;

  /// Các phòng ban trực tiếp (một người có thể thuộc nhiều phòng); phần tử đầu là phòng chính để hiển thị.
  final List<String> unitIds;
}

class MeetingUnit {
  const MeetingUnit({required this.id, required this.name, this.parentId, this.childIds = const [], this.directIds = const []});

  final String id;
  final String name;
  final String? parentId;
  final List<String> childIds;

  /// Người thuộc trực tiếp phòng này (không gồm phòng con).
  final List<String> directIds;
}

/// Danh bạ đã chuẩn hoá: người (gộp theo id), phòng ban theo cây, chức danh.
class MeetingPeopleDirectory {
  MeetingPeopleDirectory._(this.people, this.units, this.rootUnitIds, this.unassignedIds);

  /// Người theo tên (thứ tự chèn = thứ tự tên).
  final Map<String, MeetingPerson> people;
  final Map<String, MeetingUnit> units;
  final List<String> rootUnitIds;

  /// Người không thuộc phòng ban nào.
  final List<String> unassignedIds;

  final Map<String, Set<String>> _unitMembers = {};
  Map<String, Set<String>>? _holders;

  factory MeetingPeopleDirectory.fromTree(CalendarPeopleTree tree) {
    final names = <String, String>{};
    final positions = <String, String>{};
    final unitsOf = <String, List<String>>{};
    final units = <String, MeetingUnit>{};
    final roots = <String>[];

    void addPerson(CalendarPeopleTreePerson p, String? unitId) {
      final id = p.userId.trim();
      if (id.isEmpty) return;
      final name = p.fullName.trim();
      if (name.isNotEmpty || !names.containsKey(id)) names[id] = name.isEmpty ? id : name;
      final position = p.jobTitle?.trim() ?? '';
      if (position.isNotEmpty) positions.putIfAbsent(id, () => position);
      final list = unitsOf.putIfAbsent(id, () => []);
      if (unitId != null && !list.contains(unitId)) list.add(unitId);
    }

    void addUnit(CalendarPeopleTreeUnit u, String? parentId) {
      if (u.id.isEmpty || units.containsKey(u.id)) return;
      for (final p in u.people) {
        addPerson(p, u.id);
      }
      final direct = <String>[];
      for (final p in u.people) {
        if (p.userId.isNotEmpty && !direct.contains(p.userId)) direct.add(p.userId);
      }
      units[u.id] = MeetingUnit(
        id: u.id,
        name: u.name.trim().isEmpty ? u.id : u.name.trim(),
        parentId: parentId,
        childIds: [
          for (final c in u.children)
            if (c.id.isNotEmpty) c.id,
        ],
        directIds: direct,
      );
      if (parentId == null) roots.add(u.id);
      for (final c in u.children) {
        addUnit(c, u.id);
      }
    }

    for (final u in tree.units) {
      addUnit(u, null);
    }
    for (final p in tree.unassigned) {
      addPerson(p, null);
    }
    final ids = names.keys.toList()..sort((a, b) => names[a]!.toLowerCase().compareTo(names[b]!.toLowerCase()));
    final people = <String, MeetingPerson>{
      for (final id in ids) id: MeetingPerson(userId: id, name: names[id]!, positionName: positions[id], unitIds: unitsOf[id] ?? const []),
    };
    final unassigned = [
      for (final id in ids)
        if ((unitsOf[id] ?? const []).isEmpty) id,
    ];
    return MeetingPeopleDirectory._(people, units, roots, unassigned);
  }

  bool get isEmpty => people.isEmpty;

  String nameOf(String id) => people[id]?.name ?? id;

  /// Phòng chính (đầu tiên) của người.
  MeetingUnit? unitOf(String id) {
    final ids = people[id]?.unitIds ?? const [];
    return ids.isEmpty ? null : units[ids.first];
  }

  /// "Chức danh · Phòng ban" (bỏ phần trống).
  String detailOf(String id) => [people[id]?.positionName ?? '', unitOf(id)?.name ?? ''].where((e) => e.trim().isNotEmpty).join(' · ');

  /// Mọi người trong phòng [unitId] và tất cả phòng con.
  Set<String> membersOfUnit(String unitId) {
    final cached = _unitMembers[unitId];
    if (cached != null) return cached;
    final unit = units[unitId];
    final result = <String>{};
    if (unit != null) {
      _unitMembers[unitId] = result; // chặn vòng lặp nếu dữ liệu cây hỏng
      result.addAll(unit.directIds);
      for (final c in unit.childIds) {
        result.addAll(membersOfUnit(c));
      }
    }
    return result;
  }

  Map<String, Set<String>> get _positionHolders => _holders ??= () {
    final map = <String, Set<String>>{};
    for (final p in people.values) {
      final pos = p.positionName?.trim() ?? '';
      if (pos.isNotEmpty) map.putIfAbsent(pos, () => <String>{}).add(p.userId);
    }
    return map;
  }();

  /// Các chức danh, theo tên.
  List<String> get positions => _positionHolders.keys.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

  /// Mọi người giữ chức danh [position].
  Set<String> holdersOf(String position) => _positionHolders[position] ?? const {};

  /// Người khớp chuỗi tìm (tên, chức danh, tên phòng ban; không dấu).
  bool matches(String id, String foldedQuery) {
    if (foldedQuery.isEmpty) return true;
    final p = people[id];
    if (p == null) return false;
    final haystack = [p.name, p.positionName ?? '', for (final u in p.unitIds) units[u]?.name ?? ''].join(' ');
    return foldMeetingSearch(haystack).contains(foldedQuery);
  }
}

/// Danh sách mời thật sự: bỏ chính mình, giữ thứ tự tên, bỏ trùng.
List<String> meetingInvitees(MeetingPeopleDirectory? dir, Set<String> selected, String me) {
  final mine = me.trim().toLowerCase();
  final ids = selected.where((id) => id.trim().isNotEmpty && id.toLowerCase() != mine).toSet();
  if (dir == null) return ids.toList();
  final ordered = [
    for (final id in dir.people.keys)
      if (ids.contains(id)) id,
  ];
  return [...ordered, ...ids.where((id) => !dir.people.containsKey(id))];
}

/// Câu báo khi vượt số người tối đa; `null` nếu trong giới hạn.
String? meetingInviteeLimitError(int count) =>
    count > kMeetingParticipantsMax ? 'Mỗi cuộc họp mời tối đa $kMeetingParticipantsMax người; hãy bớt ${count - kMeetingParticipantsMax} người.' : null;

enum MeetingPeopleGroupKind { unit, position, unitPart, person }

/// Một chip trên form: phòng ban chọn đủ, chức danh chọn đủ, một phần phòng ban (≥ 2 người), hoặc một người.
class MeetingPeopleGroup {
  const MeetingPeopleGroup({required this.kind, required this.key, required this.name, required this.ids});

  final MeetingPeopleGroupKind kind;
  final String key;
  final String name;
  final List<String> ids;

  String get label => kind == MeetingPeopleGroupKind.person ? name : '$name · ${ids.length} người';
}

/// Gom người được mời (đã bỏ chính mình) thành chip:
/// 1. phòng ban có mọi thành viên (kể cả phòng con, không tính mình) được chọn và ≥ 2 người → chip phòng ban (lấy phòng cao nhất);
/// 2. chức danh có mọi người giữ được chọn, phần chưa nằm trong chip phòng ban ≥ 2 người → chip chức danh;
/// 3. còn lại gom theo phòng chính nếu ≥ 2 người, còn 1 người thì chip người.
List<MeetingPeopleGroup> groupMeetingInvitees(MeetingPeopleDirectory? dir, List<String> invitees, String me) {
  if (dir == null) {
    return [
      for (final id in invitees) MeetingPeopleGroup(kind: MeetingPeopleGroupKind.person, key: 'p:$id', name: id, ids: [id]),
    ];
  }
  final mine = me.trim().toLowerCase();
  final chosen = invitees.toSet();
  final remaining = {...chosen};
  final groups = <MeetingPeopleGroup>[];
  List<String> ordered(Iterable<String> ids) {
    final set = ids.toSet();
    return [
      for (final id in invitees)
        if (set.contains(id)) id,
    ];
  }

  Set<String> others(Set<String> ids) => ids.where((id) => id.toLowerCase() != mine).toSet();

  void visit(String unitId) {
    final unit = dir.units[unitId];
    if (unit == null) return;
    final members = others(dir.membersOfUnit(unitId));
    if (members.length >= 2 && members.every(chosen.contains) && members.every(remaining.contains)) {
      groups.add(MeetingPeopleGroup(kind: MeetingPeopleGroupKind.unit, key: 'u:$unitId', name: unit.name, ids: ordered(members)));
      remaining.removeAll(members);
      return;
    }
    for (final c in unit.childIds) {
      visit(c);
    }
  }

  for (final root in dir.rootUnitIds) {
    visit(root);
  }

  for (final position in dir.positions) {
    final holders = others(dir.holdersOf(position));
    if (holders.isEmpty || !holders.every(chosen.contains)) continue;
    final left = holders.where(remaining.contains).toSet();
    if (left.length < 2) continue;
    groups.add(MeetingPeopleGroup(kind: MeetingPeopleGroupKind.position, key: 'c:$position', name: position, ids: ordered(left)));
    remaining.removeAll(left);
  }

  final byUnit = <String, List<String>>{};
  final singles = <String>[];
  for (final id in ordered(remaining)) {
    final unit = dir.unitOf(id);
    if (unit == null) {
      singles.add(id);
    } else {
      byUnit.putIfAbsent(unit.id, () => []).add(id);
    }
  }
  final people = <MeetingPeopleGroup>[];
  for (final entry in byUnit.entries) {
    if (entry.value.length >= 2) {
      groups.add(MeetingPeopleGroup(kind: MeetingPeopleGroupKind.unitPart, key: 'up:${entry.key}', name: dir.units[entry.key]!.name, ids: entry.value));
    } else {
      singles.addAll(entry.value);
    }
  }
  for (final id in ordered(singles)) {
    people.add(MeetingPeopleGroup(kind: MeetingPeopleGroupKind.person, key: 'p:$id', name: dir.nameOf(id), ids: [id]));
  }
  return [...groups, ...people];
}
