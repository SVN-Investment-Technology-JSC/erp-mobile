import 'package:power_quality_analysis/features/connect/data/api/api_connect_repositories.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_models.dart';

/// Lời gọi đã ghi của [RecordingTransport].
typedef RecordedCall = ({String method, String path, Object? data, Map<String, dynamic>? query});

/// Đường gửi giả của [ApiConnectChatRepository]: ghi lời gọi, trả theo [reply] (mặc định `{}`).
class RecordingTransport implements ConnectChatTransport {
  RecordingTransport({this.staffSide = false, this.selfId = 'me'});
  @override
  final bool staffSide;
  @override
  final String selfId;
  final List<RecordedCall> calls = [];
  Object? Function(String method, String path)? reply;

  @override
  Future<dynamic> call(String method, String path, {Object? data, Map<String, dynamic>? query}) async {
    calls.add((method: method, path: path, data: data, query: query));
    return reply?.call(method, path) ?? <String, dynamic>{};
  }

  @override
  Future<void> putSigned(String url, List<int> bytes, Map<String, String> headers) async {}
  @override
  Stream<ConnectEvent> events() => const Stream.empty();
  @override
  void emit(String event, Object data) {}
}

