import 'package:flutter/material.dart';
import '../components/profile_common_widgets.dart';
import '../components/career_event_timeline_item.dart';
import '../../../data/models/self_service_models.dart';
import '../../../../../core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class ProfileWorkHistoryTabContent extends StatelessWidget {
  final Map<String, dynamic>? profile;
  final Map<String, dynamic>? reportingOverview;
  final List<Map<String, dynamic>> careerEvents;
  final List<dynamic> contracts;
  final String department;
  final String position;
  final String Function(dynamic raw) formatDate;

  const ProfileWorkHistoryTabContent({
    super.key,
    required this.profile,
    required this.reportingOverview,
    required this.careerEvents,
    required this.contracts,
    required this.department,
    required this.position,
    required this.formatDate,
  });

  @override
  Widget build(BuildContext context) {
    final employmentStatus = profile?['employmentStatus']?.toString() ?? 'OFFICIAL';
    final statusLabel = employmentStatus == 'OFFICIAL'
        ? 'profile.screen.status_official'.tr()
        : (employmentStatus == 'PROBATION' ? 'profile.screen.status_probation'.tr() : 'profile.screen.status_active'.tr());

    final resolvedManager = reportingOverview?['manager'] as Map<String, dynamic>?;
    final managerName = resolvedManager?['name']?.toString() ?? profile?['directManagerName']?.toString();
    final managerTitle = resolvedManager?['title']?.toString() ?? profile?['directManagerTitle']?.toString() ?? 'profile.work.default_manager_title'.tr();
    final directManagerStr = (managerName != null && managerName.trim().isNotEmpty)
        ? '$managerName ($managerTitle)'
        : 'profile.work.default_manager'.tr();

    final List<Map<String, dynamic>> eventsList = [];
    if (careerEvents.isNotEmpty) {
      eventsList.addAll(careerEvents);
    } else if (contracts.isNotEmpty) {
      for (final c in contracts) {
        final rawType = c['contractType']?.toString() ?? c['type']?.toString() ?? '';
        final title = rawType == 'INDEFINITE'
            ? 'profile.work.contract_indefinite'.tr()
            : (rawType == 'DEFINITE'
                ? 'profile.work.contract_definite'.tr()
                : (rawType == 'PROBATION'
                    ? 'profile.work.contract_probation'.tr()
                    : (c['title']?.toString() ?? 'profile.work.contract_labor'.tr())));
        eventsList.add({
          'id': c['id']?.toString() ?? c['contractCode']?.toString(),
          'source': 'CONTRACT',
          'title': title,
          'reference': c['contractCode']?.toString() ?? c['code']?.toString() ?? '',
          'effectiveDate': c['effectiveFrom']?.toString() ?? '',
          'endDate': c['effectiveTo']?.toString(),
          'note': c['note']?.toString() ?? (c['description']?.toString() ?? ''),
        });
      }
    }

    final events = parseCareerEvents(eventsList);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 1. Notice Admin Banner (Web 1:1)
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: WebPalette.neutral100Xeff6ff,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: WebPalette.info100Xdbeafe),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 2),
                child: Icon(LucideIcons.info, size: 16, color: WebPalette.info500),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'profile.work.admin_notice'.tr(),
                  style: const TextStyle(fontSize: 11, color: WebPalette.info700X1e40af, height: 1.35),
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: WebPalette.info300X93c5fd),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(LucideIcons.badgeCheck, size: 11, color: WebPalette.info500),
                    SizedBox(width: 3),
                    Text('profile.work.verified'.tr(), style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: WebPalette.info600X1d4ed8)),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 2. Cơ cấu tổ chức và vị trí công tác (Web 1:1)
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
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: WebPalette.neutral100Xeff6ff,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: WebPalette.info100Xdbeafe),
                    ),
                    child: const Icon(LucideIcons.building2, size: 20, color: WebPalette.info900X021e73),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                'profile.work.org_structure_title'.tr(),
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: WebPalette.primary100Xfef3c7,
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(color: WebPalette.primary300Xfde68a),
                              ),
                              child: Text(
                                statusLabel,
                                style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: WebPalette.warning800X92400e),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const Divider(color: WebPalette.neutral100, height: 1),
              const SizedBox(height: 6),

              buildWebDataRow(context, 'profile.work.company'.tr(), profile?['companyName']?.toString() ?? 'profile.work.default_company'.tr()),
              buildWebDataRow(context, 'profile.work.division'.tr(), profile?['division']?.toString() ?? 'profile.work.default_division'.tr()),
              buildWebDataRow(context, 'profile.work.department'.tr(), department.isNotEmpty ? department : (profile?['department']?.toString() ?? 'profile.work.default_department'.tr())),
              buildWebDataRow(context, 'profile.work.team'.tr(), profile?['team']?.toString() ?? '----'),
              buildWebDataRow(context, 'profile.work.work_location'.tr(), profile?['workLocation']?.toString() ?? '----'),
              buildWebDataRow(context, 'profile.work.job_title'.tr(), position.isNotEmpty ? position : (profile?['positionTitle']?.toString() ?? 'profile.work.default_job_title'.tr())),
              buildWebDataRow(context, 'profile.work.appointment_effective'.tr(), formatDate(profile?['officialDate'] ?? profile?['joinDate'] ?? profile?['appointmentDate'] ?? '2019-01-01')),
              buildWebDataRow(context, 'profile.work.direct_manager'.tr(), directManagerStr),
              if (profile?['note'] != null && profile!['note'].toString().isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  'profile.work.responsibility_scope'.tr(args: {'note': profile!['note']}),
                  style: const TextStyle(fontSize: 11, color: WebPalette.neutral500),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),

        // 3. Lịch sử bổ nhiệm và công tác (Web 1:1 Timeline)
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
                children: [
                  Container(
                    width: 3.5,
                    height: 15,
                    decoration: BoxDecoration(
                      color: WebPalette.warning600Xd97706,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'profile.work.history_title'.tr(),
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: WebPalette.neutral900, letterSpacing: 0.3),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: WebPalette.neutral100,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: WebPalette.neutral200),
                    ),
                    child: Text(
                      'profile.work.events_count'.tr(args: {'count': events.length}),
                      style: const TextStyle(fontSize: 10, color: WebPalette.neutral600, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const Divider(color: WebPalette.neutral100, height: 1),
              const SizedBox(height: 14),

              if (events.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  child: Center(
                    child: Text('profile.work.history_empty'.tr(), style: const TextStyle(fontSize: 12, color: WebPalette.neutral400)),
                  ),
                )
              else
                ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: events.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (context, idx) => CareerEventTimelineItem(
                    event: events[idx],
                    isFirst: idx == 0,
                    formatDate: formatDate,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // 4. Hợp đồng và phụ lục (Web 1:1 HrmContractPanel)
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
                  Text('profile.work.contracts_title'.tr(), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: WebPalette.neutral900)),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: WebPalette.neutral100,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text('profile.work.contracts_count'.tr(args: {'count': contracts.length}), style: const TextStyle(fontSize: 10, color: WebPalette.neutral600, fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text('profile.work.contracts_subtitle'.tr(), style: const TextStyle(fontSize: 11, color: WebPalette.neutral500)),
              const SizedBox(height: 12),
              const Divider(color: WebPalette.neutral100, height: 1),
              const SizedBox(height: 12),

              if (contracts.isEmpty)
                Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Column(
                      children: [
                        Icon(LucideIcons.fileText, size: 28, color: WebPalette.neutral300),
                        SizedBox(height: 6),
                        Text('profile.work.contracts_empty'.tr(), style: const TextStyle(fontSize: 12, color: WebPalette.neutral400)),
                      ],
                    ),
                  ),
                )
              else
                ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: contracts.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, idx) {
                    final c = contracts[idx];
                    final code = c['contractCode']?.toString() ?? c['code']?.toString() ?? '--';
                    final status = c['status']?.toString() ?? 'DRAFT';
                    final rawType = c['contractType']?.toString() ?? c['type']?.toString() ?? '';
                    final typeLabel = rawType == 'DEFINITE'
                        ? 'profile.work.type_definite'.tr()
                        : rawType == 'INDEFINITE'
                            ? 'profile.work.type_indefinite'.tr()
                            : rawType == 'PROBATION'
                                ? 'profile.work.type_probation'.tr()
                                : rawType == 'AMENDMENT'
                                    ? 'profile.work.type_amendment'.tr()
                                    : (rawType.isNotEmpty ? rawType : 'profile.work.contract_labor'.tr());
                    final from = c['effectiveFrom']?.toString() ?? '';
                    final to = c['effectiveTo']?.toString() ?? '';
                    final range = from.isNotEmpty ? (to.isNotEmpty ? '$from ~ $to' : 'profile.work.range_from'.tr(args: {'from': from})) : 'profile.work.no_effective_date'.tr();
                    final isDraft = status == 'DRAFT';
                    final isActive = status == 'ACTIVE';

                    return Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: isDraft ? WebPalette.primary50 : WebPalette.neutral50,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: isDraft ? WebPalette.primary300Xfde68a : WebPalette.neutral200,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Row(
                                  children: [
                                    Text(
                                      code,
                                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                                    ),
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: isActive
                                            ? WebPalette.success50Xdcfce7
                                            : isDraft
                                                ? WebPalette.primary100Xfef3c7
                                                : WebPalette.neutral100,
                                        borderRadius: BorderRadius.circular(4),
                                        border: Border.all(
                                          color: isActive
                                              ? WebPalette.success300X86efac
                                              : isDraft
                                                  ? WebPalette.primary400Xfcd34d
                                                  : WebPalette.neutral300,
                                        ),
                                      ),
                                      child: Text(
                                        isActive
                                            ? 'profile.work.status_issued'.tr()
                                            : isDraft
                                                ? 'profile.work.status_draft'.tr()
                                                : status,
                                        style: TextStyle(
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.bold,
                                          color: isActive
                                              ? WebPalette.success600X15803d
                                              : isDraft
                                                  ? WebPalette.warning700Xb45309
                                                  : WebPalette.neutral600,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Text(
                                typeLabel,
                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: WebPalette.info500),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              const Icon(LucideIcons.calendar, size: 12, color: WebPalette.neutral500),
                              const SizedBox(width: 4),
                              Text(range, style: const TextStyle(fontSize: 11, color: WebPalette.neutral500)),
                            ],
                          ),
                          if (c['note'] != null && c['note'].toString().isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              'profile.work.note_prefix'.tr(args: {'note': c['note']}),
                              style: const TextStyle(fontSize: 10.5, fontStyle: FontStyle.italic, color: WebPalette.neutral400),
                            ),
                          ],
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
