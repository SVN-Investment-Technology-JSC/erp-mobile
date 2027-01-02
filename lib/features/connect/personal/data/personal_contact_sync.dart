import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_contacts/flutter_contacts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/utils/vn_phone.dart';
import '../../data/api/connect_http.dart';
import '../domain/personal_models.dart';
import 'personal_api.dart';

/// ĐỒNG BỘ DANH BẠ MÁY như Zalo (docs/connect-chat-nhu-zalo.md, 01/01/2027): xin quyền đọc danh bạ → đọc mọi số → chuẩn hoá số Việt Nam →
/// gửi từng lô ≤ [kPersonalContactMatchBatch] số tới `personal/contacts/match` (khách: thẻ cá nhân; nhân viên: `partner/ca-nhan/...`) → những người
/// ĐANG dùng ERP Connect hiện trong Danh bạ. Máy chủ không lưu danh bạ; máy chỉ lưu kết quả khớp, đồng bộ lại khi mở Danh bạ (tối đa 6 giờ một lần)
/// và khi kéo làm mới. Máy chủ giới hạn 30 lần / giờ: app tự giữ dưới [kPersonalContactMatchCallsPerHour].

/// Số tối đa một lần gửi (máy chủ `CONNECT_PERSONAL_CONTACT_MATCH_MAX`).
const int kPersonalContactMatchBatch = 2000;

/// Số lần gọi tối đa mỗi giờ app tự giới hạn (máy chủ cho 30).
const int kPersonalContactMatchCallsPerHour = 25;

/// Một người trong danh bạ máy đang dùng ERP Connect.
class PersonalContactMatch {
  const PersonalContactMatch({required this.phone, required this.displayName, this.avatarUrl, this.connected = false, this.bookName, bool? friend})
    : friend = friend ?? connected;

  /// `0xxxxxxxxx`.
  final String phone;

  /// Tên máy chủ trả (tên người đó đặt).
  final String displayName;
  final String? avatarUrl;

  /// Đã kết nối (đã có trong danh sách người quen).
  final bool connected;

  /// Là bạn bè (máy chủ mới trả `friend`; máy chủ cũ: như [connected]). Có trong danh sách khớp mà chưa bạn → "Kết bạn" (bấm dòng để nhắn).
  final bool friend;

  /// Tên trong danh bạ máy (chỉ hiện phụ khi khác [displayName]).
  final String? bookName;

  static PersonalContactMatch? tryParse(Object? raw, {Map<String, String> book = const {}}) {
    final j = asMap(raw);
    final phone = localVnPhone(str(j['phone']));
    if (phone == null) return null;
    return PersonalContactMatch(
      phone: phone,
      displayName: str(j['displayName']) ?? phone,
      avatarUrl: str(j['avatarUrl']),
      connected: j['connected'] == true,
      friend: j['friend'] is bool ? j['friend'] as bool : null,
      bookName: str(j['bookName']) ?? book[phone],
    );
  }

  Map<String, Object?> toJson() => {'phone': phone, 'displayName': displayName, 'avatarUrl': avatarUrl, 'connected': connected, 'friend': friend, 'bookName': bookName};
}

/// Quyền đọc danh bạ máy.
enum PersonalBookAccess { granted, denied, permanentlyDenied }

/// Cửa thay được khi test: quyền + đọc danh bạ máy (`flutter_contacts`, như ô "Chọn từ danh bạ").
class PersonalContactBook {
  PersonalContactBook._();

  static Future<PersonalBookAccess> Function() status = _status;
  static Future<PersonalBookAccess> Function() request = _request;
  static Future<void> Function() openSettings = _openSettings;

  /// Mọi (tên, số) trong danh bạ máy (số thô, chưa chuẩn hoá).
  static Future<List<({String name, String phone})>> Function() read = _read;

  static PersonalBookAccess _map(PermissionStatus s) => switch (s) {
        PermissionStatus.granted || PermissionStatus.limited => PersonalBookAccess.granted,
        PermissionStatus.permanentlyDenied || PermissionStatus.restricted => PersonalBookAccess.permanentlyDenied,
        _ => PersonalBookAccess.denied,
      };

  static Future<PersonalBookAccess> _status() async {
    try {
      return _map(await FlutterContacts.permissions.check(PermissionType.read));
    } catch (_) {
      return PersonalBookAccess.denied;
    }
  }

  static Future<PersonalBookAccess> _request() async {
    try {
      return _map(await FlutterContacts.permissions.request(PermissionType.read));
    } catch (_) {
      return PersonalBookAccess.denied;
    }
  }

  static Future<void> _openSettings() async {
    try {
      await FlutterContacts.permissions.openSettings();
    } catch (_) {}
  }

  static Future<List<({String name, String phone})>> _read() async {
    final all = await FlutterContacts.getAll(properties: {ContactProperty.phone});
    return [
      for (final c in all)
        for (final p in c.phones)
          if (p.number.trim().isNotEmpty) (name: (c.displayName ?? '').trim(), phone: p.number.trim()),
    ];
  }

  @visibleForTesting
  static void reset() {
    status = _status;
    request = _request;
    openSettings = _openSettings;
    read = _read;
  }
}

/// Danh bạ máy đã chuẩn hoá: số `0xxxxxxxxx` → tên trong danh bạ (bỏ số nước ngoài / số bàn, bỏ trùng).
Map<String, String> normalizePhoneBook(Iterable<({String name, String phone})> entries) {
  final out = <String, String>{};
  for (final e in entries) {
    final phone = localVnPhone(e.phone);
    if (phone == null) continue;
    out.putIfAbsent(phone, () => e.name);
  }
  return out;
}

/// Trạng thái đồng bộ danh bạ máy của MỘT chủ (tài khoản cá nhân của khách, hoặc nhân viên qua cầu nối).
class PersonalContactSync extends ChangeNotifier {
  PersonalContactSync({
    required this.api,
    required this.owner,
    this.ensure,
    this.maxAge = const Duration(hours: 6),
    this.keepBook = false,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  /// Giữ cả danh bạ máy trong bộ nhớ ([book]) cho mục "Danh bạ máy" (mời người chưa dùng). Chỉ trong bộ nhớ, không lưu xuống máy.
  final bool keepBook;

  final PersonalApi Function() api;

  /// Khoá chủ (kết quả khớp không lẫn giữa các tài khoản trên cùng máy); null = chưa biết (chưa có phiên).
  final String? Function() owner;
  final Future<bool> Function()? ensure;
  final Duration maxAge;
  final DateTime Function() _clock;

  static const String _cachePrefix = 'personal_contact_match.v1.';
  static const String _callsKey = 'personal_contact_match.calls.v1';

  PersonalBookAccess? _access;
  PersonalBookAccess? get access => _access;
  List<PersonalContactMatch> _matches = const [];
  List<PersonalContactMatch> get matches => _matches;
  DateTime? _syncedAt;
  DateTime? get syncedAt => _syncedAt;
  bool _syncing = false;
  bool get syncing => _syncing;
  String? _error;
  String? get error => _error;
  bool _disposed = false;
  Future<void>? _running;
  Map<String, String> _book = const {};

  /// Danh bạ máy đã chuẩn hoá (số `0xxxxxxxxx` → tên), khi [keepBook] và đã có quyền.
  Map<String, String> get book => _book;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  /// Mở Danh bạ: đọc kết quả đã lưu + quyền; có quyền mà đã cũ (≥ [maxAge]) thì đồng bộ lại.
  Future<void> load() async {
    final key = owner();
    if (key != null) await _readCache(key);
    _access = await PersonalContactBook.status();
    _notify();
    if (_access == PersonalBookAccess.granted) {
      final at = _syncedAt;
      if (at == null || _clock().difference(at) >= maxAge) {
        await sync();
      } else if (keepBook) {
        await _readBook();
      }
    }
  }

  Future<void> _readBook() async {
    try {
      _book = normalizePhoneBook(await PersonalContactBook.read());
    } catch (_) {}
    _notify();
  }

  /// "Cho phép truy cập danh bạ": xin quyền (hoặc mở Cài đặt nếu đã từ chối hẳn) rồi đồng bộ.
  Future<void> allow() async {
    if (_access == PersonalBookAccess.permanentlyDenied) {
      await PersonalContactBook.openSettings();
      _access = await PersonalContactBook.status();
    } else {
      _access = await PersonalContactBook.request();
    }
    _notify();
    if (_access == PersonalBookAccess.granted) await sync(force: true);
  }

  /// Đồng bộ ngay (kéo làm mới: [force]). Một lượt một lúc.
  Future<void> sync({bool force = false}) => _running ??= _sync(force).whenComplete(() => _running = null);

  Future<void> _sync(bool force) async {
    if (_access != PersonalBookAccess.granted) return;
    final at = _syncedAt;
    if (!force && at != null && _clock().difference(at) < maxAge) return;
    _syncing = true;
    _error = null;
    _notify();
    try {
      if (ensure != null && !await ensure!()) return;
      final key = owner();
      final book = normalizePhoneBook(await PersonalContactBook.read());
      if (keepBook) _book = book;
      final phones = book.keys.toList();
      final out = <String, PersonalContactMatch>{};
      for (var i = 0; i < phones.length; i += kPersonalContactMatchBatch) {
        if (!await _takeCall()) {
          _error = 'Thử lại sau ít phút';
          break;
        }
        final batch = phones.sublist(i, i + kPersonalContactMatchBatch > phones.length ? phones.length : i + kPersonalContactMatchBatch);
        for (final m in await api().matchContacts(batch, book: book)) {
          out[m.phone] = m;
        }
      }
      if (_error != null && out.isEmpty) return;
      _matches = out.values.toList()..sort((a, b) => a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase()));
      _syncedAt = _clock();
      if (key != null) await _writeCache(key);
    } on ConnectApiException catch (e) {
      _error = e.status == 429 ? 'Thử lại sau ít phút' : (e.network ? 'Không có mạng' : (e.message ?? 'Chưa đồng bộ được danh bạ'));
    } catch (_) {
      _error = 'Chưa đồng bộ được danh bạ';
    } finally {
      _syncing = false;
      _notify();
    }
  }

  /// Giữ dưới giới hạn máy chủ: ghi lại mốc các lần gọi trong giờ vừa qua.
  Future<bool> _takeCall() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final now = _clock().millisecondsSinceEpoch;
      final recent = [for (final v in prefs.getStringList(_callsKey) ?? const <String>[]) ?int.tryParse(v)].where((t) => now - t < 3600 * 1000).toList();
      if (recent.length >= kPersonalContactMatchCallsPerHour) return false;
      recent.add(now);
      await prefs.setStringList(_callsKey, [for (final t in recent) '$t']);
      return true;
    } catch (_) {
      return true;
    }
  }

  Future<void> _readCache(String key) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('$_cachePrefix$key');
      if (raw == null) return;
      final j = asMap(jsonDecode(raw));
      _syncedAt = DateTime.tryParse(str(j['at']) ?? '');
      _matches = [for (final m in asList(j['matches'])) ?PersonalContactMatch.tryParse(m)];
    } catch (_) {}
  }

  Future<void> _writeCache(String key) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('$_cachePrefix$key', jsonEncode({'at': _syncedAt?.toIso8601String(), 'matches': [for (final m in _matches) m.toJson()]}));
    } catch (_) {}
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// Người quen (đã kết nối) + người trong danh bạ máy đang dùng ERP Connect, không trùng: người quen trước (theo số nếu biết), người khớp
/// đã kết nối thì bỏ (đã có trong danh sách người quen).
List<PersonalContactMatch> personalNewMatches(List<PersonalFriend> friends, List<PersonalContactMatch> matches) {
  final known = {for (final f in friends) if ((f.phone ?? '').isNotEmpty) localVnPhone(f.phone) ?? f.phone!};
  return [
    for (final m in matches)
      if (!m.connected && !known.contains(m.phone)) m,
  ];
}
