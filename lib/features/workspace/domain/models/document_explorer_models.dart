import '../../data/models/workspace_models.dart';

/// Logic thuần của màn Tài liệu theo dự án (web `DocumentBrowsePage`, `DocumentFolderNode`, ...):
/// dựng query, ghép trang, tên nhóm dự án, quyết định dùng API mới hay đường cũ, duyệt cục bộ khi máy chủ cũ.

/// Kích thước trang trên mobile: đủ lấp màn hình, không nặng máy.
const int kDocumentPageSize = 30;

/// Trần của máy chủ (web `DOCUMENT_PAGE_SIZE_MAX`).
const int kDocumentPageSizeMax = 200;

/// "MÃ · Tên dự án" như máy chủ nối cho nhóm dự án.
String projectGroupLabel(String? code, String? name) {
  final c = (code ?? '').trim();
  final n = (name ?? '').trim();
  if (c.isNotEmpty && n.isNotEmpty) return '$c · $n';
  return n.isNotEmpty ? n : c;
}

enum DocNodeKind { folder, project }

/// Một nút của cây/danh sách thư mục: thư mục, hoặc nhóm theo dự án (web `DocumentFolderNode`).
class DocFolderNode {
  final DocNodeKind kind;
  final String id;
  final String name;
  final String? projectId;
  final String? projectCode;
  final String? projectName;
  final String? parentId;
  final int depth;
  final int childCount;
  final int documentCount;

  /// Nhóm dự án chỉ có đúng một thư mục cấp dự án: mở thẳng thư mục đó.
  final String? onlyFolderId;

  const DocFolderNode({
    required this.kind,
    required this.id,
    required this.name,
    this.projectId,
    this.projectCode,
    this.projectName,
    this.parentId,
    this.depth = 0,
    this.childCount = 0,
    this.documentCount = 0,
    this.onlyFolderId,
  });

  bool get isProject => kind == DocNodeKind.project;

  factory DocFolderNode.fromJson(Map<String, dynamic> json) {
    String? opt(String key) {
      final v = json[key]?.toString();
      return v == null || v.isEmpty ? null : v;
    }

    final kind = json['kind'] == 'project' ? DocNodeKind.project : DocNodeKind.folder;
    final code = opt('projectCode');
    final pName = opt('projectName');
    var name = json['name']?.toString() ?? '';
    // Máy chủ cũ/thiếu tên: dựng lại "MÃ · Tên" từ mã và tên dự án.
    if (kind == DocNodeKind.project && name.trim().isEmpty) name = projectGroupLabel(code, pName);
    return DocFolderNode(
      kind: kind,
      id: json['id']?.toString() ?? '',
      name: name,
      projectId: opt('projectId') ?? (kind == DocNodeKind.project ? json['id']?.toString() : null),
      projectCode: code,
      projectName: pName,
      parentId: opt('parentId'),
      depth: (json['depth'] as num?)?.toInt() ?? 0,
      childCount: (json['childCount'] as num?)?.toInt() ?? 0,
      documentCount: (json['documentCount'] as num?)?.toInt() ?? 0,
      onlyFolderId: opt('onlyFolderId'),
    );
  }

  /// Vị trí sẽ mở khi bấm vào nút: nhóm chỉ có một thư mục thì vào thẳng thư mục đó.
  DocLocation get target {
    if (kind == DocNodeKind.project) {
      final only = onlyFolderId;
      if (only != null && only.isNotEmpty) return DocLocation.folder(only);
      return DocLocation.project(projectId ?? id);
    }
    return DocLocation.folder(id);
  }
}

/// Một trang con của một nhánh cây (`GET /folders/tree`).
class DocFolderNodePage {
  final List<DocFolderNode> items;
  final int total;
  final int offset;
  final int limit;
  const DocFolderNodePage({required this.items, required this.total, required this.offset, required this.limit});

  bool get hasMore => offset + items.length < total;

  factory DocFolderNodePage.fromJson(Map<String, dynamic> json) {
    final items = _maps(json['items']).map(DocFolderNode.fromJson).toList();
    return DocFolderNodePage(
      items: items,
      total: (json['total'] as num?)?.toInt() ?? items.length,
      offset: (json['offset'] as num?)?.toInt() ?? 0,
      limit: (json['limit'] as num?)?.toInt() ?? items.length,
    );
  }
}

/// Kết quả `GET /folders/search`: thư mục kèm đường dẫn đọc được.
class DocFolderHit {
  final String id;
  final String name;
  final String? projectId;
  final String? parentId;
  final String path;
  const DocFolderHit({required this.id, required this.name, this.projectId, this.parentId, required this.path});

  factory DocFolderHit.fromJson(Map<String, dynamic> json) {
    final name = json['name']?.toString() ?? '';
    final path = json['path']?.toString() ?? '';
    String? opt(String key) {
      final v = json[key]?.toString();
      return v == null || v.isEmpty ? null : v;
    }

    return DocFolderHit(
      id: json['id']?.toString() ?? '',
      name: name,
      projectId: opt('projectId'),
      parentId: opt('parentId'),
      path: path.isEmpty ? name : path,
    );
  }
}

/// Một cấp trên đường dẫn từ gốc tới vị trí đang mở (web `DocumentLocationStep`).
class DocLocationStep {
  final DocNodeKind kind;
  final String id;
  final String name;
  final String? projectId;
  const DocLocationStep({required this.kind, required this.id, required this.name, this.projectId});

  factory DocLocationStep.fromJson(Map<String, dynamic> json) {
    final kind = json['kind'] == 'project' ? DocNodeKind.project : DocNodeKind.folder;
    final pid = json['projectId']?.toString();
    return DocLocationStep(
      kind: kind,
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      projectId: pid == null || pid.isEmpty ? null : pid,
    );
  }

  DocLocation get target =>
      kind == DocNodeKind.project ? DocLocation.project(projectId ?? id) : DocLocation.folder(id);
}

/// Vị trí đang mở: gốc, nhóm dự án, hoặc một thư mục.
class DocLocation {
  final DocNodeKind? kind; // null = gốc
  final String id;
  const DocLocation._(this.kind, this.id);
  static const DocLocation root = DocLocation._(null, '');
  factory DocLocation.project(String id) => DocLocation._(DocNodeKind.project, id);
  factory DocLocation.folder(String id) => DocLocation._(DocNodeKind.folder, id);

  bool get isRoot => kind == null;
  String? get parentId => kind == DocNodeKind.folder ? id : null;
  String? get projectId => kind == DocNodeKind.project ? id : null;

  @override
  bool operator ==(Object other) => other is DocLocation && other.kind == kind && other.id == id;
  @override
  int get hashCode => Object.hash(kind, id);
}

/// Một trang của vị trí đang mở (`GET /documents/browse`): thư mục con rồi tài liệu.
class DocBrowsePage {
  final List<DocFolderNode> folders;
  final List<WorkspaceDocumentItem> documents;
  final int foldersTotal;
  final int documentsTotal;
  final int total;
  final int offset;
  final int limit;
  final List<DocLocationStep> path;

  const DocBrowsePage({
    this.folders = const [],
    this.documents = const [],
    this.foldersTotal = 0,
    this.documentsTotal = 0,
    this.total = 0,
    this.offset = 0,
    this.limit = kDocumentPageSize,
    this.path = const [],
  });

  /// Số dòng đã nạp trên dãy ghép (thư mục + tài liệu); cũng là `offset` của trang kế.
  int get loaded => folders.length + documents.length;
  bool get hasMore => loaded < total;
  bool get isEmpty => total == 0 && loaded == 0;

  factory DocBrowsePage.fromJson(Map<String, dynamic> json) {
    final folders = _maps(json['folders']).map(DocFolderNode.fromJson).toList();
    final docs = _maps(json['documents']).map(WorkspaceDocumentItem.fromJson).toList();
    final foldersTotal = (json['foldersTotal'] as num?)?.toInt() ?? folders.length;
    final documentsTotal = (json['documentsTotal'] as num?)?.toInt() ?? docs.length;
    return DocBrowsePage(
      folders: folders,
      documents: docs,
      foldersTotal: foldersTotal,
      documentsTotal: documentsTotal,
      total: (json['total'] as num?)?.toInt() ?? foldersTotal + documentsTotal,
      offset: (json['offset'] as num?)?.toInt() ?? 0,
      limit: (json['limit'] as num?)?.toInt() ?? kDocumentPageSize,
      path: _maps(json['path']).map(DocLocationStep.fromJson).toList(),
    );
  }

  /// Nối trang kế vào trang đã có (cuộn vô hạn): bỏ dòng trùng id, giữ tổng và đường dẫn mới nhất.
  DocBrowsePage merge(DocBrowsePage next) {
    final seenF = {for (final f in folders) f.id};
    final seenD = {for (final d in documents) d.id};
    return DocBrowsePage(
      folders: [...folders, ...next.folders.where((f) => seenF.add(f.id))],
      documents: [...documents, ...next.documents.where((d) => seenD.add(d.id))],
      foldersTotal: next.foldersTotal,
      documentsTotal: next.documentsTotal,
      total: next.total,
      offset: offset,
      limit: next.limit,
      path: next.path.isNotEmpty ? next.path : path,
    );
  }
}

List<Map<String, dynamic>> _maps(dynamic raw) =>
    raw is List ? raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : const [];

/// Tham số một lần duyệt/tìm (web `browseDocuments`).
class DocBrowseQuery {
  final DocLocation location;

  /// Dự án cố định của tab Tài liệu trong chi tiết dự án; gốc của phạm vi này là chính dự án.
  final String? scopeProjectId;
  final String search;

  /// `pdf | office | image | archive | other`; rỗng = mọi loại.
  final String kind;
  final bool mine;

  /// `updated` | `name`.
  final String sort;

  /// `asc` | `desc`; null = mặc định máy chủ (Tên tăng dần, Cập nhật giảm dần).
  final String? dir;
  final int offset;
  final int limit;

  const DocBrowseQuery({
    this.location = DocLocation.root,
    this.scopeProjectId,
    this.search = '',
    this.kind = '',
    this.mine = false,
    this.sort = 'updated',
    this.dir,
    this.offset = 0,
    this.limit = kDocumentPageSize,
  });

  /// Có tìm/lọc thì máy chủ trả danh sách tài liệu phẳng, không có thư mục con.
  bool get isFlat => search.trim().isNotEmpty || kind.isNotEmpty || mine;

  DocBrowseQuery copyWith({DocLocation? location, String? search, String? kind, bool? mine, String? sort, String? dir, int? offset, int? limit}) =>
      DocBrowseQuery(
        location: location ?? this.location,
        scopeProjectId: scopeProjectId,
        search: search ?? this.search,
        kind: kind ?? this.kind,
        mine: mine ?? this.mine,
        sort: sort ?? this.sort,
        dir: dir ?? this.dir,
        offset: offset ?? this.offset,
        limit: limit ?? this.limit,
      );

  /// Duyệt: `parentId` (thư mục) hoặc `projectId` (nhóm/phạm vi dự án) hoặc gốc. Tìm/lọc: danh sách phẳng, thu hẹp theo
  /// dự án của vị trí (xem [flatProjectId]) thay vì chỉ riêng thư mục đang mở. Chỉ gửi tham số có giá trị.
  Map<String, dynamic> toQuery({List<DocLocationStep> path = const []}) {
    final String? parent;
    final String? project;
    if (isFlat) {
      parent = null;
      project = flatProjectId(path);
    } else {
      parent = location.parentId;
      project = parent != null ? null : (location.projectId ?? scopeProjectId);
    }
    final s = search.trim();
    return {
      'parentId': ?parent,
      'projectId': ?project,
      if (s.isNotEmpty) 'search': s,
      if (kind.isNotEmpty) 'kind': kind,
      if (mine) 'mine': 'true',
      'sort': sort == 'name' ? 'name' : 'updated',
      'dir': ?dir,
      'offset': offset < 0 ? 0 : offset,
      'limit': limit.clamp(1, kDocumentPageSizeMax),
    };
  }

  /// Dự án thu hẹp khi tìm/lọc: phạm vi cố định, nhóm dự án đang mở, hoặc dự án của thư mục đang mở (theo `path`).
  String? flatProjectId(List<DocLocationStep> path) {
    if (scopeProjectId != null && scopeProjectId!.isNotEmpty) return scopeProjectId;
    if (location.projectId != null) return location.projectId;
    for (final step in path) {
      if (step.kind == DocNodeKind.project && (step.projectId ?? '').isNotEmpty) return step.projectId;
    }
    return null;
  }
}

/// Loại lỗi để hiện lời nhắn tiếng Việt, không lặp lại vô hạn.
enum DocErrorKind { noProject, noFolder, noDocument, forbidden, network, generic }

/// Ngoại lệ từ API duyệt tài liệu.
class DocExplorerException implements Exception {
  final int? statusCode;
  final String? code;
  final String? serverMessage;
  const DocExplorerException({this.statusCode, this.code, this.serverMessage});

  DocErrorKind get kind => classifyDocError(statusCode, code);

  @override
  String toString() => 'DocExplorerException($statusCode, $code)';
}

/// 404 `FOLDER_NOT_FOUND`/`DOCUMENT_NOT_FOUND`, 403 `PROJECT_FORBIDDEN` của máy chủ mới.
DocErrorKind classifyDocError(int? status, String? code) {
  if (status == null || status == 0) return DocErrorKind.network;
  if (code == 'FOLDER_NOT_FOUND') return DocErrorKind.noFolder;
  if (code == 'DOCUMENT_NOT_FOUND') return DocErrorKind.noDocument;
  if (code == 'PROJECT_FORBIDDEN') return DocErrorKind.noProject;
  if (status == 403) return DocErrorKind.forbidden;
  if (status == 404) return DocErrorKind.noFolder;
  return DocErrorKind.generic;
}

/// Máy chủ chưa có API mới? 404/405/501 mà không phải lỗi nghiệp vụ "không thấy/không quyền" của máy chủ mới
/// (máy chủ cũ coi `/documents/browse` là `/documents/:id` nên báo `DOCUMENT_NOT_FOUND`).
bool looksLikeOldServer(int? status, String? code) {
  if (status != 404 && status != 405 && status != 501) return false;
  return code != 'FOLDER_NOT_FOUND' && code != 'PROJECT_NOT_FOUND' && code != 'PROJECT_FORBIDDEN';
}

enum DocApiMode { unknown, modern, legacy }

/// Quyết định dùng API mới hay đường cũ trong một phiên: lần đầu thử API mới; 404 kiểu máy chủ cũ thì chuyển hẳn sang
/// đường cũ; đã có một lần thành công thì không bao giờ hạ cấp (lỗi 404 sau đó là "không có quyền").
class DocApiModeTracker {
  DocApiMode mode;
  DocApiModeTracker([this.mode = DocApiMode.unknown]);

  bool get useLegacy => mode == DocApiMode.legacy;

  void markSuccess() {
    if (mode != DocApiMode.legacy) mode = DocApiMode.modern;
  }

  /// Trả true khi nên chạy lại bằng đường cũ.
  bool shouldFallBack(DocExplorerException e) {
    if (mode == DocApiMode.modern) return false;
    if (!looksLikeOldServer(e.statusCode, e.code)) return false;
    mode = DocApiMode.legacy;
    return true;
  }

  void reset() => mode = DocApiMode.unknown;
}

/// Đổi loại tệp của chip (`pdf`...) sang loại của [WorkspaceDocumentItem.kind].
bool docKindMatches(WorkspaceDocumentItem doc, String kind) {
  switch (kind) {
    case '':
      return true;
    case 'pdf':
      return doc.kind == 'PDF';
    case 'office':
      return doc.kind == 'WORD' || doc.kind == 'EXCEL';
    case 'image':
      return doc.kind == 'IMAGE';
    case 'archive':
      return doc.kind == 'ARCHIVE';
    case 'other':
      return doc.kind == 'OTHER';
  }
  return true;
}

/// Duyệt cục bộ khi máy chủ chưa có API mới: cùng hình dạng [DocBrowsePage] từ toàn bộ thư mục và tài liệu đã nạp,
/// để một màn hình dùng cho cả hai đường.
class LegacyDocumentBrowser {
  final List<WorkspaceFolderItem> folders;
  final List<WorkspaceDocumentItem> documents;
  final List<ProjectItem> projects;

  const LegacyDocumentBrowser({required this.folders, required this.documents, this.projects = const []});

  ProjectItem? _project(String id) {
    for (final p in projects) {
      if (p.id == id) return p;
    }
    return null;
  }

  String _projectLabel(String id) {
    final p = _project(id);
    return p == null ? 'Dự án' : projectGroupLabel(p.code, p.name);
  }

  Map<String, WorkspaceFolderItem> get _byId => {for (final f in folders) f.id: f};

  /// Thư mục cấp dự án: thuộc dự án mà cha không thuộc dự án nào.
  List<WorkspaceFolderItem> _projectTops(String projectId) {
    final byId = _byId;
    return folders.where((f) {
      if (!f.isActive || f.projectId != projectId) return false;
      final parent = f.parentId == null ? null : byId[f.parentId!];
      return parent == null || parent.projectId != projectId;
    }).toList();
  }

  DocFolderNode _folderNode(WorkspaceFolderItem f) => DocFolderNode(
        kind: DocNodeKind.folder,
        id: f.id,
        name: f.name,
        projectId: f.projectId,
        parentId: f.parentId,
        childCount: folders.where((c) => c.isActive && c.parentId == f.id).length,
        documentCount: _docsOfFolder(f.id).length,
      );

  List<WorkspaceDocumentItem> _docsOfFolder(String folderId) =>
      documents.where((d) => d.status == 'active' && (d.folderId == folderId || d.refFolderIds.contains(folderId))).toList();

  List<DocFolderNode> _projectGroups() {
    final ids = <String>[];
    for (final f in folders) {
      final pid = f.projectId;
      if (f.isActive && pid != null && pid.isNotEmpty && !ids.contains(pid)) ids.add(pid);
    }
    final nodes = <DocFolderNode>[];
    for (final pid in ids) {
      final tops = _projectTops(pid);
      if (tops.isEmpty) continue;
      final p = _project(pid);
      nodes.add(DocFolderNode(
        kind: DocNodeKind.project,
        id: pid,
        name: _projectLabel(pid),
        projectId: pid,
        projectCode: p?.code,
        projectName: p?.name,
        childCount: tops.length,
        documentCount: documents.where((d) => d.projectId == pid).length,
        onlyFolderId: tops.length == 1 ? tops.first.id : null,
      ));
    }
    nodes.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return nodes;
  }

  List<DocLocationStep> _pathOf(DocLocation location) {
    if (location.isRoot) return const [];
    if (location.projectId != null) {
      return [DocLocationStep(kind: DocNodeKind.project, id: location.projectId!, name: _projectLabel(location.projectId!), projectId: location.projectId)];
    }
    final byId = _byId;
    final chain = <WorkspaceFolderItem>[];
    final seen = <String>{};
    for (var c = byId[location.id]; c != null && seen.add(c.id); c = c.parentId == null ? null : byId[c.parentId!]) {
      chain.insert(0, c);
    }
    final steps = <DocLocationStep>[];
    var projectAdded = false;
    for (final f in chain) {
      final pid = f.projectId;
      if (pid != null && pid.isNotEmpty && !projectAdded) {
        projectAdded = true;
        final label = _projectLabel(pid);
        steps.add(DocLocationStep(kind: DocNodeKind.project, id: pid, name: label, projectId: pid));
        if (f.name == label) continue;
      }
      steps.add(DocLocationStep(kind: DocNodeKind.folder, id: f.id, name: f.name, projectId: pid));
    }
    return steps;
  }

  List<WorkspaceDocumentItem> _sorted(List<WorkspaceDocumentItem> docs, DocBrowseQuery q) {
    final byName = q.sort == 'name';
    final asc = q.dir == 'asc' || (q.dir == null && byName);
    final out = List.of(docs);
    out.sort((a, b) {
      final int c = byName
          ? a.name.toLowerCase().compareTo(b.name.toLowerCase())
          : (a.updatedAt ?? DateTime.fromMillisecondsSinceEpoch(0)).compareTo(b.updatedAt ?? DateTime.fromMillisecondsSinceEpoch(0));
      return asc ? c : -c;
    });
    return out;
  }

  DocBrowsePage browse(DocBrowseQuery q) {
    final path = _pathOf(q.location);
    final scope = q.scopeProjectId;
    final location = q.location.isRoot && scope != null && scope.isNotEmpty ? DocLocation.project(scope) : q.location;
    final off = q.offset < 0 ? 0 : q.offset;

    if (q.isFlat) {
      final pid = q.flatProjectId(path);
      final needle = q.search.trim().toLowerCase();
      var docs = documents.where((d) {
        if (d.status != 'active') return false;
        if (pid != null && d.projectId != pid) return false;
        if (!docKindMatches(d, q.kind)) return false;
        if (needle.isNotEmpty &&
            !d.name.toLowerCase().contains(needle) &&
            !d.fileName.toLowerCase().contains(needle) &&
            !(d.description ?? '').toLowerCase().contains(needle)) {
          return false;
        }
        return true;
      }).toList();
      docs = _sorted(docs, q);
      final slice = docs.skip(off).take(q.limit).toList();
      return DocBrowsePage(
        documents: slice,
        documentsTotal: docs.length,
        total: docs.length,
        offset: off,
        limit: q.limit,
        path: path,
      );
    }

    List<DocFolderNode> nodes;
    List<WorkspaceDocumentItem> docs = const [];
    if (location.isRoot) {
      final units = folders.where((f) => f.isActive && (f.projectId ?? '').isEmpty && (f.parentId ?? '').isEmpty).map(_folderNode);
      nodes = [...(units.toList()..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()))), ..._projectGroups()];
    } else if (location.projectId != null) {
      nodes = _projectTops(location.projectId!).map(_folderNode).toList()..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    } else {
      nodes = folders.where((f) => f.isActive && f.parentId == location.id).map(_folderNode).toList()
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      docs = _sorted(_docsOfFolder(location.id), q);
    }
    // Cắt trang trên dãy ghép: thư mục trước, tài liệu sau.
    final foldersTotal = nodes.length;
    final folderSlice = nodes.skip(off).take(q.limit).toList();
    final room = q.limit - folderSlice.length;
    final docSlice = room > 0 ? docs.skip((off - foldersTotal).clamp(0, docs.length)).take(room).toList() : <WorkspaceDocumentItem>[];
    return DocBrowsePage(
      folders: folderSlice,
      documents: docSlice,
      foldersTotal: foldersTotal,
      documentsTotal: docs.length,
      total: foldersTotal + docs.length,
      offset: off,
      limit: q.limit,
      path: path,
    );
  }

  /// Tìm thư mục theo tên khi máy chủ cũ (hộp chọn thư mục): đường dẫn "Cha / Con".
  List<DocFolderHit> searchFolders(String search, {String? projectId, int limit = 30}) {
    final byId = _byId;
    final needle = search.trim().toLowerCase();
    String pathOf(WorkspaceFolderItem f) {
      final names = <String>[];
      final seen = <String>{};
      for (WorkspaceFolderItem? c = f; c != null && seen.add(c.id); c = c.parentId == null ? null : byId[c.parentId!]) {
        names.insert(0, c.name);
      }
      return names.join(' / ');
    }

    final hits = [
      for (final f in folders)
        if (f.isActive &&
            (projectId == null || projectId.isEmpty || f.projectId == null || f.projectId!.isEmpty || f.projectId == projectId) &&
            (needle.isEmpty || f.name.toLowerCase().contains(needle)))
          DocFolderHit(id: f.id, name: f.name, projectId: f.projectId, parentId: f.parentId, path: pathOf(f)),
    ]..sort((a, b) => a.path.toLowerCase().compareTo(b.path.toLowerCase()));
    return hits.take(limit).toList();
  }
}
