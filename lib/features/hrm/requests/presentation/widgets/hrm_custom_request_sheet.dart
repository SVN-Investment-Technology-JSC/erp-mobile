import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../../attendance/data/services/hrm_attendance_service.dart';
import '../../../data/services/hrm_service.dart';
import 'hrm_request_formatters.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Mục 3.9: Form tạo đơn tuỳ chỉnh (`engine = GENERIC`), đồng bộ 1:1 với Web `Làm việc từ xa`:
/// 1. Lý do * (searchable picker)
/// 2. Từ ngày giờ * / Đến ngày giờ * (tách ô Ngày & Giờ, vòng xoay Cupertino trên iOS) + xem trước số ngày
/// 3. Các trường động (`fields`, vd Địa điểm làm việc *)
/// 4. Mô tả (nhập thêm chi tiết nếu cần)
/// 5. Tệp đính kèm (upload qua `uploadHrmAttachment` -> `attachmentFileId`)
/// 6. Lý do khởi tạo đơn yêu cầu *
/// 7. Footer: Huỷ | Gửi duyệt đơn
class HrmCustomRequestSheet extends StatefulWidget {
  final HrmService hrmService;
  final Map<String, dynamic> requestType;
  final VoidCallback onSuccess;

  const HrmCustomRequestSheet({
    super.key,
    required this.hrmService,
    required this.requestType,
    required this.onSuccess,
  });

  @override
  State<HrmCustomRequestSheet> createState() => _HrmCustomRequestSheetState();
}

class _HrmCustomRequestSheetState extends State<HrmCustomRequestSheet> {
  final _descCtrl = TextEditingController();
  final _reasonDetailCtrl = TextEditingController();
  final Map<String, TextEditingController> _fieldCtrls = {};

  late DateTime _fromAt;
  late DateTime _toAt;
  String? _selectedReasonId;
  String? _selectedReasonName;
  bool _selectedReasonRequiresDesc = false;
  List<Map<String, dynamic>> _reasons = const [];
  double? _previewDays;
  bool _loadingPreview = false;

  String? _attachedFileName;
  String? _attachedFilePath;
  bool _uploadingFile = false;

  bool _submitting = false;
  String? _errorText;

  bool get _isRemote =>
      widget.requestType['isRemote'] == true ||
      widget.requestType['is_remote'] == true ||
      (widget.requestType['code']?.toString().toUpperCase() == 'REMOTE');

  String get _timeMode =>
      (widget.requestType['timeMode'] ?? widget.requestType['time_mode'] ?? 'RANGE_DATETIME').toString().toUpperCase();

  List<Map<String, dynamic>> get _fields {
    final raw = widget.requestType['fields'];
    if (raw is List) {
      return raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    }
    return const [];
  }

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _fromAt = DateTime(now.year, now.month, now.day, 8, 0);
    _toAt = DateTime(now.year, now.month, now.day, 17, 0);
    for (final f in _fields) {
      final key = (f['key'] ?? f['name'] ?? '').toString();
      if (key.isNotEmpty) _fieldCtrls[key] = TextEditingController();
    }
    _loadReasons();
    if (_isRemote) _refreshTimePreview();
  }

  @override
  void dispose() {
    _descCtrl.dispose();
    _reasonDetailCtrl.dispose();
    for (final c in _fieldCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadReasons() async {
    final code = (widget.requestType['code'] ?? '').toString();
    if (code.isEmpty) return;
    final list = await widget.hrmService.getRequestReasons(code);
    if (!mounted) return;
    setState(() => _reasons = list);
  }

  Future<void> _refreshTimePreview() async {
    if (!_isRemote) return;
    setState(() => _loadingPreview = true);
    final days = await widget.hrmService.getRemoteTimePreview(fromAt: _fromAt, toAt: _toAt);
    if (!mounted) return;
    setState(() {
      _previewDays = days;
      _loadingPreview = false;
    });
  }

  Future<void> _openReasonPicker() async {
    if (_reasons.isEmpty) return;
    final searchCtrl = TextEditingController();
    await showAppModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final q = searchCtrl.text.trim().toLowerCase();
          final filtered = q.isEmpty
              ? _reasons
              : _reasons.where((r) {
                  final name = (r['name'] ?? r['label'] ?? '').toString().toLowerCase();
                  final desc = (r['description'] ?? '').toString().toLowerCase();
                  final code = (r['code'] ?? '').toString().toLowerCase();
                  return name.contains(q) || desc.contains(q) || code.contains(q);
                }).toList();
          return Container(
            height: MediaQuery.of(ctx).size.height * 0.55,
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
            ),
            child: Column(
              children: [
                const SizedBox(height: 10),
                Container(width: 40, height: 4, decoration: BoxDecoration(color: WebPalette.neutral300, borderRadius: BorderRadius.circular(2))),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 12, 6),
                  child: Row(
                    children: [
                      const Expanded(child: Text('Chọn lý do', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700))),
                      IconButton(icon: const Icon(LucideIcons.x, size: 20), onPressed: () => Navigator.pop(ctx)),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  child: TextField(
                    controller: searchCtrl,
                    onChanged: (_) => setModalState(() {}),
                    decoration: InputDecoration(
                      hintText: 'Tìm lý do...',
                      prefixIcon: const Icon(LucideIcons.search, size: 18),
                      suffixIcon: searchCtrl.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(LucideIcons.x, size: 16),
                              onPressed: () {
                                searchCtrl.clear();
                                setModalState(() {});
                              },
                            )
                          : null,
                      isDense: true,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ),
                Expanded(
                  child: Scrollbar(
                    child: ListView.separated(
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) => const Divider(height: 1, color: WebPalette.neutral100),
                      itemBuilder: (_, i) {
                        final r = filtered[i];
                        final id = r['id']?.toString() ?? '';
                        final label = (r['name'] ?? r['label'] ?? '').toString();
                        final desc = (r['description'] ?? '').toString().trim();
                        final reqDesc = r['requiresDescription'] == true ||
                            r['requires_description'] == true ||
                            label.trim().toLowerCase() == 'khác';
                        final active = id == _selectedReasonId;
                        return ListTile(
                          tileColor: active ? WebPalette.neutral100 : null,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                          title: Text(
                            label,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                              color: WebPalette.neutral900,
                            ),
                          ),
                          subtitle: desc.isNotEmpty
                              ? Padding(
                                  padding: const EdgeInsets.only(top: 2),
                                  child: Text(
                                    desc,
                                    style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral500),
                                  ),
                                )
                              : null,
                          trailing: active ? const Icon(LucideIcons.check, color: WebPalette.info500, size: 18) : null,
                          onTap: () {
                            setState(() {
                              _selectedReasonId = id;
                              _selectedReasonName = label;
                              _selectedReasonRequiresDesc = reqDesc;
                            });
                            Navigator.pop(ctx);
                          },
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
    searchCtrl.dispose();
  }

  Future<void> _pickDate(bool isFrom) async {
    final cur = isFrom ? _fromAt : _toAt;
    if (Platform.isIOS) {
      DateTime temp = cur;
      final confirmed = await showCupertinoModalPopup<DateTime>(
        context: context,
        builder: (ctx) => Container(
          height: 300,
          decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
          child: SafeArea(
            top: false,
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: WebPalette.neutral200))),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Huỷ')),
                      Text(isFrom ? 'Chọn ngày bắt đầu' : 'Chọn ngày kết thúc', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, temp),
                        child: const Text('Xong', style: TextStyle(fontWeight: FontWeight.w700, color: WebPalette.info900X021e73)),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: CupertinoDatePicker(
                    mode: CupertinoDatePickerMode.date,
                    initialDateTime: cur,
                    minimumDate: DateTime(2020),
                    maximumDate: DateTime(2035),
                    onDateTimeChanged: (d) => temp = DateTime(d.year, d.month, d.day, cur.hour, cur.minute),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      if (confirmed == null || !mounted) return;
      setState(() {
        if (isFrom) {
          _fromAt = confirmed;
          if (_toAt.isBefore(_fromAt)) _toAt = DateTime(confirmed.year, confirmed.month, confirmed.day, 17, 0);
        } else {
          _toAt = confirmed;
        }
      });
      if (_isRemote) _refreshTimePreview();
      return;
    }

    final date = await showDatePicker(context: context, initialDate: cur, firstDate: DateTime(2020), lastDate: DateTime(2035));
    if (date == null || !mounted) return;
    setState(() {
      final dt = DateTime(date.year, date.month, date.day, cur.hour, cur.minute);
      if (isFrom) {
        _fromAt = dt;
        if (_toAt.isBefore(_fromAt)) _toAt = DateTime(date.year, date.month, date.day, 17, 0);
      } else {
        _toAt = dt;
      }
    });
    if (_isRemote) _refreshTimePreview();
  }

  Future<void> _pickTime(bool isFrom) async {
    final cur = isFrom ? _fromAt : _toAt;
    if (Platform.isIOS) {
      DateTime temp = cur;
      final confirmed = await showCupertinoModalPopup<DateTime>(
        context: context,
        builder: (ctx) => Container(
          height: 300,
          decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
          child: SafeArea(
            top: false,
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: WebPalette.neutral200))),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Huỷ')),
                      Text(isFrom ? 'Chọn giờ bắt đầu' : 'Chọn giờ kết thúc', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, temp),
                        child: const Text('Xong', style: TextStyle(fontWeight: FontWeight.w700, color: WebPalette.info900X021e73)),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: CupertinoDatePicker(
                    mode: CupertinoDatePickerMode.time,
                    use24hFormat: true,
                    initialDateTime: cur,
                    onDateTimeChanged: (d) => temp = DateTime(cur.year, cur.month, cur.day, d.hour, d.minute),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      if (confirmed == null || !mounted) return;
      setState(() {
        if (isFrom) {
          _fromAt = confirmed;
        } else {
          _toAt = confirmed;
        }
      });
      if (_isRemote) _refreshTimePreview();
      return;
    }

    final time = await showTimePicker(context: context, initialTime: TimeOfDay(hour: cur.hour, minute: cur.minute));
    if (time == null || !mounted) return;
    setState(() {
      final dt = DateTime(cur.year, cur.month, cur.day, time.hour, time.minute);
      if (isFrom) {
        _fromAt = dt;
      } else {
        _toAt = dt;
      }
    });
    if (_isRemote) _refreshTimePreview();
  }

  static const _allowedAttachmentExts = {'pdf', 'png', 'jpg', 'jpeg', 'webp'};

  Future<void> _pickAttachment() async {
    final f = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['pdf', 'png', 'jpg', 'jpeg', 'webp'],
    );
    if (f == null || !mounted) return;
    if (f.path == null || f.path!.isEmpty) return;
    final dotIdx = f.name.lastIndexOf('.');
    final ext = dotIdx >= 0 ? f.name.substring(dotIdx + 1).toLowerCase() : '';
    if (!_allowedAttachmentExts.contains(ext)) {
      setState(() => _errorText = 'Chứng từ phải là PDF, PNG, JPEG hoặc WEBP, tối đa 10 MB.');
      return;
    }
    final size = await File(f.path!).length();
    if (!mounted) return;
    if (size > HrmAttendanceService.maxAttachmentBytes) {
      setState(() => _errorText = 'Tệp vượt quá dung lượng tối đa 10 MB.');
      return;
    }
    setState(() {
      _errorText = null;
      _attachedFileName = f.name;
      _attachedFilePath = f.path;
    });
  }

  Future<void> _submit() async {
    if (_reasons.isNotEmpty && (_selectedReasonId == null || _selectedReasonId!.isEmpty)) {
      setState(() => _errorText = 'Vui lòng chọn lý do.');
      return;
    }
    if (_timeMode != 'NONE' && _toAt.isBefore(_fromAt)) {
      setState(() => _errorText = 'Thời gian kết thúc phải sau thời gian bắt đầu.');
      return;
    }
    final fieldValues = <String, dynamic>{};
    for (final f in _fields) {
      final key = (f['key'] ?? f['name'] ?? '').toString();
      final label = (f['label'] ?? key).toString();
      final required = f['required'] == true;
      final val = _fieldCtrls[key]?.text.trim() ?? '';
      if (required && val.isEmpty) {
        setState(() => _errorText = 'Vui lòng nhập "$label".');
        return;
      }
      if (val.isNotEmpty) fieldValues[key] = val;
    }
    if (_selectedReasonRequiresDesc && _descCtrl.text.trim().isEmpty) {
      setState(() => _errorText = 'Lý do "Khác" yêu cầu nhập mô tả chi tiết.');
      return;
    }
    final reasonDetail = _reasonDetailCtrl.text.trim();
    if (reasonDetail.isEmpty) {
      setState(() => _errorText = 'Vui lòng nhập "Lý do khởi tạo đơn yêu cầu".');
      return;
    }

    setState(() {
      _submitting = true;
      _errorText = null;
    });

    try {
      String? attachmentFileId;
      if (_attachedFilePath != null && _attachedFileName != null) {
        setState(() => _uploadingFile = true);
        try {
          final bytes = await File(_attachedFilePath!).readAsBytes();
          attachmentFileId = await HrmAttendanceService().uploadHrmAttachmentBytes(
            bytes: bytes,
            fileName: _attachedFileName!,
          );
        } finally {
          if (mounted) setState(() => _uploadingFile = false);
        }
      }

      String formatLocalIso(DateTime dt) {
        final offset = dt.timeZoneOffset;
        final sign = offset.isNegative ? '-' : '+';
        final hh = offset.inHours.abs().toString().padLeft(2, '0');
        final mm = (offset.inMinutes.abs() % 60).toString().padLeft(2, '0');
        return '${DateFormat("yyyy-MM-dd'T'HH:mm:ss").format(dt)}$sign$hh:$mm';
      }

      final payload = <String, dynamic>{
        'typeId': widget.requestType['id']?.toString(),
        if (_timeMode != 'NONE') 'fromAt': formatLocalIso(_fromAt),
        if (_timeMode != 'NONE' && _timeMode != 'SINGLE_DATE') 'toAt': formatLocalIso(_toAt),
        if (_selectedReasonId != null && _selectedReasonId!.isNotEmpty) 'reasonId': _selectedReasonId,
        'reason': reasonDetail,
        if (_descCtrl.text.trim().isNotEmpty) 'description': _descCtrl.text.trim(),
        if (attachmentFileId != null && attachmentFileId.isNotEmpty) 'attachmentFileId': attachmentFileId,
        if (fieldValues.isNotEmpty) 'fields': fieldValues,
      };

      await widget.hrmService.createCustomRequest(payload);
      if (!mounted) return;
      widget.onSuccess();
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Đã gửi đơn "${widget.requestType['name'] ?? 'Đơn tuỳ chỉnh'}" thành công'),
          backgroundColor: WebPalette.success600X059669,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _uploadingFile = false;
        _errorText = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final name = (widget.requestType['name'] ?? 'Đơn tuỳ chỉnh').toString();
    final dFmt = DateFormat('dd/MM/yyyy');
    final tFmt = DateFormat('HH:mm');
    final hasTime = _timeMode == 'RANGE_DATETIME';

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.92),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(width: 40, height: 4, decoration: BoxDecoration(color: WebPalette.neutral300, borderRadius: BorderRadius.circular(2))),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 12, 8),
              child: Row(
                children: [
                  Icon(_isRemote ? LucideIcons.filePlus : LucideIcons.fileText, size: 20, color: WebPalette.neutral900),
                  const SizedBox(width: 8),
                  Expanded(child: Text(name, style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800, color: WebPalette.neutral900))),
                  IconButton(icon: const Icon(LucideIcons.x, size: 20), onPressed: () => Navigator.pop(context)),
                ],
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_errorText != null)
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: WebPalette.danger50Xfef2f2,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: WebPalette.danger200Xfca5a5),
                        ),
                        child: Text(_errorText!, style: const TextStyle(fontSize: 12.5, color: WebPalette.danger700X991b1b, fontWeight: FontWeight.w600)),
                      ),

                    // 1. Lý do * (searchable dropdown giống Web)
                    if (_reasons.isNotEmpty) ...[
                      _fieldLabel('Lý do', required: true),
                      const SizedBox(height: 6),
                      InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: _submitting ? null : _openReasonPicker,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: WebPalette.neutral300),
                          ),
                          child: Row(
                            children: [
                              const Icon(LucideIcons.search, size: 17, color: WebPalette.neutral400),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _selectedReasonName ?? 'Chọn lý do...',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    color: _selectedReasonName != null ? WebPalette.neutral900 : WebPalette.neutral400,
                                    fontWeight: _selectedReasonName != null ? FontWeight.w500 : FontWeight.normal,
                                  ),
                                ),
                              ),
                              const Icon(LucideIcons.chevronDown, size: 20, color: WebPalette.neutral500),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],

                    // 2. Từ ngày giờ * & Đến ngày giờ * (tách ô Ngày & Giờ)
                    if (_timeMode != 'NONE') ...[
                      _fieldLabel('Từ ngày giờ', required: true),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: _dateOrTimeBox(
                              icon: LucideIcons.calendar,
                              text: dFmt.format(_fromAt),
                              onTap: _submitting ? null : () => _pickDate(true),
                            ),
                          ),
                          if (hasTime) ...[
                            const SizedBox(width: 8),
                            Expanded(
                              flex: 2,
                              child: _dateOrTimeBox(
                                icon: LucideIcons.clock,
                                text: tFmt.format(_fromAt),
                                onTap: _submitting ? null : () => _pickTime(true),
                              ),
                            ),
                          ],
                        ],
                      ),
                      if (_timeMode != 'SINGLE_DATE') ...[
                        const SizedBox(height: 12),
                        _fieldLabel('Đến ngày giờ', required: true),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Expanded(
                              flex: 3,
                              child: _dateOrTimeBox(
                                icon: LucideIcons.calendar,
                                text: dFmt.format(_toAt),
                                onTap: _submitting ? null : () => _pickDate(false),
                              ),
                            ),
                            if (hasTime) ...[
                              const SizedBox(width: 8),
                              Expanded(
                                flex: 2,
                                child: _dateOrTimeBox(
                                  icon: LucideIcons.clock,
                                  text: tFmt.format(_toAt),
                                  onTap: _submitting ? null : () => _pickTime(false),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                      if (_isRemote) ...[
                        const SizedBox(height: 8),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(color: WebPalette.info100Xe0f2fe, borderRadius: BorderRadius.circular(8)),
                          child: Text(
                            _loadingPreview
                                ? 'Đang tính số ngày làm việc từ xa...'
                                : 'Số ngày làm việc từ xa: ${_previewDays != null ? '${formatViDecimal(_previewDays!)} ngày' : '—'}',
                            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: WebPalette.info800X0369a1),
                          ),
                        ),
                      ],
                      const SizedBox(height: 14),
                    ],

                    // 3. Các trường động (vd Địa điểm làm việc *)
                    ..._fields.map((f) {
                      final key = (f['key'] ?? f['name'] ?? '').toString();
                      final label = (f['label'] ?? key).toString();
                      final required = f['required'] == true;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _fieldLabel(label, required: required),
                            const SizedBox(height: 6),
                            TextField(
                              controller: _fieldCtrls[key],
                              decoration: InputDecoration(
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                              ),
                            ),
                          ],
                        ),
                      );
                    }),

                    // 4. Mô tả (nhập thêm chi tiết nếu cần)
                    _fieldLabel('Mô tả (nhập thêm chi tiết nếu cần)', required: _selectedReasonRequiresDesc),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _descCtrl,
                      maxLines: 3,
                      decoration: InputDecoration(
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        contentPadding: const EdgeInsets.all(12),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // 5. Tệp đính kèm
                    _fieldLabel('Tệp đính kèm'),
                    const SizedBox(height: 6),
                    InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: _submitting ? null : _pickAttachment,
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: WebPalette.neutral300),
                        ),
                        child: Row(
                          children: [
                            const Icon(LucideIcons.paperclip, size: 17, color: WebPalette.neutral500),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _uploadingFile
                                    ? 'Đang tải tệp lên...'
                                    : (_attachedFileName ?? 'Chọn tệp (Không có tệp nào được chọn)'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: _attachedFileName != null ? FontWeight.w600 : FontWeight.normal,
                                  color: _attachedFileName != null ? WebPalette.neutral900 : WebPalette.neutral500,
                                ),
                              ),
                            ),
                            if (_attachedFileName != null)
                              InkWell(
                                onTap: () => setState(() {
                                  _attachedFileName = null;
                                  _attachedFilePath = null;
                                }),
                                child: const Icon(LucideIcons.x, size: 16, color: WebPalette.neutral500),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Hỗ trợ PDF, PNG, JPEG, WEBP — tối đa 10 MB',
                      style: TextStyle(fontSize: 11.5, color: WebPalette.neutral500),
                    ),
                    const SizedBox(height: 14),

                    // 6. Lý do khởi tạo đơn yêu cầu *
                    _fieldLabel('Lý do khởi tạo đơn yêu cầu', required: true),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _reasonDetailCtrl,
                      maxLines: 3,
                      decoration: InputDecoration(
                        hintText: 'Nhập chi tiết lý do và thông tin giải trình liên quan...',
                        hintStyle: const TextStyle(fontSize: 12.5, color: WebPalette.neutral400),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        contentPadding: const EdgeInsets.all(12),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _submitting ? null : () => Navigator.pop(context),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      child: const Text('Huỷ', style: TextStyle(fontWeight: FontWeight.w700)),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton.icon(
                      onPressed: _submitting ? null : _submit,
                      icon: _submitting
                          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: WebPalette.neutral900))
                          : const Icon(LucideIcons.send, size: 16),
                      label: const Text('Gửi duyệt đơn', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: WebPalette.primary600Xeab308,
                        foregroundColor: WebPalette.neutral900,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _fieldLabel(String label, {bool required = false}) {
    return RichText(
      text: TextSpan(
        text: label,
        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: WebPalette.neutral700),
        children: required
            ? const [TextSpan(text: ' *', style: TextStyle(color: WebPalette.danger500))]
            : const [],
      ),
    );
  }

  Widget _dateOrTimeBox({required IconData icon, required String text, VoidCallback? onTap}) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: WebPalette.neutral300),
        ),
        child: Row(
          children: [
            Expanded(child: Text(text, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: WebPalette.neutral900))),
            Icon(icon, size: 16, color: WebPalette.neutral500),
          ],
        ),
      ),
    );
  }
}
