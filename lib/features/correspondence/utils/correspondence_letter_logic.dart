import '../domain/models/correspondence_models.dart';

/// Logic thuần (không phụ thuộc giao diện) dùng chung cho màn chi tiết công văn,
/// viết theo đúng `correspondence-api.ts` / `correspondence.model.ts` của web.
class CorrespondenceLetterLogic {
  CorrespondenceLetterLogic._();

  static const Map<String, String> _extensionTypes = {
    'pdf': 'application/pdf',
    'doc': 'application/msword',
    'docx': 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'xls': 'application/vnd.ms-excel',
    'xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    'ppt': 'application/vnd.ms-powerpoint',
    'pptx': 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
    'csv': 'text/csv',
    'txt': 'text/plain',
    'md': 'text/markdown',
    'json': 'application/json',
    'xml': 'application/xml',
    // Trình duyệt tự nhận ảnh; trên app phải đoán theo đuôi.
    'png': 'image/png',
    'jpg': 'image/jpeg',
    'jpeg': 'image/jpeg',
    'gif': 'image/gif',
    'webp': 'image/webp',
    'zip': 'application/zip',
  };

  /// Kiểu nội dung theo đuôi tệp như `contentTypeOf` của web; không nhận ra thì tệp nhị phân.
  static String contentTypeOf(String fileName) {
    final dot = fileName.lastIndexOf('.');
    if (dot < 0 || dot == fileName.length - 1) return 'application/octet-stream';
    final extension = fileName.substring(dot + 1).toLowerCase();
    return _extensionTypes[extension] ?? 'application/octet-stream';
  }

  /// Ô kế tiếp ô đang làm trên thanh tiến trình; không còn bước giữa (ô cuối, huỷ) thì null.
  /// Lúc văn thư tiếp nhận, máy chủ dựng thanh tiến trình theo quy trình sẽ áp dụng nên ô kế tiếp
  /// chính là bước đầu của quy trình (như `upcomingStep` của web khi chưa đổi loại văn bản).
  static FlowNode? upcomingNode(List<FlowNode> flow) {
    final at = flow.indexWhere((node) => node.state == 'current');
    if (at < 0 || at + 1 >= flow.length) return null;
    final next = flow[at + 1];
    if (next.kind == 'start' || next.kind == 'end' || next.kind == 'revoke') return null;
    return next;
  }

  /// Văn thư giao: chỉ chọn phòng ban khi bước kế tiếp là "Phòng ban xử lý" (web `needsUnits`).
  /// Không đọc được thanh tiến trình thì giữ cách cũ (luôn chọn phòng ban).
  static bool dispatchNeedsUnits(LetterDetail letter) {
    final at = letter.flow.indexWhere((node) => node.state == 'current');
    if (at < 0 || at + 1 >= letter.flow.length) return true;
    return upcomingNode(letter.flow)?.kind == 'process';
  }

  /// Phòng còn phải gửi kết quả để chọn khi đôn đốc (web `RemindDialog`): chỉ ở bước phòng ban,
  /// bỏ phòng nhận để biết và phòng chủ trì đang chờ phối hợp.
  static List<LetterAssignment> remindableAssignments(LetterDetail letter) {
    if (letter.stage != 'processing') return const [];
    return letter.assignments
        .where((item) => item.status == 'pending' && item.role != 'info' && item.waitingFor.isEmpty)
        .toList();
  }

  /// Thân `POST /letters/:id/remind`.
  static Map<String, dynamic> remindPayload({
    required String reason,
    required String note,
    List<String> assignmentIds = const [],
  }) {
    return {
      'reason': reason,
      'note': note.trim(),
      if (assignmentIds.isNotEmpty) 'assignmentIds': assignmentIds,
    };
  }

  /// Phân loại sơ bộ khi tiếp nhận (web `intakeCheckPayload`): ô trống là xoá giá trị khi sửa.
  /// Dấu niêm phong chỉ có nghĩa với văn bản mật.
  static Map<String, dynamic> intakeCheckPayload({
    required String envelopeStatus,
    required bool sealed,
    required bool restricted,
    required String pageCount,
    required String copyCount,
    required String addressedTo,
    required String addressedUserId,
  }) {
    int? count(String text) => text.trim().isEmpty ? null : int.tryParse(text.trim());
    return {
      'envelopeStatus': envelopeStatus,
      'sealed': restricted ? sealed : false,
      'pageCount': count(pageCount),
      'copyCount': count(copyCount),
      'addressedTo': addressedTo.trim().isEmpty ? null : addressedTo.trim(),
      'addressedUserId': addressedUserId.isEmpty ? null : addressedUserId,
    };
  }

  /// Thân `PATCH /letters/:id` như `EditLetterDialog` của web: công văn đến sửa thông tin vào sổ
  /// (kèm phân loại sơ bộ [intake]), công văn đi sửa trích yếu, nơi nhận, hạn và danh nghĩa gửi.
  static Map<String, dynamic> editPayload({
    required bool incoming,
    required String subject,
    required String dueOn,
    String senderOrg = '',
    String senderRef = '',
    String senderDate = '',
    String receivedOn = '',
    String recipient = '',
    String sentAs = 'unit',
    Map<String, dynamic>? intake,
  }) {
    if (incoming) {
      return {
        'senderOrg': senderOrg.trim(),
        'senderRef': senderRef.trim(),
        'senderDate': senderDate,
        'subject': subject.trim(),
        'receivedOn': receivedOn,
        'dueOn': dueOn,
        ...?intake,
      };
    }
    return {
      'subject': subject.trim(),
      'recipient': recipient.trim(),
      'dueOn': dueOn,
      'sentAs': sentAs,
    };
  }

  /// Gắn người duyệt đã chọn vào thân yêu cầu chuyển bước. Bước duyệt dùng `nextAssigneeUserId`,
  /// các thao tác khác (giao, gửi văn thư, chuyển bước) dùng `assigneeUserId`.
  static Map<String, dynamic> withAssignee(
    Map<String, dynamic> body,
    String? assigneeUserId, {
    bool approve = false,
  }) {
    if (assigneeUserId == null || assigneeUserId.isEmpty) return body;
    return {...body, approve ? 'nextAssigneeUserId' : 'assigneeUserId': assigneeUserId};
  }

  /// Còn chặn nút chuyển bước vì chưa chọn người duyệt: đang tải ứng viên, hoặc cần chọn mà chưa chọn.
  static bool choiceBlocks({required bool loading, StepChoice? choice, String? assigneeUserId}) {
    if (loading) return true;
    return choice != null && (assigneeUserId == null || assigneeUserId.isEmpty);
  }
}
