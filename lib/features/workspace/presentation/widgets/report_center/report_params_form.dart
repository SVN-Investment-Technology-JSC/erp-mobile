import 'package:flutter/material.dart';

import '../../../../../core/i18n/app_i18n.dart';
import '../../../data/models/workspace_models.dart';
import '../../../domain/models/report_center_models.dart';
import '../searchable_dropdown_field.dart';
import 'report_tone_colors.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Một lựa chọn trong ô chọn (giá trị gửi server + nhãn + mô tả phụ).
class ReportOption {
  final String value;
  final String label;
  final String? sub;

  const ReportOption(this.value, this.label, [this.sub]);
}

/// Danh mục cho các ô tham số (dự án, phòng ban, người, khách hàng, phân loại) lấy từ API đã có của app.
class ReportParamLookups {
  final List<ReportOption> projects;
  final List<ReportOption> units;
  final List<ReportOption> people;
  final List<ReportOption> customers;
  final List<ReportOption> groups;

  const ReportParamLookups({
    this.projects = const [],
    this.units = const [],
    this.people = const [],
    this.customers = const [],
    this.groups = const [],
  });

  static List<ReportOption> projectOptions(List<ProjectItem> projects) =>
      [for (final p in projects) ReportOption(p.id, p.code.isEmpty ? p.name : '${p.code} · ${p.name}')];

  static final List<ReportOption> projectStatuses = [
    for (final e in reportProjectStatusLabels.entries) ReportOption(e.key, e.value),
  ];

  static final List<ReportOption> taskStatuses = [
    for (final e in reportTaskStatusLabels.entries) ReportOption(e.key, e.value),
  ];
}

/// Form tham số của một báo cáo: chỉ vẽ các ô báo cáo khai báo (`params`). Mọi thay đổi gọi [onChanged] với form mới.
class ReportParamsForm extends StatelessWidget {
  final ReportCenterCatalogItem item;
  final ReportCenterForm form;
  final ReportParamLookups lookups;
  final ValueChanged<ReportCenterForm> onChanged;

  /// Chọn khoảng ngày tuỳ chọn; mặc định mở `showDateRangePicker`.
  final Future<({String from, String to})?> Function(BuildContext context, ReportCenterForm form)? pickRange;

  const ReportParamsForm({
    super.key,
    required this.item,
    required this.form,
    required this.lookups,
    required this.onChanged,
    this.pickRange,
  });

  static Future<({String from, String to})?> defaultPickRange(BuildContext context, ReportCenterForm form) async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2015),
      lastDate: DateTime(now.year + 5),
      initialDateRange: DateTimeRange(
        start: DateTime.tryParse(form.customFrom) ?? now,
        end: DateTime.tryParse(form.customTo) ?? now,
      ),
      helpText: 'workspace.report_center.period.title'.tr(),
      cancelText: 'workspace.report_center.cancel'.tr(),
      confirmText: 'workspace.report_center.apply'.tr(),
    );
    if (picked == null) return null;
    return (from: dayKey(picked.start), to: dayKey(picked.end));
  }

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[
      if (item.uses(ReportParam.period)) _period(context),
      if (item.uses(ReportParam.granularity)) _granularity(),
      if (item.uses(ReportParam.project)) _singleProject(),
      if (item.uses(ReportParam.projects))
        _MultiPick(
          label: 'workspace.report_center.param.projects'.tr(),
          options: lookups.projects,
          value: form.projectIds,
          onChanged: (v) => onChanged(form.copyWith(projectIds: v)),
        ),
      if (item.uses(ReportParam.unit))
        _MultiPick(
          label: 'workspace.report_center.param.units'.tr(),
          options: lookups.units,
          value: form.unitIds,
          onChanged: (v) => onChanged(form.copyWith(unitIds: v)),
        ),
      if (item.uses(ReportParam.person)) _person(),
      if (item.uses(ReportParam.projectStatus))
        _MultiPick(
          label: 'workspace.report_center.param.project_status'.tr(),
          options: ReportParamLookups.projectStatuses,
          value: form.statuses,
          onChanged: (v) => onChanged(form.copyWith(statuses: v)),
        ),
      if (item.uses(ReportParam.taskStatus))
        _MultiPick(
          label: 'workspace.report_center.param.task_status'.tr(),
          options: ReportParamLookups.taskStatuses,
          value: form.taskStatuses,
          onChanged: (v) => onChanged(form.copyWith(taskStatuses: v)),
        ),
      if (item.uses(ReportParam.projectType))
        _MultiPick(
          label: 'workspace.report_center.param.group'.tr(),
          options: lookups.groups,
          value: form.groups,
          onChanged: (v) => onChanged(form.copyWith(groups: v)),
        ),
      if (item.uses(ReportParam.customer))
        _MultiPick(
          label: 'workspace.report_center.param.customers'.tr(),
          options: lookups.customers,
          value: form.customerIds,
          onChanged: (v) => onChanged(form.copyWith(customerIds: v)),
        ),
    ];
    if (children.isEmpty) {
      return Text('workspace.report_center.no_params'.tr(),
          style: const TextStyle(fontSize: 12.5, color: ReportToneColors.muted));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < children.length; i++) ...[if (i > 0) const SizedBox(height: 12), children[i]],
      ],
    );
  }

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 5),
        child: Text(text, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: ReportToneColors.ink)),
      );

  Widget _chip(String label, bool selected, VoidCallback onTap) => Padding(
        padding: const EdgeInsets.only(right: 6),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
            decoration: BoxDecoration(
              color: selected ? ReportToneColors.blue : Colors.white,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: selected ? ReportToneColors.blue : WebPalette.neutral300),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                color: selected ? Colors.white : WebPalette.neutral700,
              ),
            ),
          ),
        ),
      );

  Widget _period(BuildContext context) {
    final range = form.range();
    final text = form.preset == ReportPeriodChoice.all
        ? 'workspace.report_center.period.unlimited'.tr()
        : (range == null ? '' : '${ReportFormat.day(range.from)} - ${ReportFormat.day(range.to)}');
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _label('workspace.report_center.period.title'.tr()),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          for (final choice in periodChoicesFor(item.key))
            _chip(periodChoiceLabel(choice), form.preset == choice, () async {
              if (choice == ReportPeriodChoice.custom) {
                final seed = form.range();
                final base = seed == null || form.preset == ReportPeriodChoice.custom
                    ? form
                    : form.copyWith(customFrom: seed.from, customTo: seed.to);
                final picked = await (pickRange ?? defaultPickRange)(context, base);
                if (picked == null) return;
                onChanged(form.copyWith(preset: choice, customFrom: picked.from, customTo: picked.to));
              } else {
                onChanged(form.copyWith(preset: choice));
              }
            }),
        ]),
      ),
      if (text.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Row(children: [
            const Icon(LucideIcons.calendarDays, size: 14, color: ReportToneColors.muted),
            const SizedBox(width: 4),
            Text(text, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: ReportToneColors.muted)),
          ]),
        ),
    ]);
  }

  Widget _granularity() {
    final options = {
      'month': 'workspace.report_center.granularity.month'.tr(),
      'quarter': 'workspace.report_center.granularity.quarter'.tr(),
      'year': 'workspace.report_center.granularity.year'.tr(),
    };
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _label('workspace.report_center.param.granularity'.tr()),
      Row(children: [
        for (final e in options.entries)
          _chip(e.value, form.granularity == e.key, () => onChanged(form.copyWith(granularity: e.key))),
      ]),
    ]);
  }

  Widget _singleProject() {
    final required = item.required.contains(ReportParam.project);
    ReportOption? current;
    for (final o in lookups.projects) {
      if (o.value == form.projectId) current = o;
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _label(required
          ? 'workspace.report_center.param.project_required'.tr()
          : 'workspace.report_center.param.project'.tr()),
      SearchableDropdownField<ReportOption>(
        value: current,
        items: lookups.projects,
        itemLabel: (o) => o.label,
        hintText: 'workspace.report_center.param.project_hint'.tr(),
        onChanged: (o) => onChanged(form.copyWith(projectId: o.value)),
        onClear: () => onChanged(form.copyWith(projectId: '')),
        showClear: !required || form.projectId.isNotEmpty,
      ),
    ]);
  }

  Widget _person() {
    ReportOption? current;
    for (final o in lookups.people) {
      if (o.value == form.userId) current = o;
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _label('workspace.report_center.param.person'.tr()),
      SearchableDropdownField<ReportOption>(
        value: current,
        items: lookups.people,
        itemLabel: (o) => o.label,
        itemSubtitle: (o) => o.sub,
        hintText: 'workspace.report_center.param.person_hint'.tr(),
        onChanged: (o) => onChanged(form.copyWith(userId: o.value)),
        onClear: () => onChanged(form.copyWith(userId: '')),
      ),
    ]);
  }
}

/// Chọn nhiều giá trị: mục đã chọn là chip có nút bỏ, ô chọn phía trên thêm từng mục (gõ để lọc).
class _MultiPick extends StatelessWidget {
  final String label;
  final List<ReportOption> options;
  final List<String> value;
  final ValueChanged<List<String>> onChanged;

  const _MultiPick({required this.label, required this.options, required this.value, required this.onChanged});

  String _labelOf(String id) {
    for (final o in options) {
      if (o.value == id) return o.label;
    }
    return id == reportCenterNoGroup ? 'workspace.report_center.param.no_group'.tr() : id;
  }

  @override
  Widget build(BuildContext context) {
    final chosen = value.toSet();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.only(bottom: 5),
        child: Text(label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: ReportToneColors.ink)),
      ),
      SearchableDropdownField<ReportOption>(
        value: null,
        items: [for (final o in options) if (!chosen.contains(o.value)) o],
        itemLabel: (o) => o.label,
        itemSubtitle: (o) => o.sub,
        hintText: 'workspace.report_center.param.add_hint'.tr(),
        showClear: false,
        onChanged: (o) => onChanged([...value, o.value]),
      ),
      if (value.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Wrap(spacing: 6, runSpacing: 4, children: [
            for (final id in value)
              InputChip(
                label: Text(_labelOf(id), style: const TextStyle(fontSize: 12)),
                visualDensity: VisualDensity.compact,
                onDeleted: () => onChanged(value.where((e) => e != id).toList()),
              ),
          ]),
        ),
    ]);
  }
}
