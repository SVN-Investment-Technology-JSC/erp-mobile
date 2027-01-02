import 'package:flutter/foundation.dart';

import '../domain/connect_work.dart';
import 'api/connect_http.dart';
import 'api/staff_connect_api.dart';
import 'connect_extensions.dart';
import 'connect_services.dart';

/// Nguồn dữ liệu "⚡ Biến thành…" và Hub "Liên kết từ chat" của NHÂN VIÊN (`/api/platform/v1/connect`, cùng hợp đồng với web `work-api.ts`).
abstract class ConnectWorkRepository {
  /// `GET work/capabilities`.
  Future<ConnectWorkCapabilities> capabilities();

  /// `GET work/projects?q=` (dự án đang thực hiện, theo quyền Workspace).
  Future<List<ConnectWorkProject>> projects(String q);

  /// `GET work/people?q=`.
  Future<List<ConnectWorkPerson>> people(String q);

  /// `GET chat/conversations/:id/work/draft?kind=&messageId=` (thiếu [messageId]: tin khách gần nhất).
  Future<ConnectWorkDraft> draft(String conversationId, ConnectWorkKind kind, {String? messageId});

  /// `GET work/contracts/:id/payment-terms`.
  Future<List<ConnectWorkPaymentTerm>> paymentTerms(String contractId);

  /// `POST work`.
  Future<ConnectWorkCreated> create(ConnectWorkCreateBody body);

  /// `GET work-links?kind=&q=&before=&limit=`.
  Future<ConnectWorkLinkPage> links({ConnectWorkKind? kind, String? q, String? before, int? limit});

  /// `GET chat/conversations/:id/work-links`.
  Future<List<ConnectWorkLinkView>> conversationLinks(String conversationId);
}

class ApiConnectWorkRepository implements ConnectWorkRepository {
  ApiConnectWorkRepository(this.api);
  final StaffConnectApi api;

  static String _e(String v) => Uri.encodeComponent(v);
  static List<dynamic> _items(Object? body) => body is Map && body['items'] is List ? body['items'] as List : const [];

  @override
  Future<ConnectWorkCapabilities> capabilities() async => ConnectWorkCapabilities.fromJson(asMap(await api.call('GET', 'work/capabilities')));

  @override
  Future<List<ConnectWorkProject>> projects(String q) async {
    final body = await api.call('GET', 'work/projects', query: {if (q.trim().isNotEmpty) 'q': q.trim()});
    return [for (final p in _items(body)) ConnectWorkProject(id: str(asMap(p)['id']) ?? '', code: str(asMap(p)['code']) ?? '', name: str(asMap(p)['name']) ?? '')];
  }

  @override
  Future<List<ConnectWorkPerson>> people(String q) async {
    final body = await api.call('GET', 'work/people', query: {if (q.trim().isNotEmpty) 'q': q.trim()});
    return [for (final p in _items(body)) ConnectWorkPerson(userId: str(asMap(p)['userId']) ?? '', name: str(asMap(p)['name']) ?? '')];
  }

  @override
  Future<ConnectWorkDraft> draft(String conversationId, ConnectWorkKind kind, {String? messageId}) async => ConnectWorkDraft.fromJson(asMap(
    await api.call('GET', 'chat/conversations/${_e(conversationId)}/work/draft', query: {'kind': kind.name, if ((messageId ?? '').isNotEmpty) 'messageId': messageId}),
  ));

  @override
  Future<List<ConnectWorkPaymentTerm>> paymentTerms(String contractId) async =>
      [for (final t in _items(await api.call('GET', 'work/contracts/${_e(contractId)}/payment-terms'))) ConnectWorkPaymentTerm.fromJson(asMap(t))];

  @override
  Future<ConnectWorkCreated> create(ConnectWorkCreateBody body) async => ConnectWorkCreated.fromJson(asMap(await api.call('POST', 'work', data: body.toJson())));

  @override
  Future<ConnectWorkLinkPage> links({ConnectWorkKind? kind, String? q, String? before, int? limit}) async => ConnectWorkLinkPage.fromJson(asMap(await api.call(
    'GET',
    'work-links',
    query: {'kind': ?kind?.name, if ((q ?? '').trim().isNotEmpty) 'q': q!.trim(), 'before': ?before, 'limit': ?limit},
  )));

  @override
  Future<List<ConnectWorkLinkView>> conversationLinks(String conversationId) async =>
      [for (final l in _items(await api.call('GET', 'chat/conversations/${_e(conversationId)}/work-links'))) ConnectWorkLinkView.fromJson(asMap(l))];
}

/// Chế độ mock của kênh khách (chạy không máy chủ): không có "Biến thành…" (giao diện ẩn hết, không gọi mạng).
class DisabledConnectWorkRepository implements ConnectWorkRepository {
  const DisabledConnectWorkRepository();
  static const _off = ConnectApiException(status: 404, code: 'work-disabled');

  @override
  Future<ConnectWorkCapabilities> capabilities() async => const ConnectWorkCapabilities(enabled: false, kinds: []);
  @override
  Future<List<ConnectWorkProject>> projects(String q) async => const [];
  @override
  Future<List<ConnectWorkPerson>> people(String q) async => const [];
  @override
  Future<ConnectWorkDraft> draft(String conversationId, ConnectWorkKind kind, {String? messageId}) => Future.error(_off);
  @override
  Future<List<ConnectWorkPaymentTerm>> paymentTerms(String contractId) async => const [];
  @override
  Future<ConnectWorkCreated> create(ConnectWorkCreateBody body) => Future.error(_off);
  @override
  Future<ConnectWorkLinkPage> links({ConnectWorkKind? kind, String? q, String? before, int? limit}) async => const ConnectWorkLinkPage(items: []);
  @override
  Future<List<ConnectWorkLinkView>> conversationLinks(String conversationId) async => const [];
}

/// Điểm dùng chung (web `work-state.ts`): quyền đọc MỘT lần mỗi phút cho cả app (khung chat, Thông tin khách, Hub), và "phiên bản" danh sách
/// liên kết tăng mỗi khi vừa tạo bản ghi (chip dưới tin, Hub, mục Hồ sơ ERP tự tải lại).
class ConnectWork {
  ConnectWork._();

  static ConnectWorkRepository? _override;
  static ConnectWorkRepository? _api;

  /// Thay nguồn (test).
  @visibleForTesting
  static set debugRepository(ConnectWorkRepository? repo) {
    _override = repo;
    reset();
  }

  static ConnectWorkRepository get repository {
    if (_override != null) return _override!;
    final services = ConnectServices.instance..ensureReady();
    if (services.mockBackend != null) return const DisabledConnectWorkRepository();
    return _api ??= ApiConnectWorkRepository(StaffConnectApi());
  }

  static const Duration _ttl = Duration(seconds: 60);
  static DateTime? _at;
  static Future<ConnectWorkCapabilities?>? _caps;

  /// Quyền "Biến thành…": không có quyền / lỗi / công ty tắt phần Nghiệp vụ (`capabilities.work` không phải true) → null (ẩn hết: mục menu,
  /// chip gợi ý, Hub "Liên kết từ chat").
  static Future<ConnectWorkCapabilities?> capabilities({bool force = false}) {
    final at = _at;
    final cached = _caps;
    if (!force && cached != null && at != null && DateTime.now().difference(at) < _ttl) return cached;
    _at = DateTime.now();
    return _caps = () async {
      try {
        if (!(await ConnectExtensions.flags(force: force)).work) return null;
        final c = await repository.capabilities();
        return c.enabled ? c : null;
      } catch (_) {
        return null;
      }
    }();
  }

  /// Tăng mỗi khi vừa tạo bản ghi từ chat.
  static final ValueNotifier<int> linksVersion = ValueNotifier<int>(0);

  static void notifyLinksChanged() => linksVersion.value++;

  @visibleForTesting
  static void reset() {
    _at = null;
    _caps = null;
  }
}
