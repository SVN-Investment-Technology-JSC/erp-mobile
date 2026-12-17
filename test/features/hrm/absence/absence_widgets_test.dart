import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/features/attendance/data/models/hrm_attendance_models.dart';
import 'package:power_quality_analysis/features/hrm/absence/data/hrm_absence_service.dart';
import 'package:power_quality_analysis/features/hrm/absence/domain/absence_logic.dart';
import 'package:power_quality_analysis/features/hrm/absence/domain/absence_models.dart';
import 'package:power_quality_analysis/features/hrm/absence/presentation/absence_day_section.dart';
import 'package:power_quality_analysis/features/hrm/absence/presentation/absence_request_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeService extends HrmAbsenceService {
  final List<AbsenceReason> reasonList;
  final AbsenceShift? shift;
  final String? failWith;
  final List<Map<String, dynamic>> sent = [];

  _FakeService({
    this.reasonList = const [
      AbsenceReason(id: 'r1', name: 'Khám bệnh', paid: true),
      AbsenceReason(id: 'r2', name: 'Việc cá nhân', paid: false),
      AbsenceReason(id: 'r3', name: 'Khác', paid: false, requiresDescription: true),
    ],
    this.shift = const AbsenceShift(start: '07:30', end: '17:00', breakStart: '11:30', breakEnd: '13:00'),
    this.failWith,
  });

  @override
  Future<List<AbsenceReason>> reasons() async => reasonList;

  @override
  Future<AbsenceShift?> myShiftOn(String date) async => shift;

  @override
  Future<HrmAbsenceRequest> create(Map<String, dynamic> payload) async {
    sent.add(payload);
    if (failWith != null) throw HrmAbsenceException(failWith!);
    return HrmAbsenceRequest.fromJson({
      'id': 'new-1',
      'employeeId': 'emp-1',
      'workDate': '2026-11-03',
      'fromAt': '2026-11-03T00:30:00Z',
      'toAt': '2026-11-03T01:30:00Z',
      'durationMinutes': 60,
      'paid': true,
      'status': 'PENDING',
    });
  }
}

/// Mở sheet bằng `showAbsenceRequestSheet` trong màn có kích thước và cỡ chữ cho trước.
Future<ValueNotifier<HrmAbsenceRequest?>> _open(
  WidgetTester tester,
  _FakeService service, {
  AbsencePreset? preset,
  AbsenceProxyTarget? proxy,
  Size size = const Size(360, 740),
  double textScale = 1.0,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final result = ValueNotifier<HrmAbsenceRequest?>(null);
  await tester.pumpWidget(
    MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () async {
                result.value = await showAbsenceRequestSheet(context, preset: preset, proxy: proxy, service: service);
              },
              child: const Text('mở'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('mở'));
  await tester.pumpAndSettle();
  return result;
}

Future<void> _tapVisible(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

const _preset = AbsencePreset(date: '2026-11-03', from: '07:30', to: '08:30');

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await AppI18n.instance.init();
  });

  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('biểu mẫu tạo đơn vắng mặt', () {
    testWidgets('điền sẵn ngày và giờ từ gợi ý; chọn lý do rồi gửi', (tester) async {
      final service = _FakeService();
      final result = await _open(tester, service, preset: _preset);

      expect(find.text('03/11/2026'), findsOneWidget);
      expect(find.text('07:30'), findsOneWidget);
      expect(find.text('08:30'), findsOneWidget);
      // Lý do chỉ có tên và nhãn Có lương / Không lương.
      expect(find.text('Khám bệnh'), findsOneWidget);
      expect(find.text('Có lương'), findsOneWidget);
      expect(find.text('Không lương'), findsWidgets);
      expect(find.textContaining('Tính công'), findsNothing);

      await _tapVisible(tester, find.byKey(const ValueKey('absence-reason-r1')));
      await _tapVisible(tester, find.byKey(const ValueKey('absence-submit')));

      expect(service.sent, [
        {'fromAt': '2026-11-03T07:30', 'toAt': '2026-11-03T08:30', 'reasonId': 'r1'},
      ]);
      expect(result.value?.id, 'new-1');
      expect(find.byKey(const ValueKey('absence-submit')), findsNothing);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(kAbsenceLastReasonKey), 'r1');
    });

    testWidgets('chưa chọn lý do thì báo lỗi và không gửi', (tester) async {
      final service = _FakeService();
      await _open(tester, service, preset: _preset);
      await _tapVisible(tester, find.byKey(const ValueKey('absence-submit')));
      expect(find.text('Chọn lý do vắng mặt.'), findsOneWidget);
      expect(service.sent, isEmpty);
    });

    testWidgets('giờ về không sau giờ đi thì báo lỗi ở app, không gọi máy chủ', (tester) async {
      final service = _FakeService();
      await _open(tester, service, preset: const AbsencePreset(date: '2026-11-03', from: '09:00', to: '08:00'));
      await _tapVisible(tester, find.byKey(const ValueKey('absence-reason-r1')));
      await _tapVisible(tester, find.byKey(const ValueKey('absence-submit')));
      expect(find.text('Giờ kết thúc phải sau giờ bắt đầu.'), findsOneWidget);
      expect(service.sent, isEmpty);
    });

    testWidgets('ngoài ca thì báo lỗi theo ca của ngày', (tester) async {
      final service = _FakeService();
      await _open(tester, service, preset: const AbsencePreset(date: '2026-11-03', from: '06:00', to: '08:00'));
      await _tapVisible(tester, find.byKey(const ValueKey('absence-reason-r1')));
      await _tapVisible(tester, find.byKey(const ValueKey('absence-submit')));
      expect(find.text('Khoảng vắng phải nằm trong ca làm việc (07:30 - 17:00).'), findsOneWidget);
      expect(service.sent, isEmpty);
    });

    testWidgets('lý do "Khác" bắt buộc mô tả', (tester) async {
      final service = _FakeService();
      await _open(tester, service, preset: _preset);
      await _tapVisible(tester, find.byKey(const ValueKey('absence-reason-r3')));
      await _tapVisible(tester, find.byKey(const ValueKey('absence-submit')));
      expect(find.text('Nhập mô tả cho lý do này.'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('absence-description')), 'Việc riêng');
      await _tapVisible(tester, find.byKey(const ValueKey('absence-submit')));
      expect(service.sent.single['description'], 'Việc riêng');
    });

    testWidgets('hiện nguyên văn lỗi tiếng Việt của máy chủ và giữ biểu mẫu để sửa', (tester) async {
      final service = _FakeService(failWith: 'Trùng khoảng giờ với đơn nghỉ phép đã có');
      final result = await _open(tester, service, preset: _preset);
      await _tapVisible(tester, find.byKey(const ValueKey('absence-reason-r1')));
      await _tapVisible(tester, find.byKey(const ValueKey('absence-submit')));
      expect(find.text('Trùng khoảng giờ với đơn nghỉ phép đã có'), findsOneWidget);
      expect(find.byKey(const ValueKey('absence-submit')), findsOneWidget);
      expect(result.value, isNull);
    });

    testWidgets('nhớ lý do dùng gần nhất', (tester) async {
      SharedPreferences.setMockInitialValues({kAbsenceLastReasonKey: 'r2'});
      final service = _FakeService();
      await _open(tester, service, preset: _preset);
      await _tapVisible(tester, find.byKey(const ValueKey('absence-submit')));
      expect(service.sent.single['reasonId'], 'r2');
    });

    testWidgets('lý do nhớ không còn trong danh mục thì không tự chọn', (tester) async {
      SharedPreferences.setMockInitialValues({kAbsenceLastReasonKey: 'đã-xoá'});
      final service = _FakeService();
      await _open(tester, service, preset: _preset);
      await _tapVisible(tester, find.byKey(const ValueKey('absence-submit')));
      expect(find.text('Chọn lý do vắng mặt.'), findsOneWidget);
    });

    testWidgets('qua nửa đêm: gửi giờ kết thúc sang ngày hôm sau', (tester) async {
      final service = _FakeService(shift: const AbsenceShift(start: '22:00', end: '06:00'));
      await _open(tester, service, preset: const AbsencePreset(date: '2026-11-03', from: '23:00', to: '01:00'));
      await _tapVisible(tester, find.byKey(const ValueKey('absence-reason-r1')));
      await _tapVisible(tester, find.byKey(const ValueKey('absence-submit')));
      expect(service.sent.single['fromAt'], '2026-11-03T23:00');
      expect(service.sent.single['toAt'], '2026-11-04T01:00');
    });

    testWidgets('tạo hộ: bắt buộc lý do tạo hộ rồi gửi kèm nhân viên', (tester) async {
      final service = _FakeService();
      await _open(
        tester,
        service,
        preset: _preset,
        proxy: const AbsenceProxyTarget(employeeId: 'emp-9', employeeName: 'Nguyễn Văn A', employeeCode: 'NV009'),
      );
      expect(find.textContaining('Nguyễn Văn A (NV009)'), findsOneWidget);
      await _tapVisible(tester, find.byKey(const ValueKey('absence-reason-r1')));
      await _tapVisible(tester, find.byKey(const ValueKey('absence-submit')));
      expect(find.text('Nhập lý do tạo hộ.'), findsOneWidget);
      expect(service.sent, isEmpty);
      await tester.enterText(find.byKey(const ValueKey('absence-proxy-reason')), 'HR nhập hộ');
      await _tapVisible(tester, find.byKey(const ValueKey('absence-submit')));
      expect(service.sent.single['employeeId'], 'emp-9');
      expect(service.sent.single['onBehalfReason'], 'HR nhập hộ');
    });

    testWidgets('chưa có lý do nào thì báo ngắn', (tester) async {
      await _open(tester, _FakeService(reasonList: const []), preset: _preset);
      expect(find.byKey(const ValueKey('absence-no-reasons')), findsOneWidget);
    });

    for (final size in const [Size(320, 568), Size(360, 640), Size(768, 1024)]) {
      testWidgets('không tràn ở ${size.width.toInt()}dp, chữ hệ thống 1.2x, có bàn phím và lỗi', (tester) async {
        final service = _FakeService(failWith: 'Khoảng vắng phải nằm trong ca làm việc (07:30 - 17:00) và không trùng đơn khác');
        await _open(
          tester,
          service,
          preset: _preset,
          proxy: const AbsenceProxyTarget(employeeId: 'e', employeeName: 'Nguyễn Thị Một Cái Tên Rất Dài Để Thử', employeeCode: 'NV0001'),
          size: size,
          textScale: 1.2,
        );
        await _tapVisible(tester, find.byKey(const ValueKey('absence-reason-r3')));
        await tester.enterText(find.byKey(const ValueKey('absence-proxy-reason')), 'HR nhập hộ');
        await tester.enterText(find.byKey(const ValueKey('absence-description')), 'Việc riêng');
        await _tapVisible(tester, find.byKey(const ValueKey('absence-submit')));
        expect(find.byKey(const ValueKey('absence-error')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('nút tạo đơn ở ngày công', () {
    HrmBoardDay day(Map<String, dynamic> extra) => HrmBoardDay.fromJson({
          'date': '2026-11-03',
          'kind': 'WORK',
          'status': 'LATE',
          ...extra,
        });

    Future<void> pump(WidgetTester tester, Widget child, {Size size = const Size(320, 568), double scale = 1.2}) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, c) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
            child: c!,
          ),
          home: Scaffold(body: SingleChildScrollView(padding: const EdgeInsets.all(16), child: child)),
        ),
      );
    }

    testWidgets('mỗi gợi ý một nút; bấm trả đúng khoảng giờ', (tester) async {
      AbsenceSuggestion? tapped;
      await pump(
        tester,
        AbsenceDaySection(
          day: day({
            'lateMinutes': 60,
            'absenceSuggestions': [
              {'kind': 'LATE', 'from': '07:30', 'to': '08:30'},
              {'kind': 'GAP', 'from': '09:00', 'to': '10:00'},
            ],
          }),
          onCreate: (s) => tapped = s,
        ),
      );
      expect(find.textContaining('Tạo đơn vắng mặt · đi trễ 07:30 – 08:30'), findsOneWidget);
      expect(find.textContaining('ra ngoài giữa ca 09:00 – 10:00'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('absence-suggestion-1')));
      expect(tapped, const AbsenceSuggestion(kind: AbsenceSuggestionKind.gap, from: '09:00', to: '10:00'));
      expect(tester.takeException(), isNull);
    });

    testWidgets('không có quyền tạo (onCreate null) thì không hiện nút nhưng vẫn hiện số', (tester) async {
      await pump(
        tester,
        AbsenceDaySection(
          day: day({
            'lateMinutes': 60,
            'absenceSuggestions': [
              {'kind': 'LATE', 'from': '07:30', 'to': '08:30'},
            ],
          }),
        ),
      );
      expect(find.byKey(const ValueKey('absence-suggestions')), findsNothing);
      expect(find.text('Vắng không phép'), findsOneWidget);
      expect(find.text('1 giờ'), findsOneWidget);
    });

    testWidgets('chỉ hai nhóm có lương / không lương cộng vắng không phép', (tester) async {
      await pump(
        tester,
        AbsenceDaySection(
          day: day({
            'status': 'PRESENT',
            'lateMinutes': 10,
            'gapMinutes': 20,
            'absence': {'workMinutes': 60, 'paidMinutes': 60, 'unpaidMinutes': 45, 'authorizedMinutes': 105},
            'requests': [
              {
                'kind': 'ABSENCE',
                'id': 'x',
                'status': 'APPROVED',
                'fromAt': '2026-11-03T00:30:00Z',
                'toAt': '2026-11-03T01:30:00Z',
                'reasonName': 'Khám bệnh',
                'absenceTreatment': 'PAID',
              },
              {
                'kind': 'ABSENCE',
                'id': 'y',
                'status': 'PENDING',
                'fromAt': '2026-11-03T02:00:00Z',
                'toAt': '2026-11-03T03:00:00Z',
                'reasonName': 'Việc cá nhân',
                'absenceTreatment': 'UNPAID',
              },
            ],
          }),
          onCreate: (_) {},
        ),
      );
      expect(find.text('Vắng có lương'), findsOneWidget);
      expect(find.text('1 giờ'), findsOneWidget); // paidMinutes, không cộng thêm workMinutes
      expect(find.text('Vắng không lương'), findsOneWidget);
      expect(find.text('45 phút'), findsOneWidget);
      expect(find.text('Vắng không phép'), findsOneWidget);
      expect(find.text('30 phút'), findsOneWidget); // 10 + 20
      expect(find.text('Vắng 07:30–08:30 · Khám bệnh · có lương'), findsOneWidget);
      expect(find.text('Vắng 09:00–10:00 · Việc cá nhân · chờ duyệt'), findsOneWidget);
      expect(find.textContaining('Tính công'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('ngày vắng cả ca không đơn hiện "Nghỉ không lương · không phép"', (tester) async {
      await pump(tester, AbsenceDaySection(day: day({'status': 'ABSENT', 'absentMinutes': 480, 'absentDays': 1})));
      expect(find.text('Nghỉ không lương · không phép'), findsOneWidget);
      expect(find.text('8 giờ'), findsOneWidget);
    });

    testWidgets('vắng nửa ca: ghi ngưỡng N phút từ cấu hình và cộng vào vắng không phép', (tester) async {
      await pump(
        tester,
        AbsenceDaySection(
          day: day({
            'lateMinutes': 60,
            'halfDayAbsent': {'late': true, 'early': false, 'extraMinutes': 60},
          }),
          thresholdLoader: () async => const AbsenceHalfDayThresholds(lateAfter: 30),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Trễ quá 30 phút: tính vắng nửa ca'), findsOneWidget);
      expect(find.text('2 giờ'), findsOneWidget); // 60 trễ + 60 vắng nửa ca
      expect(tester.takeException(), isNull);
    });

    testWidgets('vắng nửa ca: lỗi đọc cấu hình thì ghi "quá ngưỡng"', (tester) async {
      await pump(
        tester,
        AbsenceDaySection(
          day: day({
            'halfDayAbsent': {'late': false, 'early': true, 'extraMinutes': 120},
          }),
          thresholdLoader: () async => throw Exception('mạng'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Về sớm quá ngưỡng: tính vắng nửa ca'), findsOneWidget);
    });

    testWidgets('ngày bình thường không hiện gì', (tester) async {
      await pump(tester, AbsenceDaySection(day: day({'status': 'PRESENT'}), onCreate: (_) {}));
      expect(find.byKey(const ValueKey('absence-day-section')), findsNothing);
    });

    for (final size in const [Size(320, 568), Size(768, 1024)]) {
      testWidgets('không tràn ở ${size.width.toInt()}dp với chữ 1.2x', (tester) async {
        await pump(
          tester,
          AbsenceDaySection(
            day: day({
              'lateMinutes': 95,
              'earlyLeaveMinutes': 95,
              'gapMinutes': 95,
              'absentMinutes': 480,
              'absence': {'workMinutes': 90, 'paidMinutes': 0, 'unpaidMinutes': 135, 'authorizedMinutes': 225},
              'absenceSuggestions': [
                {'kind': 'LATE', 'from': '07:30', 'to': '09:05'},
                {'kind': 'EARLY', 'from': '15:25', 'to': '17:00'},
                {'kind': 'GAP', 'from': '09:00', 'to': '10:35'},
                {'kind': 'ABSENT', 'from': '22:00', 'to': '06:00'},
              ],
            }),
            onCreate: (_) {},
          ),
          size: size,
        );
        expect(tester.takeException(), isNull);
      });
    }
  });
}
