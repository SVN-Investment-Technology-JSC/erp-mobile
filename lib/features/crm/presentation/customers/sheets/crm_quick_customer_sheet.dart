import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../data/customers/customers_repository.dart';
import '../../../domain/common/crm_directory_models.dart';
import '../../../domain/crm_exception.dart';
import '../../../domain/customers/crm_customer_models.dart';
import '../../common/crm_dialogs.dart';
import '../../common/crm_ui.dart';
import '../../utils/crm_scope.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Gọi `POST /customers` (mặc định dùng [CrmCustomersRepository]); tách ra để kiểm thử.
typedef CrmCreateCustomer = Future<CrmCustomerDetail> Function(Map<String, dynamic> body);

Future<CrmCustomerDetail> _defaultCreate(Map<String, dynamic> body) =>
    CrmCustomersRepository.instance.createCustomer(body);

/// Thêm nhanh khách hàng ngay trong biểu mẫu khác: chỉ tên (bắt buộc), mã số thuế, điện thoại. Mã khách để máy
/// chủ tự sinh. Trả khách vừa tạo, hoặc khách đã có khi người dùng chọn khách trùng MST; `null` khi đóng.
Future<CrmCustomerSummary?> showCrmQuickCustomerSheet(BuildContext context, {CrmCreateCustomer? create}) =>
    showCrmSheet<CrmCustomerSummary>(context, builder: (_) => CrmQuickCustomerSheet(create: create ?? _defaultCreate));

class CrmQuickCustomerSheet extends StatefulWidget {
  final CrmCreateCustomer create;
  const CrmQuickCustomerSheet({super.key, required this.create});

  @override
  State<CrmQuickCustomerSheet> createState() => _CrmQuickCustomerSheetState();
}

class _CrmQuickCustomerSheetState extends State<CrmQuickCustomerSheet> {
  final _name = TextEditingController();
  final _taxCode = TextEditingController();
  final _phone = TextEditingController();

  List<CrmTaxCodeMatch> _matches = const [];
  bool _confirmDuplicate = false;
  bool _submitting = false;
  String? _nameError;
  String? _taxError;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _taxCode.dispose();
    _phone.dispose();
    super.dispose();
  }

  String? _text(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();

  /// Sửa MST thì bỏ cảnh báo trùng cũ (lần lưu sau hỏi lại máy chủ).
  void _resetDuplicate() {
    if (_matches.isEmpty && !_confirmDuplicate) return;
    setState(() {
      _matches = const [];
      _confirmDuplicate = false;
    });
  }

  Future<void> _submit() async {
    final nameError = _name.text.trim().isEmpty ? 'crm.customers.form.name_required'.tr() : null;
    final taxError = crmTaxCodeLooksValid(_taxCode.text) ? null : 'crm.customers.form.tax_code_invalid'.tr();
    if (nameError != null || taxError != null) {
      return setState(() {
        _nameError = nameError;
        _taxError = taxError;
      });
    }
    setState(() {
      _submitting = true;
      _error = null;
      _nameError = null;
      _taxError = null;
    });
    try {
      final saved = await widget.create({
        'name': _name.text.trim(),
        'taxCode': _text(_taxCode),
        'phone': _text(_phone),
        'kind': CrmCustomerKind.defaultKind,
        'confirmDuplicateTaxCode': _confirmDuplicate,
      });
      if (!mounted) return;
      showCrmSnack(context, 'crm.customers.form.created'.tr(args: {'code': saved.code}));
      Navigator.of(context).pop(saved.summary);
    } catch (e) {
      if (!mounted) return;
      CrmScope.instance.onError(e);
      setState(() {
        _submitting = false;
        if (e is CrmException && e.code == kCrmDuplicateTaxCode) {
          _matches = e.listOf('matches').map(CrmTaxCodeMatch.fromJson).toList();
          _confirmDuplicate = true;
          _error = null;
        } else {
          _error = crmErrorMessage(e, 'crm.customers.form.error');
        }
      });
    }
  }

  /// Khách đã có cùng MST: chọn luôn khách đó thay vì tạo trùng.
  void _useExisting(CrmTaxCodeMatch m) =>
      Navigator.of(context).pop(CrmCustomerSummary(id: m.id, code: m.code, name: m.name, taxCode: _text(_taxCode)));

  Widget? _duplicateNotice() {
    if (_matches.isEmpty) return null;
    return Container(
      key: const ValueKey('crm-quick-customer-duplicate'),
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 4),
      decoration: BoxDecoration(
        color: WebPalette.primary50,
        border: Border.all(color: WebPalette.primary300Xfde68a),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'crm.customers.quick.duplicate'.tr(),
            style: const TextStyle(fontSize: 13, color: WebPalette.warning800X92400e, fontWeight: FontWeight.w600),
          ),
          for (final m in _matches)
            Row(
              children: [
                Expanded(child: Text('${m.code} - ${m.name}', style: const TextStyle(fontSize: 13), maxLines: 2)),
                TextButton(
                  key: ValueKey('crm-quick-customer-use-${m.id}'),
                  style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                  onPressed: _submitting ? null : () => _useExisting(m),
                  child: Text('crm.customers.quick.use_existing'.tr()),
                ),
              ],
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return CrmFormSheet(
      title: 'crm.customers.quick.title'.tr(),
      submitLabel: _confirmDuplicate ? 'crm.customers.quick.create_anyway'.tr() : null,
      submitting: _submitting,
      error: _error,
      notice: _duplicateNotice(),
      onSubmit: _submit,
      children: [
        CrmField(
          label: 'crm.customers.form.name'.tr(),
          required: true,
          error: _nameError,
          child: TextField(
            key: const ValueKey('crm-quick-customer-name'),
            controller: _name,
            autofocus: true,
            maxLength: 300,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            decoration: crmInputDecoration().copyWith(counterText: ''),
          ),
        ),
        CrmField(
          label: 'crm.customers.form.tax_code'.tr(),
          error: _taxError,
          child: TextField(
            key: const ValueKey('crm-quick-customer-tax'),
            controller: _taxCode,
            maxLength: 14,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9-]'))],
            textInputAction: TextInputAction.next,
            onChanged: (_) => _resetDuplicate(),
            decoration: crmInputDecoration(
              hint: 'crm.customers.form.tax_code_placeholder'.tr(),
            ).copyWith(counterText: ''),
          ),
        ),
        CrmField(
          label: 'crm.customers.form.phone'.tr(),
          child: TextField(
            key: const ValueKey('crm-quick-customer-phone'),
            controller: _phone,
            maxLength: 50,
            keyboardType: TextInputType.phone,
            decoration: crmInputDecoration().copyWith(counterText: ''),
          ),
        ),
      ],
    );
  }
}

/// Nút "+" cao bằng ô chọn, đặt cạnh ô chọn khách hàng: mở sheet thêm nhanh, xong gọi [onCreated] với khách vừa
/// tạo (hoặc khách đã có do trùng MST). Chỉ hiện khi người dùng có quyền thêm khách (`canWrite`, như web
/// `useCanWrite` và `requireSalesWriter` của máy chủ).
class CrmQuickAddCustomerButton extends StatelessWidget {
  final ValueChanged<CrmCustomerSummary> onCreated;
  final bool enabled;
  final CrmCreateCustomer? create;

  const CrmQuickAddCustomerButton({super.key, required this.onCreated, this.enabled = true, this.create});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: CrmScope.instance.status,
      builder: (context, status, _) {
        if (!(status?.capabilities.canWrite ?? false)) {
          return const SizedBox.shrink();
        }
        return Padding(
          padding: const EdgeInsets.only(left: 8),
          child: Tooltip(
            message: 'crm.customers.quick.title'.tr(),
            child: Material(
              color: enabled ? CrmColors.primary : CrmColors.border,
              borderRadius: BorderRadius.circular(8),
              child: InkWell(
                key: const ValueKey('crm-quick-add-customer'),
                borderRadius: BorderRadius.circular(8),
                onTap: !enabled
                    ? null
                    : () async {
                        final created = await showCrmQuickCustomerSheet(context, create: create);
                        if (created != null) onCreated(created);
                      },
                child: const SizedBox(width: 44, height: 44, child: Icon(LucideIcons.plus, color: Colors.white)),
              ),
            ),
          ),
        );
      },
    );
  }
}
