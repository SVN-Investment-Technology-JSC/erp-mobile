/// Danh bạ nhân viên trong Mạng nội bộ (web: trang danh bạ; API `GET /api/social/v1/directory`).
///
/// Số điện thoại, phòng ban, chức danh lấy từ hồ sơ nhân sự (backend lo). Mobile tải cả danh sách một lần rồi tìm/lọc/nhóm ngay
/// trên máy, nên toàn bộ phần xử lý ở đây là hàm thuần (có test).
library;

/// Tên mục trong ngăn điều hướng và tiêu đề màn hình. Đổi một chỗ này nếu web đặt tên khác.
const String socialDirectoryTitle = 'Danh bạ';

/// Nhãn nhóm cho người chưa có phòng ban.
const String socialDirectoryNoUnit = 'Chưa có phòng ban';

String? _clean(Object? value) {
  final text = value?.toString().trim().replaceAll(RegExp(r'\s+'), ' ') ?? '';
  return text.isEmpty ? null : text;
}

/// Một nhân viên trong danh bạ.
class SocialDirectoryPerson {
  final String userId;
  final String name;
  final String? employeeCode;
  final String? position;
  final String? unitName;
  final String? phone;
  final String? email;

  const SocialDirectoryPerson({
    required this.userId,
    required this.name,
    this.employeeCode,
    this.position,
    this.unitName,
    this.phone,
    this.email,
  });

  /// Chịu lỗi: trường thiếu/null/sai kiểu thì bỏ qua. Trả null khi không có cả id lẫn tên (không dùng được).
  static SocialDirectoryPerson? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final id = _clean(raw['userId'] ?? raw['id']) ?? '';
    final name = _clean(raw['displayName'] ?? raw['name'] ?? raw['fullName']) ?? '';
    if (id.isEmpty && name.isEmpty) return null;
    return SocialDirectoryPerson(
      userId: id,
      name: name.isEmpty ? 'Nhân sự' : name,
      employeeCode: _clean(raw['employeeCode']),
      position: _clean(raw['position'] ?? raw['positionName']),
      unitName: _clean(raw['unitName']),
      phone: _clean(raw['phone']),
      email: _clean(raw['email']),
    );
  }

  bool get hasPhone => (phone ?? '').isNotEmpty && RegExp(r'\d').hasMatch(phone!);

  /// Số để gọi/nhắn: chỉ chữ số, giữ `+` đầu.
  String get dialNumber => socialDirectoryDialNumber(phone ?? '');

  /// Chức danh · phòng ban, bỏ phần trống.
  String get subtitle => [?position, ?unitName].join(' · ');

  /// Nhóm theo phòng ban (người chưa có phòng ban vào [socialDirectoryNoUnit]).
  String get unitLabel => unitName ?? socialDirectoryNoUnit;

  /// Tên gọi (từ cuối của họ tên), dùng để sắp và nhóm A–Z kiểu Việt Nam.
  String get givenName {
    final parts = name.split(' ').where((p) => p.isNotEmpty).toList();
    return parts.isEmpty ? name : parts.last;
  }
}

/// Toàn bộ danh bạ do máy chủ trả.
class SocialDirectory {
  final List<SocialDirectoryPerson> people;
  final DateTime? generatedAt;

  const SocialDirectory({this.people = const [], this.generatedAt});

  /// Nhận cả dạng `{data: {people}}` lẫn `{people}`; phần tử hỏng bị bỏ.
  factory SocialDirectory.fromJson(Object? json) {
    Object? root = json;
    if (root is Map && root['data'] is Map) root = root['data'];
    if (root is! Map) return const SocialDirectory();
    final list = root['people'];
    final people = <SocialDirectoryPerson>[
      if (list is List)
        for (final entry in list) ?SocialDirectoryPerson.tryParse(entry),
    ];
    return SocialDirectory(
      people: people,
      generatedAt: DateTime.tryParse(root['generatedAt']?.toString() ?? '')?.toLocal(),
    );
  }
}

// ----------------------------------------------------------------------------------------------- Tìm, lọc

const Map<String, String> _foldGroups = {
  'a': 'àáạảãâầấậẩẫăằắặẳẵ',
  'e': 'èéẹẻẽêềếệểễ',
  'i': 'ìíịỉĩ',
  'o': 'òóọỏõôồốộổỗơờớợởỡ',
  'u': 'ùúụủũưừứựửữ',
  'y': 'ỳýỵỷỹ',
  'd': 'đ',
};

final Map<String, String> _foldMap = {
  for (final entry in _foldGroups.entries)
    for (final ch in entry.value.split('')) ch: entry.key,
};

/// Bỏ dấu tiếng Việt và chữ hoa: "Nguyễn Đăng" → "nguyen dang".
String socialDirectoryFold(String text) {
  final buffer = StringBuffer();
  for (final ch in text.toLowerCase().split('')) {
    buffer.write(_foldMap[ch] ?? ch);
  }
  return buffer.toString();
}

/// Số để gọi: bỏ khoảng trắng, chấm, gạch, ngoặc; giữ `+` đầu.
String socialDirectoryDialNumber(String raw) {
  final trimmed = raw.trim();
  final digits = trimmed.replaceAll(RegExp(r'[^0-9]'), '');
  return trimmed.startsWith('+') ? '+$digits' : digits;
}

/// Ô tìm chỉ gồm chữ số (kèm khoảng trắng, chấm, gạch, ngoặc, `+`) và đủ dài thì tìm theo số điện thoại / mã.
bool _isNumericQuery(String query) => RegExp(r'^[\d\s.\-()+]+$').hasMatch(query) && RegExp(r'\d{2,}').hasMatch(query);

/// Người này có khớp ô tìm không. Ô tìm trống thì khớp tất cả.
///
/// - Chỉ toàn số: khớp một đoạn của số điện thoại (bỏ qua khoảng trắng, chấm, gạch) hoặc mã nhân viên.
/// - Còn lại: mọi từ gõ vào đều phải xuất hiện (không phân biệt dấu) trong tên, chức danh, phòng ban, mã nhân viên hoặc email.
bool socialDirectoryMatches(SocialDirectoryPerson person, String query) {
  final raw = query.trim();
  if (raw.isEmpty) return true;
  if (_isNumericQuery(raw)) {
    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    final phone = person.phone == null ? '' : person.phone!.replaceAll(RegExp(r'[^0-9]'), '');
    final code = person.employeeCode == null ? '' : socialDirectoryFold(person.employeeCode!);
    return phone.contains(digits) || code.contains(digits);
  }
  final haystack = socialDirectoryFold(
    [person.name, person.position, person.unitName, person.employeeCode, person.email].whereType<String>().join(' '),
  );
  final tokens = socialDirectoryFold(raw).split(RegExp(r'\s+')).where((t) => t.isNotEmpty);
  return tokens.every(haystack.contains);
}

/// Lọc theo ô tìm và (nếu có) phòng ban. `unit` null là tất cả.
List<SocialDirectoryPerson> socialDirectoryFilter(
  List<SocialDirectoryPerson> people, {
  String query = '',
  String? unit,
}) => [
  for (final person in people)
    if ((unit == null || person.unitLabel == unit) && socialDirectoryMatches(person, query)) person,
];

/// Số người theo phòng ban, phòng đông nhất lên trước, "Chưa có phòng ban" luôn ở cuối.
List<MapEntry<String, int>> socialDirectoryUnitCounts(List<SocialDirectoryPerson> people) {
  final counts = <String, int>{};
  for (final person in people) {
    counts.update(person.unitLabel, (n) => n + 1, ifAbsent: () => 1);
  }
  final entries = counts.entries.toList()
    ..sort((a, b) {
      if (a.key == socialDirectoryNoUnit) return 1;
      if (b.key == socialDirectoryNoUnit) return -1;
      final byCount = b.value.compareTo(a.value);
      return byCount != 0 ? byCount : socialDirectoryFold(a.key).compareTo(socialDirectoryFold(b.key));
    });
  return entries;
}

// ---------------------------------------------------------------------------------------------- Nhóm

/// Cách nhóm danh sách.
enum SocialDirectoryGrouping { unit, letter }

/// Một nhóm (phòng ban hoặc chữ cái) kèm người trong nhóm.
class SocialDirectoryGroup {
  final String title;
  final List<SocialDirectoryPerson> people;

  const SocialDirectoryGroup(this.title, this.people);
}

int _byGivenName(SocialDirectoryPerson a, SocialDirectoryPerson b) {
  final given = socialDirectoryFold(a.givenName).compareTo(socialDirectoryFold(b.givenName));
  return given != 0 ? given : socialDirectoryFold(a.name).compareTo(socialDirectoryFold(b.name));
}

/// Chữ cái đầu của tên gọi, in hoa, bỏ dấu (Đ gộp vào D); ký tự không phải chữ thì `#`.
String socialDirectoryLetter(SocialDirectoryPerson person) {
  final folded = socialDirectoryFold(person.givenName);
  if (folded.isEmpty) return '#';
  final first = folded[0].toUpperCase();
  return RegExp(r'[A-Z]').hasMatch(first) ? first : '#';
}

/// Chia danh sách đã lọc thành các nhóm để vẽ tiêu đề dính. Trong nhóm sắp theo tên gọi rồi họ tên.
/// Nhóm phòng ban: phòng đông trước, "Chưa có phòng ban" cuối. Nhóm chữ cái: A–Z, `#` cuối.
List<SocialDirectoryGroup> socialDirectoryGroups(List<SocialDirectoryPerson> people, SocialDirectoryGrouping grouping) {
  final buckets = <String, List<SocialDirectoryPerson>>{};
  for (final person in people) {
    final key = grouping == SocialDirectoryGrouping.unit ? person.unitLabel : socialDirectoryLetter(person);
    buckets.putIfAbsent(key, () => []).add(person);
  }
  final keys = buckets.keys.toList();
  if (grouping == SocialDirectoryGrouping.unit) {
    keys.sort((a, b) {
      if (a == socialDirectoryNoUnit) return 1;
      if (b == socialDirectoryNoUnit) return -1;
      final byCount = buckets[b]!.length.compareTo(buckets[a]!.length);
      return byCount != 0 ? byCount : socialDirectoryFold(a).compareTo(socialDirectoryFold(b));
    });
  } else {
    keys.sort((a, b) {
      if (a == '#') return 1;
      if (b == '#') return -1;
      return a.compareTo(b);
    });
  }
  return [
    for (final key in keys) SocialDirectoryGroup(key, buckets[key]!..sort(_byGivenName)),
  ];
}
