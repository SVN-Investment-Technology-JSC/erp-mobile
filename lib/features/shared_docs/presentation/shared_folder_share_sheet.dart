import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'package:flutter/material.dart';
import '../../../core/i18n/app_i18n.dart';
import '../data/shared_repository.dart';
import '../domain/shared_models.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

/// Ai được vào một thư mục và bằng quyền gì (xem chỉ đọc; chỉnh chia sẻ làm trên web). Web `ShareDialog`.
class SharedFolderShareSheet extends StatefulWidget {
  final SharedFolder folder;
  const SharedFolderShareSheet({super.key, required this.folder});

  static Future<void> show(BuildContext context, {required SharedFolder folder}) => showAppModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.white,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
        builder: (_) => SharedFolderShareSheet(folder: folder),
      );

  @override
  State<SharedFolderShareSheet> createState() => _SharedFolderShareSheetState();
}

class _SharedFolderShareSheetState extends State<SharedFolderShareSheet> {
  Map<String, dynamic>? _data;
  String? _error;

  static const _types = {'everyone': 'Mọi người', 'unit': 'Phòng ban', 'position': 'Chức danh', 'user': 'Nhân sự'};

  @override
  void initState() {
    super.initState();
    SharedRepository.instance.folderSharing(widget.folder.id).then((d) {
      if (mounted) setState(() => _data = d);
    }).catchError((Object e) {
      if (mounted) setState(() => _error = e.toString());
    });
  }

  Widget _line(Map s, {String? from}) {
    final label = s['label']?.toString() ?? '—';
    final type = _types[s['principalType']] ?? '';
    final role = sharedRoleLabel(s['role']?.toString());
    final extra = [
      if (s['expired'] == true) 'shared.share.expired'.tr(),
      if (s['missing'] == true) 'shared.share.missing'.tr(),
      if (s['expiresOn'] != null) 'shared.share.until'.tr(args: {'date': formatSharedDate(s['expiresOn'].toString())}),
      if (from != null) 'shared.share.from'.tr(args: {'name': from}),
    ].join(' · ');
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      title: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text([type, if (extra.isNotEmpty) extra].where((e) => e.isNotEmpty).join(' · '), style: const TextStyle(fontSize: 12)),
      trailing: Text(role, style: const TextStyle(fontWeight: FontWeight.w800, color: WebPalette.info600X1d4ed8)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    final shares = d == null ? const [] : (d['shares'] as List? ?? const []);
    final inherited = d == null ? const [] : (d['inherited'] as List? ?? const []);
    final owner = d == null ? null : (d['owner'] is Map ? d['owner'] as Map : null);
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.75,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('shared.share.title'.tr(), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          Text(widget.folder.name, style: const TextStyle(fontSize: 13, color: WebPalette.neutral500)),
          const SizedBox(height: 8),
          Expanded(
            child: _error != null
                ? Text(_error!, style: const TextStyle(color: WebPalette.danger600Xb91c1c))
                : d == null
                    ? const Center(child: CircularProgressIndicator())
                    : ListView(children: [
                        if (owner != null) _line({'label': owner['name'] ?? '—', 'principalType': 'user', 'role': 'manager'}, from: 'shared.share.owner'.tr()),
                        for (final s in shares) if (s is Map) _line(s),
                        for (final s in inherited) if (s is Map) _line(s, from: s['fromFolderName']?.toString()),
                        if (shares.isEmpty && inherited.isEmpty && owner == null) Text('shared.share.none'.tr(), style: const TextStyle(color: WebPalette.neutral500)),
                        const SizedBox(height: 10),
                        Text('shared.share.web_hint'.tr(), style: const TextStyle(fontSize: 12, color: WebPalette.neutral500)),
                      ]),
          ),
        ]),
      ),
    );
  }
}
