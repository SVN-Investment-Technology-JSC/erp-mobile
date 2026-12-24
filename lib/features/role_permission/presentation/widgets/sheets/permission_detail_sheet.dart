part of '../../screens/role_permission_screen.dart';

extension _PermissionDetailSheetExtension on _RolePermissionScreenState {
  // Permission Detail Modal (Đồng bộ 1:1 với Web)
  void _showPermissionDetailModal(TenantPermission perm, bool canManage) {
    showAppModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return _buildPermissionDetailSheet(ctx, perm, canManage);
      },
    );
  }

  Widget _buildPermissionDetailSheet(BuildContext ctx, TenantPermission openedPerm, bool canManage) {
    // Luôn lấy bản ghi mới nhất
    final perm = _permissions.where((p) => p.id == openedPerm.id).firstOrNull ?? openedPerm;

    // Tìm các vai trò đang dùng permission này
    final usedRoles = _roles.where((r) {
      return r.permissionIds.contains(perm.id) ||
          perm.roleIds.contains(r.id) ||
          (r.key.isNotEmpty && perm.roleIds.contains(r.key)) ||
          (perm.actionKeys.isNotEmpty && r.actionKeys.any((a) => perm.actionKeys.contains(a))) ||
          (perm.key != null && perm.key!.isNotEmpty && r.actionKeys.contains(perm.key));
    }).toList();

    // Nhóm hành động theo module
    final groupedActions = <String, List<String>>{};
    for (final actionKey in perm.actionKeys) {
      final grp = _getActionGroup(actionKey);
      groupedActions.putIfAbsent(grp, () => []).add(actionKey);
    }

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.9,
      ),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Drag handle & close
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 16, 10),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: WebPalette.neutral300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(LucideIcons.x, size: 20, color: WebPalette.neutral500),
                  onPressed: () => Navigator.pop(ctx),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: WebPalette.neutral200),

          // Scrollable Content
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Header
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: WebPalette.primary100Xfef3c7,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(LucideIcons.keyRound, color: WebPalette.warning600Xd97706, size: 24),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              perm.name,
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: WebPalette.neutral900),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              perm.description != null && perm.description!.isNotEmpty
                                  ? perm.description!
                                  : 'Chưa thiết lập mô tả cho mục này.',
                              style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral500),
                            ),
                            if (perm.key != null && perm.key!.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: WebPalette.neutral100,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  perm.key!,
                                  style: const TextStyle(fontSize: 11, color: WebPalette.neutral600, fontFamily: 'monospace'),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      _buildSystemBadge(perm.isSystem),
                    ],
                  ),

                  const SizedBox(height: 20),

                  // 1. HÀNH ĐỘNG & QUYỀN THAO TÁC
                  Row(
                    children: [
                      Container(
                        width: 3.5,
                        height: 16,
                        decoration: BoxDecoration(
                          color: WebPalette.warning500,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'HÀNH ĐỘNG & QUYỀN THAO TÁC (${perm.actionKeys.length})',
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: WebPalette.warning800X92400e, letterSpacing: 0.3),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  if (groupedActions.isEmpty)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: WebPalette.neutral50,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: WebPalette.neutral200),
                      ),
                      child: const Text('Chưa có hành động nào được gán cho permission này.', style: TextStyle(color: WebPalette.neutral400, fontSize: 13)),
                    )
                  else
                    ...groupedActions.entries.map((entry) {
                      return Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: WebPalette.neutral50,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: WebPalette.neutral200),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              entry.key,
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: WebPalette.neutral600,
                                letterSpacing: 0.4,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: entry.value.map((actionKey) {
                                return Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(color: WebPalette.neutral200),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      const Padding(
                                        padding: EdgeInsets.only(top: 2),
                                        child: Icon(LucideIcons.check, size: 14, color: WebPalette.success500),
                                      ),
                                      const SizedBox(width: 6),
                                      Flexible(
                                        child: RichText(
                                          text: TextSpan(
                                            children: [
                                              TextSpan(
                                                text: '${_getActionName(actionKey)} ',
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w600,
                                                  color: WebPalette.neutral900,
                                                  height: 1.35,
                                                ),
                                              ),
                                              TextSpan(
                                                text: '($actionKey)',
                                                style: const TextStyle(
                                                  fontSize: 10.5,
                                                  color: WebPalette.neutral500,
                                                  fontFamily: 'monospace',
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              }).toList(),
                            ),
                          ],
                        ),
                      );
                    }),

                  const SizedBox(height: 20),

                  // 2. VAI TRÒ ĐANG DÙNG PERMISSION
                  Row(
                    children: [
                      Container(
                        width: 3.5,
                        height: 16,
                        decoration: BoxDecoration(
                          color: WebPalette.info500,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Text(
                        'VAI TRÒ ĐANG DÙNG PERMISSION',
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: WebPalette.info800X1e3a8a, letterSpacing: 0.3),
                      ),
                      const Spacer(),
                      Text(
                        '${usedRoles.length} vai trò sử dụng',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: WebPalette.neutral500),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  if (usedRoles.isNotEmpty) ...[
                    // Banner cảnh báo màu vàng chuẩn Web
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: WebPalette.primary50,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: WebPalette.primary300Xfde68a),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(LucideIcons.info, size: 16, color: WebPalette.warning600Xd97706),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Permission này hiện đang được dùng trong ${usedRoles.length} vai trò. Vui lòng gỡ permission khỏi các vai trò trước khi thực hiện xóa.',
                              style: const TextStyle(fontSize: 12, color: WebPalette.warning800X92400e, height: 1.4),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    // Danh sách role chips
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: usedRoles.map((r) {
                        return Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: WebPalette.neutral100,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: WebPalette.neutral300),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(LucideIcons.shield, size: 14, color: WebPalette.info500),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  r.name,
                                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: WebPalette.neutral900),
                                ),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                  ] else ...[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: WebPalette.neutral50,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: WebPalette.neutral200),
                      ),
                      child: const Text(
                        'Chưa có vai trò nào sử dụng permission này.',
                        style: TextStyle(fontSize: 12.5, color: WebPalette.neutral500),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),

          // Pinned Bottom Action Bar (Cố định ở đáy)
          if (canManage && !perm.isSystem)
            Container(
              padding: EdgeInsets.fromLTRB(16, 12, 16, 12 + MediaQuery.of(ctx).padding.bottom),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: WebPalette.neutral200)),
                boxShadow: [
                  BoxShadow(
                    color: Color(0x0A000000),
                    blurRadius: 6,
                    offset: Offset(0, -2),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        _showEditPermissionSheet(context, perm);
                      },
                      icon: const Icon(LucideIcons.pencil, size: 16),
                      label: Text('common.edit'.tr()),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: WebPalette.info500,
                        side: const BorderSide(color: WebPalette.info500),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  IconButton(
                    onPressed: () {
                      if (usedRoles.isNotEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'Permission đang được dùng trong ${usedRoles.length} vai trò. Hãy gỡ khỏi vai trò trước khi xóa!',
                            ),
                            backgroundColor: WebPalette.danger500,
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                        return;
                      }
                      Navigator.pop(ctx);
                      _confirmDeletePermission(perm);
                    },
                    icon: const Icon(LucideIcons.trash2, color: WebPalette.danger500),
                    tooltip: 'Xóa permission',
                    style: IconButton.styleFrom(
                      backgroundColor: WebPalette.danger50Xfee2e2,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      padding: const EdgeInsets.all(12),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  void _confirmDeletePermission(TenantPermission perm) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xác nhận xóa permission'),
        content: Text('Bạn có chắc muốn xóa permission "${perm.name}"? Thao tác này không thể hoàn tác.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text('common.cancel'.tr())),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              final messenger = ScaffoldMessenger.of(context);
              final success = await _platformService.deletePermission(perm.id);
              if (!mounted) return;
              if (success) {
                _loadData();
                messenger.showSnackBar(
                  const SnackBar(
                    content: Row(
                      children: [
                        Icon(LucideIcons.circleCheck, color: Colors.white, size: 20),
                        SizedBox(width: 8),
                        Text('Xóa permission thành công!'),
                      ],
                    ),
                    backgroundColor: WebPalette.success500,
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              } else {
                messenger.showSnackBar(
                  const SnackBar(
                    content: Text('Xóa permission thất bại.'),
                    backgroundColor: WebPalette.danger500,
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              }
            },
            style: ElevatedButton.styleFrom(backgroundColor: WebPalette.danger500, foregroundColor: Colors.white),
            child: Text('common.delete'.tr()),
          ),
        ],
      ),
    );
  }
}
