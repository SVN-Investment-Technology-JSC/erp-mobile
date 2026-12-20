import 'package:flutter/material.dart';
import '../components/profile_common_widgets.dart';
import '../../../../../core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class BankTaxTabContent extends StatelessWidget {
  final Map<String, dynamic>? profile;
  final List<dynamic> dependents;
  final VoidCallback onAddDependent;
  final void Function(String id, String name) onDeleteDependent;

  const BankTaxTabContent({
    super.key,
    required this.profile,
    required this.dependents,
    required this.onAddDependent,
    required this.onDeleteDependent,
  });

  @override
  Widget build(BuildContext context) {
    final userFullName = profile?['fullName']?.toString() ??
        profile?['full_name']?.toString() ??
        '—';

    final bankName = profile?['bankName']?.toString() ?? profile?['bank_name']?.toString();
    final bankBranch = profile?['bankBranch']?.toString() ?? profile?['bank_branch']?.toString();
    final bankAccount = profile?['bankAccountNumber']?.toString() ?? profile?['bank_account_number']?.toString();
    final taxCode = profile?['taxCode']?.toString() ?? profile?['tax_code']?.toString();
    final bhxh = profile?['socialInsuranceNumber']?.toString() ?? profile?['social_insurance_number']?.toString();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 1. Thông tin ngân hàng nhận lương (Web 1:1)
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: WebPalette.neutral200),
          ),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(LucideIcons.landmark, size: 20, color: WebPalette.info500X4338ca),
                  const SizedBox(width: 8),
                  Text(
                    'profile.bank.title'.tr(),
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.bold,
                      color: WebPalette.neutral900,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Row 1: Ngân hàng & Số tài khoản
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: buildWebInputDisplayField('profile.bank.bank_name'.tr(), bankName)),
                  const SizedBox(width: 12),
                  Expanded(child: buildWebInputDisplayField('profile.bank.account_number'.tr(), bankAccount, icon: LucideIcons.creditCard)),
                ],
              ),
              const SizedBox(height: 12),

              // Row 2: Chủ tài khoản & Chi nhánh
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: buildWebInputDisplayField('profile.bank.account_holder'.tr(), userFullName, icon: LucideIcons.user)),
                  const SizedBox(width: 12),
                  Expanded(child: buildWebInputDisplayField('profile.bank.branch'.tr(), bankBranch, icon: LucideIcons.mapPin)),
                ],
              ),
              const SizedBox(height: 12),

              // Row 3: Mã số thuế cá nhân & Số sổ BHXH
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: buildWebInputDisplayField('profile.bank.tax_code'.tr(), taxCode)),
                  const SizedBox(width: 12),
                  Expanded(child: buildWebInputDisplayField('profile.bank.social_insurance_no'.tr(), bhxh)),
                ],
              ),
              const SizedBox(height: 16),

              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 1),
                    child: Icon(LucideIcons.shield, size: 15, color: WebPalette.neutral500),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'profile.bank.security_note'.tr(),
                      style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500, height: 1.35),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // 2. Người thân và gia đình (Family & Dependents)
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: WebPalette.neutral200),
          ),
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('profile.bank.dependents_title'.tr(), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: WebPalette.neutral900)),
                  ElevatedButton.icon(
                    onPressed: onAddDependent,
                    icon: const Icon(LucideIcons.plus, size: 13),
                    label: Text('profile.bank.add_dependent'.tr(), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: WebPalette.info500,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                      elevation: 0,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                'profile.bank.dependents_note'.tr(),
                style: const TextStyle(fontSize: 11, color: WebPalette.neutral500),
              ),
              const SizedBox(height: 12),
              const Divider(color: WebPalette.neutral100, height: 1),
              const SizedBox(height: 10),

              if (dependents.isEmpty)
                Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      'profile.bank.no_dependents'.tr(),
                      style: const TextStyle(fontSize: 12, color: WebPalette.neutral400),
                    ),
                  ),
                )
              else
                ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: dependents.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (ctx, idx) {
                    final dep = dependents[idx];
                    final name = dep['fullName']?.toString() ?? dep['full_name']?.toString() ?? 'profile.bank.default_dependent_name'.tr();
                    final relation = dep['relationship']?.toString() ?? 'profile.bank.default_relation'.tr();
                    final dob = dep['dateOfBirth']?.toString() ?? dep['date_of_birth']?.toString() ?? '----';
                    final phone = dep['phone']?.toString() ?? '----';
                    final tax = dep['taxCode']?.toString() ?? dep['tax_code']?.toString() ?? '----';
                    final id = dep['id']?.toString() ?? idx.toString();

                    return Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: WebPalette.neutral50,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: WebPalette.neutral200),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: WebPalette.neutral100Xeff6ff,
                              shape: BoxShape.circle,
                              border: Border.all(color: WebPalette.info100Xdbeafe),
                            ),
                            alignment: Alignment.center,
                            child: const Icon(LucideIcons.users, size: 18, color: WebPalette.info500),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(name, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: WebPalette.neutral900)),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                                      decoration: BoxDecoration(
                                        color: WebPalette.neutral100Xeef2ff,
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(profileRelationLabel(relation), style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: WebPalette.info500X4f46e5)),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'profile.bank.dependent_info'.tr(args: {'dob': dob, 'phone': phone, 'tax': tax != '----' ? '• ${'profile.bank.tax_short'.tr()}: $tax' : ''}),
                                  style: const TextStyle(fontSize: 10.5, color: WebPalette.neutral500),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: const Icon(LucideIcons.trash2, size: 18, color: WebPalette.danger400Xef4444),
                            onPressed: () => onDeleteDependent(id, name),
                            tooltip: 'profile.bank.delete_dependent'.tr(),
                          ),
                        ],
                      ),
                    );
                  },
                ),
            ],
          ),
        ),
      ],
    );
  }
}
