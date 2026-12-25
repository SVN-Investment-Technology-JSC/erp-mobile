part of '../../screens/role_permission_screen.dart';

extension _RoleFormSheetsExtension on _RolePermissionScreenState {
  void _showCreateRoleSheet(BuildContext sheetContext) {
    final nameCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    String permSearch = '';
    final selectedPermIds = <String>{};

    showAppModalBottomSheet(
      context: sheetContext,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        bool isSaving = false;
        return StatefulBuilder(
          builder: (_, setSheetState) {
            final filteredPerms = _permissions.where((p) {
              if (permSearch.isEmpty) return true;
              final q = permSearch.toLowerCase();
              return p.name.toLowerCase().contains(q) ||
                  (p.description?.toLowerCase().contains(q) ?? false) ||
                  (p.key?.toLowerCase().contains(q) ?? false);
            }).toList();

            return Container(
              height: MediaQuery.of(context).size.height * 0.88,
              padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Handle bar
                  Center(
                    child: Container(
                      margin: const EdgeInsets.only(top: 10, bottom: 6),
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: WebPalette.neutral300,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),

                  // Header
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: WebPalette.neutral100Xeff6ff,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(LucideIcons.shield, color: WebPalette.info500, size: 22),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: const [
                              Text(
                                'Tạo vai trò người dùng',
                                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: WebPalette.neutral900),
                              ),
                              SizedBox(height: 2),
                              Text(
                                'Khai báo thông tin định danh và chọn các quyền thao tác cho vai trò.',
                                style: TextStyle(fontSize: 11.5, color: WebPalette.neutral500),
                              ),
                            ],
                          ),
                        ),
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

                  // Scrollable Body
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // 1. THÔNG TIN ĐỊNH DANH
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: const [
                              Text(
                                '1. THÔNG TIN ĐỊNH DANH',
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: WebPalette.neutral900, letterSpacing: 0.3),
                              ),
                              Text(
                                'Mục có dấu (*) là bắt buộc',
                                style: TextStyle(fontSize: 10.5, color: WebPalette.neutral400),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: nameCtrl,
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                            decoration: InputDecoration(
                              labelText: 'Tên vai trò *',
                              labelStyle: const TextStyle(fontSize: 13, color: WebPalette.neutral500),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                              isDense: true,
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: descCtrl,
                            maxLines: 2,
                            style: const TextStyle(fontSize: 13),
                            decoration: InputDecoration(
                              labelText: 'Mô tả ngắn gọn',
                              labelStyle: const TextStyle(fontSize: 13, color: WebPalette.neutral500),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              isDense: true,
                            ),
                          ),

                          const SizedBox(height: 24),

                          // 2. QUYỀN THAO TÁC
                          const Text(
                            '2. QUYỀN THAO TÁC',
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: WebPalette.neutral900, letterSpacing: 0.3),
                          ),
                          const SizedBox(height: 10),

                          // Header Bar: Permission X / Total & Chọn tất cả
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: WebPalette.primary100Xfef3c7,
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: WebPalette.primary300Xfde68a),
                                ),
                                child: Text(
                                  'Permission  ${selectedPermIds.length} / ${_permissions.length}',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: WebPalette.warning700Xb45309,
                                  ),
                                ),
                              ),
                              InkWell(
                                onTap: () {
                                  setSheetState(() {
                                    if (selectedPermIds.length == _permissions.length) {
                                      selectedPermIds.clear();
                                    } else {
                                      selectedPermIds.addAll(_permissions.map((p) => p.id));
                                    }
                                  });
                                },
                                borderRadius: BorderRadius.circular(6),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                                  child: Row(
                                    children: [
                                      Icon(
                                        selectedPermIds.length == _permissions.length
                                            ? LucideIcons.squareCheckBig
                                            : LucideIcons.square,
                                        size: 16,
                                        color: WebPalette.info500,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        selectedPermIds.length == _permissions.length
                                            ? 'Bỏ chọn tất cả'
                                            : 'Chọn tất cả (${_permissions.length})',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: WebPalette.info500,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),

                          // Search Box
                          TextField(
                            onChanged: (val) => setSheetState(() => permSearch = val.trim()),
                            style: const TextStyle(fontSize: 12.5),
                            decoration: InputDecoration(
                              hintText: 'Tìm kiếm trong ${_permissions.length} permission...',
                              hintStyle: TextStyle(fontSize: 12, color: Colors.grey.shade400),
                              prefixIcon: Icon(LucideIcons.search, size: 16, color: Colors.grey.shade400),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                                borderSide: const BorderSide(color: WebPalette.neutral200),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                                borderSide: const BorderSide(color: WebPalette.neutral200),
                              ),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                              isDense: true,
                              filled: true,
                              fillColor: WebPalette.neutral50,
                            ),
                          ),
                          const SizedBox(height: 10),

                          // Permissions List
                          ...filteredPerms.map((p) {
                            final isChecked = selectedPermIds.contains(p.id);
                            return InkWell(
                              onTap: () {
                                setSheetState(() {
                                  if (isChecked) {
                                    selectedPermIds.remove(p.id);
                                  } else {
                                    selectedPermIds.add(p.id);
                                  }
                                });
                              },
                              borderRadius: BorderRadius.circular(8),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 150),
                                margin: const EdgeInsets.only(bottom: 8),
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: isChecked ? WebPalette.primary50 : Colors.white,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: isChecked ? WebPalette.primary300Xfde68a : WebPalette.neutral200,
                                    width: isChecked ? 1.5 : 1.0,
                                  ),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.only(top: 1),
                                      child: SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: Checkbox(
                                          value: isChecked,
                                          activeColor: WebPalette.warning600Xd97706, checkColor: Colors.white,
                                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                                          onChanged: (val) {
                                            setSheetState(() {
                                              if (val == true) {
                                                selectedPermIds.add(p.id);
                                              } else {
                                                selectedPermIds.remove(p.id);
                                              }
                                            });
                                          },
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            p.name,
                                            style: TextStyle(
                                              fontSize: 13,
                                              fontWeight: isChecked ? FontWeight.w700 : FontWeight.w600,
                                              color: isChecked ? WebPalette.warning800X92400e : WebPalette.neutral900,
                                            ),
                                          ),
                                          if (p.description != null && p.description!.isNotEmpty) ...[
                                            const SizedBox(height: 3),
                                            Text(
                                              p.description!,
                                              style: const TextStyle(
                                                fontSize: 11.5,
                                                color: WebPalette.neutral500,
                                                height: 1.35,
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }),
                        ],
                      ),
                    ),
                  ),

                  // Bottom Action Bar
                  Container(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      border: Border(top: BorderSide(color: WebPalette.neutral200)),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        OutlinedButton(
                          onPressed: () => Navigator.pop(ctx),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: WebPalette.neutral600,
                            side: const BorderSide(color: WebPalette.neutral300),
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                          child: const Text('Hủy bỏ', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                        ),
                        const SizedBox(width: 10),
                        ElevatedButton(
                          onPressed: isSaving ? null : () async {
                            if (nameCtrl.text.trim().isEmpty) {
                              ScaffoldMessenger.of(sheetContext).showSnackBar(
                                SnackBar(
                                  content: Text('roles.err_name'.tr()),
                                  backgroundColor: WebPalette.danger500,
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                              return;
                            }

                            setSheetState(() => isSaving = true);

                            final collectedActionKeys = <String>{};
                            final collectedModuleKeys = <String>{};
                            for (final p in _permissions) {
                              if (selectedPermIds.contains(p.id)) {
                                if (p.actionKeys.isNotEmpty) {
                                  collectedActionKeys.addAll(p.actionKeys);
                                  for (final a in p.actionKeys) {
                                    final mod = a.split('.').first;
                                    collectedModuleKeys.add(mod);
                                  }
                                } else if (p.key != null && p.key!.isNotEmpty) {
                                  collectedActionKeys.add(p.key!);
                                  final mod = p.key!.split('.').first;
                                  collectedModuleKeys.add(mod);
                                }
                              }
                            }

                            final messenger = ScaffoldMessenger.of(context);
                            final autoKey = 'custom-${_slugify(nameCtrl.text.trim())}-${DateTime.now().millisecondsSinceEpoch % 10000}';
                            final success = await _platformService.createRole(
                              name: nameCtrl.text.trim(),
                              key: autoKey,
                              description: descCtrl.text.trim(),
                              permissionIds: selectedPermIds.toList(),
                              actionKeys: collectedActionKeys.toList(),
                              moduleKeys: collectedModuleKeys.toList(),
                            );

                            if (!mounted) return;

                            if (success) {
                              if (ctx.mounted) Navigator.pop(ctx);
                              _loadData();
                              messenger.showSnackBar(
                                SnackBar(
                                  content: Row(
                                    children: [
                                      const Icon(LucideIcons.circleCheck, color: Colors.white, size: 20),
                                      const SizedBox(width: 8),
                                      Text(
                                        'roles.created'.tr(),
                                        style: const TextStyle(fontWeight: FontWeight.w600, color: Colors.white),
                                      ),
                                    ],
                                  ),
                                  backgroundColor: WebPalette.success500,
                                  behavior: SnackBarBehavior.floating,
                                  duration: const Duration(seconds: 3),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                ),
                              );
                            } else {
                              setSheetState(() => isSaving = false);
                              messenger.showSnackBar(
                                SnackBar(
                                  content: const Row(
                                    children: [
                                      Icon(LucideIcons.circleAlert, color: Colors.white, size: 20),
                                      SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          'Tạo vai trò thất bại. Vui lòng kiểm tra lại kết nối hoặc thông tin.',
                                          style: TextStyle(fontWeight: FontWeight.w600, color: Colors.white),
                                        ),
                                      ),
                                    ],
                                  ),
                                  backgroundColor: WebPalette.danger500,
                                  behavior: SnackBarBehavior.floating,
                                  duration: const Duration(seconds: 4),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                ),
                              );
                            }
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: WebPalette.neutral900,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            elevation: 0,
                          ),
                          child: isSaving
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                )
                              : const Text('Lưu lại', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                        ),
                      ],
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

  // Edit Role Sheet (Đồng bộ 1:1 với Web)
  void _showEditRoleSheet(BuildContext sheetContext, TenantRole role) {
    final nameCtrl = TextEditingController(text: role.name);
    final descCtrl = TextEditingController(text: role.description ?? '');
    String permSearch = '';

    // Khởi tạo các permissions đang được gán cho role này
    final selectedPermIds = <String>{};
    for (final p in _permissions) {
      final isLinked = role.permissionIds.contains(p.id) ||
          p.roleIds.contains(role.id) ||
          (role.key.isNotEmpty && p.roleIds.contains(role.key)) ||
          (p.actionKeys.isNotEmpty && role.actionKeys.any((a) => p.actionKeys.contains(a))) ||
          (p.key != null && p.key!.isNotEmpty && role.actionKeys.contains(p.key));
      if (isLinked) {
        selectedPermIds.add(p.id);
      }
    }

    showAppModalBottomSheet(
      context: sheetContext,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        bool isSaving = false;
        return StatefulBuilder(
          builder: (_, setSheetState) {
            final filteredPerms = _permissions.where((p) {
              if (permSearch.isEmpty) return true;
              final q = permSearch.toLowerCase();
              return p.name.toLowerCase().contains(q) ||
                  (p.description?.toLowerCase().contains(q) ?? false) ||
                  (p.key?.toLowerCase().contains(q) ?? false);
            }).toList();

            return Container(
              height: MediaQuery.of(context).size.height * 0.88,
              padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Handle bar
                  Center(
                    child: Container(
                      margin: const EdgeInsets.only(top: 10, bottom: 6),
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: WebPalette.neutral300,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),

                  // Header (Chuẩn Web)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: WebPalette.primary100Xfef3c7,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(LucideIcons.shield, color: WebPalette.warning600Xd97706, size: 22),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: const [
                              Text(
                                'Chỉnh sửa vai trò người dùng',
                                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: WebPalette.neutral900),
                              ),
                              SizedBox(height: 2),
                              Text(
                                'Khai báo thông tin định danh và chọn các quyền thao tác cho vai trò.',
                                style: TextStyle(fontSize: 11.5, color: WebPalette.neutral500),
                              ),
                            ],
                          ),
                        ),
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

                  // Scrollable Body
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // 1. THÔNG TIN ĐỊNH DANH
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: const [
                              Text(
                                '1. THÔNG TIN ĐỊNH DANH',
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: WebPalette.neutral900, letterSpacing: 0.3),
                              ),
                              Text(
                                'Mục có dấu (*) là bắt buộc',
                                style: TextStyle(fontSize: 10.5, color: WebPalette.neutral400),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: nameCtrl,
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                            decoration: InputDecoration(
                              labelText: 'Tên vai trò *',
                              labelStyle: const TextStyle(fontSize: 13, color: WebPalette.neutral500),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                              isDense: true,
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: descCtrl,
                            maxLines: 2,
                            style: const TextStyle(fontSize: 13),
                            decoration: InputDecoration(
                              labelText: 'Mô tả ngắn gọn',
                              labelStyle: const TextStyle(fontSize: 13, color: WebPalette.neutral500),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              isDense: true,
                            ),
                          ),

                          const SizedBox(height: 24),

                          // 2. QUYỀN THAO TÁC
                          const Text(
                            '2. QUYỀN THAO TÁC',
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: WebPalette.neutral900, letterSpacing: 0.3),
                          ),
                          const SizedBox(height: 10),

                          // Header Bar: Permission X / Total & Chọn tất cả
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: WebPalette.primary100Xfef3c7,
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: WebPalette.primary300Xfde68a),
                                ),
                                child: Text(
                                  'Permission  ${selectedPermIds.length} / ${_permissions.length}',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: WebPalette.warning700Xb45309,
                                  ),
                                ),
                              ),
                              InkWell(
                                onTap: () {
                                  setSheetState(() {
                                    if (selectedPermIds.length == _permissions.length) {
                                      selectedPermIds.clear();
                                    } else {
                                      selectedPermIds.addAll(_permissions.map((p) => p.id));
                                    }
                                  });
                                },
                                borderRadius: BorderRadius.circular(6),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                                  child: Row(
                                    children: [
                                      Icon(
                                        selectedPermIds.length == _permissions.length
                                            ? LucideIcons.squareCheckBig
                                            : LucideIcons.square,
                                        size: 16,
                                        color: WebPalette.info500,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        selectedPermIds.length == _permissions.length
                                            ? 'Bỏ chọn tất cả'
                                            : 'Chọn tất cả (${_permissions.length})',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: WebPalette.info500,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),

                          // Search Box
                          TextField(
                            onChanged: (val) => setSheetState(() => permSearch = val.trim()),
                            style: const TextStyle(fontSize: 12.5),
                            decoration: InputDecoration(
                              hintText: 'Tìm kiếm trong ${_permissions.length} permission...',
                              hintStyle: TextStyle(fontSize: 12, color: Colors.grey.shade400),
                              prefixIcon: Icon(LucideIcons.search, size: 16, color: Colors.grey.shade400),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                                borderSide: const BorderSide(color: WebPalette.neutral200),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                                borderSide: const BorderSide(color: WebPalette.neutral200),
                              ),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                              isDense: true,
                              filled: true,
                              fillColor: WebPalette.neutral50,
                            ),
                          ),
                          const SizedBox(height: 10),

                          // Permissions List
                          ...filteredPerms.map((p) {
                            final isChecked = selectedPermIds.contains(p.id);
                            return InkWell(
                              onTap: () {
                                setSheetState(() {
                                  if (isChecked) {
                                    selectedPermIds.remove(p.id);
                                  } else {
                                    selectedPermIds.add(p.id);
                                  }
                                });
                              },
                              borderRadius: BorderRadius.circular(8),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 150),
                                margin: const EdgeInsets.only(bottom: 8),
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: isChecked ? WebPalette.primary50 : Colors.white,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: isChecked ? WebPalette.primary300Xfde68a : WebPalette.neutral200,
                                    width: isChecked ? 1.5 : 1.0,
                                  ),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.only(top: 1),
                                      child: SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: Checkbox(
                                          value: isChecked,
                                          activeColor: WebPalette.warning600Xd97706, checkColor: Colors.white,
                                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                                          onChanged: (val) {
                                            setSheetState(() {
                                              if (val == true) {
                                                selectedPermIds.add(p.id);
                                              } else {
                                                selectedPermIds.remove(p.id);
                                              }
                                            });
                                          },
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            p.name,
                                            style: TextStyle(
                                              fontSize: 13,
                                              fontWeight: isChecked ? FontWeight.w700 : FontWeight.w600,
                                              color: isChecked ? WebPalette.warning800X92400e : WebPalette.neutral900,
                                            ),
                                          ),
                                          if (p.description != null && p.description!.isNotEmpty) ...[
                                            const SizedBox(height: 3),
                                            Text(
                                              p.description!,
                                              style: const TextStyle(
                                                fontSize: 11.5,
                                                color: WebPalette.neutral500,
                                                height: 1.35,
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }),
                        ],
                      ),
                    ),
                  ),

                  // Bottom Action Bar (Chuẩn Web)
                  Container(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      border: Border(top: BorderSide(color: WebPalette.neutral200)),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        OutlinedButton(
                          onPressed: () => Navigator.pop(ctx),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: WebPalette.neutral600,
                            side: const BorderSide(color: WebPalette.neutral300),
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                          child: const Text('Hủy bỏ', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                        ),
                        const SizedBox(width: 10),
                        ElevatedButton(
                          onPressed: isSaving ? null : () async {
                            if (nameCtrl.text.trim().isEmpty) {
                              ScaffoldMessenger.of(sheetContext).showSnackBar(
                                SnackBar(
                                  content: Text('roles.err_name'.tr()),
                                  backgroundColor: WebPalette.danger500,
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                              return;
                            }

                            setSheetState(() => isSaving = true);

                            // Thu thập actionKeys và moduleKeys tự động từ các permission đã chọn
                            final collectedActionKeys = <String>{};
                            final collectedModuleKeys = <String>{};
                            for (final p in _permissions) {
                              if (selectedPermIds.contains(p.id)) {
                                if (p.actionKeys.isNotEmpty) {
                                  collectedActionKeys.addAll(p.actionKeys);
                                  for (final a in p.actionKeys) {
                                    final mod = a.split('.').first;
                                    collectedModuleKeys.add(mod);
                                  }
                                } else if (p.key != null && p.key!.isNotEmpty) {
                                  collectedActionKeys.add(p.key!);
                                  final mod = p.key!.split('.').first;
                                  collectedModuleKeys.add(mod);
                                }
                              }
                            }

                            final messenger = ScaffoldMessenger.of(context);
                            final success = await _platformService.updateRole(
                              role.id,
                              name: nameCtrl.text.trim(),
                              key: role.key.isNotEmpty ? role.key : null,
                              description: descCtrl.text.trim(),
                              permissionIds: selectedPermIds.toList(),
                              actionKeys: collectedActionKeys.toList(),
                              moduleKeys: collectedModuleKeys.toList(),
                            );

                            if (!mounted) return;

                            if (success) {
                              if (ctx.mounted) Navigator.pop(ctx);
                              _loadData();
                              messenger.showSnackBar(
                                SnackBar(
                                  content: Row(
                                    children: [
                                      const Icon(LucideIcons.circleCheck, color: Colors.white, size: 20),
                                      const SizedBox(width: 8),
                                      Text(
                                        'roles.updated'.tr(),
                                        style: const TextStyle(fontWeight: FontWeight.w600, color: Colors.white),
                                      ),
                                    ],
                                  ),
                                  backgroundColor: WebPalette.success500,
                                  behavior: SnackBarBehavior.floating,
                                  duration: const Duration(seconds: 3),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                ),
                              );
                            } else {
                              setSheetState(() => isSaving = false);
                              messenger.showSnackBar(
                                SnackBar(
                                  content: const Row(
                                    children: [
                                      Icon(LucideIcons.circleAlert, color: Colors.white, size: 20),
                                      SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          'Cập nhật vai trò thất bại. Vui lòng kiểm tra lại kết nối hoặc thông tin.',
                                          style: TextStyle(fontWeight: FontWeight.w600, color: Colors.white),
                                        ),
                                      ),
                                    ],
                                  ),
                                  backgroundColor: WebPalette.danger500,
                                  behavior: SnackBarBehavior.floating,
                                  duration: const Duration(seconds: 4),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                ),
                              );
                            }
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: WebPalette.neutral900,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            elevation: 0,
                          ),
                          child: isSaving
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                )
                              : const Text('Lưu lại', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                        ),
                      ],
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

  void _confirmDeleteRole(TenantRole role) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('roles.delete_title'.tr()),
        content: Text('roles.delete_confirm'.tr(args: {'name': role.name})),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text('common.cancel'.tr())),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              final success = await _platformService.deleteRole(role.id);
              if (success) {
                _loadData();
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('roles.deleted'.tr())),
                );
              }
            },
            style: ElevatedButton.styleFrom(backgroundColor: WebPalette.danger500, foregroundColor: Colors.white),
            child: Text('common.delete'.tr(), style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }
}
