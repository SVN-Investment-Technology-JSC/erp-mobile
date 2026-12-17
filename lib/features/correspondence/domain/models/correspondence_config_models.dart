import '../../../../core/i18n/app_i18n.dart';
import 'correspondence_models.dart';

// Cấu hình Văn thư: danh mục, quy trình, sổ đăng ký.

class CatalogItem {
  final String id;
  final String kind;
  final String code;
  final String name;
  final int sortOrder;
  final bool isActive;
  final String? workflowId;
  final String? outgoingWorkflowId;
  final int? defaultDueDays;
  final bool restricted;
  /// Độ khẩn: tô đỏ trong danh sách.
  final bool highlight;
  /// Loại văn bản: phòng ban gợi ý khi văn thư giao xử lý công văn đến.
  final List<String> defaultUnitIds;
  /// Loại văn bản: ký hiệu viết tắt trong số văn bản; mẫu số riêng khi ban hành.
  final String? abbreviation;
  final String? numberFormat;
  /// Đang được công văn dùng (không cho xoá).
  final bool inUse;

  const CatalogItem({
    required this.id,
    required this.kind,
    required this.code,
    required this.name,
    this.sortOrder = 0,
    this.isActive = true,
    this.workflowId,
    this.outgoingWorkflowId,
    this.defaultDueDays,
    this.restricted = false,
    this.highlight = false,
    this.defaultUnitIds = const [],
    this.abbreviation,
    this.numberFormat,
    this.inUse = false,
  });

  factory CatalogItem.fromJson(Map<String, dynamic> json) {
    return CatalogItem(
      id: json['id']?.toString() ?? '',
      kind: json['kind']?.toString() ?? '',
      code: json['code']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      sortOrder: (json['sortOrder'] as num?)?.toInt() ?? 0,
      isActive: json['isActive'] != false,
      workflowId: json['workflowId']?.toString(),
      outgoingWorkflowId: json['outgoingWorkflowId']?.toString(),
      defaultDueDays: (json['defaultDueDays'] as num?)?.toInt(),
      restricted: json['restricted'] == true,
      highlight: json['highlight'] == true,
      defaultUnitIds: (json['defaultUnitIds'] as List?)?.map((e) => e.toString()).toList() ?? const [],
      abbreviation: _nonEmpty(json['abbreviation']),
      numberFormat: _nonEmpty(json['numberFormat']),
      inUse: json['inUse'] == true,
    );
  }
}

String? _nonEmpty(dynamic value) {
  final text = value?.toString().trim() ?? '';
  return text.isEmpty ? null : text;
}

/// Bước trong quy trình
class WorkflowStepModel {
  final String key;
  final String name;
  final String? type;
  final Map<String, dynamic>? approver;
  final bool directs;
  final List<dynamic>? units;
  final bool lockUnits;
  final Map<String, dynamic>? condition;
  /// Dữ liệu gốc của bước (mode, rejectTo, dueDays...), giữ nguyên khi lưu lại cả quy trình.
  final Map<String, dynamic> raw;

  const WorkflowStepModel({
    required this.key,
    required this.name,
    this.type,
    this.approver,
    this.directs = false,
    this.units,
    this.lockUnits = false,
    this.condition,
    this.raw = const {},
  });

  factory WorkflowStepModel.fromJson(Map<String, dynamic> json) {
    return WorkflowStepModel(
      raw: Map<String, dynamic>.from(json),
      key: json['key']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      type: json['type']?.toString(),
      approver: json['approver'] is Map<String, dynamic> ? json['approver'] as Map<String, dynamic> : null,
      directs: json['directs'] == true,
      units: json['units'] is List ? json['units'] as List : null,
      lockUnits: json['lockUnits'] == true,
      condition: json['condition'] is Map<String, dynamic> ? json['condition'] as Map<String, dynamic> : null,
    );
  }

  String formatSubtitle(CorrespondenceDirectory directory) {
    if (type == 'process') {
      if (units == null || units!.isEmpty) {
        return 'correspondence.model.step_subtitle.process_chosen_by_previous'.tr();
      }
      final names = units!.map((u) {
        if (u is Map) {
          final uid = u['unitId']?.toString();
          final found = directory.units.where((unit) => unit.id == uid).firstOrNull;
          return found?.name ?? 'correspondence.model.step_subtitle.unit_fallback'.tr();
        }
        return 'correspondence.model.step_subtitle.unit_fallback'.tr();
      }).join(', ');
      return (lockUnits ? 'correspondence.model.step_subtitle.process_always' : 'correspondence.model.step_subtitle.process_preset').tr(args: {'units': names});
    }

    if (approver != null) {
      final ruleType = approver!['type']?.toString();
      String who = '';
      if (ruleType == 'users') {
        final userIds = approver!['userIds'] as List? ?? [];
        who = userIds.map((uid) {
          final p = directory.people.where((person) => person.userId == uid).firstOrNull;
          return p?.name ?? 'correspondence.model.step_subtitle.user_fallback'.tr();
        }).join(', ');
      } else if (ruleType == 'positions') {
        final posIds = approver!['positionIds'] as List? ?? [];
        who = posIds.map((pid) {
          final pos = directory.positions.where((p) => p.id == pid).firstOrNull;
          if (pos == null) return 'correspondence.model.step_subtitle.position_fallback'.tr();
          return '${pos.name}${pos.holderNames.isNotEmpty ? " (${pos.holderNames.join(', ')})" : ""}';
        }).join(', ');
      } else if (ruleType == 'unit_heads') {
        final unitIds = approver!['unitIds'] as List? ?? [];
        final uNames = unitIds.map((uid) {
          final u = directory.units.where((unit) => unit.id == uid).firstOrNull;
          return u?.name ?? 'correspondence.model.step_subtitle.org_unit_fallback'.tr();
        }).join(', ');
        who = 'correspondence.model.step_subtitle.unit_heads'.tr(args: {'units': uNames});
      } else if (ruleType == 'choose') {
        final pool = approver!['pool']?.toString();
        who = (pool == "leaders" ? 'correspondence.model.step_subtitle.choose_leaders' : pool == "positions" ? 'correspondence.model.step_subtitle.choose_positions' : 'correspondence.model.step_subtitle.choose_units').tr();
      } else {
        who = 'correspondence.model.step_subtitle.leader_approve'.tr();
      }

      return (directs ? 'correspondence.model.step_subtitle.approver_directs' : 'correspondence.model.step_subtitle.approver').tr(args: {'who': who});
    }

    return 'correspondence.model.step_subtitle.clerk'.tr();
  }
}

/// Quy trình duyệt công văn
class WorkflowModel {
  final String id;
  final String name;
  final String? description;
  final String direction;
  final bool isActive;
  final bool isDefault;
  final String? startName;
  final String? endName;
  final List<WorkflowStepModel> steps;
  /// Điều kiện áp dụng cả quy trình (loại văn bản, độ khẩn, độ mật): `kinds`, `urgency`, `confidentiality`.
  final Map<String, dynamic>? conditions;
  final bool autoStart;
  final bool autoEnd;
  /// Ô cuối cấp số hồ sơ, lưu trữ (mặc định có).
  final bool archive;
  /// Dữ liệu gốc (endActor...), giữ nguyên khi lưu lại.
  final Map<String, dynamic> raw;

  const WorkflowModel({
    required this.id,
    required this.name,
    this.description,
    required this.direction,
    this.isActive = true,
    this.isDefault = false,
    this.startName,
    this.endName,
    this.steps = const [],
    this.conditions,
    this.autoStart = false,
    this.autoEnd = false,
    this.archive = true,
    this.raw = const {},
  });

  factory WorkflowModel.fromJson(Map<String, dynamic> json) {
    final rawSteps = json['steps'] as List? ?? [];
    return WorkflowModel(
      raw: Map<String, dynamic>.from(json),
      conditions: json['conditions'] is Map ? Map<String, dynamic>.from(json['conditions'] as Map) : null,
      autoStart: json['autoStart'] == true,
      autoEnd: json['autoEnd'] == true,
      archive: json['archive'] != false,
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      description: json['description']?.toString(),
      direction: json['direction']?.toString() ?? 'outgoing',
      isActive: json['isActive'] != false,
      isDefault: json['isDefault'] == true,
      startName: json['startName']?.toString(),
      endName: json['endName']?.toString(),
      steps: rawSteps
          .whereType<Map<String, dynamic>>()
          .map((e) => WorkflowStepModel.fromJson(e))
          .toList(),
    );
  }
}

/// Sổ đăng ký văn thư
class RegisterBookModel {
  final String id;
  final String name;
  final String direction;
  final bool confidential;
  final bool isActive;
  /// Mẫu số, bắt buộc có `{so}`.
  final String numberFormat;
  /// Chỉ nhận các loại văn bản này (mã loại); trống là mọi loại.
  final List<String> letterTypes;
  final bool isDefault;
  final int sortOrder;
  final int issuedThisYear;
  final bool inUse;

  const RegisterBookModel({
    required this.id,
    required this.name,
    this.direction = 'incoming',
    this.confidential = false,
    this.isActive = true,
    this.numberFormat = '{so}/{nam}',
    this.letterTypes = const [],
    this.isDefault = false,
    this.sortOrder = 0,
    this.issuedThisYear = 0,
    this.inUse = false,
  });

  factory RegisterBookModel.fromJson(Map<String, dynamic> json) {
    return RegisterBookModel(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      direction: json['direction']?.toString() ?? 'incoming',
      confidential: json['confidential'] == true,
      isActive: json['isActive'] != false,
      numberFormat: json['numberFormat']?.toString() ?? '{so}/{nam}',
      letterTypes: (json['letterTypes'] as List?)?.map((e) => e.toString()).toList() ?? const [],
      isDefault: json['isDefault'] == true,
      sortOrder: (json['sortOrder'] as num?)?.toInt() ?? 0,
      issuedThisYear: (json['issuedThisYear'] as num?)?.toInt() ?? 0,
      inUse: json['inUse'] == true,
    );
  }
}

/// Ủy quyền duyệt: trong khoảng ngày, người được ủy quyền làm được các bước duyệt.
class CorrespondenceDelegation {
  final String fromUserId;
  final String toUserId;
  final String fromDate;
  final String toDate;
  final String? note;

  const CorrespondenceDelegation({
    this.fromUserId = '',
    this.toUserId = '',
    required this.fromDate,
    required this.toDate,
    this.note,
  });

  factory CorrespondenceDelegation.fromJson(Map<String, dynamic> json) => CorrespondenceDelegation(
        fromUserId: json['fromUserId']?.toString() ?? '',
        toUserId: json['toUserId']?.toString() ?? '',
        fromDate: json['fromDate']?.toString() ?? '',
        toDate: json['toDate']?.toString() ?? '',
        note: _nonEmpty(json['note']),
      );

  CorrespondenceDelegation copyWith({String? fromUserId, String? toUserId, String? fromDate, String? toDate}) =>
      CorrespondenceDelegation(
        fromUserId: fromUserId ?? this.fromUserId,
        toUserId: toUserId ?? this.toUserId,
        fromDate: fromDate ?? this.fromDate,
        toDate: toDate ?? this.toDate,
        note: note,
      );

  Map<String, dynamic> toJson() => {
        'fromUserId': fromUserId,
        'toUserId': toUserId,
        'fromDate': fromDate,
        'toDate': toDate,
        if (note != null) 'note': note,
      };
}

/// Cấu hình sổ văn thư (`settings` của `GET /config`).
class CorrespondenceSettings {
  final String incomingSuffix;
  final String outgoingSuffix;
  final String archivePrefix;
  final int defaultDueDays;
  /// `all`: cả phòng ban cùng nhận; `handler`: phải chọn một người xử lý cho mỗi phòng.
  final String dispatchMode;
  final List<String> clerkUserIds;
  final List<CorrespondenceDelegation> delegations;
  final String orgCode;
  final List<({String unitId, String code})> unitCodes;

  const CorrespondenceSettings({
    this.incomingSuffix = 'CVĐ',
    this.outgoingSuffix = 'CV',
    this.archivePrefix = 'HS',
    this.defaultDueDays = 7,
    this.dispatchMode = 'all',
    this.clerkUserIds = const [],
    this.delegations = const [],
    this.orgCode = '',
    this.unitCodes = const [],
  });

  factory CorrespondenceSettings.fromJson(Map<String, dynamic> json) => CorrespondenceSettings(
        incomingSuffix: json['incomingSuffix']?.toString() ?? 'CVĐ',
        outgoingSuffix: json['outgoingSuffix']?.toString() ?? 'CV',
        archivePrefix: json['archivePrefix']?.toString() ?? 'HS',
        defaultDueDays: (json['defaultDueDays'] as num?)?.toInt() ?? 7,
        dispatchMode: json['dispatchMode']?.toString() == 'handler' ? 'handler' : 'all',
        clerkUserIds: (json['clerkUserIds'] as List?)?.map((e) => e.toString()).toList() ?? const [],
        delegations: (json['delegations'] as List?)
                ?.whereType<Map>()
                .map((e) => CorrespondenceDelegation.fromJson(Map<String, dynamic>.from(e)))
                .toList() ??
            const [],
        orgCode: json['orgCode']?.toString() ?? '',
        unitCodes: (json['unitCodes'] as List?)
                ?.whereType<Map>()
                .map((e) => (unitId: (e['unitId'] ?? '').toString(), code: (e['code'] ?? '').toString()))
                .toList() ??
            const [],
      );

  /// Thân `PUT /settings` (web `saveSettings`): đủ mọi trường, ký hiệu đã cắt khoảng trắng, bỏ dòng ký hiệu đơn vị trống.
  Map<String, dynamic> toJson() => {
        'incomingSuffix': incomingSuffix,
        'outgoingSuffix': outgoingSuffix,
        'archivePrefix': archivePrefix,
        'defaultDueDays': defaultDueDays,
        'dispatchMode': dispatchMode,
        'clerkUserIds': clerkUserIds,
        'delegations': delegations.map((d) => d.toJson()).toList(),
        'orgCode': orgCode.trim(),
        'unitCodes': [
          for (final u in unitCodes)
            if (u.unitId.isNotEmpty && u.code.trim().isNotEmpty) {'unitId': u.unitId, 'code': u.code.trim()},
        ],
      };

  CorrespondenceSettings copyWith({
    String? incomingSuffix,
    String? outgoingSuffix,
    String? archivePrefix,
    int? defaultDueDays,
    String? dispatchMode,
    List<String>? clerkUserIds,
    List<CorrespondenceDelegation>? delegations,
    String? orgCode,
    List<({String unitId, String code})>? unitCodes,
  }) =>
      CorrespondenceSettings(
        incomingSuffix: incomingSuffix ?? this.incomingSuffix,
        outgoingSuffix: outgoingSuffix ?? this.outgoingSuffix,
        archivePrefix: archivePrefix ?? this.archivePrefix,
        defaultDueDays: defaultDueDays ?? this.defaultDueDays,
        dispatchMode: dispatchMode ?? this.dispatchMode,
        clerkUserIds: clerkUserIds ?? this.clerkUserIds,
        delegations: delegations ?? this.delegations,
        orgCode: orgCode ?? this.orgCode,
        unitCodes: unitCodes ?? this.unitCodes,
      );
}

/// Cấu hình văn thư
class CorrespondenceConfig {
  final List<CatalogItem> catalog;
  final List<WorkflowModel> workflows;
  final List<RegisterBookModel> books;
  final CorrespondenceSettings settings;

  /// Cấu hình sau khi thêm nhanh một mục danh mục (nút "+" lúc nhập) để màn hình có ngay mục mới.
  CorrespondenceConfig withCatalogItem(CatalogItem item) {
    if (catalog.any((c) => c.id == item.id)) return this;
    return CorrespondenceConfig(catalog: [...catalog, item], workflows: workflows, books: books, settings: settings);
  }

  const CorrespondenceConfig({
    this.catalog = const [],
    this.workflows = const [],
    this.books = const [],
    this.settings = const CorrespondenceSettings(),
  });

  factory CorrespondenceConfig.fromJson(Map<String, dynamic> json) {
    final rawCatalog = json['catalog'] as List? ?? [];
    final rawWorkflows = json['workflows'] as List? ?? [];
    final rawBooks = json['books'] as List? ?? json['registers'] as List? ?? [];

    return CorrespondenceConfig(
      settings: json['settings'] is Map
          ? CorrespondenceSettings.fromJson(Map<String, dynamic>.from(json['settings'] as Map))
          : const CorrespondenceSettings(),
      catalog: rawCatalog
          .whereType<Map<String, dynamic>>()
          .map((e) => CatalogItem.fromJson(e))
          .toList(),
      workflows: rawWorkflows
          .whereType<Map<String, dynamic>>()
          .map((e) => WorkflowModel.fromJson(e))
          .toList(),
      books: rawBooks
          .whereType<Map<String, dynamic>>()
          .map((e) => RegisterBookModel.fromJson(e))
          .toList(),
    );
  }
}

/// Nhân sự thành viên trong phòng ban của sơ đồ tổ chức
