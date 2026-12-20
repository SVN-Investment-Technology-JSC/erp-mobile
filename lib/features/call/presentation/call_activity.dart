import '../domain/call_controller.dart';
import 'call_service.dart';

/// Máy này đang có cuộc gọi (đang đổ chuông, đang vào hoặc đang trong cuộc).
///
/// Dùng để ƯU TIÊN CUỘC GỌI: tải tệp lên chạy chậm lại cho khỏi chiếm đường truyền lên, trình phát video trong app không
/// giành loa/micro của cuộc gọi. Màn xem trước (chưa bấm gọi) chưa có âm thanh nên không tính.
bool isCallBusy() => callControllerBusy(CallService.instance.controller.value);

/// Logic thuần của [isCallBusy] (để test không cần [CallService]).
bool callControllerBusy(CallController? controller) {
  if (controller == null) return false;
  if (controller.incoming != null) return true;
  return controller.phase == CallPhase.joining || controller.phase == CallPhase.inCall;
}
