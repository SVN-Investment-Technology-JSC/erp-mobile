import 'crm_json.dart';

/// Tình trạng duyệt của hợp đồng, đơn bán theo Quy trình duyệt của Kinh doanh (contracts `ObjectApprovalInfo`).
class CrmObjectApproval {
  /// Có luồng duyệt Hoạt động: Xác nhận phải chờ duyệt xong.
  final bool required;

  /// NONE | PENDING | APPROVED | REJECTED.
  final String status;
  final String? flowName;
  final String? reason;
  final String? instanceId;
  final String? instanceCode;

  /// Máy chủ tính: đúng quyền ghi, đang Nháp, có luồng, chưa chờ hay đã duyệt.
  final bool canSubmit;

  const CrmObjectApproval({
    required this.required,
    required this.status,
    this.flowName,
    this.reason,
    this.instanceId,
    this.instanceCode,
    required this.canSubmit,
  });

  factory CrmObjectApproval.fromJson(Map<String, dynamic> json) => CrmObjectApproval(
        required: CrmJson.boolean(json['required']),
        status: CrmJson.str(json['status']),
        flowName: CrmJson.strOrNull(json['flowName']),
        reason: CrmJson.strOrNull(json['reason']),
        instanceId: CrmJson.strOrNull(json['instanceId']),
        instanceCode: CrmJson.strOrNull(json['instanceCode']),
        canSubmit: CrmJson.boolean(json['canSubmit']),
      );

  bool get pending => status == 'PENDING';
  bool get approved => status == 'APPROVED';
  bool get rejected => status == 'REJECTED';

  /// Xác nhận bị chặn: đang chờ duyệt, hoặc có luồng Hoạt động mà chưa duyệt xong.
  bool get blocksConfirm => pending || (required && !approved);
}
