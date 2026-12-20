import 'package:flutter/material.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../domain/models/correspondence_models.dart';
import '../../../domain/repositories/i_correspondence_repository.dart';
import '../../../data/repositories/correspondence_repository_impl.dart';
import '../correspondence_letter_card.dart';
import '../correspondence_letter_detail_bottom_sheet.dart';
import '../../../utils/correspondence_register_exporter.dart';
import '../../utils/correspondence_error.dart';
import '../../../../../core/theme/text_scale.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Tab hiển thị "Sổ công văn đến" hoặc "Sổ công văn đi" theo năm (matching LedgerView 1:1)
class ReportLedgerTabView extends StatefulWidget {
  final String direction; // 'incoming' | 'outgoing'
  final int year;
  final String today;

  const ReportLedgerTabView({
    super.key,
    required this.direction,
    required this.year,
    required this.today,
  });

  @override
  State<ReportLedgerTabView> createState() => _ReportLedgerTabViewState();
}

class _ReportLedgerTabViewState extends State<ReportLedgerTabView> {
  final ICorrespondenceRepository _repository = CorrespondenceRepositoryImpl();
  final TextEditingController _searchController = TextEditingController();

  bool _isLoading = true;
  String? _errorMessage;
  List<LetterSummary> _letters = [];

  String _selectedMonth = ''; // '' = Tất cả các tháng
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void didUpdateWidget(covariant ReportLedgerTabView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.direction != widget.direction || oldWidget.year != widget.year) {
      _loadData();
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final items = await _repository.getLedger(widget.direction, widget.year);
      if (!mounted) return;
      setState(() {
        _letters = items;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'correspondence.report.ledger.load_failed'.tr();
        _isLoading = false;
      });
    }
  }

  List<LetterSummary> _getFilteredLetters() {
    return _letters.where((letter) {
      // 1. Lọc theo tháng
      if (_selectedMonth.isNotEmpty) {
        final date = (widget.direction == 'outgoing' &&
                letter.publishedOn != null &&
                letter.publishedOn!.isNotEmpty)
            ? letter.publishedOn!
            : letter.receivedOn;
        final targetPrefix = '${widget.year}-$_selectedMonth';
        if (!date.startsWith(targetPrefix)) {
          return false;
        }
      }

      // 2. Lọc theo từ khóa tìm kiếm
      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        final matchSubject = letter.subject.toLowerCase().contains(q);
        final matchNo = letter.displayNo.toLowerCase().contains(q) ||
            letter.incomingNo.toLowerCase().contains(q) ||
            (letter.outgoingNo != null && letter.outgoingNo!.toLowerCase().contains(q));
        final matchOrg = letter.senderOrg.toLowerCase().contains(q);
        final matchRecipient = (letter.recipient ?? '').toLowerCase().contains(q);
        if (!matchSubject && !matchNo && !matchOrg && !matchRecipient) {
          return false;
        }
      }

      return true;
    }).toList();
  }

  Future<void> _exportExcel(List<LetterSummary> filtered) async {
    if (filtered.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('correspondence.report.ledger.export_empty'.tr()),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('correspondence.report.ledger.export_preparing'.tr()),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );

    try {
      final count = await CorrespondenceRegisterExporter.exportRegisterExcel(
        direction: widget.direction,
        letters: filtered,
      );

      if (!mounted) return;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('correspondence.report.ledger.export_success'.tr(args: {'count': count})),
          backgroundColor: WebPalette.success500,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('correspondence.report.ledger.export_failed'.tr(args: {'error': correspondenceErrorMessage(e, 'common.error_generic'.tr())})),
          backgroundColor: WebPalette.danger500,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: 40),
          child: CircularProgressIndicator(strokeWidth: 2.5),
        ),
      );
    }

    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 30),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(LucideIcons.circleAlert, size: 40, color: WebPalette.danger400Xef4444),
              const SizedBox(height: 10),
              Text(
                _errorMessage!,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13, color: WebPalette.neutral600),
              ),
              const SizedBox(height: 12),
              ElevatedButton.icon(
                onPressed: _loadData,
                icon: const Icon(LucideIcons.refreshCw, size: 16),
                label: Text('common.retry'.tr()),
                style: ElevatedButton.styleFrom(
                  backgroundColor: WebPalette.info700X0284c7,
                  foregroundColor: Colors.white,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final filtered = _getFilteredLetters();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Filter toolbar
        Row(
          children: [
            // Month Dropdown
            Container(
              height: scaledExtent(context, 38),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: WebPalette.neutral300),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: _selectedMonth,
                  icon: const Icon(LucideIcons.chevronDown, size: 16),
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: WebPalette.neutral800,
                  ),
                  onChanged: (val) {
                    setState(() {
                      _selectedMonth = val ?? '';
                    });
                  },
                  items: [
                    DropdownMenuItem(value: '', child: Text('correspondence.report.ledger.all_months'.tr())),
                    ...List.generate(12, (index) {
                      final m = (index + 1).toString().padLeft(2, '0');
                      return DropdownMenuItem(value: m, child: Text('correspondence.report.ledger.month_option'.tr(args: {'month': index + 1})));
                    }),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),

            // Export Excel Button
            InkWell(
              onTap: () => _exportExcel(filtered),
              borderRadius: BorderRadius.circular(8),
              child: Container(
                height: scaledExtent(context, 38),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: WebPalette.neutral300),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(LucideIcons.clipboardList, size: 15, color: WebPalette.neutral600),
                    const SizedBox(width: 5),
                    Text(
                      'correspondence.report.ledger.export_excel'.tr(),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: WebPalette.neutral700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),

        // Search Input
        Container(
          height: scaledExtent(context, 38),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: WebPalette.neutral300),
          ),
          child: TextField(
            controller: _searchController,
            onChanged: (val) {
              setState(() {
                _searchQuery = val.trim();
              });
            },
            style: const TextStyle(fontSize: 12.5),
            decoration: InputDecoration(
              isDense: true,
              hintText: 'correspondence.report.ledger.search_hint'.tr(),
              hintStyle: const TextStyle(fontSize: 12, color: WebPalette.neutral400),
              prefixIcon: const Icon(LucideIcons.search, size: 16, color: WebPalette.neutral500),
              suffixIcon: _searchController.text.isNotEmpty
                  ? InkWell(
                      onTap: () {
                        _searchController.clear();
                        setState(() {
                          _searchQuery = '';
                        });
                      },
                      child: const Icon(LucideIcons.x, size: 15, color: WebPalette.neutral400),
                    )
                  : null,
              border: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(vertical: 9),
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Letters List
        if (filtered.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 30),
            child: Center(
              child: Text(
                'correspondence.report.ledger.empty'.tr(),
                style: const TextStyle(fontSize: 13, color: WebPalette.neutral400),
              ),
            ),
          )
        else
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: filtered.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (ctx, index) {
              final letter = filtered[index];
              return CorrespondenceLetterCard(
                letter: letter,
                today: widget.today,
                onTap: () {
                  CorrespondenceLetterDetailBottomSheet.show(
                    context,
                    letter,
                    widget.today,
                  );
                },
              );
            },
          ),
      ],
    );
  }
}
