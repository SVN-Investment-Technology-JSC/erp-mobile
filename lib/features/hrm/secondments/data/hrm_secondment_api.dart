import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../../core/network/api_client_helper.dart';

/// Dự án liên quan trong lệnh điều động (`id` chấp nhận mọi UUID 8-4-4-4-12 hex, không ép RFC-4122).
class HrmSecondmentProject {
  final String id;
  final String label;

  const HrmSecondmentProject({required this.id, required this.label});

  factory HrmSecondmentProject.fromJson(Map<String, dynamic> json) => HrmSecondmentProject(
        id: (json['id'] ?? '').toString(),
        label: (json['label'] ?? json['name'] ?? json['code'] ?? '').toString(),
      );

  Map<String, dynamic> toJson() => {'id': id, 'label': label};

  /// Kiểm tra hình dạng 8-4-4-4-12 hex (không ép version/variant RFC-4122).
  static final RegExp looseUuidPattern =
      RegExp(r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$');
}

class HrmSecondmentOrder {
  final String id;
  final String orderCode;
  final String employeeUserId;
  final String employeeName;
  final String destination;
  final List<HrmSecondmentProject> projects;
  final String fromDate;
  final String toDate;
  final String actingManagerUserId;
  final String actingManagerName;
  final String status; // DRAFT | PENDING | EFFECTIVE | REJECTED | CANCELLED | EXPIRED
  final String reason;
  final String? procedureCode;
  final String? procedureInstanceId;
  final List<Map<String, dynamic>> history;

  const HrmSecondmentOrder({
    required this.id,
    this.orderCode = '',
    required this.employeeUserId,
    this.employeeName = '',
    this.destination = '',
    this.projects = const [],
    required this.fromDate,
    required this.toDate,
    required this.actingManagerUserId,
    this.actingManagerName = '',
    required this.status,
    this.reason = '',
    this.procedureCode,
    this.procedureInstanceId,
    this.history = const [],
  });

  /// Hiển thị `EXPIRED` khi lệnh `EFFECTIVE` đã quá `toDate`.
  String get displayStatus {
    if (status == 'EFFECTIVE') {
      final end = DateTime.tryParse(toDate);
      if (end != null) {
        final today = DateTime.now();
        final endDay = DateTime(end.year, end.month, end.day);
        final todayDay = DateTime(today.year, today.month, today.day);
        if (todayDay.isAfter(endDay)) return 'EXPIRED';
      }
    }
    return status;
  }

  String get statusLabel {
    switch (displayStatus) {
      case 'DRAFT':
        return 'Nháp';
      case 'PENDING':
        return 'Chờ duyệt';
      case 'EFFECTIVE':
        return 'Có hiệu lực';
      case 'EXPIRED':
        return 'Hết hiệu lực';
      case 'REJECTED':
        return 'Từ chối';
      case 'CANCELLED':
        return 'Đã huỷ';
      default:
        return displayStatus;
    }
  }

  factory HrmSecondmentOrder.fromJson(Map<String, dynamic> json) {
    final rawProjects = json['projects'];
    final projects = rawProjects is List
        ? rawProjects
            .whereType<Map>()
            .map((m) => HrmSecondmentProject.fromJson(Map<String, dynamic>.from(m)))
            .toList()
        : const <HrmSecondmentProject>[];
    final rawHistory = json['history'];
    final history = rawHistory is List
        ? rawHistory.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList()
        : const <Map<String, dynamic>>[];

    return HrmSecondmentOrder(
      id: (json['id'] ?? '').toString(),
      orderCode: (json['orderCode'] ?? json['order_code'] ?? json['code'] ?? '').toString(),
      employeeUserId: (json['employeeUserId'] ?? json['employee_user_id'] ?? '').toString(),
      employeeName: (json['employeeName'] ?? json['employee_name'] ?? '').toString(),
      destination: (json['destination'] ?? '').toString(),
      projects: projects,
      fromDate: (json['fromDate'] ?? json['from_date'] ?? '').toString(),
      toDate: (json['toDate'] ?? json['to_date'] ?? '').toString(),
      actingManagerUserId: (json['actingManagerUserId'] ?? json['acting_manager_user_id'] ?? '').toString(),
      actingManagerName: (json['actingManagerName'] ?? json['acting_manager_name'] ?? '').toString(),
      status: (json['status'] ?? 'DRAFT').toString().toUpperCase(),
      reason: (json['reason'] ?? '').toString(),
      procedureCode: (json['procedureCode'] ?? json['procedure_code'])?.toString(),
      procedureInstanceId: (json['procedureInstanceId'] ?? json['procedure_instance_id'])?.toString(),
      history: history,
    );
  }
}

class HrmSecondmentPersonOption {
  final String userId;
  final String fullName;
  final String department;

  const HrmSecondmentPersonOption({
    required this.userId,
    required this.fullName,
    this.department = '',
  });

  factory HrmSecondmentPersonOption.fromJson(Map<String, dynamic> json) => HrmSecondmentPersonOption(
        userId: (json['userId'] ?? json['id'] ?? '').toString(),
        fullName: (json['fullName'] ?? json['displayName'] ?? json['name'] ?? '').toString(),
        department: (json['department'] ?? json['departmentName'] ?? '').toString(),
      );
}

class HrmSecondmentApiResult<T> {
  final T? data;
  final bool ok;
  final int? statusCode;
  final String? error;

  const HrmSecondmentApiResult({
    this.data,
    required this.ok,
    this.statusCode,
    this.error,
  });
}

/// API Điều động nhân viên & QLTT (`/api/hrm/v1/secondments`, quyền `hrm.secondment.manage`).
class HrmSecondmentApi {
  late final Dio _dio = () {
    final dio = Dio(BaseOptions(
      baseUrl: AuthProvider.authBaseUrl,
      connectTimeout: const Duration(seconds: 12),
      receiveTimeout: const Duration(seconds: 20),
      validateStatus: (s) => s != null && s < 500,
    ));
    ApiClientHelper.configureDio(dio);
    return dio;
  }();

  static const String _root = '/api/hrm/v1/secondments';

  String _extractError(Response res, String fallback) {
    final d = res.data;
    if (d is Map) {
      final msg = d['message'] ?? d['error'] ?? (d['data'] is Map ? d['data']['message'] : null);
      if (msg != null && msg.toString().trim().isNotEmpty) {
        return msg.toString().trim();
      }
    }
    return fallback;
  }

  /// GET /api/hrm/v1/secondments
  Future<HrmSecondmentApiResult<List<HrmSecondmentOrder>>> list({
    String? status,
    String? q,
  }) async {
    try {
      final res = await _dio.get(
        _root,
        queryParameters: {
          if (status != null && status.isNotEmpty && status != 'ALL') 'status': status,
          if (q != null && q.trim().isNotEmpty) 'q': q.trim(),
        },
      );
      if (res.statusCode == 200) {
        final raw = res.data is Map ? (res.data['items'] ?? res.data['data'] ?? res.data['orders']) : res.data;
        final list = raw is List
            ? raw.whereType<Map>().map((m) => HrmSecondmentOrder.fromJson(Map<String, dynamic>.from(m))).toList()
            : const <HrmSecondmentOrder>[];
        return HrmSecondmentApiResult(data: list, ok: true, statusCode: 200);
      }
      return HrmSecondmentApiResult(
        ok: false,
        statusCode: res.statusCode,
        error: _extractError(res, 'Không thể tải danh sách điều động.'),
      );
    } catch (e) {
      debugPrint('[HrmSecondmentApi] list error: $e');
      return const HrmSecondmentApiResult(ok: false, error: 'Lỗi kết nối khi tải danh sách điều động.');
    }
  }

  /// GET /api/hrm/v1/secondments/:id
  Future<HrmSecondmentApiResult<HrmSecondmentOrder>> getDetail(String id) async {
    try {
      final res = await _dio.get('$_root/${Uri.encodeComponent(id)}');
      if (res.statusCode == 200 && res.data is Map) {
        final inner = res.data['data'] is Map ? res.data['data'] : (res.data['order'] ?? res.data);
        if (inner is Map) {
          return HrmSecondmentApiResult(
            data: HrmSecondmentOrder.fromJson(Map<String, dynamic>.from(inner)),
            ok: true,
            statusCode: 200,
          );
        }
      }
      return HrmSecondmentApiResult(
        ok: false,
        statusCode: res.statusCode,
        error: _extractError(res, 'Không thể tải chi tiết lệnh điều động.'),
      );
    } catch (e) {
      debugPrint('[HrmSecondmentApi] getDetail error: $e');
      return const HrmSecondmentApiResult(ok: false, error: 'Lỗi kết nối.');
    }
  }

  /// GET /api/hrm/v1/secondments/context
  Future<List<HrmSecondmentPersonOption>> getPeopleContext() async {
    try {
      final res = await _dio.get('$_root/context');
      if (res.statusCode == 200 && res.data is Map) {
        final inner = res.data['data'] is Map ? res.data['data'] : res.data;
        final raw = inner is Map ? (inner['employees'] ?? inner['people'] ?? inner['users'] ?? const []) : const [];
        if (raw is List) {
          return raw
              .whereType<Map>()
              .map((m) => HrmSecondmentPersonOption.fromJson(Map<String, dynamic>.from(m)))
              .where((p) => p.userId.isNotEmpty)
              .toList();
        }
      }
    } catch (e) {
      debugPrint('[HrmSecondmentApi] getPeopleContext error: $e');
    }
    return const [];
  }

  /// POST /api/hrm/v1/secondments
  Future<HrmSecondmentApiResult<HrmSecondmentOrder>> create({
    required String employeeUserId,
    required String destination,
    required String fromDate,
    required String toDate,
    required String actingManagerUserId,
    required String reason,
    List<HrmSecondmentProject> projects = const [],
    String? procedureCode,
  }) async {
    try {
      final res = await _dio.post(
        _root,
        data: {
          'employeeUserId': employeeUserId,
          'destination': destination.trim(),
          'fromDate': fromDate,
          'toDate': toDate,
          'actingManagerUserId': actingManagerUserId,
          'reason': reason.trim(),
          if (projects.isNotEmpty) 'projects': projects.take(20).map((p) => p.toJson()).toList(),
          if (procedureCode != null && procedureCode.isNotEmpty) 'procedureCode': procedureCode,
        },
      );
      if (res.statusCode == 200 || res.statusCode == 201) {
        final inner = res.data is Map ? (res.data['data'] ?? res.data['order'] ?? res.data) : null;
        if (inner is Map) {
          return HrmSecondmentApiResult(
            data: HrmSecondmentOrder.fromJson(Map<String, dynamic>.from(inner)),
            ok: true,
            statusCode: res.statusCode,
          );
        }
        return HrmSecondmentApiResult(ok: true, statusCode: res.statusCode);
      }
      return HrmSecondmentApiResult(
        ok: false,
        statusCode: res.statusCode,
        error: _extractError(res, res.statusCode == 409 ? 'Lệnh điều động bị chồng ngày với lệnh khác.' : 'Không thể tạo lệnh điều động.'),
      );
    } catch (e) {
      debugPrint('[HrmSecondmentApi] create error: $e');
      return const HrmSecondmentApiResult(ok: false, error: 'Lỗi kết nối khi tạo lệnh điều động.');
    }
  }

  /// POST /api/hrm/v1/secondments/:id/submit
  Future<HrmSecondmentApiResult<bool>> submit(String id) => _postAction('$id/submit', null, 'Không thể gửi duyệt lệnh.');

  /// POST /api/hrm/v1/secondments/:id/dates
  Future<HrmSecondmentApiResult<bool>> updateDates(
    String id, {
    required String fromDate,
    required String toDate,
    String? reason,
  }) =>
      _postAction(
        '$id/dates',
        {
          'fromDate': fromDate,
          'toDate': toDate,
          if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim(),
        },
        'Không thể cập nhật thời gian điều động.',
      );

  /// POST /api/hrm/v1/secondments/:id/end-early
  Future<HrmSecondmentApiResult<bool>> endEarly(String id, {required String reason, String? endDate}) => _postAction(
        '$id/end-early',
        {
          'reason': reason.trim(),
          if (endDate != null && endDate.isNotEmpty) 'endDate': endDate,
        },
        'Không thể kết thúc sớm lệnh điều động.',
      );

  /// POST /api/hrm/v1/secondments/:id/cancel
  Future<HrmSecondmentApiResult<bool>> cancel(String id, {String? reason}) => _postAction(
        '$id/cancel',
        {if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim()},
        'Không thể huỷ lệnh điều động.',
      );

  /// POST /api/hrm/v1/secondments/:id/sync
  Future<HrmSecondmentApiResult<bool>> sync(String id) => _postAction('$id/sync', null, 'Không thể đối soát trạng thái.');

  Future<HrmSecondmentApiResult<bool>> _postAction(
    String subPath,
    Map<String, dynamic>? body,
    String fallbackErr,
  ) async {
    try {
      final res = await _dio.post('$_root/$subPath', data: body);
      if (res.statusCode != null && res.statusCode! >= 200 && res.statusCode! < 300) {
        return HrmSecondmentApiResult(data: true, ok: true, statusCode: res.statusCode);
      }
      return HrmSecondmentApiResult(
        ok: false,
        statusCode: res.statusCode,
        error: _extractError(res, fallbackErr),
      );
    } catch (e) {
      debugPrint('[HrmSecondmentApi] $subPath error: $e');
      return HrmSecondmentApiResult(ok: false, error: fallbackErr);
    }
  }
}
