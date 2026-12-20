import 'package:flutter/material.dart';
import '../../../../core/i18n/app_i18n.dart';
import '../../data/repositories/correspondence_repository_impl.dart';
import '../../domain/models/correspondence_models.dart';
import '../../domain/repositories/i_correspondence_repository.dart';
import '../utils/correspondence_error.dart';
import '../widgets/config/config_catalog_tab.dart';
import '../widgets/config/config_register_tab.dart';
import '../widgets/config/config_workflow_tab.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Cấu hình Văn thư cho người quản trị (web: nút bánh răng "Cấu hình"): quy trình duyệt, danh mục, sổ và đánh số
/// (kèm cấu hình sổ văn thư, ủy quyền duyệt). Chỉ vào được khi có quyền cấu hình hay quản lý ủy quyền.
/// Phần sơ đồ tổ chức (xem cây phòng ban) của web không đưa lên điện thoại: sơ đồ đã dùng làm nguồn chọn người, phòng ban, chức danh.
class CorrespondenceConfigScreen extends StatefulWidget {
  final bool canConfigure;
  final bool canManageDelegations;
  final ICorrespondenceRepository? repository;

  const CorrespondenceConfigScreen({super.key, required this.canConfigure, required this.canManageDelegations, this.repository});

  /// Màn có thể mở khi người dùng có quyền cấu hình, quản lý ủy quyền hoặc là quản trị tenant.
  static bool canOpen(CorrespondenceStatus status) => status.canConfigure || status.canManageDelegations || status.isTenantAdmin;

  static Future<void> open(BuildContext context, CorrespondenceStatus status) {
    return Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => CorrespondenceConfigScreen(
        canConfigure: status.canConfigure || status.isTenantAdmin,
        canManageDelegations: status.canManageDelegations || status.isTenantAdmin,
      ),
    ));
  }

  @override
  State<CorrespondenceConfigScreen> createState() => _CorrespondenceConfigScreenState();
}

class _CorrespondenceConfigScreenState extends State<CorrespondenceConfigScreen> with SingleTickerProviderStateMixin {
  late final ICorrespondenceRepository _repository = widget.repository ?? CorrespondenceRepositoryImpl();
  late final TabController _tabs = TabController(length: widget.canConfigure ? 3 : 1, vsync: this);
  CorrespondenceConfig? _config;
  CorrespondenceDirectory _directory = const CorrespondenceDirectory();
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = _config == null;
      _error = null;
    });
    try {
      final results = await Future.wait([_repository.getConfigStrict(), _repository.getDirectory()]);
      if (!mounted) return;
      setState(() {
        _config = results[0] as CorrespondenceConfig;
        _directory = results[1] as CorrespondenceDirectory;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = correspondenceErrorMessage(e, 'correspondence.config.load_failed'.tr());
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final config = _config;
    return Scaffold(
      backgroundColor: WebPalette.neutral50,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: WebPalette.neutral900,
        elevation: 0.5,
        title: Text('correspondence.config.title'.tr(), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        actions: [IconButton(icon: const Icon(LucideIcons.refreshCw), tooltip: 'common.refresh'.tr(), onPressed: _load)],
        bottom: widget.canConfigure
            ? TabBar(
                controller: _tabs,
                tabs: [
                  Tab(text: 'correspondence.config.tab_workflows'.tr()),
                  Tab(text: 'correspondence.config.tab_catalog'.tr()),
                  Tab(text: 'correspondence.config.tab_registers'.tr()),
                ],
              )
            : null,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : config == null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_error ?? 'correspondence.config.load_failed'.tr(), style: const TextStyle(color: WebPalette.danger500)),
                      const SizedBox(height: 8),
                      ElevatedButton(onPressed: _load, child: Text('common.retry'.tr())),
                    ],
                  ),
                )
              : widget.canConfigure
                  ? TabBarView(
                      controller: _tabs,
                      children: [
                        ConfigWorkflowTab(config: config, directory: _directory, canConfigure: true, onChanged: _load, repository: _repository),
                        ConfigCatalogTab(config: config, directory: _directory, canConfigure: true, onChanged: _load, repository: _repository),
                        ConfigRegisterTab(
                          config: config,
                          directory: _directory,
                          canConfigure: true,
                          canManageDelegations: widget.canManageDelegations,
                          onChanged: _load,
                          repository: _repository,
                        ),
                      ],
                    )
                  : ConfigRegisterTab(
                      config: config,
                      directory: _directory,
                      canConfigure: false,
                      canManageDelegations: widget.canManageDelegations,
                      onChanged: _load,
                      repository: _repository,
                    ),
    );
  }
}
