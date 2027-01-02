/// Số điện thoại Việt Nam: MỘT định dạng cho cả app, cùng luật với máy chủ (`normalizePhone` / `localPhone` ở contracts-connect, chốt 01/01/2027).
///
/// - Chỉ nhận số DI ĐỘNG Việt Nam (sau số 0 là 3, 5, 7, 8, 9); số nước ngoài, số thiếu số 0 đầu → `null`.
/// - Gõ kiểu nào cũng được: `0366820736`, `0366 820 736`, `0366.820.736`, `(036) 682-0736`, `+84 366 820 736`, `84366820736`, `0084366820736`,
///   lỡ gõ `+84 0366…`.
/// - Người dùng luôn thấy `0366820736` (10 số, liền); dạng `+84…` chỉ dùng làm khoá tra.
///
/// Đây là NƠI DUY NHẤT của app xử lý số điện thoại (chuẩn hoá, hiển thị, che, tìm theo số). Bộ ca thử dùng chung với web / trợ lý:
/// `test/fixtures/vn-phone-test-cases.json` (chép từ web `packages/shared/vn-phone/test-cases.json`).
library;

final RegExp _separators = RegExp(r'[\s.\-()]');
final RegExp _candidate = RegExp(r'^\+?\d{9,14}$');
final RegExp _national = RegExp(r'^[35789]\d{8}$');

/// Khoá lưu/tra `+84xxxxxxxxx` của số di động Việt Nam; sai định dạng → `null`.
String? normalizeVnPhone(String? input) {
  if (input == null) return null;
  final compact = input.trim().replaceAll(_separators, '');
  if (!_candidate.hasMatch(compact)) return null;
  String national;
  if (compact.startsWith('+84')) {
    national = compact.substring(3);
  } else if (compact.startsWith('0084')) {
    national = compact.substring(4);
  } else if (compact.startsWith('84') && compact.length == 11) {
    national = compact.substring(2);
  } else if (compact.startsWith('0') && compact.length == 10) {
    national = compact.substring(1);
  } else {
    return null;
  }
  // Lỡ gõ thêm số 0 sau mã nước (`+84 0366…`): bỏ số 0 đó.
  if (national.length == 10 && national.startsWith('0')) national = national.substring(1);
  if (!_national.hasMatch(national)) return null;
  return '+84$national';
}

/// Số hiển thị / gửi đi `0xxxxxxxxx` (10 số, liền); sai định dạng → `null`.
String? localVnPhone(String? input) {
  final e164 = normalizeVnPhone(input);
  return e164 == null ? null : '0${e164.substring(3)}';
}

/// Số cho người đọc: luôn `0366820736`; giá trị không phải số Việt Nam hợp lệ (dữ liệu cũ) giữ nguyên.
String vnPhoneLabel(String phone) => localVnPhone(phone) ?? phone.trim();

/// Số che bớt, cùng dạng 10 số như máy chủ (`maskPhone`): `0366***736`.
String maskVnPhone(String phone) {
  final local = vnPhoneLabel(phone);
  if (local.length <= 6) return '***';
  final stars = local.length - 7 < 3 ? 3 : local.length - 7;
  return '${local.substring(0, 4)}${'*' * stars}${local.substring(local.length - 3)}';
}

/// Số gửi máy chủ khi đăng nhập / đổi số: khoá `+84…` khi hợp lệ, không thì giữ chữ người dùng gõ (máy chủ tự chuẩn hoá / báo lỗi chung).
String vnPhoneKeyOrRaw(String raw) => normalizeVnPhone(raw) ?? raw.trim();

/// Các chuỗi CHỮ SỐ mà một số có thể đang được lưu ở dữ liệu cũ (`0366820736`, `84366820736`, `366820736`); sai → rỗng.
List<String> storedVnPhoneDigits(String? input) {
  final local = localVnPhone(input);
  if (local == null) return const [];
  return [local, '84${local.substring(1)}', local.substring(1)];
}

/// Ô tìm theo số: [query] có từ 3 chữ số (gõ `0912…`, `912…`, `84912…`, `+84 912…` đều được) nằm trong số [stored] (dạng `0…` hoặc chữ số gốc).
bool vnPhoneMatches(String? stored, String query) {
  final digits = query.replaceAll(RegExp(r'\D'), '');
  final raw = (stored ?? '').replaceAll(RegExp(r'\D'), '');
  if (digits.length < 3 || raw.isEmpty) return false;
  final local = localVnPhone(stored) ?? (raw.startsWith('84') ? '0${raw.substring(2)}' : raw);
  final typed = digits.startsWith('84') && digits.length > 3 ? '0${digits.substring(2)}' : digits;
  return local.contains(typed) || local.contains(digits) || raw.contains(digits);
}
