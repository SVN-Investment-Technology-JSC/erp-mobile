/// Ứng viên cho bước duyệt sắp bắt đầu khi bước đó để người thao tác chọn người duyệt
/// (luật "chọn trong nhóm" của quy trình). Khớp `StepChoice` của contracts-correspondence;
/// máy chủ trả `{choice: null}` khi không cần chọn.
class StepChoiceCandidate {
  final String userId;
  final String name;
  final String? detail;

  const StepChoiceCandidate({required this.userId, required this.name, this.detail});

  factory StepChoiceCandidate.fromJson(Map<String, dynamic> json) {
    final detail = json['detail']?.toString();
    return StepChoiceCandidate(
      userId: json['userId']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      detail: (detail == null || detail.isEmpty) ? null : detail,
    );
  }
}

class StepChoice {
  final String stepName;
  final List<StepChoiceCandidate> candidates;

  const StepChoice({required this.stepName, this.candidates = const []});

  /// Đọc thân phản hồi `GET /letters/:id/step-choice` (`{choice: StepChoice | null}`).
  static StepChoice? fromResponse(dynamic data) {
    if (data is! Map) return null;
    final raw = data['choice'];
    if (raw is! Map) return null;
    final rawCandidates = raw['candidates'] is List ? raw['candidates'] as List : const [];
    return StepChoice(
      stepName: raw['stepName']?.toString() ?? '',
      candidates: rawCandidates
          .whereType<Map>()
          .map((item) => StepChoiceCandidate.fromJson(Map<String, dynamic>.from(item)))
          .where((item) => item.userId.isNotEmpty)
          .toList(),
    );
  }
}
