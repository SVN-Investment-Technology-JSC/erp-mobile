import 'package:flutter/material.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../data/models/procedure_models.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

const _metaStyle = TextStyle(fontSize: 11, color: WebPalette.neutral500);
const _valueStyle = TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: WebPalette.neutral800);
const _linkStyle = TextStyle(
  fontSize: 11,
  fontWeight: FontWeight.bold,
  color: WebPalette.info500,
  decoration: TextDecoration.underline,
  decorationColor: WebPalette.info500,
);

String _statusLabel(String status) {
  switch (status) {
    case 'running':
      return 'procedure.status.running'.tr();
    case 'completed':
      return 'procedure.status.completed'.tr();
    case 'rejected':
      return 'procedure.status.rejected'.tr();
    case 'cancelled':
      return 'procedure.status.cancelled'.tr();
    case 'reversed':
      return 'procedure.status.reversed'.tr();
    default:
      return status;
  }
}

/// Mã hồ sơ liên kết: bấm mở được khi người xem có quyền xem hồ sơ đó (như web), không thì chỉ hiện mã.
class ProcedureLinkedCode extends StatelessWidget {
  final ProcedureLinkedRef refValue;
  final Set<String>? visibleIds;
  final ValueChanged<String> onOpen;

  const ProcedureLinkedCode({super.key, required this.refValue, required this.onOpen, this.visibleIds});

  @override
  Widget build(BuildContext context) {
    if (!refValue.canOpen(visibleIds)) {
      return Tooltip(
        message: 'procedure.linked.no_access'.tr(),
        child: Text(refValue.code, style: _valueStyle),
      );
    }
    return InkWell(
      key: ValueKey('linked-${refValue.instanceId}'),
      onTap: () => onOpen(refValue.instanceId),
      child: Text(refValue.code, style: _linkStyle),
    );
  }
}

/// Dòng "Nguồn: Nối tiếp từ HS-xxx (bước …)" của hồ sơ mở bởi "Quy trình nối tiếp".
class ProcedureLinkedFromMeta extends StatelessWidget {
  final ProcedureLinkedRef parent;
  final Set<String>? visibleIds;
  final ValueChanged<String> onOpen;

  const ProcedureLinkedFromMeta({super.key, required this.parent, required this.onOpen, this.visibleIds});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text('procedure.detail.meta_source'.tr(), style: _metaStyle),
        Text('procedure.linked.from'.tr(), style: _valueStyle),
        ProcedureLinkedCode(refValue: parent, visibleIds: visibleIds, onOpen: onOpen),
        if (parent.stepName != null)
          Text('procedure.linked.from_step'.tr(args: {'step': parent.stepName}), style: _valueStyle),
      ],
    );
  }
}

/// Dòng "Hồ sơ nối tiếp: HS-yyy (Đang xử lý), …" của hồ sơ cha.
class ProcedureLinkedChildrenMeta extends StatelessWidget {
  final List<ProcedureLinkedRef> children;
  final Set<String>? visibleIds;
  final ValueChanged<String> onOpen;

  const ProcedureLinkedChildrenMeta({super.key, required this.children, required this.onOpen, this.visibleIds});

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) return const SizedBox.shrink();
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text('procedure.linked.children'.tr(), style: _metaStyle),
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) const Text(', ', style: _valueStyle),
          ProcedureLinkedCode(refValue: children[i], visibleIds: visibleIds, onOpen: onOpen),
          if (children[i].status != null) Text(' (${_statusLabel(children[i].status!)})', style: _valueStyle),
        ],
      ],
    );
  }
}
