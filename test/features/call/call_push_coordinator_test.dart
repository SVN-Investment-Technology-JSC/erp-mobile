import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/call/domain/call_push_coordinator.dart';
import 'package:power_quality_analysis/features/call/domain/call_push_logic.dart';

class MemoryStore implements CallPushStateStore {
  CallPushState state = CallPushState.empty;

  @override
  Future<CallPushState> transact(CallPushState Function(CallPushState current) change) async {
    state = change(state);
    return state;
  }
}

class FakePresenter implements CallRingPresenter {
  final shown = <String>[];
  final shownFor = <Duration>[];
  final dismissed = <String>[];

  @override
  Future<void> show(CallPushIncoming incoming, Duration ringFor) async {
    shown.add(incoming.callId);
    shownFor.add(ringFor);
  }

  @override
  Future<void> dismiss(String callId) async => dismissed.add(callId);
}

DateTime clock = DateTime.utc(2026, 12, 5, 10, 0, 0);

Map<String, dynamic> incoming({String callId = 'c1', int expiresInSec = 40, String type = 'call.incoming'}) => {
      'type': type,
      'callId': callId,
      'conversationId': 'conv',
      'media': 'audio',
      'fromUserId': 'u-bob',
      'fromName': 'Bob',
      'groupName': '',
      'participantCount': '2',
      'ringTimeoutMs': '45000',
      'expiresAt': clock.add(Duration(seconds: expiresInSec)).toIso8601String(),
      'deepLink': '/chat/conv',
      'ringOn': 'all',
    };

Map<String, dynamic> cancelled(String callId, {String? handledBy}) =>
    {'type': 'call.cancelled', 'callId': callId, 'reason': 'cancelled', 'handledBy': ?handledBy};

void main() {
  late MemoryStore store;
  late FakePresenter presenter;
  late CallPushCoordinator coordinator;

  setUp(() {
    clock = DateTime.utc(2026, 12, 5, 10, 0, 0);
    store = MemoryStore();
    presenter = FakePresenter();
    coordinator = CallPushCoordinator(store: store, presenter: presenter, now: () => clock);
  });

  test('gói không phải cuộc gọi bị bỏ qua, không đụng gì', () async {
    expect(await coordinator.onPushData({'type': 'chat.message', 'callId': 'x'}), CallPushOutcome.notCallPush);
    expect(presenter.shown, isEmpty);
    expect(store.state.seen, isEmpty);
  });

  test('cuộc gọi đến hợp lệ: hiện thông báo một lần với thời gian chuông đúng, ghi dấu', () async {
    expect(await coordinator.onPushData(incoming()), CallPushOutcome.rang);
    expect(presenter.shown, ['c1']);
    expect(presenter.shownFor.single, const Duration(seconds: 40));
    expect(store.state.seen.containsKey('c1'), isTrue);
    expect(store.state.ringingCallId, 'c1');
  });

  test('quá hạn: không đổ chuông, không ghi dấu "đã xử lý"', () async {
    expect(await coordinator.onPushData(incoming(expiresInSec: -1)), CallPushOutcome.ignoredExpired);
    expect(await coordinator.onPushData(incoming(expiresInSec: 0)), CallPushOutcome.ignoredExpired);
    expect(presenter.shown, isEmpty);
    expect(store.state.ringingCallId, isNull);
  });

  test('gói thiếu callId / hỏng: bỏ qua', () async {
    final data = incoming()..remove('callId');
    expect(await coordinator.onPushData(data), CallPushOutcome.ignoredInvalid);
    final noExpiry = incoming()..remove('expiresAt');
    expect(await coordinator.onPushData(noExpiry), CallPushOutcome.ignoredInvalid);
    expect(presenter.shown, isEmpty);
  });

  test('thiếu expiresAt nhưng có giờ FCM gửi: vẫn đổ chuông theo giờ gửi', () async {
    final noExpiry = incoming()..remove('expiresAt');
    expect(await coordinator.onPushData(noExpiry, sentAt: clock.subtract(const Duration(seconds: 5))), CallPushOutcome.rang);
    expect(presenter.shownFor.single, const Duration(seconds: 40));
    final stale = incoming(callId: 'c2')..remove('expiresAt');
    expect(await coordinator.onPushData(stale, sentAt: clock.subtract(const Duration(minutes: 10))), CallPushOutcome.ignoredExpired);
  });

  test('gói giao lại (cùng callId): chỉ đổ chuông một lần', () async {
    expect(await coordinator.onPushData(incoming()), CallPushOutcome.rang);
    expect(await coordinator.onPushData(incoming()), CallPushOutcome.ignoredDuplicate);
    expect(presenter.shown, ['c1']);
  });

  test('cuộc gọi thứ hai khi đang đổ chuông cuộc khác: bận, bỏ qua', () async {
    await coordinator.onPushData(incoming());
    expect(await coordinator.onPushData(incoming(callId: 'c2')), CallPushOutcome.ignoredBusy);
    expect(presenter.shown, ['c1']);
  });

  test('đang trong cuộc gọi: gói đến bị bỏ qua; hết cuộc gọi thì nhận lại bình thường', () async {
    await coordinator.setActiveCall('call-dang-goi');
    expect(await coordinator.onPushData(incoming()), CallPushOutcome.ignoredBusy);
    await coordinator.setActiveCall(null);
    expect(await coordinator.onPushData(incoming()), CallPushOutcome.rang);
  });

  test('chuông cũ đã hết giờ thì cuộc mới đổ chuông được', () async {
    await coordinator.onPushData(incoming());
    clock = clock.add(const Duration(seconds: 50));
    expect(await coordinator.onPushData(incoming(callId: 'c2', expiresInSec: 40)), CallPushOutcome.rang);
    expect(presenter.shown, ['c1', 'c2']);
  });

  test('huỷ cuộc đang đổ chuông: tắt thông báo, ghi dấu huỷ', () async {
    await coordinator.onPushData(incoming());
    expect(await coordinator.onPushData(cancelled('c1')), CallPushOutcome.dismissed);
    expect(presenter.dismissed, ['c1']);
    expect(store.state.ringingCallId, isNull);
    expect(store.state.cancelled.containsKey('c1'), isTrue);
  });

  test('huỷ do đã nhận/từ chối ở thiết bị khác của chính mình (handledBy self): cũng tắt chuông', () async {
    await coordinator.onPushData(incoming());
    expect(await coordinator.onPushData(cancelled('c1', handledBy: 'self')), CallPushOutcome.dismissed);
    expect(presenter.dismissed, ['c1']);
  });

  test('huỷ cuộc khác không được tắt chuông cuộc đang đổ', () async {
    await coordinator.onPushData(incoming());
    expect(await coordinator.onPushData(cancelled('c-khac')), CallPushOutcome.cancelRecorded);
    expect(presenter.dismissed, isEmpty);
    expect(store.state.ringingCallId, 'c1');
  });

  test('huỷ đến TRƯỚC gói cuộc gọi đến (sai thứ tự): gói đến sau bị bỏ qua', () async {
    expect(await coordinator.onPushData(cancelled('c1')), CallPushOutcome.cancelRecorded);
    expect(await coordinator.onPushData(incoming()), CallPushOutcome.ignoredCancelled);
    expect(presenter.shown, isEmpty);
  });

  test('huỷ thiếu callId: bỏ qua', () async {
    expect(await coordinator.onPushData({'type': 'call.cancelled'}), CallPushOutcome.ignoredInvalid);
    expect(presenter.dismissed, isEmpty);
  });

  test('huỷ xoá luôn lệnh từ chối đang chờ gửi bù', () async {
    store.state = store.state.addPendingDecline('c1', clock.add(const Duration(seconds: 30)));
    await coordinator.onPushData(cancelled('c1'));
    expect(store.state.pendingDeclines, isEmpty);
  });

  group('phối hợp với socket ở isolate chính', () {
    test('socket đến sau push: không hiện thông báo lần hai', () async {
      await coordinator.onPushData(incoming());
      final show = await coordinator.claimNotification(const CallPushIncomingLite(callId: 'c1', ringFor: Duration(seconds: 30)));
      expect(show, isFalse);
      expect(presenter.shown, ['c1']);
    });

    test('socket đến trước push: socket hiện, push đến sau bị coi là trùng', () async {
      final show = await coordinator.claimNotification(const CallPushIncomingLite(callId: 'c1', ringFor: Duration(seconds: 30)));
      expect(show, isTrue);
      expect(await coordinator.onPushData(incoming()), CallPushOutcome.ignoredDuplicate);
      expect(presenter.shown, isEmpty, reason: 'isolate chính tự hiện thông báo; nền không hiện thêm');
    });

    test('claim hai lần liên tiếp (app chuyển nền/trước nhiều lần): chỉ lần đầu hiện', () async {
      const call = CallPushIncomingLite(callId: 'c1', ringFor: Duration(seconds: 30));
      expect(await coordinator.claimNotification(call), isTrue);
      expect(await coordinator.claimNotification(call), isFalse);
    });

    test('app quay lại phía trước tắt chuông, rồi lại vào nền: hiện thông báo lại', () async {
      const call = CallPushIncomingLite(callId: 'c1', ringFor: Duration(seconds: 30));
      await coordinator.claimNotification(call);
      await coordinator.finishRinging('c1');
      expect(presenter.dismissed, ['c1']);
      expect(await coordinator.claimNotification(call), isTrue);
    });

    test('kết thúc chuông cuộc khác không tắt thông báo cuộc đang đổ', () async {
      await coordinator.onPushData(incoming());
      await coordinator.finishRinging('c-khac');
      expect(presenter.dismissed, isEmpty);
      expect(store.state.ringingCallId, 'c1');
    });

    test('đã xử lý ở isolate chính (nhận từ socket) thì push sau đó không đổ chuông', () async {
      await coordinator.markSeen('c1');
      expect(await coordinator.hasHandled('c1'), isTrue);
      expect(await coordinator.onPushData(incoming()), CallPushOutcome.ignoredDuplicate);
      expect(await coordinator.hasHandled('c-moi'), isFalse);
    });

    test('đang trong cuộc gọi thì cờ chuông của chính cuộc đó được xoá', () async {
      await coordinator.onPushData(incoming());
      await coordinator.setActiveCall('c1');
      expect(store.state.ringingCallId, isNull);
      expect(store.state.activeCallId, 'c1');
    });
  });

  test('call.cancelled (hết chuông / người gọi huỷ) chỉ tắt chuông, KHÔNG tự hiện thông báo nhỡ (máy chủ gửi call.missed)', () async {
    await coordinator.onPushData(incoming());
    expect(presenter.shown, ['c1']);
    final outcome = await coordinator.onPushData({...cancelled('c1'), 'reason': 'timeout'});
    expect(outcome, CallPushOutcome.dismissed);
    expect(presenter.dismissed, ['c1']);
    expect(presenter.shown, ['c1'], reason: 'không có thông báo nào thêm');
    // Gói call.missed không phải gói cuộc gọi của bộ điều phối: đi thẳng thông báo hệ thống.
    expect(await coordinator.onPushData({'type': 'call.missed', 'callId': 'c1'}), CallPushOutcome.notCallPush);
    expect(presenter.shown, ['c1']);
  });
}
