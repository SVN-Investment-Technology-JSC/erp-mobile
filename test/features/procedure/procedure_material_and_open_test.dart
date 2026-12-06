import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/procedure/data/models/procedure_models.dart';
import 'package:power_quality_analysis/features/procedure/presentation/screens/procedure_screen.dart';
import 'package:power_quality_analysis/features/procedure/presentation/services/procedure_runtime_api.dart';

class _StubAdapter implements HttpClientAdapter {
  final int statusCode;
  final Map<String, dynamic> body;
  RequestOptions? last;

  _StubAdapter({required this.statusCode, required this.body});

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    last = options;
    return ResponseBody.fromString(jsonEncode(body), statusCode, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

Map<String, dynamic> _instanceJson() => {
      'id': 'I1',
      'code': 'PR-1',
      'title': 'Bảo trì máy',
      'status': 'running',
      'currentStepId': 'S1',
      'sourceId': 'P0',
      'startedAt': '2026-12-01T00:00:00Z',
      'steps': [
        {
          'id': 'S1',
          'key': 'k',
          'order': 1,
          'name': 'Thay dầu',
          'status': 'active',
          'materials': [
            {'materialCode': 'DAU', 'quantity': 2, 'materialName': 'Dầu nhớt', 'unit': 'lít'},
            {'materialCode': 'LOC', 'quantity': 1.5},
          ],
          'materialCheck': {
            'state': 'short',
            'checkedAt': '2026-12-02T03:04:00Z',
            'lines': [
              {'materialCode': 'DAU', 'required': 2, 'available': 0, 'short': 2},
            ],
          },
          'materialReservations': ['RS-1'],
        },
      ],
    };

void main() {
  group('Vật tư của bước', () {
    test('đọc vật tư, kết quả kiểm tồn, phiếu giữ hàng và hồ sơ mẹ', () {
      final instance = ProcedureInstance.fromJson(_instanceJson());
      expect(instance.sourceId, 'P0');
      final step = instance.steps.single;
      expect(step.materials.map((m) => m.displayName), ['Dầu nhớt', 'LOC']);
      expect(step.materialCheck?.isShort, isTrue);
      expect(step.materialCheck?.lineFor('DAU')?.short, 2);
      expect(step.materialCheck?.lineFor('LOC'), isNull);
      expect(step.materialReservations, ['RS-1']);
    });

    test('bước không có vật tư thì danh sách rỗng, chưa kiểm thì null', () {
      final json = _instanceJson();
      (json['steps'] as List).first
        ..remove('materials')
        ..remove('materialCheck')
        ..remove('materialReservations');
      json.remove('sourceId');
      final instance = ProcedureInstance.fromJson(json);
      expect(instance.steps.single.materials, isEmpty);
      expect(instance.steps.single.materialCheck, isNull);
      expect(instance.sourceId, isNull);
    });

    test('số lượng gọn', () {
      expect(formatProcedureQuantity(2), '2');
      expect(formatProcedureQuantity(1.5), '1.5');
    });

    test('Kiểm lại tồn kho gọi đúng POST material-check và trả hồ sơ mới', () async {
      final dio = Dio(BaseOptions(baseUrl: 'https://erp.test'));
      final adapter = _StubAdapter(statusCode: 200, body: _instanceJson());
      dio.httpClientAdapter = adapter;
      final res = await ProcedureRuntimeApi.recheckMaterials(dio, instanceId: 'I1');
      expect(adapter.last?.method, 'POST');
      expect(adapter.last?.path, '/api/procedure/v1/instances/I1/material-check');
      expect(res.isSuccess, isTrue);
      expect(res.instance?.id, 'I1');
    });

    test('Kiểm lại tồn kho báo lỗi của máy chủ', () async {
      final dio = Dio(BaseOptions(baseUrl: 'https://erp.test'));
      dio.httpClientAdapter = _StubAdapter(statusCode: 403, body: {'message': 'Không có quyền'});
      final res = await ProcedureRuntimeApi.recheckMaterials(dio, instanceId: 'I1');
      expect(res.isSuccess, isFalse);
      expect(res.errorMessage, 'Không có quyền');
    });
  });

  group('ProcedureScreen mở hồ sơ từ thông báo', () {
    test('chuẩn hoá mã hồ sơ', () {
      expect(ProcedureScreen.normalizeInstanceId(null), isNull);
      expect(ProcedureScreen.normalizeInstanceId('  '), isNull);
      expect(ProcedureScreen.normalizeInstanceId('abc'), 'abc');
      expect(ProcedureScreen.normalizeInstanceId(' abc:step.done '), 'abc');
      expect(ProcedureScreen.normalizeInstanceId(':x'), isNull);
    });
    test('mặc định không mở hồ sơ nào (giữ hành vi cũ)', () {
      const screen = ProcedureScreen();
      expect(screen.initialInstanceId, isNull);
      expect(screen.initialTab, 1);
    });
  });
}
