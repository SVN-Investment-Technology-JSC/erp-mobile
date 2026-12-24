/// Số điện thoại về dạng E.164 (`+84901234567`), cùng luật với máy chủ (`normalizePhone` ở contracts-connect): nhận `0901 234 567`, `+84 901 234 567`,
/// `84901234567`, `0084...`; số Việt Nam phải là di động (đầu 3, 5, 7, 8, 9). `null` khi không hợp lệ.
String? connectPhoneE164(String raw) {
  final compact = raw.replaceAll(RegExp(r'[\s.\-()]'), '');
  if (!RegExp(r'^\+?\d{8,17}$').hasMatch(compact)) return null;
  String digits;
  if (compact.startsWith('+')) {
    digits = compact.substring(1);
  } else if (compact.startsWith('00')) {
    digits = compact.substring(2);
  } else if (compact.startsWith('0')) {
    digits = '84${compact.substring(1)}';
  } else if (compact.startsWith('84')) {
    digits = compact;
  } else {
    return null;
  }
  if (!RegExp(r'^[1-9]\d{7,14}$').hasMatch(digits)) return null;
  if (digits.startsWith('84') && !RegExp(r'^84[35789]\d{8}$').hasMatch(digits)) return null;
  return '+$digits';
}

/// Số hiển thị kiểu Việt Nam (`+84901234567` -> `0901 234 567`); số khác giữ nguyên.
String connectPhoneLabel(String phone) {
  final e164 = connectPhoneE164(phone) ?? phone;
  final vn = RegExp(r'^\+84(\d{9})$').firstMatch(e164);
  if (vn == null) return phone;
  final local = '0${vn.group(1)}';
  return '${local.substring(0, 4)} ${local.substring(4, 7)} ${local.substring(7)}';
}

/// Số dạng che như máy chủ (`maskPhone`): giữ 3 số đầu và 3 số cuối của dạng nội địa (`0901 234 567` → `090••••567`).
String connectMaskPhone(String phone) {
  final e164 = connectPhoneE164(phone) ?? phone;
  final vn = RegExp(r'^\+84(\d{9})$').firstMatch(e164);
  final local = vn == null ? e164 : '0${vn.group(1)}';
  if (local.length <= 6) return local;
  return '${local.substring(0, 3)}${'•' * (local.length - 6)}${local.substring(local.length - 3)}';
}
