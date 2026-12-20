import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../data/dev_toolkit_controller.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Tab 2 của Developer Toolkit: API Request/Response Inspector & Developer Logs.
class DevInspectorTab extends StatefulWidget {
  const DevInspectorTab({super.key});

  @override
  State<DevInspectorTab> createState() => _DevInspectorTabState();
}

class _DevInspectorTabState extends State<DevInspectorTab> {
  final DevToolkitController _dev = DevToolkitController.instance;
  int _subTab = 0; // 0: API Inspector, 1: Dev Logs

  @override
  void initState() {
    super.initState();
    _dev.addListener(_onChanged);
  }

  @override
  void dispose() {
    _dev.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  String _fmtTime(DateTime dt) {
    final l = dt.toLocal();
    return '${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}:${l.second.toString().padLeft(2, '0')}';
  }

  String _prettyJson(dynamic data) {
    if (data == null) return 'null';
    if (data is String) return data;
    try {
      return const JsonEncoder.withIndent('  ').convert(data);
    } catch (_) {
      return data.toString();
    }
  }

  void _showApiDetail(DevApiLogEntry entry) {
    final fullText = '=== REQUEST ===\n'
        '${entry.method} ${entry.path}\n'
        'Status: ${entry.statusCode ?? 'ERR'} (${entry.durationMs}ms)\n'
        'Headers:\n${_prettyJson(entry.requestHeaders)}\n'
        'Body:\n${_prettyJson(entry.requestBody)}\n\n'
        '=== RESPONSE ===\n'
        '${entry.errorMessage != null ? 'Error: ${entry.errorMessage}\n' : ''}'
        '${_prettyJson(entry.responseBody)}';

    showAppModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.75,
        maxChildSize: 0.92,
        builder: (_, scrollCtrl) => Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${entry.method} ${entry.path}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(LucideIcons.copy, size: 18),
                    tooltip: 'Copy JSON',
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: fullText));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Đã sao chép Request/Response'), behavior: SnackBarBehavior.floating),
                      );
                    },
                  ),
                  IconButton(icon: const Icon(LucideIcons.x, size: 20), onPressed: () => Navigator.pop(ctx)),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: SingleChildScrollView(
                controller: scrollCtrl,
                padding: const EdgeInsets.all(14),
                child: SelectableText(
                  fullText,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 11.5, color: WebPalette.neutral900),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final apiLogs = _dev.apiLogs;
    final devLogs = _dev.devLogs;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
          child: Row(
            children: [
              ChoiceChip(
                label: Text('API (${apiLogs.length})', style: const TextStyle(fontSize: 12)),
                selected: _subTab == 0,
                onSelected: (_) => setState(() => _subTab = 0),
              ),
              const SizedBox(width: 8),
              ChoiceChip(
                label: Text('Logs (${devLogs.length})', style: const TextStyle(fontSize: 12)),
                selected: _subTab == 1,
                onSelected: (_) => setState(() => _subTab = 1),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: _subTab == 0 ? _dev.clearApiLogs : _dev.clearDevLogs,
                icon: const Icon(LucideIcons.trash2, size: 16),
                label: const Text('Xóa', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: _subTab == 0
              ? (apiLogs.isEmpty
                  ? const Center(child: Text('Chưa ghi nhận API nào', style: TextStyle(color: WebPalette.neutral400)))
                  : ListView.separated(
                      itemCount: apiLogs.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (_, i) {
                        final e = apiLogs[i];
                        final badgeColor = e.isError ? WebPalette.danger500 : WebPalette.success600X059669;
                        return ListTile(
                          dense: true,
                          onTap: () => _showApiDetail(e),
                          leading: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                            decoration: BoxDecoration(
                              color: badgeColor.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '${e.statusCode ?? 'ERR'}',
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: badgeColor),
                            ),
                          ),
                          title: Text(
                            '${e.method} ${e.path}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(
                            '${_fmtTime(e.timestamp)} • ${e.durationMs}ms',
                            style: const TextStyle(fontSize: 11, color: WebPalette.neutral500),
                          ),
                          trailing: const Icon(LucideIcons.chevronRight, size: 18, color: WebPalette.neutral400),
                        );
                      },
                    ))
              : (devLogs.isEmpty
                  ? const Center(child: Text('Chưa có Developer log', style: TextStyle(color: WebPalette.neutral400)))
                  : ListView.separated(
                      itemCount: devLogs.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (_, i) {
                        final l = devLogs[i];
                        final color = l.level == 'ERROR'
                            ? WebPalette.danger500
                            : (l.level == 'WARN' ? WebPalette.warning600Xd97706 : WebPalette.info500);
                        return ListTile(
                          dense: true,
                          title: Text(l.message, style: const TextStyle(fontSize: 12.5)),
                          subtitle: Text(
                            '${_fmtTime(l.timestamp)} • ${l.level}',
                            style: TextStyle(fontSize: 11, color: color, fontWeight: FontWeight.w600),
                          ),
                        );
                      },
                    )),
        ),
      ],
    );
  }
}
