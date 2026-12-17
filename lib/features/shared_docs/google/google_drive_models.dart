/// Mô hình Google Drive cá nhân (khu Tài liệu), theo hợp đồng `packages/contracts/shared/src/lib/google-drive.ts` của backend.
/// Tệp vẫn nằm ở Google; app chỉ giữ LỐI TẮT và xem/tải bằng tài khoản Google của CHÍNH người xem.
library;

String? _s(Object? v) => (v == null || v.toString().isEmpty) ? null : v.toString();
DateTime? _d(Object? v) => v == null ? null : DateTime.tryParse(v.toString());
Map<String, dynamic> _m(Object? v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};

enum GoogleDriveMode { picker, browse }

class GoogleDriveStatus {
  const GoogleDriveStatus({
    this.enabled = false,
    this.mode = GoogleDriveMode.picker,
    this.connected = false,
    this.email,
    this.canBrowse = false,
    this.needsMorePermission = false,
    this.pickerAvailable = false,
    this.lastError,
  });

  /// Công ty bật tính năng + ứng dụng Google đã cấu hình + máy chủ có khoá. `false` thì ẩn mọi thứ.
  final bool enabled;
  final GoogleDriveMode mode;
  final bool connected;
  final String? email;

  /// Có quyền duyệt Drive (chế độ B + đã cấp `drive.readonly`).
  final bool canBrowse;

  /// Chế độ B nhưng kết nối mới có quyền hẹp: hiện "Cấp thêm quyền".
  final bool needsMorePermission;
  final bool pickerAvailable;
  final String? lastError;

  static const off = GoogleDriveStatus();

  factory GoogleDriveStatus.fromJson(Object? raw) {
    final j = _m(raw);
    return GoogleDriveStatus(
      enabled: j['enabled'] == true,
      mode: j['mode'] == 'browse' ? GoogleDriveMode.browse : GoogleDriveMode.picker,
      connected: j['connected'] == true,
      email: _s(j['email']),
      canBrowse: j['canBrowse'] == true,
      needsMorePermission: j['needsMorePermission'] == true,
      pickerAvailable: j['pickerAvailable'] == true,
      lastError: _s(j['lastError']),
    );
  }
}

class GoogleDriveFile {
  const GoogleDriveFile({required this.id, required this.name, required this.mimeType, required this.isFolder, this.sizeBytes, this.modifiedAt, this.owner, this.isGoogleApp = false, this.webViewLink});
  final String id;
  final String name;
  final String mimeType;
  final bool isFolder;
  final int? sizeBytes;
  final DateTime? modifiedAt;
  final String? owner;
  final bool isGoogleApp;
  final String? webViewLink;

  factory GoogleDriveFile.fromJson(Object? raw) {
    final j = _m(raw);
    return GoogleDriveFile(
      id: _s(j['id']) ?? '',
      name: _s(j['name']) ?? '',
      mimeType: _s(j['mimeType']) ?? '',
      isFolder: j['isFolder'] == true,
      sizeBytes: j['sizeBytes'] is num ? (j['sizeBytes'] as num).toInt() : null,
      modifiedAt: _d(j['modifiedAt']),
      owner: _s(j['owner']),
      isGoogleApp: j['isGoogleApp'] == true,
      webViewLink: _s(j['webViewLink']),
    );
  }
}

class GoogleDriveListing {
  const GoogleDriveListing({this.items = const [], this.nextPageToken});
  final List<GoogleDriveFile> items;
  final String? nextPageToken;

  factory GoogleDriveListing.fromJson(Object? raw) {
    final j = _m(raw);
    return GoogleDriveListing(items: [for (final i in (j['items'] is List ? j['items'] as List : const [])) GoogleDriveFile.fromJson(i)], nextPageToken: _s(j['nextPageToken']));
  }
}

enum GoogleShortcutStatus { ok, noAccess, missing, unknown }

class GoogleDriveShortcut {
  const GoogleDriveShortcut({
    required this.id,
    required this.driveFileId,
    required this.name,
    required this.mimeType,
    required this.isFolder,
    this.webViewLink,
    this.driveOwner,
    this.status = GoogleShortcutStatus.unknown,
    this.folderId,
    this.ownerName = '',
    this.mine = false,
  });
  final String id;
  final String driveFileId;
  final String name;
  final String mimeType;
  final bool isFolder;
  final String? webViewLink;
  final String? driveOwner;
  final GoogleShortcutStatus status;
  final String? folderId;
  final String ownerName;
  final bool mine;

  factory GoogleDriveShortcut.fromJson(Object? raw) {
    final j = _m(raw);
    return GoogleDriveShortcut(
      id: _s(j['id']) ?? '',
      driveFileId: _s(j['driveFileId']) ?? '',
      name: _s(j['name']) ?? '',
      mimeType: _s(j['mimeType']) ?? '',
      isFolder: j['isFolder'] == true,
      webViewLink: _s(j['webViewLink']),
      driveOwner: _s(j['driveOwner']),
      status: switch (j['status']) {
        'ok' => GoogleShortcutStatus.ok,
        'no_access' => GoogleShortcutStatus.noAccess,
        'missing' => GoogleShortcutStatus.missing,
        _ => GoogleShortcutStatus.unknown,
      },
      folderId: _s(j['folderId']),
      ownerName: _s(j['ownerName']) ?? '',
      mine: j['mine'] == true,
    );
  }
}

class GoogleAddResult {
  const GoogleAddResult({this.added = const [], this.failed = const []});
  final List<GoogleDriveShortcut> added;
  final List<({String fileId, String message})> failed;

  factory GoogleAddResult.fromJson(Object? raw) {
    final j = _m(raw);
    return GoogleAddResult(
      added: [for (final a in (j['added'] is List ? j['added'] as List : const [])) GoogleDriveShortcut.fromJson(a)],
      failed: [for (final f in (j['failed'] is List ? j['failed'] as List : const [])) (fileId: _s(_m(f)['fileId']) ?? '', message: _s(_m(f)['message']) ?? '')],
    );
  }
}

/// Tình trạng của NGƯỜI ĐANG XEM với một lối tắt.
enum GoogleViewState { ok, notConnected, noAccess, needsGrant, unavailable }

class GoogleDriveViewAccess {
  const GoogleDriveViewAccess({required this.state, this.email, this.fileName = '', this.contentType = '', this.sizeBytes, this.isFolder = false, this.isGoogleApp = false, this.message, this.pickerAvailable = false});
  final GoogleViewState state;
  final String? email;
  final String fileName;
  final String contentType;
  final int? sizeBytes;
  final bool isFolder;
  final bool isGoogleApp;
  final String? message;
  final bool pickerAvailable;

  factory GoogleDriveViewAccess.fromJson(Object? raw) {
    final j = _m(raw);
    final p = _m(j['preview']);
    return GoogleDriveViewAccess(
      state: switch (j['state']) {
        'ok' => GoogleViewState.ok,
        'not_connected' => GoogleViewState.notConnected,
        'no_access' => GoogleViewState.noAccess,
        'needs_grant' => GoogleViewState.needsGrant,
        _ => GoogleViewState.unavailable,
      },
      email: _s(j['email']),
      fileName: _s(p['fileName']) ?? '',
      contentType: _s(p['contentType']) ?? '',
      sizeBytes: p['sizeBytes'] is num ? (p['sizeBytes'] as num).toInt() : null,
      isFolder: p['isFolder'] == true,
      isGoogleApp: p['isGoogleApp'] == true,
      message: _s(j['message']),
      pickerAvailable: j['pickerAvailable'] == true,
    );
  }
}

enum GoogleTransferStatus { queued, running, done, failed }

class GoogleDriveTransfer {
  const GoogleDriveTransfer({required this.id, required this.batchId, required this.isImport, required this.status, required this.name, this.error, this.webViewLink});
  final String id;
  final String batchId;
  final bool isImport;
  final GoogleTransferStatus status;
  final String name;
  final String? error;
  final String? webViewLink;

  bool get active => status == GoogleTransferStatus.queued || status == GoogleTransferStatus.running;

  factory GoogleDriveTransfer.fromJson(Object? raw) {
    final j = _m(raw);
    return GoogleDriveTransfer(
      id: _s(j['id']) ?? '',
      batchId: _s(j['batchId']) ?? '',
      isImport: j['direction'] == 'import',
      status: switch (j['status']) {
        'running' => GoogleTransferStatus.running,
        'done' => GoogleTransferStatus.done,
        'failed' => GoogleTransferStatus.failed,
        _ => GoogleTransferStatus.queued,
      },
      name: _s(j['name']) ?? '',
      error: _s(j['error']),
      webViewLink: _s(j['webViewLink']),
    );
  }
}
