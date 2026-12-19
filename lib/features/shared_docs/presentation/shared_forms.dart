import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../../core/i18n/app_i18n.dart';
import '../data/shared_repository.dart';
import '../domain/shared_models.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Các trường thông tin hồ sơ dùng chung cho thư mục và tài liệu (web `RecordFields`).
class RecordDraft {
  String docKind;
  final TextEditingController docNumber;
  final TextEditingController partner;
  String issuedOn;
  String effectiveTo;

  RecordDraft({String? docKind, String? docNumber, String? partner, String? issuedOn, String? effectiveTo})
      : docKind = docKind ?? '',
        docNumber = TextEditingController(text: docNumber ?? ''),
        partner = TextEditingController(text: partner ?? ''),
        issuedOn = issuedOn ?? '',
        effectiveTo = effectiveTo ?? '';

  void dispose() {
    docNumber.dispose();
    partner.dispose();
  }

  /// Khoá để ghi: giá trị trống gửi chuỗi rỗng để máy chủ xoá (như web `recordPayload`).
  Map<String, dynamic> payload() => {
        'docKind': docKind,
        'docNumber': docNumber.text.trim(),
        'partner': partner.text.trim(),
        'issuedOn': issuedOn,
        'effectiveTo': effectiveTo,
      };
}

Future<String?> _pickDate(BuildContext context, String current) async {
  final initial = DateTime.tryParse(current) ?? DateTime.now();
  final d = await showDatePicker(context: context, initialDate: initial, firstDate: DateTime(2000), lastDate: DateTime(2100));
  if (d == null) return null;
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.year}-${two(d.month)}-${two(d.day)}';
}

class RecordFieldsView extends StatefulWidget {
  final RecordDraft draft;
  final bool document;
  const RecordFieldsView({super.key, required this.draft, this.document = false});

  @override
  State<RecordFieldsView> createState() => _RecordFieldsViewState();
}

class _RecordFieldsViewState extends State<RecordFieldsView> {
  Widget _date(String label, String value, ValueChanged<String> onChanged) => Expanded(
        child: InkWell(
          onTap: () async {
            final picked = await _pickDate(context, value);
            if (picked != null) setState(() => onChanged(picked));
          },
          child: InputDecorator(
            decoration: InputDecoration(
              labelText: label,
              border: const OutlineInputBorder(),
              isDense: true,
              suffixIcon: value.isEmpty ? const Icon(LucideIcons.calendar, size: 18) : IconButton(icon: const Icon(LucideIcons.x, size: 18), onPressed: () => setState(() => onChanged(''))),
            ),
            child: Text(value.isEmpty ? '—' : formatSharedDate(value)),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final d = widget.draft;
    return Column(children: [
      DropdownButtonFormField<String>(
        initialValue: d.docKind.isEmpty ? null : d.docKind,
        decoration: InputDecoration(labelText: 'shared.field.kind'.tr(), border: const OutlineInputBorder(), isDense: true),
        items: [for (final e in sharedDocumentKinds.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
        onChanged: (v) => setState(() => d.docKind = v ?? ''),
      ),
      const SizedBox(height: 10),
      TextField(controller: d.docNumber, decoration: InputDecoration(labelText: 'shared.field.number'.tr(), border: const OutlineInputBorder(), isDense: true)),
      const SizedBox(height: 10),
      TextField(controller: d.partner, decoration: InputDecoration(labelText: 'shared.field.partner'.tr(), border: const OutlineInputBorder(), isDense: true)),
      const SizedBox(height: 10),
      Row(children: [
        _date('shared.field.issued'.tr(), d.issuedOn, (v) => d.issuedOn = v),
        const SizedBox(width: 10),
        _date('shared.field.effective_to'.tr(), d.effectiveTo, (v) => d.effectiveTo = v),
      ]),
    ]);
  }
}

Widget _sheetFrame(BuildContext context, String title, List<Widget> children, {String? subtitle}) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          if (subtitle != null) Padding(padding: const EdgeInsets.only(top: 2), child: Text(subtitle, style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral500))),
          const SizedBox(height: 14),
          ...children,
        ]),
      ),
    );

Future<T?> _showSheet<T>(BuildContext context, WidgetBuilder builder) => showAppModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: builder,
    );

Widget _actions(BuildContext context, {required bool busy, required bool enabled, required String okLabel, required VoidCallback onOk}) => Row(children: [
      Expanded(child: OutlinedButton(onPressed: busy ? null : () => Navigator.pop(context), child: Text('common.cancel'.tr()))),
      const SizedBox(width: 10),
      Expanded(
        child: FilledButton(
          onPressed: busy || !enabled ? null : onOk,
          child: busy ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : Text(okLabel),
        ),
      ),
    ]);

// ---------------------------------------------------------------- Thư mục

/// Tạo hoặc sửa thư mục (web `FolderDialog`). Trả `true` khi đã lưu.
class SharedFolderSheet extends StatefulWidget {
  final SharedFolder? folder;
  final String? parentId;
  const SharedFolderSheet({super.key, this.folder, this.parentId});

  static Future<bool?> show(BuildContext context, {SharedFolder? folder, String? parentId}) =>
      _showSheet<bool>(context, (_) => SharedFolderSheet(folder: folder, parentId: parentId));

  @override
  State<SharedFolderSheet> createState() => _SharedFolderSheetState();
}

class _SharedFolderSheetState extends State<SharedFolderSheet> {
  late final TextEditingController _name = TextEditingController(text: widget.folder?.name ?? '');
  late final TextEditingController _note = TextEditingController(text: widget.folder?.note ?? '');
  late final RecordDraft _record = RecordDraft(
    docKind: widget.folder?.docKind,
    docNumber: widget.folder?.docNumber,
    partner: widget.folder?.partner,
    issuedOn: widget.folder?.issuedOn,
    effectiveTo: widget.folder?.effectiveTo,
  );
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _note.dispose();
    _record.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final repo = SharedRepository.instance;
      if (widget.folder != null) {
        await repo.updateFolder(widget.folder!.id, {'name': _name.text.trim(), 'note': _note.text.trim(), ..._record.payload()});
      } else {
        final p = _record.payload()..removeWhere((k, v) => v == '');
        await repo.createFolder(name: _name.text.trim(), parentId: widget.parentId, note: _note.text.trim()).then((created) async {
          if (p.isNotEmpty) await repo.updateFolder(created.id, p);
        });
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) => _sheetFrame(
        context,
        widget.folder != null ? 'shared.folder.edit'.tr() : 'shared.folder.create'.tr(),
        [
          TextField(controller: _name, maxLength: 180, decoration: InputDecoration(labelText: 'shared.field.name'.tr(), border: const OutlineInputBorder(), isDense: true), onChanged: (_) => setState(() {})),
          const SizedBox(height: 4),
          TextField(controller: _note, minLines: 2, maxLines: 4, decoration: InputDecoration(labelText: 'shared.field.note'.tr(), border: const OutlineInputBorder(), isDense: true)),
          const SizedBox(height: 10),
          RecordFieldsView(draft: _record),
          if (_error != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(_error!, style: const TextStyle(color: WebPalette.danger600Xb91c1c))),
          const SizedBox(height: 16),
          _actions(context, busy: _busy, enabled: _name.text.trim().isNotEmpty, okLabel: 'common.save'.tr(), onOk: _save),
        ],
      );
}

// ---------------------------------------------------------------- Tài liệu: tải lên

/// Tải tài liệu mới vào một thư mục (web `UploadDialog`, một tệp). Trả `true` khi đã tải xong.
class SharedUploadSheet extends StatefulWidget {
  final String folderId;
  final String folderLabel;
  const SharedUploadSheet({super.key, required this.folderId, required this.folderLabel});

  static Future<bool?> show(BuildContext context, {required String folderId, required String folderLabel}) =>
      _showSheet<bool>(context, (_) => SharedUploadSheet(folderId: folderId, folderLabel: folderLabel));

  @override
  State<SharedUploadSheet> createState() => _SharedUploadSheetState();
}

class _SharedUploadSheetState extends State<SharedUploadSheet> {
  final _name = TextEditingController();
  final _description = TextEditingController();
  final _tags = TextEditingController();
  final _record = RecordDraft();
  String _confidentiality = 'internal';
  PlatformFile? _file;
  int _size = 0;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _tags.dispose();
    _record.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final picked = await FilePicker.pickFiles();
    final f = picked.firstOrNull;
    if (f == null) return;
    final size = await f.length() ?? 0;
    if (!mounted) return;
    if (size > sharedDocumentMaxBytes) {
      setState(() => _error = 'shared.upload.too_large'.tr());
      return;
    }
    setState(() {
      _file = f;
      _size = size;
      _error = null;
      if (_name.text.trim().isEmpty) _name.text = nameFromFile(f.name);
    });
  }

  Future<void> _upload() async {
    final f = _file;
    if (f == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final Uint8List bytes = await f.readAsBytes();
      final rec = _record.payload()..removeWhere((k, v) => v == '');
      await SharedRepository.instance.uploadDocument(
        meta: {
          'folderId': widget.folderId,
          'name': _name.text.trim(),
          if (_description.text.trim().isNotEmpty) 'description': _description.text.trim(),
          'confidentiality': _confidentiality,
          'tags': parseTags(_tags.text),
          ...rec,
        },
        fileName: f.name,
        bytes: bytes,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) => _sheetFrame(
        context,
        'shared.upload.title'.tr(),
        subtitle: widget.folderLabel,
        [
          OutlinedButton.icon(
            onPressed: _busy ? null : _pick,
            icon: const Icon(LucideIcons.paperclip, size: 18),
            label: Text(_file == null ? 'shared.upload.pick'.tr() : '${_file!.name} · ${formatBytes(_size)}', overflow: TextOverflow.ellipsis),
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(46), alignment: Alignment.centerLeft),
          ),
          const SizedBox(height: 10),
          TextField(controller: _name, maxLength: 180, decoration: InputDecoration(labelText: 'shared.field.doc_name'.tr(), border: const OutlineInputBorder(), isDense: true), onChanged: (_) => setState(() {})),
          const SizedBox(height: 4),
          TextField(controller: _description, minLines: 2, maxLines: 4, decoration: InputDecoration(labelText: 'shared.field.description'.tr(), border: const OutlineInputBorder(), isDense: true)),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            initialValue: _confidentiality,
            decoration: InputDecoration(labelText: 'shared.field.confidentiality'.tr(), border: const OutlineInputBorder(), isDense: true),
            items: [for (final e in sharedConfidentialityLabels.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
            onChanged: (v) => setState(() => _confidentiality = v ?? 'internal'),
          ),
          const SizedBox(height: 10),
          TextField(controller: _tags, decoration: InputDecoration(labelText: 'shared.field.tags'.tr(), helperText: 'shared.field.tags_hint'.tr(), border: const OutlineInputBorder(), isDense: true)),
          const SizedBox(height: 10),
          RecordFieldsView(draft: _record, document: true),
          if (_error != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(_error!, style: const TextStyle(color: WebPalette.danger600Xb91c1c))),
          const SizedBox(height: 16),
          _actions(context, busy: _busy, enabled: _file != null && _name.text.trim().isNotEmpty, okLabel: 'shared.upload.action'.tr(), onOk: _upload),
        ],
      );
}

// ---------------------------------------------------------------- Phiên bản mới

class SharedVersionSheet extends StatefulWidget {
  final String documentId;
  final String documentName;
  const SharedVersionSheet({super.key, required this.documentId, required this.documentName});

  static Future<bool?> show(BuildContext context, {required String documentId, required String documentName}) =>
      _showSheet<bool>(context, (_) => SharedVersionSheet(documentId: documentId, documentName: documentName));

  @override
  State<SharedVersionSheet> createState() => _SharedVersionSheetState();
}

class _SharedVersionSheetState extends State<SharedVersionSheet> {
  final _note = TextEditingController();
  PlatformFile? _file;
  int _size = 0;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final picked = await FilePicker.pickFiles();
    final f = picked.firstOrNull;
    if (f == null) return;
    final size = await f.length() ?? 0;
    if (!mounted) return;
    if (size > sharedDocumentMaxBytes) {
      setState(() => _error = 'shared.upload.too_large'.tr());
      return;
    }
    setState(() {
      _file = f;
      _size = size;
      _error = null;
    });
  }

  Future<void> _upload() async {
    final f = _file;
    if (f == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final bytes = await f.readAsBytes();
      await SharedRepository.instance.uploadVersion(widget.documentId, fileName: f.name, bytes: bytes, changeNote: _note.text.trim());
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) => _sheetFrame(
        context,
        'shared.version.title'.tr(),
        subtitle: widget.documentName,
        [
          OutlinedButton.icon(
            onPressed: _busy ? null : _pick,
            icon: const Icon(LucideIcons.paperclip, size: 18),
            label: Text(_file == null ? 'shared.upload.pick'.tr() : '${_file!.name} · ${formatBytes(_size)}', overflow: TextOverflow.ellipsis),
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(46), alignment: Alignment.centerLeft),
          ),
          const SizedBox(height: 10),
          TextField(controller: _note, minLines: 2, maxLines: 4, decoration: InputDecoration(labelText: 'shared.version.note'.tr(), border: const OutlineInputBorder(), isDense: true), onChanged: (_) => setState(() {})),
          if (_error != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(_error!, style: const TextStyle(color: WebPalette.danger600Xb91c1c))),
          const SizedBox(height: 16),
          _actions(context, busy: _busy, enabled: _file != null, okLabel: 'shared.upload.action'.tr(), onOk: _upload),
        ],
      );
}

// ---------------------------------------------------------------- Sửa thông tin tài liệu

class SharedDocumentEditSheet extends StatefulWidget {
  final SharedDocument document;
  const SharedDocumentEditSheet({super.key, required this.document});

  static Future<bool?> show(BuildContext context, SharedDocument document) => _showSheet<bool>(context, (_) => SharedDocumentEditSheet(document: document));

  @override
  State<SharedDocumentEditSheet> createState() => _SharedDocumentEditSheetState();
}

class _SharedDocumentEditSheetState extends State<SharedDocumentEditSheet> {
  late final _name = TextEditingController(text: widget.document.name);
  late final _description = TextEditingController(text: widget.document.description ?? '');
  late final _tags = TextEditingController(text: widget.document.tags.join(', '));
  late final _record = RecordDraft(
    docKind: widget.document.docKind,
    docNumber: widget.document.docNumber,
    partner: widget.document.partner,
    issuedOn: widget.document.issuedOn,
    effectiveTo: widget.document.effectiveTo,
  );
  late String _confidentiality = widget.document.confidentiality;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _tags.dispose();
    _record.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await SharedRepository.instance.updateDocument(widget.document.id, {
        'name': _name.text.trim(),
        'description': _description.text.trim(),
        'confidentiality': _confidentiality,
        'tags': parseTags(_tags.text),
        ..._record.payload(),
      });
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) => _sheetFrame(
        context,
        'shared.doc.edit'.tr(),
        [
          TextField(controller: _name, maxLength: 180, decoration: InputDecoration(labelText: 'shared.field.doc_name'.tr(), border: const OutlineInputBorder(), isDense: true), onChanged: (_) => setState(() {})),
          const SizedBox(height: 4),
          TextField(controller: _description, minLines: 2, maxLines: 4, decoration: InputDecoration(labelText: 'shared.field.description'.tr(), border: const OutlineInputBorder(), isDense: true)),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            initialValue: _confidentiality,
            decoration: InputDecoration(labelText: 'shared.field.confidentiality'.tr(), border: const OutlineInputBorder(), isDense: true),
            items: [for (final e in sharedConfidentialityLabels.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
            onChanged: (v) => setState(() => _confidentiality = v ?? 'internal'),
          ),
          const SizedBox(height: 10),
          TextField(controller: _tags, decoration: InputDecoration(labelText: 'shared.field.tags'.tr(), helperText: 'shared.field.tags_hint'.tr(), border: const OutlineInputBorder(), isDense: true)),
          const SizedBox(height: 10),
          RecordFieldsView(draft: _record, document: true),
          if (_error != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(_error!, style: const TextStyle(color: WebPalette.danger600Xb91c1c))),
          const SizedBox(height: 16),
          _actions(context, busy: _busy, enabled: _name.text.trim().isNotEmpty, okLabel: 'common.save'.tr(), onOk: _save),
        ],
      );
}
