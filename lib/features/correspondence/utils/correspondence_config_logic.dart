import '../domain/models/correspondence_models.dart';

/// Logic thuần của màn Cấu hình Văn thư (quản trị): mẫu số, ký hiệu viết tắt, bước quy trình. Khớp
/// `contracts-correspondence.ts` (`numberFormatError`, `formatLetterNumber`, `abbreviate`) và
/// `config-view.tsx` (`blankStep`, `starterSteps`, `ruleFor`, giao phòng ban xử lý, đổi loại bước).
class CorrespondenceConfigLogic {
  const CorrespondenceConfigLogic._();

  /// Tên các loại bước.
  static const List<String> stepTypes = ['process', 'check', 'approve'];
  static const int maxWorkflowSteps = 30;

  /// Các phần chèn được vào mẫu số.
  static const List<({String token, String label})> numberTokens = [
    (token: '{so}', label: 'Số thứ tự trong sổ (dưới 10 thêm số 0)'),
    (token: '{nam}', label: 'Năm'),
    (token: '{loai}', label: 'Ký hiệu loại văn bản (QĐ, TB, CV…)'),
    (token: '{coquan}', label: 'Ký hiệu cơ quan'),
    (token: '{donvi}', label: 'Ký hiệu đơn vị soạn thảo'),
  ];

  /// Mẫu số hợp lệ: có `{so}`, chỉ dùng các phần cho phép, tối đa 80 ký tự. Trả thông báo lỗi hoặc null.
  static String? numberFormatError(String format) {
    final value = format.trim();
    if (value.isEmpty) return 'Nhập mẫu số.';
    if (value.length > 80) return 'Mẫu số tối đa 80 ký tự.';
    if (!value.contains('{so}')) return 'Mẫu số phải có {so} (số thứ tự).';
    final known = numberTokens.map((t) => t.token).toSet();
    final unknown = RegExp(r'\{[^}]*\}').allMatches(value).map((m) => m.group(0)!).where((t) => !known.contains(t)).toList();
    if (unknown.isNotEmpty) return 'Mẫu số có phần không hiểu: ${unknown.join(', ')}.';
    return null;
  }

  /// Số văn bản theo mẫu, ví dụ `{so}/{loai}-{coquan}` → `05/QĐ-SVN`; phần trống thì bỏ luôn dấu nối thừa.
  static String formatLetterNumber(String format, {required int seq, required int year, String type = '', String org = '', String unit = ''}) {
    final values = <String, String>{
      '{so}': seq < 10 ? '0$seq' : '$seq',
      '{nam}': '$year',
      '{loai}': type,
      '{coquan}': org,
      '{donvi}': unit,
    };
    var filled = format.replaceAllMapped(RegExp(r'\{(so|nam|loai|coquan|donvi)\}'), (m) => values[m.group(0)!] ?? '');
    filled = filled.replaceAllMapped(RegExp(r'([-/.])[-/.]+'), (m) => m.group(1)!);
    filled = filled.replaceAll(RegExp(r'^[-/.]+|[-/.]+$'), '');
    return filled.trim();
  }

  /// Chữ cái đầu viết hoa của các từ: "Quyết định" → "QĐ"; tên đơn vị bỏ chữ "Phòng", "Ban" ở đầu khi [stripUnitPrefix].
  static String abbreviate(String name, {bool stripUnitPrefix = false}) {
    final words = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    final strip = stripUnitPrefix && words.length > 1 && RegExp(r'^(phòng|ban)$', caseSensitive: false).hasMatch(words.first);
    final body = strip ? words.skip(1) : words;
    return body.map((w) => w.substring(0, 1).toUpperCase()).join();
  }

  /// Mẫu số gợi ý khi thêm sổ mới.
  static String defaultNumberFormat(String direction) => direction == 'incoming' ? '{so}/CVĐ' : '{so}/{loai}-{coquan}';

  /// Mã danh mục hợp lệ: chữ thường, số, gạch ngang, tối đa 40 ký tự (như ô nhập của web).
  static String normalizeCode(String input) => input.toLowerCase().replaceAll(RegExp(r'\s+'), '-');

  // ------------------------------------------------------------ quy trình

  static String stepTypeLabel(String type) {
    switch (type) {
      case 'process':
        return 'Phòng ban xử lý';
      case 'check':
        return 'Văn thư kiểm tra';
      default:
        return 'Lãnh đạo duyệt / chỉ đạo';
    }
  }

  static const Map<String, String> approverRuleLabels = {
    'choose': 'Người trình chọn trong một nhóm',
    'users': 'Người được chỉ định',
    'positions': 'Người giữ chức danh',
    'unit_heads': 'Trưởng đơn vị',
    'handling_unit_heads': 'Trưởng phòng ban xử lý / soạn thảo',
  };

  /// Các kiểu người làm ô cuối (bỏ người trình chọn).
  static const List<String> endRuleTypes = ['users', 'positions', 'unit_heads', 'handling_unit_heads'];

  static String _stepKey(int index) => 'step-${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}-$index';

  /// Bước mới theo loại; bước duyệt mặc định "người trình chọn trong lãnh đạo".
  static Map<String, dynamic> blankStep(String type, int index) {
    final key = _stepKey(index);
    if (type != 'approve') return {'key': key, 'name': stepTypeLabel(type), 'type': type};
    return {
      'key': key,
      'name': index == 0 ? 'Trưởng phòng duyệt' : 'Lãnh đạo duyệt',
      'type': 'approve',
      'approver': {'type': 'choose', 'pool': 'leaders'},
    };
  }

  /// Quy trình mới: theo đúng luồng quen thuộc của từng hướng, sửa thêm tuỳ ý.
  static List<Map<String, dynamic>> starterSteps(String direction) {
    if (direction == 'incoming') {
      return [
        blankStep('process', 0),
        {...blankStep('approve', 1), 'name': 'Trưởng phòng kiểm tra', 'approver': {'type': 'handling_unit_heads'}},
        blankStep('approve', 2),
      ];
    }
    return [
      blankStep('check', 0),
      {...blankStep('approve', 1), 'name': 'Trưởng phòng soạn thảo duyệt', 'approver': {'type': 'handling_unit_heads'}},
      blankStep('approve', 2),
    ];
  }

  /// Luật người duyệt mới khi đổi kiểu (giữ nguyên nếu cùng kiểu).
  static Map<String, dynamic> ruleFor(String type, Map<String, dynamic> current) {
    if (type == current['type']) return current;
    switch (type) {
      case 'choose':
        return {'type': 'choose', 'pool': 'leaders'};
      case 'users':
        return {'type': 'users', 'userIds': <String>[]};
      case 'positions':
        return {'type': 'positions', 'positionIds': <String>[]};
      case 'unit_heads':
        return {'type': 'unit_heads', 'unitIds': <String>[]};
      default:
        return {'type': 'handling_unit_heads'};
    }
  }

  /// Đổi loại một bước: tên đang là tên mặc định của loại cũ thì đổi theo loại mới, tên tự đặt thì giữ.
  static Map<String, dynamic> changeStepType(Map<String, dynamic> step, String type, int index) {
    final oldType = (step['type'] ?? 'approve').toString();
    if (oldType == type) return step;
    final fresh = blankStep(type, index);
    final name = (step['name'] ?? '').toString();
    final defaultName = name.isEmpty || stepTypes.any((t) => stepTypeLabel(t) == name);
    return {
      ...fresh,
      'key': step['key'],
      'name': defaultName ? fresh['name'] : name,
      if (step['dueDays'] != null) 'dueDays': step['dueDays'],
    };
  }

  /// Có bước phòng ban xử lý liền sau bước [index] (ô đầu là -1): người làm bước đó chọn phòng ban.
  static bool assignsNext(List<Map<String, dynamic>> steps, int index) {
    final at = index + 1;
    return at >= 0 && at < steps.length && steps[at]['type'] == 'process';
  }

  /// Tick là tự chèn bước phòng ban xử lý liền sau, bỏ tick là bỏ bước đó.
  static List<Map<String, dynamic>> setAssignsNext(List<Map<String, dynamic>> steps, int index, bool on) {
    final next = [...steps];
    final at = index + 1;
    final isProcess = at < next.length && next[at]['type'] == 'process';
    if (on && !isProcess && next.length < maxWorkflowSteps) {
      next.insert(at, blankStep('process', at));
    } else if (!on && isProcess) {
      next.removeAt(at);
    }
    return next;
  }

  /// Nhãn các ô của quy trình: ô đầu, các bước ở giữa, ô cuối.
  static List<String> flowLabels({
    required String direction,
    String startName = '',
    String endName = '',
    required List<Map<String, dynamic>> steps,
  }) {
    final start = startName.trim().isNotEmpty ? startName.trim() : (direction == 'incoming' ? 'Văn thư tiếp nhận' : 'Phòng ban soạn thảo');
    final end = endName.trim().isNotEmpty ? endName.trim() : (direction == 'incoming' ? 'Văn thư hoàn tất, lưu trữ' : 'Văn thư ban hành, lưu trữ');
    return [
      start,
      for (final s in steps) ((s['name'] ?? '').toString().trim().isNotEmpty ? s['name'].toString().trim() : stepTypeLabel((s['type'] ?? 'approve').toString())),
      end,
    ];
  }

  /// Bước chỉ đạo (bút phê) mà phía sau chưa có bước phòng ban xử lý: phòng được giao sẽ không phải xử lý gì.
  static bool directsWithoutProcess(List<Map<String, dynamic>> steps, int index) {
    final step = steps[index];
    if (step['directs'] != true) return false;
    return !steps.skip(index + 1).any((s) => (s['type'] ?? 'approve') == 'process');
  }

  /// Thân `POST/PUT /workflows` từ bản nháp (web `saveWorkflow` ở `WorkflowDialog`).
  static Map<String, dynamic> workflowBody(Map<String, dynamic> form, String direction) {
    final autoEnd = form['autoEnd'] == true;
    final conditions = (form['conditions'] as Map?)?.cast<String, dynamic>() ?? const <String, dynamic>{};
    final hasConditions = ['kinds', 'urgency', 'confidentiality'].any((k) => (conditions[k] as List?)?.isNotEmpty == true);
    final description = (form['description'] ?? '').toString();
    final startName = (form['startName'] ?? '').toString().trim();
    final endName = (form['endName'] ?? '').toString().trim();
    return {
      'name': (form['name'] ?? '').toString().trim(),
      if (description.isNotEmpty) 'description': description,
      'direction': direction,
      'isActive': form['isActive'] != false,
      'isDefault': form['isDefault'] == true,
      if (startName.isNotEmpty) 'startName': startName,
      if (endName.isNotEmpty) 'endName': endName,
      'autoStart': form['autoStart'] == true,
      'endActor': autoEnd ? null : form['endActor'],
      'autoEnd': autoEnd,
      'archive': form['archive'] != false,
      'steps': form['steps'],
      'conditions': hasConditions ? conditions : null,
    };
  }

  /// Điều kiện của một bước hoặc quy trình dạng văn bản: "Độ khẩn: Hoả tốc; Độ mật: Mật, Tối mật".
  static String conditionText(Map<String, dynamic>? condition, List<CatalogItem> catalog) {
    if (condition == null) return '';
    const fields = [('kinds', 'letter_type', 'Loại văn bản'), ('urgency', 'urgency', 'Độ khẩn'), ('confidentiality', 'confidentiality', 'Độ mật')];
    final parts = <String>[];
    for (final (field, kind, label) in fields) {
      final codes = (condition[field] as List?)?.map((e) => e.toString()).toList() ?? const <String>[];
      if (codes.isEmpty) continue;
      final names = codes.map((code) => catalog.where((c) => c.kind == kind && c.code == code).firstOrNull?.name ?? code);
      parts.add('$label: ${names.join(', ')}');
    }
    return parts.join('; ');
  }
}
