/// Liên kết tới một tệp hay thư mục của Kho NAS (khớp web `nas-link.ts` của `@enterprise-platform/contracts-shared`):
/// `<gốc ERP>/modules/shared/nas?share=<thư mục chia sẻ>&path=<đường dẫn đầy đủ trong thư mục chia sẻ>`.
///
/// Liên kết nội bộ, KHÔNG phải liên kết chia sẻ công khai: người mở phải đăng nhập và được NAS cho vào thư mục chia sẻ đó (máy chủ kiểm khi
/// mở và khi hỏi nhanh `GET /api/shared/v1/nas/link-preview`). Dựa trên ĐƯỜNG DẪN: tệp, thư mục đổi tên hay chuyển chỗ thì liên kết cũ báo
/// "không còn ở vị trí cũ". Thuần Dart (không phụ thuộc Flutter) để thử được.
library;

/// Đường dẫn trang mở một liên kết Kho NAS trên web.
const String kNasLinkPath = '/modules/shared/nas';

const int _maxPath = 4000;
const int _maxSegment = 255;
const int _maxShare = 255;

class NasLinkTarget {
  /// Tên thư mục chia sẻ trên NAS ("SAVINA").
  final String share;

  /// Đường dẫn trong thư mục chia sẻ, không có "/" đầu cuối ("01. HỢP ĐỒNG 2025/HĐ 01.pdf"); trống là gốc.
  final String path;
  const NasLinkTarget(this.share, this.path);

  @override
  bool operator ==(Object other) => other is NasLinkTarget && other.share == share && other.path == path;

  @override
  int get hashCode => Object.hash(share, path);

  @override
  String toString() => 'NasLinkTarget($share, $path)';
}

final RegExp _bad = RegExp(r'[\u0000-\u001f\u007f�]');

/// Đường dẫn hợp lệ ("a/b/c"; trống là gốc); sai (".." ".", "\\", ký tự điều khiển, quá dài) thì null.
String? normalizeNasLinkPath(String? value) {
  if (value == null || value.isEmpty) return '';
  if (value.length > _maxPath || value.contains('\\') || _bad.hasMatch(value)) return null;
  final segments = value.split('/').where((s) => s.isNotEmpty).toList();
  if (segments.any((s) => s == '.' || s == '..' || s.length > _maxSegment)) return null;
  return segments.join('/');
}

bool _validShare(String? v) =>
    v != null && v.isNotEmpty && v.length <= _maxShare && !v.contains('/') && !v.contains('\\') && !_bad.hasMatch(v) && v != '.' && v != '..';

String _encodePart(String v) => Uri.encodeComponent(v).replaceAllMapped(RegExp(r"[!'()*]"), (m) => '%${m[0]!.codeUnitAt(0).toRadixString(16).toUpperCase()}');

/// Đường dẫn + truy vấn tương đối của liên kết (không có gốc ERP). Ném [ArgumentError] khi dữ liệu sai.
String nasLinkPath(NasLinkTarget t) {
  final path = normalizeNasLinkPath(t.path);
  if (!_validShare(t.share) || path == null) throw ArgumentError('Mục NAS không hợp lệ để tạo liên kết.');
  return '$kNasLinkPath?share=${_encodePart(t.share)}${path.isEmpty ? '' : '&path=${path.split('/').map(_encodePart).join('/')}'}';
}

/// Liên kết tuyệt đối: [origin] là gốc ERP (vd `https://erp.svndts.com`).
String buildNasLink(String origin, NasLinkTarget t) => '${origin.replaceAll(RegExp(r'/+$'), '')}${nasLinkPath(t)}';

/// Đọc một địa chỉ có phải liên kết Kho NAS của ERP này không. Địa chỉ tuyệt đối phải có host nằm trong [hosts] (chữ thường); đường dẫn
/// tương đối (`/modules/shared/nas?...`, từ thông báo/deep link đã qua `DeepLinkService`) luôn được xét. Sai dạng → null.
NasLinkTarget? parseNasLink(String href, {required Set<String> hosts}) {
  final raw = href.trim();
  if (raw.isEmpty || raw.length > 12000) return null;
  final Uri uri;
  try {
    uri = Uri.parse(raw);
  } catch (_) {
    return null;
  }
  if (uri.hasScheme) {
    final scheme = uri.scheme.toLowerCase();
    if (scheme != 'https' && scheme != 'http') return null;
    if (!hosts.contains(uri.host.toLowerCase())) return null;
  } else if (uri.hasAuthority || !raw.startsWith('/')) {
    return null;
  }
  if (uri.path.replaceAll(RegExp(r'/+$'), '') != kNasLinkPath) return null;
  final Map<String, String> query;
  try {
    query = uri.queryParameters;
  } catch (_) {
    return null;
  }
  final share = query['share'];
  final path = normalizeNasLinkPath(query['path']);
  if (!_validShare(share) || path == null) return null;
  return NasLinkTarget(share!, path);
}

/// Phần đường dẫn của thư mục chứa mục (tệp: bỏ đoạn cuối).
String nasLinkParent(String path) {
  final i = path.lastIndexOf('/');
  return i < 0 ? '' : path.substring(0, i);
}

/// "SAVINA › 01. HỢP ĐỒNG 2025"; dài hơn [maxSegments] đoạn thì giữ các đoạn cuối: "SAVINA › … › A › B".
String nasLinkTrail(String shareLabel, String folderPath, {int maxSegments = 2}) {
  final segs = folderPath.split('/').where((s) => s.isNotEmpty).toList();
  if (segs.length <= maxSegments) return [shareLabel, ...segs].join(' › ');
  return [shareLabel, '…', ...segs.sublist(segs.length - maxSegments)].join(' › ');
}

/// Kết quả hỏi nhanh liên kết (`GET /api/shared/v1/nas/link-preview`): `ok`, `no_access`, `missing`, `disabled`, `unavailable`.
/// `no_access` không kèm tên, loại, dung lượng (người xem không có quyền).
class NasLinkPreview {
  final String status;
  final String? message;
  final String? share;
  final String? shareLabel;
  final String? path;
  final String? name;
  final bool isDir;
  final int? sizeBytes;
  final String? folderPath;

  /// Chỉ khi `missing`: thư mục cha gần nhất còn tồn tại ("" là gốc thư mục chia sẻ).
  final String? nearestFolder;
  const NasLinkPreview({
    required this.status,
    this.message,
    this.share,
    this.shareLabel,
    this.path,
    this.name,
    this.isDir = false,
    this.sizeBytes,
    this.folderPath,
    this.nearestFolder,
  });

  bool get ok => status == 'ok';

  factory NasLinkPreview.fromJson(Map<String, dynamic> j) => NasLinkPreview(
        status: j['status']?.toString() ?? 'unavailable',
        message: j['message']?.toString(),
        share: j['share']?.toString(),
        shareLabel: j['shareLabel']?.toString(),
        path: j['path']?.toString(),
        name: j['name']?.toString(),
        isDir: j['isDir'] == true,
        sizeBytes: (j['sizeBytes'] as num?)?.toInt(),
        folderPath: j['folderPath']?.toString(),
        nearestFolder: j['nearestFolder']?.toString(),
      );
}
