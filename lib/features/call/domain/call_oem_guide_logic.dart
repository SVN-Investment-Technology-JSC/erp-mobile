/// Logic thuần: nhận diện hãng máy Android và chọn nội dung hướng dẫn để cuộc gọi đến đổ chuông cả khi người dùng VUỐT TẮT app
/// khỏi đa nhiệm. Nhiều hãng (Xiaomi, Oppo, Vivo, Huawei, Samsung...) coi vuốt tắt là "buộc dừng" nên hệ thống không giao push
/// cho app nếu chưa cấp "Tự khởi động"/"Chạy nền": việc này KHÔNG bật được bằng mã, chỉ hướng dẫn người dùng bật tay.
library;

enum CallOemBrand { xiaomi, oppo, vivo, samsung, huawei, other }

/// Hãng máy theo `Build.MANUFACTURER` (và [brand] = `Build.BRAND` nếu có, vì vài máy ghi hãng con ở BRAND).
CallOemBrand callOemBrandOf(String manufacturer, {String brand = ''}) {
  final names = {manufacturer.trim().toLowerCase(), brand.trim().toLowerCase()};
  for (final name in names) {
    if (const {'xiaomi', 'redmi', 'poco', 'blackshark'}.contains(name)) return CallOemBrand.xiaomi;
    if (const {'oppo', 'realme', 'oneplus'}.contains(name)) return CallOemBrand.oppo;
    if (const {'vivo', 'iqoo'}.contains(name)) return CallOemBrand.vivo;
    if (name == 'samsung') return CallOemBrand.samsung;
    if (const {'huawei', 'honor'}.contains(name)) return CallOemBrand.huawei;
  }
  return CallOemBrand.other;
}

/// Số bước hướng dẫn của từng hãng (khoá i18n `call.oem.<hãng>.step1..N`).
int callOemStepCount(CallOemBrand brand) => switch (brand) {
      CallOemBrand.xiaomi => 4,
      CallOemBrand.oppo => 3,
      CallOemBrand.vivo => 3,
      CallOemBrand.samsung => 3,
      CallOemBrand.huawei => 2,
      CallOemBrand.other => 2,
    };

/// Nội dung hướng dẫn cho một hãng: tiêu đề, các bước, câu giải thích chung.
class CallOemGuide {
  const CallOemGuide({required this.brand, required this.titleKey, required this.stepKeys, required this.explainKey});

  final CallOemBrand brand;
  final String titleKey;
  final List<String> stepKeys;

  /// Câu giải thích ngắn: "Vuốt tắt app trên máy này có thể khiến hệ thống chặn cuộc gọi đến".
  final String explainKey;
}

CallOemGuide callOemGuideFor(CallOemBrand brand) => CallOemGuide(
      brand: brand,
      titleKey: 'call.oem.${brand.name}.title',
      stepKeys: [for (var i = 1; i <= callOemStepCount(brand); i++) 'call.oem.${brand.name}.step$i'],
      explainKey: 'call.oem.explain',
    );

/// Hãng này có hay chặn push khi vuốt tắt không (cần hộp hướng dẫn ngay sau lần đăng nhập đầu).
bool callOemNeedsGuide(CallOemBrand brand) => brand != CallOemBrand.other;

/// Tất cả khoá i18n mà hướng dẫn dùng (để test kiểm đủ vi/en).
List<String> callOemAllKeys() => [
      'call.oem.explain',
      for (final brand in CallOemBrand.values) ...[callOemGuideFor(brand).titleKey, ...callOemGuideFor(brand).stepKeys],
    ];

/// Nhắc "ngay sau đăng nhập lần đầu": chỉ khi hãng cần hướng dẫn và CHƯA từng hiện hộp hướng dẫn hãng này.
bool shouldShowOemGuideOnFirstLogin({required CallOemBrand brand, required bool alreadyShown}) =>
    callOemNeedsGuide(brand) && !alreadyShown;
