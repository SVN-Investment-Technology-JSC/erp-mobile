import 'package:flutter/material.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../data/repositories/correspondence_repository_impl.dart';
import '../../../domain/models/correspondence_models.dart';
import '../../../domain/repositories/i_correspondence_repository.dart';
import '../../../utils/correspondence_letter_logic.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

/// Trạng thái chọn người duyệt cho bước sắp tới (web `useStepChoice` + `ChoiceField`):
/// tải ứng viên từ `GET /letters/:id/step-choice`; không cần chọn thì [choice] là null.
class StepChoiceController extends ChangeNotifier {
  final String letterId;
  final ICorrespondenceRepository _repository;

  StepChoiceController({required this.letterId, ICorrespondenceRepository? repository})
      : _repository = repository ?? CorrespondenceRepositoryImpl();

  bool _loading = true;
  StepChoice? _choice;
  String _assignee = '';
  bool _disposed = false;
  int _token = 0;

  bool get loading => _loading;
  StepChoice? get choice => _choice;
  String get assignee => _assignee;

  /// Chặn nút chuyển bước khi đang tải hoặc cần chọn mà chưa chọn.
  bool get blocks => CorrespondenceLetterLogic.choiceBlocks(loading: _loading, choice: _choice, assigneeUserId: _assignee);

  /// Người duyệt đã chọn (rỗng thì null) để gửi kèm thao tác.
  String? get assigneeOrNull => _assignee.isEmpty ? null : _assignee;

  /// [kind]: loại văn bản đang chọn khi văn thư giao (quy trình theo loại văn bản).
  Future<void> load({String? kind}) async {
    final token = ++_token;
    // Lần tải đầu không báo đổi (trạng thái vẫn là "đang tải") để gọi được ngay trong build.
    final changed = !_loading || _choice != null || _assignee.isNotEmpty;
    _loading = true;
    _choice = null;
    _assignee = '';
    if (changed) _notify();
    StepChoice? next;
    try {
      next = await _repository.getStepChoice(letterId, kind: kind);
    } catch (_) {
      // Như web: lỗi khi tải thì coi như không cần chọn, máy chủ vẫn kiểm lại khi chuyển bước.
      next = null;
    }
    if (_disposed || token != _token) return;
    _choice = next;
    _loading = false;
    _notify();
  }

  void select(String userId) {
    _assignee = userId;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// Ô "Người duyệt bước ..." chỉ hiện khi bước sắp tới để người thao tác chọn người duyệt.
class StepChoiceField extends StatelessWidget {
  final StepChoiceController controller;
  final bool enabled;

  const StepChoiceField({super.key, required this.controller, this.enabled = true});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final choice = controller.choice;
        if (controller.loading || choice == null) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text.rich(
                TextSpan(
                  text: 'correspondence.step_choice.label'.tr(args: {'step': choice.stepName}),
                  children: const [TextSpan(text: ' *', style: TextStyle(color: WebPalette.danger500))],
                ),
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: WebPalette.neutral700),
              ),
              const SizedBox(height: 6),
              if (choice.candidates.isEmpty)
                Text(
                  'correspondence.step_choice.empty'.tr(),
                  style: const TextStyle(fontSize: 12, color: WebPalette.warning700Xb45309, height: 1.4),
                )
              else
                DropdownButtonFormField<String>(
                  initialValue: controller.assignee.isEmpty ? null : controller.assignee,
                  isExpanded: true,
                  decoration: InputDecoration(
                    hintText: 'correspondence.step_choice.placeholder'.tr(),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    isDense: true,
                  ),
                  items: [
                    for (final candidate in choice.candidates)
                      DropdownMenuItem(
                        value: candidate.userId,
                        child: Text(
                          candidate.detail == null ? candidate.name : '${candidate.name} · ${candidate.detail}',
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                  ],
                  onChanged: enabled ? (value) => controller.select(value ?? '') : null,
                ),
            ],
          ),
        );
      },
    );
  }
}
