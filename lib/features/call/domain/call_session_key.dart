/// Khoá phiên cuộc gọi của NHÂN VIÊN, dùng để biết có phải gắn lại [CallService] (dừng phiên cũ — cúp cuộc đang gọi — rồi dựng
/// phiên mới) hay không.
///
/// Chỉ theo người dùng (id không phân biệt hoa thường), KHÔNG theo công ty: trước đây khoá có thêm `tenantId ?? tenantSlug`, mà
/// mã công ty có thể đổi giữa chừng (khởi động chỉ có slug, làm mới phiên xong mới có id), khoá đổi → gắn lại → cuộc gọi đang
/// diễn ra bị cúp ("bấm nghe vài giây tự tắt"). Id người dùng là UUID duy nhất toàn hệ thống nên đủ phân biệt phiên.
String? staffCallSessionKey({required bool loggedIn, required String? userId}) {
  final id = userId?.trim().toLowerCase() ?? '';
  if (!loggedIn || id.isEmpty) return null;
  return 'staff|$id';
}
