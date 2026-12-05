import '../models/correspondence_models.dart';

abstract class ICorrespondenceRepository {
  Future<CorrespondenceOverview> getOverview();
  Future<CorrespondenceStatus> getStatus();
  Future<List<LetterSummary>> getLetters({
    String? box,
    String? search,
    String? stage,
    String? kind,
    String? month,
    String? bookId,
  });
  Future<CorrespondenceConfig> getConfig();
  Future<CorrespondenceDirectory> getDirectory();
  Future<LetterSummary> createOutgoing(CreateOutgoingRequest request);
  Future<LetterDetail> createLetter(CreateLetterRequest request);
  Future<void> uploadLetterAttachment(
    String letterId,
    dynamic file,
    String kind, {
    String? assignmentId,
  });
  Future<CatalogItem> quickAddCatalogItem(String kind, String name);
  Future<LetterDetail> getLetter(String id);
  Future<LetterDetail> dispatchLetter(String id, Map<String, dynamic> body);
  Future<LetterDetail> approveLetter(String id, Map<String, dynamic> body);
  Future<LetterDetail> returnLetter(String id, Map<String, dynamic> body);
  Future<LetterDetail> sendToClerk(String id, Map<String, dynamic> body);
  Future<LetterDetail> submitLetter(String id, Map<String, dynamic> body);
  Future<LetterDetail> publishLetter(String id, Map<String, dynamic> body);
  Future<LetterDetail> completeLetter(String id, Map<String, dynamic> body);
  Future<LetterDetail> assignAssignmentHandler(String letterId, String assignmentId, String handlerUserId);
  Future<LetterDetail> respondAssignment(String letterId, String assignmentId, String note);
  Future<LetterDetail> updateDelivery(String id, Map<String, dynamic> body);
  Future<LetterDetail> requestRevoke(String id, Map<String, dynamic> body);
  Future<LetterDetail> decideRevoke(String id, {required bool approve, String? note});
  Future<LetterDetail> withdrawRevoke(String id);
  Future<void> removeLetter(String id);
  Future<void> cancelLetter(String id, String reason);
  Future<LetterDetail> commentLetter(String id, String body, {List<String> mentionedUserIds = const []});
  Future<LetterDetail> remindLetter(String id, String reason, String note, {List<String> assignmentIds = const []});
  Future<ArchiveTree> getArchiveTree();
  Future<AttachmentTicket> getAttachmentTicket(String letterId, String attachmentId, {String mode = 'download'});
  Future<CorrespondenceReport> getReport(int year);
  /// Phiên bản mới của một tệp (bản cũ vẫn giữ trong kho tài liệu).
  Future<void> uploadAttachmentVersion(String letterId, String attachmentId, dynamic file, {String? note});
  /// Gỡ tệp khỏi hồ sơ (tệp chuyển vào Thùng rác của Hệ dùng chung).
  Future<void> deleteAttachment(String letterId, String attachmentId);
  /// Sửa thông tin công văn còn mở (`PATCH /letters/:id`).
  Future<LetterDetail> updateLetter(String id, Map<String, dynamic> body);
  /// Ứng viên người duyệt của bước sắp tới; null là không cần chọn.
  Future<StepChoice?> getStepChoice(String letterId, {String? kind});
  Future<List<LetterSummary>> getLedger(String direction, int year);

  // Cấu hình cho người quản trị (web: Cấu hình)
  /// Đọc cấu hình, ném lỗi khi máy chủ từ chối (khác [getConfig] trả cấu hình rỗng).
  Future<CorrespondenceConfig> getConfigStrict();
  Future<CorrespondenceSettings> saveSettings(Map<String, dynamic> body);
  /// [id] null là thêm mới.
  Future<CatalogItem> saveCatalogItem(String? id, Map<String, dynamic> body);
  Future<void> deleteCatalogItem(String id);
  Future<void> saveWorkflow(String? id, Map<String, dynamic> body);
  Future<void> deleteWorkflow(String id);
  Future<void> saveRegister(String? id, Map<String, dynamic> body);
  Future<void> deleteRegister(String id);
}
