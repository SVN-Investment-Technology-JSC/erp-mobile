part of 'request_form_dialog.dart';

// ============================================================================
// HELPER COMPONENT BUILDERS (MATCHING SCREENSHOT LAYOUTS 1:1)
// ============================================================================
Widget _buildPaidBadge(bool isPaid) {
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: BoxDecoration(
      color: isPaid ? const Color(0xFFECFDF5) : const Color(0xFFF1F5F9),
      borderRadius: BorderRadius.circular(4),
      border: Border.all(
        color: isPaid ? const Color(0xFFA7F3D0) : const Color(0xFFE2E8F0),
      ),
    ),
    child: Text(
      isPaid ? 'Có lương' : 'Không lương',
      style: TextStyle(
        fontSize: 10.5,
        fontWeight: FontWeight.w700,
        color: isPaid ? const Color(0xFF059669) : const Color(0xFF64748B),
      ),
    ),
  );
}

String _formatTime(TimeOfDay t) {
  return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
}

Widget _buildReasonSelectorField({
  required BuildContext context,
  required String label,
  required List<HrmRequestReason> reasons,
  required HrmRequestReason selectedReason,
  required ValueChanged<HrmRequestReason> onReasonChanged,
  bool showPaid = true,
  bool isLeave = false,
}) {
  final isAnnual = isLeave && (selectedReason.code.toUpperCase().contains('ANNUAL') || selectedReason.name.toLowerCase().contains('phép năm'));
  final isCompOff = isLeave && (selectedReason.code.toUpperCase().contains('COMP') || selectedReason.name.toLowerCase().contains('nghỉ bù'));

  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF1E293B))),
      const SizedBox(height: 6),
      InkWell(
        onTap: () => _openReasonSearchSheet(
          context: context,
          title: label.replaceAll(' *', ''),
          reasons: reasons,
          selectedReason: selectedReason,
          onReasonChanged: onReasonChanged,
          showPaid: showPaid,
          isLeave: isLeave,
        ),
        borderRadius: BorderRadius.circular(10),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFCBD5E1)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            selectedReason.name,
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF1E293B)),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (showPaid) ...[
                          const SizedBox(width: 6),
                          _buildPaidBadge(selectedReason.paid),
                        ],
                        if (isAnnual) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFEF3C7),
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(color: const Color(0xFFFDE68A)),
                            ),
                            child: const Text(
                              'Trừ quỹ phép năm',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF92400E),
                              ),
                            ),
                          ),
                        ],
                        if (isCompOff) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xFFEFF6FF),
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(color: const Color(0xFFBFDBFE)),
                            ),
                            child: const Text(
                              'Trừ quỹ nghỉ bù',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF1E40AF),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (selectedReason.description != null && selectedReason.description!.trim().isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        selectedReason.description!,
                        style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),
              const Icon(Icons.keyboard_arrow_down_rounded, color: Color(0xFF64748B), size: 20),
            ],
          ),
        ),
      ),
    ],
  );
}

void _openReasonSearchSheet({
  required BuildContext context,
  required String title,
  required List<HrmRequestReason> reasons,
  required HrmRequestReason selectedReason,
  required ValueChanged<HrmRequestReason> onReasonChanged,
  bool showPaid = true,
  bool isLeave = false,
}) {
  showAppModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheetCtx) {
      String searchQuery = '';
      return StatefulBuilder(
        builder: (ctx, setSheetState) {
          final query = searchQuery.trim().toLowerCase();
          final filtered = query.isEmpty
              ? reasons
              : reasons.where((r) =>
                  r.name.toLowerCase().contains(query) ||
                  (r.description?.toLowerCase().contains(query) ?? false) ||
                  r.code.toLowerCase().contains(query)).toList();

          return Container(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(sheetCtx).size.height * 0.75,
            ),
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 10),
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: const Color(0xFFCBD5E1),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Color(0xFF0F172A)),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, size: 20, color: Color(0xFF64748B)),
                        onPressed: () => Navigator.pop(sheetCtx),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1, color: Color(0xFFE2E8F0)),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: TextField(
                    autofocus: reasons.length > 5,
                    onChanged: (val) => setSheetState(() => searchQuery = val),
                    decoration: InputDecoration(
                      hintText: 'Chọn lý do...',
                      hintStyle: const TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
                      prefixIcon: const Icon(Icons.search, size: 18, color: Color(0xFF64748B)),
                      isDense: true,
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                      contentPadding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0xFFCBD5E1))),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0xFFCBD5E1))),
                      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0xFF2563EB), width: 1.5)),
                    ),
                  ),
                ),
                Expanded(
                  child: filtered.isEmpty
                      ? const Center(
                          child: Text(
                            'Không tìm thấy lý do phù hợp',
                            style: TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.only(left: 12, right: 12, bottom: 20),
                          itemCount: filtered.length,
                          separatorBuilder: (_, index) => const Divider(height: 1, color: Color(0xFFF1F5F9)),
                          itemBuilder: (_, idx) {
                            final r = filtered[idx];
                            final isSelected = r.id == selectedReason.id;
                            final isRAnnual = isLeave && (r.code.toUpperCase().contains('ANNUAL') || r.name.toLowerCase().contains('phép năm'));
                            final isRCompOff = isLeave && (r.code.toUpperCase().contains('COMP') || r.name.toLowerCase().contains('nghỉ bù'));
                            return InkWell(
                              onTap: () {
                                onReasonChanged(r);
                                Navigator.pop(sheetCtx);
                              },
                              borderRadius: BorderRadius.circular(8),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
                                decoration: BoxDecoration(
                                  color: isSelected ? const Color(0xFFEFF6FF) : Colors.transparent,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Flexible(
                                                child: Text(
                                                  r.name,
                                                  style: TextStyle(
                                                    fontSize: 13.5,
                                                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                                                    color: isSelected ? const Color(0xFF1D4ED8) : const Color(0xFF1E293B),
                                                  ),
                                                ),
                                              ),
                                              if (showPaid) ...[
                                                const SizedBox(width: 8),
                                                _buildPaidBadge(r.paid),
                                              ],
                                              if (isRAnnual) ...[
                                                const SizedBox(width: 6),
                                                Container(
                                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                  decoration: BoxDecoration(
                                                    color: const Color(0xFFFEF3C7),
                                                    borderRadius: BorderRadius.circular(4),
                                                    border: Border.all(color: const Color(0xFFFDE68A)),
                                                  ),
                                                  child: const Text(
                                                    'Trừ quỹ phép năm',
                                                    style: TextStyle(
                                                      fontSize: 10.5,
                                                      fontWeight: FontWeight.w700,
                                                      color: Color(0xFF92400E),
                                                    ),
                                                  ),
                                                ),
                                              ],
                                              if (isRCompOff) ...[
                                                const SizedBox(width: 6),
                                                Container(
                                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                  decoration: BoxDecoration(
                                                    color: const Color(0xFFEFF6FF),
                                                    borderRadius: BorderRadius.circular(4),
                                                    border: Border.all(color: const Color(0xFFBFDBFE)),
                                                  ),
                                                  child: const Text(
                                                    'Trừ quỹ nghỉ bù',
                                                    style: TextStyle(
                                                      fontSize: 10.5,
                                                      fontWeight: FontWeight.w700,
                                                      color: Color(0xFF1E40AF),
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                          if (r.description != null && r.description!.trim().isNotEmpty) ...[
                                            const SizedBox(height: 3),
                                            Text(
                                              r.description!,
                                              style: TextStyle(
                                                fontSize: 12,
                                                color: isSelected ? const Color(0xFF3B82F6) : const Color(0xFF64748B),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                    if (isSelected)
                                      const Icon(Icons.check_rounded, color: Color(0xFF2563EB), size: 18),
                                  ],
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

Widget _buildProjectSelectorField({
  required BuildContext context,
  required List<ProjectItem> projects,
  required ProjectItem? selectedProject,
  required ValueChanged<ProjectItem?> onProjectChanged,
  String label = 'Dự án liên quan (Workspace)',
}) {
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF1E293B)),
          ),
          if (selectedProject != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: const Color(0xFFEFF6FF),
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: const Color(0xFFBFDBFE)),
              ),
              child: Text(
                'Mã: ${selectedProject.code}',
                style: const TextStyle(
                  fontSize: 11,
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF1D4ED8),
                ),
              ),
            ),
        ],
      ),
      const SizedBox(height: 6),
      InkWell(
        onTap: () => _openProjectSearchSheet(
          context: context,
          projects: projects,
          selectedProject: selectedProject,
          onProjectChanged: onProjectChanged,
        ),
        borderRadius: BorderRadius.circular(10),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFCBD5E1)),
          ),
          child: Row(
            children: [
              Expanded(
                child: selectedProject == null
                    ? const Text(
                        'Không gắn dự án',
                        style: TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
                        overflow: TextOverflow.ellipsis,
                      )
                    : Row(
                        children: [
                          Flexible(
                            child: Text(
                              '${selectedProject.code} - ${selectedProject.name}',
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF1E293B)),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          // Web `ProjectLinkField`: trạng thái dự án hiện cạnh tên (chỉ để xem, không chặn).
                          if (hrmProjectStatusLabel(selectedProject.status).isNotEmpty) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF1F5F9),
                                borderRadius: BorderRadius.circular(3),
                              ),
                              child: Text(
                                hrmProjectStatusLabel(selectedProject.status),
                                style: const TextStyle(fontSize: 10.5, color: Color(0xFF475569)),
                              ),
                            ),
                          ],
                        ],
                      ),
              ),
              if (selectedProject != null)
                InkWell(
                  onTap: () => onProjectChanged(null),
                  borderRadius: BorderRadius.circular(12),
                  child: const Padding(
                    padding: EdgeInsets.all(2),
                    child: Icon(Icons.close, size: 16, color: Color(0xFF64748B)),
                  ),
                )
              else
                const Icon(Icons.keyboard_arrow_down_rounded, color: Color(0xFF64748B), size: 20),
            ],
          ),
        ),
      ),
      const SizedBox(height: 4),
      Text(
        selectedProject != null
            ? 'Đơn sẽ được ghi vào tab "Đơn từ" của dự án ${selectedProject.code} với mã DTxxx tự sinh.'
            : 'Chỉ hiện dự án bạn đang tham gia. Chọn dự án để đơn này được ghi nhận trong dự án đó.',
        style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
      ),
    ],
  );
}

void _openProjectSearchSheet({
  required BuildContext context,
  required List<ProjectItem> projects,
  required ProjectItem? selectedProject,
  required ValueChanged<ProjectItem?> onProjectChanged,
}) {
  showAppModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheetCtx) {
      String searchQuery = '';
      List<ProjectItem> localProjects = List<ProjectItem>.from(projects);
      bool isLoadingSheetProjects = localProjects.isEmpty;
      bool triggeredFetch = false;
      return StatefulBuilder(
        builder: (ctx, setSheetState) {
          if (!triggeredFetch && localProjects.isEmpty) {
            triggeredFetch = true;
            HrmAttendanceService().getLinkableProjects(forceRefresh: true).then((fetched) {
              if (sheetCtx.mounted) {
                setSheetState(() {
                  localProjects = fetched;
                  isLoadingSheetProjects = false;
                });
              }
            }).catchError((_) {
              if (sheetCtx.mounted) {
                setSheetState(() => isLoadingSheetProjects = false);
              }
            });
          }
          final query = searchQuery.trim().toLowerCase();
          final filtered = query.isEmpty
              ? localProjects
              : localProjects.where((p) =>
                  p.name.toLowerCase().contains(query) ||
                  p.code.toLowerCase().contains(query) ||
                  hrmProjectStatusLabel(p.status).toLowerCase().contains(query)).toList();

          return Container(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(sheetCtx).size.height * 0.75,
            ),
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 10),
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: const Color(0xFFCBD5E1),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Dự án liên kết (Workspace)',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Color(0xFF0F172A)),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, size: 20, color: Color(0xFF64748B)),
                        onPressed: () => Navigator.pop(sheetCtx),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1, color: Color(0xFFE2E8F0)),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: TextField(
                    autofocus: projects.length > 5,
                    onChanged: (val) => setSheetState(() => searchQuery = val),
                    decoration: InputDecoration(
                      hintText: 'Chọn dự án liên quan nếu có (không bắt buộc)...',
                      hintStyle: const TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
                      prefixIcon: const Icon(Icons.search, size: 18, color: Color(0xFF64748B)),
                      isDense: true,
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                      contentPadding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0xFFCBD5E1))),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0xFFCBD5E1))),
                      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0xFF2563EB), width: 1.5)),
                    ),
                  ),
                ),
                // Mục "Không gắn dự án"
                InkWell(
                  onTap: () {
                    onProjectChanged(null);
                    Navigator.pop(sheetCtx);
                  },
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                    decoration: BoxDecoration(
                      color: selectedProject == null ? const Color(0xFFEFF6FF) : Colors.transparent,
                      border: const Border(bottom: BorderSide(color: Color(0xFFF1F5F9))),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.do_not_disturb_on_outlined, size: 16, color: Color(0xFF64748B)),
                        const SizedBox(width: 8),
                        Text(
                          'Không gắn dự án',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: selectedProject == null ? FontWeight.w700 : FontWeight.w500,
                            color: selectedProject == null ? const Color(0xFF1D4ED8) : const Color(0xFF64748B),
                          ),
                        ),
                        if (selectedProject == null) ...[
                          const Spacer(),
                          const Icon(Icons.check_rounded, color: Color(0xFF2563EB), size: 18),
                        ],
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: isLoadingSheetProjects
                      ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
                      : filtered.isEmpty
                          ? const Center(
                              child: Text(
                                'Bạn chưa tham gia dự án nào bên Workspace',
                                style: TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
                              ),
                            )
                          : ListView.separated(
                          padding: const EdgeInsets.only(left: 12, right: 12, bottom: 20),
                          itemCount: filtered.length,
                          separatorBuilder: (_, index) => const Divider(height: 1, color: Color(0xFFF1F5F9)),
                          itemBuilder: (_, idx) {
                            final p = filtered[idx];
                            final isSelected = p.id == selectedProject?.id;
                            return InkWell(
                              onTap: () {
                                onProjectChanged(p);
                                Navigator.pop(sheetCtx);
                              },
                              borderRadius: BorderRadius.circular(8),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
                                decoration: BoxDecoration(
                                  color: isSelected ? const Color(0xFFEFF6FF) : Colors.transparent,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Flexible(
                                                child: Text(
                                                  '${p.code} - ${p.name}',
                                                  style: TextStyle(
                                                    fontSize: 13.5,
                                                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                                                    color: isSelected ? const Color(0xFF1D4ED8) : const Color(0xFF1E293B),
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                decoration: BoxDecoration(
                                                  color: const Color(0xFFF1F5F9),
                                                  borderRadius: BorderRadius.circular(4),
                                                ),
                                                child: Text(
                                                  p.code,
                                                  style: const TextStyle(
                                                    fontSize: 11,
                                                    fontFamily: 'monospace',
                                                    color: Color(0xFF475569),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            hrmProjectStatusLabel(p.status),
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: isSelected ? const Color(0xFF3B82F6) : const Color(0xFF64748B),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (isSelected)
                                      const Icon(Icons.check_rounded, color: Color(0xFF2563EB), size: 18),
                                  ],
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
