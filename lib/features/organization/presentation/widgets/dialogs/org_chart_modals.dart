import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'package:flutter/material.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../../auth/data/models/platform_models.dart';
import '../../../../auth/data/services/platform_service.dart';
import 'package:provider/provider.dart';
import '../../../../auth/presentation/providers/auth_provider.dart';
import '../../../../../shared/widgets/user_avatar.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

Widget buildOrgCategoryOption({
  required String label,
  required bool isSelected,
  required VoidCallback onTap,
}) {
  return InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(8),
    child: Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
      decoration: BoxDecoration(
        color: isSelected ? WebPalette.neutral100Xeff6ff : Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isSelected ? WebPalette.info500 : WebPalette.neutral300,
          width: isSelected ? 1.5 : 1,
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            isSelected ? LucideIcons.circleDot : LucideIcons.circle,
            size: 16,
            color: isSelected ? WebPalette.info500 : WebPalette.neutral400,
          ),
          const SizedBox(width: 8),
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
              color: isSelected ? WebPalette.info600X1d4ed8 : WebPalette.neutral700,
            ),
          ),
        ],
      ),
    ),
  );
}

InputDecoration buildOrgInputDecoration(String hint) {
  return InputDecoration(
    hintText: hint,
    hintStyle: const TextStyle(fontSize: 12.5, color: WebPalette.neutral400),
    filled: true,
    fillColor: Colors.white,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: const BorderSide(color: WebPalette.neutral300),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: const BorderSide(color: WebPalette.neutral300),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: const BorderSide(color: WebPalette.info500, width: 1.5),
    ),
    contentPadding: const EdgeInsets.all(12),
  );
}

void showOrgNodeDetailBottomSheet(
  BuildContext context, {
  required OrgNode node,
  required OrganizationSnapshot snapshot,
  required PlatformService platformService,
  required VoidCallback onRefreshSnapshot,
  required void Function(OrgNode node) onSelectNode,
  required void Function({OrgNode? existingNode, String? parentNodeId, String? defaultCategory}) onOpenAddOrEditDialog,
  required void Function(OrgNode node) onConfirmDeleteNode,
}) {
  final auth = Provider.of<AuthProvider>(context, listen: false);
  final canCreateOrg = auth.canCreateOrganization;
  final canUpdateOrg = auth.canUpdateOrganization;
  final canDeleteOrg = auth.canDeleteOrganization;
  final nameCtrl = TextEditingController(text: node.name);
  final codeCtrl = TextEditingController(text: node.code);
  final descCtrl = TextEditingController(text: node.description ?? '');
  String selectedCategory = (node.nodeTypeId == 'nt-pos-lead' || node.nodeTypeId == 'nt-pos-exec') ? 'position' : 'unit';
  String? selectedParentId = node.parentId;

  final availableParents = snapshot.nodes.where((n) => n.id != node.id).toList();

  // Find subordinate positions under this unit node
  final subordinatePositions = snapshot.nodes.where((n) {
    return n.parentId == node.id && (n.nodeTypeId == 'nt-pos-lead' || n.nodeTypeId == 'nt-pos-exec');
  }).toList();

  // Personnel assigned if this is a position
  final positionAssignments = snapshot.assignments.where((a) => a.nodeId == node.id && a.status == 'active').toList();

  showAppModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setModalState) => Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(ctx).size.height * 0.88,
        ),
        padding: EdgeInsets.only(
          top: 16,
          left: 20,
          right: 20,
          bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
        ),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Handle bar
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: WebPalette.neutral300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // Header matching Web: THUỘC TÍNH CHI TIẾT + Badge
              Row(
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Icon(LucideIcons.slidersHorizontal, size: 17, color: WebPalette.info500),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'org_chart.props_title'.tr(),
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.5,
                              color: WebPalette.neutral900,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: selectedCategory == 'unit' ? WebPalette.neutral100Xeff6ff : WebPalette.neutral100Xf0fdf4,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: selectedCategory == 'unit' ? WebPalette.info200Xbfdbfe : WebPalette.success100Xbbf7d0,
                      ),
                    ),
                    child: Text(
                      selectedCategory == 'unit' ? 'org_chart.type_unit_caps'.tr() : 'org_chart.type_position_caps'.tr(),
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.bold,
                        color: selectedCategory == 'unit' ? WebPalette.info500 : WebPalette.success500,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'org_chart.props_desc'.tr(),
                style: TextStyle(fontSize: 11.5, color: WebPalette.neutral500),
              ),
              const SizedBox(height: 16),
              const Divider(height: 1, color: WebPalette.neutral200),
              const SizedBox(height: 14),

              // 1. Phân loại đối tượng (Radio Switch Web-matched)
              Text('org_chart.category_label'.tr(), style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: WebPalette.neutral700)),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: buildOrgCategoryOption(
                      label: 'org_chart.unit'.tr(),
                      isSelected: selectedCategory == 'unit',
                      onTap: () => setModalState(() => selectedCategory = 'unit'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: buildOrgCategoryOption(
                      label: 'org_chart.position'.tr(),
                      isSelected: selectedCategory == 'position',
                      onTap: () => setModalState(() => selectedCategory = 'position'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // 2. Tên đơn vị / Chức danh
              Text('org_chart.name_label'.tr(), style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: WebPalette.neutral700)),
              const SizedBox(height: 6),
              TextField(
                controller: nameCtrl,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                decoration: buildOrgInputDecoration('org_chart.name_hint'.tr()),
              ),
              const SizedBox(height: 14),

              // 3. Mã định danh
              Text('org_chart.code_label'.tr(), style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: WebPalette.neutral700)),
              const SizedBox(height: 6),
              TextField(
                controller: codeCtrl,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                decoration: buildOrgInputDecoration('org_chart.code_hint'.tr()),
              ),
              const SizedBox(height: 14),

              // 4. Node cha trực thuộc
              Text('org_chart.parent_label'.tr(), style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: WebPalette.neutral700)),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: WebPalette.neutral300),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String?>(
                    value: selectedParentId,
                    isExpanded: true,
                    style: const TextStyle(fontSize: 13, color: WebPalette.neutral900),
                    items: [
                      DropdownMenuItem<String?>(
                        value: null,
                        child: Text('org_chart.root_option'.tr(), style: TextStyle(color: WebPalette.neutral500)),
                      ),
                      ...availableParents.map((p) {
                        return DropdownMenuItem<String?>(
                          value: p.id,
                          child: Text('${p.name} (${p.code})', overflow: TextOverflow.ellipsis),
                        );
                      }),
                    ],
                    onChanged: (val) {
                      setModalState(() => selectedParentId = val);
                    },
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // 5. Mô tả bổ sung
              Text('org_chart.extra_desc'.tr(), style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: WebPalette.neutral700)),
              const SizedBox(height: 6),
              TextField(
                controller: descCtrl,
                maxLines: 2,
                style: const TextStyle(fontSize: 13),
                decoration: buildOrgInputDecoration('org_chart.extra_desc_hint'.tr()),
              ),
              const SizedBox(height: 20),

              // 6. Action Buttons: Xóa node & Lưu thay đổi
              Row(
                children: [
                  if (canDeleteOrg)
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      onConfirmDeleteNode(node);
                    },
                    icon: const Icon(LucideIcons.trash2, size: 16, color: WebPalette.danger400Xef4444),
                    label: Text('org_chart.delete_node'.tr(), style: TextStyle(color: WebPalette.danger400Xef4444, fontSize: 13, fontWeight: FontWeight.w600)),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                      side: const BorderSide(color: WebPalette.danger100Xfecaca),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
                  if (canDeleteOrg && canUpdateOrg) const SizedBox(width: 10),
                  if (canUpdateOrg)
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () async {
                        if (nameCtrl.text.trim().isEmpty || codeCtrl.text.trim().isEmpty) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('org_chart.err_name_code_id'.tr())),
                          );
                          return;
                        }

                        final messenger = ScaffoldMessenger.of(context);
                        Navigator.pop(ctx);
                        final nodeTypeId = selectedCategory == 'unit' ? 'nt-dept' : 'nt-pos-lead';
                        final success = await platformService.updateNode(
                          node.id,
                          name: nameCtrl.text.trim(),
                          code: codeCtrl.text.trim(),
                          description: descCtrl.text.trim(),
                          parentId: selectedParentId,
                          nodeTypeId: nodeTypeId,
                        );

                        if (success) {
                          messenger.showSnackBar(
                            SnackBar(content: Text('org_chart.props_saved'.tr()), backgroundColor: WebPalette.success600X059669),
                          );
                          onRefreshSnapshot();
                        }
                      },
                      icon: const Icon(LucideIcons.save, size: 16),
                      label: Text('org_chart.save_changes'.tr(), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        elevation: 0,
                      ),
                    ),
                  ),
                ],
              ),

              // 7. CHỨC DANH TRỰC THUỘC (SUBORDINATE POSITIONS SECTION)
              if (selectedCategory == 'unit') ...[
                const SizedBox(height: 24),
                const Divider(height: 1, color: WebPalette.neutral200),
                const SizedBox(height: 16),

                Row(
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Icon(LucideIcons.idCard, size: 17, color: WebPalette.info500),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'org_chart.sub_positions_caps'.tr(),
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.3,
                                color: WebPalette.neutral800,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                      decoration: BoxDecoration(
                        color: WebPalette.neutral100Xeff6ff,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: WebPalette.info200Xbfdbfe),
                      ),
                      child: Text(
                        'org_chart.position_count'.tr(args: {'count': subordinatePositions.length}),
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: WebPalette.info500,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                if (subordinatePositions.isEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 14),
                    decoration: BoxDecoration(
                      color: WebPalette.neutral50,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: WebPalette.neutral200),
                    ),
                    child: Column(
                      children: [
                        Icon(LucideIcons.idCard, size: 28, color: WebPalette.neutral400),
                        SizedBox(height: 6),
                        Text(
                          'org_chart.no_sub_positions'.tr(),
                          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: WebPalette.neutral500),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'org_chart.no_sub_positions_hint'.tr(),
                          style: TextStyle(fontSize: 11, color: WebPalette.neutral400),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  )
                else
                  ...subordinatePositions.map((pos) {
                    final posAssignments = snapshot.assignments.where((a) => a.nodeId == pos.id && a.status == 'active').toList();
                    final isLead = pos.nodeTypeId == 'nt-pos-lead';

                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: isLead ? WebPalette.info200Xbfdbfe : WebPalette.neutral200),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: isLead ? WebPalette.neutral100Xeff6ff : WebPalette.neutral50,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              isLead ? LucideIcons.crown : LucideIcons.user,
                              size: 18,
                              color: isLead ? WebPalette.info500 : WebPalette.neutral500,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        pos.name,
                                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    if (isLead) ...[
                                      const SizedBox(width: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                        decoration: BoxDecoration(
                                          color: WebPalette.neutral100Xeff6ff,
                                          borderRadius: BorderRadius.circular(4),
                                          border: Border.all(color: WebPalette.info200Xbfdbfe),
                                        ),
                                        child: Text('org_chart.leader'.tr(), style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: WebPalette.info500)),
                                      ),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  posAssignments.isNotEmpty
                                      ? 'org_chart.holding'.tr(args: {'names': posAssignments.map((a) => snapshot.users.where((u) => u.id == a.userId).firstOrNull?.fullName ?? 'org_chart.personnel'.tr()).join(', ')})
                                      : 'org_chart.no_assigned_personnel'.tr(),
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: posAssignments.isNotEmpty ? WebPalette.success600X059669 : WebPalette.neutral400,
                                    fontWeight: posAssignments.isNotEmpty ? FontWeight.w500 : FontWeight.normal,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                          if (canUpdateOrg)
                          IconButton(
                            icon: const Icon(LucideIcons.pencil, size: 16, color: WebPalette.neutral500),
                            onPressed: () {
                              Navigator.pop(ctx);
                              onSelectNode(pos);
                              showOrgNodeDetailBottomSheet(
                                context,
                                node: pos,
                                snapshot: snapshot,
                                platformService: platformService,
                                onRefreshSnapshot: onRefreshSnapshot,
                                onSelectNode: onSelectNode,
                                onOpenAddOrEditDialog: onOpenAddOrEditDialog,
                                onConfirmDeleteNode: onConfirmDeleteNode,
                              );
                            },
                          ),
                        ],
                      ),
                    );
                  }),

                const SizedBox(height: 10),
                if (canCreateOrg)
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      onOpenAddOrEditDialog(parentNodeId: node.id, defaultCategory: 'position');
                    },
                    icon: const Icon(LucideIcons.plus, size: 16, color: WebPalette.info500),
                    label: Text(
                      'org_chart.add_sub_position'.tr(),
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: WebPalette.info500),
                    ),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      side: const BorderSide(color: WebPalette.info200Xbfdbfe),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
                ),
              ],

              // 8. NHÂN SỰ ĐƯỢC BỔ NHIỆM (WHEN INSPECTING A POSITION NODE)
              if (selectedCategory == 'position') ...[
                const SizedBox(height: 24),
                const Divider(height: 1, color: WebPalette.neutral200),
                const SizedBox(height: 16),

                Row(
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Icon(LucideIcons.users, size: 17, color: WebPalette.success600X059669),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'org_chart.assigned_personnel_caps'.tr(),
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.3,
                                color: WebPalette.neutral800,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                      decoration: BoxDecoration(
                        color: WebPalette.success50Xecfdf5,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: WebPalette.success200Xa7f3d0),
                      ),
                      child: Text(
                        'org_chart.personnel_count'.tr(args: {'count': positionAssignments.length}),
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: WebPalette.success600X059669,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                if (positionAssignments.isEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 14),
                    decoration: BoxDecoration(
                      color: WebPalette.neutral50,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: WebPalette.neutral200),
                    ),
                    child: Column(
                      children: [
                        Icon(LucideIcons.user, size: 28, color: WebPalette.neutral400),
                        SizedBox(height: 6),
                        Text(
                          'org_chart.position_vacant'.tr(),
                          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: WebPalette.neutral500),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'org_chart.position_vacant_desc'.tr(),
                          style: TextStyle(fontSize: 11, color: WebPalette.neutral400),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  )
                else
                  ...positionAssignments.map((asg) {
                    final assignedUser = snapshot.users.where((u) => u.id == asg.userId).firstOrNull;
                    final name = assignedUser?.fullName ?? 'org_chart.personnel'.tr();
                    final email = assignedUser?.email ?? '';

                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: WebPalette.neutral200),
                      ),
                      child: Row(
                        children: [
                          UserAvatar(
                            userId: asg.userId,
                            name: assignedUser?.fullName,
                            size: 36,
                            background: WebPalette.neutral100Xeff6ff,
                            foreground: WebPalette.info500,
                            fontSize: 14,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        name,
                                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    if (asg.isPrimary) ...[
                                      const SizedBox(width: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                        decoration: BoxDecoration(
                                          color: WebPalette.neutral100Xeff6ff,
                                          borderRadius: BorderRadius.circular(4),
                                          border: Border.all(color: WebPalette.info200Xbfdbfe),
                                        ),
                                        child: Text(
                                          'org_chart.official'.tr(),
                                          style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: WebPalette.info500),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                if (email.isNotEmpty)
                                  Text(
                                    email,
                                    style: const TextStyle(fontSize: 11, color: WebPalette.neutral500),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                            decoration: BoxDecoration(
                              color: WebPalette.success50Xecfdf5,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              'org_chart.holding_position'.tr(),
                              style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: WebPalette.success600X059669),
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
              ],

              const SizedBox(height: 10),
            ],
          ),
        ),
      ),
    ),
  );
}

void showOrgNodeAddOrEditDialog(
  BuildContext context, {
  OrgNode? existingNode,
  String? parentNodeId,
  String? defaultCategory,
  String? treeId,
  required OrganizationSnapshot snapshot,
  required PlatformService platformService,
  required VoidCallback onRefreshSnapshot,
}) {
  final authForGuard = Provider.of<AuthProvider>(context, listen: false);
  if (existingNode != null ? !authForGuard.canUpdateOrganization : !authForGuard.canCreateOrganization) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('perm.no_access_org_edit'.tr())));
    return;
  }
  final isEditing = existingNode != null;
  final nameCtrl = TextEditingController(text: existingNode?.name ?? '');
  final codeCtrl = TextEditingController(text: existingNode?.code ?? '');
  final descCtrl = TextEditingController(text: existingNode?.description ?? '');
  String selectedCategory = existingNode != null
      ? ((existingNode.nodeTypeId == 'nt-pos-lead' || existingNode.nodeTypeId == 'nt-pos-exec') ? 'position' : 'unit')
      : (defaultCategory ?? 'unit');
  String? selectedParentId = existingNode?.parentId ?? parentNodeId;

  showAppModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialogState) => Container(
        padding: EdgeInsets.only(
          top: 16,
          left: 20,
          right: 20,
          bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
        ),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: WebPalette.neutral300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),

              Text(
                isEditing ? 'org_chart.edit_node'.tr() : (selectedCategory == 'position' ? 'org_chart.add_position'.tr() : 'org_chart.add_unit'.tr()),
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
              ),
              const SizedBox(height: 14),

              Text('org_chart.name_label'.tr(), style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: WebPalette.neutral700)),
              const SizedBox(height: 6),
              TextField(controller: nameCtrl, style: const TextStyle(fontSize: 13), decoration: buildOrgInputDecoration('org_chart.enter_name'.tr())),
              const SizedBox(height: 14),

              Text('org_chart.category_label'.tr(), style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: WebPalette.neutral700)),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: buildOrgCategoryOption(
                      label: 'org_chart.unit'.tr(),
                      isSelected: selectedCategory == 'unit',
                      onTap: () => setDialogState(() => selectedCategory = 'unit'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: buildOrgCategoryOption(
                      label: 'org_chart.position'.tr(),
                      isSelected: selectedCategory == 'position',
                      onTap: () => setDialogState(() => selectedCategory = 'position'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              Text('org_chart.identifier_label'.tr(), style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: WebPalette.neutral700)),
              const SizedBox(height: 6),
              TextField(controller: codeCtrl, style: const TextStyle(fontSize: 13), decoration: buildOrgInputDecoration('org_chart.enter_code'.tr())),
              const SizedBox(height: 14),

              Text('org_chart.parent_node'.tr(), style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: WebPalette.neutral700)),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: WebPalette.neutral300),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String?>(
                    value: selectedParentId,
                    isExpanded: true,
                    style: const TextStyle(fontSize: 13, color: WebPalette.neutral900),
                    items: [
                      DropdownMenuItem<String?>(
                        value: null,
                        child: Text('org_chart.root_option'.tr(), style: TextStyle(color: WebPalette.neutral500)),
                      ),
                      ...snapshot.nodes.where((n) => existingNode == null || n.id != existingNode.id).map((p) {
                        return DropdownMenuItem<String?>(
                          value: p.id,
                          child: Text('${p.name} (${p.code})', overflow: TextOverflow.ellipsis),
                        );
                      }),
                    ],
                    onChanged: (val) {
                      setDialogState(() => selectedParentId = val);
                    },
                  ),
                ),
              ),
              const SizedBox(height: 14),

              Text('common.description'.tr(), style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: WebPalette.neutral700)),
              const SizedBox(height: 6),
              TextField(controller: descCtrl, maxLines: 2, style: const TextStyle(fontSize: 13), decoration: buildOrgInputDecoration('org_chart.enter_desc'.tr())),
              const SizedBox(height: 20),

              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: Text('common.cancel'.tr(), style: TextStyle(color: WebPalette.neutral500)),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    onPressed: () async {
                      if (nameCtrl.text.trim().isEmpty || codeCtrl.text.trim().isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('org_chart.err_name_code'.tr())),
                        );
                        return;
                      }

                      final messenger = ScaffoldMessenger.of(context);
                      Navigator.pop(ctx);
                      final nodeTypeId = selectedCategory == 'unit' ? 'nt-dept' : 'nt-pos-lead';
                      bool success = false;

                      if (isEditing) {
                        success = await platformService.updateNode(
                          existingNode.id,
                          name: nameCtrl.text.trim(),
                          code: codeCtrl.text.trim(),
                          description: descCtrl.text.trim(),
                          parentId: selectedParentId,
                          nodeTypeId: nodeTypeId,
                        );
                      } else {
                        success = await platformService.createNode(
                          treeId: treeId ?? snapshot.nodes.firstOrNull?.treeId ?? '',
                          name: nameCtrl.text.trim(),
                          code: codeCtrl.text.trim(),
                          description: descCtrl.text.trim(),
                          parentId: selectedParentId,
                          nodeTypeId: nodeTypeId,
                        );
                      }

                      if (success) {
                        messenger.showSnackBar(
                          SnackBar(
                            content: Text(isEditing ? 'org_chart.node_updated'.tr() : 'org_chart.node_added'.tr()),
                            backgroundColor: WebPalette.success600X059669,
                          ),
                        );
                        onRefreshSnapshot();
                      }
                    },
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      elevation: 0,
                    ),
                    child: Text(isEditing ? 'org_chart.save_changes'.tr() : 'org_chart.add_node'.tr(), style: const TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
              const SizedBox(height: 10),
            ],
          ),
        ),
      ),
    ),
  );
}

void confirmDeleteOrgNode(
  BuildContext context, {
  required OrgNode node,
  required PlatformService platformService,
  required VoidCallback onRefreshSnapshot,
}) {
  if (!Provider.of<AuthProvider>(context, listen: false).canDeleteOrganization) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('perm.no_access_org_edit'.tr())));
    return;
  }
  showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('org_chart.delete_node_title'.tr(), style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
      content: Text(
        'org_chart.delete_node_confirm'.tr(args: {'name': node.name}),
        style: const TextStyle(fontSize: 13, color: WebPalette.neutral600),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: Text('common.cancel'.tr(), style: TextStyle(color: WebPalette.neutral500)),
        ),
        ElevatedButton(
          onPressed: () async {
            final messenger = ScaffoldMessenger.of(context);
            Navigator.pop(ctx);
            final success = await platformService.deleteNode(node.id);
            if (success) {
              messenger.showSnackBar(
                SnackBar(content: Text('org_chart.node_deleted'.tr()), backgroundColor: WebPalette.danger400Xef4444),
              );
              onRefreshSnapshot();
            }
          },
          style: ElevatedButton.styleFrom(
            backgroundColor: WebPalette.danger400Xef4444,
            foregroundColor: Colors.white,
          ),
          child: Text('org_chart.delete_node'.tr()),
        ),
      ],
    ),
  );
}
