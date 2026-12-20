import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/share/incoming_share_models.dart';
import 'package:power_quality_analysis/core/share/incoming_share_sender.dart';
import 'package:power_quality_analysis/core/share/incoming_share_service.dart';

IncomingSharedFile file(String name, {int size = 1000, String mime = 'application/octet-stream', String? error, String? path}) =>
    IncomingSharedFile(path: path ?? '/cache/incoming_share/x/$name', name: name, mimeType: mime, sizeBytes: size, error: error);

/// Máy chủ giả: ghi lại mọi lời gọi.
class FakeShareApi implements ShareChatApi {
  final calls = <String>[];
  final Set<String> failUpload = {};
  bool forwardOk = true;
  int _ids = 0;

  @override
  Future<String?> openDirect(String userId) async {
    calls.add('direct:$userId');
    return userId == 'u-ghost' ? null : 'dm-$userId';
  }

  @override
  Future<({String? attachmentId, String? error})> upload(String conversationId, IncomingSharedFile f, void Function(int, int) onProgress) async {
    calls.add('upload:$conversationId:${f.name}');
    onProgress(f.sizeBytes ~/ 2, f.sizeBytes);
    if (failUpload.contains(f.name)) return (attachmentId: null, error: '${f.name}: lỗi mạng');
    return (attachmentId: 'a${_ids++}', error: null);
  }

  @override
  Future<({String? messageId, String? error})> send(String conversationId, String caption, List<String> attachmentIds) async {
    calls.add('send:$conversationId:${attachmentIds.length}:$caption');
    return (messageId: 'm-$conversationId', error: null);
  }

  @override
  Future<({bool ok, String? error})> forward(String messageId, List<String> conversationIds) async {
    calls.add('forward:$messageId:${conversationIds.join(',')}');
    return (ok: forwardOk, error: forwardOk ? null : 'lỗi');
  }
}

void main() {
  group('Tệp chia sẻ: lọc trước khi gửi qua chat', () {
    test('video, HEIC gửi được; quá 100 MB / lỗi chép / loại lạ thì bỏ kèm lý do', () {
      expect(file('clip.mp4', mime: 'video/mp4').chatProblem, isNull);
      expect(file('IMG_1.HEIC', mime: 'image/heic').chatProblem, isNull);
      expect(file('clip.mov').isVideo, isTrue);
      expect(file('big.mp4', size: 101 * 1024 * 1024).chatProblem, contains('100 MB'));
      expect(file('big.mp4', error: 'too_large', path: '').chatProblem, contains('100 MB'));
      expect(file('app.exe').chatProblem, 'loại tệp chat không nhận');
    });

    test('tryParse giữ id và tệp lỗi (để báo); gộp nhiều lần chia sẻ, bỏ tệp trùng', () {
      final a = IncomingSharePayload.tryParse({
        'id': 's1',
        'files': [
          {'path': '/cache/incoming_share/1/a.jpg', 'name': 'a.jpg', 'mimeType': 'image/jpeg', 'sizeBytes': 10},
          {'path': '', 'name': 'huge.mov', 'mimeType': 'video/quicktime', 'sizeBytes': 200 * 1024 * 1024, 'error': 'too_large'},
        ],
        'text': 'xem nhé',
      })!;
      expect(a.id, 's1');
      expect(a.chatFiles.map((f) => f.name), ['a.jpg']);
      expect(a.chatRejected.single.name, 'huge.mov');
      final b = IncomingSharePayload.tryParse({
        'id': 's2',
        'files': [
          {'path': '/cache/incoming_share/1/a.jpg', 'name': 'a.jpg', 'mimeType': 'image/jpeg', 'sizeBytes': 10},
          {'path': '/cache/incoming_share/2/b.pdf', 'name': 'b.pdf', 'mimeType': 'application/pdf', 'sizeBytes': 20},
        ],
      })!;
      final merged = IncomingSharePayload.merge([a, b]);
      expect(merged.files.map((f) => f.name), ['a.jpg', 'huge.mov', 'b.pdf']);
      expect(merged.text, 'xem nhé');
    });

    test('chỉ xoá bản chép tạm trong thư mục incoming_share', () {
      expect(isIncomingShareTempPath('/data/user/0/app/cache/incoming_share/u1/a.jpg'), isTrue);
      expect(isIncomingShareTempPath('/storage/emulated/0/DCIM/a.jpg'), isFalse);
      expect(isIncomingShareTempPath(''), isFalse);
    });
  });

  group('Gửi tới nhiều người: tải lên MỘT lần rồi chuyển tiếp (ít tốn mạng, không ảnh hưởng cuộc gọi)', () {
    test('7 cuộc: tải 2 tệp vào cuộc đầu, 6 cuộc còn lại chuyển tiếp theo lô 5 + 1; người chưa có cuộc 1-1 thì mở cuộc', () async {
      final api = FakeShareApi();
      final progress = <double>[];
      final outcome = await sendShareToChats(
        targets: [
          for (var i = 1; i <= 6; i++) ShareChatTarget.conversation('c$i', label: 'Nhóm $i'),
          const ShareChatTarget.person('u-lan', label: 'Lan'),
        ],
        files: [file('a.jpg', size: 100), file('b.mp4', size: 300)],
        caption: 'Gửi mọi người',
        api: api,
        onProgress: (sent, total) => progress.add(sent / total),
      );
      expect(outcome.sent, 7);
      expect(outcome.failed, 0);
      expect(api.calls.where((c) => c.startsWith('upload:')), ['upload:c1:a.jpg', 'upload:c1:b.mp4']);
      expect(api.calls, contains('send:c1:2:Gửi mọi người'));
      expect(api.calls.where((c) => c.startsWith('forward:')), ['forward:m-c1:c2,c3,c4,c5,c6', 'forward:m-c1:dm-u-lan']);
      expect(progress.last, 1.0);
    });

    test('chuyển tiếp lỗi thì mới tải lại riêng cho từng cuộc của lô đó', () async {
      final api = FakeShareApi()..forwardOk = false;
      final outcome = await sendShareToChats(
        targets: const [ShareChatTarget.conversation('c1', label: 'A'), ShareChatTarget.conversation('c2', label: 'B')],
        files: [file('a.jpg')],
        caption: '',
        api: api,
      );
      expect(outcome.sent, 2);
      expect(api.calls.where((c) => c.startsWith('upload:')), ['upload:c1:a.jpg', 'upload:c2:a.jpg']);
    });

    test('một tệp lỗi không chặn tệp khác; không tệp nào lên được thì không gửi tin chỉ có chữ', () async {
      final api = FakeShareApi()..failUpload.add('b.pdf');
      final partial = await sendShareToChats(
        targets: const [ShareChatTarget.conversation('c1', label: 'A')],
        files: [file('a.jpg'), file('b.pdf')],
        caption: 'x',
        api: api,
      );
      expect(partial.sent, 1);
      expect(partial.errors.single, contains('b.pdf'));

      final none = FakeShareApi()..failUpload.addAll(['a.jpg']);
      final failed = await sendShareToChats(
        targets: const [ShareChatTarget.conversation('c1', label: 'A')],
        files: [file('a.jpg')],
        caption: 'chữ',
        api: none,
      );
      expect(failed.sent, 0);
      expect(none.calls.where((c) => c.startsWith('send:')), isEmpty);
    });

    test('chỉ có chữ: gửi từng cuộc; người không mở được cuộc thì báo lỗi', () async {
      final api = FakeShareApi();
      final outcome = await sendShareToChats(
        targets: const [ShareChatTarget.conversation('c1', label: 'A'), ShareChatTarget.person('u-ghost', label: 'Ma')],
        files: const [],
        caption: 'https://vd.vn',
        api: api,
      );
      expect(outcome.sent, 1);
      expect(outcome.failed, 1);
      expect(outcome.errors.single, contains('Ma'));
    });
  });

  group('IncomingShareService: mở đúng lúc, không mở hai lần', () {
    late List<IncomingSharePayload> shown;
    final service = IncomingShareService.instance;

    setUp(() {
      service.resetForTest();
      shown = [];
      service.presenter = (payload) async => shown.add(payload);
    });
    tearDown(service.resetForTest);

    IncomingSharePayload payload(String id) => IncomingSharePayload(id: id, files: [file('$id.jpg')]);

    test('chưa đăng nhập / Trang chủ chưa dựng thì giữ lại; đủ điều kiện thì mở', () async {
      service.enqueue(payload('s1'));
      expect(shown, isEmpty);
      service.flushPendingIfLoggedIn(isLoggedIn: true);
      expect(shown, isEmpty, reason: 'màn đăng nhập sắp bị thay bằng Trang chủ, chưa mở');
      service.homeReady();
      await Future<void>.delayed(Duration.zero);
      expect(shown.single.id, 's1');
    });

    test('cùng một lần chia sẻ (cùng id) đến hai lần chỉ mở một lần', () async {
      service.flushPendingIfLoggedIn(isLoggedIn: true);
      service.homeReady();
      service.enqueue(payload('s1'));
      service.enqueue(payload('s1'));
      await Future<void>.delayed(Duration.zero);
      expect(shown, hasLength(1));
    });

    test('phiên khách / đăng xuất thì không mở', () async {
      service.homeReady();
      service.flushPendingIfLoggedIn(isLoggedIn: false);
      service.enqueue(payload('s2'));
      await Future<void>.delayed(Duration.zero);
      expect(shown, isEmpty);
      expect(service.pendingForTest, hasLength(1));
    });
  });
}
