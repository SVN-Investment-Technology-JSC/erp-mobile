import '../data/models/chat_group_models.dart';

/// Quyền TRONG NHÓM chat (khớp `chat-group-policy.ts` của máy chủ): trưởng/phó nhóm quản lý; thành viên thường làm theo thiết lập.

bool chatIsGroupAdmin(String? role) => role == 'owner' || role == 'deputy';

bool chatMayEditInfo(String? role, ChatGroupSettings settings) => chatIsGroupAdmin(role) || settings.membersEditInfo;

/// Ghim tin nhắn, tạo/sửa ghi chú, tạo bình chọn.
bool chatMayPin(String? role, ChatGroupSettings settings) => chatIsGroupAdmin(role) || settings.membersPin;

bool chatMayPost(String? role, ChatGroupSettings settings) => chatIsGroupAdmin(role) || settings.membersPost;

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
