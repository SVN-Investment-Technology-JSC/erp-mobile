import 'package:flutter/material.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../data/models/workspace_models.dart';
import '../../controllers/workspace_controller.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class WorkspaceCustomersTabView extends StatelessWidget {
  final WorkspaceController controller;
  final ValueChanged<CustomerItem> onCustomerTap;

  const WorkspaceCustomersTabView({
    super.key,
    required this.controller,
    required this.onCustomerTap,
  });

  String _formatDate(DateTime? dt) {
    if (dt == null) return '—';
    return '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}';
  }

  @override
  Widget build(BuildContext context) {
    final customers = controller.customers;
    final filtered = customers.where((c) {
      if (controller.customerSearch.isNotEmpty) {
        final q = controller.customerSearch.toLowerCase();
        if (!c.name.toLowerCase().contains(q) && !c.code.toLowerCase().contains(q)) return false;
      }
      return true;
    }).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: WebPalette.neutral200),
            ),
            child: TextField(
              onChanged: controller.setCustomerSearch,
              style: const TextStyle(fontSize: 13),
              decoration: InputDecoration(
                hintText: 'workspace.customer.search_hint'.tr(),
                hintStyle: const TextStyle(fontSize: 12.5, color: WebPalette.neutral400),
                prefixIcon: const Icon(LucideIcons.search, size: 18, color: WebPalette.neutral500),
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              ),
            ),
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
            children: [

        if (filtered.isEmpty)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 50),
            alignment: Alignment.center,
            child: Column(
              children: [
                const Icon(LucideIcons.building2, size: 44, color: WebPalette.neutral400),
                const SizedBox(height: 8),
                Text('workspace.customer.empty'.tr(), style: const TextStyle(color: WebPalette.neutral500, fontSize: 13)),
              ],
            ),
          )
        else
          for (final c in filtered) ...[
            _buildCustomerCard(c),
            const SizedBox(height: 10),
          ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCustomerCard(CustomerItem customer) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: WebPalette.neutral200),
      ),
      child: InkWell(
        onTap: () => onCustomerTap(customer),
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: WebPalette.neutral100Xeff6ff,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: WebPalette.info200Xbfdbfe),
                    ),
                    child: Text(
                      customer.code,
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: WebPalette.info600X1d4ed8),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: WebPalette.neutral100,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      'workspace.customer.counts'.tr(args: {'contracts': customer.contractCount, 'projects': customer.projectCount}),
                      style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: WebPalette.neutral600),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                customer.name,
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
              ),
              if (customer.note != null && customer.note!.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  customer.note!,
                  style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    'workspace.customer.created_at'.tr(args: {'date': _formatDate(customer.createdAt)}),
                    style: const TextStyle(fontSize: 10.5, color: WebPalette.neutral400),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('workspace.customer.view_contracts'.tr(), style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: WebPalette.info500)),
                      const SizedBox(width: 3),
                      const Icon(LucideIcons.chevronRight, size: 10, color: WebPalette.info500),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
