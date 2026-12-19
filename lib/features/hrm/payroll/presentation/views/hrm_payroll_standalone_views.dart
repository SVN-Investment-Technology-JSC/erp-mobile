part of 'hrm_payroll_views.dart';

/// Màn hình Độc lập theo dõi Ứng & Thu hồi lương (salary advances)
class HrmSalaryAdvancesStandaloneView extends StatelessWidget {
  final List<HrmSalaryAdvanceItem> advances;
  final String Function(double?) formatCurrency;

  const HrmSalaryAdvancesStandaloneView({super.key, required this.advances, required this.formatCurrency});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'hrm_ops.payroll.advances.section_title'.tr(),
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                  ),
                  Text(
                    'hrm_ops.payroll.advances.section_subtitle'.tr(),
                    style: TextStyle(fontSize: 11, color: WebPalette.neutral500),
                  ),
                ],
              ),
              ElevatedButton.icon(
                onPressed: () {
                  ScaffoldMessenger.of(
                    context,
                  ).showSnackBar(SnackBar(content: Text('hrm_ops.payroll.advances.create_hint'.tr())));
                },
                icon: const Icon(LucideIcons.plus, size: 16),
                label: Text('hrm_ops.payroll.advances.create_btn'.tr(), style: TextStyle(fontSize: 12)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: WebPalette.neutral900,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  elevation: 0,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (advances.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(28),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: WebPalette.neutral200),
              ),
              child: Column(
                children: [
                  Icon(LucideIcons.receiptText, size: 40, color: WebPalette.neutral400),
                  SizedBox(height: 10),
                  Text(
                    'hrm_ops.payroll.advances.empty_title'.tr(),
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'hrm_ops.payroll.advances.empty_desc'.tr(),
                    style: TextStyle(fontSize: 11, color: WebPalette.neutral500),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: advances.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final adv = advances[index];
                return Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: WebPalette.neutral200),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            adv.employeeName,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.bold,
                              color: WebPalette.neutral900,
                            ),
                          ),
                          Text(
                            formatCurrency(adv.amount),
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: WebPalette.info500),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(adv.reason, style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral600)),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'hrm_ops.payroll.advances.repayment_period'.tr(args: {'period': adv.repaymentPeriod}),
                            style: const TextStyle(fontSize: 11, color: WebPalette.neutral500),
                          ),
                          Text(
                            'hrm_ops.payroll.advances.repaid'.tr(args: {'amount': formatCurrency(adv.repaidAmount)}),
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: WebPalette.success600X059669),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

/// Màn hình Phiếu lương cá nhân (Personal Payslips)
class HrmPersonalPayslipsView extends StatelessWidget {
  final List<HrmPayslipItem> payslips;
  final String Function(double?) formatCurrency;

  const HrmPersonalPayslipsView({super.key, required this.payslips, required this.formatCurrency});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'hrm_ops.payroll.payslip.title'.tr(),
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
          ),
          Text('hrm_ops.payroll.payslip.subtitle'.tr(), style: TextStyle(fontSize: 11, color: WebPalette.neutral500)),
          const SizedBox(height: 14),
          if (payslips.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(28),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: WebPalette.neutral200),
              ),
              child: Column(
                children: [
                  Icon(LucideIcons.receiptText, size: 40, color: WebPalette.neutral400),
                  SizedBox(height: 10),
                  Text(
                    'hrm_ops.payroll.payslip.empty_title'.tr(),
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'hrm_ops.payroll.payslip.empty_desc'.tr(),
                    style: TextStyle(fontSize: 11, color: WebPalette.neutral500),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: payslips.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final ps = payslips[index];
                return Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: WebPalette.neutral200),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            ps.period,
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: WebPalette.success50Xecfdf5,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              'hrm_ops.payroll.payslip.paid'.tr(),
                              style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: WebPalette.success600X059669),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      const Divider(color: WebPalette.neutral100),
                      const SizedBox(height: 6),
                      _buildPayslipLine('hrm_ops.payroll.payslip.base'.tr(), formatCurrency(ps.baseSalary)),
                      _buildPayslipLine(
                        'hrm_ops.payroll.payslip.allowances'.tr(),
                        formatCurrency(ps.allowances + ps.bonuses),
                      ),
                      _buildPayslipLine('hrm_ops.payroll.payslip.overtime'.tr(), formatCurrency(ps.overtimePay)),
                      _buildPayslipLine(
                        'hrm_ops.payroll.payslip.deductions'.tr(),
                        '-${formatCurrency(ps.deductions)}',
                        isDeduction: true,
                      ),
                      const SizedBox(height: 6),
                      const Divider(color: WebPalette.neutral100),
                      const SizedBox(height: 6),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'hrm_ops.payroll.payslip.net'.tr(),
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                          ),
                          Text(
                            formatCurrency(ps.netSalary),
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: WebPalette.info500),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _buildPayslipLine(String label, String value, {bool isDeduction = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500)),
          Text(
            value,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: isDeduction ? WebPalette.danger500 : WebPalette.neutral700,
            ),
          ),
        ],
      ),
    );
  }
}
