import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/call/data/meeting_api_client.dart';

/// Máy chủ giả: ghi lại yêu cầu, trả một cuộc họp.
class _Server implements HttpClientAdapter {
  final List<RequestOptions> calls = [];

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    calls.add(options);
    return ResponseBody.fromString(
      jsonEncode({
        'id': 'm1',
        'code': 'abc123XYZ9',
        'title': 'Giao ban',
        'url': 'https://erp.svndts.com/meet/abc123XYZ9',
        'isOwner': true,
        'role': 'owner',
        'participants': [
          {'userId': 'u1', 'name': 'Lê Thị A', 'positionName': 'Kế toán', 'unitName': null},
        ],
      }),
      201,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  (MeetingApiClient, _Server) client() {
    final server = _Server();
    final dio = Dio(BaseOptions(baseUrl: 'https://erp.test'))..httpClientAdapter = server;
    return (MeetingApiClient(dio: dio), server);
  }

  test('tạo cuộc họp gửi giờ bắt đầu (ISO UTC), KHÔNG gửi endAt, và participantUserIds (bỏ trùng, bỏ rỗng)', () async {
    final (api, server) = client();
    final start = DateTime.utc(2030, 1, 2, 2);
    final info = await api.create(title: ' Giao ban ', scheduledAt: start, participantUserIds: ['u1', 'u2', 'u1', ' ']);
    final body = server.calls.single.data as Map;
    expect(server.calls.single.method, 'POST');
    expect(server.calls.single.path, '/api/platform/v1/meetings');
    expect(body['title'], 'Giao ban');
    expect(body['scheduledAt'], '2030-01-02T02:00:00.000Z');
    expect(body.containsKey('endAt'), isFalse);
    expect(body['participantUserIds'], ['u1', 'u2']);
    expect(info.participants.single.name, 'Lê Thị A');
  });

  test('không có người tham gia / không có giờ bắt đầu: không gửi participantUserIds, scheduledAt, endAt', () async {
    final (api, server) = client();
    await api.create(title: 'Tạo từ lịch');
    final body = server.calls.single.data as Map;
    expect(body.containsKey('participantUserIds'), isFalse);
    expect(body.containsKey('endAt'), isFalse);
    expect(body.containsKey('scheduledAt'), isFalse);
  });
}
