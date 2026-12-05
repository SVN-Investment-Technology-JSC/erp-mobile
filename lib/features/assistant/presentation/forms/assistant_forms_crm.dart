import 'package:flutter/material.dart';
import '../../../../core/i18n/app_i18n.dart';
import '../../../crm/domain/activities/crm_activity_models.dart';
import '../../../crm/domain/crm_capabilities.dart';
import '../../../crm/presentation/activities/crm_activity_form_sheets.dart';
import '../../../crm/presentation/leads/sheets/crm_lead_sheets.dart';
import '../../../crm/presentation/quotes/crm_new_quote_screen.dart';
import '../../../crm/presentation/utils/crm_scope.dart';
import 'assistant_form_registry.dart';

// Form tạo của Bán hàng mà Trợ lý Savina mở với bản nháp (web `crm-assistant-form.tsx`): thêm lead, thêm hoạt động chăm
// sóc khách, lập báo giá. Form và API là của chính phân hệ; người dùng xem lại rồi lưu như khi tự nhập. Bản nháp chưa được
// tin: ô sai kiểu bị bỏ, mã người không có thật thì để form giữ mặc định (chính người dùng).

final _uuid = RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$', caseSensitive: false);

String? _text(dynamic value) => value is String && value.trim().isNotEmpty ? value.trim() : null;

/// Chỉ giữ ô chữ; `ownerUserId`, `assigneeUserId` phải là người có thật trong danh bạ CRM (web `formDraft`).
Map<String, dynamic> crmAssistantFormDraft(Map<String, dynamic> draft, Set<String> personIds) {
  final out = <String, dynamic>{};
  draft.forEach((name, value) {
    if (value is! String) return;
    if (name == 'ownerUserId' || name == 'assigneeUserId') {
      if (personIds.contains(value)) out[name] = value;
    } else {
      out[name] = value;
    }
  });
  // Sửa tiếp sang thẳng một khách: bỏ dự án đang chọn, vì khách lấy theo dự án.
  if (out['customerId'] != null && out['opportunityId'] == null) out['opportunityId'] = '';
  return out;
}

/// Không mở được form thì báo về card, không để người dùng nhập rồi mới bị chặn lúc lưu (null là mở được).
Future<AssistantFormResult?> _blocked(bool Function(CrmCapabilities caps) canWrite) async {
  final status = await CrmScope.instance.ensureStatus();
  if (status == null) return AssistantFormResult('unavailable', message: 'crm.assistant.load_failed'.tr());
  if (!status.tablesReady) return AssistantFormResult('unavailable', message: 'crm.assistant.not_ready'.tr());
  final caps = status.capabilities;
  if (caps.isTenantAdmin || canWrite(caps)) return null;
  return AssistantFormResult('unavailable', message: 'crm.assistant.no_permission'.tr());
}

/// Danh bạ người nạp nền; chờ ngắn để lọc được mã người của bản nháp.
Future<Map<String, dynamic>> _cleanDraft(Map<String, dynamic> draft) async {
  CrmScope.instance.ensureDirectory();
  for (var i = 0; i < 10 && CrmScope.instance.people.value.isEmpty; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 150));
  }
  final people = CrmScope.instance.people.value.map((p) => p.userId).toSet();
  return crmAssistantFormDraft(draft, people);
}

Future<AssistantFormResult> openAssistantLeadForm(BuildContext context, Map<String, dynamic> draft, String? variant) async {
  final blocked = await _blocked((caps) => caps.canWriteOpportunity);
  if (blocked != null) return blocked;
  final clean = await _cleanDraft(draft);
  if (!context.mounted) return AssistantFormResult.cancelled;
  String? id;
  String? label;
  await showCrmLeadFormSheet(context, draft: clean, onCreated: (lead) {
    id ??= lead.id;
    label ??= lead.name;
  });
  if (id == null) return AssistantFormResult.cancelled;
  return AssistantFormResult('saved', id: id, label: label, href: '/modules/crm#leads');
}

Future<AssistantFormResult> openAssistantActivityForm(BuildContext context, Map<String, dynamic> draft, String? variant) async {
  final blocked = await _blocked((caps) => caps.canWriteOpportunity);
  if (blocked != null) return blocked;
  final clean = await _cleanDraft(draft);
  final customerId = _text(clean['customerId']);
  final opportunityId = _text(clean['opportunityId']);
  if (!context.mounted) return AssistantFormResult.cancelled;
  String? id;
  String? label;
  await showCrmActivityForm(
    context,
    scope: CrmActivityScope(
      customerId: customerId != null && _uuid.hasMatch(customerId) ? customerId : null,
      opportunityId: opportunityId != null && _uuid.hasMatch(opportunityId) ? opportunityId : null,
    ),
    draft: clean,
    onCreated: (activity) {
      id ??= activity.id;
      label ??= activity.subject;
    },
  );
  if (id == null) return AssistantFormResult.cancelled;
  return AssistantFormResult('saved', id: id, label: label, href: '/modules/crm#activities/${Uri.encodeComponent(id!)}');
}

Future<AssistantFormResult> openAssistantQuoteForm(BuildContext context, Map<String, dynamic> draft, String? variant) async {
  final blocked = await _blocked((caps) => caps.canWriteQuote);
  if (blocked != null) return blocked;
  final clean = await _cleanDraft(draft);
  if (!context.mounted) return AssistantFormResult.cancelled;
  String? id;
  String? code;
  // Màn lập báo giá tự thay bằng màn báo giá khi lưu xong, nên future của route hoàn tất lúc đó; mã lấy từ [onCreated].
  await Navigator.of(context).push<void>(MaterialPageRoute(
    builder: (_) => CrmNewQuoteScreen(
      customerId: _text(clean['customerId']),
      opportunityId: _text(clean['opportunityId']),
      draft: clean,
      onCreated: (quoteId, quoteCode) {
        id ??= quoteId;
        code ??= quoteCode;
      },
    ),
  ));
  if (id == null) return AssistantFormResult.cancelled;
  return AssistantFormResult('saved', id: id, label: code, href: '/modules/crm#quotes/${Uri.encodeComponent(id!)}');
}
