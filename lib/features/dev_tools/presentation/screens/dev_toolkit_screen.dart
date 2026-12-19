import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../../core/config/app_environment.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/dev_toolkit_controller.dart';
import '../tabs/dev_gps_testing_tab.dart';
import '../tabs/dev_inspector_tab.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Màn hình chính Developer Toolkit.
/// Kiểm tra lại quyền ở tầng Screen (`initState` + `build`): nếu không hợp lệ sẽ từ chối truy cập
/// và reset toàn bộ trạng thái Developer Toolkit.
class DevToolkitScreen extends StatefulWidget {
  const DevToolkitScreen({super.key});

  @override
  State<DevToolkitScreen> createState() => _DevToolkitScreenState();
}

class _DevToolkitScreenState extends State<DevToolkitScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final auth = context.read<AuthProvider>();
      if (!DevToolkitAccess.canAccess(auth)) {
        DevToolkitController.instance.reset();
        Navigator.of(context).pop();
      }
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    if (!DevToolkitAccess.canAccess(auth)) {
      return Scaffold(
        appBar: AppBar(title: const Text('Developer Toolkit')),
        body: const Center(
          child: Text('Không có quyền truy cập Developer Toolkit.', style: TextStyle(color: WebPalette.neutral500)),
        ),
      );
    }

    return Scaffold(
      backgroundColor: WebPalette.neutral50,
      appBar: AppBar(
        backgroundColor: WebPalette.neutral900,
        foregroundColor: Colors.white,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Developer Toolkit', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            Text(
              'ENV: ${AppEnvironment.name.toUpperCase()} • ${auth.email ?? ''}',
              style: const TextStyle(fontSize: 11, color: WebPalette.neutral400),
            ),
          ],
        ),
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: WebPalette.info400X38bdf8,
          labelColor: Colors.white,
          unselectedLabelColor: WebPalette.neutral400,
          tabs: const [
            Tab(icon: Icon(LucideIcons.crosshair, size: 18), text: 'GPS & Chấm công'),
            Tab(icon: Icon(LucideIcons.bug, size: 18), text: 'API & Logs'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: const [
          DevGpsTestingTab(),
          DevInspectorTab(),
        ],
      ),
    );
  }
}
