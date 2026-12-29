/// Gộp tài khoản khách bằng SĐT vào tài khoản ERP (docs/connect-tai-khoan-erp.md mục 3.6, hợp đồng `PartnerMerge*` trong `connect-partner.ts`).
/// Người dùng ERP đã là khách của vài doanh nghiệp bằng tài khoản SĐT (số + mật khẩu) đăng nhập tài khoản đó MỘT lần từ ERP để gộp: các doanh
/// nghiệp của tài khoản SĐT hiện ngay ở tab Khách hàng. Số và mật khẩu do CHÍNH người dùng gõ, app không lưu.
library;

/// Một doanh nghiệp của tài khoản SĐT. [ownCompany]: công ty của chính mình (không hiện trong ERP, vẫn vào bằng SĐT).
class ConnectPartnerMergeCompany {
  const ConnectPartnerMergeCompany({required this.tenantCode, required this.tenantName, this.ownCompany = false});
  final String tenantCode;
  final String tenantName;
  final bool ownCompany;

  static ConnectPartnerMergeCompany? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final code = (raw['tenantCode'] ?? '').toString().trim().toLowerCase();
    if (code.isEmpty) return null;
    final name = (raw['tenantName'] ?? '').toString().trim();
    return ConnectPartnerMergeCompany(tenantCode: code, tenantName: name.isEmpty ? code : name, ownCompany: raw['ownCompany'] == true);
  }

  static List<ConnectPartnerMergeCompany> listOf(Object? raw) => [
    if (raw is List)
      for (final c in raw) ?ConnectPartnerMergeCompany.tryParse(c),
  ];
}

/// `ready` gộp được; `already` đã gộp; `conflict` cả hai cùng là khách của doanh nghiệp trong [conflicts]; `linked` tài khoản SĐT đã gắn tài khoản ERP
/// khác; `unsupported` không gộp tự động được.
enum ConnectPartnerMergeStatus { ready, already, conflict, linked, unsupported }

/// `POST partner/merge-preview` → xem trước (không đổi gì).
class ConnectPartnerMergePreview {
  const ConnectPartnerMergePreview({required this.status, this.phoneMasked = '', this.displayName = '', this.companies = const [], this.conflicts = const []});
  final ConnectPartnerMergeStatus status;
  final String phoneMasked;
  final String displayName;
  final List<ConnectPartnerMergeCompany> companies;
  final List<ConnectPartnerMergeCompany> conflicts;

  factory ConnectPartnerMergePreview.fromJson(Map<String, dynamic> j) => ConnectPartnerMergePreview(
    status: ConnectPartnerMergeStatus.values.firstWhere((s) => s.name == j['status'], orElse: () => ConnectPartnerMergeStatus.unsupported),
    phoneMasked: (j['phoneMasked'] ?? '').toString(),
    displayName: (j['displayName'] ?? '').toString(),
    companies: ConnectPartnerMergeCompany.listOf(j['companies']),
    conflicts: ConnectPartnerMergeCompany.listOf(j['conflicts']),
  );
}

/// `POST partner/merge` → đã gộp. [companies]: mọi doanh nghiệp của tài khoản sau gộp.
class ConnectPartnerMergeResult {
  const ConnectPartnerMergeResult({this.already = false, this.movedTenants = 0, this.companies = const []});
  final bool already;
  final int movedTenants;
  final List<ConnectPartnerMergeCompany> companies;

  factory ConnectPartnerMergeResult.fromJson(Map<String, dynamic> j) => ConnectPartnerMergeResult(
    already: j['already'] == true,
    movedTenants: j['movedTenants'] is num ? (j['movedTenants'] as num).toInt() : 0,
    companies: ConnectPartnerMergeCompany.listOf(j['companies']),
  );
}

/// Câu báo theo mã lỗi của máy chủ (400 `merge_login_failed`, 409 `merge_conflict` / `merge_linked` / `merge_unsupported`, 429, 503 `partner_not_ready`).
/// [message]: câu tiếng Việt của máy chủ (dùng khi mã lạ).
String connectPartnerMergeError({int? status, String? code, String? message, bool network = false}) {
  if (network) return 'Không kết nối được máy chủ, thử lại sau.';
  switch (code) {
    case 'merge_login_failed':
      return 'Số điện thoại hoặc mật khẩu không đúng.';
    case 'merge_conflict':
      return 'Hai tài khoản cùng là khách của một doanh nghiệp, không gộp được. Nhờ doanh nghiệp đó xử lý trước.';
    case 'merge_linked':
      return 'Tài khoản này đã gộp vào một tài khoản ERP khác.';
    case 'merge_unsupported':
      return 'Tài khoản này không gộp tự động được.';
    case 'partner_not_ready':
      return 'Chức năng chưa sẵn sàng, thử lại sau.';
  }
  if (status == 429) return 'Thử quá nhiều lần, vui lòng đợi ít phút.';
  if (status == 400 && code == null) return 'Số điện thoại hoặc mật khẩu không đúng.';
  final m = message?.trim() ?? '';
  return m.isNotEmpty ? m : 'Không gộp được tài khoản, thử lại sau.';
}

/// Câu báo theo trạng thái xem trước (khi chưa gộp được).
String? connectPartnerMergeStatusText(ConnectPartnerMergeStatus s) => switch (s) {
  ConnectPartnerMergeStatus.ready => null,
  ConnectPartnerMergeStatus.already => 'Tài khoản này đã được gộp.',
  ConnectPartnerMergeStatus.conflict => 'Hai tài khoản cùng là khách của doanh nghiệp dưới đây, không gộp được.',
  ConnectPartnerMergeStatus.linked => 'Tài khoản này đã gộp vào một tài khoản ERP khác.',
  ConnectPartnerMergeStatus.unsupported => 'Tài khoản này không gộp tự động được.',
};
