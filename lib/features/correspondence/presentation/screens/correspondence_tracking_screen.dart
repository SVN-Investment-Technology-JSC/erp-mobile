import 'dart:async';
import 'package:flutter/material.dart';
import '../../../../core/i18n/app_i18n.dart';
import '../../data/repositories/correspondence_repository_impl.dart';
import '../../domain/models/correspondence_models.dart';
import '../../domain/repositories/i_correspondence_repository.dart';
import '../widgets/correspondence_letter_detail_bottom_sheet.dart';
import '../widgets/dialogs/remind_letter_dialog.dart';
import '../../../../core/theme/text_scale.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Screen "Theo dõi đôn đốc" (Tracking View) matching Savina ERP Web 1:1
/// Hiển thị toàn bộ công văn có hạn xử lý, quá hạn và đôn đốc nhắc việc.
class CorrespondenceTrackingScreen extends StatefulWidget {
  final String initialFilter; // 'overdue' | 'soon' | 'all'

  const CorrespondenceTrackingScreen({
    super.key,
    this.initialFilter = 'overdue',
  });

  @override
  State<CorrespondenceTrackingScreen> createState() => _CorrespondenceTrackingScreenState();
}

class _CorrespondenceTrackingScreenState extends State<CorrespondenceTrackingScreen> {
  final ICorrespondenceRepository _repository = CorrespondenceRepositoryImpl();
  final TextEditingController _searchController = TextEditingController();

  bool _isLoading = true;
  String? _errorMessage;
  List<LetterSummary> _allLetters = [];
  CorrespondenceStatus _status = const CorrespondenceStatus();

  late String _currentFilter; // 'overdue' | 'soon' | 'all'
  String _searchQuery = '';
  Timer? _debounceTimer;
  late final String _today;

  @override
  void initState() {
    super.initState();
    _today = CorrespondenceDateUtils.localToday();
    _currentFilter = widget.initialFilter;
    _loadData();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _debounceTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final results = await Future.wait([
        _repository.getLetters(box: 'tracking'),
        _repository.getStatus(),
      ]);

      if (!mounted) return;
      setState(() {
        _allLetters = results[0] as List<LetterSummary>;
        _status = results[1] as CorrespondenceStatus;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'correspondence.tracking.load_failed'.tr();
        _isLoading = false;
      });
    }
  }

  int _daysUntil(String? dueOn) {
    if (dueOn == null || dueOn.isEmpty) return 999;
    try {
      final dueDate = DateTime.parse('${dueOn.substring(0, 10)}T00:00:00Z');
      final todayDate = DateTime.parse('${_today.substring(0, 10)}T00:00:00Z');
      return dueDate.difference(todayDate).inDays;
    } catch (_) {
      return 999;
    }
  }

  Map<String, int> _getCounts() {
    int overdue = 0;
    int soon = 0;
    int all = _allLetters.length;

    for (final l in _allLetters) {
      final days = _daysUntil(l.dueOn);
      if (days < 0) {
        overdue++;
      } else if (days <= 3) {
        soon++;
      }
    }
    return {'overdue': overdue, 'soon': soon, 'all': all};
  }

  List<LetterSummary> _getFilteredLetters() {
    return _allLetters.where((letter) {
      final days = _daysUntil(letter.dueOn);

      // 1. Filter Tab
      if (_currentFilter == 'overdue' && days >= 0) {
        return false;
      }
      if (_currentFilter == 'soon' && (days < 0 || days > 3)) {
        return false;
      }

      // 2. Search
      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        final matchSubject = letter.subject.toLowerCase().contains(q);
        final matchNo = letter.displayNo.toLowerCase().contains(q);
        final matchOrg = letter.senderOrg.toLowerCase().contains(q);
        final matchRecipient = (letter.recipient ?? '').toLowerCase().contains(q);
        if (!matchSubject && !matchNo && !matchOrg && !matchRecipient) {
          return false;
        }
      }
      return true;
    }).toList();
  }

  /// Như web `RemindDialog`: chọn lý do (bắt buộc) và nhập lời nhắn (bắt buộc).
  Future<void> _showRemindDialog(LetterSummary letter) async {
    final sent = await RemindLetterDialog.show(
      context,
      letterId: letter.id,
      displayNo: letter.displayNo,
      stageLabel: letter.stageLabel,
    );
    if (!sent || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('correspondence.tracking.remind_sent'.tr(args: {'no': letter.displayNo})),
        behavior: SnackBarBehavior.floating,
        backgroundColor: WebPalette.success500,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final counts = _getCounts();
    final visibleLetters = _getFilteredLetters();
    final canRemind = _status.canRegister || _status.canReadReports || _status.isTenantAdmin;

    return Scaffold(
      backgroundColor: WebPalette.neutral50,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0.5,
        titleSpacing: 0,
        leading: IconButton(
          icon: const Icon(LucideIcons.arrowLeft, color: WebPalette.neutral800),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'correspondence.tracking.title'.tr(),
              style: const TextStyle(
                fontSize: 16.5,
                fontWeight: FontWeight.w800,
                color: WebPalette.neutral900,
              ),
            ),
            Text(
              'correspondence.tracking.breadcrumb'.tr(),
              style: const TextStyle(fontSize: 11, color: WebPalette.neutral500),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(LucideIcons.refreshCw, color: WebPalette.neutral600),
            onPressed: _loadData,
          ),
        ],
      ),
      body: Column(
        children: [
          // Filter Tabs & Search
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            child: Column(
              children: [
                // Horizontal Tabs (Quá hạn · Sắp đến hạn · Tất cả)
                Row(
                  children: [
                    _buildFilterChip(
                      id: 'overdue',
                      label: 'correspondence.filter.stage_overdue'.tr(),
                      count: counts['overdue'] ?? 0,
                      isToneDanger: true,
                    ),
                    const SizedBox(width: 8),
                    _buildFilterChip(
                      id: 'soon',
                      label: 'correspondence.tracking.filter_soon'.tr(),
                      count: counts['soon'] ?? 0,
                      isToneWarning: true,
                    ),
                    const SizedBox(width: 8),
                    _buildFilterChip(
                      id: 'all',
                      label: 'correspondence.tracking.filter_all'.tr(),
                      count: counts['all'] ?? 0,
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // Search field
                Container(
                  height: scaledExtent(context, 38),
                  decoration: BoxDecoration(
                    color: WebPalette.neutral50,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: WebPalette.neutral300),
                  ),
                  child: TextField(
                    controller: _searchController,
                    onChanged: (val) {
                      setState(() => _searchQuery = val.trim());
                    },
                    style: const TextStyle(fontSize: 12.5),
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: 'correspondence.tracking.search_hint'.tr(),
                      hintStyle: const TextStyle(fontSize: 12, color: WebPalette.neutral400),
                      prefixIcon: const Icon(LucideIcons.search, size: 16, color: WebPalette.neutral500),
                      suffixIcon: _searchController.text.isNotEmpty
                          ? InkWell(
                              onTap: () {
                                _searchController.clear();
                                setState(() => _searchQuery = '');
                              },
                              child: const Icon(LucideIcons.x, size: 15, color: WebPalette.neutral400),
                            )
                          : null,
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(vertical: 9),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, thickness: 0.8, color: WebPalette.neutral200),

          // Body List / Loading / Empty
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(strokeWidth: 2.5))
                : _errorMessage != null
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(_errorMessage!, style: const TextStyle(color: WebPalette.danger500)),
                            const SizedBox(height: 8),
                            ElevatedButton(onPressed: _loadData, child: Text('common.retry'.tr())),
                          ],
                        ),
                      )
                    : visibleLetters.isEmpty
                        ? _buildEmptyState()
                        : RefreshIndicator(
                            onRefresh: _loadData,
                            child: ListView.separated(
                              padding: const EdgeInsets.all(12),
                              itemCount: visibleLetters.length,
                              separatorBuilder: (_, index) => const SizedBox(height: 10),
                              itemBuilder: (context, index) {
                                final letter = visibleLetters[index];
                                return _buildTrackingCard(letter, canRemind);
                              },
                            ),
                          ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip({
    required String id,
    required String label,
    required int count,
    bool isToneDanger = false,
    bool isToneWarning = false,
  }) {
    final isSelected = _currentFilter == id;
    Color activeBg = WebPalette.info500;
    Color normalBg = WebPalette.neutral100;
    Color normalBorder = WebPalette.neutral200;
    Color normalText = WebPalette.neutral600;

    if (isToneDanger) {
      activeBg = WebPalette.danger500;
      if (!isSelected && count > 0) {
        normalBg = WebPalette.danger50Xfef2f2;
        normalBorder = WebPalette.danger100Xfecaca;
        normalText = WebPalette.danger500;
      }
    } else if (isToneWarning) {
      activeBg = WebPalette.warning600Xd97706;
      if (!isSelected && count > 0) {
        normalBg = WebPalette.primary50;
        normalBorder = WebPalette.primary300Xfde68a;
        normalText = WebPalette.warning600Xd97706;
      }
    }

    return Expanded(
      child: InkWell(
        onTap: () {
          setState(() => _currentFilter = id);
        },
        borderRadius: BorderRadius.circular(20),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 7),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: isSelected ? activeBg : normalBg,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: isSelected ? activeBg : normalBorder),
          ),
          child: Text(
            '$label · $count',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
              color: isSelected ? Colors.white : normalText,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTrackingCard(LetterSummary letter, bool canRemind) {
    final isIncoming = letter.direction == 'incoming';
    final due = CorrespondenceDateUtils.dueText(letter.dueOn, letter.stage, _today);
    final partyText = isIncoming
        ? letter.senderOrg
        : (letter.recipient != null && letter.recipient!.isNotEmpty ? '→ ${letter.recipient}' : '');

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: due?.isOverdue == true ? WebPalette.danger100Xfecaca : WebPalette.neutral200,
          width: due?.isOverdue == true ? 1.2 : 0.8,
        ),
        boxShadow: const [
          BoxShadow(
            color: WebPalette.neutral900A05,
            blurRadius: 4,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: InkWell(
        onTap: () => CorrespondenceLetterDetailBottomSheet.show(context, letter, _today),
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(13),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header: Số hiệu, Chiều văn bản (Đến/Đi), Due status
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // Direction Icon Pill
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: isIncoming ? WebPalette.neutral100Xeff6ff : WebPalette.neutral100Xeef2ff,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isIncoming ? LucideIcons.inbox : LucideIcons.send,
                          size: 12,
                          color: isIncoming ? WebPalette.info500 : WebPalette.info500X4f46e5,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          isIncoming ? 'correspondence.list.direction_in'.tr() : 'correspondence.list.direction_out'.tr(),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: isIncoming ? WebPalette.info500 : WebPalette.info500X4f46e5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),

                  // Số hiệu
                  Expanded(
                    child: Text(
                      letter.displayNo,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: WebPalette.neutral900,
                      ),
                    ),
                  ),

                  // Due badge
                  if (due != null)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: due.bgColor,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        due.text,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: due.color,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 7),

              // Trích yếu (Subject)
              Text(
                letter.subject,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: WebPalette.neutral800,
                ),
              ),

              // Gửi / Nhận hint
              if (partyText.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  partyText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: WebPalette.neutral500),
                ),
              ],
              const SizedBox(height: 10),

              const Divider(height: 1, thickness: 0.6, color: WebPalette.neutral100),
              const SizedBox(height: 8),

              // Step / Assignee and Action Button
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'correspondence.tracking.step'.tr(args: {'stage': letter.stageLabel}),
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: WebPalette.neutral700,
                          ),
                        ),
                        if (letter.authorName != null && letter.authorName!.isNotEmpty)
                          Text(
                            letter.authorName!,
                            style: const TextStyle(fontSize: 11, color: WebPalette.neutral400),
                          ),
                      ],
                    ),
                  ),

                  // Nút Đôn đốc
                  if (canRemind)
                    OutlinedButton.icon(
                      onPressed: () => _showRemindDialog(letter),
                      icon: const Icon(LucideIcons.bellRing, size: 14),
                      label: Text('correspondence.tracking.remind'.tr()),
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        foregroundColor: WebPalette.warning600Xd97706,
                        side: const BorderSide(color: WebPalette.primary300Xfde68a),
                        backgroundColor: WebPalette.primary50,
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    String message = 'correspondence.tracking.empty_all'.tr();
    if (_currentFilter == 'overdue') {
      message = 'correspondence.tracking.empty_overdue'.tr();
    } else if (_currentFilter == 'soon') {
      message = 'correspondence.tracking.empty_soon'.tr();
    }

    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 60,
            height: 60,
            decoration: const BoxDecoration(
              color: WebPalette.neutral100,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              LucideIcons.circleCheck,
              size: 32,
              color: WebPalette.success500,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            message,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: WebPalette.neutral700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'correspondence.tracking.empty_hint'.tr(),
            style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral500),
          ),
        ],
      ),
    );
  }
}
