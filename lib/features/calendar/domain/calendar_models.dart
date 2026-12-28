import 'package:flutter/material.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

class CalendarScopePerson {
  final String userId;
  final String fullName;
  final String relation; // SELF | SUBORDINATE | OTHER
  final String? departmentName;
  final String? jobTitle;

  const CalendarScopePerson({
    required this.userId,
    required this.fullName,
    required this.relation,
    this.departmentName,
    this.jobTitle,
  });

  factory CalendarScopePerson.fromJson(Map<String, dynamic> json) {
    return CalendarScopePerson(
      userId: (json['userId'] ?? json['user_id'] ?? json['id'] ?? '').toString(),
      fullName: (json['fullName'] ?? json['full_name'] ?? json['name'] ?? '').toString(),
      relation: (json['relation'] ?? 'OTHER').toString().toUpperCase(),
      departmentName: (json['departmentName'] ?? json['department_name'] ?? json['unitName'])?.toString(),
      jobTitle: (json['jobTitle'] ?? json['job_title'] ?? json['positionName'])?.toString(),
    );
  }
}

class CalendarScope {
  final String selfUserId;
  final bool canViewAll;
  final bool canManage;
  final bool canBookRooms;
  final bool canDispatch;

  /// Đăng ký xe được (`core.calendar.fleet.request`, đã gồm trong cấu hình Lịch biểu). Máy chủ cũ không trả: false.
  final bool canRequestFleet;

  /// Duyệt đăng ký xe được: tên trong "Người duyệt đăng ký xe" của Lịch biểu (hoặc quản trị tenant; chưa cấu hình thì dự phòng quyền cũ). Máy chủ tính sẵn.
  final bool canApproveFleet;

  /// Luồng đăng ký xe đang bật (và cơ sở dữ liệu có bảng đăng ký).
  final bool fleetRequestsEnabled;

  /// Cơ sở dữ liệu đã có bảng đăng ký xe: tắt luồng mà còn đăng ký chờ thì người duyệt vẫn xử lý được.
  final bool fleetRequestsAvailable;
  final List<CalendarScopePerson> people;

  const CalendarScope({
    required this.selfUserId,
    required this.canViewAll,
    required this.canManage,
    required this.canBookRooms,
    this.canDispatch = false,
    this.canRequestFleet = false,
    this.canApproveFleet = false,
    this.fleetRequestsEnabled = false,
    this.fleetRequestsAvailable = false,
    required this.people,
  });

  factory CalendarScope.fromJson(Map<String, dynamic> json) {
    final rawPeople = (json['people'] as List?) ?? const [];
    return CalendarScope(
      selfUserId: (json['selfUserId'] ?? json['self_user_id'] ?? '').toString(),
      canViewAll: json['canViewAll'] == true || json['can_view_all'] == true,
      canManage: json['canManage'] == true || json['can_manage'] == true,
      canBookRooms: json['canBookRooms'] == true || json['can_book_rooms'] == true,
      canDispatch: json['canDispatch'] == true || json['can_dispatch'] == true,
      canRequestFleet: json['canRequestFleet'] == true,
      canApproveFleet: json['canApproveFleet'] == true,
      fleetRequestsEnabled: json['fleetRequestsEnabled'] == true,
      fleetRequestsAvailable: json['fleetRequestsAvailable'] == true,
      people: rawPeople
          .whereType<Map>()
          .map((e) => CalendarScopePerson.fromJson(Map<String, dynamic>.from(e)))
          .where((p) => p.userId.isNotEmpty)
          .toList(),
    );
  }
}

class CalendarPeopleTreePerson {
  final String userId;
  final String fullName;
  final String? jobTitle;
  final String? unitId;

  const CalendarPeopleTreePerson({
    required this.userId,
    required this.fullName,
    this.jobTitle,
    this.unitId,
  });

  factory CalendarPeopleTreePerson.fromJson(Map<String, dynamic> json) {
    return CalendarPeopleTreePerson(
      userId: (json['userId'] ?? json['user_id'] ?? json['id'] ?? '').toString(),
      fullName: (json['fullName'] ?? json['full_name'] ?? json['name'] ?? '').toString(),
      // Máy chủ (contract `CalendarPeopleTree`) gửi chức danh là `positionName`.
      jobTitle: (json['jobTitle'] ?? json['job_title'] ?? json['positionName'])?.toString(),
      unitId: (json['unitId'] ?? json['unit_id'] ?? json['departmentId'])?.toString(),
    );
  }
}

class CalendarPeopleTreeUnit {
  final String id;
  final String name;
  final List<CalendarPeopleTreePerson> people;
  final List<CalendarPeopleTreeUnit> children;

  const CalendarPeopleTreeUnit({
    required this.id,
    required this.name,
    required this.people,
    required this.children,
  });

  factory CalendarPeopleTreeUnit.fromJson(Map<String, dynamic> json) {
    final rawPeople = (json['people'] ?? json['users'] ?? json['members']) as List? ?? const [];
    final rawChildren = (json['children'] ?? json['units']) as List? ?? const [];
    return CalendarPeopleTreeUnit(
      id: (json['id'] ?? json['unitId'] ?? '').toString(),
      name: (json['name'] ?? json['unitName'] ?? '').toString(),
      people: rawPeople
          .whereType<Map>()
          .map((e) => CalendarPeopleTreePerson.fromJson(Map<String, dynamic>.from(e)))
          .where((p) => p.userId.isNotEmpty)
          .toList(),
      children: rawChildren
          .whereType<Map>()
          .map((e) => CalendarPeopleTreeUnit.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
    );
  }

  /// Thu thập toàn bộ userId trong đơn vị và tất cả đơn vị con.
  Set<String> collectAllUserIds() {
    final ids = <String>{for (final p in people) p.userId};
    for (final child in children) {
      ids.addAll(child.collectAllUserIds());
    }
    return ids;
  }
}

class CalendarPeopleTree {
  final List<CalendarPeopleTreeUnit> units;
  final List<CalendarPeopleTreePerson> unassigned;

  const CalendarPeopleTree({required this.units, required this.unassigned});

  factory CalendarPeopleTree.fromJson(Map<String, dynamic> json) {
    final rawUnits = (json['units'] ?? json['tree'] ?? json['nodes']) as List? ?? const [];
    final rawPeople = (json['people'] ?? json['unassigned'] ?? json['otherPeople']) as List? ?? const [];

    // Contract `CalendarPeopleTree`: flat `units[{id, name, parentId, sortOrder}]` + flat `people[{userId, name, positionName, unitId}]`.
    final flatPeople = rawPeople
        .whereType<Map>()
        .map((e) => CalendarPeopleTreePerson.fromJson(Map<String, dynamic>.from(e)))
        .where((p) => p.userId.isNotEmpty)
        .toList();

    final unitMaps = rawUnits.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    final hasFlatParentIds = unitMaps.any((u) => u.containsKey('parentId') || u.containsKey('parent_id'));

    if (!hasFlatParentIds) {
      return CalendarPeopleTree(
        units: unitMaps.map(CalendarPeopleTreeUnit.fromJson).toList(),
        unassigned: flatPeople,
      );
    }

    final peopleByUnit = <String, List<CalendarPeopleTreePerson>>{};
    final unassigned = <CalendarPeopleTreePerson>[];
    for (final p in flatPeople) {
      if (p.unitId != null && p.unitId!.isNotEmpty) {
        peopleByUnit.putIfAbsent(p.unitId!, () => []).add(p);
      } else {
        unassigned.add(p);
      }
    }

    final byParent = <String?, List<Map<String, dynamic>>>{};
    final allUnitIds = <String>{};
    for (final u in unitMaps) {
      final uid = (u['id'] ?? '').toString();
      if (uid.isEmpty) continue;
      allUnitIds.add(uid);
    }
    for (final u in unitMaps) {
      final uid = (u['id'] ?? '').toString();
      if (uid.isEmpty) continue;
      final pid = (u['parentId'] ?? u['parent_id'])?.toString();
      final effectiveParent = (pid != null && pid.isNotEmpty && allUnitIds.contains(pid)) ? pid : null;
      byParent.putIfAbsent(effectiveParent, () => []).add(u);
    }

    CalendarPeopleTreeUnit buildNode(Map<String, dynamic> u) {
      final uid = (u['id'] ?? '').toString();
      final childMaps = byParent[uid] ?? const [];
      return CalendarPeopleTreeUnit(
        id: uid,
        name: (u['name'] ?? '').toString(),
        people: peopleByUnit[uid] ?? const [],
        children: childMaps.map(buildNode).toList(),
      );
    }

    final rootUnits = (byParent[null] ?? const []).map(buildNode).toList();
    return CalendarPeopleTree(units: rootUnits, unassigned: unassigned);
  }
}

class CalendarItem {
  final String id;
  final String? eventId;
  final String source; // EVENT | LEAVE | TRIP | BIRTHDAY | HOLIDAY
  final String title;
  final String? ownerUserId;
  final String? ownerName;
  final DateTime startAt;
  final DateTime endAt;
  final bool allDay;
  final bool masked;
  final Color color;
  final String? link;
  final String? roomName;
  final String? occurrenceStart;
  final String? eventTypeName;

  /// Tên những người có mục này khi xem lịch nhiều người (cùng một lịch họp đã gộp lại thành một dòng như web).
  final List<String> subjects;

  const CalendarItem({
    required this.id,
    this.eventId,
    required this.source,
    required this.title,
    this.ownerUserId,
    this.ownerName,
    required this.startAt,
    required this.endAt,
    required this.allDay,
    required this.masked,
    required this.color,
    this.link,
    this.roomName,
    this.occurrenceStart,
    this.eventTypeName,
    this.subjects = const [],
  });

  CalendarItem _withSubjects(List<String> names) => CalendarItem(
        id: id,
        eventId: eventId,
        source: source,
        title: title,
        ownerUserId: ownerUserId,
        ownerName: ownerName,
        startAt: startAt,
        endAt: endAt,
        allDay: allDay,
        masked: masked,
        color: color,
        link: link,
        roomName: roomName,
        occurrenceStart: occurrenceStart,
        eventTypeName: eventTypeName,
        subjects: names,
      );

  /// Khoá nhận diện một mục khi xem nhiều người: cùng lịch (và cùng lần lặp) là một mục, giống `identityOf` của web.
  String get mergeKey {
    final ref = eventId?.trim() ?? '';
    if (ref.isNotEmpty) return '$source:$ref:${occurrenceStart ?? ''}';
    return '$source:$title:${startAt.toIso8601String()}:${endAt.toIso8601String()}:${ownerUserId ?? ''}';
  }

  /// Gộp các mục trùng (một lịch họp xuất hiện ở lịch của từng người tham gia) thành một, ghi tên các người.
  static List<CalendarItem> mergeForDisplay(Iterable<CalendarItem> items) {
    final order = <String>[];
    final firstByKey = <String, CalendarItem>{};
    final namesByKey = <String, List<String>>{};
    for (final item in items) {
      final key = item.mergeKey;
      final name = item.ownerName?.trim() ?? '';
      if (!firstByKey.containsKey(key)) {
        order.add(key);
        firstByKey[key] = item;
        namesByKey[key] = [if (name.isNotEmpty) name];
      } else if (name.isNotEmpty && !namesByKey[key]!.contains(name)) {
        namesByKey[key]!.add(name);
      }
    }
    return [for (final key in order) firstByKey[key]!._withSubjects(List.unmodifiable(namesByKey[key]!))];
  }

  /// "Tên" hoặc "Tên +N" khi nhiều người cùng có mục này.
  String get subjectLabel {
    final names = subjects.isNotEmpty ? subjects : [if ((ownerName ?? '').trim().isNotEmpty) ownerName!.trim()];
    if (names.isEmpty) return '';
    return names.length > 1 ? '${names.first} +${names.length - 1}' : names.first;
  }

  /// Khi đọc lịch cả ngày, giờ kết thúc đúng 00:00 hiểu là mốc loại trừ (ngày cuối là hôm trước).
  DateTime get effectiveEndLocal {
    final localEnd = endAt.toLocal();
    if (allDay && localEnd.hour == 0 && localEnd.minute == 0 && localEnd.second == 0) {
      final adjusted = localEnd.subtract(const Duration(minutes: 1));
      if (!adjusted.isBefore(startAt.toLocal())) return adjusted;
    }
    return localEnd;
  }

  bool occursOnDate(DateTime day) {
    final dayStart = DateTime(day.year, day.month, day.day);
    final dayEnd = DateTime(day.year, day.month, day.day, 23, 59, 59);
    final s = startAt.toLocal();
    final e = effectiveEndLocal;
    return !e.isBefore(dayStart) && !s.isAfter(dayEnd);
  }

  /// Lịch họp (EVENT) giữ tiêu đề làm dòng chính như web; tên người xuống dòng phụ (`subjectLabel`).
  String displayTitle({required bool showOwnerPrefix}) {
    if (masked) return 'Bận';
    if (showOwnerPrefix && source != 'BIRTHDAY' && source != 'EVENT') {
      final label = subjectLabel;
      if (label.isNotEmpty && !title.startsWith('${ownerName?.trim() ?? label}:')) return '$label: $title';
    }
    return title;
  }

  static DateTime _parseCalendarDateTime(dynamic raw, {DateTime? fallback}) {
    final str = raw?.toString().trim() ?? '';
    if (str.isEmpty) return fallback ?? DateTime.now();
    // Nếu server trả YYYY-MM-DD (không có giờ), parse thành local midnight để tránh lệch múi giờ.
    if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(str)) {
      final parts = str.split('-');
      return DateTime(int.parse(parts[0]), int.parse(parts[1]), int.parse(parts[2]));
    }
    final parsed = DateTime.tryParse(str);
    if (parsed == null) return fallback ?? DateTime.now();
    return parsed.isUtc ? parsed.toLocal() : parsed;
  }

  factory CalendarItem.fromJson(Map<String, dynamic> json) {
    final source = (json['source'] ?? json['itemSource'] ?? 'EVENT').toString().toUpperCase();
    final startRaw = json['startAt'] ??
        json['start_at'] ??
        json['startsAt'] ??
        json['starts_at'] ??
        json['start'] ??
        json['fromAt'] ??
        json['from_at'] ??
        json['startDate'] ??
        json['start_date'] ??
        json['date'];
    final endRaw = json['endAt'] ??
        json['end_at'] ??
        json['endsAt'] ??
        json['ends_at'] ??
        json['end'] ??
        json['toAt'] ??
        json['to_at'] ??
        json['endDate'] ??
        json['end_date'] ??
        startRaw;
    final start = _parseCalendarDateTime(startRaw);
    final end = _parseCalendarDateTime(endRaw, fallback: start);
    return CalendarItem(
      id: (json['key'] ?? json['id'] ?? json['refId'] ?? json['eventId'] ?? '').toString(),
      eventId: (json['refId'] ?? json['ref_id'] ?? json['eventId'] ?? json['event_id'])?.toString(),
      source: source,
      title: (json['title'] ?? json['summary'] ?? json['name'] ?? json['label'] ?? '').toString(),
      ownerUserId: (json['subjectUserId'] ?? json['subject_user_id'] ?? json['ownerUserId'] ?? json['owner_user_id'] ?? json['userId'])?.toString(),
      ownerName: (json['subjectName'] ?? json['subject_name'] ?? json['ownerName'] ?? json['owner_name'] ?? json['userName'] ?? json['employeeName'])?.toString(),
      startAt: start,
      endAt: end,
      allDay: json['allDay'] == true || json['all_day'] == true,
      masked: json['masked'] == true,
      color: parseCalendarColor(json['color']?.toString(), source: source),
      link: (json['link'] ?? json['deepLink'] ?? json['webLink'])?.toString(),
      roomName: (json['roomName'] ?? json['room_name'])?.toString(),
      occurrenceStart: (json['occurrenceStart'] ?? json['occurrence_start'])?.toString(),
      eventTypeName: (json['typeName'] ?? json['type_name'] ?? json['eventTypeName'] ?? json['event_type_name'])?.toString(),
    );
  }
}

class CalendarRecurrence {
  final String frequency; // NONE | DAILY | WEEKLY | MONTHLY | YEARLY
  final int interval;
  final List<int> byWeekday; // 0=CN..6=T7
  final String? until;
  final int? count;

  const CalendarRecurrence({
    this.frequency = 'NONE',
    this.interval = 1,
    this.byWeekday = const [],
    this.until,
    this.count,
  });

  bool get isRecurring => frequency != 'NONE' && frequency.isNotEmpty;

  factory CalendarRecurrence.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const CalendarRecurrence();
    final rawDays = (json['byWeekday'] ?? json['by_weekday']) as List? ?? const [];
    return CalendarRecurrence(
      frequency: (json['frequency'] ?? 'NONE').toString().toUpperCase(),
      interval: (json['interval'] as num?)?.toInt() ?? 1,
      byWeekday: rawDays.map((e) => (e as num?)?.toInt()).whereType<int>().toList(),
      until: json['until']?.toString(),
      count: (json['count'] as num?)?.toInt(),
    );
  }

  Map<String, dynamic> toJson() => {
        'frequency': frequency,
        if (isRecurring) 'interval': interval,
        if (isRecurring && byWeekday.isNotEmpty) 'byWeekday': byWeekday,
        if (isRecurring && until != null && until!.isNotEmpty) 'until': until,
        if (isRecurring && count != null && count! > 0) 'count': count,
      };

  /// "Lặp hằng tuần vào T2, tối đa 2 năm" như web.
  String get detailVietnamese {
    if (!isRecurring) return summaryVietnamese;
    const names = ['CN', 'T2', 'T3', 'T4', 'T5', 'T6', 'T7'];
    final days = frequency == 'WEEKLY' ? (byWeekday.where((d) => d >= 0 && d <= 6).toSet().toList()..sort((a, b) => (a == 0 ? 7 : a) - (b == 0 ? 7 : b))) : const <int>[];
    final parts = <String>[
      days.isEmpty ? summaryVietnamese : '$summaryVietnamese vào ${days.map((d) => names[d]).join(', ')}',
    ];
    final untilDate = DateTime.tryParse(until ?? '');
    if (count != null && count! > 0) {
      parts.add('$count lần');
    } else if (untilDate != null) {
      final d = untilDate.toLocal();
      parts.add('đến ${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}');
    } else {
      parts.add('tối đa 2 năm');
    }
    return parts.join(', ');
  }

  String get summaryVietnamese {
    switch (frequency) {
      case 'DAILY':
        return interval > 1 ? 'Lặp mỗi $interval ngày' : 'Lặp hằng ngày';
      case 'WEEKLY':
        return interval > 1 ? 'Lặp mỗi $interval tuần' : 'Lặp hằng tuần';
      case 'MONTHLY':
        return interval > 1 ? 'Lặp mỗi $interval tháng' : 'Lặp hằng tháng';
      case 'YEARLY':
        return interval > 1 ? 'Lặp mỗi $interval năm' : 'Lặp hằng năm';
      default:
        return 'Không lặp';
    }
  }
}

class CalendarParticipant {
  final String userId;
  final String fullName;
  final String role; // HOST | SUPPORT | ATTENDEE
  final String response; // PENDING | ACCEPTED | DECLINED | TENTATIVE

  const CalendarParticipant({
    required this.userId,
    required this.fullName,
    required this.role,
    required this.response,
  });

  factory CalendarParticipant.fromJson(Map<String, dynamic> json) {
    return CalendarParticipant(
      userId: (json['userId'] ?? json['user_id'] ?? json['id'] ?? '').toString(),
      fullName: (json['fullName'] ?? json['full_name'] ?? json['name'] ?? '').toString(),
      role: (json['role'] ?? 'ATTENDEE').toString().toUpperCase(),
      response: (json['response'] ?? 'PENDING').toString().toUpperCase(),
    );
  }
}

class CalendarEvent {
  final String id;
  final String title;
  final String? description;
  final String? location;
  final DateTime startAt;
  final DateTime endAt;
  final bool allDay;
  final String? eventTypeId;
  final String? eventTypeName;
  final Color color;
  final String? roomId;
  final String? roomName;
  final bool isPrivate;
  final bool isAnonymous;
  final String? createdByUserId;
  final String? createdByName;
  final CalendarRecurrence recurrence;
  final List<CalendarParticipant> participants;
  final List<String> hostUserIds;
  final List<String> supportUserIds;
  final List<String> attendeeUserIds;
  final String? myResponse;
  final bool canEdit;
  final bool canDelete;
  final int? reminderMinutes;

  /// Toàn bộ mốc nhắc (phút) — giữ nguyên khi sửa trên app để không làm mất cấu hình đặt trên web.
  final List<int> reminderMinutesList;

  /// OFFLINE | ONLINE. Họp trực tuyến có `onlineUrl`.
  final String mode;
  final String? onlineUrl;
  final List<String> toolIds;
  final int? expectedAttendees;

  bool get isOnline => mode == 'ONLINE';

  /// Phản hồi của một người theo danh sách tham dự (API không trả `myResponse`).
  String? responseOf(String? userId) {
    final id = userId?.trim().toLowerCase() ?? '';
    if (id.isEmpty) return myResponse;
    for (final p in participants) {
      if (p.userId.toLowerCase() == id) return p.response;
    }
    return myResponse;
  }

  const CalendarEvent({
    required this.id,
    required this.title,
    this.description,
    this.location,
    required this.startAt,
    required this.endAt,
    required this.allDay,
    this.eventTypeId,
    this.eventTypeName,
    required this.color,
    this.roomId,
    this.roomName,
    required this.isPrivate,
    required this.isAnonymous,
    this.createdByUserId,
    this.createdByName,
    required this.recurrence,
    required this.participants,
    required this.hostUserIds,
    required this.supportUserIds,
    required this.attendeeUserIds,
    this.myResponse,
    required this.canEdit,
    required this.canDelete,
    this.reminderMinutes,
    this.reminderMinutesList = const [],
    this.mode = 'OFFLINE',
    this.onlineUrl,
    this.toolIds = const [],
    this.expectedAttendees,
  });

  factory CalendarEvent.fromJson(Map<String, dynamic> json) {
    final start = DateTime.tryParse((json['startAt'] ?? json['start_at'] ?? '').toString()) ?? DateTime.now();
    final end = DateTime.tryParse((json['endAt'] ?? json['end_at'] ?? '').toString()) ?? start;
    final rawParticipants = (json['participants'] ?? json['attendees']) as List? ?? const [];
    final participants = rawParticipants
        .whereType<Map>()
        .map((e) => CalendarParticipant.fromJson(Map<String, dynamic>.from(e)))
        .where((p) => p.userId.isNotEmpty)
        .toList();

    List<String> parseIdList(dynamic raw, String roleFallback) {
      if (raw is List) {
        return raw.map((e) => e.toString()).where((s) => s.isNotEmpty).toList();
      }
      return participants.where((p) => p.role == roleFallback).map((p) => p.userId).toList();
    }

    final rawReminder = json['reminderMinutes'] ?? json['reminder_minutes'];
    int? firstReminder;
    var reminders = <int>[];
    if (rawReminder is num) {
      firstReminder = rawReminder.toInt();
      reminders = [firstReminder];
    } else if (rawReminder is List && rawReminder.isNotEmpty) {
      reminders = rawReminder.whereType<num>().map((e) => e.toInt()).toList();
      if (reminders.isNotEmpty) firstReminder = reminders.first;
    }
    final rawUrl = (json['onlineUrl'] ?? json['online_url'])?.toString().trim();
    final rawTools = (json['toolIds'] ?? json['tool_ids']) as List? ?? const [];

    return CalendarEvent(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      description: json['description']?.toString(),
      location: json['location']?.toString(),
      startAt: start,
      endAt: end,
      allDay: json['allDay'] == true || json['all_day'] == true,
      eventTypeId: (json['typeId'] ?? json['type_id'] ?? json['eventTypeId'] ?? json['event_type_id'])?.toString(),
      eventTypeName: (json['typeName'] ?? json['type_name'] ?? json['eventTypeName'] ?? json['event_type_name'])?.toString(),
      color: parseCalendarColor(json['color']?.toString(), source: 'EVENT'),
      roomId: (json['roomId'] ?? json['room_id'])?.toString(),
      roomName: (json['roomName'] ?? json['room_name'])?.toString(),
      isPrivate: json['isPrivate'] == true || json['is_private'] == true,
      isAnonymous: json['isAnonymous'] == true || json['is_anonymous'] == true,
      createdByUserId: (json['createdBy'] ?? json['createdByUserId'] ?? json['created_by_user_id'])?.toString(),
      createdByName: (json['createdByName'] ?? json['created_by_name'])?.toString(),
      recurrence: CalendarRecurrence.fromJson(
        json['recurrence'] is Map ? Map<String, dynamic>.from(json['recurrence'] as Map) : null,
      ),
      participants: participants,
      hostUserIds: parseIdList(json['hostUserIds'] ?? json['host_user_ids'], 'HOST'),
      supportUserIds: parseIdList(json['supportUserIds'] ?? json['support_user_ids'], 'SUPPORT'),
      attendeeUserIds: parseIdList(json['attendeeUserIds'] ?? json['attendee_user_ids'], 'ATTENDEE'),
      myResponse: (json['myResponse'] ?? json['my_response'])?.toString().toUpperCase(),
      canEdit: json['canEdit'] == true || json['can_edit'] == true,
      canDelete: json['canDelete'] == true || json['can_delete'] == true || json['canEdit'] == true,
      reminderMinutes: firstReminder,
      reminderMinutesList: reminders,
      mode: (json['mode'] ?? (rawUrl != null && rawUrl.isNotEmpty ? 'ONLINE' : 'OFFLINE')).toString().toUpperCase(),
      onlineUrl: rawUrl == null || rawUrl.isEmpty ? null : rawUrl,
      toolIds: rawTools.map((e) => e.toString()).where((s) => s.isNotEmpty).toList(),
      expectedAttendees: (json['expectedAttendees'] ?? json['expected_attendees']) is num ? ((json['expectedAttendees'] ?? json['expected_attendees']) as num).toInt() : null,
    );
  }
}

class CalendarEventType {
  final String id;
  final String name;
  final Color color;

  const CalendarEventType({required this.id, required this.name, required this.color});

  factory CalendarEventType.fromJson(Map<String, dynamic> json) {
    return CalendarEventType(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      color: parseCalendarColor(json['color']?.toString(), source: 'EVENT'),
    );
  }
}

class CalendarRoom {
  final String id;
  final String name;
  final int? capacity;
  final String? location;
  final List<String> tools;
  final Color color;
  final bool active;

  const CalendarRoom({
    required this.id,
    required this.name,
    this.capacity,
    this.location,
    this.tools = const [],
    this.color = WebPalette.info600X0ea5e9,
    this.active = true,
  });

  factory CalendarRoom.fromJson(Map<String, dynamic> json) {
    final rawTools = json['tools'] ?? json['equipment'] ?? json['equipments'] ?? json['amenities'];
    final tools = <String>[];
    if (rawTools is List) {
      for (final t in rawTools) {
        if (t is String && t.trim().isNotEmpty) {
          tools.add(t.trim());
        } else if (t is Map) {
          final n = (t['name'] ?? t['label'] ?? t['title'] ?? '').toString().trim();
          if (n.isNotEmpty) tools.add(n);
        }
      }
    } else if (rawTools is String && rawTools.trim().isNotEmpty) {
      tools.addAll(rawTools.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty));
    }
    return CalendarRoom(
      id: (json['id'] ?? json['roomId'] ?? json['room_id'] ?? '').toString(),
      name: (json['name'] ?? json['roomName'] ?? json['room_name'] ?? json['title'] ?? '').toString(),
      capacity: (json['capacity'] as num?)?.toInt(),
      location: (json['location'] ?? json['floor'] ?? json['address'])?.toString(),
      tools: tools,
      color: parseCalendarColor(json['color']?.toString(), source: 'EVENT'),
      active: json['active'] != false &&
          json['isActive'] != false &&
          json['is_active'] != false &&
          json['enabled'] != false,
    );
  }
}

String _hhmm(Object? raw, String fallback) {
  final text = (raw ?? '').toString().trim();
  return RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch(text) ? text : fallback;
}

class CalendarSettings {
  final List<CalendarEventType> eventTypes;
  final List<CalendarRoom> rooms;
  final int defaultReminderMinutes;
  final bool everyoneCanBookRooms;

  /// Giờ làm việc của Lịch biểu (HH:mm): mặc định giờ đi, về khi đăng ký xe "cả ngày".
  final String dayStart;
  final String dayEnd;

  const CalendarSettings({
    required this.eventTypes,
    required this.rooms,
    this.defaultReminderMinutes = 15,
    this.everyoneCanBookRooms = false,
    this.dayStart = '07:30',
    this.dayEnd = '17:00',
  });

  factory CalendarSettings.fromJson(Map<String, dynamic> json) {
    final nested = json['settings'] is Map ? Map<String, dynamic>.from(json['settings'] as Map) : const <String, dynamic>{};
    final rawTypes = (json['eventTypes'] ??
            json['event_types'] ??
            json['types'] ??
            nested['eventTypes'] ??
            nested['event_types']) as List? ??
        const [];
    final rawRooms = (json['rooms'] ??
            json['meetingRooms'] ??
            json['meeting_rooms'] ??
            nested['rooms'] ??
            nested['meetingRooms']) as List? ??
        const [];
    final rawDefaultReminder = json['defaultReminderMinutes'] ?? json['default_reminder_minutes'] ?? nested['defaultReminderMinutes'];
    int defaultReminder = 15;
    if (rawDefaultReminder is num) {
      defaultReminder = rawDefaultReminder.toInt();
    } else if (rawDefaultReminder is List && rawDefaultReminder.isNotEmpty && rawDefaultReminder.first is num) {
      defaultReminder = (rawDefaultReminder.first as num).toInt();
    }

    return CalendarSettings(
      eventTypes: rawTypes
          .whereType<Map>()
          .map((e) => CalendarEventType.fromJson(Map<String, dynamic>.from(e)))
          .where((t) => t.id.isNotEmpty)
          .toList(),
      rooms: rawRooms
          .whereType<Map>()
          .map((e) => CalendarRoom.fromJson(Map<String, dynamic>.from(e)))
          .where((r) => (r.id.isNotEmpty || r.name.isNotEmpty) && r.active)
          .toList(),
      defaultReminderMinutes: defaultReminder,
      everyoneCanBookRooms: json['everyoneCanBookRooms'] == true ||
          json['everyone_can_book_rooms'] == true ||
          nested['everyoneCanBookRooms'] == true,
      dayStart: _hhmm(json['dayStart'] ?? nested['dayStart'], '07:30'),
      dayEnd: _hhmm(json['dayEnd'] ?? nested['dayEnd'], '17:00'),
    );
  }
}

class CalendarRoomBooking {
  final String id;
  final String? eventId;
  final String roomId;
  final String roomName;
  final String title;
  final DateTime startAt;
  final DateTime endAt;
  final String? hostName;
  final bool masked;

  const CalendarRoomBooking({
    required this.id,
    this.eventId,
    required this.roomId,
    required this.roomName,
    required this.title,
    required this.startAt,
    required this.endAt,
    this.hostName,
    this.masked = false,
  });

  factory CalendarRoomBooking.fromJson(Map<String, dynamic> json) {
    final start = DateTime.tryParse((json['startAt'] ?? json['start_at'] ?? '').toString()) ?? DateTime.now();
    final end = DateTime.tryParse((json['endAt'] ?? json['end_at'] ?? '').toString()) ?? start;
    return CalendarRoomBooking(
      id: (json['id'] ?? json['eventId'] ?? json['event_id'] ?? '').toString(),
      eventId: (json['eventId'] ?? json['event_id'])?.toString(),
      roomId: (json['roomId'] ?? json['room_id'] ?? '').toString(),
      roomName: (json['roomName'] ?? json['room_name'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      startAt: start,
      endAt: end,
      hostName: (json['organizerName'] ?? json['organizer_name'] ?? json['hostName'] ?? json['host_name'] ?? json['ownerName'])?.toString(),
      masked: json['masked'] == true,
    );
  }
}

class CalendarAttendeeGroup {
  final String id;
  final String name;
  final List<String> userIds;

  const CalendarAttendeeGroup({
    required this.id,
    required this.name,
    required this.userIds,
  });

  factory CalendarAttendeeGroup.fromJson(Map<String, dynamic> json) {
    final rawIds = (json['userIds'] ?? json['user_ids'] ?? json['memberUserIds']) as List? ?? const [];
    return CalendarAttendeeGroup(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      userIds: rawIds.map((e) => e.toString()).where((s) => s.isNotEmpty).toList(),
    );
  }
}

class RoomConflictException implements Exception {
  final String message;
  final List<Map<String, dynamic>> conflicts;

  const RoomConflictException(this.message, {this.conflicts = const []});

  @override
  String toString() => message;
}

Color parseCalendarColor(String? hex, {String source = 'EVENT'}) {
  if (hex != null && hex.trim().isNotEmpty) {
    final clean = hex.trim().replaceFirst('#', '');
    if (clean.length == 6) {
      final parsed = int.tryParse('FF$clean', radix: 16);
      if (parsed != null) return Color(parsed);
    } else if (clean.length == 8) {
      final parsed = int.tryParse(clean, radix: 16);
      if (parsed != null) return Color(parsed);
    }
  }
  switch (source) {
    case 'LEAVE':
      return WebPalette.warning500;
    case 'TRIP':
      return WebPalette.info800X0d9488;
    case 'BIRTHDAY':
      return const Color(0xFFEC4899);
    case 'HOLIDAY':
      return WebPalette.danger400Xef4444;
    case 'DISPATCH':
      return WebPalette.info600X0ea5e9;
    default:
      return WebPalette.info500;
  }
}

String calendarSourceLabel(String source) {
  switch (source.toUpperCase()) {
    case 'EVENT':
      return 'Sự kiện';
    case 'LEAVE':
      return 'Nghỉ phép';
    case 'TRIP':
      return 'Công tác';
    case 'BIRTHDAY':
      return 'Sinh nhật';
    case 'HOLIDAY':
      return 'Ngày lễ';
    case 'DISPATCH':
      return 'Điều xe';
    default:
      return source;
  }
}

/// Xe trong danh mục điều xe của Lịch biểu (`GET /api/platform/v1/calendar/fleet`).
class CalendarFleetVehicle {
  final String id;
  final String plateNo;
  final String name;
  final int? seats;
  final String? color;
  final bool active;
  final int sortOrder;
  final String? note;

  const CalendarFleetVehicle({
    required this.id,
    required this.plateNo,
    required this.name,
    this.seats,
    this.color,
    this.active = true,
    this.sortOrder = 0,
    this.note,
  });

  String get displayLabel => plateNo.isNotEmpty ? '$name ($plateNo)' : name;

  factory CalendarFleetVehicle.fromJson(Map<String, dynamic> json) => CalendarFleetVehicle(
        id: (json['id'] ?? '').toString(),
        plateNo: (json['plateNo'] ?? json['plate_no'] ?? '').toString(),
        name: (json['name'] ?? '').toString(),
        seats: (json['seats'] as num?)?.toInt(),
        color: json['color']?.toString(),
        active: json['active'] != false,
        sortOrder: (json['sortOrder'] ?? json['sort_order'] as num?)?.toInt() ?? 0,
        note: json['note']?.toString(),
      );
}

/// Tài xế trong danh mục điều xe của Lịch biểu.
class CalendarFleetDriver {
  final String id;
  final String? userId;
  final String name;
  final String? phone;
  final String? licenseNo;
  final bool active;
  final String? note;

  const CalendarFleetDriver({
    required this.id,
    this.userId,
    required this.name,
    this.phone,
    this.licenseNo,
    this.active = true,
    this.note,
  });

  factory CalendarFleetDriver.fromJson(Map<String, dynamic> json) => CalendarFleetDriver(
        id: (json['id'] ?? '').toString(),
        userId: (json['userId'] ?? json['user_id'])?.toString(),
        name: (json['name'] ?? json['fullName'] ?? json['full_name'] ?? '').toString(),
        phone: json['phone']?.toString(),
        licenseNo: (json['licenseNo'] ?? json['license_no'])?.toString(),
        active: json['active'] != false,
        note: json['note']?.toString(),
      );
}

/// Một lịch điều xe (`GET /api/platform/v1/calendar/fleet/dispatches`).
class CalendarFleetDispatch {
  final String id;
  final String vehicleId;
  final String vehicleName;
  final String vehiclePlateNo;
  final String? driverId;
  final String? driverName;
  final DateTime startAt;
  final DateTime endAt;
  final String destination;
  final String purpose;
  final String passengers;
  final String? requesterUserId;
  final String? requesterName;
  final String note;
  final String status; // ACTIVE | CANCELLED

  /// Màu của xe (#rrggbb) để tô chấm/thanh trên lưới tháng.
  final String? vehicleColor;

  /// Dự án của chuyến: "MÃ · Tên" (hoặc chỉ mã/tên khi thiếu một phần).
  final List<String> projects;

  /// Dự án nguyên gốc `{id, code, name}`: gửi lại nguyên vẹn khi sửa chuyến (máy chủ thay toàn bộ, thiếu thì dự án bị gỡ khỏi chuyến).
  final List<Map<String, String>> projectItems;

  const CalendarFleetDispatch({
    required this.id,
    required this.vehicleId,
    this.vehicleName = '',
    this.vehiclePlateNo = '',
    this.driverId,
    this.driverName,
    required this.startAt,
    required this.endAt,
    this.destination = '',
    this.purpose = '',
    this.passengers = '',
    this.requesterUserId,
    this.requesterName,
    this.note = '',
    this.status = 'ACTIVE',
    this.vehicleColor,
    this.projects = const [],
    this.projectItems = const [],
  });

  /// Số người đi (số), null khi không ghi.
  int? get passengersCount => int.tryParse(passengers.trim());

  bool get isCancelled => status.toUpperCase() == 'CANCELLED';

  factory CalendarFleetDispatch.fromJson(Map<String, dynamic> json) {
    final vehicle = json['vehicle'] is Map ? Map<String, dynamic>.from(json['vehicle'] as Map) : null;
    final driver = json['driver'] is Map ? Map<String, dynamic>.from(json['driver'] as Map) : null;
    final start = DateTime.tryParse((json['startAt'] ?? json['start_at'] ?? '').toString())?.toLocal() ?? DateTime.now();
    final end = DateTime.tryParse((json['endAt'] ?? json['end_at'] ?? '').toString())?.toLocal() ?? start;
    return CalendarFleetDispatch(
      id: (json['id'] ?? '').toString(),
      vehicleId: (json['vehicleId'] ?? json['vehicle_id'] ?? vehicle?['id'] ?? '').toString(),
      vehicleName: (json['vehicleName'] ?? json['vehicle_name'] ?? vehicle?['name'] ?? '').toString(),
      vehiclePlateNo: (json['vehiclePlateNo'] ?? json['plateNo'] ?? vehicle?['plateNo'] ?? '').toString(),
      driverId: (json['driverId'] ?? json['driver_id'] ?? driver?['id'])?.toString(),
      driverName: (json['driverName'] ?? json['driver_name'] ?? driver?['name'])?.toString(),
      startAt: start,
      endAt: end,
      destination: (json['destination'] ?? '').toString(),
      purpose: (json['purpose'] ?? '').toString(),
      passengers: (json['passengers'] ?? '').toString(),
      requesterUserId: (json['requesterUserId'] ?? json['requester_user_id'])?.toString(),
      requesterName: (json['requesterName'] ?? json['requester_name'])?.toString(),
      note: (json['note'] ?? '').toString(),
      status: (json['status'] ?? (json['cancelledAt'] != null ? 'CANCELLED' : 'ACTIVE')).toString().toUpperCase(),
      vehicleColor: (json['vehicleColor'] ?? json['vehicle_color'] ?? vehicle?['color'])?.toString(),
      projects: _parseDispatchProjects(json['projects']),
      projectItems: _parseDispatchProjectItems(json['projects']),
    );
  }

  static List<Map<String, String>> _parseDispatchProjectItems(Object? raw) {
    if (raw is! List) return const [];
    return [
      for (final entry in raw)
        if (entry is Map && (entry['id'] ?? '').toString().isNotEmpty)
          {'id': entry['id'].toString(), 'code': (entry['code'] ?? '').toString(), 'name': (entry['name'] ?? '').toString()},
    ];
  }

  static List<String> _parseDispatchProjects(Object? raw) {
    if (raw is! List) return const [];
    final out = <String>[];
    for (final entry in raw) {
      if (entry is! Map) continue;
      final code = (entry['code'] ?? '').toString().trim();
      final name = (entry['name'] ?? '').toString().trim();
      final label = [code, name].where((v) => v.isNotEmpty).join(' · ');
      if (label.isNotEmpty) out.add(label);
    }
    return out;
  }
}

/// Lỗi trùng giờ xe hoặc tài xế (HTTP 409, `code: FLEET_CONFLICT`).
class FleetConflictException implements Exception {
  final String message;
  final String resource; // 'vehicle' | 'driver'
  final List<Map<String, dynamic>> conflicts;

  const FleetConflictException(
    this.message, {
    this.resource = 'vehicle',
    this.conflicts = const [],
  });

  @override
  String toString() => message;
}
