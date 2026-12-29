part of 'hrm_attendance_service.dart';

extension HrmAttendanceServiceProfile on HrmAttendanceService {
  // ==========================================
  // 8. MY PROFILE & INCOME (HỒ SƠ & PHIẾU LƯƠNG CỦA TÔI)
  // ==========================================
  Future<Map<String, dynamic>?> getMyProfile() async {
    try {
      final res = await _dio.get(
        '/hrm/v1/my-profile',
        options: Options(validateStatus: (status) => status != null && status < 500),
      );
      if (res.statusCode == 200 && res.data != null) {
        final data = res.data['data'] ?? res.data;
        if (data is Map<String, dynamic>) return data;
      }
    } catch (e) {
      debugPrint('[HrmAttendanceService] getMyProfile error: $e');
    }
    return null;
  }

  Future<List<Map<String, dynamic>>> getCareerHistory() async {
    try {
      final res = await _dio.get(
        '/hrm/v1/my-profile/career-history',
        options: Options(validateStatus: (status) => status != null && status < 500),
      );
      if (res.statusCode == 200 && res.data != null) {
        final raw = res.data['data'] ?? res.data;
        if (raw is List) {
          return raw.whereType<Map<String, dynamic>>().toList();
        }
      }
    } catch (e) {
      debugPrint('[HrmAttendanceService] getCareerHistory error: $e');
    }
    return [];
  }

  /// [include] (`pending,salary`): thêm quyết định chờ hiệu lực và mốc thay đổi lương (máy chủ chỉ trả mốc lương khi có
  /// `hrm.self.salary`). Máy chủ cũ bỏ qua tham số này.
  Future<List<Map<String, dynamic>>> getCareerEvents({String? include}) async {
    try {
      final res = await _dio.get(
        '/hrm/v1/my-profile/career-events',
        queryParameters: include != null && include.isNotEmpty ? {'include': include} : null,
        options: Options(validateStatus: (status) => status != null && status < 500),
      );
      if (res.statusCode == 200 && res.data != null) {
        final raw = res.data['data'] ?? res.data;
        if (raw is List) {
          return raw.whereType<Map<String, dynamic>>().toList();
        }
      }
    } catch (e) {
      debugPrint('[HrmAttendanceService] getCareerEvents error: $e');
    }
    return [];
  }

  Future<List<Map<String, dynamic>>> getMyPayslips() async {
    try {
      final res = await _dio.get(
        '/hrm/v1/my-payslips',
        options: Options(validateStatus: (status) => status != null && status < 500),
      );
      if (res.statusCode == 200 && res.data != null) {
        final raw = res.data['data'] ?? res.data;
        if (raw is List) {
          return raw.whereType<Map<String, dynamic>>().toList();
        }
      }
    } catch (e) {
      debugPrint('[HrmAttendanceService] getMyPayslips error: $e');
    }
    return [];
  }

  /// Đánh dấu phiếu lương của mình đã xem (`POST /hrm/v1/my-payslips/:id/viewed`, PUBLISHED -> VIEWED). Lỗi trả false.
  Future<bool> markMyPayslipViewed(String payslipId) async {
    try {
      final res = await _dio.post(
        '/hrm/v1/my-payslips/${Uri.encodeComponent(payslipId)}/viewed',
        options: Options(validateStatus: (status) => status != null && status < 500),
      );
      return res.statusCode != null && res.statusCode! >= 200 && res.statusCode! < 300;
    } catch (e) {
      debugPrint('[HrmAttendanceService] markMyPayslipViewed error: $e');
      return false;
    }
  }

  /// Trao đổi với nhân sự trên phiếu lương của mình (`GET /hrm/v1/my-payslips/:id/feedback`): tin nhắn, hạn gửi, còn gửi
  /// được không. Lỗi trả null.
  Future<Map<String, dynamic>?> getMyPayslipFeedback(String payslipId) async {
    try {
      final res = await _dio.get(
        '/hrm/v1/my-payslips/${Uri.encodeComponent(payslipId)}/feedback',
        options: Options(validateStatus: (status) => status != null && status < 500),
      );
      if (res.statusCode == 200 && res.data is Map && res.data['data'] is Map<String, dynamic>) {
        return res.data['data'] as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('[HrmAttendanceService] getMyPayslipFeedback error: $e');
    }
    return null;
  }

  /// Gửi trao đổi, khiếu nại trên phiếu lương (`POST /hrm/v1/my-payslips/:id/feedback`). Thành công trả trao đổi mới;
  /// lỗi trả thông báo của máy chủ (quá hạn, nội dung trống...).
  Future<({Map<String, dynamic>? thread, String? error})> sendMyPayslipFeedback(String payslipId, String message) async {
    try {
      final res = await _dio.post(
        '/hrm/v1/my-payslips/${Uri.encodeComponent(payslipId)}/feedback',
        data: {'message': message},
        options: Options(validateStatus: (status) => status != null && status < 500),
      );
      final body = res.data;
      if (res.statusCode != null && res.statusCode! >= 200 && res.statusCode! < 300 && body is Map && body['data'] is Map<String, dynamic>) {
        return (thread: body['data'] as Map<String, dynamic>, error: null);
      }
      final raw = body is Map ? (body['message'] ?? body['error']) : null;
      final errorText = raw is List ? raw.join('; ') : raw?.toString();
      return (thread: null, error: errorText);
    } catch (e) {
      debugPrint('[HrmAttendanceService] sendMyPayslipFeedback error: $e');
      return (thread: null, error: null);
    }
  }

  /// Mức lương của tôi (`GET /hrm/v1/my-salary`, quyền `hrm.self.salary`). Trả mã HTTP và thân phản hồi; lỗi mạng thì
  /// `statusCode` null.
  Future<({int? statusCode, Map<String, dynamic>? body, String? message})> getMySalaryRaw() async {
    try {
      final res = await _dio.get(
        '/hrm/v1/my-salary',
        options: Options(validateStatus: (status) => status != null && status < 500),
      );
      final data = res.data;
      final body = data is Map<String, dynamic> ? data : null;
      return (statusCode: res.statusCode, body: body, message: body?['message']?.toString());
    } catch (e) {
      debugPrint('[HrmAttendanceService] getMySalary error: $e');
      return (statusCode: null, body: null, message: null);
    }
  }

  Future<bool> updateMyProfile(Map<String, dynamic> updateData) async {
    final endpoints = [
      '/hrm/v1/my-profile',
      '/hrm/v1/profile',
    ];

    for (int attempt = 0; attempt < 2; attempt++) {
      for (final ep in endpoints) {
        try {
          final res = await _dio.patch(
            ep,
            data: updateData,
            options: Options(
              headers: {'Content-Type': 'application/json'},
              validateStatus: (status) => status != null && status < 500,
            ),
          );
          debugPrint('[HrmAttendanceService] updateMyProfile ($ep) status: ${res.statusCode}, response: ${res.data}');
          if (res.statusCode == 200 || res.statusCode == 204) {
            return true;
          }
          if (res.statusCode == 401 && attempt == 0) {
            debugPrint('[HrmAttendanceService] 401 received on updateMyProfile. Triggering silent relogin...');
            final renewed = await AuthProvider.silentRelogin();
            if (renewed) {
              break; // Break inner loop to retry outer loop with renewed token
            }
          }
        } catch (e) {
          debugPrint('[HrmAttendanceService] updateMyProfile ($ep) error: $e');
        }
      }
    }
    return false;
  }

  Future<Map<String, dynamic>?> getProfileDocuments(String employeeId) async {
    try {
      final res = await _dio.get(
        '/hrm/v1/employees/$employeeId/profile-documents',
        options: Options(validateStatus: (status) => status != null && status < 500),
      );
      if (res.statusCode == 200 && res.data != null) {
        final data = res.data['data'] ?? res.data;
        if (data is Map<String, dynamic>) return data;
      }
    } catch (e) {
      debugPrint('[HrmAttendanceService] getProfileDocuments error: $e');
    }
    return null;
  }
  static const Map<String, String> _attachmentContentTypes = {
    'pdf': 'application/pdf',
    'png': 'image/png',
    'jpg': 'image/jpeg',
    'jpeg': 'image/jpeg',
    'jfif': 'image/jpeg',
    'webp': 'image/webp',
    'doc': 'application/msword',
    'docx': 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'xls': 'application/vnd.ms-excel',
    'xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    'txt': 'text/plain',
  };

  /// Tải tệp từ bytes lên kho đính kèm HRM (1:1 với Web `uploadHrmAttachment`):
  /// POST /hrm/v1/attachments -> PUT presigned URL -> POST /hrm/v1/attachments/:id/complete.
  Future<String> uploadHrmAttachmentBytes({
    required Uint8List bytes,
    required String fileName,
    String? documentType,
    String? employeeId,
  }) async {
    if (bytes.isEmpty) {
      throw Exception('Tệp rỗng, vui lòng chọn tệp hợp lệ.');
    }
    if (bytes.length > HrmAttendanceService.maxAttachmentBytes) {
      throw Exception('Tệp vượt quá dung lượng tối đa 10 MB.');
    }

    final dotIdx = fileName.lastIndexOf('.');
    final ext = dotIdx >= 0 ? fileName.substring(dotIdx + 1).toLowerCase() : '';
    final contentType = _attachmentContentTypes[ext] ?? 'application/octet-stream';

    // Step 1: Create attachment record
    final createRes = await _dio.post(
      '/hrm/v1/attachments',
      data: {
        if (employeeId != null && employeeId.isNotEmpty && employeeId.length > 30) 'employeeId': employeeId,
        'fileName': fileName,
        'contentType': contentType,
        'sizeBytes': bytes.length,
        'documentType': ?documentType,
      },
      options: Options(validateStatus: (s) => s != null && s < 500),
    );

    if (createRes.statusCode != 200 && createRes.statusCode != 201) {
      debugPrint('[HrmAttendanceService] Attachment create failed: ${createRes.data}');
      final rawMsg = createRes.data is Map ? createRes.data['message'] : null;
      final serverMsg = rawMsg is List
          ? rawMsg.map((e) => e.toString()).join(', ')
          : rawMsg?.toString();
      throw Exception(
        (serverMsg != null && serverMsg.trim().isNotEmpty)
            ? serverMsg.trim()
            : ApiErrorHandler.parse(createRes.data, defaultMessage: 'Không khởi tạo được tệp đính kèm.'),
      );
    }

    final attachData = createRes.data is Map ? (createRes.data['data'] ?? createRes.data) : null;
    final attachmentId = attachData is Map ? attachData['id']?.toString() : null;
    final uploadUrl = attachData is Map ? attachData['uploadUrl']?.toString() : null;
    final resolvedContentType =
        (attachData is Map ? attachData['contentType']?.toString() : null) ?? contentType;

    if (attachmentId == null || attachmentId.isEmpty || uploadUrl == null || uploadUrl.isEmpty) {
      throw Exception('Hệ thống không trả về đường dẫn tải tệp.');
    }

    // Step 2: PUT binary bytes to presigned URL
    final putRes = await Dio(BaseOptions(
      connectTimeout: const Duration(seconds: 15),
      sendTimeout: const Duration(seconds: 60),
      receiveTimeout: const Duration(seconds: 30),
    )).put(
      uploadUrl,
      data: Stream.fromIterable([bytes]),
      options: Options(
        headers: {
          'Content-Type': resolvedContentType,
          'Content-Length': bytes.length,
        },
        validateStatus: (s) => s != null && s < 500,
      ),
    );

    if (putRes.statusCode != 200 && putRes.statusCode != 204) {
      debugPrint('[HrmAttendanceService] Attachment PUT failed: ${putRes.statusCode}');
      throw Exception('Không tải được tệp lên kho lưu trữ.');
    }

    // Step 3: Complete attachment
    final completeRes = await _dio.post(
      '/hrm/v1/attachments/$attachmentId/complete',
      options: Options(validateStatus: (s) => s != null && s < 500),
    );
    if (completeRes.statusCode != 200 && completeRes.statusCode != 201 && completeRes.statusCode != 204) {
      debugPrint('[HrmAttendanceService] Attachment complete failed: ${completeRes.statusCode} ${completeRes.data}');
      throw Exception('Không xác nhận được tệp đính kèm sau khi tải lên.');
    }
    return attachmentId;
  }

  Future<String?> uploadHrmAttachment({
    required String filePath,
    required String fileName,
    String? documentType,
    String? employeeId,
  }) async {
    try {
      final file = File(filePath);
      if (!await file.exists()) return null;
      final bytes = await file.readAsBytes();
      return await uploadHrmAttachmentBytes(
        bytes: bytes,
        fileName: fileName,
        documentType: documentType,
        employeeId: employeeId,
      );
    } catch (e) {
      debugPrint('[HrmAttendanceService] uploadHrmAttachment error: $e');
      return null;
    }
  }

  Future<bool> submitProfileDocumentChanges({
    required List<Map<String, dynamic>> documentChanges,
    String? reason,
    String? identityCardExpiryDate,
    String? employeeId,
  }) async {
    try {
      // 1. First try direct profile-documents if employeeId is provided
      if (employeeId != null && employeeId.isNotEmpty && employeeId.length > 30) {
        final docRes = await _dio.post(
          '/hrm/v1/employees/$employeeId/profile-documents',
          data: {
            'documentChanges': documentChanges,
            'identityCardExpiryDate': ?identityCardExpiryDate,
          },
          options: Options(validateStatus: (s) => s != null && s < 500),
        );
        if (docRes.statusCode == 200 || docRes.statusCode == 201) {
          return true;
        }
      }

      // 2. Self-service profile correction request
      final corrRes = await _dio.post(
        '/hrm/v1/profile-corrections',
        data: {
          'documentChanges': documentChanges,
          'changes': identityCardExpiryDate != null ? {'identityCardExpiryDate': identityCardExpiryDate} : {},
          'reason': (reason != null && reason.trim().length >= 3) ? reason.trim() : 'svc_hrm.profile_updated_mobile'.tr(),
        },
        options: Options(validateStatus: (s) => s != null && s < 500),
      );

      return corrRes.statusCode == 200 || corrRes.statusCode == 201;
    } catch (e) {
      debugPrint('[HrmAttendanceService] submitProfileDocumentChanges error: $e');
    }
    return false;
  }

  // ==========================================
  // SELF-SERVICE DEPENDENTS (NGƯỜI THÂN CÁ NHÂN)
  // ==========================================
  Future<List<Map<String, dynamic>>> getDependents() async {
    try {
      final res = await _dio.get(
        '/api/hrm/v1/my-dependents',
        options: Options(validateStatus: (status) => status != null && status < 500),
      );
      if (res.statusCode == 200 && res.data != null) {
        final raw = res.data['data'] ?? res.data;
        if (raw is List) {
          return raw.whereType<Map<String, dynamic>>().toList();
        }
      }
    } catch (e) {
      debugPrint('[HrmAttendanceService] getDependents error: $e');
    }
    return [];
  }

  Future<bool> createDependent(Map<String, dynamic> data) async {
    try {
      final res = await _dio.post(
        '/api/hrm/v1/my-dependents',
        data: data,
        options: Options(validateStatus: (status) => status != null && status < 500),
      );
      return res.statusCode == 200 || res.statusCode == 201;
    } catch (e) {
      debugPrint('[HrmAttendanceService] createDependent error: $e');
      return false;
    }
  }

  Future<bool> deleteDependent(String id) async {
    try {
      final res = await _dio.delete(
        '/api/hrm/v1/my-dependents/$id',
        options: Options(validateStatus: (status) => status != null && status < 500),
      );
      return res.statusCode == 200 || res.statusCode == 204;
    } catch (e) {
      debugPrint('[HrmAttendanceService] deleteDependent error: $e');
      return false;
    }
  }

  // ==========================================
  // EMPLOYEE DEPENDENTS (QUẢN LÝ NGƯỜI THÂN THEO NHÂN VIÊN)
  // ==========================================
  Future<List<Map<String, dynamic>>> getEmployeeDependents(String employeeId) async {
    try {
      final res = await _dio.get(
        '/api/hrm/v1/employees/$employeeId/dependents',
        options: Options(validateStatus: (status) => status != null && status < 500),
      );
      if (res.statusCode == 200 && res.data != null) {
        final raw = res.data['data'] ?? res.data;
        if (raw is List) {
          return raw.whereType<Map<String, dynamic>>().toList();
        }
      }
    } catch (e) {
      debugPrint('[HrmAttendanceService] getEmployeeDependents error: $e');
    }
    return [];
  }

  Future<bool> createEmployeeDependent(String employeeId, Map<String, dynamic> data) async {
    try {
      final res = await _dio.post(
        '/api/hrm/v1/employees/$employeeId/dependents',
        data: data,
        options: Options(validateStatus: (status) => status != null && status < 500),
      );
      return res.statusCode == 200 || res.statusCode == 201;
    } catch (e) {
      debugPrint('[HrmAttendanceService] createEmployeeDependent error: $e');
      return false;
    }
  }

  Future<bool> deleteEmployeeDependent(String employeeId, String id) async {
    try {
      final res = await _dio.delete(
        '/api/hrm/v1/employees/$employeeId/dependents/$id',
        options: Options(validateStatus: (status) => status != null && status < 500),
      );
      return res.statusCode == 200 || res.statusCode == 204;
    } catch (e) {
      debugPrint('[HrmAttendanceService] deleteEmployeeDependent error: $e');
      return false;
    }
  }

  // ==========================================
  // EMPLOYEE CONTRACTS (HỢP ĐỒNG LAO ĐỘNG)
  // ==========================================
  Future<List<Map<String, dynamic>>> getEmployeeContracts(String employeeId) async {
    try {
      final res = await _dio.get(
        '/api/hrm/v1/employees/$employeeId/contracts',
        options: Options(validateStatus: (status) => status != null && status < 500),
      );
      if (res.statusCode == 200 && res.data != null) {
        final raw = res.data['data'] ?? res.data;
        if (raw is List) {
          return raw.whereType<Map<String, dynamic>>().toList();
        }
      }
    } catch (e) {
      debugPrint('[HrmAttendanceService] getEmployeeContracts error: $e');
    }
    return [];
  }

  Future<Map<String, dynamic>> createEmployeeDraftContract(String employeeId, Map<String, dynamic> data) async {
    try {
      debugPrint('[HrmAttendanceService] createEmployeeDraftContract employeeId: $employeeId, data: $data');
      final res = await _dio.post(
        '/api/hrm/v1/employees/$employeeId/contracts',
        data: data,
        options: Options(validateStatus: (status) => true),
      );
      debugPrint('[HrmAttendanceService] createEmployeeDraftContract response: ${res.statusCode} ${res.data}');

      if (res.statusCode == 200 || res.statusCode == 201) {
        final resData = res.data is Map ? (res.data['data'] ?? res.data) : null;
        return {
          'success': true,
          'data': resData is Map<String, dynamic> ? resData : data,
        };
      } else {
        String msg = 'svc_hrm.contract_create_failed'.tr(args: {'code': res.statusCode});
        if (res.data is Map) {
          final m = res.data['message'] ?? res.data['error'] ?? res.data['detail'];
          if (m != null) msg = m is List ? m.join(', ') : m.toString();
        } else if (res.data is String && (res.data as String).isNotEmpty) {
          msg = res.data.toString();
        }
        return {'success': false, 'message': msg};
      }
    } catch (e) {
      debugPrint('[HrmAttendanceService] createEmployeeDraftContract exception: $e');
      String msg = e.toString();
      if (e is DioException && e.response?.data != null) {
        final d = e.response!.data;
        if (d is Map) {
          final m = d['message'] ?? d['error'] ?? d['detail'];
          if (m != null) msg = m is List ? m.join(', ') : m.toString();
        } else if (d is String && d.isNotEmpty) {
          msg = d;
        }
      }
      return {'success': false, 'message': msg};
    }
  }

  Future<bool> deleteEmployeeContract(String contractId, {String? expectedUpdatedAt}) async {
    try {
      final res = await _dio.delete(
        '/api/hrm/v1/contracts/$contractId',
        data: expectedUpdatedAt != null ? {'expectedUpdatedAt': expectedUpdatedAt} : null,
        options: Options(validateStatus: (status) => status != null && status < 500),
      );
      return res.statusCode == 200 || res.statusCode == 204;
    } catch (e) {
      debugPrint('[HrmAttendanceService] deleteEmployeeContract error: $e');
      return false;
    }
  }

  /// Ban hành hợp đồng theo chứng từ đã ký (DRAFT -> ACTIVE)
  Future<Map<String, dynamic>> activateEmployeeContract(String contractId, {required String expectedUpdatedAt}) async {
    try {
      final res = await _dio.post(
        '/api/hrm/v1/contracts/$contractId/activate',
        data: {'expectedUpdatedAt': expectedUpdatedAt},
        options: Options(validateStatus: (status) => true),
      );
      if (res.statusCode == 200 || res.statusCode == 201) {
        return {'success': true, 'data': res.data};
      }
      String msg = 'svc_hrm.contract_issue_failed'.tr(args: {'code': res.statusCode});
      if (res.data is Map) {
        final m = res.data['message'] ?? res.data['error'];
        if (m != null) msg = m is List ? m.join(', ') : m.toString();
      }
      return {'success': false, 'message': msg};
    } catch (e) {
      debugPrint('[HrmAttendanceService] activateEmployeeContract error: $e');
      return {'success': false, 'message': e.toString()};
    }
  }

  /// Lập phụ lục / gia hạn từ hợp đồng gốc đang ACTIVE
  Future<Map<String, dynamic>> amendEmployeeContract(String contractId, Map<String, dynamic> data) async {
    try {
      final res = await _dio.post(
        '/api/hrm/v1/contracts/$contractId/amendments',
        data: data,
        options: Options(validateStatus: (status) => true),
      );
      if (res.statusCode == 200 || res.statusCode == 201) {
        return {'success': true, 'data': res.data};
      }
      String msg = 'svc_hrm.appendix_create_failed'.tr(args: {'code': res.statusCode});
      if (res.data is Map) {
        final m = res.data['message'] ?? res.data['error'];
        if (m != null) msg = m is List ? m.join(', ') : m.toString();
      }
      return {'success': false, 'message': msg};
    } catch (e) {
      debugPrint('[HrmAttendanceService] amendEmployeeContract error: $e');
      return {'success': false, 'message': e.toString()};
    }
  }

  /// Ghi nhận chấm dứt hợp đồng ACTIVE
  Future<Map<String, dynamic>> terminateEmployeeContract(String contractId, Map<String, dynamic> data) async {
    try {
      final res = await _dio.post(
        '/api/hrm/v1/contracts/$contractId/terminate',
        data: data,
        options: Options(validateStatus: (status) => true),
      );
      if (res.statusCode == 200 || res.statusCode == 201) {
        return {'success': true, 'data': res.data};
      }
      String msg = 'svc_hrm.termination_failed'.tr(args: {'code': res.statusCode});
      if (res.data is Map) {
        final m = res.data['message'] ?? res.data['error'];
        if (m != null) msg = m is List ? m.join(', ') : m.toString();
      }
      return {'success': false, 'message': msg};
    } catch (e) {
      debugPrint('[HrmAttendanceService] terminateEmployeeContract error: $e');
      return {'success': false, 'message': e.toString()};
    }
  }

  /// Sửa thông tin hợp đồng nháp
  Future<Map<String, dynamic>> updateEmployeeDraftContract(String contractId, Map<String, dynamic> data) async {
    try {
      final res = await _dio.patch(
        '/api/hrm/v1/contracts/$contractId',
        data: data,
        options: Options(validateStatus: (status) => true),
      );
      if (res.statusCode == 200 || res.statusCode == 201) {
        return {'success': true, 'data': res.data};
      }
      String msg = 'svc_hrm.contract_update_failed'.tr(args: {'code': res.statusCode});
      if (res.data is Map) {
        final m = res.data['message'] ?? res.data['error'];
        if (m != null) msg = m is List ? m.join(', ') : m.toString();
      }
      return {'success': false, 'message': msg};
    } catch (e) {
      debugPrint('[HrmAttendanceService] updateEmployeeDraftContract error: $e');
      return {'success': false, 'message': e.toString()};
    }
  }

  /// Lấy tuyến quản lý trực tiếp & lịch sử báo cáo chuẩn Core
  Future<Map<String, dynamic>?> getEmployeeReportingLines(String employeeId) async {
    try {
      final res = await _dio.get(
        '/api/hrm/v1/employees/$employeeId/reporting-lines',
        options: Options(validateStatus: (status) => status != null && status < 500),
      );
      if (res.statusCode == 200 && res.data != null) {
        final data = res.data['data'] ?? res.data;
        if (data is Map<String, dynamic>) {
          return data;
        }
      }
    } catch (e) {
      debugPrint('[HrmAttendanceService] getEmployeeReportingLines error: $e');
    }
    return null;
  }

  /// Lấy quỹ phép & thâm niên theo chính sách HĐLĐ mới
  Future<List<Map<String, dynamic>>> getEmployeeLeaveBalances(String employeeId, {int? year}) async {
    try {
      final query = year != null ? '?year=$year' : '';
      final res = await _dio.get(
        '/api/hrm/v1/employees/$employeeId/leave-balances$query',
        options: Options(validateStatus: (status) => status != null && status < 500),
      );
      if (res.statusCode == 200 && res.data != null) {
        final raw = res.data['data'] ?? res.data;
        if (raw is List) {
          return raw.whereType<Map<String, dynamic>>().toList();
        }
      }
    } catch (e) {
      debugPrint('[HrmAttendanceService] getEmployeeLeaveBalances error: $e');
    }
    return [];
  }

  /// Số ngày nghỉ theo ca của nhân viên cho khoảng từ–đến (GET /requests/time-preview?kind=leave), cùng cách máy chủ tính
  /// khi lưu đơn: `{ totalDays, days: [{ date, quantity }] }`. Lỗi / không có quyền thì trả null.
  Future<Map<String, dynamic>?> getLeaveTimePreview({
    required String employeeId,
    required String leaveTypeId,
    required DateTime fromAt,
    required DateTime toAt,
  }) async {
    String fmt(DateTime d) =>
        '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}'
        'T${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
    try {
      final res = await _dio.get(
        '/hrm/v1/requests/time-preview',
        queryParameters: {
          'kind': 'leave',
          'employeeId': employeeId,
          'leaveTypeId': leaveTypeId,
          'fromAt': fmt(fromAt),
          'toAt': fmt(toAt),
        },
        options: Options(validateStatus: (s) => s != null && s < 500),
      );
      if (res.statusCode == 200 && res.data is Map) {
        final data = (res.data as Map)['data'] ?? res.data;
        if (data is Map) return Map<String, dynamic>.from(data);
      }
    } catch (e) {
      debugPrint('[HrmAttendanceService] getLeaveTimePreview error: $e');
    }
    return null;
  }

  /// Lấy số dư quỹ nghỉ bù khả dụng của nhân viên (khớp 1:1 với compOffApi.availability trên Web)
  Future<Map<String, dynamic>?> getCompOffAvailability(String employeeId, {String? date}) async {
    try {
      final query = <String, dynamic>{'employeeId': employeeId};
      if (date != null && date.isNotEmpty) query['date'] = date;
      final res = await _dio.get('/hrm/v1/comp-off/availability', queryParameters: query);
      if (res.statusCode == 200 && res.data != null) {
        return (res.data['data'] ?? res.data) as Map<String, dynamic>?;
      }
    } catch (e) {
      debugPrint('[HrmAttendanceService] getCompOffAvailability error: $e');
    }
    return null;
  }

  /// Dự đoán phân loại giờ làm thêm / ca đêm và hỏi ngày nghỉ sau ca đêm (khớp 1:1 với Web classifyPreview)
  Future<Map<String, dynamic>?> classifyOtPreview({
    required String employeeId,
    required String fromAt,
    required String toAt,
    String? nextDayRest,
  }) async {
    try {
      final res = await _dio.post(
        '/overtime-comp/classify-preview',
        data: {
          'employeeId': employeeId,
          'fromAt': fromAt,
          'toAt': toAt,
          'nextDayRest': nextDayRest ?? 'NONE',
        },
      );
      if (res.statusCode == 200 && res.data != null) {
        return (res.data['data'] ?? res.data) as Map<String, dynamic>?;
      }
    } catch (e) {
      debugPrint('[HrmAttendanceService] classifyOtPreview error: $e');
    }
    return null;
  }
}

