import '../models/chat_group_models.dart';
import 'chat_group_service.dart';

export 'chat_group_service.dart' show GroupResult;

/// Nguồn dữ liệu của "Bảng tin nhóm" (ghi chú, bình chọn) cho các màn dùng chung `group_board_screens.dart`: chat nội bộ
/// ([InternalGroupBoardApi], `/api/platform/v1/chat`) hoặc nhóm kênh khách ERP Connect (cùng dạng `ChatNoteView`/`ChatPollView`).
abstract class GroupBoardApi {
  /// Nguồn có xoá bình chọn không (kênh khách chưa có: ẩn mục "Xóa").
  bool get canDeletePoll => true;

  Future<GroupResult<List<ChatNote>>> notes();
  Future<GroupResult<ChatNote>> createNote({String title = '', required String body, bool pinned = false});

  /// Chỉ gửi khoá cần đổi.
  Future<GroupResult<ChatNote>> updateNote(String noteId, {String? title, String? body, bool? pinned});
  Future<GroupResult<void>> deleteNote(String noteId);

  Future<GroupResult<List<ChatPoll>>> polls();
  Future<GroupResult<ChatPoll>> createPoll({
    required String question,
    required List<String> options,
    bool multiple = false,
    bool allowAddOptions = false,
    bool anonymous = false,
    DateTime? endsAt,
  });

  /// Thay toàn bộ lựa chọn của mình; danh sách rỗng là bỏ phiếu.
  Future<GroupResult<ChatPoll>> vote(String pollId, List<String> optionIds);
  Future<GroupResult<ChatPoll>> addOption(String pollId, String label);
  Future<GroupResult<ChatPoll>> closePoll(String pollId);
  Future<GroupResult<void>> deletePoll(String pollId);
}

/// Bảng tin của nhóm chat nội bộ: đọc [ChatGroupService.instance] mỗi lần gọi (test thay được dịch vụ).
class InternalGroupBoardApi extends GroupBoardApi {
  InternalGroupBoardApi(this.conversationId);
  final String conversationId;

  ChatGroupService get _s => ChatGroupService.instance;

  @override
  Future<GroupResult<List<ChatNote>>> notes() => _s.notes(conversationId);
  @override
  Future<GroupResult<ChatNote>> createNote({String title = '', required String body, bool pinned = false}) =>
      _s.createNote(conversationId, title: title, body: body, pinned: pinned);
  @override
  Future<GroupResult<ChatNote>> updateNote(String noteId, {String? title, String? body, bool? pinned}) =>
      _s.updateNote(conversationId, noteId, title: title, body: body, pinned: pinned);
  @override
  Future<GroupResult<void>> deleteNote(String noteId) => _s.deleteNote(conversationId, noteId);
  @override
  Future<GroupResult<List<ChatPoll>>> polls() => _s.polls(conversationId);
  @override
  Future<GroupResult<ChatPoll>> createPoll({
    required String question,
    required List<String> options,
    bool multiple = false,
    bool allowAddOptions = false,
    bool anonymous = false,
    DateTime? endsAt,
  }) => _s.createPoll(conversationId, question: question, options: options, multiple: multiple, allowAddOptions: allowAddOptions, anonymous: anonymous, endsAt: endsAt);
  @override
  Future<GroupResult<ChatPoll>> vote(String pollId, List<String> optionIds) => _s.vote(conversationId, pollId, optionIds);
  @override
  Future<GroupResult<ChatPoll>> addOption(String pollId, String label) => _s.addOption(conversationId, pollId, label);
  @override
  Future<GroupResult<ChatPoll>> closePoll(String pollId) => _s.closePoll(conversationId, pollId);
  @override
  Future<GroupResult<void>> deletePoll(String pollId) => _s.deletePoll(conversationId, pollId);
}
