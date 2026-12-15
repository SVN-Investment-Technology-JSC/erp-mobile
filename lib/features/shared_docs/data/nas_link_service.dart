import 'dart:async';
import 'dart:collection';

import '../../../core/config/app_environment.dart';
import '../../call/domain/meeting_logic.dart' show kMeetingWebHost;
import '../domain/shared_nas_link.dart';
import 'shared_repository.dart';

/// Liên kết Kho NAS trong app: nhận diện (đúng host ERP), dựng liên kết để sao chép, hỏi nhanh tên/loại (kiểm quyền ở máy chủ).
///
/// Hỏi nhanh được nhớ ngắn (60 giây) theo từng liên kết, gộp các lần hỏi trùng và tối đa 3 lần cùng lúc để cuộn qua nhiều tin có liên kết
/// không dội máy chủ. Lỗi mạng/máy chủ trả `null` (thẻ rơi về liên kết thường, không nói "không có quyền" khi chưa biết).
class NasLinkService {
  NasLinkService._();
  static final NasLinkService instance = NasLinkService._();

  static const _ttl = Duration(seconds: 60);
  static const _maxParallel = 3;

  /// Gốc ERP của bản app đang chạy (thay được khi thử nghiệm).
  String Function() originOf = () => AppEnvironment.apiBaseUrl;

  /// Cách hỏi máy chủ (thay được khi thử nghiệm).
  Future<NasLinkPreview> Function(String share, String path) fetcher = (share, path) => SharedRepository.instance.nasLinkPreview(share, path);

  final Map<String, ({DateTime at, Future<NasLinkPreview?> value})> _cache = {};
  final Queue<void Function()> _waiting = Queue();
  int _running = 0;

  /// Host được coi là ERP của mình: host của bản app đang chạy và host công khai mặc định.
  Set<String> get hosts {
    final own = Uri.tryParse(originOf())?.host.toLowerCase() ?? '';
    return {kMeetingWebHost, if (own.isNotEmpty) own};
  }

  NasLinkTarget? parse(String href) => parseNasLink(href, hosts: hosts);

  /// Liên kết tuyệt đối để dán vào tin nhắn.
  String link(NasLinkTarget target) => buildNasLink(originOf(), target);

  Future<NasLinkPreview?> preview(NasLinkTarget target) {
    final key = '${target.share}\u0000${target.path}';
    final hit = _cache[key];
    if (hit != null && DateTime.now().difference(hit.at) < _ttl) return hit.value;
    final value = _schedule(() async {
      try {
        return await fetcher(target.share, target.path);
      } catch (_) {
        return null;
      }
    });
    _cache[key] = (at: DateTime.now(), value: value);
    // Lỗi không nhớ: lần sau hỏi lại.
    unawaited(value.then((r) {
      if (r == null && identical(_cache[key]?.value, value)) _cache.remove(key);
    }));
    return value;
  }

  Future<T> _schedule<T>(Future<T> Function() task) {
    final done = Completer<T>();
    void start() {
      _running++;
      task().then(done.complete, onError: done.completeError).whenComplete(() {
        _running--;
        if (_waiting.isNotEmpty) _waiting.removeFirst()();
      });
    }

    if (_running < _maxParallel) {
      start();
    } else {
      _waiting.add(start);
    }
    return done.future;
  }

  void resetCache() => _cache.clear();
}
