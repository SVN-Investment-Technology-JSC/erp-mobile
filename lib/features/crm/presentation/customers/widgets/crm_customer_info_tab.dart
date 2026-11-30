import 'package:flutter/material.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../data/customers/customers_repository.dart';
import '../../../domain/common/crm_directory_models.dart';
import '../../../domain/customers/crm_customer_models.dart';
import '../../common/crm_dialogs.dart';
import '../../common/crm_format.dart';
import '../../common/crm_ui.dart';
import '../../utils/crm_scope.dart';

/// Tab "Thông tin" của hồ sơ khách (web `tab === 'info'` + `ProfileNotePanel` + `CustomerAside`).
class CrmCustomerInfoTab extends StatelessWidget {
  final CrmCustomerDetail customer;
  final bool canWrite;
  final ValueChanged<CrmCustomerDetail> onSaved;
  final VoidCallback? onShowContacts;

  const CrmCustomerInfoTab({
    super.key,
    required this.customer,
    required this.canWrite,
    required this.onSaved,
    this.onShowContacts,
  });

  void _openContactsTab(BuildContext context) {
    if (onShowContacts != null) {
      onShowContacts!();
    } else {
      DefaultTabController.maybeOf(context)?.animateTo(1);
    }
  }

  static String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return '${parts.first.substring(0, 1)}${parts.last.substring(0, 1)}'.toUpperCase();
  }

  Widget _personChip({required String name, String? sub}) {
    final display = name.trim().isEmpty ? '—' : name.trim();
    return Row(
      children: [
        CircleAvatar(
          radius: 18,
          backgroundColor: const Color(0xFF7C3AED),
          child: Text(
            _initials(display),
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                display,
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: CrmColors.text),
              ),
              if (sub != null && sub.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(sub, style: const TextStyle(fontSize: 12, color: CrmColors.muted)),
              ],
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = customer;
    final primary = c.primaryContact;
    String join(List<String?> parts) => parts.where((p) => p != null && p.isNotEmpty).join(' · ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CrmCard(
          title: 'crm.customers.info.general_title'.tr(),
          child: Column(
            children: [
              CrmInfoRow(label: 'crm.customers.info.tax_code'.tr(), value: c.taxCode),
              CrmInfoRow(label: 'crm.customers.info.group'.tr(), value: c.groupName),
              CrmInfoRow(label: 'crm.customers.info.address'.tr(), value: c.address),
              CrmInfoRow(label: 'crm.customers.info.province_region'.tr(), value: join([c.province, c.region])),
              CrmInfoRow(label: 'crm.customers.info.industry'.tr(), value: c.industry),
              CrmInfoRow(label: 'crm.customers.info.phone_email'.tr(), value: join([c.phone, c.email])),
              CrmInfoRow(label: 'crm.customers.info.note'.tr(), value: c.note),
            ],
          ),
        ),
        CrmCard(
          title: 'crm.customers.profile.title'.tr(),
          trailing: canWrite
              ? TextButton(
                  onPressed: () async {
                    final saved = await showCrmSheet<CrmCustomerDetail>(
                      context,
                      builder: (_) => _ProfileNoteSheet(customer: c),
                    );
                    if (saved != null) onSaved(saved);
                  },
                  child: Text('crm.customers.profile.edit'.tr()),
                )
              : null,
          child: Text(
            c.profileNote ?? 'crm.customers.profile.empty'.tr(),
            style: TextStyle(
              fontSize: 13.5,
              height: 1.45,
              color: c.profileNote == null ? CrmColors.muted : CrmColors.text,
            ),
          ),
        ),
        CrmCard(
          title: 'crm.customers.info.owner'.tr(),
          child: ValueListenableBuilder<List<CrmPerson>>(
            valueListenable: CrmScope.instance.people,
            builder: (context, _, _) => _personChip(
              name: CrmScope.instance.personName(c.ownerUserId),
              sub: 'crm.customers.aside.owner_sub'.tr(),
            ),
          ),
        ),
        CrmCard(
          title: 'crm.customers.aside.primary_contact'.tr(),
          trailing: c.contacts.isNotEmpty
              ? TextButton(
                  onPressed: () => _openContactsTab(context),
                  child: Text('crm.customers.aside.view_all_contacts'.tr(args: {'count': c.contacts.length})),
                )
              : null,
          child: primary != null
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _personChip(name: primary.fullName, sub: primary.title),
                    if ((primary.phone ?? '').isNotEmpty || (primary.email ?? '').isNotEmpty) ...[
                      const SizedBox(height: 10),
                      if ((primary.phone ?? '').isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Row(
                            children: [
                              const Icon(Icons.phone_outlined, size: 15, color: CrmColors.primary),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  primary.phone!,
                                  style: const TextStyle(fontSize: 13, color: CrmColors.primary),
                                ),
                              ),
                            ],
                          ),
                        ),
                      if ((primary.email ?? '').isNotEmpty)
                        Row(
                          children: [
                            const Icon(Icons.mail_outline_rounded, size: 15, color: CrmColors.primary),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                primary.email!,
                                style: const TextStyle(fontSize: 13, color: CrmColors.primary),
                              ),
                            ),
                          ],
                        ),
                    ],
                  ],
                )
              : Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: CrmColors.bg,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(Icons.person_outline_rounded, size: 20, color: CrmColors.muted),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'crm.customers.aside.no_contact'.tr(),
                          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: CrmColors.text),
                        ),
                        const SizedBox(height: 10),
                        OutlinedButton(
                          onPressed: () => _openContactsTab(context),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: CrmColors.text,
                            side: const BorderSide(color: CrmColors.border),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                          child: Text('crm.customers.aside.open_contacts_tab'.tr()),
                        ),
                      ],
                    ),
                  ),
                ),
        ),
        CrmCard(
          title: 'crm.customers.aside.record'.tr(),
          child: Column(
            children: [
              CrmInfoRow(label: 'crm.customers.info.credit_limit'.tr(), value: formatCrmMoney(c.creditLimit)),
              CrmInfoRow(
                label: 'crm.customers.info.payment_term'.tr(),
                value: c.paymentTermDays == null
                    ? ''
                    : 'crm.customers.info.days'.tr(args: {'days': c.paymentTermDays}),
              ),
              CrmInfoRow(label: 'crm.customers.info.created_at'.tr(), value: formatCrmDateTime(c.createdAt)),
              CrmInfoRow(label: 'crm.customers.info.updated_at'.tr(), value: formatCrmDateTime(c.updatedAt)),
            ],
          ),
        ),
      ],
    );
  }
}

/// Sửa "Chân dung khách hàng" (web `ProfileNotePanel` dialog): rỗng là xoá; tối đa 4000 ký tự.
class _ProfileNoteSheet extends StatefulWidget {
  final CrmCustomerDetail customer;
  const _ProfileNoteSheet({required this.customer});

  @override
  State<_ProfileNoteSheet> createState() => _ProfileNoteSheetState();
}

class _ProfileNoteSheetState extends State<_ProfileNoteSheet> {
  late final TextEditingController _text = TextEditingController(text: widget.customer.profileNote ?? '');
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    // Web `parseNoteInput`: rỗng là xoá (null); quá độ dài thì báo lỗi.
    final value = _text.text.trim();
    if (value.length > kCrmCustomerProfileNoteMax) {
      return setState(() => _error = 'crm.customers.profile.too_long'.tr(args: {'max': kCrmCustomerProfileNoteMax}));
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final saved = await CrmCustomersRepository.instance.saveProfile(
        widget.customer.id,
        profileNote: value.isEmpty ? null : value,
        version: widget.customer.version,
      );
      if (!mounted) return;
      Navigator.of(context).pop(saved);
    } catch (e) {
      if (!mounted) return;
      CrmScope.instance.onError(e);
      setState(() {
        _submitting = false;
        _error = crmErrorMessage(e, 'crm.customers.profile.error');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return CrmFormSheet(
      title: 'crm.customers.profile.title'.tr(),
      submitting: _submitting,
      error: _error,
      onSubmit: _submit,
      children: [
        CrmField(
          label: 'crm.customers.profile.field'.tr(),
          hint: 'crm.customers.profile.hint'.tr(args: {'max': kCrmCustomerProfileNoteMax}),
          child: TextField(
            controller: _text,
            minLines: 8,
            maxLines: 14,
            maxLength: kCrmCustomerProfileNoteMax,
            decoration: crmInputDecoration().copyWith(counterText: ''),
          ),
        ),
      ],
    );
  }
}
