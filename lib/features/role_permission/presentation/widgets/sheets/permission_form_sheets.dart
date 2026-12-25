part of '../../screens/role_permission_screen.dart';

extension _PermissionFormSheetsExtension on _RolePermissionScreenState {

  // Edit Permission Sheet
  void _showEditPermissionSheet(BuildContext sheetContext, TenantPermission perm) {
    final nameCtrl = TextEditingController(text: perm.name);
    final descCtrl = TextEditingController(text: perm.description ?? '');
    String actionSearch = '';

    final selectedActions = Set<String>.from(perm.actionKeys);

    final allActionsSet = <String>{};
    for (final p in _permissions) {
      allActionsSet.addAll(p.actionKeys);
      if (p.key != null && p.key!.isNotEmpty) allActionsSet.add(p.key!);
    }
    for (final r in _roles) {
      allActionsSet.addAll(r.actionKeys);
    }
    final allActions = allActionsSet.toList()
      ..sort((a, b) {
        final ga = _getActionGroup(a);
        final gb = _getActionGroup(b);
        final cmp = ga.compareTo(gb);
        if (cmp != 0) return cmp;
        return a.compareTo(b);
      });

    showAppModalBottomSheet(
      context: sheetContext,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        bool isSaving = false;
        return StatefulBuilder(
          builder: (_, setSheetState) {
            final filteredActions = allActions.where((a) {
              if (actionSearch.isEmpty) return true;
              final q = actionSearch.toLowerCase();
              return a.toLowerCase().contains(q) ||
                  _getActionName(a).toLowerCase().contains(q) ||
                  _getActionGroup(a).toLowerCase().contains(q);
            }).toList();

            return Container(
              height: MediaQuery.of(context).size.height * 0.88,
              padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
              ),
              child: Column(
                children: [
                  // Header
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 10, 16, 12),
                    child: Column(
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
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: WebPalette.primary100Xfef3c7,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Icon(LucideIcons.keyRound, color: WebPalette.warning600Xd97706, size: 20),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Chỉnh sửa permission',
                                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: WebPalette.neutral900),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Khai báo thông tin định danh và chọn các hành động được cấp.',
                                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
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
                      ],
                    ),
                  ),
                  const Divider(height: 1, color: WebPalette.neutral200),

                  // Form
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            const Text(
                              '1. THÔNG TIN ĐỊNH DANH',
                              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: WebPalette.neutral900, letterSpacing: 0.3),
                            ),
                            Text('Mục có dấu (*) là bắt buộc', style: TextStyle(fontSize: 11, color: Colors.grey.shade500)),
                          ],
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: nameCtrl,
                          decoration: InputDecoration(
                            labelText: 'Tên permission *',
                            labelStyle: TextStyle(fontSize: 13, color: Colors.grey.shade600),
                            filled: true,
                            fillColor: Colors.white,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: WebPalette.neutral300)),
                            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: WebPalette.neutral300)),
                            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: WebPalette.warning600Xd97706, width: 1.5)),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: descCtrl,
                          maxLines: 2,
                          decoration: InputDecoration(
                            labelText: 'Mô tả ngắn gọn',
                            labelStyle: TextStyle(fontSize: 13, color: Colors.grey.shade600),
                            filled: true,
                            fillColor: Colors.white,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: WebPalette.neutral300)),
                            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: WebPalette.neutral300)),
                            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: WebPalette.warning600Xd97706, width: 1.5)),
                          ),
                        ),

                        const SizedBox(height: 24),

                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            const Text(
                              '2. HÀNH ĐỘNG ĐƯỢC CẤP',
                              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: WebPalette.neutral900, letterSpacing: 0.3),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: WebPalette.primary100Xfef3c7,
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: WebPalette.primary300Xfde68a),
                              ),
                              child: Text(
                                'Action  ${selectedActions.length} / ${allActions.length}',
                                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: WebPalette.warning800X92400e),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),

                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            InkWell(
                              onTap: () {
                                setSheetState(() {
                                  if (selectedActions.length == allActions.length) {
                                    selectedActions.clear();
                                  } else {
                                    selectedActions.addAll(allActions);
                                  }
                                });
                              },
                              child: Padding(
                                padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 6),
                                child: Row(
                                  children: [
                                    Icon(
                                      selectedActions.length == allActions.length ? LucideIcons.squareCheckBig : LucideIcons.square,
                                      size: 16,
                                      color: WebPalette.warning600Xd97706,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      selectedActions.length == allActions.length ? 'Bỏ chọn tất cả' : 'Chọn tất cả (${allActions.length})',
                                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: WebPalette.warning600Xd97706),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),

                        TextField(
                          decoration: InputDecoration(
                            hintText: 'Tìm kiếm trong ${allActions.length} hành động...',
                            hintStyle: TextStyle(fontSize: 12.5, color: Colors.grey.shade400),
                            prefixIcon: Icon(LucideIcons.search, size: 18, color: Colors.grey.shade400),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            isDense: true,
                            filled: true,
                            fillColor: WebPalette.neutral50,
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: WebPalette.neutral200)),
                            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: WebPalette.neutral200)),
                            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: WebPalette.warning600Xd97706)),
                          ),
                          onChanged: (val) => setSheetState(() => actionSearch = val.trim()),
                        ),
                        const SizedBox(height: 12),

                        ...filteredActions.map((actKey) {
                          final isSelected = selectedActions.contains(actKey);
                          final actName = _getActionName(actKey);
                          final actGroup = _getActionGroup(actKey);

                          return Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            decoration: BoxDecoration(
                              color: isSelected ? WebPalette.primary50 : Colors.white,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: isSelected ? WebPalette.primary300Xfde68a : WebPalette.neutral200,
                                width: isSelected ? 1.5 : 1,
                              ),
                            ),
                            child: CheckboxListTile(
                              value: isSelected,
                              onChanged: (val) {
                                setSheetState(() {
                                  if (val == true) {
                                    selectedActions.add(actKey);
                                  } else {
                                    selectedActions.remove(actKey);
                                  }
                                });
                              },
                              activeColor: WebPalette.warning600Xd97706, checkColor: Colors.white,
                              controlAffinity: ListTileControlAffinity.leading,
                              contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                              title: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      actName,
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                                        color: WebPalette.neutral900,
                                      ),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: WebPalette.neutral100,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      actGroup,
                                      style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: WebPalette.neutral600),
                                    ),
                                  ),
                                ],
                              ),
                              subtitle: Text(
                                actKey,
                                style: const TextStyle(fontSize: 10.5, color: WebPalette.neutral500, fontFamily: 'monospace'),
                              ),
                            ),
                          );
                        }),
                      ],
                    ),
                  ),

                  // Bottom Action Bar
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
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
                                const SnackBar(
                                  content: Text('Vui lòng nhập tên permission'),
                                  backgroundColor: WebPalette.danger500,
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                              return;
                            }

                            setSheetState(() => isSaving = true);
                            final messenger = ScaffoldMessenger.of(context);

                            final success = await _platformService.updatePermission(
                              perm.id,
                              name: nameCtrl.text.trim(),
                              description: descCtrl.text.trim(),
                              actionKeys: selectedActions.toList(),
                            );

                            if (!mounted) return;

                            if (success) {
                              if (ctx.mounted) Navigator.pop(ctx);
                              _loadData();
                              messenger.showSnackBar(
                                const SnackBar(
                                  content: Row(
                                    children: [
                                      Icon(LucideIcons.circleCheck, color: Colors.white, size: 20),
                                      SizedBox(width: 8),
                                      Text('Cập nhật permission thành công!'),
                                    ],
                                  ),
                                  backgroundColor: WebPalette.success500,
                                  behavior: SnackBarBehavior.floating,
                                  duration: Duration(seconds: 3),
                                ),
                              );
                            } else {
                              setSheetState(() => isSaving = false);
                              messenger.showSnackBar(
                                const SnackBar(
                                  content: Text('Cập nhật permission thất bại. Vui lòng thử lại.'),
                                  backgroundColor: WebPalette.danger500,
                                  behavior: SnackBarBehavior.floating,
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

  // Create Permission Sheet
  void _showCreatePermissionSheet(BuildContext sheetContext) {
    final nameCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    String actionSearch = '';
    final selectedActions = <String>{};

    final allActionsSet = <String>{};
    for (final p in _permissions) {
      allActionsSet.addAll(p.actionKeys);
      if (p.key != null && p.key!.isNotEmpty) allActionsSet.add(p.key!);
    }
    for (final r in _roles) {
      allActionsSet.addAll(r.actionKeys);
    }
    final allActions = allActionsSet.toList()
      ..sort((a, b) {
        final ga = _getActionGroup(a);
        final gb = _getActionGroup(b);
        final cmp = ga.compareTo(gb);
        if (cmp != 0) return cmp;
        return a.compareTo(b);
      });

    showAppModalBottomSheet(
      context: sheetContext,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        bool isSaving = false;
        return StatefulBuilder(
          builder: (_, setSheetState) {
            final filteredActions = allActions.where((a) {
              if (actionSearch.isEmpty) return true;
              final q = actionSearch.toLowerCase();
              return a.toLowerCase().contains(q) ||
                  _getActionName(a).toLowerCase().contains(q) ||
                  _getActionGroup(a).toLowerCase().contains(q);
            }).toList();

            return Container(
              height: MediaQuery.of(context).size.height * 0.88,
              padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
              ),
              child: Column(
                children: [
                  // Header
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 10, 16, 12),
                    child: Column(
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
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: WebPalette.primary100Xfef3c7,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Icon(LucideIcons.keyRound, color: WebPalette.warning600Xd97706, size: 20),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Tạo permission mới',
                                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: WebPalette.neutral900),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Khai báo thông tin định danh và chọn các hành động được cấp.',
                                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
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
                      ],
                    ),
                  ),
                  const Divider(height: 1, color: WebPalette.neutral200),

                  // Form
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            const Text(
                              '1. THÔNG TIN ĐỊNH DANH',
                              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: WebPalette.neutral900, letterSpacing: 0.3),
                            ),
                            Text('Mục có dấu (*) là bắt buộc', style: TextStyle(fontSize: 11, color: Colors.grey.shade500)),
                          ],
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: nameCtrl,
                          decoration: InputDecoration(
                            labelText: 'Tên permission *',
                            labelStyle: TextStyle(fontSize: 13, color: Colors.grey.shade600),
                            filled: true,
                            fillColor: Colors.white,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: WebPalette.neutral300)),
                            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: WebPalette.neutral300)),
                            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: WebPalette.warning600Xd97706, width: 1.5)),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: descCtrl,
                          maxLines: 2,
                          decoration: InputDecoration(
                            labelText: 'Mô tả ngắn gọn',
                            labelStyle: TextStyle(fontSize: 13, color: Colors.grey.shade600),
                            filled: true,
                            fillColor: Colors.white,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: WebPalette.neutral300)),
                            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: WebPalette.neutral300)),
                            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: WebPalette.warning600Xd97706, width: 1.5)),
                          ),
                        ),

                        const SizedBox(height: 24),

                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            const Text(
                              '2. HÀNH ĐỘNG ĐƯỢC CẤP',
                              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: WebPalette.neutral900, letterSpacing: 0.3),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: WebPalette.primary100Xfef3c7,
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: WebPalette.primary300Xfde68a),
                              ),
                              child: Text(
                                'Action  ${selectedActions.length} / ${allActions.length}',
                                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: WebPalette.warning800X92400e),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),

                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            InkWell(
                              onTap: () {
                                setSheetState(() {
                                  if (selectedActions.length == allActions.length) {
                                    selectedActions.clear();
                                  } else {
                                    selectedActions.addAll(allActions);
                                  }
                                });
                              },
                              child: Padding(
                                padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 6),
                                child: Row(
                                  children: [
                                    Icon(
                                      selectedActions.length == allActions.length ? LucideIcons.squareCheckBig : LucideIcons.square,
                                      size: 16,
                                      color: WebPalette.warning600Xd97706,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      selectedActions.length == allActions.length ? 'Bỏ chọn tất cả' : 'Chọn tất cả (${allActions.length})',
                                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: WebPalette.warning600Xd97706),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),

                        TextField(
                          decoration: InputDecoration(
                            hintText: 'Tìm kiếm trong ${allActions.length} hành động...',
                            hintStyle: TextStyle(fontSize: 12.5, color: Colors.grey.shade400),
                            prefixIcon: Icon(LucideIcons.search, size: 18, color: Colors.grey.shade400),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            isDense: true,
                            filled: true,
                            fillColor: WebPalette.neutral50,
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: WebPalette.neutral200)),
                            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: WebPalette.neutral200)),
                            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: WebPalette.warning600Xd97706)),
                          ),
                          onChanged: (val) => setSheetState(() => actionSearch = val.trim()),
                        ),
                        const SizedBox(height: 12),

                        ...filteredActions.map((actKey) {
                          final isSelected = selectedActions.contains(actKey);
                          final actName = _getActionName(actKey);
                          final actGroup = _getActionGroup(actKey);

                          return Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            decoration: BoxDecoration(
                              color: isSelected ? WebPalette.primary50 : Colors.white,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: isSelected ? WebPalette.primary300Xfde68a : WebPalette.neutral200,
                                width: isSelected ? 1.5 : 1,
                              ),
                            ),
                            child: CheckboxListTile(
                              value: isSelected,
                              onChanged: (val) {
                                setSheetState(() {
                                  if (val == true) {
                                    selectedActions.add(actKey);
                                  } else {
                                    selectedActions.remove(actKey);
                                  }
                                });
                              },
                              activeColor: WebPalette.warning600Xd97706, checkColor: Colors.white,
                              controlAffinity: ListTileControlAffinity.leading,
                              contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                              title: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      actName,
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                                        color: WebPalette.neutral900,
                                      ),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: WebPalette.neutral100,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      actGroup,
                                      style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: WebPalette.neutral600),
                                    ),
                                  ),
                                ],
                              ),
                              subtitle: Text(
                                actKey,
                                style: const TextStyle(fontSize: 10.5, color: WebPalette.neutral500, fontFamily: 'monospace'),
                              ),
                            ),
                          );
                        }),
                      ],
                    ),
                  ),

                  // Bottom Action Bar
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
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
                                const SnackBar(
                                  content: Text('Vui lòng nhập tên permission'),
                                  backgroundColor: WebPalette.danger500,
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                              return;
                            }

                            setSheetState(() => isSaving = true);
                            final messenger = ScaffoldMessenger.of(context);
                            final autoKey = 'perm-${_slugify(nameCtrl.text.trim())}-${DateTime.now().millisecondsSinceEpoch % 10000}';

                            final success = await _platformService.createPermission(
                              name: nameCtrl.text.trim(),
                              key: autoKey,
                              description: descCtrl.text.trim(),
                              actionKeys: selectedActions.toList(),
                            );

                            if (!mounted) return;

                            if (success) {
                              if (ctx.mounted) Navigator.pop(ctx);
                              _loadData();
                              messenger.showSnackBar(
                                const SnackBar(
                                  content: Row(
                                    children: [
                                      Icon(LucideIcons.circleCheck, color: Colors.white, size: 20),
                                      SizedBox(width: 8),
                                      Text('Tạo permission thành công!'),
                                    ],
                                  ),
                                  backgroundColor: WebPalette.success500,
                                  behavior: SnackBarBehavior.floating,
                                  duration: Duration(seconds: 3),
                                ),
                              );
                            } else {
                              setSheetState(() => isSaving = false);
                              messenger.showSnackBar(
                                const SnackBar(
                                  content: Text('Tạo permission thất bại. Vui lòng thử lại.'),
                                  backgroundColor: WebPalette.danger500,
                                  behavior: SnackBarBehavior.floating,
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
}
