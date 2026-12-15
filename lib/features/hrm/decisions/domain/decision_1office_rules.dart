import '../../../../core/utils/money_input_formatter.dart';

/// Luật lập quyết định chuẩn 1Office (khen thưởng, kỷ luật, tiếp nhận, chấm dứt HĐLĐ), chép từ web
/// `personnel-decision-rules.ts` (validateDecisionForm, buildDecisionPayload) và máy chủ
/// `domain/personnel-decision.ts` (decisionShapeErrors). Thuần Dart để kiểm thử không cần giao diện.

/// Các loại quyết định chuẩn 1Office mobile lập được.
const kDecision1OfficeTypes = ['REWARD', 'DISCIPLINE', 'RECEPTION', 'TERMINATION'];

/// Hình thức khen thưởng (web `HRM_REWARD_FORM_LABELS`).
const kRewardFormLabels = {
  'CASH': 'Tiền mặt',
  'CERTIFICATE': 'Bằng khen, giấy khen',
  'GIFT': 'Quà tặng',
  'TRAINING': 'Khoá đào tạo',
};

/// Hình thức kỷ luật (web `HRM_DISCIPLINE_FORM_LABELS`).
const kDisciplineFormLabels = {
  'REPRIMAND': 'Khiển trách',
  'SALARY_RAISE_DELAY': 'Kéo dài thời hạn nâng lương',
  'DEMOTION': 'Cách chức',
  'FINE': 'Phạt tiền, bồi thường',
  'DISMISSAL': 'Sa thải',
};

/// Kiểu chấm dứt HĐLĐ (web `HRM_TERMINATION_KIND_LABELS`).
const kTerminationKindLabels = {
  'RESIGNATION': 'Người lao động xin nghỉ',
  'MUTUAL': 'Hai bên thoả thuận',
  'CONTRACT_EXPIRY': 'Hết hạn hợp đồng',
  'DISMISSAL': 'Sa thải, đơn phương chấm dứt',
  'OTHER': 'Lý do khác',
};

/// Số người tối đa trong một quyết định khen thưởng / kỷ luật (máy chủ `MAX_DECISION_MEMBERS`).
const kMaxDecisionMembers = 500;
const double _kMaxMoney = 1e12;

bool isMemberDecisionType(String type) => type == 'REWARD' || type == 'DISCIPLINE';

/// Loại phải lập để duyệt và áp dụng (không chỉ ghi nhận được).
bool decisionRequiresApply(String type) => type == 'SALARY_ADJUST' || type == 'TERMINATION';

/// Hình thức chọn được theo loại.
Map<String, String> decisionFormLabelsOf(String type) => switch (type) {
      'REWARD' => kRewardFormLabels,
      'DISCIPLINE' => kDisciplineFormLabels,
      'TERMINATION' => kTerminationKindLabels,
      _ => const {},
    };

/// Hình thức có tiền: khen thưởng tiền mặt, phạt tiền / bồi thường.
bool decisionFormHasMoney(String type, String form) =>
    (type == 'REWARD' && form == 'CASH') || (type == 'DISCIPLINE' && form == 'FINE');

/// Hình thức mặc định khi chọn loại (web `changeType`): người không xem được lương không chọn được hình thức có tiền.
String defaultDecisionForm(String type, {required bool seesSalary}) => switch (type) {
      'REWARD' => seesSalary ? 'CASH' : 'CERTIFICATE',
      'DISCIPLINE' => 'REPRIMAND',
      'TERMINATION' => 'RESIGNATION',
      _ => '',
    };

/// Nhãn cách thanh toán tiền thưởng / phạt.
String decisionPayrollModeLabel(String type, String mode) {
  if (mode == 'PAYROLL') return type == 'DISCIPLINE' ? 'Trừ vào kỳ lương' : 'Cộng vào kỳ lương';
  return type == 'DISCIPLINE' ? 'Đã thu ngoài lương' : 'Đã chi ngoài lương';
}

/// Một người trên form khen thưởng / kỷ luật: [amountText] trống = theo mức chung.
class DecisionMemberDraft {
  final String employeeId;
  final String amountText;
  const DecisionMemberDraft(this.employeeId, [this.amountText = '']);

  DecisionMemberDraft withAmount(String text) => DecisionMemberDraft(employeeId, text);
}

/// Trạng thái form của bốn loại quyết định chuẩn 1Office.
class Decision1OfficeDraft {
  final String type;

  /// Nhân viên (tiếp nhận, chấm dứt HĐLĐ).
  final String employeeId;

  /// Người được khen thưởng / bị kỷ luật.
  final List<DecisionMemberDraft> members;

  /// Mức chung áp cho mọi người chưa nhập số riêng.
  final String commonAmountText;

  /// Hình thức khen thưởng / kỷ luật hoặc kiểu chấm dứt HĐLĐ.
  final String decisionForm;

  /// `PAYROLL` (vào kỳ lương) | `PAID` (đã thanh toán ngoài lương).
  final String payrollMode;

  /// `RECORD` (chỉ ghi nhận) | `APPLY` (chờ duyệt rồi áp dụng).
  final String mode;

  /// Ngày hiệu lực `YYYY-MM-DD`.
  final String effectiveDate;
  final String reason;

  /// Chức danh tiếp nhận vào.
  final String toPositionNodeId;

  /// Tiếp nhận có đổi lương.
  final bool salaryChanged;
  final String toBaseSalaryText;

  const Decision1OfficeDraft({
    required this.type,
    this.employeeId = '',
    this.members = const [],
    this.commonAmountText = '',
    this.decisionForm = '',
    this.payrollMode = 'PAYROLL',
    this.mode = 'RECORD',
    this.effectiveDate = '',
    this.reason = '',
    this.toPositionNodeId = '',
    this.salaryChanged = false,
    this.toBaseSalaryText = '',
  });

  bool get isMember => isMemberDecisionType(type);
  bool get hasMoney => isMember && decisionFormHasMoney(type, decisionForm);
}

/// Số tiền của một người: số riêng nếu có, không thì mức chung; null khi không có tiền, NaN khi gõ sai.
double? decisionMemberAmount(Decision1OfficeDraft d, DecisionMemberDraft m) {
  final raw = m.amountText.trim().isNotEmpty ? m.amountText : d.commonAmountText;
  if (raw.trim().isEmpty) return null;
  return tryParseMoney(raw) ?? double.nan;
}

/// Tổng tiền khen thưởng / kỷ luật trên form.
double decisionMembersTotal(Decision1OfficeDraft d) => d.members.fold<double>(0, (sum, m) {
      final a = decisionMemberAmount(d, m);
      return sum + (a == null || a.isNaN ? 0 : a);
    });

bool _validMoney(double? v) => v != null && v.isFinite && v >= 0 && v <= _kMaxMoney;

/// Lỗi của form (rỗng là hợp lệ), cùng thứ tự và lời như web, thêm các luật máy chủ để không gửi lên rồi mới báo.
/// [hasAccount]: nhân viên đã liên kết tài khoản (chỉ xét khi tiếp nhận có áp dụng); null là chưa biết.
List<String> validateDecision1Office(Decision1OfficeDraft d, {bool? hasAccount}) {
  final errors = <String>[];
  if (d.isMember) {
    if (d.members.isEmpty) errors.add(d.type == 'REWARD' ? 'Chọn người được khen thưởng.' : 'Chọn người bị kỷ luật.');
    if (d.members.length > kMaxDecisionMembers) errors.add('Một quyết định tối đa $kMaxDecisionMembers người.');
    if (d.members.map((m) => m.employeeId).toSet().length != d.members.length) {
      errors.add('Một người chỉ có một dòng trong quyết định.');
    }
    if (d.decisionForm.isEmpty) {
      errors.add('Chọn hình thức.');
    } else if (!decisionFormLabelsOf(d.type).containsKey(d.decisionForm)) {
      errors.add('Hình thức không hợp lệ.');
    }
    if (d.hasMoney) {
      final amounts = d.members.map((m) => decisionMemberAmount(d, m)).toList();
      if (amounts.any((a) => a != null && !_validMoney(a))) errors.add('Số tiền không hợp lệ.');
      if (d.payrollMode == 'PAYROLL' && amounts.any((a) => a == null || a.isNaN || a <= 0)) {
        errors.add('Nhập số tiền cho từng người (hoặc mức chung).');
      }
      if (d.payrollMode == 'PAYROLL' && d.mode != 'APPLY') errors.add('Tiền vào kỳ lương phải lập để duyệt và áp dụng.');
    }
  } else if (d.employeeId.isEmpty) {
    errors.add('Chọn nhân viên.');
  }
  if (d.effectiveDate.isEmpty) errors.add('Nhập ngày hiệu lực.');
  if (d.reason.trim().isEmpty) errors.add('Nhập lý do / căn cứ.');
  if (d.type == 'RECEPTION') {
    if (d.toPositionNodeId.isEmpty) errors.add('Chọn chức danh mới.');
    if (d.mode == 'APPLY' && hasAccount == false) {
      errors.add('Nhân viên chưa liên kết tài khoản, không thể bổ nhiệm vào chức danh ở Core.');
    }
    if (d.salaryChanged) {
      final base = tryParseMoney(d.toBaseSalaryText);
      if (base == null || !base.isFinite || base <= 0 || base > _kMaxMoney) errors.add('Nhập lương cơ bản hợp lệ.');
    }
  }
  if (d.type == 'TERMINATION') {
    if (d.mode != 'APPLY') errors.add('Chấm dứt HĐLĐ phải lập để duyệt và áp dụng.');
    if (d.decisionForm.isNotEmpty && !kTerminationKindLabels.containsKey(d.decisionForm)) {
      errors.add('Kiểu chấm dứt hợp đồng không hợp lệ.');
    }
  }
  if (!d.isMember && !kDecision1OfficeTypes.contains(d.type)) errors.add('Loại quyết định không hợp lệ.');
  return errors;
}

/// Thân yêu cầu `POST /hrm/v1/personnel-decisions` (web `buildDecisionPayload`). [withSalary] false: người lập không
/// xem được lương, không gửi phần lương / cách thanh toán để máy chủ giữ nguyên.
Map<String, dynamic> buildDecision1OfficePayload(Decision1OfficeDraft d, {required bool withSalary}) {
  final members = d.isMember;
  final money = d.hasMoney;
  return {
    'decisionType': d.type,
    'employeeId': members ? (d.members.isEmpty ? '' : d.members.first.employeeId) : d.employeeId,
    if (members)
      'members': [
        for (final m in d.members) {'employeeId': m.employeeId, 'amount': money ? decisionMemberAmount(d, m) : null},
      ],
    if (members || d.type == 'TERMINATION') 'decisionForm': d.decisionForm.isEmpty ? null : d.decisionForm,
    if (members && withSalary) 'payrollMode': money ? d.payrollMode : null,
    'effectiveDate': d.effectiveDate,
    'reason': d.reason.trim(),
    'mode': d.mode,
    'toPositionNodeId': d.type == 'RECEPTION' && d.toPositionNodeId.isNotEmpty ? d.toPositionNodeId : null,
    if (withSalary && d.type == 'RECEPTION') ...{
      'salaryChanged': d.salaryChanged,
      'toBaseSalary': d.salaryChanged ? tryParseMoney(d.toBaseSalaryText) : null,
    },
  };
}

/// Thân yêu cầu `PATCH /hrm/v1/personnel-decisions/:id` (bỏ loại, nhân viên chính, cách lưu như web).
Map<String, dynamic> buildDecision1OfficeUpdate(Decision1OfficeDraft d, {required bool withSalary, required int version}) {
  final body = buildDecision1OfficePayload(d, withSalary: withSalary)
    ..remove('decisionType')
    ..remove('employeeId')
    ..remove('mode');
  return {...body, 'version': version};
}
