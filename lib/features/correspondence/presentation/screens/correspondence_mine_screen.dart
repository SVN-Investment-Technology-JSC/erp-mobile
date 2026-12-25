import 'dart:async';
import 'package:flutter/material.dart';
import '../../../../core/i18n/app_i18n.dart';
import '../../data/repositories/correspondence_repository_impl.dart';
import '../../domain/models/correspondence_models.dart';
import '../../domain/repositories/i_correspondence_repository.dart';
import '../widgets/correspondence_letter_detail_bottom_sheet.dart';
import '../widgets/correspondence_outgoing_dialog.dart';
import '../widgets/correspondence_intake_dialog.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class CorrespondenceMineScreen extends StatefulWidget {
  const CorrespondenceMineScreen({super.key});

  @override
  State<CorrespondenceMineScreen> createState() => _CorrespondenceMineScreenState();
}

class _CorrespondenceMineScreenState extends State<CorrespondenceMineScreen> {
  final ICorrespondenceRepository _repository = CorrespondenceRepositoryImpl();
  final TextEditingController _searchController = TextEditingController();

  bool _isLoading = true;
  String? _errorMessage;
  List<LetterSummary> _letters = [];
  CorrespondenceStatus _status = const CorrespondenceStatus();
  String _searchQuery = '';
  Timer? _debounceTimer;
  late final String _today;

  @override
  void initState() {
    super.initState();
    _today = CorrespondenceDateUtils.localToday();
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
        _repository.getLetters(box: 'mine', search: _searchQuery),
        _repository.getStatus(),
      ]);

      if (!mounted) return;
      setState(() {
        _letters = results[0] as List<LetterSummary>;
        _status = results[1] as CorrespondenceStatus;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'correspondence.list.mine_load_failed'.tr();
        _isLoading = false;
      });
    }
  }

  void _onSearchChanged(String value) {
    setState(() {
      _searchQuery = value.trim();
    });
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 300), () {
      _loadData();
    });
  }

  void _onActionTap(String action) {
    if (action == 'Soạn công văn đi') {
      CorrespondenceOutgoingDialog.show(context, onCreated: _loadData);
      return;
    }
    if (action == 'Tiếp nhận công văn đến') {
      CorrespondenceIntakeDialog.show(context, onCreated: _loadData);
      return;
    }
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('correspondence.list.feature_coming_soon'.tr(args: {'action': action})),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: WebPalette.neutral50, // Slate 50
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
              'correspondence.list.mine_title'.tr(),
              style: const TextStyle(
                fontSize: 16.5,
                fontWeight: FontWeight.w800,
                color: WebPalette.neutral900,
              ),
            ),
            Row(
              children: [
                const Icon(LucideIcons.house, size: 12, color: WebPalette.neutral500),
                const SizedBox(width: 4),
                Text(
                  'correspondence.list.mine_breadcrumb'.tr(),
                  style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500),
                ),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(LucideIcons.refreshCw, color: WebPalette.neutral500),
            onPressed: _loadData,
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
            child: _buildSearchBar(),
          ),
          Expanded(
            child: RefreshIndicator(
              color: WebPalette.info700X0284c7,
              onRefresh: _loadData,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Top Action Buttons
                    _buildTopActions(),
                    const SizedBox(height: 12),

                    // Content Area: Loading / Error / Empty / List
                    _buildContent(),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopActions() {
    final canCreateOutgoing = _status.canCreateOutgoing || _status.isTenantAdmin;
    final canRegister = _status.canRegister || _status.isTenantAdmin;

    if (!canCreateOutgoing && !canRegister) {
      return const SizedBox.shrink();
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          // Soạn công văn đi (Outlined Button)
          if (canCreateOutgoing) ...[
            OutlinedButton.icon(
              onPressed: () => _onActionTap('Soạn công văn đi'),
              icon: const Icon(LucideIcons.filePen, size: 16, color: WebPalette.info700X0284c7),
              label: Text(
                'correspondence.list.compose_outgoing'.tr(),
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: WebPalette.info700X0284c7,
                ),
              ),
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: WebPalette.info700X0284c7),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                backgroundColor: Colors.white,
              ),
            ),
            const SizedBox(width: 8),
          ],

          // Tiếp nhận công văn đến (Filled Primary Button)
          if (canRegister)
            ElevatedButton.icon(
              onPressed: () => _onActionTap('Tiếp nhận công văn đến'),
              icon: const Icon(LucideIcons.plus, size: 18, color: Colors.white),
              label: Text(
                'correspondence.list.register_incoming'.tr(),
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: WebPalette.info700X0284c7,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                elevation: 0,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSearchBar() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: WebPalette.neutral300),
        boxShadow: const [
          BoxShadow(
            color: WebPalette.neutral900A04,
            blurRadius: 4,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: TextField(
        controller: _searchController,
        onChanged: _onSearchChanged,
        style: const TextStyle(fontSize: 13.5, color: WebPalette.neutral900),
        decoration: InputDecoration(
          hintText: 'correspondence.list.mine_search_hint'.tr(),
          hintStyle: const TextStyle(fontSize: 13, color: WebPalette.neutral400),
          prefixIcon: const Icon(LucideIcons.search, size: 20, color: WebPalette.neutral500),
          suffixIcon: _searchQuery.isNotEmpty
              ? IconButton(
                  icon: const Icon(LucideIcons.x, size: 18, color: WebPalette.neutral400),
                  onPressed: () {
                    _searchController.clear();
                    _onSearchChanged('');
                  },
                )
              : null,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          border: InputBorder.none,
        ),
      ),
    );
  }

  Widget _buildContent() {
    if (_isLoading) {
      return Container(
        height: 180,
        alignment: Alignment.center,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(strokeWidth: 2.5, color: WebPalette.info700X0284c7),
            const SizedBox(height: 12),
            Text(
              'correspondence.list.mine_loading'.tr(),
              style: const TextStyle(fontSize: 13, color: WebPalette.neutral500),
            ),
          ],
        ),
      );
    }

    if (_errorMessage != null) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 30),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: WebPalette.neutral200),
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(LucideIcons.circleAlert, size: 40, color: WebPalette.danger400Xef4444),
              const SizedBox(height: 10),
              Text(
                _errorMessage!,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13.5, color: WebPalette.neutral600),
              ),
              const SizedBox(height: 14),
              ElevatedButton.icon(
                onPressed: _loadData,
                icon: const Icon(LucideIcons.refreshCw, size: 16),
                label: Text('common.retry'.tr()),
                style: ElevatedButton.styleFrom(
                  backgroundColor: WebPalette.info700X0284c7,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (_letters.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: WebPalette.neutral200),
          boxShadow: const [
            BoxShadow(
              color: WebPalette.neutral900A03,
              blurRadius: 4,
              offset: Offset(0, 1),
            ),
          ],
        ),
        child: Center(
          child: Text(
            _searchQuery.isNotEmpty
                ? 'correspondence.list.mine_empty_search'.tr()
                : 'correspondence.list.mine_empty'.tr(),
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 14,
              color: WebPalette.neutral500,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: WebPalette.neutral200),
        boxShadow: const [
          BoxShadow(
            color: WebPalette.neutral900A03,
            blurRadius: 4,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _letters.length,
            separatorBuilder: (_, index) => const Divider(
              height: 1,
              color: WebPalette.neutral100,
            ),
            itemBuilder: (context, index) {
              final letter = _letters[index];
              return _buildLetterItem(context, letter);
            },
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Text(
                  'correspondence.list.showing_count'.tr(args: {'count': _letters.length}),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: WebPalette.neutral500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLetterItem(BuildContext context, LetterSummary letter) {
    final isIncoming = letter.direction == 'incoming';
    final dateStr = CorrespondenceDateUtils.formatDay(
      !isIncoming && letter.publishedOn != null && letter.publishedOn!.isNotEmpty
          ? letter.publishedOn
          : letter.receivedOn,
    );
    final due = CorrespondenceDateUtils.dueText(letter.dueOn, letter.stage, _today);
    final partyText = isIncoming
        ? (letter.senderRef != null && letter.senderRef!.isNotEmpty
            ? '${letter.senderOrg} · ${letter.senderRef}'
            : letter.senderOrg)
        : '${letter.authorUnitName ?? letter.authorName ?? ""} → ${letter.recipient ?? ""}';

    return InkWell(
      onTap: () {
        CorrespondenceLetterDetailBottomSheet.show(context, letter, _today);
      },
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Row 1: Số hiệu, Chiều văn bản (Đến/Đi), Ngày vào sổ & Độ khẩn chip
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 2,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        letter.displayNo,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: WebPalette.neutral900,
                        ),
                      ),
                      Text(
                        '${isIncoming ? 'correspondence.list.direction_in'.tr() : 'correspondence.list.direction_out'.tr()} · $dateStr',
                        style: const TextStyle(
                          fontSize: 12,
                          color: WebPalette.neutral500,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                _buildUrgencyChip(letter),
              ],
            ),
            const SizedBox(height: 6),

            // Row 2: Trích yếu (Tiêu đề công văn)
            Text(
              letter.subject,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: WebPalette.neutral800,
                height: 1.3,
              ),
            ),
            const SizedBox(height: 4),

            // Row 3: Cơ quan ban hành / Gửi đến
            if (partyText.isNotEmpty)
              Text(
                partyText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  color: WebPalette.neutral500,
                ),
              ),
            const SizedBox(height: 10),

            // Row 4: Bước xử lý & Hạn xử lý
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // Bước xử lý
                Expanded(
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _buildStageChip(letter),
                      if (letter.currentAssigneeNames.isNotEmpty)
                        Text(
                          letter.currentAssigneeNames.first,
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: WebPalette.neutral500,
                          ),
                        ),
                    ],
                  ),
                ),
                if (due != null) const SizedBox(width: 8),

                // Hạn xử lý
                if (due != null)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: due.bgColor,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          LucideIcons.clock,
                          size: 13,
                          color: due.color,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          due.text,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: due.color,
                          ),
                        ),
                      ],
                    ),
                  )
                else if (letter.dueOn != null && letter.dueOn!.isNotEmpty)
                  Text(
                    CorrespondenceDateUtils.formatDay(letter.dueOn),
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: WebPalette.neutral500,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildUrgencyChip(LetterSummary letter) {
    final isHighlight = letter.urgencyHighlight;
    final color = isHighlight ? WebPalette.danger500 : WebPalette.info500;
    final bgColor = isHighlight ? WebPalette.danger50Xfee2e2 : WebPalette.neutral100Xeff6ff;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 5),
          Text(
            letter.urgencyName,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStageChip(LetterSummary letter) {
    Color textColor = WebPalette.info500;
    Color bgColor = WebPalette.neutral100Xeff6ff;

    if (letter.stage == 'reviewing') {
      textColor = WebPalette.warning600Xd97706;
      bgColor = WebPalette.primary100Xfef3c7;
    } else if (letter.stage == 'archived') {
      textColor = WebPalette.success500;
      bgColor = WebPalette.neutral100Xf0fdf4;
    }

    final label = letter.stageLabel.isNotEmpty
        ? letter.stageLabel
        : CorrespondenceConstants.stageLabelOf(letter.stage);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: textColor,
        ),
      ),
    );
  }
}
