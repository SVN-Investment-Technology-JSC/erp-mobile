import 'package:flutter/material.dart';
import '../../../../core/i18n/app_i18n.dart';
import '../../data/repositories/correspondence_repository_impl.dart';
import '../../domain/models/correspondence_models.dart';
import '../../domain/repositories/i_correspondence_repository.dart';
import '../widgets/correspondence_kpi_cards.dart';
import '../widgets/correspondence_stepper_flow_card.dart';
import '../widgets/correspondence_urgent_letters_view.dart';
import '../widgets/correspondence_outgoing_dialog.dart';
import '../widgets/correspondence_intake_dialog.dart';
import 'correspondence_config_screen.dart';
import 'correspondence_mine_screen.dart';
import 'correspondence_incoming_screen.dart';
import 'correspondence_outgoing_screen.dart';
import 'correspondence_archive_screen.dart';
import 'correspondence_tracking_screen.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class CorrespondenceOverviewScreen extends StatefulWidget {
  const CorrespondenceOverviewScreen({super.key});

  @override
  State<CorrespondenceOverviewScreen> createState() => _CorrespondenceOverviewScreenState();
}

class _CorrespondenceOverviewScreenState extends State<CorrespondenceOverviewScreen> {
  final ICorrespondenceRepository _repository = CorrespondenceRepositoryImpl();

  bool _isLoading = true;
  String? _errorMessage;
  CorrespondenceOverview _overview = const CorrespondenceOverview();
  CorrespondenceStatus _status = const CorrespondenceStatus();
  late final String _today;

  @override
  void initState() {
    super.initState();
    _today = CorrespondenceDateUtils.localToday();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final results = await Future.wait([
        _repository.getOverview(),
        _repository.getStatus(),
      ]);

      if (!mounted) return;
      setState(() {
        _overview = results[0] as CorrespondenceOverview;
        _status = results[1] as CorrespondenceStatus;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'correspondence.overview.load_failed'.tr();
        _isLoading = false;
      });
    }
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
        content: Text('correspondence.overview.feature_coming_soon'.tr(args: {'action': action})),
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
              'correspondence.overview.title'.tr(),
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
                  'correspondence.overview.breadcrumb'.tr(),
                  style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500),
                ),
              ],
            ),
          ],
        ),
        actions: [
          // Cấu hình (quy trình duyệt, danh mục, sổ và đánh số): người có quyền cấu hình hay quản lý ủy quyền
          if (CorrespondenceConfigScreen.canOpen(_status))
            IconButton(
              icon: const Icon(LucideIcons.settings, color: WebPalette.neutral500),
              tooltip: 'correspondence.config.title'.tr(),
              onPressed: () => CorrespondenceConfigScreen.open(context, _status),
            ),
          IconButton(
            icon: const Icon(LucideIcons.refreshCw, color: WebPalette.neutral500),
            onPressed: _loadData,
          ),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(strokeWidth: 2.5, color: WebPalette.info700X0284c7),
            const SizedBox(height: 14),
            Text(
              'correspondence.overview.loading'.tr(),
              style: const TextStyle(fontSize: 13, color: WebPalette.neutral500),
            ),
          ],
        ),
      );
    }

    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(LucideIcons.circleAlert, size: 48, color: WebPalette.danger400Xef4444),
              const SizedBox(height: 12),
              Text(
                _errorMessage!,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 14, color: WebPalette.neutral600),
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: _loadData,
                icon: const Icon(LucideIcons.refreshCw, size: 18),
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

    return RefreshIndicator(
      color: WebPalette.info700X0284c7,
      onRefresh: _loadData,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top Action Buttons matching Web
            _buildTopActions(),
            const SizedBox(height: 14),

            // 1. KPI Cards (6 metrics)
            CorrespondenceKpiCards(
              overview: _overview,
              onSelectFilter: (key) {
                if (key == 'mine') {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const CorrespondenceMineScreen()),
                  );
                } else if (key == 'incoming') {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const CorrespondenceIncomingScreen()),
                  );
                } else if (key == 'outgoing') {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const CorrespondenceOutgoingScreen()),
                  );
                } else if (key == 'archived') {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const CorrespondenceArchiveScreen()),
                  );
                } else if (key == 'awaiting_approval') {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const CorrespondenceIncomingScreen(initialStage: 'reviewing'),
                    ),
                  );
                } else if (key == 'overdue') {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const CorrespondenceTrackingScreen(initialFilter: 'overdue'),
                    ),
                  );
                }
              },
            ),
            const SizedBox(height: 14),

            // 2. Stepper Flow Cards (Công văn đến theo bước & Công văn đi theo bước)
            CorrespondenceStepperFlowCards(
              overview: _overview,
              onSelectStage: (direction, stage) {
                if (direction == 'incoming') {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => CorrespondenceIncomingScreen(initialStage: stage)),
                  );
                } else if (direction == 'outgoing') {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => CorrespondenceOutgoingScreen(initialStage: stage)),
                  );
                }
              },
            ),
            const SizedBox(height: 14),

            // 3. Urgent Letters Table/List (Cần xử lý gấp)
            CorrespondenceUrgentLettersView(
              letters: _overview.urgent,
              today: _today,
            ),
            const SizedBox(height: 24),
          ],
        ),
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
          // Soạn công văn đi (Outline Button)
          if (canCreateOutgoing) ...[
            OutlinedButton.icon(
              onPressed: () => _onActionTap('Soạn công văn đi'),
              icon: const Icon(LucideIcons.filePen, size: 16, color: WebPalette.info700X0284c7),
              label: Text(
                'correspondence.overview.action_compose_outgoing'.tr(),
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
                'correspondence.overview.action_register_incoming'.tr(),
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
}
