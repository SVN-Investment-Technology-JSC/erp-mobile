/// Logic thuần cho tiến độ duyệt đơn HRM (số ở tab, "1/2 đã duyệt", người duyệt từng suất, duyệt lại bị 409, rút lại
/// duyệt). Hợp đồng máy chủ: `GET /hrm/v1/request-approval-counts`, `GET /hrm/v1/request-direct-approvals`,
/// `POST /hrm/v1/requests/:kind/:id/withdraw-approval`, 409 `HRM_ALREADY_APPROVED_BY_ME`. Không phụ thuộc Flutter.
library;

/// Mã 409 khi người đã duyệt phần của mình bấm duyệt lại.
const String kAlreadyApprovedByMe = 'HRM_ALREADY_APPROVED_BY_ME';

/// Mã 409 khi rút lại duyệt mà không có lượt duyệt nào còn hiệu lực.
const String kNoMyApprovalToWithdraw = 'HRM_NO_MY_APPROVAL_TO_WITHDRAW';

/// Mã 409 khi rút lại duyệt trên đơn đã xử lý xong (dùng Hoàn duyệt).
const String kRequestNotPending = 'HRM_REQUEST_NOT_PENDING';

int _int(Object? v) => v is num && v.isFinite ? v.toInt() : 0;

Map<String, dynamic>? _asMap(Object? v) => v is Map ? Map<String, dynamic>.from(v) : null;

/// Phần `data` của phản hồi máy chủ (`{data: ...}`) hoặc chính phản hồi.
Object? unwrapData(Object? body) => body is Map && body.containsKey('data') ? body['data'] : body;

// ---------------------------------------------------------------------------
// Số ở bốn tab
// ---------------------------------------------------------------------------

/// Số đơn ở bốn tab: Tất cả, Chờ tôi duyệt, Đang xử lý, Đã xử lý.
class ApprovalTabCounts {
  final int all;
  final int mine;
  final int processing;
  final int done;

  const ApprovalTabCounts({required this.all, required this.mine, required this.processing, required this.done});

  @override
  bool operator ==(Object other) =>
      other is ApprovalTabCounts &&
      other.all == all &&
      other.mine == mine &&
      other.processing == processing &&
      other.done == done;

  @override
  int get hashCode => Object.hash(all, mine, processing, done);

  @override
  String toString() => 'ApprovalTabCounts(all: $all, mine: $mine, processing: $processing, done: $done)';
}

/// Đọc `GET /request-approval-counts`. Sai hình dạng thì null (màn hình tự đếm từ danh sách đã tải).
ApprovalTabCounts? parseApprovalTabCounts(Object? body) {
  final data = _asMap(unwrapData(body));
  if (data == null || data['all'] is! num || data['mine'] is! num) return null;
  return ApprovalTabCounts(
    all: _int(data['all']),
    mine: _int(data['mine']),
    processing: _int(data['processing']),
    done: _int(data['done']),
  );
}

/// Nhãn tab kèm số: "Chờ tôi duyệt (3)".
String tabLabelWithCount(String name, int count) => '$name ($count)';

/// Số hiển thị ở bốn tab. Máy chủ đếm cả cột "Chờ tôi duyệt" (đơn chờ luôn được giữ qua các tháng nên khớp với danh sách
/// đã tải) nên dùng số đó khi chưa lọc cục bộ; các tab còn lại tính từ danh sách đã tải (cùng phạm vi tháng với danh
/// sách). Máy chủ cũ (không có số) thì dùng trọn số tự đếm.
ApprovalTabCounts resolveTabCounts({required ApprovalTabCounts local, ApprovalTabCounts? server, required bool filtered}) {
  if (server == null || filtered) return local;
  return ApprovalTabCounts(all: local.all, mine: resolveMineCount(local: local.mine, server: server.mine), processing: local.processing, done: local.done);
}

// ---------------------------------------------------------------------------
// Người duyệt từng suất
// ---------------------------------------------------------------------------

/// Tên người trong nhãn suất ("Quản lý trực tiếp (Nguyễn Tấn Thịnh)" thành "Nguyễn Tấn Thịnh"); nhãn không có ngoặc giữ nguyên.
String personNameOf(String? label) {
  final text = (label ?? '').trim();
  final match = RegExp(r'\(([^()]+)\)\s*$').firstMatch(text);
  return match != null ? match.group(1)!.trim() : text;
}

/// Ghép tên những người còn thiếu: "A, B".
String waitingNames(Iterable<String> waitingFor) =>
    waitingFor.map(personNameOf).where((s) => s.isNotEmpty).join(', ');

/// Một người duyệt (một suất) của đơn duyệt trực tiếp "tất cả phải duyệt".
class DirectApprover {
  final String slotId;
  final String label;

  /// `approved`, `pending`, `rejected`... (chữ thường).
  final String status;
  final String? actorName;
  final DateTime? at;
  final bool isMe;
  final String? comment;

  const DirectApprover({
    required this.slotId,
    required this.label,
    required this.status,
    this.actorName,
    this.at,
    this.isMe = false,
    this.comment,
  });

  bool get approved => status == 'approved';

  /// Tên người: người thật đã duyệt, nếu chưa thì người được giao.
  String get displayName {
    final actor = (actorName ?? '').trim();
    return actor.isNotEmpty ? actor : personNameOf(label);
  }

  factory DirectApprover.fromJson(Map<String, dynamic> j) {
    final comment = (j['comment'] ?? '').toString().trim();
    final actor = (j['actorName'] ?? '').toString().trim();
    return DirectApprover(
      slotId: (j['slotId'] ?? '').toString(),
      label: (j['label'] ?? '').toString(),
      status: (j['status'] ?? 'pending').toString().toLowerCase(),
      actorName: actor.isEmpty ? null : actor,
      at: DateTime.tryParse((j['at'] ?? '').toString())?.toLocal(),
      isMe: j['isMe'] == true,
      comment: comment.isEmpty ? null : comment,
    );
  }
}

/// Tóm tắt duyệt trực tiếp của một đơn (`request-direct-approvals`).
class DirectApprovalSummary {
  final String requestKind;
  final String requestId;
  final int approvedCount;
  final int requiredCount;
  final List<DirectApprover> approvers;

  /// Tôi đã duyệt phần của mình, đơn còn chờ người khác (ẩn Duyệt / Từ chối).
  final bool myPartDone;
  final List<String> waitingFor;

  const DirectApprovalSummary({
    required this.requestKind,
    required this.requestId,
    required this.approvedCount,
    required this.requiredCount,
    required this.approvers,
    required this.myPartDone,
    required this.waitingFor,
  });

  /// Đã có người duyệt nhưng chưa đủ (xem [isPartlyApproved]).
  bool get partlyApproved => isPartlyApproved(approvedCount: approvedCount, requiredCount: requiredCount, approverCount: approvers.length);

  /// "1/2 đã duyệt" cho đơn từ 2 người duyệt trở lên; ngược lại null (đơn một người duyệt, thiếu dữ liệu).
  ({int done, int total})? get progress => approvalProgress(approvedCount: approvedCount, requiredCount: requiredCount, approverCount: approvers.length);

  factory DirectApprovalSummary.fromJson(Map<String, dynamic> j) {
    final list = j['approvers'] is List ? (j['approvers'] as List) : const [];
    final approvers = list.whereType<Map>().map((e) => DirectApprover.fromJson(Map<String, dynamic>.from(e))).toList();
    final waiting = j['waitingFor'] is List
        ? (j['waitingFor'] as List).map((e) => e.toString()).where((e) => e.trim().isNotEmpty).toList()
        : <String>[];
    return DirectApprovalSummary(
      requestKind: (j['requestKind'] ?? j['kind'] ?? '').toString(),
      requestId: (j['requestId'] ?? '').toString(),
      approvedCount: _int(j['approvedCount']),
      requiredCount: _int(j['requiredCount']),
      approvers: approvers,
      myPartDone: j['myPartDone'] == true || j['approvedByMe'] == true,
      waitingFor: waiting,
    );
  }
}

/// Khoá tra cứu theo loại đơn + mã đơn.
String directApprovalKey(String kind, String requestId) => '${kind.toLowerCase()}:$requestId';

/// Đọc `GET /request-direct-approvals` (danh sách tóm tắt, mỗi đơn một phần tử). Phần tử hỏng bị bỏ qua.
Map<String, DirectApprovalSummary> parseDirectApprovals(Object? body) {
  final data = unwrapData(body);
  final out = <String, DirectApprovalSummary>{};
  if (data is! List) return out;
  for (final item in data) {
    if (item is! Map) continue;
    final s = DirectApprovalSummary.fromJson(Map<String, dynamic>.from(item));
    if (s.requestId.isEmpty || s.requestKind.isEmpty) continue;
    out[directApprovalKey(s.requestKind, s.requestId)] = s;
  }
  return out;
}

/// "1/2 đã duyệt": chỉ có khi đơn có từ 2 người duyệt trở lên (cả `requiredCount` lẫn số người).
({int done, int total})? approvalProgress({required int approvedCount, required int requiredCount, required int approverCount}) {
  if (approverCount < 2 || requiredCount < 2) return null;
  return (done: approvedCount.clamp(0, requiredCount), total: requiredCount);
}

/// Đơn nhiều người duyệt đã có ít nhất một người duyệt nhưng chưa đủ ("1/2 đã duyệt"): hiện là "Đang duyệt" (màu xanh dương) để
/// phân biệt với đơn chưa ai duyệt ("0/2", vẫn là "Chờ duyệt", màu cam). Đơn một người duyệt hoặc thiếu dữ liệu thì không tính.
bool isPartlyApproved({required int approvedCount, required int requiredCount, required int approverCount}) {
  final progress = approvalProgress(approvedCount: approvedCount, requiredCount: requiredCount, approverCount: approverCount);
  return progress != null && progress.done >= 1 && progress.done < progress.total;
}

// ---------------------------------------------------------------------------
// Nút hành động theo `myPartDone`
// ---------------------------------------------------------------------------

enum ApprovalActionMode {
  /// Hiện Duyệt và Từ chối.
  decide,

  /// Ẩn Duyệt / Từ chối; hiện "Bạn đã duyệt, đang chờ ..." và "Rút lại duyệt của tôi".
  myPartDone,

  /// Không có hành động duyệt (đơn đã xử lý, không đến lượt, không quyền).
  none,
}

/// [canDecide] là điều kiện sẵn có của ứng dụng (đơn chờ, đủ quyền, đúng QLTT). [myPartDone] do máy chủ báo.
ApprovalActionMode approvalActionMode({required bool isPending, required bool canDecide, required bool myPartDone}) {
  if (!isPending) return ApprovalActionMode.none;
  if (myPartDone) return ApprovalActionMode.myPartDone;
  return canDecide ? ApprovalActionMode.decide : ApprovalActionMode.none;
}

// ---------------------------------------------------------------------------
// Lỗi 409 khi duyệt lại / rút lại duyệt
// ---------------------------------------------------------------------------

/// Lỗi có cấu trúc của máy chủ khi duyệt hoặc rút lại duyệt.
class ApprovalFailure {
  final int? statusCode;
  final String? code;
  final String message;
  final List<String> waitingFor;
  final int? approvedCount;
  final int? requiredCount;

  const ApprovalFailure({
    this.statusCode,
    this.code,
    required this.message,
    this.waitingFor = const [],
    this.approvedCount,
    this.requiredCount,
  });

  /// Người này đã duyệt phần của mình rồi (cần nạp lại và đổi thẻ sang "đang chờ ...").
  bool get alreadyApprovedByMe => code == kAlreadyApprovedByMe;
}

/// Đọc thân lỗi của máy chủ (cả dạng `{code, message}` lẫn bọc `{error: {...}}`). Trả null khi không có thông điệp nào dùng được.
ApprovalFailure? parseApprovalFailure(int? statusCode, Object? body) {
  var m = _asMap(body);
  if (m == null) return null;
  final inner = _asMap(m['error']);
  if (inner != null && (m['message'] == null || m['code'] == null)) m = {...inner, ...m}..remove('error');
  final message = (m['message'] is List ? (m['message'] as List).join(' ') : (m['message'] ?? '')).toString().trim();
  if (message.isEmpty) return null;
  final waiting = m['waitingFor'] is List ? (m['waitingFor'] as List).map((e) => e.toString()).toList() : const <String>[];
  return ApprovalFailure(
    statusCode: statusCode,
    code: m['code']?.toString(),
    message: message,
    waitingFor: waiting,
    approvedCount: m['approvedCount'] is num ? _int(m['approvedCount']) : null,
    requiredCount: m['requiredCount'] is num ? _int(m['requiredCount']) : null,
  );
}

/// Kết quả duyệt đơn: thành công, hoặc thất bại kèm lỗi máy chủ (nếu có).
class ApproveOutcome {
  final bool ok;
  final ApprovalFailure? failure;

  /// Đơn "tất cả phải duyệt" còn người chưa duyệt: máy chủ chỉ ghi lượt của mình (200 `data.partial`), đơn vẫn chờ.
  /// Không phải "đã duyệt xong": hiện đúng thông điệp máy chủ (vd. "1/2, chờ ... duyệt").
  final String? partialMessage;

  const ApproveOutcome.success()
      : ok = true,
        failure = null,
        partialMessage = null;
  const ApproveOutcome.partial(String message)
      : ok = true,
        failure = null,
        partialMessage = message;
  const ApproveOutcome.failed([this.failure])
      : ok = false,
        partialMessage = null;

  bool get isPartial => partialMessage != null;

  bool get alreadyApprovedByMe => failure?.alreadyApprovedByMe ?? false;
}

// ---------------------------------------------------------------------------
// Rút lại duyệt / Hoàn duyệt
// ---------------------------------------------------------------------------

/// Thân yêu cầu rút lại duyệt; lý do bắt buộc (cắt khoảng trắng). Null khi lý do trống.
Map<String, dynamic>? buildWithdrawBody(String reason) {
  final text = reason.trim();
  if (text.isEmpty) return null;
  return {'reason': text.length > 2000 ? text.substring(0, 2000) : text};
}

/// Kết quả rút lại duyệt (`data`).
class WithdrawResult {
  final int approvedCount;
  final int requiredCount;
  final List<String> withdrawnSlots;

  const WithdrawResult({required this.approvedCount, required this.requiredCount, required this.withdrawnSlots});

  factory WithdrawResult.fromBody(Object? body) {
    final d = _asMap(unwrapData(body)) ?? const <String, dynamic>{};
    return WithdrawResult(
      approvedCount: _int(d['approvedCount']),
      requiredCount: _int(d['requiredCount']),
      withdrawnSlots: d['withdrawnSlots'] is List ? (d['withdrawnSlots'] as List).map((e) => e.toString()).toList() : const [],
    );
  }
}

/// Khoá loại đơn của API `/requests/:kind/...` (chữ thường). Đơn không thuộc nhóm có quy tắc rút lại thì vẫn gửi như web.
String normalizeRequestKind(String kind) => kind.trim().toLowerCase();

// ---------------------------------------------------------------------------
// Danh sách "cần tôi xử lý" (Chờ tôi duyệt, thẻ Đơn từ ở Trang chủ, số đếm)
// ---------------------------------------------------------------------------

/// Đơn có thật sự cần tôi hành động không. Đơn tôi đã duyệt phần mình ([myPartDone], còn chờ người khác) hoặc vừa
/// duyệt xong trong phiên ([hiddenLocally], dự phòng máy chủ cũ chưa có cờ) thì KHÔNG tính: nằm ở "Đang xử lý".
bool needsMyAction({
  required bool isPending,
  required bool canDecide,
  required bool myPartDone,
  required bool hiddenLocally,
}) =>
    isPending && canDecide && !myPartDone && !hiddenLocally;

/// Lọc các phần tử cần tôi xử lý. [test] trả về (đang chờ, đủ quyền, cờ myPartDone, đã ẩn cục bộ) cho từng phần tử.
List<T> filterNeedMyAction<T>(
  Iterable<T> items,
  ({bool isPending, bool canDecide, bool myPartDone, bool hiddenLocally}) Function(T item) test,
) =>
    items.where((e) {
      final t = test(e);
      return needsMyAction(
        isPending: t.isPending,
        canDecide: t.canDecide,
        myPartDone: t.myPartDone,
        hiddenLocally: t.hiddenLocally,
      );
    }).toList();

/// Số hiển thị ở tab "Chờ tôi duyệt": số máy chủ có thể còn tính cả đơn tôi đã duyệt phần mình (máy chủ cũ) nên lấy
/// số nhỏ hơn giữa máy chủ và số đếm cục bộ (danh sách đã lọc), để số luôn khớp danh sách.
int resolveMineCount({required int local, int? server}) => server == null ? local : (server < local ? server : local);
