/// Email tài khoản trong tenant có dạng `<tên>@<slug>.<đuôi>`: nhãn ngay sau `@` là slug tenant, đuôi là đuôi tên
/// miền bất kỳ (`com`, `vn`, `com.vn`...). Cùng quy tắc với máy chủ (contracts-identity `tenant-email.ts`).
library;

const String kDefaultTenantEmailSuffix = 'com';

final RegExp _slugPattern = RegExp(r'^[a-z0-9]+(?:-[a-z0-9]+)*$');
final RegExp _topLevel = RegExp(r'^[a-z]{2,24}$');
const Set<String> _secondLevel = {
  'com', 'net', 'org', 'edu', 'gov', 'ac', 'co', 'int', 'info', 'biz', 'name', 'pro', 'health',
};

/// Đuôi hợp lệ: một nhãn chữ cái, hoặc hai nhãn với nhãn đầu là tên miền cấp hai quen thuộc; `invalid` không hợp lệ.
bool isValidTenantEmailSuffix(String suffix) {
  final labels = suffix.split('.');
  final top = labels.last;
  if (!_topLevel.hasMatch(top) || top == 'invalid') return false;
  if (labels.length == 1) return true;
  return labels.length == 2 && _secondLevel.contains(labels.first);
}

/// `(slug, suffix)` của email tenant, `null` khi email không phải email tenant hợp lệ.
({String slug, String suffix})? parseTenantEmail(String? email) {
  final value = email?.trim().toLowerCase() ?? '';
  final at = value.lastIndexOf('@');
  if (at <= 0) return null;
  final local = value.substring(0, at);
  if (local.contains(RegExp(r'[\s@]'))) return null;
  final domain = value.substring(at + 1);
  final dot = domain.indexOf('.');
  if (dot <= 0) return null;
  final slug = domain.substring(0, dot);
  final suffix = domain.substring(dot + 1);
  if (!_slugPattern.hasMatch(slug) || !isValidTenantEmailSuffix(suffix)) return null;
  return (slug: slug, suffix: suffix);
}

/// Slug tenant để ghép email: lấy từ email người đang đăng nhập (máy chủ đã tìm tenant đúng theo nhãn này khi đăng
/// nhập), không có thì slug của phiên nếu đúng định dạng.
String? resolveTenantSlug(String? sessionSlug, String? currentUserEmail) {
  final fromEmail = parseTenantEmail(currentUserEmail)?.slug;
  if (fromEmail != null) return fromEmail;
  final slug = sessionSlug?.trim().toLowerCase() ?? '';
  return _slugPattern.hasMatch(slug) ? slug : null;
}

/// Đuôi dùng nhiều nhất trong email của tenant `slug` (hoà thì lấy đuôi gặp trước); không có thì `fallback`.
String dominantTenantEmailSuffix(Iterable<String?> emails, String slug, {String fallback = kDefaultTenantEmailSuffix}) {
  final counts = <String, int>{};
  for (final email in emails) {
    final parsed = parseTenantEmail(email);
    if (parsed != null && parsed.slug == slug) counts[parsed.suffix] = (counts[parsed.suffix] ?? 0) + 1;
  }
  var best = fallback;
  var bestCount = 0;
  counts.forEach((suffix, count) {
    if (count > bestCount) {
      best = suffix;
      bestCount = count;
    }
  });
  return best;
}
