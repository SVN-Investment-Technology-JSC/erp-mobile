import '../data/models/chat_group_models.dart';

/// Quyền TRONG NHÓM chat (khớp `chat-group-policy.ts` của máy chủ): trưởng/phó nhóm quản lý; thành viên thường làm theo thiết lập.

bool chatIsGroupAdmin(String? role) => role == 'owner' || role == 'deputy';

bool chatMayEditInfo(String? role, ChatGroupSettings settings) => chatIsGroupAdmin(role) || settings.membersEditInfo;

/// Ghim tin nhắn, tạo/sửa ghi chú, tạo bình chọn.
bool chatMayPin(String? role, ChatGroupSettings settings) => chatIsGroupAdmin(role) || settings.membersPin;

bool chatMayPost(String? role, ChatGroupSettings settings) => chatIsGroupAdmin(role) || settings.membersPost;

/// Vai trò của mình ở thông tin nhóm. Danh sách thành viên trả vai trò lưu trong DB; ở NHÓM CHUNG toàn công ty (`companyWide`) máy chủ
/// coi người có quyền quản lý cuộc chung như phó nhóm và báo qua `myRole` của cuộc: lấy vai trò cao hơn giữa hai nguồn.
String? chatEffectiveRole({required String? listedRole, required String? conversationRole, required bool companyWide}) {
  if (listedRole == null) return conversationRole;
  if (companyWide && listedRole == 'member' && conversationRole == 'deputy') return 'deputy';
  return listedRole;
}

/// Đổi tên/ảnh: nhóm chung toàn công ty chỉ khi máy chủ báo `canManage` (người có quyền quản lý cuộc chung hoặc trưởng nhóm), bất kể
/// thiết lập nhóm; nhóm thường theo `chatMayEditInfo`.
bool chatMayEditGroupMeta({required String? role, required ChatGroupSettings settings, required bool companyWide, required bool canManage}) =>
    companyWide ? canManage : chatMayEditInfo(role, settings);

/// Trưởng nhóm mời được mọi người (trừ chính mình); phó nhóm chỉ mời được thành viên thường.
bool chatMayRemove(String? actor, String target) {
  if (actor == 'owner') return target != 'owner';
  if (actor == 'deputy') return target == 'member';
  return false;
}

String? chatRoleLabel(String role) => switch (role) {
  'owner' => 'Trưởng nhóm',
  'deputy' => 'Phó nhóm',
  _ => null,
};

/// Thứ tự xếp thành viên: trưởng nhóm, phó nhóm, rồi thành viên.
int chatRoleRank(String role) => switch (role) {
  'owner' => 0,
  'deputy' => 1,
  _ => 2,
};

/// Đường dẫn mời tham gia nhóm (khớp `chatInviteLink` của web).
String chatInviteLink(String token) => '/dashboard#chat/join/${Uri.encodeComponent(token)}';
