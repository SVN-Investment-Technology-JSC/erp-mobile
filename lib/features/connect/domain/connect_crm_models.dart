import '../data/api/connect_http.dart';

/// ERP Connect ↔ CRM trên mobile (phần M4 của đợt "Connect theo mẫu khách hàng" 23/12), cùng hợp đồng với web W4
/// (`contracts-connect/connect-crm.ts`, `connect-erp-card.ts`, `contracts-integration/crm-connect-portal.ts`):
/// thẻ nghiệp vụ ERP trong chat (mẫu màn 4, 7), tab "Đơn hàng" của khách (màn 25–27), "Hồ sơ ERP" và bảng điều khiển đa đơn của nhân viên
/// (màn 7, 28), thông báo chương trình khuyến mãi. Mọi DTO đọc chịu được trường thiếu (máy chủ cũ/mới), không ném.

int _int(Object? v, [int fallback = 0]) => v is num ? v.toInt() : (int.tryParse('${v ?? ''}') ?? fallback);
int? _intOrNull(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
double _num(Object? v) => v is num ? v.toDouble() : (double.tryParse('${v ?? ''}') ?? 0);
double? _numOrNull(Object? v) => v is num ? v.toDouble() : double.tryParse('${v ?? ''}');
List<String> _strings(Object? v) => [for (final x in asList(v)) if (x != null) x.toString()];

// ------------------------------------------------------------------------------------------------ Định dạng (giống web)

/// 45.600.000đ (web `formatVnd`).
String formatVnd(num amount) {
  final rounded = amount.isFinite ? amount.round() : 0;
  final neg = rounded < 0;
  final digits = rounded.abs().toString();
  final buf = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buf.write('.');
    buf.write(digits[i]);
  }
  return '${neg ? '-' : ''}$bufđ';
}

String _oneDecimal(double v) {
  final r = (v * 10).round() / 10;
  final s = r == r.roundToDouble() ? r.toInt().toString() : r.toString();
  return s.replaceAll('.', ',');
}

/// 180tr, 45,6tr (web `formatVndShort`).
String formatVndShort(num amount) {
  final value = amount.isFinite ? amount.toDouble() : 0.0;
  if (value.abs() >= 1000000) return '${_oneDecimal(value / 1000000)}tr';
  if (value == 0) return '0';
  return formatVnd(value);
}

/// "412 triệu", "1,2 tỷ" (đầu bảng màn 28, web `formatMillions`).
String formatMillions(num amount) {
  if (amount.abs() >= 1000000000) return '${_oneDecimal(amount / 1000000000)} tỷ';
  return '${(amount / 1000000).round()} triệu';
}

/// dd/mm từ yyyy-mm-dd hoặc ISO (giờ Việt Nam), web `formatDayMonth`.
String formatDayMonth(String? value) {
  if (value == null || value.isEmpty) return '';
  if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)) return '${value.substring(8, 10)}/${value.substring(5, 7)}';
  final t = DateTime.tryParse(value);
  if (t == null) return '';
  final vn = t.toUtc().add(const Duration(hours: 7));
  return '${vn.day.toString().padLeft(2, '0')}/${vn.month.toString().padLeft(2, '0')}';
}

/// dd/mm/yyyy từ yyyy-mm-dd (web `formatDate`).
String formatDate(String? value) {
  if (value == null || value.isEmpty) return '';
  if (RegExp(r'^\d{4}-\d{2}-\d{2}').hasMatch(value)) return '${value.substring(8, 10)}/${value.substring(5, 7)}/${value.substring(0, 4)}';
  return value;
}

/// yyyy-mm-dd của một ngày (ô chọn ngày → máy chủ).
String isoDay(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

// ------------------------------------------------------------------------------------------------ Quyền cổng của khách

/// Quyền cổng (`ConnectPortalPermission`): luôn có `chat`; `documents.approve` kéo theo `orders.view`.
const List<String> connectPortalPermissions = ['chat', 'orders.view', 'documents.approve'];

const Map<String, String> connectPortalPermissionLabels = {
  'chat': 'Chỉ xem & chat',
  'orders.view': 'Xem đơn hàng / hóa đơn',
  'documents.approve': 'Phê duyệt chứng từ',
};

/// Quyền mặc định khi gắn khách với CRM lần đầu (`CONNECT_LINKED_DEFAULT_PERMISSIONS`).
const List<String> connectLinkedDefaultPermissions = ['chat', 'orders.view'];

/// Chuẩn hoá như web `normalizePortalPermissions`: bỏ lạ, bỏ trùng, luôn có `chat`, `documents.approve` ⇒ `orders.view`, đúng thứ tự.
List<String> normalizePortalPermissions(Iterable<String> input) {
  final set = <String>{'chat', ...input.where(connectPortalPermissions.contains)};
  if (set.contains('documents.approve')) set.add('orders.view');
  return [for (final p in connectPortalPermissions) if (set.contains(p)) p];
}

/// Bỏ chọn một quyền: bỏ "Xem đơn hàng" thì bỏ luôn "Phê duyệt chứng từ" (web `PortalPermissionChecks`).
List<String> togglePortalPermission(List<String> current, String permission, bool on) {
  if (permission == 'chat') return normalizePortalPermissions(current);
  final next = on ? [...current, permission] : current.where((p) => p != permission && !(permission == 'orders.view' && p == 'documents.approve')).toList();
  return normalizePortalPermissions(next);
}

// ------------------------------------------------------------------------------------------------ Thẻ ERP trong chat

/// Nguồn thẻ (`CONNECT_ERP_CARD_SOURCES`).
const List<String> connectErpCardSources = [
  'crm.order',
  'crm.payment_term',
  'crm.contract',
  'crm.warranty',
  'crm.receivable_statement',
  'crm.promotion',
  'maintenance.incident',
  'workspace.task',
  'workspace.project',
];

/// Nhãn loại thẻ ở dòng xem trước: "[Đơn hàng] DH2600042" (`CONNECT_ERP_CARD_SOURCE_LABELS`).
const Map<String, String> connectErpCardSourceLabels = {
  'crm.order': 'Đơn hàng',
  'crm.payment_term': 'Hoá đơn',
  'crm.contract': 'Hợp đồng',
  'crm.warranty': 'Bảo hành',
  'crm.receivable_statement': 'Công nợ',
  'crm.promotion': 'Khuyến mãi',
  'maintenance.incident': 'Sự cố',
  'workspace.task': 'Công việc',
  'workspace.project': 'Dự án',
};

/// Biểu tượng gợi ý khi gõ # (web `ICONS` của `erp-ref-picker`).
const Map<String, String> connectErpRefIcons = {
  'crm.order': '📦',
  'crm.payment_term': '🧾',
  'crm.contract': '📄',
  'crm.warranty': '🎧',
  'crm.receivable_statement': '📊',
  'crm.promotion': '🎁',
  'maintenance.incident': '🛠',
};

class ConnectErpCardStage {
  const ConnectErpCardStage({required this.label, required this.state});
  final String label;

  /// `done` | `current` | `todo`.
  final String state;

  factory ConnectErpCardStage.fromJson(Object? raw) {
    final j = asMap(raw);
    return ConnectErpCardStage(label: str(j['label']) ?? '', state: str(j['state']) ?? 'todo');
  }

  Map<String, dynamic> toJson() => {'label': label, 'state': state};
}

class ConnectErpCardAction {
  const ConnectErpCardAction({required this.id, required this.label, this.style = 'primary', this.audience = 'both', this.requiresPermission, this.needsNote = false});
  final String id;
  final String label;

  /// `primary` | `secondary` | `danger`.
  final String style;

  /// `customer` | `staff` | `both`.
  final String audience;
  final String? requiresPermission;
  final bool needsNote;

  factory ConnectErpCardAction.fromJson(Object? raw) {
    final j = asMap(raw);
    return ConnectErpCardAction(
      id: str(j['id']) ?? '',
      label: str(j['label']) ?? '',
      style: str(j['style']) ?? 'primary',
      audience: str(j['audience']) ?? 'both',
      requiresPermission: str(j['requiresPermission']),
      needsNote: j['needsNote'] == true,
    );
  }

  Map<String, dynamic> toJson() => {'id': id, 'label': label, 'style': style, 'audience': audience, 'requiresPermission': requiresPermission, 'needsNote': needsNote};
}

class ConnectErpCardResolved {
  const ConnectErpCardResolved({required this.actionId, required this.label, required this.byName, required this.at, this.note});
  final String actionId;
  final String label;
  final String byName;
  final String at;
  final String? note;

  factory ConnectErpCardResolved.fromJson(Object? raw) {
    final j = asMap(raw);
    return ConnectErpCardResolved(actionId: str(j['actionId']) ?? '', label: str(j['label']) ?? '', byName: str(j['byName']) ?? '', at: str(j['at']) ?? '', note: str(j['note']));
  }

  Map<String, dynamic> toJson() => {'actionId': actionId, 'label': label, 'byName': byName, 'at': at, 'note': note};
}

/// THẺ NGHIỆP VỤ ERP (`ConnectErpCardData`): tin `kind = 'erp_card'` với `erpCard`. Máy chủ dựng từ dữ liệu danh sách trắng; app chỉ vẽ.
class ConnectErpCardData {
  const ConnectErpCardData({
    required this.source,
    required this.recordId,
    required this.code,
    required this.title,
    required this.icon,
    this.lines = const [],
    this.statusLabel,
    this.statusTone,
    this.progressPercent,
    this.stages = const [],
    this.actions = const [],
    this.customerPath,
    this.staffPath,
    this.resolved,
    this.accent = 'default',
    this.imageUrl,
    this.updatedAt = '',
  });

  final String source;
  final String recordId;
  final String code;
  final String title;
  final String icon;
  final List<String> lines;
  final String? statusLabel;

  /// `neutral` | `info` | `success` | `warning` | `danger`.
  final String? statusTone;
  final int? progressPercent;
  final List<ConnectErpCardStage> stages;
  final List<ConnectErpCardAction> actions;
  final String? customerPath;
  final String? staffPath;
  final ConnectErpCardResolved? resolved;

  /// `default` | `warning` | `success` | `pink`.
  final String accent;
  final String? imageUrl;
  final String updatedAt;

  static ConnectErpCardData? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final j = asMap(raw);
    final source = str(j['source']);
    if (source == null) return null;
    final status = j['status'] is Map ? asMap(j['status']) : null;
    final links = asMap(j['links']);
    final progress = j['progressPercent'];
    return ConnectErpCardData(
      source: source,
      recordId: str(j['recordId']) ?? '',
      code: str(j['code']) ?? '',
      title: str(j['title']) ?? '',
      icon: str(j['icon']) ?? 'paperclip',
      lines: _strings(j['lines']),
      statusLabel: status == null ? null : str(status['label']),
      statusTone: status == null ? null : str(status['tone']),
      progressPercent: progress is num ? progress.round() : null,
      stages: [for (final s in asList(j['stages'])) ConnectErpCardStage.fromJson(s)],
      actions: [for (final a in asList(j['actions'])) ConnectErpCardAction.fromJson(a)],
      customerPath: str(links['customerPath']),
      staffPath: str(links['staffPath']),
      resolved: j['resolved'] is Map ? ConnectErpCardResolved.fromJson(j['resolved']) : null,
      accent: str(j['accent']) ?? 'default',
      imageUrl: str(j['imageUrl']),
      updatedAt: str(j['updatedAt']) ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
    'source': source,
    'recordId': recordId,
    'code': code,
    'title': title,
    'icon': icon,
    'lines': lines,
    'status': statusLabel == null ? null : {'label': statusLabel, 'tone': statusTone ?? 'neutral'},
    'progressPercent': progressPercent,
    'stages': [for (final s in stages) s.toJson()],
    'actions': [for (final a in actions) a.toJson()],
    'links': {'customerPath': customerPath, 'staffPath': staffPath},
    'resolved': resolved?.toJson(),
    'accent': accent,
    'imageUrl': imageUrl,
    'updatedAt': updatedAt,
  };
}

/// Tin có phải thẻ ERP không (web `isErpCardMessage`): `kind == 'erp_card'` hoặc có `erpCard`, và `erpCard` đọc được.
bool isErpCardMessageJson(Map<String, dynamic> message) => (message['kind'] == 'erp_card' || message['erpCard'] != null) && ConnectErpCardData.tryParse(message['erpCard']) != null;

/// "[Đơn hàng] DH2600042 · Linh kiện thay thế" (web `erpCardPreviewText`).
String erpCardPreviewText({required String source, required String code, required String title}) {
  final label = connectErpCardSourceLabels[source] ?? 'ERP';
  final t = title.isNotEmpty && title != code ? ' · $title' : '';
  final s = '[$label] $code$t';
  return s.length > 200 ? s.substring(0, 200) : s;
}

/// Gợi ý khi gõ `#` (`ConnectErpRefSuggestion`).
class ConnectErpRef {
  const ConnectErpRef({required this.source, required this.recordId, required this.code, required this.title, this.statusLabel});
  final String source;
  final String recordId;
  final String code;
  final String title;
  final String? statusLabel;

  factory ConnectErpRef.fromJson(Object? raw) {
    final j = asMap(raw);
    return ConnectErpRef(source: str(j['source']) ?? '', recordId: str(j['recordId']) ?? '', code: str(j['code']) ?? '', title: str(j['title']) ?? '', statusLabel: str(j['statusLabel']));
  }
}

/// Thẻ 🎁 xem trước khi soạn (web `buildPromotionPreview`, cùng cách với máy chủ `buildPromotionCard`).
ConnectErpCardData buildPromotionPreview({required String title, required String content, String? imageUrl, String? validFrom, String? validTo, ConnectCrmPromotion? crmPromotion}) {
  final validity = (validFrom ?? '').isNotEmpty || (validTo ?? '').isNotEmpty
      ? 'Áp dụng: ${(validFrom ?? '').isNotEmpty ? formatDate(validFrom) : '…'} → ${(validTo ?? '').isNotEmpty ? formatDate(validTo) : '…'}'
      : null;
  final body = content.replaceAll(RegExp(r'\s+'), ' ');
  return ConnectErpCardData(
    source: 'crm.promotion',
    recordId: 'preview',
    code: crmPromotion?.code ?? 'Khuyến mãi',
    title: title,
    icon: 'gift',
    lines: [body.length > 280 ? body.substring(0, 280) : body, ?validity, if (crmPromotion != null) 'Chương trình: ${crmPromotion.name}'],
    accent: 'pink',
    imageUrl: imageUrl != null && RegExp(r'^https://', caseSensitive: false).hasMatch(imageUrl) ? imageUrl : null,
    updatedAt: DateTime.now().toUtc().toIso8601String(),
  );
}

// ------------------------------------------------------------------------------------------------ Đơn hàng (khách)

/// Giai đoạn đơn (`CRM_PORTAL_ORDER_STAGES`) và nhãn ngắn cho bảng nhân viên (`CRM_PORTAL_STAGE_SHORT_LABELS`).
const List<String> crmPortalOrderStages = ['draft', 'credit', 'awaiting_contract', 'awaiting_deposit', 'in_progress', 'delivering', 'delivered', 'done', 'cancelled'];

const Map<String, String> crmPortalStageShortLabels = {
  'draft': 'Nháp',
  'credit': 'Chờ duyệt',
  'awaiting_contract': 'Chờ ký HĐ',
  'awaiting_deposit': 'Chờ đặt cọc',
  'in_progress': 'Đang thực hiện',
  'delivering': 'Đang giao',
  'delivered': 'Đã giao đủ',
  'done': 'Hoàn tất',
  'cancelled': 'Đã huỷ',
};

class CrmContractRef {
  const CrmContractRef({required this.id, required this.code, this.status = '', this.statusLabel = '', this.signed = false, this.signedDate});
  final String id;
  final String code;
  final String status;
  final String statusLabel;
  final bool signed;
  final String? signedDate;

  static CrmContractRef? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final j = asMap(raw);
    return CrmContractRef(id: str(j['id']) ?? '', code: str(j['code']) ?? '', status: str(j['status']) ?? '', statusLabel: str(j['statusLabel']) ?? '', signed: j['signed'] == true, signedDate: str(j['signedDate']));
  }
}

class CrmDelayNotice {
  const CrmDelayNotice({required this.lateDays, this.revisedDate, this.reason});
  final int lateDays;
  final String? revisedDate;
  final String? reason;

  static CrmDelayNotice? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final j = asMap(raw);
    return CrmDelayNotice(lateDays: _int(j['lateDays']), revisedDate: str(j['revisedDate']), reason: str(j['reason']));
  }
}

/// Chat của một đơn phía khách / phía nhân viên (`ConnectOrderChat`).
class ConnectOrderChat {
  const ConnectOrderChat({this.conversationId, this.unread = 0});
  final String? conversationId;
  final int unread;

  factory ConnectOrderChat.fromJson(Object? raw) {
    final j = asMap(raw);
    return ConnectOrderChat(conversationId: str(j['conversationId']), unread: _int(j['unread']));
  }
}

/// Một đơn (`ConnectOrderSummary` = `CrmPortalOrderSummary` + `chat`; ở bảng nhân viên thêm `ownerUserId`).
class ConnectOrderSummary {
  const ConnectOrderSummary({
    required this.id,
    required this.code,
    required this.title,
    this.status = '',
    this.statusLabel = '',
    this.stage = 'in_progress',
    this.stageLabel = '',
    this.tone = 'info',
    this.progressPercent = 0,
    this.late = false,
    this.lateDays = 0,
    this.orderDate = '',
    this.expectedDeliveryDate,
    this.nextDeliveryDate,
    this.deliveredAt,
    this.totalAmount = 0,
    this.outstanding,
    this.paidPercent = 0,
    this.contract,
    this.ownerName,
    this.ownerUserId,
    this.delay,
    this.customerActions = const [],
    this.summaryLine = '',
    this.closed = false,
    this.projectId,
    this.chat = const ConnectOrderChat(),
  });

  final String id;
  final String code;
  final String title;
  final String status;
  final String statusLabel;
  final String stage;
  final String stageLabel;
  final String tone;
  final int progressPercent;
  final bool late;
  final int lateDays;
  final String orderDate;
  final String? expectedDeliveryDate;
  final String? nextDeliveryDate;
  final String? deliveredAt;
  final double totalAmount;
  final double? outstanding;
  final int paidPercent;
  final CrmContractRef? contract;
  final String? ownerName;
  final String? ownerUserId;
  final CrmDelayNotice? delay;
  final List<String> customerActions;
  final String summaryLine;
  final bool closed;
  final String? projectId;
  final ConnectOrderChat chat;

  factory ConnectOrderSummary.fromJson(Object? raw) {
    final j = asMap(raw);
    return ConnectOrderSummary(
      id: str(j['id']) ?? '',
      code: str(j['code']) ?? '',
      title: str(j['title']) ?? '',
      status: str(j['status']) ?? '',
      statusLabel: str(j['statusLabel']) ?? '',
      stage: str(j['stage']) ?? 'in_progress',
      stageLabel: str(j['stageLabel']) ?? '',
      tone: str(j['tone']) ?? 'info',
      progressPercent: _int(j['progressPercent']),
      late: j['late'] == true,
      lateDays: _int(j['lateDays']),
      orderDate: str(j['orderDate']) ?? '',
      expectedDeliveryDate: str(j['expectedDeliveryDate']),
      nextDeliveryDate: str(j['nextDeliveryDate']),
      deliveredAt: str(j['deliveredAt']),
      totalAmount: _num(j['totalAmount']),
      outstanding: _numOrNull(j['outstanding']),
      paidPercent: _int(j['paidPercent']),
      contract: CrmContractRef.tryParse(j['contract']),
      ownerName: str(j['ownerName']),
      ownerUserId: str(j['ownerUserId']),
      delay: CrmDelayNotice.tryParse(j['delay']),
      customerActions: _strings(j['customerActions']),
      summaryLine: str(j['summaryLine']) ?? '',
      closed: j['closed'] == true,
      projectId: str(j['projectId']),
      chat: ConnectOrderChat.fromJson(j['chat']),
    );
  }

  /// Nhãn giai đoạn ở thẻ đơn của khách: "Đang thực hiện · TRỄ 2 ngày" (web `tagLabel`).
  String get tagLabel => late && !closed ? '$stageLabel · TRỄ $lateDays ngày' : stageLabel;

  /// "HĐ-26/047 ✔ Đã ký" / "⏳ Chờ ký" (web `contractLine`).
  String? get contractLine => contract == null ? null : '${contract!.code} ${contract!.signed ? '✔ Đã ký' : '⏳ Chờ ký'}';

  /// Cột "Giai đoạn" của bảng nhân viên: "Đang thực hiện · TRỄ" (web `stageText`).
  String get stageShortText {
    final label = crmPortalStageShortLabels[stage] ?? stageLabel;
    return late && !closed ? '$label · TRỄ' : label;
  }

  /// Cột "Hạn giao": "10/12 ✔", "28/12 (+2)" (đỏ), "—" (web `dueText`).
  ({String text, bool late}) get due {
    if ((deliveredAt ?? '').isNotEmpty) return (text: '${formatDayMonth(deliveredAt)} ✔', late: false);
    final d = delay?.revisedDate ?? nextDeliveryDate ?? expectedDeliveryDate;
    if (d == null || d.isEmpty) return (text: '—', late: false);
    final l = late && !closed;
    return (text: '${formatDayMonth(d)}${l && lateDays > 0 ? ' (+$lateDays)' : ''}', late: l);
  }

  /// Ngày dùng để sắp cột "Hạn giao".
  String get dueSortKey => delay?.revisedDate ?? nextDeliveryDate ?? expectedDeliveryDate ?? '';
}

class ConnectOrderKpis {
  const ConnectOrderKpis({this.total = 0, this.inProgress = 0, this.late = 0, this.needsAction = 0});
  final int total;
  final int inProgress;
  final int late;
  final int needsAction;

  factory ConnectOrderKpis.fromJson(Object? raw) {
    final j = asMap(raw);
    return ConnectOrderKpis(total: _int(j['total']), inProgress: _int(j['inProgress']), late: _int(j['late']), needsAction: _int(j['needsAction']));
  }

  /// Như web `orderKpis` (máy chủ cũ không gửi `kpis`).
  factory ConnectOrderKpis.of(List<ConnectOrderSummary> orders) => ConnectOrderKpis(
    total: orders.length,
    inProgress: orders.where((o) => !o.closed).length,
    late: orders.where((o) => !o.closed && o.late).length,
    needsAction: orders.where((o) => !o.closed && o.customerActions.isNotEmpty).length,
  );
}

/// `GET orders` (`ConnectOrderListResponse`). `state`: `ok` | `not_linked` | `no_permission` | `unavailable`.
class ConnectOrderList {
  const ConnectOrderList({required this.state, this.companyName, this.kpis = const ConnectOrderKpis(), this.orders = const []});
  final String state;
  final String? companyName;
  final ConnectOrderKpis kpis;
  final List<ConnectOrderSummary> orders;

  bool get ok => state == 'ok';

  factory ConnectOrderList.fromJson(Object? raw) {
    final j = asMap(raw);
    final orders = [for (final o in asList(j['orders'])) ConnectOrderSummary.fromJson(o)];
    return ConnectOrderList(
      state: str(j['state']) ?? 'unavailable',
      companyName: str(j['companyName']),
      kpis: j['kpis'] is Map ? ConnectOrderKpis.fromJson(j['kpis']) : ConnectOrderKpis.of(orders),
      orders: orders,
    );
  }
}

class CrmTimelineStep {
  const CrmTimelineStep({required this.key, required this.label, this.date, this.planned = false, this.state = 'todo', this.note, this.progressPercent, this.substeps = const []});
  final String key;
  final String label;
  final String? date;
  final bool planned;

  /// `done` | `current` | `todo` | `cancelled`.
  final String state;
  final String? note;
  final int? progressPercent;
  final List<({String label, String state})> substeps;

  factory CrmTimelineStep.fromJson(Object? raw) {
    final j = asMap(raw);
    return CrmTimelineStep(
      key: str(j['key']) ?? '',
      label: str(j['label']) ?? '',
      date: str(j['date']),
      planned: j['planned'] == true,
      state: str(j['state']) ?? 'todo',
      note: str(j['note']),
      progressPercent: _intOrNull(j['progressPercent']),
      substeps: [for (final s in asList(j['substeps'])) (label: str(asMap(s)['label']) ?? '', state: str(asMap(s)['state']) ?? 'done')],
    );
  }
}

class CrmPaymentTerm {
  const CrmPaymentTerm({
    required this.id,
    this.contractId = '',
    this.contractCode = '',
    this.seq = 0,
    this.name = '',
    this.percent,
    this.amount = 0,
    this.condition = '',
    this.conditionLabel = '',
    this.dueDate,
    this.status = '',
    this.statusLabel = '',
    this.paid = false,
  });
  final String id;
  final String contractId;
  final String contractCode;
  final int seq;
  final String name;
  final double? percent;
  final double amount;
  final String condition;
  final String conditionLabel;
  final String? dueDate;
  final String status;
  final String statusLabel;
  final bool paid;

  /// Đợt đang chờ khách: chưa trả và đã đến hạn / đã xuất hoá đơn (web `TermRow.open`).
  bool get open => !paid && (status == 'DUE' || status == 'INVOICED');

  /// "Cọc 30%" (web: thêm % khi tên chưa có).
  String get displayName {
    if (RegExp(r'\d\s*%').hasMatch(name)) return name;
    final p = percent;
    if (p == null || p == 0) return name;
    final s = p == p.roundToDouble() ? p.toInt().toString() : p.toString().replaceAll('.', ',');
    return '$name $s%';
  }

  factory CrmPaymentTerm.fromJson(Object? raw) {
    final j = asMap(raw);
    return CrmPaymentTerm(
      id: str(j['id']) ?? '',
      contractId: str(j['contractId']) ?? '',
      contractCode: str(j['contractCode']) ?? '',
      seq: _int(j['seq']),
      name: str(j['name']) ?? '',
      percent: _numOrNull(j['percent']),
      amount: _num(j['amount']),
      condition: str(j['condition']) ?? '',
      conditionLabel: str(j['conditionLabel']) ?? '',
      dueDate: str(j['dueDate']),
      status: str(j['status']) ?? '',
      statusLabel: str(j['statusLabel']) ?? '',
      paid: j['paid'] == true,
    );
  }
}

class CrmContract {
  const CrmContract({
    required this.id,
    required this.code,
    this.signed = false,
    this.signedDate,
    this.title = '',
    this.typeLabel = '',
    this.validFrom = '',
    this.validTo,
    this.value = 0,
    this.warrantyMonths,
    this.mainTerms = const [],
    this.paymentTerms = const [],
    this.documentId,
    this.appendixCount = 0,
  });
  final String id;
  final String code;
  final bool signed;
  final String? signedDate;
  final String title;
  final String typeLabel;
  final String validFrom;
  final String? validTo;
  final double value;
  final int? warrantyMonths;
  final List<String> mainTerms;
  final List<CrmPaymentTerm> paymentTerms;
  final String? documentId;
  final int appendixCount;

  static CrmContract? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final j = asMap(raw);
    return CrmContract(
      id: str(j['id']) ?? '',
      code: str(j['code']) ?? '',
      signed: j['signed'] == true,
      signedDate: str(j['signedDate']),
      title: str(j['title']) ?? '',
      typeLabel: str(j['typeLabel']) ?? '',
      validFrom: str(j['validFrom']) ?? '',
      validTo: str(j['validTo']),
      value: _num(j['value']),
      warrantyMonths: _intOrNull(j['warrantyMonths']),
      mainTerms: _strings(j['mainTerms']),
      paymentTerms: [for (final t in asList(j['paymentTerms'])) CrmPaymentTerm.fromJson(t)],
      documentId: str(j['documentId']),
      appendixCount: _int(j['appendixCount']),
    );
  }
}

class CrmDocument {
  const CrmDocument({required this.id, required this.name, this.fileName, this.contentType, this.sizeBytes, this.typeName, this.entityType = '', this.updatedAt = ''});
  final String id;
  final String name;
  final String? fileName;
  final String? contentType;
  final int? sizeBytes;
  final String? typeName;
  final String entityType;
  final String updatedAt;

  factory CrmDocument.fromJson(Object? raw) {
    final j = asMap(raw);
    return CrmDocument(
      id: str(j['id']) ?? '',
      name: str(j['name']) ?? str(j['fileName']) ?? 'Chứng từ',
      fileName: str(j['fileName']),
      contentType: str(j['contentType']),
      sizeBytes: _intOrNull(j['sizeBytes']),
      typeName: str(j['typeName']),
      entityType: str(j['entityType']) ?? '',
      updatedAt: str(j['updatedAt']) ?? '',
    );
  }

  /// Biểu tượng như web `docIcon`.
  String get icon {
    final type = '${contentType ?? ''} ${fileName ?? ''}'.toLowerCase();
    if (RegExp(r'hoá đơn|hóa đơn|invoice', caseSensitive: false).hasMatch(typeName ?? '')) return '🧾';
    if (type.contains('pdf')) return '📄';
    if (type.contains('image')) return '🖼';
    if (RegExp(r'sheet|excel|xlsx?|csv').hasMatch(type)) return '📊';
    return '📋';
  }
}

class CrmPayment {
  const CrmPayment({this.total = 0, this.paid = 0, this.outstanding = 0, this.paidPercent = 0, this.terms = const []});
  final double total;
  final double paid;
  final double outstanding;
  final int paidPercent;
  final List<CrmPaymentTerm> terms;

  factory CrmPayment.fromJson(Object? raw) {
    final j = asMap(raw);
    return CrmPayment(
      total: _num(j['total']),
      paid: _num(j['paid']),
      outstanding: _num(j['outstanding']),
      paidPercent: _int(j['paidPercent']),
      terms: [for (final t in asList(j['terms'])) CrmPaymentTerm.fromJson(t)],
    );
  }
}

/// Khách xác nhận / yêu cầu chỉnh sửa đợt thanh toán (`ConnectPaymentTermAck`). `state`: `confirmed` | `change_requested`.
class ConnectPaymentTermAck {
  const ConnectPaymentTermAck({required this.termId, required this.state, this.note, this.byName = '', this.at = ''});
  final String termId;
  final String state;
  final String? note;
  final String byName;
  final String at;

  factory ConnectPaymentTermAck.fromJson(Object? raw) {
    final j = asMap(raw);
    return ConnectPaymentTermAck(termId: str(j['termId']) ?? '', state: str(j['state']) ?? 'confirmed', note: str(j['note']), byName: str(j['byName']) ?? '', at: str(j['at']) ?? '');
  }
}

/// `GET orders/:orderId` (`ConnectOrderDetail`).
class ConnectOrderDetail {
  const ConnectOrderDetail({
    required this.summary,
    this.timeline = const [],
    this.contract,
    this.documents = const [],
    this.payment = const CrmPayment(),
    this.acks = const [],
    this.canApprove = false,
  });
  final ConnectOrderSummary summary;
  final List<CrmTimelineStep> timeline;
  final CrmContract? contract;
  final List<CrmDocument> documents;
  final CrmPayment payment;
  final List<ConnectPaymentTermAck> acks;
  final bool canApprove;

  factory ConnectOrderDetail.fromJson(Object? raw) {
    final j = asMap(raw);
    return ConnectOrderDetail(
      summary: ConnectOrderSummary.fromJson(j),
      timeline: [for (final s in asList(j['timeline'])) CrmTimelineStep.fromJson(s)],
      contract: CrmContract.tryParse(j['contractDetail']),
      documents: [for (final d in asList(j['documents'])) CrmDocument.fromJson(d)],
      payment: CrmPayment.fromJson(j['payment']),
      acks: [for (final a in asList(j['acks'])) ConnectPaymentTermAck.fromJson(a)],
      canApprove: j['canApprove'] == true,
    );
  }
}

// ------------------------------------------------------------------------------------------------ Nhân viên: gắn CRM, Hồ sơ ERP, bảng điều khiển

/// `GET crm/capabilities`.
class ConnectCrmCapabilities {
  const ConnectCrmCapabilities({this.crmAvailable = false, this.canLink = false, this.canSendPromotions = false, this.canConfigure = false});
  final bool crmAvailable;
  final bool canLink;
  final bool canSendPromotions;
  final bool canConfigure;

  factory ConnectCrmCapabilities.fromJson(Object? raw) {
    final j = asMap(raw);
    return ConnectCrmCapabilities(crmAvailable: j['crmAvailable'] == true, canLink: j['canLink'] == true, canSendPromotions: j['canSendPromotions'] == true, canConfigure: j['canConfigure'] == true);
  }
}

class ConnectCrmLink {
  const ConnectCrmLink({required this.crmCustomerId, this.crmCustomerCode, this.crmCustomerName, this.crmContactId, this.crmContactName});
  final String crmCustomerId;
  final String? crmCustomerCode;
  final String? crmCustomerName;
  final String? crmContactId;
  final String? crmContactName;

  static ConnectCrmLink? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final j = asMap(raw);
    final id = str(j['crmCustomerId']);
    if (id == null) return null;
    return ConnectCrmLink(crmCustomerId: id, crmCustomerCode: str(j['crmCustomerCode']), crmCustomerName: str(j['crmCustomerName']), crmContactId: str(j['crmContactId']), crmContactName: str(j['crmContactName']));
  }

  /// "KH0123 – Cty Minh Phát".
  String get label => crmCustomerCode == null ? (crmCustomerName ?? '') : '$crmCustomerCode – ${crmCustomerName ?? ''}';
}

class ConnectCrmSuggestion {
  const ConnectCrmSuggestion({required this.crmCustomerId, required this.crmCustomerCode, required this.crmCustomerName, this.crmContactId, this.crmContactName, this.matchedBy = 'customer_phone'});
  final String crmCustomerId;
  final String crmCustomerCode;
  final String crmCustomerName;
  final String? crmContactId;
  final String? crmContactName;
  final String matchedBy;

  factory ConnectCrmSuggestion.fromJson(Object? raw) {
    final j = asMap(raw);
    return ConnectCrmSuggestion(
      crmCustomerId: str(j['crmCustomerId']) ?? '',
      crmCustomerCode: str(j['crmCustomerCode']) ?? '',
      crmCustomerName: str(j['crmCustomerName']) ?? '',
      crmContactId: str(j['crmContactId']),
      crmContactName: str(j['crmContactName']),
      matchedBy: str(j['matchedBy']) ?? 'customer_phone',
    );
  }
}

/// `GET|PUT customers/:id/crm-link` (`ConnectCrmLinkView`, CHỈ nhân viên).
class ConnectCrmLinkView {
  const ConnectCrmLinkView({this.link, this.portalPermissions = const ['chat'], this.suggestions = const [], this.canEdit = false, this.crmAvailable = false});
  final ConnectCrmLink? link;
  final List<String> portalPermissions;
  final List<ConnectCrmSuggestion> suggestions;
  final bool canEdit;
  final bool crmAvailable;

  factory ConnectCrmLinkView.fromJson(Object? raw) {
    final j = asMap(raw);
    return ConnectCrmLinkView(
      link: ConnectCrmLink.tryParse(j['link']),
      portalPermissions: normalizePortalPermissions(_strings(j['portalPermissions'])),
      suggestions: [for (final s in asList(j['suggestions'])) ConnectCrmSuggestion.fromJson(s)],
      canEdit: j['canEdit'] == true,
      crmAvailable: j['crmAvailable'] == true,
    );
  }
}

/// Khách hàng CRM để chọn (`ConnectCrmCustomerOption`).
class ConnectCrmCustomerOption {
  const ConnectCrmCustomerOption({required this.id, required this.code, required this.name, this.taxCode, this.primaryContactName});
  final String id;
  final String code;
  final String name;
  final String? taxCode;
  final String? primaryContactName;

  String get label => '$code – $name';

  factory ConnectCrmCustomerOption.fromJson(Object? raw) {
    final j = asMap(raw);
    return ConnectCrmCustomerOption(id: str(j['id']) ?? '', code: str(j['code']) ?? '', name: str(j['name']) ?? '', taxCode: str(j['taxCode']), primaryContactName: str(j['primaryContactName']));
  }
}

class ConnectCrmContactOption {
  const ConnectCrmContactOption({required this.id, required this.fullName, this.title, this.phone, this.isPrimary = false});
  final String id;
  final String fullName;
  final String? title;
  final String? phone;
  final bool isPrimary;

  factory ConnectCrmContactOption.fromJson(Object? raw) {
    final j = asMap(raw);
    return ConnectCrmContactOption(id: str(j['id']) ?? '', fullName: str(j['fullName']) ?? '', title: str(j['title']), phone: str(j['phone']), isPrimary: j['isPrimary'] == true);
  }
}

/// Khách hàng CRM + người liên hệ + quyền cổng sẽ gắn (`SetConnectCrmLinkBody`; cũng dùng ở "Mời khách").
class ConnectCrmLinkInput {
  const ConnectCrmLinkInput({required this.crmCustomerId, this.crmContactId, this.portalPermissions, this.label});
  final String crmCustomerId;
  final String? crmContactId;
  final List<String>? portalPermissions;

  /// "KH0123 – Cty Minh Phát" (chỉ để hiện, không gửi).
  final String? label;

  Map<String, dynamic> toJson() => {
    'crmCustomerId': crmCustomerId,
    'crmContactId': crmContactId,
    if (portalPermissions != null) 'portalPermissions': normalizePortalPermissions(portalPermissions!),
  };
}

/// "Hồ sơ ERP" (`ConnectErpProfile`).
class ConnectErpProfile {
  const ConnectErpProfile({
    required this.customerId,
    required this.code,
    required this.name,
    this.ownerName,
    this.receivableBalance,
    this.receivableOverdue,
    this.openOrders = 0,
    this.openWarranty = 0,
    this.linkedAccounts = const [],
    this.mainConversationId,
  });
  final String customerId;
  final String code;
  final String name;
  final String? ownerName;

  /// Rỗng khi người xem không có quyền xem công nợ.
  final double? receivableBalance;
  final double? receivableOverdue;
  final int openOrders;
  final int openWarranty;
  final List<({String id, String displayName})> linkedAccounts;
  final String? mainConversationId;

  factory ConnectErpProfile.fromJson(Object? raw) {
    final j = asMap(raw);
    final c = asMap(j['customer']);
    final r = j['receivable'] is Map ? asMap(j['receivable']) : null;
    return ConnectErpProfile(
      customerId: str(c['id']) ?? '',
      code: str(c['code']) ?? '',
      name: str(c['name']) ?? '',
      ownerName: str(c['ownerName']),
      receivableBalance: r == null ? null : _num(r['balance']),
      receivableOverdue: r == null ? null : _num(r['overdue']),
      openOrders: _int(j['openOrders']),
      openWarranty: _int(j['openWarranty']),
      linkedAccounts: [for (final a in asList(j['linkedAccounts'])) (id: str(asMap(a)['id']) ?? '', displayName: str(asMap(a)['displayName']) ?? '')],
      mainConversationId: str(j['mainConversationId']),
    );
  }
}

class ConnectDashboardAlert {
  const ConnectDashboardAlert({this.orderId, this.code, required this.text, this.tone = 'warning'});
  final String? orderId;
  final String? code;
  final String text;
  final String tone;

  factory ConnectDashboardAlert.fromJson(Object? raw) {
    final j = asMap(raw);
    return ConnectDashboardAlert(orderId: str(j['orderId']), code: str(j['code']), text: str(j['text']) ?? '', tone: str(j['tone']) ?? 'warning');
  }
}

class ConnectDashboardItem {
  const ConnectDashboardItem({this.orderId, required this.text, this.at});
  final String? orderId;
  final String text;
  final String? at;

  factory ConnectDashboardItem.fromJson(Object? raw) {
    final j = asMap(raw);
    return ConnectDashboardItem(orderId: str(j['orderId']), text: str(j['text']) ?? '', at: str(j['at']));
  }
}

/// Bảng điều khiển đa đơn (`ConnectCrmDashboard`, màn 28).
class ConnectCrmDashboard {
  const ConnectCrmDashboard({
    required this.customerId,
    required this.customerCode,
    required this.customerName,
    this.orderCount = 0,
    this.totalValue = 0,
    this.receivableBalance,
    this.orders = const [],
    this.alerts = const [],
    this.todos = const [],
    this.activity = const [],
    this.people = const [],
    this.mainConversationId,
    this.orderChats = const {},
  });
  final String customerId;
  final String customerCode;
  final String customerName;
  final int orderCount;
  final double totalValue;
  final double? receivableBalance;
  final List<ConnectOrderSummary> orders;
  final List<ConnectDashboardAlert> alerts;
  final List<ConnectDashboardItem> todos;
  final List<ConnectDashboardItem> activity;
  final List<({String userId, String name})> people;
  final String? mainConversationId;
  final Map<String, ConnectOrderChat> orderChats;

  factory ConnectCrmDashboard.fromJson(Object? raw) {
    final j = asMap(raw);
    final c = asMap(j['customer']);
    return ConnectCrmDashboard(
      customerId: str(c['id']) ?? '',
      customerCode: str(c['code']) ?? '',
      customerName: str(c['name']) ?? '',
      orderCount: _int(j['orderCount']),
      totalValue: _num(j['totalValue']),
      receivableBalance: _numOrNull(j['receivableBalance']),
      orders: [for (final o in asList(j['orders'])) ConnectOrderSummary.fromJson(o)],
      alerts: [for (final a in asList(j['alerts'])) ConnectDashboardAlert.fromJson(a)],
      todos: [for (final a in asList(j['todos'])) ConnectDashboardItem.fromJson(a)],
      activity: [for (final a in asList(j['activity'])) ConnectDashboardItem.fromJson(a)],
      people: [for (final p in asList(j['people'])) (userId: str(asMap(p)['userId']) ?? '', name: str(asMap(p)['name']) ?? '')],
      mainConversationId: str(j['mainConversationId']),
      orderChats: {for (final e in asMap(j['orderChats']).entries) e.key: ConnectOrderChat.fromJson(e.value)},
    );
  }
}

class ConnectWorkspaceProjectOption {
  const ConnectWorkspaceProjectOption({required this.id, required this.name, this.progressPercent});
  final String id;
  final String name;
  final int? progressPercent;

  factory ConnectWorkspaceProjectOption.fromJson(Object? raw) {
    final j = asMap(raw);
    return ConnectWorkspaceProjectOption(id: str(j['id']) ?? '', name: str(j['name']) ?? '', progressPercent: _intOrNull(j['progressPercent']));
  }
}

// ------------------------------------------------------------------------------------------------ Khuyến mãi

const int connectPromotionTitleMax = 120;
const int connectPromotionContentMax = 2000;

/// Chương trình ở danh mục CRM (`CrmPortalPromotion`).
class ConnectCrmPromotion {
  const ConnectCrmPromotion({required this.id, required this.code, required this.name, this.description, this.validFrom, this.validTo, this.effective = true});
  final String id;
  final String code;
  final String name;
  final String? description;
  final String? validFrom;
  final String? validTo;
  final bool effective;

  static ConnectCrmPromotion? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final j = asMap(raw);
    return ConnectCrmPromotion(
      id: str(j['id']) ?? '',
      code: str(j['code']) ?? '',
      name: str(j['name']) ?? '',
      description: str(j['description']),
      validFrom: str(j['validFrom']),
      validTo: str(j['validTo']),
      effective: j['effective'] != false,
    );
  }
}

/// Đối tượng nhận (`ConnectPromotionAudience`): `all` | `groups` (groupIds) | `customers` (crmCustomerIds).
class ConnectPromotionAudience {
  const ConnectPromotionAudience.all() : kind = 'all', ids = const [];
  const ConnectPromotionAudience.groups(this.ids) : kind = 'groups';
  const ConnectPromotionAudience.customers(this.ids) : kind = 'customers';
  final String kind;
  final List<String> ids;

  Map<String, dynamic> toJson() => switch (kind) {
    'groups' => {'kind': 'groups', 'groupIds': ids},
    'customers' => {'kind': 'customers', 'crmCustomerIds': ids},
    _ => {'kind': 'all'},
  };
}

class ConnectPromotionDraft {
  const ConnectPromotionDraft({required this.title, required this.content, this.imageUrl, this.validFrom, this.validTo, this.crmPromotionId, required this.audience});
  final String title;
  final String content;
  final String? imageUrl;
  final String? validFrom;
  final String? validTo;
  final String? crmPromotionId;
  final ConnectPromotionAudience audience;

  Map<String, dynamic> toJson() => {
    'title': title,
    'content': content,
    'imageUrl': imageUrl,
    'validFrom': validFrom,
    'validTo': validTo,
    'crmPromotionId': crmPromotionId,
    'audience': audience.toJson(),
  };
}

/// Đợt đã gửi (`ConnectPromotionView`).
class ConnectPromotionView {
  const ConnectPromotionView({required this.id, required this.title, this.recipients = 0, this.createdByName = '', this.createdAt = ''});
  final String id;
  final String title;
  final int recipients;
  final String createdByName;
  final String createdAt;

  factory ConnectPromotionView.fromJson(Object? raw) {
    final j = asMap(raw);
    return ConnectPromotionView(id: str(j['id']) ?? '', title: str(j['title']) ?? '', recipients: _int(j['recipients']), createdByName: str(j['createdByName']) ?? '', createdAt: str(j['createdAt']) ?? '');
  }
}

class ConnectCrmGroup {
  const ConnectCrmGroup({required this.id, required this.name, this.customerCount = 0});
  final String id;
  final String name;
  final int customerCount;

  factory ConnectCrmGroup.fromJson(Object? raw) {
    final j = asMap(raw);
    return ConnectCrmGroup(id: str(j['id']) ?? '', name: str(j['name']) ?? '', customerCount: _int(j['customerCount']));
  }
}

/// Phân tích đường dẫn mở của thẻ: khách `/<mã-dn>/don-hang/<id>`; nhân viên `/customers?crm=<id>&order=<id>`.
({String tenantCode, String orderId})? parseCustomerOrderPath(String? path) {
  if (path == null) return null;
  final m = RegExp(r'^/([^/?#]+)/don-hang/([^/?#]+)').firstMatch(path);
  return m == null ? null : (tenantCode: Uri.decodeComponent(m.group(1)!), orderId: Uri.decodeComponent(m.group(2)!));
}

({String crmCustomerId, String? orderId})? parseStaffCrmPath(String? path) {
  if (path == null) return null;
  final uri = Uri.tryParse(path);
  final crm = uri?.queryParameters['crm'];
  if (uri == null || crm == null || crm.isEmpty) return null;
  final order = uri.queryParameters['order'];
  return (crmCustomerId: crm, orderId: (order ?? '').isEmpty ? null : order);
}
