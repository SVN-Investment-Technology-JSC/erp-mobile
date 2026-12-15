import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/shared_docs/data/nas_link_service.dart';
import 'package:power_quality_analysis/features/shared_docs/domain/shared_nas_link.dart';

void main() {
  final service = NasLinkService.instance;
  late List<String> calls;

  setUp(() {
    service.resetCache();
    service.originOf = () => 'https://erp.example.vn';
    calls = [];
    service.fetcher = (share, path) async {
      calls.add('$share|$path');
      return const NasLinkPreview(status: 'ok', name: 'a.pdf');
    };
  });

  test('nhận diện theo host của bản app đang chạy và host công khai mặc định; host lạ là liên kết thường', () {
    expect(service.parse('https://erp.example.vn/modules/shared/nas?share=SAVINA&path=a'), const NasLinkTarget('SAVINA', 'a'));
    expect(service.parse('https://erp.svndts.com/modules/shared/nas?share=SAVINA'), const NasLinkTarget('SAVINA', ''));
    expect(service.parse('https://khac.example.com/modules/shared/nas?share=SAVINA'), isNull);
    expect(service.parse('https://erp.example.vn/modules/shared/nas'), isNull);
  });

  test('dựng liên kết để sao chép bằng gốc ERP của app', () {
    expect(service.link(const NasLinkTarget('PHÒNG OM', 'Hồ sơ/Báo giá.pdf')), 'https://erp.example.vn/modules/shared/nas?share=PH%C3%92NG%20OM&path=H%E1%BB%93%20s%C6%A1/B%C3%A1o%20gi%C3%A1.pdf');
  });

  test('hỏi nhanh: hai lần cùng liên kết chỉ gọi máy chủ một lần; lỗi không nhớ', () async {
    const t = NasLinkTarget('SAVINA', 'A/b.pdf');
    final results = await Future.wait([service.preview(t), service.preview(t)]);
    expect(results.every((r) => r?.name == 'a.pdf'), isTrue);
    expect(calls, ['SAVINA|A/b.pdf']);

    service.resetCache();
    calls.clear();
    var fail = true;
    service.fetcher = (share, path) async {
      calls.add(path);
      if (fail) throw Exception('mạng');
      return const NasLinkPreview(status: 'no_access');
    };
    expect(await service.preview(t), isNull);
    await Future<void>.delayed(Duration.zero);
    fail = false;
    expect((await service.preview(t))?.status, 'no_access');
    expect(calls.length, 2);
  });

  test('tối đa 3 lần hỏi cùng lúc', () async {
    var inFlight = 0;
    var peak = 0;
    final gates = <Completer<void>>[];
    service.fetcher = (share, path) async {
      inFlight++;
      if (inFlight > peak) peak = inFlight;
      final gate = Completer<void>();
      gates.add(gate);
      await gate.future;
      inFlight--;
      return const NasLinkPreview(status: 'ok');
    };
    final all = Future.wait([for (var i = 0; i < 8; i++) service.preview(NasLinkTarget('S', 'f$i'))]);
    for (var round = 0; round < 20 && gates.length < 8; round++) {
      await Future<void>.delayed(Duration.zero);
      for (final g in gates.where((g) => !g.isCompleted)) {
        g.complete();
      }
    }
    await all;
    expect(peak, 3);
    expect(gates.length, 8);
  });
}
