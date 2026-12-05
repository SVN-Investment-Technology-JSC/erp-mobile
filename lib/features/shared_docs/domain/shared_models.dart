// Mô hình Tài liệu công ty (phân hệ Hệ dùng chung) — khớp `contracts-shared` và `features/shared` của web.

String? _s(dynamic v) {
  final s = v?.toString();
  return s == null || s.isEmpty ? null : s;
}

DateTime? _d(dynamic v) => DateTime.tryParse(v?.toString() ?? '')?.toLocal();

/// Vai trò trên một thư mục: xem < sửa < quản lý.
const sharedFolderRoles = ['viewer', 'editor', 'manager'];

String sharedRoleLabel(String? role) => switch (role) {
      'viewer' => 'Xem',
      'editor' => 'Sửa',
      'manager' => 'Quản lý',
      _ => '—',
    };

bool roleAtLeast(String? role, String minimum) =>
    role != null && sharedFolderRoles.indexOf(role) >= sharedFolderRoles.indexOf(minimum);

const sharedDocumentKinds = <String, String>{
  'contract': 'Hợp đồng',
  'decision': 'Quyết định',
  'official_letter': 'Công văn',
  'notice': 'Thông báo',
  'minutes': 'Biên bản',
  'report': 'Báo cáo',
  'regulation': 'Quy chế, quy định',
  'procedure': 'Quy trình',
  'form': 'Biểu mẫu',
  'certificate': 'Chứng chỉ',
  'other': 'Khác',
};

const sharedConfidentialityLabels = <String, String>{
  'internal': 'Nội bộ',
  'restricted': 'Hạn chế',
  'confidential': 'Mật',
};

const sharedAccessActionLabels = <String, String>{
  'view': 'xem',
  'download': 'tải xuống',
  'upload': 'tải lên',
  'update': 'sửa thông tin',
  'move': 'chuyển thư mục',
  'lock': 'khoá',
  'unlock': 'mở khoá',
  'archive': 'lưu trữ',
  'restore': 'khôi phục',
  'delete': 'xoá',
};

/// Quyền của người dùng trong phân hệ (`GET /status` → `capabilities`).
class SharedCapabilities {
  final bool isTenantAdmin;
  final bool canManage;
  final bool canWriteDocuments;
  final bool canDeleteDocuments;
  final bool canPurgeTrash;
  final bool canShareFolders;
  final bool canDownloadDocuments;

  const SharedCapabilities({
    this.isTenantAdmin = false,
    this.canManage = false,
    this.canWriteDocuments = false,
    this.canDeleteDocuments = false,
    this.canPurgeTrash = false,
    this.canShareFolders = false,
    this.canDownloadDocuments = false,
  });

  static const none = SharedCapabilities();

  factory SharedCapabilities.fromJson(Map<String, dynamic> j) => SharedCapabilities(
        isTenantAdmin: j['isTenantAdmin'] == true,
        canManage: j['canManage'] == true,
        canWriteDocuments: j['canWriteDocuments'] == true,
        canDeleteDocuments: j['canDeleteDocuments'] == true,
        canPurgeTrash: j['canPurgeTrash'] == true,
        canShareFolders: j['canShareFolders'] == true,
        canDownloadDocuments: j['canDownloadDocuments'] == true,
      );

  /// Quyền theo thư mục (web `rightsOf`): quyền phân hệ là trần, vai trò thư mục quyết định thêm.
  FolderRights rightsOf(String? role) {
    final keeper = isTenantAdmin || canManage;
    final editor = keeper || roleAtLeast(role, 'editor');
    return FolderRights(
      download: isTenantAdmin || canDownloadDocuments,
      write: editor && (canWriteDocuments || canManage),
      manage: canManage,
      remove: editor && (canDeleteDocuments || isTenantAdmin),
      purge: isTenantAdmin || (canDeleteDocuments && canManage && canPurgeTrash),
      share: isTenantAdmin || (canShareFolders && (canManage || role == 'manager')),
      unlockOthers: keeper || role == 'manager',
    );
  }
}

class FolderRights {
  final bool download;
  final bool write;
  final bool manage;
  final bool remove;
  final bool purge;
  final bool share;
  final bool unlockOthers;
  const FolderRights({
    required this.download,
    required this.write,
    required this.manage,
    required this.remove,
    required this.purge,
    required this.share,
    required this.unlockOthers,
  });
}

class SharedFolder {
  final String id;
  final String? parentId;
  final String name;
  final int depth;
  final String? note;
  final String? docKind;
  final String? docNumber;
  final String? partner;
  final String? issuedOn;
  final String? effectiveTo;
  final int documentCount;
  final int totalDocumentCount;
  final int totalBytes;
  final String? access;
  final String? systemModule;
  final String? folderPath;

  const SharedFolder({
    required this.id,
    required this.name,
    this.parentId,
    this.depth = 0,
    this.note,
    this.docKind,
    this.docNumber,
    this.partner,
    this.issuedOn,
    this.effectiveTo,
    this.documentCount = 0,
    this.totalDocumentCount = 0,
    this.totalBytes = 0,
    this.access,
    this.systemModule,
    this.folderPath,
  });

  factory SharedFolder.fromJson(Map<String, dynamic> j) => SharedFolder(
        id: j['id']?.toString() ?? '',
        parentId: _s(j['parentId']),
        name: j['name']?.toString() ?? '',
        depth: (j['depth'] as num?)?.toInt() ?? 0,
        note: _s(j['note']),
        docKind: _s(j['docKind']),
        docNumber: _s(j['docNumber']),
        partner: _s(j['partner']),
        issuedOn: _s(j['issuedOn']),
        effectiveTo: _s(j['effectiveTo']),
        documentCount: (j['documentCount'] as num?)?.toInt() ?? 0,
        totalDocumentCount: (j['totalDocumentCount'] as num?)?.toInt() ?? 0,
        totalBytes: (j['totalBytes'] as num?)?.toInt() ?? 0,
        access: _s(j['access']),
        systemModule: _s(j['systemModule']),
        folderPath: _s(j['folderPath']),
      );
}

class SharedVersion {
  final String id;
  final int versionNo;
  final String fileName;
  final String contentType;
  final int? sizeBytes;
  final String? changeNote;
  final String? uploadedByName;
  final DateTime? createdAt;

  const SharedVersion({
    required this.id,
    required this.versionNo,
    required this.fileName,
    required this.contentType,
    this.sizeBytes,
    this.changeNote,
    this.uploadedByName,
    this.createdAt,
  });

  /// Chưa tải lên xong: không ai tải xuống được.
  bool get incomplete => sizeBytes == null;

  factory SharedVersion.fromJson(Map<String, dynamic> j) => SharedVersion(
        id: j['id']?.toString() ?? '',
        versionNo: (j['versionNo'] as num?)?.toInt() ?? 0,
        fileName: j['fileName']?.toString() ?? '',
        contentType: j['contentType']?.toString() ?? 'application/octet-stream',
        sizeBytes: (j['sizeBytes'] as num?)?.toInt(),
        changeNote: _s(j['changeNote']),
        uploadedByName: _s(j['uploadedByName']),
        createdAt: _d(j['createdAt']),
      );
}

class SharedAccessEntry {
  final String action;
  final int? versionNo;
  final String? userName;
  final DateTime? createdAt;
  const SharedAccessEntry(this.action, this.versionNo, this.userName, this.createdAt);

  factory SharedAccessEntry.fromJson(Map<String, dynamic> j) => SharedAccessEntry(
        j['action']?.toString() ?? '',
        (j['versionNo'] as num?)?.toInt(),
        _s(j['userName']),
        _d(j['createdAt']),
      );
}

class SharedDocument {
  final String id;
  final String folderId;
  final String name;
  final String? description;
  final String confidentiality;
  final List<String> tags;
  final String? sourceLabel;
  final String? currentVersionId;
  final String status;
  final String? lockedByUserId;
  final String? docKind;
  final String? docNumber;
  final String? partner;
  final String? issuedOn;
  final String? effectiveFrom;
  final String? effectiveTo;
  final String? createdByName;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final SharedVersion? currentVersion;
  final int versionCount;
  final String folderPath;
  final List<SharedVersion> versions;
  final List<SharedAccessEntry> accessLog;

  const SharedDocument({
    required this.id,
    required this.folderId,
    required this.name,
    required this.confidentiality,
    required this.status,
    this.description,
    this.tags = const [],
    this.sourceLabel,
    this.currentVersionId,
    this.lockedByUserId,
    this.docKind,
    this.docNumber,
    this.partner,
    this.issuedOn,
    this.effectiveFrom,
    this.effectiveTo,
    this.createdByName,
    this.createdAt,
    this.updatedAt,
    this.currentVersion,
    this.versionCount = 0,
    this.folderPath = '',
    this.versions = const [],
    this.accessLog = const [],
  });

  bool get archived => status == 'archived';

  factory SharedDocument.fromJson(Map<String, dynamic> j) {
    final cv = j['currentVersion'];
    return SharedDocument(
      id: j['id']?.toString() ?? '',
      folderId: j['folderId']?.toString() ?? '',
      name: j['name']?.toString() ?? '',
      description: _s(j['description']),
      confidentiality: _s(j['confidentiality']) ?? 'internal',
      tags: [for (final t in (j['tags'] as List? ?? const [])) t.toString()],
      sourceLabel: _s(j['sourceLabel']),
      currentVersionId: _s(j['currentVersionId']),
      status: _s(j['status']) ?? 'active',
      lockedByUserId: _s(j['lockedByUserId']),
      docKind: _s(j['docKind']),
      docNumber: _s(j['docNumber']),
      partner: _s(j['partner']),
      issuedOn: _s(j['issuedOn']),
      effectiveFrom: _s(j['effectiveFrom']),
      effectiveTo: _s(j['effectiveTo']),
      createdByName: _s(j['createdByName']),
      createdAt: _d(j['createdAt']),
      updatedAt: _d(j['updatedAt']),
      currentVersion: cv is Map ? SharedVersion.fromJson(Map<String, dynamic>.from(cv)) : null,
      versionCount: (j['versionCount'] as num?)?.toInt() ?? 0,
      folderPath: j['folderPath']?.toString() ?? '',
      versions: [
        for (final v in (j['versions'] as List? ?? const []))
          if (v is Map) SharedVersion.fromJson(Map<String, dynamic>.from(v)),
      ],
      accessLog: [
        for (final a in (j['accessLog'] as List? ?? const []))
          if (a is Map) SharedAccessEntry.fromJson(Map<String, dynamic>.from(a)),
      ],
    );
  }
}

class SharedTrashItem {
  final String kind; // folder | document
  final String id;
  final String name;
  final String location;
  final bool locationAvailable;
  final int documentCount;
  final int folderCount;
  final int totalBytes;
  final DateTime? deletedAt;
  final String? deletedByName;

  const SharedTrashItem({
    required this.kind,
    required this.id,
    required this.name,
    required this.location,
    required this.locationAvailable,
    required this.documentCount,
    required this.folderCount,
    required this.totalBytes,
    this.deletedAt,
    this.deletedByName,
  });

  bool get isFolder => kind == 'folder';

  /// Đường REST: `/trash/folders/:id` hoặc `/trash/documents/:id`.
  String get path => isFolder ? 'folders' : 'documents';

  factory SharedTrashItem.fromJson(Map<String, dynamic> j) => SharedTrashItem(
        kind: j['kind']?.toString() ?? 'document',
        id: j['id']?.toString() ?? '',
        name: j['name']?.toString() ?? '',
        location: j['location']?.toString() ?? '',
        locationAvailable: j['locationAvailable'] != false,
        documentCount: (j['documentCount'] as num?)?.toInt() ?? 0,
        folderCount: (j['folderCount'] as num?)?.toInt() ?? 0,
        totalBytes: (j['totalBytes'] as num?)?.toInt() ?? 0,
        deletedAt: _d(j['deletedAt']),
        deletedByName: _s(j['deletedByName']),
      );
}

class SharedDownloadTicket {
  final String url;
  final String fileName;
  final String contentType;
  const SharedDownloadTicket(this.url, this.fileName, this.contentType);

  factory SharedDownloadTicket.fromJson(Map<String, dynamic> j) =>
      SharedDownloadTicket(j['downloadUrl']?.toString() ?? '', j['fileName']?.toString() ?? '', j['contentType']?.toString() ?? '');
}

class SharedStorageUsage {
  final int quotaBytes;
  final int usedBytes;
  final double usedPercent;
  const SharedStorageUsage(this.quotaBytes, this.usedBytes, this.usedPercent);

  factory SharedStorageUsage.fromJson(Map<String, dynamic> j) => SharedStorageUsage(
        (j['quotaBytes'] as num?)?.toInt() ?? 0,
        (j['usedBytes'] as num?)?.toInt() ?? 0,
        (j['usedPercent'] as num?)?.toDouble() ?? 0,
      );
}

// ---------------------------------------------------------------- Hàm thuần

/// Thư mục con trực tiếp. Ở gốc có cả thư mục mà thư mục cha không hiện với người xem (web `childrenOf`).
List<SharedFolder> childrenOf(List<SharedFolder> folders, String? parentId) {
  if (parentId != null) return folders.where((f) => f.parentId == parentId).toList();
  final ids = {for (final f in folders) f.id};
  return folders.where((f) => f.parentId == null || !ids.contains(f.parentId)).toList();
}

/// Chuỗi tổ tiên từ gốc tới thư mục (gồm cả nó), chặn vòng lặp (web `ancestry`).
List<SharedFolder> ancestry(List<SharedFolder> folders, String? folderId) {
  final byId = {for (final f in folders) f.id: f};
  final chain = <SharedFolder>[];
  var current = folderId == null ? null : byId[folderId];
  while (current != null && !chain.contains(current)) {
    chain.insert(0, current);
    current = current.parentId == null ? null : byId[current.parentId];
  }
  return chain;
}

/// Thư mục và mọi thư mục con cháu — không chọn làm chỗ chuyển tới của chính nó.
Set<String> branchIds(List<SharedFolder> folders, String folderId) {
  final ids = {folderId};
  var grew = true;
  while (grew) {
    grew = false;
    for (final f in folders) {
      if (f.parentId != null && ids.contains(f.parentId) && !ids.contains(f.id)) {
        ids.add(f.id);
        grew = true;
      }
    }
  }
  return ids;
}

/// "3. HỢP ĐỒNG / HỒ SƠ 2026 / …"
String folderLabel(List<SharedFolder> folders, String folderId) => ancestry(folders, folderId).map((f) => f.name).join(' / ');

/// Số ngày từ [today] tới `YYYY-MM-DD`; âm là đã qua.
int? daysUntil(String? value, DateTime today) {
  if (value == null) return null;
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(value);
  if (m == null) return null;
  final target = DateTime.utc(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
  final base = DateTime.utc(today.year, today.month, today.day);
  return target.difference(base).inDays;
}

/// Mức cảnh báo hiệu lực: đã hết, sắp hết trong 60 ngày, hoặc bình thường (web `expiryTone`).
String expiryTone(String? value, DateTime today) {
  final days = daysUntil(value, today);
  if (days == null) return 'normal';
  if (days < 0) return 'expired';
  return days <= 60 ? 'soon' : 'normal';
}

String formatSharedDate(String? value) {
  if (value == null || value.isEmpty) return '';
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(value);
  return m == null ? value : '${m[3]}/${m[2]}/${m[1]}';
}

String formatSharedDateTime(DateTime? d) {
  if (d == null) return '';
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.day)}/${two(d.month)}/${d.year} ${two(d.hour)}:${two(d.minute)}';
}

String formatBytes(num bytes) {
  if (bytes.isNaN || bytes <= 0) return '0 B';
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var value = bytes.toDouble();
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  final digits = value >= 100 || unit == 0 ? 0 : 1;
  var text = value.toStringAsFixed(digits);
  if (text.contains('.')) text = text.replaceFirst(RegExp(r'\.?0+$'), '');
  return '${text.replaceAll('.', ',')} ${units[unit]}';
}

/// Ô viết tắt loại tệp cạnh tên tài liệu (web `fileBadge`).
String fileBadge(String? contentType, [String fileName = '']) {
  final type = contentType ?? '';
  final ext = fileName.contains('.') ? fileName.split('.').last.toLowerCase() : '';
  if (type == 'application/pdf' || ext == 'pdf') return 'PDF';
  if (type.contains('word') || const ['doc', 'docx', 'rtf'].contains(ext) || type == 'application/rtf') return 'DOC';
  if (type.contains('excel') || type.contains('spreadsheet') || const ['xls', 'xlsx', 'csv'].contains(ext) || type == 'text/csv') return 'XLS';
  if (type.contains('powerpoint') || type.contains('presentation') || const ['ppt', 'pptx'].contains(ext)) return 'PPT';
  if (type.startsWith('image/vnd.dwg') || type == 'application/acad' || ext == 'dwg') return 'DWG';
  if (type.startsWith('image/')) return 'IMG';
  if (type.contains('zip') || type.contains('rar') || const ['zip', 'rar'].contains(ext)) return 'ZIP';
  if (type == 'text/plain' || ext == 'txt') return 'TXT';
  return 'TỆP';
}

/// Tên tài liệu gợi ý từ tên tệp: bỏ phần mở rộng.
String nameFromFile(String fileName) {
  final dot = fileName.lastIndexOf('.');
  return (dot > 0 ? fileName.substring(0, dot) : fileName).trim();
}

/// "220kV, thí nghiệm" → danh sách gọn, không trùng (không phân biệt hoa thường).
List<String> parseTags(String value) {
  final tags = <String>[];
  for (final raw in value.split(',')) {
    final t = raw.trim();
    if (t.isNotEmpty && !tags.any((e) => e.toLowerCase() == t.toLowerCase())) tags.add(t);
  }
  return tags;
}

/// Kiểu tệp gửi lên máy chủ: đoán theo đuôi khi không rõ; không đoán được thì là tệp nhị phân (web `contentTypeOf`).
String sharedContentTypeOf(String fileName, [String? declared]) {
  final type = (declared ?? '').split(';').first.trim();
  if (type.isNotEmpty && RegExp(r'^[a-z0-9][a-z0-9!#$&^_.+-]*/[a-z0-9][a-z0-9!#$&^_.+-]*$', caseSensitive: false).hasMatch(type)) {
    return type;
  }
  final ext = fileName.contains('.') ? fileName.split('.').last.toLowerCase() : '';
  const byExt = {
    'pdf': 'application/pdf',
    'doc': 'application/msword',
    'docx': 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'xls': 'application/vnd.ms-excel',
    'xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    'ppt': 'application/vnd.ms-powerpoint',
    'pptx': 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
    'rtf': 'application/rtf',
    'zip': 'application/zip',
    'rar': 'application/vnd.rar',
    'dwg': 'image/vnd.dwg',
    'csv': 'text/csv',
    'txt': 'text/plain',
    'jpg': 'image/jpeg',
    'jpeg': 'image/jpeg',
    'png': 'image/png',
    'gif': 'image/gif',
    'webp': 'image/webp',
  };
  return byExt[ext] ?? 'application/octet-stream';
}

/// Một tệp tối đa 200 MB (web `SHARED_DOCUMENT_MAX_BYTES`).
const int sharedDocumentMaxBytes = 200 * 1024 * 1024;

/// Mã thư mục trong liên kết `/modules/shared#library/<id>` (đường mở của Trợ lý); không có thì null.
String? sharedFolderIdOfLink(String link) {
  final m = RegExp(r'#library/([^/?#]+)').firstMatch(link);
  if (m == null) return null;
  try {
    return Uri.decodeComponent(m.group(1)!);
  } catch (_) {
    return m.group(1);
  }
}
