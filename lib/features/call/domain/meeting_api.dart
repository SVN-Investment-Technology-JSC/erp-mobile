import 'meeting_logic.dart';

/// Cổng nói chuyện với máy chủ cho cuộc họp bằng link (CRUD cuộc họp; phần vào phòng nằm ở `CallApi.joinMeeting`). Tách ra để
/// thử nghiệm dùng bản giả.
abstract class MeetingApi {
  /// Tạo cuộc họp. Ném [MeetingApiException] (câu tiếng Việt) khi lỗi.
  Future<MeetingInfo> create({required String title, DateTime? scheduledAt, String? description, bool allowGuests = false});

  /// Bật/tắt cho khách (người ngoài, không tài khoản) vào họp. Chỉ người tạo.
  Future<MeetingInfo> setGuests(String id, bool allowGuests);

  /// "Cuộc họp của tôi". Ném [MeetingApiException] khi lỗi mạng.
  Future<List<MeetingInfo>> mine();

  /// Thông tin cuộc họp theo mã (cùng công ty). Ném [MeetingApiException] với `code` `not_found` nếu không có / không có quyền.
  Future<MeetingInfo> byCode(String code);

  /// Thu hồi link / xoá (chỉ người tạo).
  Future<void> delete(String id);
}

class MeetingApiException implements Exception {
  const MeetingApiException(this.message, {this.code});

  final String message;

  /// `not_found`, `forbidden`, `revoked`, `unavailable`...
  final String? code;

  @override
  String toString() => message;
}
