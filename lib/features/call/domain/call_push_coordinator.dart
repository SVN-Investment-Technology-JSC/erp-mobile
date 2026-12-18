import 'dart:async';

import 'call_push_logic.dart';

/// Nơi giữ [CallPushState] dùng chung giữa các isolate (cài thật: SharedPreferences, xem `call_push_store.dart`).
abstract class CallPushStateStore {
  /// Đọc trạng thái mới nhất, áp [change], ghi lại, trả trạng thái mới. Các lệnh gọi trong cùng isolate được xếp hàng.
  Future<CallPushState> transact(CallPushState Function(CallPushState current) change);
}

/// Việc hiện/tắt thông báo cuộc gọi đến (cài thật: `CallNotifications` + `flutter_local_notifications`).
abstract class CallRingPresenter {
  Future<void> show(CallPushIncoming incoming, Duration ringFor);

  /// Tắt thông báo/chuông/rung của [callId].
  Future<void> dismiss(String callId);
}

/// Kết quả xử lý một gói push.
enum CallPushOutcome {
  rang,
  ignoredInvalid,
  ignoredExpired,
  ignoredDuplicate,
  ignoredCancelled,
  ignoredBusy,
  /// Đã tắt thông báo đang đổ chuông của cuộc này.
  dismissed,

  /// Không có thông báo nào để tắt, chỉ ghi nhớ đã huỷ (gói `call.incoming` đến muộn sẽ bị bỏ qua).
  cancelRecorded,
  notCallPush,
}

/// Điều phối logic thuần với bộ nhớ chung và thông báo. Dùng ở isolate nền (FCM) và cả isolate chính (socket/foreground),
/// nên chống trùng chỉ dựa vào [CallPushStateStore], không giữ trạng thái riêng.
class CallPushCoordinator {
  CallPushCoordinator({required this.store, required this.presenter, DateTime Function()? now}) : _now = now ?? DateTime.now;

  final CallPushStateStore store;
  final CallRingPresenter presenter;
  final DateTime Function() _now;

  /// Gói FCM data đến (isolate nền khi app tắt/ở nền). [sentAt]: giờ gửi của FCM, dùng khi gói thiếu `expiresAt`.
  Future<CallPushOutcome> onPushData(Map<String, dynamic> data, {DateTime? sentAt}) async {
    switch (classifyCallPush(data)) {
      case CallPushKind.incoming:
        return _incoming(data, sentAt);
      case CallPushKind.cancelled:
        return _cancelled(data);
      case CallPushKind.other:
        return CallPushOutcome.notCallPush;
    }
  }

  Future<CallPushOutcome> _incoming(Map<String, dynamic> data, DateTime? sentAt) async {
    final now = _now();
    final incoming = CallPushIncoming.tryParse(data, sentAt: sentAt);
    CallPushVerdict verdict = CallPushVerdict.invalid;
    await store.transact((current) {
      final pruned = current.prune(now);
      verdict = decideIncoming(incoming, pruned, now);
      if (verdict != CallPushVerdict.ring) return pruned;
      // Đặt chỗ ngay trong cùng bước ghi để gói thứ hai (cùng callId) thấy "trùng".
      return pruned.markSeen(incoming!.callId, now).startRinging(incoming.callId, now.add(incoming.ringFor(now)));
    });
    switch (verdict) {
      case CallPushVerdict.ring:
        await presenter.show(incoming!, incoming.ringFor(now));
        return CallPushOutcome.rang;
      case CallPushVerdict.invalid:
        return CallPushOutcome.ignoredInvalid;
      case CallPushVerdict.expired:
        return CallPushOutcome.ignoredExpired;
      case CallPushVerdict.duplicate:
        // Đã có thông báo của đúng cuộc này: không làm gì thêm (không đổ chuông lần hai).
        return CallPushOutcome.ignoredDuplicate;
      case CallPushVerdict.cancelled:
        return CallPushOutcome.ignoredCancelled;
      case CallPushVerdict.busy:
        return CallPushOutcome.ignoredBusy;
    }
  }

  Future<CallPushOutcome> _cancelled(Map<String, dynamic> data) async {
    final cancel = CallPushCancel.tryParse(data);
    if (cancel == null) return CallPushOutcome.ignoredInvalid;
    final now = _now();
    var dismiss = false;
    await store.transact((current) {
      final pruned = current.prune(now);
      dismiss = decideCancel(cancel, pruned).dismissNotification;
      return pruned.markCancelled(cancel.callId, now).stopRinging(cancel.callId).removePendingDecline(cancel.callId);
    });
    // Chỉ tắt khi thông báo đang hiện đúng là của cuộc này (huỷ của cuộc khác không được tắt chuông cuộc đang đổ).
    if (dismiss) await presenter.dismiss(cancel.callId);
    return dismiss ? CallPushOutcome.dismissed : CallPushOutcome.cancelRecorded;
  }

  /* ---------------------------------------------- dùng ở isolate chính (socket / giao diện) */

  /// Isolate chính nhận `call.incoming` từ socket khi app ở nền: trả `true` nếu CẦN hiện thông báo (chưa có thông báo của cuộc
  /// này từ push). Đánh dấu đã xử lý để gói push đến sau không đổ chuông lần hai.
  Future<bool> claimNotification(CallPushIncomingLite call) async {
    final now = _now();
    var show = false;
    await store.transact((current) {
      final pruned = current.prune(now);
      final already = pruned.ringingCallId == call.callId && pruned.isRinging(now);
      show = !already;
      if (already) return pruned;
      return pruned.markSeen(call.callId, now).startRinging(call.callId, now.add(call.ringFor));
    });
    return show;
  }

  /// Ghi nhận cuộc đã xử lý ở isolate chính (nhận từ socket hoặc push khi app mở) để push đến sau không đổ chuông.
  Future<void> markSeen(String callId) =>
      store.transact((s) => s.prune(_now()).markSeen(callId, _now()));

  /// Đã có dấu vết [callId] chưa (đã xử lý hoặc đã huỷ)?
  Future<bool> hasHandled(String callId) async {
    final state = await store.transact((s) => s.prune(_now()));
    return state.seen.containsKey(callId) || state.cancelled.containsKey(callId);
  }

  /// Cuộc [callId] không còn đổ chuông ở máy này (nhận/từ chối/huỷ/hết giờ): bỏ cờ chuông, tắt thông báo, nhớ đã xử lý.
  Future<void> finishRinging(String callId, {bool cancelled = false}) async {
    final now = _now();
    var wasRinging = false;
    await store.transact((s) {
      final pruned = s.prune(now);
      wasRinging = pruned.ringingCallId == callId;
      final next = pruned.stopRinging(callId);
      return cancelled ? next.markCancelled(callId, now) : next.markSeen(callId, now);
    });
    if (wasRinging) await presenter.dismiss(callId);
  }

  /// Cuộc gọi máy này đang ở trong theo cờ đã lưu (còn hạn), kể cả từ lần chạy app trước (app bị hệ điều hành tắt / văng giữa
  /// cuộc gọi). `null` nếu không có.
  Future<String?> activeCall() async {
    final now = _now();
    String? id;
    await store.transact((s) {
      id = s.isActive(now) ? s.activeCallId : null;
      return s;
    });
    return id;
  }

  /// Cờ "đang trong cuộc gọi": gói đến lúc này bị bỏ qua (bận). `null` = hết cuộc gọi.
  Future<void> setActiveCall(String? callId) => store.transact((s) {
        final now = _now();
        final next = s.prune(now).setActive(callId, now);
        return callId == null ? next : next.stopRinging(callId);
      });
}

/// Phần tối thiểu của một cuộc gọi đến từ socket mà [CallPushCoordinator.claimNotification] cần.
class CallPushIncomingLite {
  const CallPushIncomingLite({required this.callId, required this.ringFor});

  final String callId;
  final Duration ringFor;
}
