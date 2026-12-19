import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../../workspace/presentation/widgets/searchable_dropdown_field.dart';
import '../../../data/models/procedure_models.dart';
import '../../../../../core/services/module_business_service.dart';
import '../../../../../core/utils/money_input_formatter.dart';
import '../../../../../core/theme/text_scale.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class ProcedureAttributeSlot {
  final String key;
  final ProcedureAttributeDefinition definition;
  final String scopeLabel;
  final int? stepOrder;

  const ProcedureAttributeSlot({
    required this.key,
    required this.definition,
    required this.scopeLabel,
    this.stepOrder,
  });
}

const List<String> _kLongTextCodes = ['noi_dung', 'content', 'ghi_chu', 'ly_do', 'mo_ta'];

const Map<String, List<String>> _kFinanceSourceCodes = {
  'counterpartyName': [
    'nguoi_nop_nhan',
    'counterparty',
    'nguoi_nhan',
    'nguoi_nhan_tien',
    'ten_nguoi_nhan',
    'nguoi_thu_huong',
    'nguoi_nop',
    'nguoi_nop_tien',
  ],
  'counterpartyAccountNo': [
    'so_tai_khoan',
    'account_no',
    'stk',
    'stk_nguoi_nhan',
    'stk_nhan',
    'so_tai_khoan_nhan',
    'so_tai_khoan_nguoi_nhan',
    'stk_nguoi_nop',
    'so_tai_khoan_nguoi_nop',
  ],
  'counterpartyBank': [
    'ngan_hang',
    'bank',
    'ngan_hang_nguoi_nhan',
    'ngan_hang_nhan',
    'ngan_hang_nhan_tien',
    'ngan_hang_nguoi_nop',
  ],
};

List<ProcedureAttributeSlot> getAttributeSlots(ProcedureInstance instance) {
  final slots = <ProcedureAttributeSlot>[];
  for (final def in instance.flow?.attributes ?? []) {
    slots.add(ProcedureAttributeSlot(
      key: 'process:${def.code}',
      definition: def,
      scopeLabel: 'procedure.attribute.required_info'.tr(),
    ));
  }
  final sortedSteps = [...instance.steps]..sort((a, b) => a.order.compareTo(b.order));
  for (final step in sortedSteps) {
    for (final def in step.attributes) {
      slots.add(ProcedureAttributeSlot(
        key: 'step:${step.definitionStepId}:${def.code}',
        definition: def,
        scopeLabel: step.name,
        stepOrder: step.order,
      ));
    }
  }
  return slots;
}

bool isPaymentProcedure(ProcedureInstance instance) {
  return instance.steps.any(
    (step) => step.integration?.module == 'finance' && step.integration?.voucherKind.toUpperCase() == 'PAYMENT',
  );
}

class PayeeSlots {
  final String nameKey;
  final String? accountNoKey;
  final String? bankKey;

  const PayeeSlots({required this.nameKey, this.accountNoKey, this.bankKey});
}

PayeeSlots? findPayeeSlots(ProcedureInstance instance) {
  final editable = instance.authorization?.editableAttributeKeys.toSet() ?? <String>{};
  if (editable.isEmpty) return null;

  final allSlots = getAttributeSlots(instance);
  final textSlots = allSlots.where((s) => s.definition.type == 'text').toList();

  String? nameKey;
  String? accountNoKey;
  String? bankKey;

  final paymentStep = instance.steps.firstWhere(
    (s) => s.integration?.voucherKind.toUpperCase() == 'PAYMENT',
    orElse: () => ProcedureInstanceStep(id: '', definitionStepId: '', key: '', name: '', order: 0, status: '', assignments: []),
  );
  final mapping = paymentStep.integration?.mapping ?? {};

  // Find counterpartyName
  if (mapping.containsKey('counterpartyName') && editable.contains(mapping['counterpartyName'])) {
    nameKey = mapping['counterpartyName'];
  } else {
    for (final code in _kFinanceSourceCodes['counterpartyName']!) {
      final found = textSlots.firstWhere(
        (s) => s.definition.code.toLowerCase() == code && editable.contains(s.key),
        orElse: () => const ProcedureAttributeSlot(key: '', definition: ProcedureAttributeDefinition(id: '', code: '', name: '', type: ''), scopeLabel: ''),
      );
      if (found.key.isNotEmpty) {
        nameKey = found.key;
        break;
      }
    }
  }

  if (nameKey == null) return null;

  // Find accountNo
  if (mapping.containsKey('counterpartyAccountNo') && editable.contains(mapping['counterpartyAccountNo'])) {
    accountNoKey = mapping['counterpartyAccountNo'];
  } else {
    for (final code in _kFinanceSourceCodes['counterpartyAccountNo']!) {
      final found = textSlots.firstWhere(
        (s) => s.definition.code.toLowerCase() == code && editable.contains(s.key),
        orElse: () => const ProcedureAttributeSlot(key: '', definition: ProcedureAttributeDefinition(id: '', code: '', name: '', type: ''), scopeLabel: ''),
      );
      if (found.key.isNotEmpty) {
        accountNoKey = found.key;
        break;
      }
    }
  }

  // Find bank
  if (mapping.containsKey('counterpartyBank') && editable.contains(mapping['counterpartyBank'])) {
    bankKey = mapping['counterpartyBank'];
  } else {
    for (final code in _kFinanceSourceCodes['counterpartyBank']!) {
      final found = textSlots.firstWhere(
        (s) => s.definition.code.toLowerCase() == code && editable.contains(s.key),
        orElse: () => const ProcedureAttributeSlot(key: '', definition: ProcedureAttributeDefinition(id: '', code: '', name: '', type: ''), scopeLabel: ''),
      );
      if (found.key.isNotEmpty) {
        bankKey = found.key;
        break;
      }
    }
  }

  return PayeeSlots(nameKey: nameKey, accountNoKey: accountNoKey, bankKey: bankKey);
}

class ProcedureAttributeForm extends StatefulWidget {
  final ProcedureInstance instance;
  final ModuleBusinessService service;
  final Map<String, dynamic> draft;
  final ValueChanged<Map<String, dynamic>> onDraftChanged;
  final List<Map<String, String>> members;
  final List<ProcedureAttachment> attachments;
  final VoidCallback? onSaveDraft;
  final bool isSavingDraft;
  final bool disabled;
  final int? targetStepOrder;

  const ProcedureAttributeForm({
    super.key,
    required this.instance,
    required this.service,
    required this.draft,
    required this.onDraftChanged,
    this.members = const [],
    this.attachments = const [],
    this.onSaveDraft,
    this.isSavingDraft = false,
    this.disabled = false,
    this.targetStepOrder,
  });

  /// Kiểm tra các trường bắt buộc đang mở ở bước hiện tại trước khi gửi thao tác.
  static List<String> validateRequired(
    ProcedureInstance instance,
    Map<String, dynamic> draft, {
    int? targetStepOrder,
  }) {
    final editable = instance.authorization?.editableAttributeKeys.toSet() ?? <String>{};
    if (editable.isEmpty) return const [];
    final missing = <String>[];
    for (final slot in getAttributeSlots(instance)) {
      if (!editable.contains(slot.key) || !slot.definition.required) continue;
      if (targetStepOrder != null) {
        final match = targetStepOrder == 1
            ? (slot.stepOrder == 1 || (slot.key.startsWith('process:') && (slot.stepOrder == null || slot.stepOrder == 1)))
            : slot.stepOrder == targetStepOrder;
        if (!match) continue;
      }
      final rawDraft = draft[slot.key];
      final val = draft.containsKey(slot.key)
          ? (rawDraft is Map ? rawDraft['value'] : null)
          : instance.attributeValues[slot.key]?.value;
      final isEmpty = val == null ||
          (val is String && val.trim().isEmpty) ||
          (val is List && val.isEmpty);
      if (isEmpty) {
        missing.add(slot.definition.name.isNotEmpty ? slot.definition.name : slot.definition.code);
      }
    }
    return missing;
  }

  @override
  State<ProcedureAttributeForm> createState() => _ProcedureAttributeFormState();
}

class _ProcedureAttributeFormState extends State<ProcedureAttributeForm> {
  // Payee mode: 'employee' or 'external'
  String _payeeMode = 'employee';
  String? _selectedEmployeeUserId;
  bool _missingBankInfo = false;
  final Map<String, TextEditingController> _controllers = {};

  @override
  void initState() {
    super.initState();
    _initValues();
  }

  @override
  void didUpdateWidget(ProcedureAttributeForm oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.instance.id != widget.instance.id ||
        oldWidget.instance.currentStepId != widget.instance.currentStepId) {
      _initValues();
    }
  }

  @override
  void dispose() {
    for (final ctrl in _controllers.values) {
      ctrl.dispose();
    }
    super.dispose();
  }

  TextEditingController _getController(String key, String initialText) {
    if (!_controllers.containsKey(key)) {
      _controllers[key] = TextEditingController(text: initialText);
    }
    return _controllers[key]!;
  }

  void _initValues() {
    final payee = findPayeeSlots(widget.instance);
    if (payee != null) {
      // Determine existing payee name
      final existingName = widget.draft[payee.nameKey]?['value']?.toString() ??
          widget.instance.attributeValues[payee.nameKey]?.value?.toString() ??
          '';

      if (existingName.isNotEmpty && widget.members.isNotEmpty) {
        final matched = widget.members.any((m) => m['displayName']?.trim() == existingName.trim());
        _payeeMode = matched ? 'employee' : 'external';
      } else {
        _payeeMode = 'employee';
      }

      // Default to initiatedBy if empty
      if (_payeeMode == 'employee') {
        final initUserId = widget.instance.initiatedBy;
        if (existingName.isEmpty && initUserId.isNotEmpty) {
          final initMember = widget.members.firstWhere(
            (m) => m['userId'] == initUserId,
            orElse: () => {'userId': initUserId, 'displayName': ''},
          );
          final displayName = initMember['displayName'] ?? '';
          _selectedEmployeeUserId = initUserId;
          if (displayName.isNotEmpty) {
            _updateDraft(payee.nameKey, 'text', displayName);
          }
          _fetchBankInfo(initUserId, payee);
        } else if (existingName.isNotEmpty) {
          final found = widget.members.firstWhere(
            (m) => m['displayName'] == existingName,
            orElse: () => {'userId': '', 'displayName': ''},
          );
          if (found['userId']?.isNotEmpty == true) {
            _selectedEmployeeUserId = found['userId'];
            _fetchBankInfo(found['userId']!, payee);
          }
        }
      }
    }
  }

  Future<void> _fetchBankInfo(String userId, PayeeSlots slots) async {
    try {
      final dio = widget.service.dio;
      Response res;
      if (userId == widget.instance.initiatedBy) {
        res = await dio.get('/api/hrm/v1/my-profile');
      } else {
        res = await dio.get('/api/hrm/v1/employees/by-user/$userId/payee');
      }
      if (res.statusCode == 200 && res.data != null && mounted) {
        final data = res.data['data'] is Map ? res.data['data'] as Map : null;
        final stk = (data?['bankAccountNumber'] ?? '').toString().trim();
        final bank = (data?['bankName'] ?? '').toString().trim();
        final fullName = (data?['fullName'] ?? '').toString().trim();

        if (fullName.isNotEmpty && slots.nameKey.isNotEmpty) {
          final currentName = widget.draft[slots.nameKey]?['value']?.toString() ?? '';
          if (currentName.isEmpty) {
            _updateDraft(slots.nameKey, 'text', fullName);
            _controllers[slots.nameKey]?.text = fullName;
          }
        }

        final missing = (slots.accountNoKey != null && stk.isEmpty) ||
            (slots.bankKey != null && bank.isEmpty);
        setState(() {
          _missingBankInfo = missing;
        });

        if (slots.accountNoKey != null && stk.isNotEmpty) {
          _updateDraft(slots.accountNoKey!, 'text', stk);
          _controllers[slots.accountNoKey!]?.text = stk;
        }
        if (slots.bankKey != null && bank.isNotEmpty) {
          _updateDraft(slots.bankKey!, 'text', bank);
          _controllers[slots.bankKey!]?.text = bank;
        }
      }
    } catch (_) {
      if (mounted) {
        setState(() => _missingBankInfo = true);
      }
    }
  }

  void _updateDraft(String key, String type, dynamic value) {
    final next = Map<String, dynamic>.from(widget.draft);
    if (value == null || (value is String && value.trim().isEmpty)) {
      next.remove(key);
    } else {
      next[key] = {'type': type, 'value': value};
    }
    widget.onDraftChanged(next);
  }

  dynamic _getValue(String key) {
    if (widget.draft.containsKey(key)) {
      return widget.draft[key]?['value'];
    }
    return widget.instance.attributeValues[key]?.value;
  }

  @override
  Widget build(BuildContext context) {
    final editable = widget.instance.authorization?.editableAttributeKeys.toSet() ?? <String>{};
    final allSlots = getAttributeSlots(widget.instance);

    final filteredSlots = allSlots.where((s) {
      if (widget.targetStepOrder != null) {
        if (widget.targetStepOrder == 1) {
          return s.stepOrder == 1 || (s.key.startsWith('process:') && (s.stepOrder == null || s.stepOrder == 1));
        }
        return s.stepOrder == widget.targetStepOrder;
      }
      return true;
    }).toList();

    final openSlots = filteredSlots.where((s) => editable.contains(s.key)).toList();
    final readonlySlots = filteredSlots
        .where((s) => !editable.contains(s.key) && widget.instance.attributeValues.containsKey(s.key))
        .toList();

    if (openSlots.isEmpty && readonlySlots.isEmpty) {
      return const SizedBox.shrink();
    }

    final payee = findPayeeSlots(widget.instance);

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: WebPalette.neutral50,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: WebPalette.neutral200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Open fields
          if (openSlots.isNotEmpty) ...[
            Row(
              children: [
                Text(
                  'procedure.attribute.required_info'.tr(),
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: WebPalette.neutral700),
                ),
                const Spacer(),
                if (widget.onSaveDraft != null && widget.draft.isNotEmpty)
                  OutlinedButton(
                    onPressed: (widget.disabled || widget.isSavingDraft) ? null : widget.onSaveDraft,
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      side: const BorderSide(color: WebPalette.neutral300),
                      backgroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                    ),
                    child: widget.isSavingDraft
                        ? const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 1.5))
                        : Text(
                            'procedure.attribute.save_draft'.tr(),
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: WebPalette.neutral700),
                          ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            ...openSlots.map((slot) {
              if (payee != null && slot.key == payee.nameKey) {
                return _buildPayeeSection(payee);
              }
              // Skip accountNo and bank if they are handled by payee section
              if (payee != null && (slot.key == payee.accountNoKey || slot.key == payee.bankKey)) {
                return const SizedBox.shrink();
              }
              return _buildField(slot);
            }),
          ],

          // Readonly fields
          if (readonlySlots.isNotEmpty) ...[
            if (openSlots.isNotEmpty) const Divider(height: 24, color: WebPalette.neutral200),
            Text(
              'procedure.attribute.filled_info'.tr(),
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: WebPalette.neutral500),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 24,
              runSpacing: 10,
              children: readonlySlots.map((slot) => _buildReadonlyRow(slot)).toList(),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPayeeSection(PayeeSlots payee) {
    final nameVal = _getValue(payee.nameKey)?.toString() ?? '';
    final stkVal = payee.accountNoKey != null ? _getValue(payee.accountNoKey!)?.toString() ?? '' : '';
    final bankVal = payee.bankKey != null ? _getValue(payee.bankKey!)?.toString() ?? '' : '';

    final nameSlot = getAttributeSlots(widget.instance).firstWhere((s) => s.key == payee.nameKey);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header + Mode Switcher
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Text(
                    nameSlot.definition.name.isNotEmpty ? nameSlot.definition.name : 'procedure.attribute.payee_label'.tr(),
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: WebPalette.neutral800),
                  ),
                  if (nameSlot.definition.required)
                    const Text(' *', style: TextStyle(color: WebPalette.danger500, fontWeight: FontWeight.bold)),
                ],
              ),
              Container(
                decoration: BoxDecoration(
                  color: WebPalette.neutral200,
                  borderRadius: BorderRadius.circular(6),
                ),
                padding: const EdgeInsets.all(2),
                child: Row(
                  children: [
                    _buildModeButton('employee', 'procedure.attribute.employee'.tr()),
                    _buildModeButton('external', 'procedure.attribute.external'.tr()),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Name Field (Searchable Select if employee, Text Field if external)
          if (_payeeMode == 'employee') ...[
            SearchableDropdownField<String>(
              value: _selectedEmployeeUserId,
              items: widget.members.map((m) => m['userId'] ?? '').where((u) => u.isNotEmpty).toList(),
              itemLabel: (uid) {
                final m = widget.members.firstWhere((x) => x['userId'] == uid, orElse: () => {'displayName': uid});
                return m['displayName'] ?? uid;
              },
              hintText: 'procedure.attribute.select_employee'.tr(),
              onChanged: (userId) {
                if (widget.disabled) return;
                setState(() {
                  _selectedEmployeeUserId = userId;
                });
                final m = widget.members.firstWhere((x) => x['userId'] == userId, orElse: () => {});
                final name = m['displayName'] ?? '';
                _updateDraft(payee.nameKey, 'text', name);
                _fetchBankInfo(userId, payee);
              },
              onClear: () {
                if (widget.disabled) return;
                setState(() {
                  _selectedEmployeeUserId = null;
                });
                _updateDraft(payee.nameKey, 'text', null);
                if (payee.accountNoKey != null) _updateDraft(payee.accountNoKey!, 'text', null);
                if (payee.bankKey != null) _updateDraft(payee.bankKey!, 'text', null);
              },
            ),
          ] else ...[
            TextFormField(
              controller: _getController(payee.nameKey, nameVal),
              enabled: !widget.disabled,
              decoration: InputDecoration(
                hintText: 'procedure.attribute.enter_placeholder'.tr(),
                hintStyle: const TextStyle(fontSize: 12, color: WebPalette.neutral400),
                filled: true,
                fillColor: Colors.white,
                contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: WebPalette.neutral300)),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: WebPalette.neutral300)),
              ),
              onChanged: (val) => _updateDraft(payee.nameKey, 'text', val),
            ),
          ],
          const SizedBox(height: 10),

          // STK & Ngân hàng Row
          Row(
            children: [
              if (payee.accountNoKey != null)
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text('procedure.attribute.account_no'.tr(), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: WebPalette.neutral600)),
                          if (_missingBankInfo && _payeeMode == 'employee') ...[
                            const SizedBox(width: 4),
                            Tooltip(
                              message: 'procedure.attribute.missing_bank_warning'.tr(),
                              child: const Icon(LucideIcons.info, size: 13, color: WebPalette.warning600Xd97706),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 4),
                      TextFormField(
                        controller: _getController(payee.accountNoKey!, stkVal),
                        enabled: !widget.disabled,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          hintText: '12345678...',
                          hintStyle: const TextStyle(fontSize: 12, color: WebPalette.neutral400),
                          filled: true,
                          fillColor: Colors.white,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: WebPalette.neutral300)),
                          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: WebPalette.neutral300)),
                        ),
                        onChanged: (val) => _updateDraft(payee.accountNoKey!, 'text', val),
                      ),
                    ],
                  ),
                ),
              if (payee.accountNoKey != null && payee.bankKey != null) const SizedBox(width: 10),
              if (payee.bankKey != null)
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('procedure.attribute.bank'.tr(), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: WebPalette.neutral600)),
                      const SizedBox(height: 4),
                      TextFormField(
                        controller: _getController(payee.bankKey!, bankVal),
                        enabled: !widget.disabled,
                        decoration: InputDecoration(
                          hintText: 'Vietcombank...',
                          hintStyle: const TextStyle(fontSize: 12, color: WebPalette.neutral400),
                          filled: true,
                          fillColor: Colors.white,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: WebPalette.neutral300)),
                          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: WebPalette.neutral300)),
                        ),
                        onChanged: (val) => _updateDraft(payee.bankKey!, 'text', val),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          if (_missingBankInfo && _payeeMode == 'employee') ...[
            const SizedBox(height: 6),
            Text(
              'procedure.attribute.missing_bank_warning'.tr(),
              style: const TextStyle(fontSize: 10.5, color: WebPalette.warning600Xd97706, fontStyle: FontStyle.italic),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildModeButton(String mode, String label) {
    final active = _payeeMode == mode;
    return GestureDetector(
      onTap: widget.disabled
          ? null
          : () {
              setState(() {
                _payeeMode = mode;
              });
              final payee = findPayeeSlots(widget.instance);
              if (payee != null) {
                if (mode == 'external') {
                  _updateDraft(payee.nameKey, 'text', '');
                  _controllers[payee.nameKey]?.clear();
                } else {
                  final initUserId = widget.instance.initiatedBy;
                  if (initUserId.isNotEmpty) {
                    _selectedEmployeeUserId = initUserId;
                    final m = widget.members.firstWhere(
                      (x) => x['userId'] == initUserId,
                      orElse: () => {'displayName': ''},
                    );
                    _updateDraft(payee.nameKey, 'text', m['displayName'] ?? '');
                    _fetchBankInfo(initUserId, payee);
                  }
                }
              }
            },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: active ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(4),
          boxShadow: active ? [const BoxShadow(color: Colors.black12, blurRadius: 2, offset: Offset(0, 1))] : null,
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: active ? FontWeight.bold : FontWeight.w500,
            color: active ? WebPalette.neutral800 : WebPalette.neutral500,
          ),
        ),
      ),
    );
  }

  Widget _buildField(ProcedureAttributeSlot slot) {
    final def = slot.definition;
    final val = _getValue(slot.key);
    final isLong = _kLongTextCodes.contains(def.code.toLowerCase());

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                def.name,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: WebPalette.neutral800),
              ),
              if (def.required)
                const Text(' *', style: TextStyle(color: WebPalette.danger500, fontWeight: FontWeight.bold)),
              const Spacer(),
              Text(slot.scopeLabel, style: const TextStyle(fontSize: 10, color: WebPalette.neutral400)),
            ],
          ),
          const SizedBox(height: 6),
          if (def.type == 'text') ...[
            TextFormField(
              controller: _getController(slot.key, val?.toString() ?? ''),
              enabled: !widget.disabled,
              maxLines: isLong ? 3 : 1,
              decoration: InputDecoration(
                hintText: 'procedure.attribute.enter_placeholder'.tr(),
                hintStyle: const TextStyle(fontSize: 12, color: WebPalette.neutral400),
                filled: true,
                fillColor: Colors.white,
                contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: WebPalette.neutral300)),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: WebPalette.neutral300)),
              ),
              onChanged: (text) => _updateDraft(slot.key, 'text', text),
            ),
          ] else if (def.type == 'money' || def.type == 'number' || def.type == 'percent') ...[
            TextFormField(
              controller: _getController(slot.key, val != null ? _formatNumber(val) : ''),
              enabled: !widget.disabled,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              // Như web `GroupedNumberInput`: ngăn nghìn "1.500.000", phần lẻ sau dấu phẩy, ngay khi gõ.
              inputFormatters: [MoneyInputFormatter(decimalDigits: 2)],
              decoration: InputDecoration(
                hintText: '0',
                suffixText: def.type == 'money' ? 'đ' : (def.type == 'percent' ? '%' : null),
                suffixStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: WebPalette.neutral600),
                hintStyle: const TextStyle(fontSize: 12, color: WebPalette.neutral400),
                filled: true,
                fillColor: Colors.white,
                contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: WebPalette.neutral300)),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: WebPalette.neutral300)),
              ),
              onChanged: (text) {
                final numVal = _parseNumber(text);
                _updateDraft(slot.key, def.type, numVal);
              },
            ),
          ] else if (def.type == 'select') ...[
            SearchableDropdownField<String>(
              value: val?.toString(),
              items: def.options.map((o) => o.code).toList(),
              itemLabel: (code) {
                final opt = def.options.firstWhere((o) => o.code == code, orElse: () => ProcedureAttributeOption(code: code, label: code));
                return opt.label;
              },
              hintText: 'procedure.attribute.select_placeholder'.tr(),
              onChanged: (code) {
                if (widget.disabled) return;
                _updateDraft(slot.key, 'select', code);
              },
              onClear: () {
                if (widget.disabled) return;
                _updateDraft(slot.key, 'select', null);
              },
            ),
          ] else if (def.type == 'boolean') ...[
            Row(
              children: [
                _buildBooleanChip(slot.key, true, 'procedure.attribute.yes'.tr(), val == true),
                const SizedBox(width: 8),
                _buildBooleanChip(slot.key, false, 'procedure.attribute.no'.tr(), val == false),
              ],
            ),
          ] else if (def.type == 'user') ...[
            SearchableDropdownField<String>(
              value: val?.toString(),
              items: widget.members.map((m) => m['userId'] ?? '').where((u) => u.isNotEmpty).toList(),
              itemLabel: (uid) {
                final m = widget.members.firstWhere((x) => x['userId'] == uid, orElse: () => {'displayName': uid});
                return m['displayName'] ?? uid;
              },
              hintText: 'procedure.attribute.select_employee'.tr(),
              onChanged: (uid) {
                if (widget.disabled) return;
                _updateDraft(slot.key, 'user', uid);
              },
              onClear: () {
                if (widget.disabled) return;
                _updateDraft(slot.key, 'user', null);
              },
            ),
          ] else if (def.type == 'date') ...[
            _buildDateField(slot.key, val?.toString()),
          ] else if (def.type == 'file') ...[
            _buildFileSelectorField(slot.key, val),
          ],
        ],
      ),
    );
  }

  Widget _buildDateField(String key, String? currentIso) {
    DateTime? parsed;
    if (currentIso != null && currentIso.isNotEmpty) {
      parsed = DateTime.tryParse(currentIso);
    }
    final displayText = parsed != null ? DateFormat('dd/MM/yyyy').format(parsed) : '';
    return InkWell(
      onTap: widget.disabled
          ? null
          : () async {
              final picked = await showDatePicker(
                context: context,
                initialDate: parsed ?? DateTime.now(),
                firstDate: DateTime(2000),
                lastDate: DateTime(2100),
              );
              if (picked != null) {
                final iso = DateFormat('yyyy-MM-dd').format(picked);
                _updateDraft(key, 'date', iso);
              }
            },
      borderRadius: BorderRadius.circular(8),
      child: Container(
        height: scaledExtent(context, 40),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: WebPalette.neutral300),
        ),
        child: Row(
          children: [
            const Icon(LucideIcons.calendar, size: 15, color: WebPalette.neutral500),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                displayText.isNotEmpty ? displayText : 'procedure.attribute.select_date'.tr(),
                style: TextStyle(
                  fontSize: 12.5,
                  color: displayText.isNotEmpty ? WebPalette.neutral900 : WebPalette.neutral400,
                ),
              ),
            ),
            if (displayText.isNotEmpty && !widget.disabled)
              GestureDetector(
                onTap: () => _updateDraft(key, 'date', null),
                child: const Icon(LucideIcons.x, size: 15, color: WebPalette.neutral400),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildFileSelectorField(String key, dynamic val) {
    final chosen = <String>{};
    if (val is List) {
      for (final item in val) {
        if (item != null) chosen.add(item.toString());
      }
    }
    if (widget.attachments.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: WebPalette.neutral200),
        ),
        child: Text(
          'procedure.attribute.no_files'.tr(),
          style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral400),
        ),
      );
    }
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: WebPalette.neutral300),
      ),
      child: Column(
        children: widget.attachments.map((att) {
          final isChecked = chosen.contains(att.id);
          return CheckboxListTile(
            value: isChecked,
            dense: true,
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: const EdgeInsets.symmetric(horizontal: 8),
            title: Text(
              att.fileName,
              style: const TextStyle(fontSize: 12, color: WebPalette.neutral800),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            onChanged: widget.disabled
                ? null
                : (checked) {
                    final next = Set<String>.from(chosen);
                    if (checked == true) {
                      next.add(att.id);
                    } else {
                      next.remove(att.id);
                    }
                    _updateDraft(key, 'file', next.isEmpty ? null : next.toList());
                  },
          );
        }).toList(),
      ),
    );
  }

  Widget _buildBooleanChip(String key, bool boolVal, String label, bool isSelected) {
    return GestureDetector(
      onTap: widget.disabled
          ? null
          : () {
              _updateDraft(key, 'boolean', isSelected ? null : boolVal);
            },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? WebPalette.info500 : Colors.white,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: isSelected ? WebPalette.info500 : WebPalette.neutral300),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: isSelected ? Colors.white : WebPalette.neutral600,
          ),
        ),
      ),
    );
  }

  Widget _buildReadonlyRow(ProcedureAttributeSlot slot) {
    final val = widget.instance.attributeValues[slot.key]?.value;
    final text = _formatDisplayValue(val, slot.definition, slot.key);
    final isLong = _kLongTextCodes.contains(slot.definition.code.toLowerCase());

    return ConstrainedBox(
      constraints: BoxConstraints(minWidth: isLong ? double.infinity : 120),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            slot.definition.name,
            style: const TextStyle(fontSize: 11, color: WebPalette.neutral500),
          ),
          const SizedBox(height: 2),
          Text(
            text,
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
          ),
        ],
      ),
    );
  }

  String _formatDisplayValue(dynamic val, ProcedureAttributeDefinition def, [String? slotKey]) {
    if (val == null) return '-';
    if (def.type == 'money') {
      final numVal = num.tryParse(val.toString()) ?? 0;
      return NumberFormat.currency(locale: 'vi_VN', symbol: 'đ', decimalDigits: 0).format(numVal);
    }
    if (def.type == 'percent') {
      return '$val%';
    }
    if (def.type == 'boolean') {
      return val == true ? 'procedure.attribute.yes'.tr() : 'procedure.attribute.no'.tr();
    }
    if (def.type == 'date') {
      final dt = DateTime.tryParse(val.toString());
      return dt != null ? DateFormat('dd/MM/yyyy').format(dt) : val.toString();
    }
    if (def.type == 'file') {
      final count = val is List ? val.length : 0;
      return 'procedure.attribute.file_count'.tr(args: {'count': count});
    }
    if (def.type == 'select') {
      final opt = def.options.firstWhere(
        (o) => o.code == val.toString(),
        orElse: () => ProcedureAttributeOption(code: val.toString(), label: val.toString()),
      );
      return opt.label;
    }
    if (def.type == 'user') {
      if (slotKey != null) {
        final record = widget.instance.attributeValues[slotKey];
        if (record?.label != null && record!.label!.trim().isNotEmpty) {
          return record.label!.trim();
        }
      }
      final str = val.toString().trim();
      final m = widget.members.firstWhere(
        (x) => x['userId'] == str || x['id'] == str,
        orElse: () => {},
      );
      if (m['displayName'] != null && m['displayName']!.trim().isNotEmpty) {
        return m['displayName']!.trim();
      }
      return str;
    }
    return val.toString();
  }

  String _formatNumber(dynamic val) {
    if (val == null) return '';
    final n = num.tryParse(val.toString());
    if (n == null) return val.toString();
    // Web `Intl.NumberFormat('vi-VN', { maximumFractionDigits: 2 })`.
    return formatMoney(n, decimalDigits: 2);
  }

  num? _parseNumber(String text) {
    final clean = text.replaceAll(' ', '').replaceAll('.', '').replaceAll(',', '.');
    if (clean.isEmpty) return null;
    return num.tryParse(clean);
  }
}

/// Widget hiển thị "Thông tin đã nhập" của một bước cụ thể (đồng bộ 1:1 với Web)
class ProcedureStepSubmittedAttributes extends StatelessWidget {
  final ProcedureInstance instance;
  final int stepOrder;
  final List<Map<String, String>> members;

  const ProcedureStepSubmittedAttributes({
    super.key,
    required this.instance,
    required this.stepOrder,
    this.members = const [],
  });

  @override
  Widget build(BuildContext context) {
    final allSlots = getAttributeSlots(instance);
    final stepSlots = allSlots.where((s) {
      if (stepOrder == 1) {
        return (s.stepOrder == 1 || (s.key.startsWith('process:') && (s.stepOrder == null || s.stepOrder == 1))) &&
            instance.attributeValues.containsKey(s.key);
      }
      return s.stepOrder == stepOrder && instance.attributeValues.containsKey(s.key);
    }).toList();

    if (stepSlots.isEmpty) {
      return const SizedBox.shrink();
    }

    return Container(
      margin: const EdgeInsets.only(top: 8, bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: WebPalette.neutral50,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: WebPalette.neutral200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'procedure.attribute.filled_info'.tr(),
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: WebPalette.neutral500),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 24,
            runSpacing: 10,
            children: stepSlots.map((slot) {
              final val = instance.attributeValues[slot.key]?.value;
              final text = _formatValue(val, slot.definition, slot.key);
              final isLong = _kLongTextCodes.contains(slot.definition.code.toLowerCase());

              return ConstrainedBox(
                constraints: BoxConstraints(minWidth: isLong ? double.infinity : 120),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      slot.definition.name,
                      style: const TextStyle(fontSize: 11, color: WebPalette.neutral500),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      text,
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  String _formatValue(dynamic val, ProcedureAttributeDefinition def, String slotKey) {
    if (val == null) return '-';
    if (def.type == 'money') {
      final numVal = num.tryParse(val.toString()) ?? 0;
      return NumberFormat.currency(locale: 'vi_VN', symbol: 'đ', decimalDigits: 0).format(numVal);
    }
    if (def.type == 'percent') {
      return '$val%';
    }
    if (def.type == 'boolean') {
      return val == true ? 'procedure.attribute.yes'.tr() : 'procedure.attribute.no'.tr();
    }
    if (def.type == 'date') {
      final dt = DateTime.tryParse(val.toString());
      return dt != null ? DateFormat('dd/MM/yyyy').format(dt) : val.toString();
    }
    if (def.type == 'file') {
      final count = val is List ? val.length : 0;
      return 'procedure.attribute.file_count'.tr(args: {'count': count});
    }
    if (def.type == 'select') {
      final opt = def.options.firstWhere(
        (o) => o.code == val.toString(),
        orElse: () => ProcedureAttributeOption(code: val.toString(), label: val.toString()),
      );
      return opt.label;
    }
    if (def.type == 'user') {
      final record = instance.attributeValues[slotKey];
      if (record?.label != null && record!.label!.trim().isNotEmpty) {
        return record.label!.trim();
      }
      final str = val.toString().trim();
      final m = members.firstWhere(
        (x) => x['userId'] == str || x['id'] == str,
        orElse: () => {},
      );
      if (m['displayName'] != null && m['displayName']!.trim().isNotEmpty) {
        return m['displayName']!.trim();
      }
      return str;
    }
    return val.toString();
  }
}
