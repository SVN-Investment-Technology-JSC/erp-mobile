import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/call/domain/call_incoming_logic.dart';
import 'package:power_quality_analysis/features/call/domain/call_oem_guide_logic.dart';
import 'package:power_quality_analysis/features/call/domain/call_test_ring_logic.dart';

void main() {
  group('nhận diện hãng máy', () {
    test('Xiaomi / Redmi / POCO', () {
      for (final name in ['Xiaomi', 'xiaomi', ' Redmi ', 'POCO']) {
        expect(callOemBrandOf(name), CallOemBrand.xiaomi, reason: name);
      }
    });

    test('Oppo / Realme / OnePlus, Vivo / iQOO, Samsung, Huawei / Honor', () {
      expect(callOemBrandOf('OPPO'), CallOemBrand.oppo);
      expect(callOemBrandOf('realme'), CallOemBrand.oppo);
      expect(callOemBrandOf('OnePlus'), CallOemBrand.oppo);
      expect(callOemBrandOf('vivo'), CallOemBrand.vivo);
      expect(callOemBrandOf('iQOO'), CallOemBrand.vivo);
      expect(callOemBrandOf('samsung'), CallOemBrand.samsung);
      expect(callOemBrandOf('HUAWEI'), CallOemBrand.huawei);
      expect(callOemBrandOf('HONOR'), CallOemBrand.huawei);
    });

    test('hãng con ghi ở BRAND (manufacturer lạ) vẫn nhận ra; hãng khác là other', () {
      expect(callOemBrandOf('BBK', brand: 'realme'), CallOemBrand.oppo);
      expect(callOemBrandOf('Google', brand: 'google'), CallOemBrand.other);
      expect(callOemBrandOf(''), CallOemBrand.other);
    });
  });

  group('nội dung hướng dẫn', () {
    test('mỗi hãng có tiêu đề + các bước đúng số lượng; Xiaomi có bước khoá ở đa nhiệm', () {
      final xiaomi = callOemGuideFor(CallOemBrand.xiaomi);
      expect(xiaomi.stepKeys, hasLength(4));
      expect(xiaomi.stepKeys.first, 'call.oem.xiaomi.step1');
      expect(xiaomi.explainKey, 'call.oem.explain');
      expect(callOemGuideFor(CallOemBrand.huawei).stepKeys, hasLength(2));
      expect(callOemGuideFor(CallOemBrand.other).titleKey, 'call.oem.other.title');
    });

    test('mọi khoá i18n của hướng dẫn có ở vi và en; câu giải thích đúng nội dung yêu cầu', () {
      final vi = jsonDecode(File('assets/translations/vi.json').readAsStringSync()) as Map<String, dynamic>;
      final en = jsonDecode(File('assets/translations/en.json').readAsStringSync()) as Map<String, dynamic>;
      for (final key in callOemAllKeys()) {
        expect(vi[key], isA<String>(), reason: 'vi thiếu $key');
        expect(en[key], isA<String>(), reason: 'en thiếu $key');
      }
      expect(vi['call.oem.explain'], contains('Vuốt tắt app trên máy này có thể khiến hệ thống chặn cuộc gọi đến'));
    });

    test('hiện hộp hướng dẫn sau đăng nhập lần đầu chỉ cho hãng cần và chỉ một lần', () {
      expect(shouldShowOemGuideOnFirstLogin(brand: CallOemBrand.xiaomi, alreadyShown: false), isTrue);
      expect(shouldShowOemGuideOnFirstLogin(brand: CallOemBrand.xiaomi, alreadyShown: true), isFalse);
      expect(shouldShowOemGuideOnFirstLogin(brand: CallOemBrand.other, alreadyShown: false), isFalse);
    });

    test('Samsung và các hãng đã liệt kê đều được coi là hãng hay chặn nền', () {
      for (final maker in ['samsung', 'xiaomi', 'oppo', 'vivo', 'huawei', 'honor', 'realme', 'oneplus', 'poco', 'redmi', 'iqoo']) {
        expect(isRestrictiveOem(maker), isTrue, reason: maker);
      }
    });
  });

  group('Thử cuộc gọi đến', () {
    test('phân loại mã HTTP', () {
      expect(classifyCallTestRingStatus(200), CallTestRingResult.scheduled);
      expect(classifyCallTestRingStatus(202), CallTestRingResult.scheduled);
      expect(classifyCallTestRingStatus(404), CallTestRingResult.unsupported);
      expect(classifyCallTestRingStatus(429), CallTestRingResult.tooSoon);
      expect(classifyCallTestRingStatus(401), CallTestRingResult.failed);
      expect(classifyCallTestRingStatus(500), CallTestRingResult.failed);
      expect(classifyCallTestRingStatus(null), CallTestRingResult.failed);
      expect(kCallTestRingDelay, const Duration(seconds: 10));
    });

    test('mỗi kết quả có thông điệp i18n ở vi và en', () {
      final vi = jsonDecode(File('assets/translations/vi.json').readAsStringSync()) as Map<String, dynamic>;
      final en = jsonDecode(File('assets/translations/en.json').readAsStringSync()) as Map<String, dynamic>;
      for (final result in CallTestRingResult.values) {
        final key = callTestRingMessageKey(result);
        expect(vi.containsKey(key) && en.containsKey(key), isTrue, reason: key);
      }
    });
  });
}
