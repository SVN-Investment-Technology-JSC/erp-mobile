import 'package:flutter/material.dart';
import 'package:power_quality_analysis/shared/utils/search_match.dart';
import '../../../data/models/workspace_models.dart';
import '../../../domain/workspace_search.dart';
import '../../../../../core/utils/user_resolver.dart';
import '../../controllers/workspace_controller.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class WorkspaceOtherTasksTabView extends StatelessWidget {
  final WorkspaceController controller;
  final ValueChanged<StandaloneTaskItem> onTaskTap;

  const WorkspaceOtherTasksTabView({
    super.key,
    required this.controller,
    required this.onTaskTap,
  });

  String _formatDate(DateTime? dt) {
    if (dt == null) return '—';
    return '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}';
  }

  String _getEmptyMessage(String scope) {
    switch (scope) {
      case 'assigned_to_me':
        return 'Chưa ai giao công việc khác cho bạn.';
      case 'assigned_by_me':
        return 'Bạn chưa giao công việc khác nào.';
      case 'following':
        return 'Bạn không theo dõi công việc khác nào.';
      case 'branch':
        return 'Chưa có việc nào của nhân sự trong nhánh bạn được xem.';
      default:
        return 'Chưa ai giao công việc khác cho bạn.';
    }
  }

  @override
  Widget build(BuildContext context) {
    final tasks = controller.tasks;

    // Lọc việc. Ô tìm theo luật chung (khớp đầu từ, gõ có dấu thì so dấu, mã khớp mọi đoạn); điểm liên quan để xếp kết quả.
    final search = compileSearch(controller.taskSearch);
    final searchRank = Map<StandaloneTaskItem, int>.identity();
    final filtered = tasks.where((t) {
      if (search != null) {
        final score = searchScore(search, taskSearchFields(t));
        if (score == 0) return false;
        searchRank[t] = score;
      }
      if (controller.taskStatusFilter == 'open') {
        if (t.status == 'done' || t.status == 'cancelled') return false;
      } else if (controller.taskStatusFilter != 'ALL' && t.status != controller.taskStatusFilter) {
        return false;
      }
      return true;
    }).toList();

    // Sắp việc: đang tìm thì việc liên quan nhất lên đầu, cùng điểm thì theo cách sắp đang chọn như cũ.
    filtered.sort((a, b) {
      if (search != null) {
        final byRank = (searchRank[b] ?? 0) - (searchRank[a] ?? 0);
        if (byRank != 0) return byRank;
      }
      if (controller.taskSort == 'dueDate') {
        if (a.dueDate == null && b.dueDate == null) return 0;
        if (a.dueDate == null) return 1;
        if (b.dueDate == null) return -1;
        return a.dueDate!.compareTo(b.dueDate!);
      } else if (controller.taskSort == 'priority') {
        const pOrder = {'urgent': 0, 'high': 1, 'normal': 2, 'low': 3};
        return (pOrder[a.priority] ?? 2).compareTo(pOrder[b.priority] ?? 2);
      } else if (controller.taskSort == 'title') {
        return a.title.compareTo(b.title);
      }
      // 'recent' by default or code
      return b.code.compareTo(a.code);
    });

    return ListenableBuilder(
      listenable: UserResolver.changeNotifier,
      builder: (context, _) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
            child: Column(
              children: [
                // 1. Scope Selector Matching Web (Giao cho tôi | Tôi giao | Tôi theo dõi)
                Container(
                  decoration: BoxDecoration(
                    color: WebPalette.neutral100,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  padding: const EdgeInsets.all(3),
                  child: Row(
                    children: [
                      Expanded(
                        child: _buildScopeItem('assigned_to_me', 'Giao cho tôi'),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: _buildScopeItem('assigned_by_me', 'Tôi giao'),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: _buildScopeItem('following', 'Tôi theo dõi'),
                      ),
                      // Phạm vi xem theo nhánh (`workspace.task`): việc của người trong nhánh, chỉ xem.
                      if (controller.taskBranchAvailable) ...[
                        const SizedBox(width: 4),
                        Expanded(child: _buildScopeItem('branch', 'Trong nhánh')),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 10),

                // 2. Search Bar Matching Web: 🔍 Tìm theo mã hoặc tên
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: WebPalette.neutral200),
                  ),
                  child: TextField(
                    onChanged: controller.setTaskSearch,
                    style: const TextStyle(fontSize: 13),
                    decoration: InputDecoration(
                      hintText: 'Tìm theo mã hoặc tên',
                      hintStyle: const TextStyle(fontSize: 12.5, color: WebPalette.neutral400),
                      prefixIcon: const Icon(LucideIcons.search, size: 18, color: WebPalette.neutral500),
                      suffixIcon: controller.taskSearch.isNotEmpty
                          ? IconButton(
                              icon: const Icon(LucideIcons.x, size: 16, color: WebPalette.neutral400),
                              onPressed: () => controller.setTaskSearch(''),
                            )
                          : null,
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    ),
                  ),
                ),
                const SizedBox(height: 10),

                // 3. Filter Bar Matching Web: Trạng thái [Đang mở ✕ ▾] · Sắp xếp: Cập nhật gần nhất ▾
                Align(
                  alignment: Alignment.centerLeft,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        // Dropdown Trạng thái
                        _buildStatusDropdown(
                          activeStatus: controller.taskStatusFilter,
                          onSelected: controller.setTaskStatusFilter,
                        ),
                        const SizedBox(width: 8),

                        // Dropdown Sắp xếp
                        _buildSortDropdown(
                          activeSort: controller.taskSort,
                          onSelected: controller.setTaskSort,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(14, 2, 14, 12),
              children: [

        // 4. Content / Empty State Matching Web 1:1
        if (filtered.isEmpty)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 50, horizontal: 20),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: WebPalette.neutral200),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: WebPalette.neutral50,
                    shape: BoxShape.circle,
                    border: Border.all(color: WebPalette.neutral200),
                  ),
                  child: const Icon(LucideIcons.inbox, size: 26, color: WebPalette.neutral400),
                ),
                const SizedBox(height: 14),
                Text(
                  _getEmptyMessage(controller.taskScope),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13,
                    color: WebPalette.neutral500,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          )
        else
          for (final t in filtered) ...[
            _buildStandaloneTaskCard(t),
            const SizedBox(height: 10),
          ],
        const SizedBox(height: 24),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildScopeItem(String scopeKey, String label) {
    final isSelected = controller.taskScope == scopeKey;
    return InkWell(
      onTap: () => controller.setTaskScope(scopeKey),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 7.5),
        decoration: BoxDecoration(
          color: isSelected ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          boxShadow: isSelected
              ? const [BoxShadow(color: WebPalette.neutral900A10, blurRadius: 4, offset: Offset(0, 1))]
              : null,
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
            color: isSelected ? WebPalette.neutral900 : WebPalette.neutral500,
          ),
        ),
      ),
    );
  }

  // Dropdown Trạng thái matching Web [Đang mở ✕ ▾]
  Widget _buildStatusDropdown({
    required String activeStatus,
    required ValueChanged<String> onSelected,
  }) {
    String label;
    switch (activeStatus) {
      case 'open':
        label = 'Đang mở';
        break;
      case 'done':
        label = 'Đã hoàn thành';
        break;
      case 'in_progress':
        label = 'Đang làm';
        break;
      case 'todo':
        label = 'Chưa làm';
        break;
      case 'review':
        label = 'Chờ duyệt';
        break;
      default:
        label = 'Tất cả trạng thái';
        break;
    }

    final isFiltered = activeStatus != 'ALL';

    return PopupMenuButton<String>(
      onSelected: onSelected,
      itemBuilder: (ctx) => const [
        PopupMenuItem(value: 'open', child: Text('Đang mở (Mặc định)', style: TextStyle(fontSize: 12.5))),
        PopupMenuItem(value: 'ALL', child: Text('Tất cả trạng thái', style: TextStyle(fontSize: 12.5))),
        PopupMenuDivider(height: 1),
        PopupMenuItem(value: 'todo', child: Text('Chưa làm', style: TextStyle(fontSize: 12.5))),
        PopupMenuItem(value: 'in_progress', child: Text('Đang làm', style: TextStyle(fontSize: 12.5))),
        PopupMenuItem(value: 'review', child: Text('Chờ duyệt', style: TextStyle(fontSize: 12.5))),
        PopupMenuItem(value: 'done', child: Text('Đã hoàn thành', style: TextStyle(fontSize: 12.5))),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
        decoration: BoxDecoration(
          color: isFiltered ? WebPalette.neutral100Xeff6ff : Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: isFiltered ? WebPalette.info200Xbfdbfe : WebPalette.neutral300),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(LucideIcons.funnel, size: 13, color: isFiltered ? WebPalette.info500 : WebPalette.neutral500),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: isFiltered ? WebPalette.info600X1d4ed8 : WebPalette.neutral700,
              ),
            ),
            if (isFiltered) ...[
              const SizedBox(width: 4),
              InkWell(
                onTap: () => onSelected('ALL'),
                child: const Icon(LucideIcons.x, size: 13, color: WebPalette.info500),
              ),
            ],
            const SizedBox(width: 3),
            Icon(LucideIcons.chevronDown, size: 16, color: isFiltered ? WebPalette.info500 : WebPalette.neutral500),
          ],
        ),
      ),
    );
  }

  // Dropdown Sắp xếp matching Web
  Widget _buildSortDropdown({
    required String activeSort,
    required ValueChanged<String> onSelected,
  }) {
    String label;
    switch (activeSort) {
      case 'dueDate':
        label = 'Hạn chót';
        break;
      case 'priority':
        label = 'Mức độ ưu tiên';
        break;
      case 'title':
        label = 'Theo tên';
        break;
      case 'recent':
      default:
        label = 'Cập nhật gần nhất';
        break;
    }

    return PopupMenuButton<String>(
      onSelected: onSelected,
      itemBuilder: (ctx) => const [
        PopupMenuItem(value: 'recent', child: Text('Cập nhật gần nhất', style: TextStyle(fontSize: 12.5))),
        PopupMenuItem(value: 'dueDate', child: Text('Hạn chót (gấp trước)', style: TextStyle(fontSize: 12.5))),
        PopupMenuItem(value: 'priority', child: Text('Mức độ ưu tiên', style: TextStyle(fontSize: 12.5))),
        PopupMenuItem(value: 'title', child: Text('Theo tên', style: TextStyle(fontSize: 12.5))),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: WebPalette.neutral300),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(LucideIcons.arrowDownUp, size: 13, color: WebPalette.neutral500),
            const SizedBox(width: 5),
            Text(label, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: WebPalette.neutral700)),
            const SizedBox(width: 3),
            const Icon(LucideIcons.chevronDown, size: 16, color: WebPalette.neutral500),
          ],
        ),
      ),
    );
  }

  Widget _buildStandaloneTaskCard(StandaloneTaskItem task) {
    Color priorityColor;
    Color priorityBg;
    Color priorityBorder;
    String priorityText = '= Bình thường';
    switch (task.priority) {
      case 'urgent':
        priorityColor = WebPalette.danger500;
        priorityBg = WebPalette.danger50Xfef2f2;
        priorityBorder = WebPalette.danger100Xfecaca;
        priorityText = '▲ Khẩn cấp';
        break;
      case 'high':
        priorityColor = WebPalette.warning500Xea580c;
        priorityBg = WebPalette.warning50Xfff7ed;
        priorityBorder = WebPalette.warning200Xfed7aa;
        priorityText = '▲ Cao';
        break;
      case 'low':
        priorityColor = WebPalette.neutral500;
        priorityBg = WebPalette.neutral50;
        priorityBorder = WebPalette.neutral200;
        priorityText = '▼ Thấp';
        break;
      default:
        priorityColor = WebPalette.neutral600;
        priorityBg = WebPalette.neutral50;
        priorityBorder = WebPalette.neutral200;
        priorityText = '= Bình thường';
        break;
    }

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: WebPalette.neutral200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: InkWell(
        onTap: () => onTaskTap(task),
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(13),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Row 1: Code + Title (GV004  222)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    task.code,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                      color: WebPalette.neutral500,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      task.title,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.bold,
                        color: WebPalette.neutral900,
                      ),
                    ),
                  ),
                  const Icon(LucideIcons.chevronRight, size: 16, color: WebPalette.neutral400),
                ],
              ),
              const SizedBox(height: 7),

              // Row 2: Status Chip + Priority Chip + Due Date
              Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _buildTaskStatusBadge(task.status, task.isReversed),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: priorityBg,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: priorityBorder),
                    ),
                    child: Text(
                      priorityText,
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: priorityColor),
                    ),
                  ),
                  if (task.dueDate != null)
                    Text(
                      'Hạn ${_formatDate(task.dueDate)}',
                      style: const TextStyle(fontSize: 11, color: WebPalette.neutral500),
                    ),
                ],
              ),
              const SizedBox(height: 7),

              // Row 3: Phụ trách: Bùi Công Quyền
              Text(
                'Phụ trách: ${UserResolver.resolveName(task.assigneeName ?? task.assigneeUserId)}',
                style: const TextStyle(
                  fontSize: 11.5,
                  color: WebPalette.neutral600,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTaskStatusBadge(String status, bool isReversed) {
    if (isReversed) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: WebPalette.danger50Xfef2f2,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: WebPalette.danger100Xfecaca),
        ),
        child: const Text('Đã huỷ hiệu lực', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: WebPalette.danger500)),
      );
    }
    Color color;
    Color bg;
    Color border;
    String label;
    switch (status) {
      case 'in_progress':
        color = WebPalette.info600X1d4ed8;
        bg = WebPalette.neutral100Xeff6ff;
        border = WebPalette.info200Xbfdbfe;
        label = '• Đang làm';
        break;
      case 'review':
        color = WebPalette.warning700Xb45309;
        bg = WebPalette.primary50Xfefce8;
        border = WebPalette.primary300Xfef08a;
        label = '• Chờ duyệt';
        break;
      case 'done':
        color = WebPalette.success700X047857;
        bg = WebPalette.success50Xecfdf5;
        border = WebPalette.success200Xa7f3d0;
        label = '• Hoàn thành';
        break;
      case 'cancelled':
        color = WebPalette.danger500;
        bg = WebPalette.danger50Xfef2f2;
        border = WebPalette.danger100Xfecaca;
        label = '• Đã huỷ';
        break;
      case 'blocked':
        color = WebPalette.danger500;
        bg = WebPalette.danger50Xfef2f2;
        border = WebPalette.danger100Xfecaca;
        label = '• Vướng mắc';
        break;
      case 'todo':
      default:
        color = WebPalette.neutral600;
        bg = WebPalette.neutral100;
        border = WebPalette.neutral200;
        label = '• Chưa làm';
        break;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: border),
      ),
      child: Text(label, style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: color)),
    );
  }
}

