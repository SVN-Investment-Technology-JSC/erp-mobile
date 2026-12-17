import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

/// Một lời gọi đã ghi lại.
class RecordedRequest {
  RecordedRequest(this.method, this.uri, this.headers, this.body);
  final String method;
  final Uri uri;
  final Map<String, dynamic> headers;
  final dynamic body;

  String get path => uri.path;
  String? header(String name) {
    for (final e in headers.entries) {
      if (e.key.toLowerCase() == name.toLowerCase()) return e.value?.toString();
    }
    return null;
  }

  @override
  String toString() => '$method ${uri.path}${uri.hasQuery ? '?${uri.query}' : ''}';
}

class FakeReply {
  const FakeReply(this.status, [this.json]);
  final int status;
  final Object? json;
}

/// Máy chủ giả cho Dio (không mở socket): ghi lại lời gọi, trả theo bảng tuyến `METHOD path`.
class FakeConnectServer implements HttpClientAdapter {
  final List<RecordedRequest> requests = [];
  final Map<String, FutureOr<FakeReply> Function(RecordedRequest r)> routes = {};
  bool offline = false;

  void on(String methodAndPath, FutureOr<FakeReply> Function(RecordedRequest r) handler) => routes[methodAndPath] = handler;
  void reply(String methodAndPath, Object? json, {int status = 200}) => routes[methodAndPath] = (_) => FakeReply(status, json);

  Dio dio(String baseUrl) => Dio(BaseOptions(baseUrl: baseUrl, validateStatus: (s) => s != null && s >= 200 && s < 300))..httpClientAdapter = this;

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    dynamic body = options.data;
    if (requestStream != null) {
      final chunks = <int>[];
      await for (final c in requestStream) {
        chunks.addAll(c);
      }
      body = chunks;
      final type = options.headers.entries.where((e) => e.key.toLowerCase() == 'content-type').map((e) => e.value.toString()).firstOrNull ?? '';
      if (type.contains('json') && chunks.isNotEmpty) {
        try {
          body = jsonDecode(utf8.decode(chunks));
        } catch (_) {}
      }
    }
    final rec = RecordedRequest(options.method, options.uri, Map.of(options.headers), body);
    requests.add(rec);
    if (offline) {
      throw DioException(requestOptions: options, type: DioExceptionType.connectionError, error: 'offline');
    }
    final handler = routes['${options.method} ${options.uri.path}'];
    final r = handler == null ? const FakeReply(404, {'statusCode': 404, 'code': 'not-found', 'message': 'Không có route giả.'}) : await handler(rec);
    final payload = r.json == null ? '' : jsonEncode(r.json);
    return ResponseBody.fromString(payload, r.status, headers: {Headers.contentTypeHeader: ['application/json']});
  }

  @override
  void close({bool force = false}) {}
}
