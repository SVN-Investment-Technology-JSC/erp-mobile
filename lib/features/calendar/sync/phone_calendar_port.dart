import 'dart:io' show Platform;

import 'package:device_calendar_plus/device_calendar_plus.dart';

import 'calendar_sync_mapping.dart';

/// Quyền Lịch của máy, gom về ba trạng thái app cần.
/// - [granted]: đọc + ghi đầy đủ (cần để sửa/xoá đúng sự kiện app đã tạo).
/// - [notDetermined]: chưa hỏi (Android: từ chối một lần cũng về đây).
/// - [denied]: từ chối / bị hạn chế / iOS chỉ cho "Chỉ thêm sự kiện" (không sửa/xoá được) → mở Cài đặt.
enum PhoneCalendarAccess { granted, notDetermined, denied }

/// Một lịch trên máy (tài khoản Google, iCloud, lịch trên máy...).
class PhoneCalendar {
  final String id;
  final String name;
  final String? accountName;
  final bool isPrimary;
  final bool readOnly;
  final bool hidden;

  const PhoneCalendar({
    required this.id,
    required this.name,
    this.accountName,
    this.isPrimary = false,
    this.readOnly = false,
    this.hidden = false,
  });

  bool get writable => !readOnly;

  /// Tên hiển thị gọn: tên lịch, kèm tài khoản khi khác tên.
  String get label {
    final acc = (accountName ?? '').trim();
    if (acc.isEmpty || acc == name) return name;
    return '$name · $acc';
  }
}

/// Lớp mỏng trên plugin lịch của máy (để test bằng bản giả).
abstract class PhoneCalendarPort {
  Future<PhoneCalendarAccess> access();

  /// Hiện hộp xin quyền của hệ điều hành (nếu còn được hỏi).
  Future<PhoneCalendarAccess> requestAccess();

  Future<void> openSettings();

  Future<List<PhoneCalendar>> calendars();

  Future<String> create(String calendarId, PhoneEventDraft draft);

  /// Ghi đè nội dung sự kiện [deviceId]. Trả `false` nếu sự kiện không còn trên máy (người dùng đã xoá tay).
  Future<bool> update(String deviceId, PhoneEventDraft draft);

  /// Xoá sự kiện [deviceId]; không còn trên máy thì coi như đã xoá.
  Future<void> delete(String deviceId);
}

/// Chọn lịch ghi: lịch đã chọn nếu còn ghi được; không thì lịch mặc định của máy (ghi được, không ẩn, `isPrimary`); không máy nào đánh dấu
/// mặc định (nhiều máy Android để trống `IS_PRIMARY`) thì lịch CHÍNH của tài khoản (tên lịch = tên tài khoản, vd. email Google — lịch
/// người dùng thấy trong app Lịch), rồi mới tới lịch ghi được đầu tiên. Trước đây rơi vào lịch đầu danh sách (thường là lịch "trên máy" mà app
/// Google Calendar không hiện) nên người dùng tưởng đồng bộ không chạy.
PhoneCalendar? pickTargetCalendar(List<PhoneCalendar> all, String? preferredId) {
  final writable = all.where((c) => c.writable).toList();
  if (writable.isEmpty) return null;
  if (preferredId != null && preferredId.isNotEmpty) {
    for (final c in writable) {
      if (c.id == preferredId) return c;
    }
  }
  final visible = writable.where((c) => !c.hidden).toList();
  for (final c in visible) {
    if (c.isPrimary) return c;
  }
  for (final c in visible) {
    final acc = (c.accountName ?? '').trim().toLowerCase();
    if (acc.contains('@') && c.name.trim().toLowerCase() == acc) return c;
  }
  for (final c in visible) {
    if ((c.accountName ?? '').contains('@')) return c;
  }
  if (visible.isNotEmpty) return visible.first;
  return writable.first;
}

/// Android không có ô URL cho sự kiện (plugin ghi vào `CUSTOM_APP_URI`, chỉ có tác dụng kèm `CUSTOM_APP_PACKAGE`, vài máy từ chối): đưa liên
/// kết xuống dòng cuối phần ghi chú (app Lịch tự bấm được), bỏ ô URL. iPhone giữ URL như cũ.
PhoneEventDraft platformDraft(PhoneEventDraft d, {required bool android}) {
  final url = (d.url ?? '').trim();
  if (!android || url.isEmpty) return d;
  final desc = (d.description ?? '').trim();
  return PhoneEventDraft(
    key: d.key,
    title: d.title,
    start: d.start,
    end: d.end,
    allDay: d.allDay,
    description: desc.isEmpty ? url : '$desc\n$url',
    location: d.location,
  );
}

/// Bản chạy thật: `device_calendar_plus` (Android Calendar Provider, iOS EventKit).
class DevicePhoneCalendarPort implements PhoneCalendarPort {
  DeviceCalendar get _plugin => DeviceCalendar.instance;

  static bool get _android {
    try {
      return Platform.isAndroid;
    } catch (_) {
      return false;
    }
  }

  static PhoneCalendarAccess _map(CalendarPermissionStatus s) => switch (s) {
        CalendarPermissionStatus.granted => PhoneCalendarAccess.granted,
        CalendarPermissionStatus.notDetermined => PhoneCalendarAccess.notDetermined,
        _ => PhoneCalendarAccess.denied,
      };

  @override
  Future<PhoneCalendarAccess> access() async => _map(await _plugin.hasPermissions());

  @override
  Future<PhoneCalendarAccess> requestAccess() async =>
      _map(await _plugin.requestPermissions(level: CalendarAccessLevel.full));

  @override
  Future<void> openSettings() => _plugin.openAppSettings();

  @override
  Future<List<PhoneCalendar>> calendars() async {
    final list = await _plugin.listCalendars();
    return [
      for (final c in list)
        PhoneCalendar(
          id: c.id,
          name: c.name,
          accountName: c.accountName,
          isPrimary: c.isPrimary,
          readOnly: c.readOnly,
          hidden: c.hidden,
        ),
    ];
  }

  @override
  Future<String> create(String calendarId, PhoneEventDraft d) async {
    final draft = platformDraft(d, android: _android);
    Future<String> go(String? url) => _plugin.createEvent(
          calendarId: calendarId,
          title: draft.title,
          startDate: draft.start,
          endDate: draft.end,
          isAllDay: draft.allDay,
          description: draft.description,
          location: draft.location,
          url: url,
        );
    if (draft.url == null) return go(null);
    try {
      return await go(draft.url);
    } on DeviceCalendarException catch (e) {
      // Lịch / máy không nhận URL: ghi lại không có URL (liên kết đã ở phần ghi chú trên Android).
      if (e.errorCode == DeviceCalendarError.permissionDenied) rethrow;
      return go(null);
    }
  }

  @override
  Future<bool> update(String deviceId, PhoneEventDraft d) async {
    final draft = platformDraft(d, android: _android);
    Patch<String> patch(String? v) => (v == null || v.isEmpty) ? const Patch.clear() : Patch.set(v);
    try {
      await _plugin.updateEvent(
        eventId: deviceId,
        title: draft.title,
        startDate: draft.start,
        endDate: draft.end,
        isAllDay: draft.allDay,
        description: patch(draft.description),
        location: patch(draft.location),
        url: patch(draft.url),
      );
      return true;
    } on DeviceCalendarException catch (e) {
      if (e.errorCode == DeviceCalendarError.notFound) return false;
      rethrow;
    }
  }

  @override
  Future<void> delete(String deviceId) async {
    try {
      await _plugin.deleteEvent(eventId: deviceId);
    } on DeviceCalendarException catch (e) {
      if (e.errorCode == DeviceCalendarError.notFound) return;
      rethrow;
    }
  }
}
