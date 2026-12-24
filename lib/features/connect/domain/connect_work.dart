/// "⚡ Biến thành…" (mẫu màn 15–18, nút "Tạo ticket từ chat" màn 7): biến một tin của khách thành nghiệp vụ ERP — công việc, dự án, hợp đồng,
/// hoá đơn (đợt thanh toán của hợp đồng), sự cố / bảo trì, yêu cầu hỗ trợ (yêu cầu bảo hành CRM). CHỈ NHÂN VIÊN.
///
/// Bản Dart của hợp đồng web `packages/contracts/connect/src/lib/connect-work.ts` (cùng tên trường, cùng chữ hiển thị, cùng luật gợi ý):
/// máy chủ Connect tạo bản ghi ở phân hệ gốc bằng chính phiên của nhân viên rồi ghi liên kết tin ↔ bản ghi.
library;

import '../../../shared/utils/search_match.dart' show foldSearchText;

/// Loại nghiệp vụ (giá trị gửi máy chủ = [name]).
enum ConnectWorkKind { task, project, contract, invoice, maintenance, support }

ConnectWorkKind? connectWorkKindOf(Object? value) {
  for (final k in ConnectWorkKind.values) {
    if (k.name == value) return k;
  }
  return null;
}

class ConnectWorkKindInfo {
  const ConnectWorkKindInfo({required this.kind, required this.icon, required this.label, required this.chip, required this.formTitle});
  final ConnectWorkKind kind;
  final String icon;

  /// Dòng trong menu "⚡ Biến thành…" (đúng chữ của mẫu màn 15).
  final String label;

  /// Chip lọc ở Hub (mẫu màn 18).
  final String chip;

  /// Tiêu đề form.
  final String formTitle;
}

/// Đúng chữ của web `CONNECT_WORK_KIND_INFO` (mẫu không dịch các nhãn này: "Task – giao việc"…).
const Map<ConnectWorkKind, ConnectWorkKindInfo> connectWorkKindInfo = {
  ConnectWorkKind.task: ConnectWorkKindInfo(kind: ConnectWorkKind.task, icon: 'check-circle', label: 'Task – giao việc', chip: 'Task', formTitle: 'Giao việc từ tin nhắn'),
  ConnectWorkKind.project: ConnectWorkKindInfo(kind: ConnectWorkKind.project, icon: 'folder', label: 'Project – dự án', chip: 'Project', formTitle: 'Tạo dự án từ tin nhắn'),
  ConnectWorkKind.contract: ConnectWorkKindInfo(kind: ConnectWorkKind.contract, icon: 'file-text', label: 'Contract – hợp đồng', chip: 'Contract', formTitle: 'Lập hợp đồng từ tin nhắn'),
  ConnectWorkKind.invoice: ConnectWorkKindInfo(kind: ConnectWorkKind.invoice, icon: 'receipt', label: 'Invoice – hoá đơn', chip: 'Invoice', formTitle: 'Gửi hoá đơn (đợt thanh toán)'),
  ConnectWorkKind.maintenance: ConnectWorkKindInfo(kind: ConnectWorkKind.maintenance, icon: 'wrench', label: 'Maintenance – sự cố / bảo trì', chip: 'Maint.', formTitle: 'Phiếu sự cố mới'),
  ConnectWorkKind.support: ConnectWorkKindInfo(kind: ConnectWorkKind.support, icon: 'headphones', label: 'Customer Support – yêu cầu hỗ trợ', chip: 'Support', formTitle: 'Yêu cầu hỗ trợ mới'),
};

ConnectWorkKindInfo workKindInfo(ConnectWorkKind k) => connectWorkKindInfo[k]!;

/// Quyền nhân viên mới (cấu hình trên web): được dùng "Biến thành…" và Hub.
const String connectWorkPermission = 'connect.work.create';

/// Loại của nút "Tạo ticket từ chat" (mẫu màn 7): sự cố / bảo trì hoặc yêu cầu hỗ trợ.
const List<ConnectWorkKind> connectTicketKinds = [ConnectWorkKind.maintenance, ConnectWorkKind.support];

// ------------------------------------------------------------------ Gợi ý theo từ khoá

typedef ConnectWorkKeywords = Map<ConnectWorkKind, List<String>>;

/// Từ khoá mặc định (công ty sửa ở Cài đặt Khách hàng → "Biến tin nhắn thành nghiệp vụ"). Máy chủ gửi bộ thật trong `capabilities.settings`.
const ConnectWorkKeywords defaultConnectWorkKeywords = {
  ConnectWorkKind.maintenance: ['dừng', 'lỗi', 'hỏng', 'sự cố', 'bảo trì', 'không chạy', 'không hoạt động', 'kẹt', 'rò rỉ', 'chập', 'mất điện', 'báo lỗi'],
  ConnectWorkKind.support: ['bảo hành', 'đổi trả', 'hỗ trợ', 'hướng dẫn', 'khiếu nại'],
  ConnectWorkKind.invoice: ['hoá đơn', 'VAT', 'thanh toán', 'công nợ', 'chuyển khoản'],
  ConnectWorkKind.contract: ['hợp đồng', 'gia hạn', 'phụ lục'],
  ConnectWorkKind.project: ['dự án', 'triển khai', 'lắp đặt', 'mở rộng', 'thi công'],
  ConnectWorkKind.task: ['báo giá', 'gửi giúp', 'kiểm tra giúp', 'xử lý giúp', 'nhờ'],
};

/// Cụm bị bỏ qua trước khi dò (để "xin lỗi" không bị gợi ý thành sự cố).
const List<String> defaultConnectWorkIgnore = ['xin lỗi', 'thứ lỗi', 'lỗi của em', 'lỗi của mình'];

/// Thứ tự ưu tiên khi một tin khớp nhiều loại: việc gấp trước.
const List<ConnectWorkKind> connectWorkSuggestOrder = [
  ConnectWorkKind.maintenance,
  ConnectWorkKind.support,
  ConnectWorkKind.invoice,
  ConnectWorkKind.contract,
  ConnectWorkKind.project,
  ConnectWorkKind.task,
];

/// Dấu thanh đặt hai kiểu (hóa/hoá, thủy/thuỷ): đưa về một kiểu để so.
const List<(String, String)> _tonePlacement = [
  ('òa', 'oà'), ('óa', 'oá'), ('ỏa', 'oả'), ('õa', 'oã'), ('ọa', 'oạ'),
  ('òe', 'oè'), ('óe', 'oé'), ('ỏe', 'oẻ'), ('õe', 'oẽ'), ('ọe', 'oẹ'),
  ('ùy', 'uỳ'), ('úy', 'uý'), ('ủy', 'uỷ'), ('ũy', 'uỹ'), ('ụy', 'uỵ'),
];

bool _isCombining(int rune) => rune >= 0x0300 && rune <= 0x036F;

/// Chữ thường, gọn khoảng trắng, một kiểu đặt dấu thanh (web `canonVietnamese`). Dart không có NFC: chữ gõ dạng tổ hợp (NFD) được so
/// như không dấu ở [suggestWorkKind].
String canonVietnamese(String text) {
  var out = text.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();
  for (final (from, to) in _tonePlacement) {
    out = out.replaceAll(from, to);
  }
  return out;
}

/// Bỏ dấu (khách gõ không dấu: "may bi loi"), như web `foldVietnamese`.
String foldVietnamese(String text) => foldSearchText(text).replaceAll(RegExp(r'\s+'), ' ').trim();

/// Chuỗi có dấu tiếng Việt không (có thì so có dấu để "lời" không khớp "lỗi").
bool hasVietnameseMarks(String text) {
  for (final r in text.runes) {
    if (_isCombining(r)) return true;
  }
  return foldSearchText(text) != text.toLowerCase();
}

/// Khớp NGUYÊN TỪ/CỤM (không khớp giữa chữ: "nhờ" không khớp trong "nhờn").
bool _containsPhrase(String haystack, String phrase) {
  if (phrase.isEmpty) return false;
  return RegExp('(?:^|[^\\p{L}\\p{N}])(${RegExp.escape(phrase)})(?=\$|[^\\p{L}\\p{N}])', unicode: true).hasMatch(haystack);
}

class ConnectWorkSuggestion {
  const ConnectWorkSuggestion({required this.kind, required this.keyword, required this.kinds});
  final ConnectWorkKind kind;

  /// Từ khoá khớp (đúng chữ trong cấu hình).
  final String keyword;

  /// Mọi loại khớp, theo thứ tự ưu tiên.
  final List<ConnectWorkKind> kinds;
}

/// Gợi ý loại nghiệp vụ cho một tin theo từ khoá (web `suggestWorkKind`). Tin có dấu thì so có dấu; gõ không dấu (hoặc dạng tổ hợp) thì so không
/// dấu. Bỏ các cụm trong [ignore] trước. Không khớp gì → null.
ConnectWorkSuggestion? suggestWorkKind(String? text, {ConnectWorkKeywords keywords = defaultConnectWorkKeywords, List<String> ignore = defaultConnectWorkIgnore}) {
  if (text == null || text.trim().isEmpty) return null;
  final decomposed = text.runes.any(_isCombining);
  final marked = !decomposed && hasVietnameseMarks(text);
  final String Function(String) norm = marked ? canonVietnamese : foldVietnamese;
  var haystack = norm(text);
  for (final phrase in ignore) {
    final p = norm(phrase);
    if (p.isNotEmpty) haystack = haystack.split(p).join(' ');
  }
  final kinds = <ConnectWorkKind>[];
  String? firstKeyword;
  for (final kind in connectWorkSuggestOrder) {
    String? hit;
    for (final keyword in keywords[kind] ?? const <String>[]) {
      if (_containsPhrase(haystack, norm(keyword))) {
        hit = keyword;
        break;
      }
    }
    if (hit == null) continue;
    kinds.add(kind);
    firstKeyword ??= hit;
  }
  return kinds.isEmpty ? null : ConnectWorkSuggestion(kind: kinds.first, keyword: firstKeyword!, kinds: kinds);
}

// ---------------------------------------------------------------------- Cài đặt, quyền

class ConnectWorkSettings {
  const ConnectWorkSettings({this.taskProjectId, this.taskProjectName, this.suggestEnabled = true, this.keywords = defaultConnectWorkKeywords, this.ticketChat = true});
  final String? taskProjectId;
  final String? taskProjectName;
  final bool suggestEnabled;
  final ConnectWorkKeywords keywords;
  final bool ticketChat;

  factory ConnectWorkSettings.fromJson(Map<String, dynamic> j) {
    final raw = j['keywords'];
    final keywords = <ConnectWorkKind, List<String>>{};
    for (final k in ConnectWorkKind.values) {
      final list = raw is Map ? raw[k.name] : null;
      keywords[k] = list is List ? [for (final w in list) if (w is String && w.trim().isNotEmpty) w] : List.of(defaultConnectWorkKeywords[k]!);
    }
    return ConnectWorkSettings(
      taskProjectId: _s(j['taskProjectId']),
      taskProjectName: _s(j['taskProjectName']),
      suggestEnabled: j['suggestEnabled'] != false,
      keywords: keywords,
      ticketChat: j['ticketChat'] != false,
    );
  }
}

class ConnectWorkKindAvailability {
  const ConnectWorkKindAvailability({required this.kind, required this.allowed, this.reason});
  final ConnectWorkKind kind;
  final bool allowed;
  final String? reason;
}

/// `GET work/capabilities`.
class ConnectWorkCapabilities {
  const ConnectWorkCapabilities({
    required this.enabled,
    required this.kinds,
    this.readableKinds = const [],
    this.settings = const ConnectWorkSettings(),
    this.canConfigure = false,
    this.tenantName = '',
  });

  final bool enabled;
  final List<ConnectWorkKindAvailability> kinds;
  final List<ConnectWorkKind> readableKinds;
  final ConnectWorkSettings settings;
  final bool canConfigure;
  final String tenantName;

  /// Loại được tạo (theo thứ tự chuẩn), lọc theo [only] nếu có.
  List<ConnectWorkKind> allowedKinds([List<ConnectWorkKind>? only]) => [
    for (final k in ConnectWorkKind.values)
      if (kinds.any((a) => a.kind == k && a.allowed) && (only == null || only.contains(k))) k,
  ];

  bool get anyAllowed => kinds.any((k) => k.allowed);

  factory ConnectWorkCapabilities.fromJson(Map<String, dynamic> j) => ConnectWorkCapabilities(
    enabled: j['enabled'] == true,
    kinds: [
      for (final e in _l(j['kinds']))
        if (connectWorkKindOf(_m(e)['kind']) case final k?) ConnectWorkKindAvailability(kind: k, allowed: _m(e)['allowed'] == true, reason: _s(_m(e)['reason'])),
    ],
    readableKinds: [for (final e in _l(j['readableKinds'])) ?connectWorkKindOf(e)],
    settings: ConnectWorkSettings.fromJson(_m(j['settings'])),
    canConfigure: j['canConfigure'] == true,
    tenantName: _s(j['tenantName']) ?? '',
  );
}

/// Gợi ý cho một tin (web `messageSuggestion`): chỉ tin CHỮ của KHÁCH, chưa biến thành gì, gợi ý bật, loại gợi ý được phép tạo.
ConnectWorkKind? connectMessageSuggestion({required String body, required bool fromCustomer, required bool isText, bool isDeleted = false, required ConnectWorkCapabilities? caps, bool linked = false}) {
  if (caps == null || !caps.enabled || !caps.settings.suggestEnabled || linked) return null;
  if (!isText || !fromCustomer || isDeleted) return null;
  final hit = suggestWorkKind(body, keywords: caps.settings.keywords);
  if (hit == null) return null;
  final allowed = caps.allowedKinds();
  for (final k in hit.kinds) {
    if (allowed.contains(k)) return k;
  }
  return null;
}

// ----------------------------------------------------------------- Form điền sẵn (draft)

class ConnectWorkSourceAttachment {
  const ConnectWorkSourceAttachment({required this.id, required this.fileName, this.contentType = '', this.sizeBytes = 0, this.isImage = false});
  final String id;
  final String fileName;
  final String contentType;
  final int sizeBytes;
  final bool isImage;
}

class ConnectWorkSourceMessage {
  const ConnectWorkSourceMessage({required this.id, required this.body, required this.senderName, this.senderType = 'customer', this.createdAt, this.attachments = const []});
  final String id;
  final String body;
  final String senderName;
  final String senderType;
  final String? createdAt;
  final List<ConnectWorkSourceAttachment> attachments;

  factory ConnectWorkSourceMessage.fromJson(Map<String, dynamic> j) => ConnectWorkSourceMessage(
    id: _s(j['id']) ?? '',
    body: j['body']?.toString() ?? '',
    senderName: _s(j['senderName']) ?? '',
    senderType: _s(j['senderType']) ?? 'customer',
    createdAt: _s(j['createdAt']),
    attachments: [
      for (final a in _l(j['attachments']))
        ConnectWorkSourceAttachment(
          id: _s(_m(a)['id']) ?? '',
          fileName: _s(_m(a)['fileName']) ?? '',
          contentType: _s(_m(a)['contentType']) ?? '',
          sizeBytes: _i(_m(a)['sizeBytes']),
          isImage: _m(a)['isImage'] == true,
        ),
    ],
  );
}

class ConnectWorkAssignee {
  const ConnectWorkAssignee({required this.userId, required this.name, this.open = 0, this.free = false});
  final String userId;
  final String name;

  /// Số phiếu bảo trì chưa đóng của người này.
  final int open;

  /// "đang rảnh" = không có phiếu nào chưa đóng.
  final bool free;
}

class ConnectSupportItem {
  const ConnectSupportItem({required this.key, this.serial, this.orderLineId, this.orderCode, required this.materialName, this.quantity = 1, this.coverageText = '', this.expired = false, this.openCaseId});
  final String key;
  final String? serial;
  final String? orderLineId;
  final String? orderCode;
  final String materialName;
  final num quantity;
  final String coverageText;
  final bool expired;
  final String? openCaseId;

  factory ConnectSupportItem.fromJson(Map<String, dynamic> j) => ConnectSupportItem(
    key: _s(j['key']) ?? '',
    serial: _s(j['serial']),
    orderLineId: _s(j['orderLineId']),
    orderCode: _s(j['orderCode']),
    materialName: _s(j['materialName']) ?? '',
    quantity: j['quantity'] is num ? j['quantity'] as num : 1,
    coverageText: _s(j['coverageText']) ?? '',
    expired: j['expired'] == true,
    openCaseId: _s(j['openCaseId']),
  );
}

/// Mức của sự cố như mẫu màn 16 ("● Khẩn cấp / Cao / Thường"); Thấp vẫn nhận.
enum ConnectIncidentPriority { emergency, high, normal, low }

const Map<ConnectIncidentPriority, String> _priorityWire = {
  ConnectIncidentPriority.emergency: 'Emergency',
  ConnectIncidentPriority.high: 'High',
  ConnectIncidentPriority.normal: 'Normal',
  ConnectIncidentPriority.low: 'Low',
};

/// Nhãn như web `CONNECT_INCIDENT_PRIORITY_LABEL`.
const Map<ConnectIncidentPriority, String> connectIncidentPriorityLabel = {
  ConnectIncidentPriority.emergency: 'Khẩn cấp',
  ConnectIncidentPriority.high: 'Cao',
  ConnectIncidentPriority.normal: 'Thường',
  ConnectIncidentPriority.low: 'Thấp',
};

/// Ba mức trên form chat (mẫu màn 16).
const List<ConnectIncidentPriority> connectIncidentFormLevels = [ConnectIncidentPriority.emergency, ConnectIncidentPriority.high, ConnectIncidentPriority.normal];

extension ConnectIncidentPriorityWire on ConnectIncidentPriority {
  String get wire => _priorityWire[this]!;
  String get label => connectIncidentPriorityLabel[this]!;
}

ConnectIncidentPriority? connectIncidentPriorityOf(Object? v) {
  for (final e in _priorityWire.entries) {
    if (e.value == v) return e.key;
  }
  return null;
}

class ConnectSlaTarget {
  const ConnectSlaTarget({required this.responseMinutes, required this.resolveMinutes});
  final int responseMinutes;
  final int resolveMinutes;
}

/// SLA mặc định (như web `DEFAULT_MAINTENANCE_INCIDENT_SLA`) khi máy chủ thiếu một mức.
const Map<ConnectIncidentPriority, ConnectSlaTarget> defaultIncidentSla = {
  ConnectIncidentPriority.emergency: ConnectSlaTarget(responseMinutes: 30, resolveMinutes: 240),
  ConnectIncidentPriority.high: ConnectSlaTarget(responseMinutes: 60, resolveMinutes: 480),
  ConnectIncidentPriority.normal: ConnectSlaTarget(responseMinutes: 240, resolveMinutes: 1440),
  ConnectIncidentPriority.low: ConnectSlaTarget(responseMinutes: 480, resolveMinutes: 4320),
};

class ConnectWorkMaintenanceDraft {
  const ConnectWorkMaintenanceDraft({
    this.tenantName = '',
    this.assets = const [],
    this.assetDirectoryAvailable = false,
    this.assignees = const [],
    this.slaEnabled = true,
    this.sla = defaultIncidentSla,
    this.suggestedPriority = ConnectIncidentPriority.high,
  });
  final String tenantName;
  final List<({String code, String name})> assets;
  final bool assetDirectoryAvailable;
  final List<ConnectWorkAssignee> assignees;
  final bool slaEnabled;
  final Map<ConnectIncidentPriority, ConnectSlaTarget> sla;
  final ConnectIncidentPriority suggestedPriority;

  ConnectSlaTarget slaOf(ConnectIncidentPriority p) => sla[p] ?? defaultIncidentSla[p]!;

  factory ConnectWorkMaintenanceDraft.fromJson(Map<String, dynamic> j) {
    final rawSla = _m(j['sla']);
    return ConnectWorkMaintenanceDraft(
      tenantName: _s(j['tenantName']) ?? '',
      assets: [for (final a in _l(j['assets'])) (code: _s(_m(a)['code']) ?? '', name: _s(_m(a)['name']) ?? '')],
      assetDirectoryAvailable: j['assetDirectoryAvailable'] == true,
      assignees: [
        for (final a in _l(j['assignees']))
          ConnectWorkAssignee(userId: _s(_m(a)['userId']) ?? '', name: _s(_m(a)['name']) ?? '', open: _i(_m(a)['open']), free: _m(a)['free'] == true),
      ],
      slaEnabled: j['slaEnabled'] != false,
      sla: {
        for (final p in ConnectIncidentPriority.values)
          p: rawSla[p.wire] is Map
              ? ConnectSlaTarget(
                  responseMinutes: _i(_m(rawSla[p.wire])['responseMinutes'], defaultIncidentSla[p]!.responseMinutes),
                  resolveMinutes: _i(_m(rawSla[p.wire])['resolveMinutes'], defaultIncidentSla[p]!.resolveMinutes),
                )
              : defaultIncidentSla[p]!,
      },
      suggestedPriority: connectIncidentPriorityOf(j['suggestedPriority']) ?? ConnectIncidentPriority.high,
    );
  }
}

/// `GET chat/conversations/:id/work/draft?kind=&messageId=`.
class ConnectWorkDraft {
  const ConnectWorkDraft({
    required this.kind,
    required this.conversationId,
    this.source,
    this.customerName,
    this.crmCustomerId,
    this.title = '',
    this.description = '',
    this.taskProjectId,
    this.taskProjectName,
    this.maintenance,
    this.supportItems = const [],
    this.supportCauses = const [],
    this.contracts = const [],
    this.warnings = const [],
  });

  final ConnectWorkKind kind;
  final String conversationId;
  final ConnectWorkSourceMessage? source;
  final String? customerName;
  final String? crmCustomerId;
  final String title;
  final String description;
  final String? taskProjectId;
  final String? taskProjectName;
  final ConnectWorkMaintenanceDraft? maintenance;
  final List<ConnectSupportItem> supportItems;
  final List<({String value, String label})> supportCauses;
  final List<({String id, String code, String title, String statusLabel})> contracts;
  final List<String> warnings;

  factory ConnectWorkDraft.fromJson(Map<String, dynamic> j) {
    final customer = j['customer'] is Map ? _m(j['customer']) : null;
    final task = _m(j['task']);
    final support = _m(j['support']);
    final invoice = _m(j['invoice']);
    return ConnectWorkDraft(
      kind: connectWorkKindOf(j['kind']) ?? ConnectWorkKind.task,
      conversationId: _s(j['conversationId']) ?? '',
      source: j['source'] is Map ? ConnectWorkSourceMessage.fromJson(_m(j['source'])) : null,
      customerName: _s(customer?['name']),
      crmCustomerId: _s(customer?['crmCustomerId']),
      title: j['title']?.toString() ?? '',
      description: j['description']?.toString() ?? '',
      taskProjectId: _s(task['projectId']),
      taskProjectName: _s(task['projectName']),
      maintenance: j['maintenance'] is Map ? ConnectWorkMaintenanceDraft.fromJson(_m(j['maintenance'])) : null,
      supportItems: [for (final i in _l(support['items'])) ConnectSupportItem.fromJson(_m(i))],
      supportCauses: [for (final c in _l(support['causes'])) (value: _s(_m(c)['value']) ?? '', label: _s(_m(c)['label']) ?? '')],
      contracts: [
        for (final c in _l(invoice['contracts']))
          (id: _s(_m(c)['id']) ?? '', code: _s(_m(c)['code']) ?? '', title: _s(_m(c)['title']) ?? '', statusLabel: _s(_m(c)['statusLabel']) ?? ''),
      ],
      warnings: [for (final w in _l(j['warnings'])) w.toString()],
    );
  }
}

/// Đợt thanh toán: `GET work/contracts/:id/payment-terms`.
class ConnectWorkPaymentTerm {
  const ConnectWorkPaymentTerm({required this.id, required this.seq, required this.name, required this.amount, this.status = '', this.statusLabel = '', this.dueDate});
  final String id;
  final int seq;
  final String name;
  final num amount;
  final String status;
  final String statusLabel;
  final String? dueDate;

  factory ConnectWorkPaymentTerm.fromJson(Map<String, dynamic> j) => ConnectWorkPaymentTerm(
    id: _s(j['id']) ?? '',
    seq: _i(j['seq']),
    name: _s(j['name']) ?? '',
    amount: j['amount'] is num ? j['amount'] as num : num.tryParse('${j['amount']}') ?? 0,
    status: _s(j['status']) ?? '',
    statusLabel: _s(j['statusLabel']) ?? '',
    dueDate: _s(j['dueDate']),
  );
}

class ConnectWorkProject {
  const ConnectWorkProject({required this.id, this.code = '', required this.name});
  final String id;
  final String code;
  final String name;
}

class ConnectWorkPerson {
  const ConnectWorkPerson({required this.userId, required this.name});
  final String userId;
  final String name;
}

// ---------------------------------------------------------------------- Tạo

/// `POST work` (web `CreateConnectWorkBody`). Phần riêng của từng loại là map đúng tên trường của hợp đồng.
class ConnectWorkCreateBody {
  const ConnectWorkCreateBody({required this.kind, required this.conversationId, this.messageId, this.title, this.description, this.attachFiles = true, this.details = const {}});
  final ConnectWorkKind kind;
  final String conversationId;
  final String? messageId;
  final String? title;
  final String? description;
  final bool attachFiles;

  /// Khối `task` | `project` | `contract` | `invoice` | `maintenance` | `support` (khoá = [kind]).
  final Map<String, dynamic> details;

  Map<String, dynamic> toJson() => {
    'kind': kind.name,
    'conversationId': conversationId,
    'messageId': ?messageId,
    'title': ?title,
    'description': ?description,
    'attachFiles': attachFiles,
    if (details.isNotEmpty) kind.name: details,
  };
}

class ConnectWorkCreated {
  const ConnectWorkCreated({required this.link, this.ticketConversationId, this.cardMessageId, this.warnings = const []});
  final ConnectWorkLinkView link;
  final String? ticketConversationId;
  final String? cardMessageId;
  final List<String> warnings;

  factory ConnectWorkCreated.fromJson(Map<String, dynamic> j) => ConnectWorkCreated(
    link: ConnectWorkLinkView.fromJson(_m(j['link'])),
    ticketConversationId: _s(j['ticketConversationId']),
    cardMessageId: _s(j['cardMessageId']),
    warnings: [for (final w in _l(j['warnings'])) w.toString()],
  );
}

// -------------------------------------------------------------------- Liên kết, Hub

class ConnectWorkLinkView {
  const ConnectWorkLinkView({
    required this.id,
    required this.kind,
    required this.recordId,
    required this.title,
    required this.conversationId,
    String? icon,
    this.code,
    this.statusLabel,
    this.statusTone = 'neutral',
    this.ownerName,
    this.urgent = false,
    this.overdue = false,
    this.dueAt,
    this.done = false,
    this.messageId,
    this.ticketConversationId,
    this.customerName,
    this.staffPath,
    this.createdByName,
    this.createdAt = '',
    this.updatedAt = '',
  }) : _icon = icon;

  final String id;
  final ConnectWorkKind kind;
  final String? _icon;
  final String recordId;
  final String? code;
  final String title;
  final String? statusLabel;

  /// `neutral` | `info` | `success` | `warning` | `danger`.
  final String statusTone;
  final String? ownerName;
  final bool urgent;
  final bool overdue;
  final String? dueAt;
  final bool done;
  final String conversationId;
  final String? messageId;
  final String? ticketConversationId;
  final String? customerName;
  final String? staffPath;
  final String? createdByName;
  final String createdAt;
  final String updatedAt;

  String get icon => _icon ?? workKindInfo(kind).icon;

  factory ConnectWorkLinkView.fromJson(Map<String, dynamic> j) => ConnectWorkLinkView(
    id: _s(j['id']) ?? '',
    kind: connectWorkKindOf(j['kind']) ?? ConnectWorkKind.task,
    icon: _s(j['icon']),
    recordId: _s(j['recordId']) ?? '',
    code: _s(j['code']),
    title: j['title']?.toString() ?? '',
    statusLabel: _s(j['statusLabel']),
    statusTone: _s(j['statusTone']) ?? 'neutral',
    ownerName: _s(j['ownerName']),
    urgent: j['urgent'] == true,
    overdue: j['overdue'] == true,
    dueAt: _s(j['dueAt']),
    done: j['done'] == true,
    conversationId: _s(j['conversationId']) ?? '',
    messageId: _s(j['messageId']),
    ticketConversationId: _s(j['ticketConversationId']),
    customerName: _s(j['customerName']),
    staffPath: _s(j['staffPath']),
    createdByName: _s(j['createdByName']),
    createdAt: _s(j['createdAt']) ?? '',
    updatedAt: _s(j['updatedAt']) ?? '',
  );
}

/// `GET work-links?kind=&q=&before=&limit=`.
class ConnectWorkLinkPage {
  const ConnectWorkLinkPage({required this.items, this.counts = const {}, this.total = 0, this.nextBefore});
  final List<ConnectWorkLinkView> items;
  final Map<ConnectWorkKind, int> counts;
  final int total;
  final String? nextBefore;

  factory ConnectWorkLinkPage.fromJson(Map<String, dynamic> j) {
    final counts = _m(j['counts']);
    return ConnectWorkLinkPage(
      items: [for (final i in _l(j['items'])) ConnectWorkLinkView.fromJson(_m(i))],
      counts: {for (final k in ConnectWorkKind.values) k: _i(counts[k.name])},
      total: _i(j['total']),
      nextBefore: _s(j['nextBefore']),
    );
  }
}

/// "!" ở Hub: khẩn cấp hoặc quá hạn, chưa xong.
bool workLinkNeedsAttention(ConnectWorkLinkView link) => !link.done && (link.urgent || link.overdue);

/// Dòng phụ ở Hub như mẫu: "Đang xử lý · Dũng".
String workLinkSubtitle(ConnectWorkLinkView link) => [link.statusLabel, link.ownerName].whereType<String>().where((s) => s.isNotEmpty).join(' · ');

/// Việc cần chú ý ("!") lên đầu, còn lại mới nhất trước (web `sortHubRows`).
List<ConnectWorkLinkView> sortHubRows(Iterable<ConnectWorkLinkView> items) {
  final list = List.of(items);
  list.sort((a, b) {
    final att = (workLinkNeedsAttention(b) ? 1 : 0) - (workLinkNeedsAttention(a) ? 1 : 0);
    return att != 0 ? att : b.createdAt.compareTo(a.createdAt);
  });
  return list;
}

/// Số bản ghi theo loại ở mục "Hồ sơ ERP" (mẫu màn 7): sự cố và hỗ trợ ghi là "Ticket" như web.
/// Chỉ trả phần CHỮ ("Ticket: 1"); icon do nơi vẽ tự lấy qua [workKindInfo]`(kind).icon` + `connectIconByName`.
String workCountLabel(ConnectWorkKind kind, int n) {
  final name = connectTicketKinds.contains(kind) ? 'Ticket' : workKindInfo(kind).chip;
  return '$name: $n';
}

// --------------------------------------------------------- Phiếu sự cố trong chat (giai đoạn, SLA)

const List<String> maintenanceTicketStageLabels = ['Tiếp nhận', 'Điều người', 'Đang xử lý', 'Nghiệm thu'];

/// `done` | `current` | `todo`.
typedef ConnectTicketStage = ({String label, String state});

/// Giai đoạn của thẻ phiếu (mẫu màn 17), như web `maintenanceTicketStages`.
List<ConnectTicketStage> maintenanceTicketStages({required String status, String? assigneeName, String? acceptanceDecision}) {
  final completed = status == 'completed';
  final accepted = completed && acceptanceDecision == 'accepted';
  final assigned = (assigneeName ?? '').isNotEmpty;
  final current = accepted ? 4 : completed ? 3 : assigned ? 2 : 1;
  return [
    for (var i = 0; i < maintenanceTicketStageLabels.length; i++)
      (label: maintenanceTicketStageLabels[i], state: i < current || accepted ? 'done' : (i == current ? 'current' : 'todo')),
  ];
}

String _span(int minutes) {
  final m = minutes.abs();
  if (m < 60) return '$m phút';
  final days = m ~/ 1440;
  final hours = (m % 1440) ~/ 60;
  final rest = m % 60;
  if (days > 0) return '$days ngày${hours > 0 ? ' ${hours}h' : ''}';
  return '${hours}h${rest.toString().padLeft(2, '0')}';
}

/// "SLA còn 3h12", "SLA còn 45 phút", "Quá hạn SLA 25 phút"; đã xong hoặc không có hạn → null (web `slaRemainingText`).
String? slaRemainingText(String? dueAt, {DateTime? now, bool done = false}) {
  if (dueAt == null || dueAt.isEmpty || done) return null;
  final due = DateTime.tryParse(dueAt);
  if (due == null) return null;
  final diff = ((due.millisecondsSinceEpoch - (now ?? DateTime.now()).millisecondsSinceEpoch) / 60000).round();
  return diff >= 0 ? 'SLA còn ${_span(diff)}' : 'Quá hạn SLA ${_span(diff)}';
}

/// "30 phút", "4 giờ", "1 giờ 30 phút" (web `slaMinutesText` của form: "30 phút · Hạn xử lý 4 giờ").
String slaMinutesText(num minutes) {
  final m = minutes.round() < 0 ? 0 : minutes.round();
  if (m < 60) return '$m phút';
  final h = m ~/ 60;
  return m % 60 != 0 ? '$h giờ ${m % 60} phút' : '$h giờ';
}

// ---------------------------------------------------------------------- tiện ích đọc JSON

Map<String, dynamic> _m(Object? v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
List<dynamic> _l(Object? v) => v is List ? v : const [];
String? _s(Object? v) => (v == null || v.toString().isEmpty) ? null : v.toString();
int _i(Object? v, [int fallback = 0]) => v is num ? v.round() : (int.tryParse('${v ?? ''}') ?? fallback);
