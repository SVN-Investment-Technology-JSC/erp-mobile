import 'package:power_quality_analysis/shared/utils/search_match.dart';
import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../../finance/domain/models/finance_models.dart';
import '../../../../finance/presentation/finance_routes.dart';
import '../../../data/models/procedure_models.dart';
import '../../../../../core/services/module_business_service.dart';
import '../../../../../core/theme/colors.dart';
import '../sheets/procedure_instance_detail_sheet.dart';

export '../components/procedure_attribute_form.dart';
export 'procedure_create_instance_dialog.dart';
export '../sheets/procedure_instance_detail_sheet.dart';

String formatProcedureDateTime(String? raw) {
  if (raw == null || raw.isEmpty) return '-';
  try {
    final dt = DateTime.parse(raw).toLocal();
    final day = dt.day.toString().padLeft(2, '0');
    final month = dt.month.toString().padLeft(2, '0');
    final year = dt.year;
    final hour = dt.hour.toString().padLeft(2, '0');
    final minute = dt.minute.toString().padLeft(2, '0');
    return '$hour:$minute $day/$month/$year';
  } catch (_) {
    return '-';
  }
}

Widget buildDetailRow(String label, String val) {
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 110,
          child: Text(label, style: const TextStyle(fontSize: 12, color: AppColors.slate500)),
        ),
        Expanded(
          child: Text(val, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF0F172A))),
        ),
      ],
    ),
  );
}

// Helper models & functions for RACI subject labels
class RoleSubjectInfo {
  final String title;
  final List<String> holderNames;
  RoleSubjectInfo({required this.title, this.holderNames = const []});
}

Map<String, RoleSubjectInfo> buildSubjectRoleLabels(Map<String, dynamic>? org) {
  final Map<String, RoleSubjectInfo> labels = {};
  if (org == null) return labels;

  final units = (org['units'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
  final members = (org['members'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
  final positions = (org['positions'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();

  for (final unit in units) {
    final id = unit['id']?.toString() ?? '';
    final name = unit['name']?.toString() ?? '';
    if (id.isNotEmpty && unit['typeCategory'] != 'position') {
      labels[id] = RoleSubjectInfo(title: name);
    }
  }

  final allPositions = <Map<String, dynamic>>[
    ...positions,
    ...units.where((u) => u['typeCategory'] == 'position'),
  ];

  for (final pos in allPositions) {
    final posId = pos['id']?.toString() ?? '';
    final posName = pos['name']?.toString() ?? '';
    if (posId.isEmpty) continue;

    final holders = members
        .where((m) => (m['positionId'] ?? m['unitId'])?.toString() == posId)
        .map((m) => m['displayName']?.toString() ?? '')
        .where((name) => name.isNotEmpty)
        .toSet()
        .toList();

    labels[posId] = RoleSubjectInfo(title: posName, holderNames: holders);
  }

  for (final member in members) {
    final userId = member['userId']?.toString() ?? member['id']?.toString() ?? '';
    final displayName = member['displayName']?.toString() ?? '';
    if (userId.isNotEmpty && !labels.containsKey(userId)) {
      labels[userId] = RoleSubjectInfo(title: displayName);
    }
  }

  return labels;
}

List<String> getPeopleForRole(String role, List<ProcedureRaciAssignment> assignments, Map<String, RoleSubjectInfo> labels, String? submitterName) {
  if (role == 'S' && submitterName != null && submitterName.isNotEmpty) {
    return [submitterName];
  }
  final people = <String>{};
  final roleAssignments = assignments.where((a) => a.role == role).toList();
  for (final asgn in roleAssignments) {
    final info = labels[asgn.subjectId];
    if (info != null && info.holderNames.isNotEmpty) {
      people.addAll(info.holderNames);
    } else if (info != null && info.title.isNotEmpty) {
      people.add(info.title);
    } else if (asgn.subjectLabel != null && asgn.subjectLabel!.isNotEmpty) {
      people.add(asgn.subjectLabel!);
    } else if (asgn.subjectId != null && asgn.subjectId!.isNotEmpty) {
      people.add(asgn.subjectId!);
    }
  }
  return people.toList();
}

Widget buildRaciRoleTag(String role, List<String> people) {
  if (people.isEmpty) return const SizedBox.shrink();
  final first = people.first;
  final rest = people.length - 1;

  Color roleBg = const Color(0xFFEFF6FF);
  Color roleColor = const Color(0xFF2563EB);
  if (role == 'S') {
    roleBg = const Color(0xFFFEF3C7);
    roleColor = const Color(0xFFB45309);
  } else if (role == 'A') {
    roleBg = const Color(0xFFF0FDF4);
    roleColor = const Color(0xFF16A34A);
  } else if (role == 'C') {
    roleBg = const Color(0xFFF5F3FF);
    roleColor = const Color(0xFF7C3AED);
  } else if (role == 'E') {
    roleBg = const Color(0xFFEEF2FF);
    roleColor = const Color(0xFF4F46E5);
  } else if (role == 'I') {
    roleBg = const Color(0xFFF1F5F9);
    roleColor = const Color(0xFF475569);
  }

  return Container(
    margin: const EdgeInsets.only(right: 6, bottom: 4),
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(6),
      border: Border.all(color: const Color(0xFFE2E8F0)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
          decoration: BoxDecoration(color: roleBg, borderRadius: BorderRadius.circular(4)),
          child: Text(role, style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: roleColor)),
        ),
        const SizedBox(width: 5),
        Text(first, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFF1E293B))),
        if (rest > 0) ...[
          const SizedBox(width: 4),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
            decoration: BoxDecoration(color: const Color(0xFFF1F5F9), borderRadius: BorderRadius.circular(4)),
            child: Text('+$rest', style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: Color(0xFF64748B))),
          ),
        ],
      ],
    ),
  );
}

Widget buildFinanceVoucherCard(BuildContext context, ProcedureInstanceStep step) {
  final voucher = step.financeVoucher;
  final integration = step.integration;
  final isPayment = integration?.voucherKind.toUpperCase() != 'RECEIPT' &&
      !step.name.toLowerCase().contains('phiếu thu');
  final kindLabel = isPayment ? 'Phiếu chi' : 'Phiếu thu';

  // Hồ sơ nhiều dự án: mỗi dự án một phiếu; hiện danh sách, bấm từng dòng mở đúng phiếu.
  if (voucher != null && voucher.vouchers.isNotEmpty) {
    return buildSplitFinanceVoucherList(context, voucher, kindLabel: kindLabel);
  }

  Color bgColor = const Color(0xFFEFF6FF);
  Color borderColor = const Color(0xFFBFDBFE);
  Color iconColor = const Color(0xFF2563EB);
  String title = 'Chờ Tài chính tạo phiếu';
  String? detail;

  if (voucher != null) {
    switch (voucher.state) {
      case 'requested':
        bgColor = const Color(0xFFF8FAFC);
        borderColor = const Color(0xFFE2E8F0);
        iconColor = const Color(0xFF64748B);
        title = (voucher.code != null && voucher.code!.isNotEmpty)
            ? '${voucher.code} · Chờ cập nhật phiếu'
            : 'Chờ Tài chính tạo phiếu';
        break;
      case 'linked':
        bgColor = const Color(0xFFEFF6FF);
        borderColor = const Color(0xFFBFDBFE);
        iconColor = const Color(0xFF2563EB);
        title = voucher.code ?? 'Phiếu liên kết';
        final parts = <String>[];
        parts.add('Chờ ghi sổ');
        if (voucher.amount != null) {
          parts.add(NumberFormat.currency(locale: 'vi_VN', symbol: 'đ', decimalDigits: 0).format(voucher.amount));
        }
        detail = parts.join(' · ');
        break;
      case 'posted':
        bgColor = const Color(0xFFF0FDF4);
        borderColor = const Color(0xFFBBF7D0);
        iconColor = const Color(0xFF16A34A);
        title = voucher.code ?? 'Đã ghi sổ';
        final parts = <String>[];
        parts.add(voucher.postedByName != null ? 'Đã ghi sổ bởi ${voucher.postedByName}' : 'Đã ghi sổ');
        if (voucher.amount != null) {
          parts.add(NumberFormat.currency(locale: 'vi_VN', symbol: 'đ', decimalDigits: 0).format(voucher.amount));
        }
        detail = parts.join(' · ');
        break;
      case 'returned':
        bgColor = const Color(0xFFFFFBEB);
        borderColor = const Color(0xFFFDE68A);
        iconColor = const Color(0xFFD97706);
        title = 'Kế toán đã trả hồ sơ';
        if (voucher.returnedReason != null && voucher.returnedReason!.isNotEmpty) {
          detail = 'Lý do: ${voucher.returnedReason}';
        }
        break;
      default:
        bgColor = const Color(0xFFEFF6FF);
        borderColor = const Color(0xFFBFDBFE);
        iconColor = const Color(0xFF2563EB);
        title = voucher.code ?? 'Phiếu liên kết';
        break;
    }
  }

  return Container(
    margin: const EdgeInsets.only(top: 8, bottom: 6),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(
      color: bgColor,
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: borderColor),
    ),
    child: Row(
      children: [
        Container(
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: borderColor),
          ),
          child: Icon(Icons.account_balance_outlined, size: 18, color: iconColor),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'BƯỚC TÀI CHÍNH · ${kindLabel.toUpperCase()}',
                style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Color(0xFF64748B), letterSpacing: 0.3),
              ),
              const SizedBox(height: 2),
              Text(
                title,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              if (detail != null && detail.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  detail,
                  style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: 8),
        InkWell(
          onTap: () {
            if (voucher?.voucherId != null && voucher!.voucherId!.isNotEmpty) {
              FinanceRoutes.openVoucherDetail(context, voucher.voucherId!);
            } else {
              FinanceRoutes.openVoucherList(
                context,
                isPayment ? FinanceVoucherKind.payment : FinanceVoucherKind.receipt,
                initialScope: 'procedure',
              );
            }
          },
          borderRadius: BorderRadius.circular(6),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: const Color(0xFF93C5FD)),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.open_in_new_rounded, size: 13, color: Color(0xFF2563EB)),
                SizedBox(width: 4),
                Text(
                  'Mở phiếu',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF2563EB)),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

// 2. Chi tiết hồ sơ tương tác (Đồng bộ 100% với Web)
void showProcedureDetailSheet({
  required BuildContext context,
  required ProcedureInstance initialItem,
  required ModuleBusinessService service,
  required VoidCallback onDataChanged,
}) {
  showAppModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => ProcedureDetailSheetWidget(
      initialItem: initialItem,
      service: service,
      onDataChanged: onDataChanged,
    ),
  );
}

// 3. Dialog xác nhận hành động bước (Approve, Complete, Return, Reject)
void handleProcedureActionDialog({
  required BuildContext context,
  required ModuleBusinessService service,
  required ProcedureInstance item,
  required String action,
  required ValueChanged<ProcedureInstance> onUpdated,
}) {
  final commentController = TextEditingController();
  String actionLabel = 'procedure.action.complete'.tr();
  Color confirmColor = const Color(0xFF2563EB);

  if (action == 'approve') {
    actionLabel = 'common.approve'.tr();
    confirmColor = const Color(0xFF16A34A);
  } else if (action == 'return') {
    actionLabel = 'procedure.action.return'.tr();
    confirmColor = const Color(0xFFD97706);
  } else if (action == 'reject') {
    actionLabel = 'common.reject'.tr();
    confirmColor = const Color(0xFFDC2626);
  }

  showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text('procedure.action.confirm_title'.tr(args: {'action': actionLabel}), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('procedure.action.confirm_message'.tr(args: {'action': actionLabel, 'code': item.code})),
          const SizedBox(height: 12),
          TextField(
            controller: commentController,
            decoration: InputDecoration(
              hintText: 'procedure.action.comment_hint'.tr(),
              hintStyle: const TextStyle(fontSize: 13, color: AppColors.slate400),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            ),
            maxLines: 2,
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text('common.cancel'.tr())),
        ElevatedButton(
          onPressed: () async {
            Navigator.pop(ctx);
            final updated = await service.applyProcedureAction(
              instanceId: item.id,
              action: action,
              comment: commentController.text.trim(),
            );
            if (updated != null) {
              onUpdated(updated);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('procedure.action.success'.tr(args: {'action': actionLabel}))),
                );
              }
            } else {
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('procedure.action.failed'.tr())),
                );
              }
            }
          },
          style: ElevatedButton.styleFrom(backgroundColor: confirmColor, foregroundColor: Colors.white),
          child: Text(actionLabel),
        ),
      ],
    ),
  );
}

// 4. Modal chọn quy trình cho sơ đồ luồng
void showProcedureSelectorBottomSheet({
  required BuildContext context,
  required List<ProcedureDefinition> definitions,
  required String? selectedDefinitionId,
  required ValueChanged<String> onSelected,
}) {
  String query = '';
  final searchController = TextEditingController();

  showAppModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (context, setSheetState) {
          // Dạng %text%: chứa chữ ở bất kỳ vị trí nào của tên/mã, không phân biệt dấu; nhiều từ thì đủ mọi từ.
          final filtered = definitions.where((d) => matchesSearch(query, [d.name, d.code])).toList();

          return Container(
            height: MediaQuery.of(context).size.height * 0.75,
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
            ),
            child: Column(
              children: [
                Center(
                  child: Container(
                    margin: const EdgeInsets.only(top: 10, bottom: 8),
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(color: const Color(0xFFCBD5E1), borderRadius: BorderRadius.circular(2)),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Row(
                    children: [
                      const Text(
                        'Chọn quy trình để xem luồng',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                      ),
                      const Spacer(),
                      IconButton(
                        icon: const Icon(Icons.close, size: 20, color: AppColors.slate500),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        onPressed: () => Navigator.pop(context),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  child: TextField(
                    controller: searchController,
                    onChanged: (val) => setSheetState(() => query = val),
                    decoration: InputDecoration(
                      hintText: 'Tìm kiếm quy trình...',
                      hintStyle: const TextStyle(fontSize: 13, color: AppColors.slate400),
                      prefixIcon: const Icon(Icons.search, size: 18, color: AppColors.slate400),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Expanded(
                  child: filtered.isEmpty
                      ? Center(
                          child: Text(
                            'procedure.selector.empty'.tr(),
                            style: const TextStyle(fontSize: 13, color: AppColors.slate500),
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          itemCount: filtered.length,
                          separatorBuilder: (_, _) => const Divider(height: 1, color: Color(0xFFF1F5F9)),
                          itemBuilder: (context, index) {
                            final def = filtered[index];
                            final isSelected = def.id == selectedDefinitionId;
                            final isPublished = def.status.toLowerCase() == 'published';

                            return Material(
                              color: Colors.transparent,
                              child: InkWell(
                                onTap: () {
                                  onSelected(def.id);
                                  Navigator.pop(context);
                                },
                                borderRadius: BorderRadius.circular(8),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                                  decoration: BoxDecoration(
                                    color: isSelected ? const Color(0xFFEFF6FF) : Colors.transparent,
                                    borderRadius: BorderRadius.circular(8),
                                    border: isSelected ? Border.all(color: const Color(0xFF93C5FD)) : null,
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.alt_route,
                                        size: 18,
                                        color: isSelected ? const Color(0xFF2563EB) : const Color(0xFF64748B),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              def.name,
                                              style: TextStyle(
                                                fontSize: 13,
                                                fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                                                color: isSelected ? const Color(0xFF1D4ED8) : const Color(0xFF0F172A),
                                              ),
                                            ),
                                            const SizedBox(height: 3),
                                            Row(
                                              children: [
                                                Text(
                                                  'procedure.selector.steps_count'.tr(args: {'count': def.steps.length}),
                                                  style: const TextStyle(fontSize: 11, color: AppColors.slate500),
                                                ),
                                                const SizedBox(width: 6),
                                                const Text('·', style: TextStyle(color: AppColors.slate400)),
                                                const SizedBox(width: 6),
                                                Container(
                                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                                  decoration: BoxDecoration(
                                                    color: isPublished ? const Color(0xFFECFDF5) : const Color(0xFFFFFBEB),
                                                    borderRadius: BorderRadius.circular(4),
                                                    border: Border.all(
                                                      color: isPublished ? const Color(0xFFA7F3D0) : const Color(0xFFFDE68A),
                                                    ),
                                                  ),
                                                  child: Text(
                                                    isPublished ? 'procedure.selector.published'.tr() : 'procedure.selector.draft'.tr(),
                                                    style: TextStyle(
                                                      fontSize: 10,
                                                      fontWeight: FontWeight.bold,
                                                      color: isPublished ? const Color(0xFF059669) : const Color(0xFFD97706),
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                      if (isSelected)
                                        const Icon(Icons.check_circle_rounded, size: 20, color: Color(0xFF2563EB)),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          );
        },
      );
    },
  );
}


/// Thẻ bước Tài chính tách theo dự án: "k/N phiếu đã ghi sổ" và từng phiếu (dự án, số tiền, mã, trạng thái).
Widget buildSplitFinanceVoucherList(BuildContext context, ProcedureStepFinanceVoucher voucher, {required String kindLabel}) {
  const states = {'requested': 'Chờ tạo phiếu', 'linked': 'Chờ ghi sổ', 'posted': 'Đã ghi sổ', 'cancelled': 'Đã huỷ'};
  final money = NumberFormat.currency(locale: 'vi_VN', symbol: 'đ', decimalDigits: 0);
  final live = voucher.vouchers.where((item) => item.isLive).toList();
  final posted = live.where((item) => item.state == 'posted').length;
  return Container(
    margin: const EdgeInsets.only(top: 8, bottom: 6),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(
      color: const Color(0xFFEFF6FF),
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: const Color(0xFFBFDBFE)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'BƯỚC TÀI CHÍNH · ${kindLabel.toUpperCase()}',
          style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Color(0xFF64748B), letterSpacing: 0.3),
        ),
        const SizedBox(height: 2),
        Text(
          'Đã ghi sổ $posted/${live.length} phiếu${voucher.amount != null ? ' · ${money.format(voucher.amount)}' : ''}',
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
        ),
        const SizedBox(height: 6),
        for (final item in voucher.vouchers)
          InkWell(
            onTap: item.voucherId == null || !item.isLive ? null : () => FinanceRoutes.openVoucherDetail(context, item.voucherId!),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${item.projectCode}${item.projectName != null ? ' · ${item.projectName}' : ''}',
                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Color(0xFF0F172A)),
                        ),
                        Text(
                          [item.code ?? 'Chờ tạo phiếu', states[item.state] ?? item.state, if (item.cancelledReason != null) item.cancelledReason!].join(' · '),
                          style: TextStyle(
                            fontSize: 11.5,
                            color: item.state == 'posted' ? const Color(0xFF16A34A) : const Color(0xFF64748B),
                            decoration: item.isLive ? null : TextDecoration.lineThrough,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    (item.amount ?? item.requestedAmount) == null ? '—' : money.format(item.amount ?? item.requestedAmount),
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                  if (item.voucherId != null && item.isLive) const Icon(Icons.chevron_right, size: 18, color: Color(0xFF2563EB)),
                ],
              ),
            ),
          ),
      ],
    ),
  );
}
