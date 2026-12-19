import 'dart:async';
import 'package:flutter/material.dart';
import '../../../../core/i18n/app_i18n.dart';
import '../../data/repositories/correspondence_repository_impl.dart';
import '../../domain/models/correspondence_models.dart';
import '../../domain/repositories/i_correspondence_repository.dart';
import '../widgets/archive/archive_tree_view.dart';
import '../widgets/archive/archive_dossier_sheet.dart';
import '../widgets/correspondence_outgoing_dialog.dart';
import '../widgets/correspondence_intake_dialog.dart';
import '../../../../core/theme/text_scale.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Màn hình "Kho lưu trữ" (Correspondence Archive) đồng bộ 1:1 với Savina ERP Web
class CorrespondenceArchiveScreen extends StatefulWidget {
  const CorrespondenceArchiveScreen({super.key});

  @override
  State<CorrespondenceArchiveScreen> createState() => _CorrespondenceArchiveScreenState();
}

class _CorrespondenceArchiveScreenState extends State<CorrespondenceArchiveScreen> {
  final ICorrespondenceRepository _repository = CorrespondenceRepositoryImpl();

  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();

  bool _isLoading = true;
  String? _errorMessage;

  ArchiveTree? _tree;
  CorrespondenceStatus _status = const CorrespondenceStatus();
  String _today = '';

  String _searchQuery = '';
  bool _onlyArchived = false;
  final Set<String> _openKeys = <String>{};

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final now = DateTime.now();
      final y = now.year.toString().padLeft(4, '0');
      final m = now.month.toString().padLeft(2, '0');
      final d = now.day.toString().padLeft(2, '0');
      _today = '$y-$m-$d';

      final results = await Future.wait([
        _repository.getArchiveTree(),
        _repository.getStatus(),
      ]);

      if (!mounted) return;

      final tree = results[0] as ArchiveTree;
      final status = results[1] as CorrespondenceStatus;

      // Mặc định mở năm mới nhất và 2 nhánh đến/đi của năm đó (giống Web 1:1)
      if (_openKeys.isEmpty && tree.years.isNotEmpty) {
        final latestYear = tree.years[0];
        _openKeys.add('y-${latestYear.year}');
        for (final group in latestYear.groups) {
          _openKeys.add('g-${latestYear.year}-${group.direction}');
        }
      }

      setState(() {
        _tree = tree;
        _status = status;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'correspondence.archive.load_failed'.tr();
        _isLoading = false;
      });
    }
  }

  void _onToggleKey(String key) {
    setState(() {
      if (_openKeys.contains(key)) {
        _openKeys.remove(key);
      } else {
        _openKeys.add(key);
      }
    });
  }

  void _onSelectDossier(ArchiveDossier dossier) {
    ArchiveDossierSheet.show(
      context,
      dossier: dossier,
      today: _today,
      onRefresh: _loadData,
    );
  }

  @override
  Widget build(BuildContext context) {
    final canCreateOutgoing = _status.canCreateOutgoing || _status.isTenantAdmin;
    final canRegister = _status.canRegister || _status.isTenantAdmin;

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
              'correspondence.archive.title'.tr(),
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
                  'correspondence.archive.breadcrumb'.tr(),
                  style: const TextStyle(fontSize: 11, color: WebPalette.neutral500),
                ),
              ],
            ),
          ],
        ),
        actions: [
          // Nút Soạn công văn đi
          if (canCreateOutgoing)
            IconButton(
              icon: const Icon(LucideIcons.filePen, color: WebPalette.info700X0284c7),
              tooltip: 'correspondence.overview.action_compose_outgoing'.tr(),
              onPressed: () => CorrespondenceOutgoingDialog.show(
                context,
                onCreated: _loadData,
              ),
            ),
          // Nút Tiếp nhận công văn đến
          if (canRegister)
            IconButton(
              icon: const Icon(LucideIcons.circlePlus, color: WebPalette.success600X059669),
              tooltip: 'correspondence.overview.action_register_incoming'.tr(),
              onPressed: () => CorrespondenceIntakeDialog.show(
                context,
                onCreated: _loadData,
              ),
            ),
          IconButton(
            icon: const Icon(LucideIcons.refreshCw, color: WebPalette.neutral500),
            tooltip: 'common.refresh'.tr(),
            onPressed: _loadData,
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
            child: Container(
              height: scaledExtent(context, 40),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: WebPalette.neutral300),
              ),
              child: TextField(
                controller: _searchController,
                focusNode: _searchFocusNode,
                onChanged: (val) {
                  setState(() {
                    _searchQuery = val.trim();
                  });
                },
                style: const TextStyle(fontSize: 13),
                decoration: InputDecoration(
                  isDense: true,
                  hintText: 'correspondence.archive.search_hint'.tr(),
                  hintStyle: const TextStyle(fontSize: 12, color: WebPalette.neutral400),
                  prefixIcon: const Icon(LucideIcons.search, size: 18, color: WebPalette.neutral500),
                  suffixIcon: _searchController.text.isNotEmpty
                      ? InkWell(
                          onTap: () {
                            _searchController.clear();
                            setState(() {
                              _searchQuery = '';
                            });
                          },
                          child: const Icon(LucideIcons.x, size: 16, color: WebPalette.neutral400),
                        )
                      : null,
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 10),
                ),
              ),
            ),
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

              // 2. Checkbox: Chỉ hồ sơ đã lưu trữ (matching Web 1:1)
              InkWell(
                onTap: () {
                  setState(() {
                    _onlyArchived = !_onlyArchived;
                  });
                },
                borderRadius: BorderRadius.circular(6),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 22,
                        height: 22,
                        child: Checkbox(
                          value: _onlyArchived,
                          onChanged: (val) {
                            setState(() {
                              _onlyArchived = val ?? false;
                            });
                          },
                          activeColor: WebPalette.info700X0284c7, checkColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'correspondence.archive.only_archived'.tr(),
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                          color: WebPalette.neutral700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // 3. Tree Content
              if (_isLoading)
                const Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 40),
                    child: CircularProgressIndicator(strokeWidth: 2.5),
                  ),
                )
              else if (_errorMessage != null)
                Center(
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
                )
              else if (_tree != null)
                ArchiveTreeView(
                  tree: _tree!,
                  searchQuery: _searchQuery,
                  onlyArchived: _onlyArchived,
                  openKeys: _openKeys,
                  onToggleKey: _onToggleKey,
                  onSelectDossier: _onSelectDossier,
                ),
            ],
          ),
        ),
      ),
          ),
        ],
      ),
    );
  }
}
