import '../../../core/utils/vn_phone.dart';

/// Số điện thoại về khoá `+84…` (cùng luật máy chủ `normalizePhone`, chỉ di động Việt Nam): `0366 820 736`, `+84 366 820 736`, `84366820736`,
/// `0084…` đều ra `+84366820736`. Số nước ngoài / sai → `null`. Dùng chung [normalizeVnPhone].
String? connectPhoneE164(String raw) => normalizeVnPhone(raw);

/// Số hiển thị: luôn `0366820736` (10 số, liền); số không hợp lệ (dữ liệu cũ) giữ nguyên.
String connectPhoneLabel(String phone) => vnPhoneLabel(phone);

/// Số dạng che như máy chủ (`maskPhone`): `0366***736`.
String connectMaskPhone(String phone) => maskVnPhone(phone);
