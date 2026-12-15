import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../../../core/network/api_client_helper.dart';
import '../../auth/presentation/providers/auth_provider.dart';
import '../../notifications/data/models/notification_models.dart';
import '../../notifications/data/services/notification_service.dart';
import '../domain/mail_models.dart';

/// Lỗi máy chủ Mail: `message` là câu tiếng Việt của máy chủ, `code` để rẽ nhánh (MAIL_AUTH_FAILED, MAIL_NO_ACCOUNT...).
class MailApiException implements Exception {
  final String message;
  final String code;
  final int? status;

  const MailApiException(this.message, {this.code = 'MAIL_ERROR', this.status});

  @override
  String toString() => message;
}

/// Tệp đính kèm khi gửi (nội dung đã đọc vào bộ nhớ).
class MailUpload {
  final String filename;
  final Uint8List bytes;
  const MailUpload(this.filename, this.bytes);
}

/// Lời gọi của ứng dụng Mail, DÙNG CHUNG endpoint với web (`/api/platform/v1/mail`, xem docs/mail-tich-hop.md). Tách giao diện để test dùng API giả.
abstract class MailApi {
  Future<MailStatus> status();
  Future<MailAccount> connect({String? id, required String email, String? password, String? displayName});
  Future<void> saveProfile(String id, Map<String, Object?> patch);
  Future<void> disconnect(String id);
  Future<List<MailContactItem>> contacts(String q);
  Future<void> saveContact(Map<String, Object?> input);
  Future<void> deleteContact(String id);
  Future<List<MailSuggestion>> suggest(String q, {String? account});
  /// Công tắc tổng "Thông báo thư mới": dùng chung với cài đặt thông báo của ERP (phân hệ mail, lưu phía máy chủ theo người dùng).
  Future<bool> notificationsEnabled();
  Future<void> setNotificationsEnabled(bool enabled);
  /// Chế độ báo thư của một hộp thư: `all` hoặc `important`.
  Future<String> notifyMode(String account);
  Future<void> setNotifyMode(String account, String mode);
  Future<List<MailFolder>> folders(String account);
  Future<({int total, int unseen, int uidNext})> poll(String account, String folder);
  Future<MailListResult> list({required String account, required String folder, String filter = 'all', String q = '', String scope = 'all', String? since, String? before, bool preview = false, int page = 1});
  Future<MailMessage> read(String account, String folder, int uid, {bool images = false, bool peek = false});
  Future<void> flag(String account, String folder, List<int> uids, String action);
  Future<void> move(String account, String folder, List<int> uids, {String? target});
  Future<void> category(String account, String folder, List<int> uids, int category, bool on);
  Future<void> createFolder(String account, String path);
  Future<void> renameFolder(String account, String path, String newPath);
  Future<void> deleteFolder(String account, String path);
  Future<void> pin(String account, String folder, List<int> uids, bool on);
  Future<List<MailSignatureItem>> signatures(String account);
  Future<void> saveSignature(String account, Map<String, Object?> input);
  Future<void> deleteSignature(String id);
  Future<List<MailRuleItem>> rules(String account);
  Future<void> saveRule(String account, Map<String, Object?> input);
  Future<void> deleteRule(String id);
  Future<({int checked, int matched})> runRules(String account, String folder);
  Future<MailVacationItem> vacation(String account);
  Future<void> saveVacation(String account, Map<String, Object?> input);
  Future<void> send(Map<String, Object?> payload, List<MailUpload> files);
  Future<void> saveDraft(Map<String, Object?> payload, List<MailUpload> files);
  Future<Uint8List> attachment(String account, String folder, int uid, String part);
}

class DioMailApi implements MailApi {
  static const String _base = '/api/platform/v1/mail';

  DioMailApi._();
  static final DioMailApi instance = DioMailApi._();

  late final Dio _dio = () {
    final dio = Dio(
      BaseOptions(
        baseUrl: AuthProvider.authBaseUrl,
        connectTimeout: const Duration(seconds: 10),
        // Gửi thư có tệp và đăng nhập IMAP/SMTP thử có thể chậm hơn các API khác.
        receiveTimeout: const Duration(seconds: 90),
        sendTimeout: const Duration(seconds: 120),
      ),
    );
    ApiClientHelper.configureDio(dio);
    return dio;
  }();

  static String messageOf(dynamic body, int status) {
    if (body is Map) {
      final m = body['message'];
      if (m is List && m.isNotEmpty) return m.map((e) => e.toString()).join(' ');
      if (m is String && m.trim().isNotEmpty) return m;
    }
    return 'Không thực hiện được ($status).';
  }

  Future<dynamic> _send(String method, String path, {Object? data, Map<String, Object?>? query, ResponseType? type}) async {
    final Response<dynamic> res;
    try {
      res = await _dio.request<dynamic>(
        '$_base$path',
        data: data,
        queryParameters: {
          if (query != null)
            for (final e in query.entries)
              if (e.value != null && e.value.toString().isNotEmpty) e.key: e.value,
        },
        options: Options(method: method, responseType: type, validateStatus: (s) => s != null),
      );
    } on DioException catch (e) {
      throw MailApiException(
        e.type == DioExceptionType.connectionError || e.type == DioExceptionType.connectionTimeout ? 'Không kết nối được máy chủ.' : 'Không tải được dữ liệu.',
        code: 'NETWORK',
      );
    }
    final status = res.statusCode ?? 0;
    if (status >= 200 && status < 300) return res.data;
    var code = 'MAIL_ERROR';
    if (res.data is Map && (res.data as Map)['code'] is String) code = (res.data as Map)['code'] as String;
    throw MailApiException(type == ResponseType.bytes ? 'Không tải được tệp.' : messageOf(res.data, status), code: code, status: status);
  }

  Map<String, dynamic> _map(dynamic v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};

  @override
  Future<MailStatus> status() async => MailStatus.fromJson(_map(await _send('GET', '/status')));

  @override
  Future<MailAccount> connect({String? id, required String email, String? password, String? displayName}) async => MailAccount.fromJson(
    _map(await _send('POST', '/accounts', data: {if (id != null) 'id': id, 'email': email, if (password != null && password.isNotEmpty) 'password': password, if (displayName != null) 'displayName': displayName})),
  );

  @override
  Future<void> saveProfile(String id, Map<String, Object?> patch) => _send('PUT', '/accounts/${Uri.encodeComponent(id)}', data: patch);

  @override
  Future<List<MailContactItem>> contacts(String q) async {
    final body = _map(await _send('GET', '/contacts', query: {'q': q}));
    return [
      if (body['contacts'] is List)
        for (final c in body['contacts'] as List)
          if (c is Map) MailContactItem.fromJson(Map<String, dynamic>.from(c)),
    ];
  }

  @override
  Future<void> saveContact(Map<String, Object?> input) => _send('PUT', '/contacts', data: input);

  @override
  Future<void> deleteContact(String id) => _send('DELETE', '/contacts/${Uri.encodeComponent(id)}');

  @override
  Future<List<MailSuggestion>> suggest(String q, {String? account}) async {
    final body = _map(await _send('GET', '/suggest', query: {'q': q, 'account': account}));
    return [
      if (body['suggestions'] is List)
        for (final c in body['suggestions'] as List)
          if (c is Map) MailSuggestion.fromJson(Map<String, dynamic>.from(c)),
    ];
  }

  @override
  Future<bool> notificationsEnabled() async {
    final prefs = await NotificationService().getPreferences();
    final own = prefs.where((p) => p.module == NotificationModule.mail && p.category == 'mail').followedBy(prefs.where((p) => p.module == NotificationModule.mail && p.category == '*')).firstOrNull;
    return own?.feedEnabled ?? true;
  }

  @override
  Future<void> setNotificationsEnabled(bool enabled) async {
    final ok = await NotificationService().setPreferences([
      NotificationPreference(module: NotificationModule.mail, category: '*', priority: NotificationPriority.informational, feedEnabled: enabled, toastEnabled: enabled),
      NotificationPreference(module: NotificationModule.mail, category: 'mail', priority: NotificationPriority.informational, feedEnabled: enabled, toastEnabled: enabled),
    ]);
    if (!ok) throw const MailApiException('Không lưu được.', code: 'NETWORK');
  }

  @override
  Future<String> notifyMode(String account) async => _map(await _send('GET', '/accounts/${Uri.encodeComponent(account)}/notify'))['mode'] == 'important' ? 'important' : 'all';

  @override
  Future<void> setNotifyMode(String account, String mode) => _send('PUT', '/accounts/${Uri.encodeComponent(account)}/notify', data: {'mode': mode});

  @override
  Future<void> disconnect(String id) => _send('DELETE', '/accounts/${Uri.encodeComponent(id)}');

  @override
  Future<List<MailFolder>> folders(String account) async {
    final body = _map(await _send('GET', '/folders', query: {'account': account}));
    return [
      if (body['folders'] is List)
        for (final f in body['folders'] as List)
          if (f is Map) MailFolder.fromJson(Map<String, dynamic>.from(f)),
    ];
  }

  @override
  Future<({int total, int unseen, int uidNext})> poll(String account, String folder) async {
    final b = _map(await _send('GET', '/poll', query: {'account': account, 'folder': folder}));
    return (total: (b['total'] as num?)?.toInt() ?? 0, unseen: (b['unseen'] as num?)?.toInt() ?? 0, uidNext: (b['uidNext'] as num?)?.toInt() ?? 0);
  }

  @override
  Future<MailListResult> list({required String account, required String folder, String filter = 'all', String q = '', String scope = 'all', String? since, String? before, bool preview = false, int page = 1}) async =>
      MailListResult.fromJson(_map(await _send('GET', '/messages', query: {'account': account, 'folder': folder, 'filter': filter, 'q': q, 'scope': scope, 'since': since, 'before': before, 'preview': preview ? 1 : null, 'page': page, 'pageSize': 30})));

  @override
  Future<MailMessage> read(String account, String folder, int uid, {bool images = false, bool peek = false}) async =>
      MailMessage.fromJson(_map(await _send('GET', '/messages/$uid', query: {'account': account, 'folder': folder, 'images': images ? 1 : null, 'peek': peek ? 1 : null})), account);

  @override
  Future<void> flag(String account, String folder, List<int> uids, String action) => _send('POST', '/messages/flag', data: {'accountId': account, 'folder': folder, 'uids': uids, 'action': action});

  @override
  Future<void> move(String account, String folder, List<int> uids, {String? target}) => _send('POST', '/messages/move', data: {'accountId': account, 'folder': folder, 'uids': uids, if (target != null) 'target': target});

  @override
  Future<void> category(String account, String folder, List<int> uids, int category, bool on) =>
      _send('POST', '/messages/category', data: {'accountId': account, 'folder': folder, 'uids': uids, 'category': category, 'on': on});

  FormData _form(Map<String, Object?> payload, List<MailUpload> files) => FormData.fromMap({
    'payload': _encode(payload),
    'files': [for (final f in files) MultipartFile.fromBytes(f.bytes, filename: f.filename)],
  });

  static String _encode(Map<String, Object?> payload) => jsonEncode(payload);

  @override
  Future<void> createFolder(String account, String path) => _send('POST', '/folders', data: {'accountId': account, 'path': path});

  @override
  Future<void> renameFolder(String account, String path, String newPath) => _send('PUT', '/folders', data: {'accountId': account, 'path': path, 'newPath': newPath});

  @override
  Future<void> deleteFolder(String account, String path) => _send('DELETE', '/folders', query: {'account': account, 'path': path});

  @override
  Future<void> pin(String account, String folder, List<int> uids, bool on) => flag(account, folder, uids, on ? 'pin' : 'unpin');

  @override
  Future<List<MailSignatureItem>> signatures(String account) async {
    final body = _map(await _send('GET', '/signatures', query: {'account': account}));
    return [
      if (body['signatures'] is List)
        for (final s in body['signatures'] as List)
          if (s is Map) MailSignatureItem.fromJson(Map<String, dynamic>.from(s)),
    ];
  }

  @override
  Future<void> saveSignature(String account, Map<String, Object?> input) => _send('PUT', '/accounts/${Uri.encodeComponent(account)}/signatures', data: input);

  @override
  Future<void> deleteSignature(String id) => _send('DELETE', '/signatures/${Uri.encodeComponent(id)}');

  @override
  Future<List<MailRuleItem>> rules(String account) async {
    final body = _map(await _send('GET', '/accounts/${Uri.encodeComponent(account)}/rules'));
    return [
      if (body['rules'] is List)
        for (final r in body['rules'] as List)
          if (r is Map) MailRuleItem.fromJson(Map<String, dynamic>.from(r)),
    ];
  }

  @override
  Future<void> saveRule(String account, Map<String, Object?> input) => _send('PUT', '/accounts/${Uri.encodeComponent(account)}/rules', data: input);

  @override
  Future<void> deleteRule(String id) => _send('DELETE', '/rules/${Uri.encodeComponent(id)}');

  @override
  Future<({int checked, int matched})> runRules(String account, String folder) async {
    final b = _map(await _send('POST', '/accounts/${Uri.encodeComponent(account)}/rules/run', data: {'folder': folder}));
    return (checked: (b['checked'] as num?)?.toInt() ?? 0, matched: (b['matched'] as num?)?.toInt() ?? 0);
  }

  @override
  Future<MailVacationItem> vacation(String account) async => MailVacationItem.fromJson(_map(await _send('GET', '/accounts/${Uri.encodeComponent(account)}/vacation')));

  @override
  Future<void> saveVacation(String account, Map<String, Object?> input) => _send('PUT', '/accounts/${Uri.encodeComponent(account)}/vacation', data: input);

  @override
  Future<void> send(Map<String, Object?> payload, List<MailUpload> files) => _send('POST', '/send', data: _form(payload, files));

  @override
  Future<void> saveDraft(Map<String, Object?> payload, List<MailUpload> files) => _send('POST', '/drafts', data: _form(payload, files));

  @override
  Future<Uint8List> attachment(String account, String folder, int uid, String part) async {
    final data = await _send('GET', '/messages/$uid/attachments/${Uri.encodeComponent(part)}', query: {'account': account, 'folder': folder}, type: ResponseType.bytes);
    return Uint8List.fromList((data as List).cast<int>());
  }
}
